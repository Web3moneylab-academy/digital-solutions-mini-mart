#!/usr/bin/env python3
"""Fail-closed comparison for Mini-Mart permission catalog v2 JSON.

Synthetic/offline tool only. It never connects to PostgreSQL or changes privileges.
The expected document must be an approved v2 manifest; actual must be a complete
v2 snapshot. Structural v1 comparison remains separate and unchanged.
"""
import json
import sys
from pathlib import Path

try:
    from jsonschema import Draft202012Validator, FormatChecker
except ImportError:  # pragma: no cover - surfaced as a clear CLI error
    Draft202012Validator = None
    FormatChecker = None

SCHEMA_PATH = (
    Path(__file__).resolve().parents[1]
    / "docs" / "schemas" / "REUSABLE-KIT-PERMISSION-CATALOG-V2.schema.json"
)

SECTIONS = {
    "role_memberships": (
        "granted_role", "member_role", "grantor",
    ),
    "object_owners": (
        "object_type", "schema_name", "object_name", "identity_arguments",
    ),
    "acl_entries": (
        "object_type", "object_identity", "privilege", "grantee", "grantor",
        "is_grantable", "source_acl", "column_name",
    ),
    "default_acl_entries": (
        "creating_role", "schema_name", "object_type", "grantee", "privilege",
        "grantor", "is_grantable", "global_scope",
    ),
    "effective_privileges": (
        "principal_role", "object_type", "object_identity", "column_name",
        "privilege",
    ),
}
CAPABILITIES = (
    "role_membership_options",
    "raw_acl_entries",
    "default_acl_entries",
    "effective_privileges",
    "object_ownership",
)


def load(path):
    with Path(path).open(encoding="utf-8") as stream:
        document = json.load(stream)
    if not isinstance(document, dict):
        raise ValueError(f"{path}: top-level JSON value must be an object")
    return document


def validate_document(document, label, validator):
    errors = sorted(validator.iter_errors(document), key=lambda error: list(error.path))
    messages = []
    for error in errors:
        location = ".".join(str(part) for part in error.path) or "<root>"
        messages.append(f"{label}: schema validation failed at {location}: {error.message}")
    return messages


def stable_key(row, fields):
    return tuple(row[field] for field in fields)


def compare_section(section, fields, expected_rows, actual_rows):
    errors = []
    if not isinstance(expected_rows, list) or not isinstance(actual_rows, list):
        return [f"{section}: section must be an array in both documents."]

    expected_map, actual_map = {}, {}
    for label, rows, result in (
        ("expected", expected_rows, expected_map),
        ("actual", actual_rows, actual_map),
    ):
        for index, row in enumerate(rows):
            if not isinstance(row, dict):
                errors.append(f"{section}: {label} row {index} is not an object.")
                continue
            try:
                key = stable_key(row, fields)
            except KeyError as exc:
                errors.append(f"{section}: {label} row {index} is missing key field {exc.args[0]!r}.")
                continue
            # Empty strings are invalid key components; null is allowed only for
            # schema-defined nullable identity components.
            if any(value == "" for value in key):
                errors.append(f"{section}: {label} row {index} has an empty key component.")
                continue
            if key in result:
                errors.append(f"{section}: duplicate {label} key {key!r}.")
                continue
            result[key] = row

    for key in sorted(set(expected_map) - set(actual_map), key=repr):
        errors.append(f"{section}: expected permission/object missing from snapshot: {key!r}.")
    for key in sorted(set(actual_map) - set(expected_map), key=repr):
        errors.append(f"{section}: unexpected permission/object in snapshot: {key!r}.")
    for key in sorted(set(expected_map) & set(actual_map), key=repr):
        if expected_map[key] != actual_map[key]:
            errors.append(f"{section}: definition/permission mismatch for {key!r}.")
    return errors


def compare(expected, actual, schema=None):
    if not isinstance(expected, dict) or not isinstance(actual, dict):
        return ["Expected manifest and actual snapshot must both be JSON objects."]
    if Draft202012Validator is None:
        return ["DEPENDENCY ERROR: install requirements-dev.txt (jsonschema is required)."]

    errors = []
    if schema is None:
        try:
            schema = load(SCHEMA_PATH)
            Draft202012Validator.check_schema(schema)
        except (OSError, json.JSONDecodeError, ValueError) as exc:
            return [f"SCHEMA ERROR: {exc}"]
    validator = Draft202012Validator(schema, format_checker=FormatChecker())
    errors.extend(validate_document(expected, "expected", validator))
    errors.extend(validate_document(actual, "actual", validator))

    if expected.get("status") != "approved":
        errors.append("Expected manifest status must be 'approved'.")
    if actual.get("status") != "snapshot":
        errors.append("Actual document status must be 'snapshot'.")
    if expected.get("format_version") != 2 or actual.get("format_version") != 2:
        errors.append("Both documents must use format_version 2.")
    if expected.get("scope") != actual.get("scope"):
        errors.append("Scope mismatch.")
    expected_engine, actual_engine = expected.get("engine", {}), actual.get("engine", {})
    if isinstance(expected_engine, dict) and isinstance(actual_engine, dict):
        expected_num = expected_engine.get("server_version_num")
        actual_num = actual_engine.get("server_version_num")
        if isinstance(expected_num, int) and isinstance(actual_num, int):
            if expected_num // 10000 != actual_num // 10000:
                errors.append("PostgreSQL major-version mismatch.")
        else:
            errors.append("Engine version numbers are missing or invalid.")

    for label, document in (("expected", expected), ("actual", actual)):
        capture = document.get("capture")
        if not isinstance(capture, dict) or capture.get("catalog_visibility") != "complete":
            errors.append(f"{label}: catalog visibility must be complete.")
        capabilities = document.get("capabilities")
        if not isinstance(capabilities, dict):
            errors.append(f"{label}: capabilities section is missing or malformed.")
            continue
        for capability in CAPABILITIES:
            item = capabilities.get(capability)
            if not isinstance(item, dict) or item.get("status") != "complete":
                errors.append(f"{label}: capability {capability} is not complete.")

    for section, fields in SECTIONS.items():
        errors.extend(compare_section(
            section, fields, expected.get(section), actual.get(section)
        ))
    return errors


def main():
    if len(sys.argv) != 3:
        print(
            "Usage: python scripts/permission_catalog_v2_compare.py "
            "approved_expected_v2.json actual_snapshot_v2.json",
            file=sys.stderr,
        )
        return 2
    try:
        expected, actual = load(sys.argv[1]), load(sys.argv[2])
    except (OSError, json.JSONDecodeError, ValueError) as exc:
        print(f"INPUT ERROR: {exc}", file=sys.stderr)
        return 2
    errors = compare(expected, actual)
    if errors:
        print("FAIL-CLOSED: permission catalog comparison did not pass.")
        for error in errors:
            print(f"- {error}")
        return 1
    print("PASS: all v2 ownership, ACL, membership, default ACL and effective privilege sections match.")
    print("NOTE: this does not prove runtime RLS, tenant isolation or application behaviour.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
