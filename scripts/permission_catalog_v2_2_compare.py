#!/usr/bin/env python3
"""Fail-closed offline comparator for permission catalog v2.2; no database access."""
import json, sys
from pathlib import Path
from jsonschema import Draft202012Validator, FormatChecker

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = ROOT / "docs/schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.2.schema.json"
FAMILIES = ("schema","relation","column","sequence","routine","type","database","large_object","foreign_data_wrapper","foreign_server","language","tablespace","configuration_parameter")
ROW_KEYS = {
 "role_memberships": ("granted_role","member_role","grantor"),
 "object_inventory": ("object_type","object_identity"),
 "object_owners": ("object_type","object_identity"),
 "acl_entries": ("object_type","object_identity","privilege","grantee_oid","grantor_oid","source_acl","column_name"),
 "default_acl_entries": ("creating_role_oid","schema_name","object_type","grantee_oid","privilege","grantor_oid","global_scope"),
 "effective_privilege_coverage": ("principal_role","object_type","object_identity","column_name","privilege"),
 "effective_privileges": ("principal_role","object_type","object_identity","column_name","privilege")
}

def load(path):
    with Path(path).open(encoding="utf-8") as stream:
        value = json.load(stream)
    if not isinstance(value, dict): raise ValueError(f"{path}: top-level JSON must be an object")
    return value

def index_rows(rows, fields, section, label, errors):
    if not isinstance(rows, list):
        errors.append(f"{label}: {section} must be an array"); return {}
    result = {}
    for i, row in enumerate(rows):
        if not isinstance(row, dict):
            errors.append(f"{label}: {section}[{i}] is not an object"); continue
        try: key = tuple(row[field] for field in fields)
        except KeyError as exc:
            errors.append(f"{label}: {section}[{i}] lacks key {exc.args[0]}"); continue
        if key in result: errors.append(f"{label}: duplicate {section} key {key!r}")
        else: result[key] = row
    return result

def validate(doc, label, validator, errors):
    for err in sorted(validator.iter_errors(doc), key=lambda e: list(e.path)):
        loc = ".".join(map(str, err.path)) or "<root>"
        errors.append(f"{label}: schema error at {loc}: {err.message}")

def audit_completeness(doc, label, errors):
    if doc.get("capture", {}).get("catalog_visibility") != "complete":
        errors.append(f"{label}: catalog visibility is not complete")
    caps = doc.get("family_capabilities", [])
    by_family = {}
    for row in caps:
        family = row["family"]
        if family in by_family: errors.append(f"{label}: duplicate family capability {family}")
        by_family[family] = row
    missing = set(FAMILIES) - set(by_family)
    extra = set(by_family) - set(FAMILIES)
    for family in sorted(missing): errors.append(f"{label}: missing family capability {family}")
    for family in sorted(extra): errors.append(f"{label}: unknown family capability {family}")
    for family, row in by_family.items():
        if row["catalog_inventory_status"] != "complete": errors.append(f"{label}: {family} inventory capability is {row['catalog_inventory_status']}")
        if row["acl_capture_status"] not in ("complete", "not_applicable", "not_in_scope"):
            errors.append(f"{label}: {family} ACL capture is {row['acl_capture_status']}")
        if row["effective_check_status"] not in ("complete", "not_applicable", "not_in_scope"):
            errors.append(f"{label}: {family} effective check is {row['effective_check_status']}")
    exclusion_rows = doc.get("exclusion_manifest", {}).get("entries", [])
    for family, row in by_family.items():
        if row["acl_capture_status"] == "not_in_scope" or row["effective_check_status"] == "not_in_scope":
            if not any(e["target_type"] == "object_family" and e["target_identity"] == family for e in exclusion_rows):
                errors.append(f"{label}: {family} marked not_in_scope without a family-level exclusion decision")
    inventory = doc.get("object_inventory", [])
    observed_counts = {family: 0 for family in FAMILIES}
    for item in inventory:
        observed_counts[item["object_type"]] += 1
    for family, row in by_family.items():
        if row["observed_object_count"] != observed_counts[family]:
            errors.append(f"{label}: {family} observed object count does not match inventory")
        if family not in doc.get("scope", {}).get("required_object_families", []):
            if row["acl_capture_status"] != "not_in_scope" or row["effective_check_status"] != "not_in_scope":
                errors.append(f"{label}: out-of-scope family {family} must mark ACL and effective checks not_in_scope")
    inv_keys = set()
    for row in inventory:
        key = (row["object_type"], row["object_identity"])
        if key in inv_keys: errors.append(f"{label}: duplicate inventory identity {key!r}")
        inv_keys.add(key)
        if row["acl_state"] == "unobservable": errors.append(f"{label}: unobservable ACL state for {key!r}")
        if row["object_type"] != "configuration_parameter" and row["acl_state"] == "no_catalog_row_default_semantics":
            errors.append(f"{label}: no_catalog_row_default_semantics is reserved for parameter ACL evidence: {key!r}")
        if row["object_type"] == "configuration_parameter" and row["owner_role"] is not None:
            errors.append(f"{label}: configuration parameter ACL inventory must not invent an owner: {key!r}")
        if row["in_approved_scope"] and row["exclusion_reason"] is not None:
            errors.append(f"{label}: in-scope inventory row has exclusion reason: {key!r}")
        if not row["in_approved_scope"] and not row["exclusion_reason"]:
            errors.append(f"{label}: excluded inventory row lacks reason: {key!r}")
    owners = index_rows(doc.get("object_owners", []), ROW_KEYS["object_owners"], "object_owners", label, errors)
    inventory_by_key = {(r["object_type"], r["object_identity"]): r for r in inventory}
    for key, owner in owners.items():
        family, identity = key
        if key not in inventory_by_key:
            errors.append(f"{label}: owner evidence has no inventory object: {key!r}")
        elif owner["in_approved_scope"] != inventory_by_key[key]["in_approved_scope"]:
            errors.append(f"{label}: owner evidence scope flag differs from inventory: {key!r}")
        if family == "configuration_parameter":
            if owner["owner_role"] is not None or owner["owner_oid"] is not None or owner["owner_name_resolution_status"] != "not_applicable":
                errors.append(f"{label}: configuration parameters must not have owner evidence: {key!r}")
        else:
            oid, name, state = owner["owner_oid"], owner["owner_role"], owner["owner_name_resolution_status"]
            if oid is None:
                if name is not None or state != "not_applicable":
                    errors.append(f"{label}: ownerless object must have null name and not_applicable resolution: {key!r}")
            elif name is None and state != "unresolved":
                errors.append(f"{label}: unresolved owner OID must be marked unresolved: {key!r}")
            elif name is not None and state != "resolved":
                errors.append(f"{label}: resolved owner name must be marked resolved: {key!r}")
    for key, item in inventory_by_key.items():
        if item["object_type"] == "configuration_parameter":
            if item["owner_role"] is not None or item["owner_oid"] is not None:
                errors.append(f"{label}: configuration parameter inventory must not invent an owner: {key!r}")
        elif item["owner_oid"] is not None and item["owner_role"] is None:
            owner = owners.get(key)
            if owner is None or owner["owner_oid"] != item["owner_oid"] or owner["owner_name_resolution_status"] != "unresolved":
                errors.append(f"{label}: unresolved inventory owner lacks matching owner evidence: {key!r}")
        elif item["owner_oid"] is not None and item["owner_role"] is not None:
            owner = owners.get(key)
            if owner is None or owner["owner_oid"] != item["owner_oid"] or owner["owner_role"] != item["owner_role"] or owner["owner_name_resolution_status"] != "resolved":
                errors.append(f"{label}: inventory owner differs from resolved owner evidence: {key!r}")
        elif item["owner_oid"] is None and item["owner_role"] is not None:
            errors.append(f"{label}: inventory owner name cannot exist without owner OID: {key!r}")
    # Default ACLs use role OIDs, but PUBLIC is valid only as a grantee.
    for i, row in enumerate(doc.get("default_acl_entries", [])):
        context = f"default_acl_entries[{i}]"
        if row["creating_role_oid"] == 0:
            errors.append(f"{label}: {context} creating role OID must be a real role OID")
        if row["grantor_oid"] == 0:
            errors.append(f"{label}: {context} grantor OID cannot represent PUBLIC")
        if row["grantee_oid"] == 0 and row["grantee"] not in (None, "PUBLIC"):
            errors.append(f"{label}: {context} grantee OID 0 must be represented as PUBLIC")
        if row["grantee_oid"] != 0 and row["grantee"] == "PUBLIC":
            errors.append(f"{label}: {context} PUBLIC name requires grantee OID 0")
        if row["global_scope"] and row["schema_name"] is not None:
            errors.append(f"{label}: {context} global default ACL must not name a schema")
        if not row["global_scope"] and not row["schema_name"]:
            errors.append(f"{label}: {context} schema-scoped default ACL requires a schema name")
    acl_by_object = {}
    for row in doc.get("acl_entries", []):
        key = (row["object_type"], row["object_identity"])
        acl_by_object.setdefault(key, []).append(row)
        status, grantee, grantor = row["role_resolution_status"], row["grantee"], row["grantor"]
        if row["grantee_oid"] == 0:
            if status not in ("public_grantee", "public_grantee_grantor_unresolved") or grantee not in (None, "PUBLIC"):
                errors.append(f"{label}: grantee OID 0 must be represented as PUBLIC: {key!r}")
        else:
            if status == "public_grantee":
                errors.append(f"{label}: public_grantee status requires grantee OID 0: {key!r}")
            if grantee is None and status not in ("grantee_unresolved", "both_unresolved"):
                errors.append(f"{label}: missing grantee name must be marked unresolved: {key!r}")
            if grantee is not None and status in ("grantee_unresolved", "both_unresolved"):
                errors.append(f"{label}: resolved grantee name conflicts with unresolved status: {key!r}")
        if grantor is None and status not in ("grantor_unresolved", "both_unresolved", "public_grantee_grantor_unresolved"):
            errors.append(f"{label}: missing grantor name must be marked unresolved: {key!r}")
        if grantor is not None and status in ("grantor_unresolved", "both_unresolved", "public_grantee_grantor_unresolved"):
            errors.append(f"{label}: resolved grantor name conflicts with unresolved status: {key!r}")
        if row["grantee_oid"] == 0 and grantor is None and status != "public_grantee_grantor_unresolved":
            errors.append(f"{label}: PUBLIC grantee with unresolved grantor requires distinct combined status: {key!r}")
        if row["grantee_oid"] == 0 and grantor is not None and status != "public_grantee":
            errors.append(f"{label}: PUBLIC grantee with resolved grantor must use public_grantee status: {key!r}")
        if status == "public_grantee_grantor_unresolved" and row["grantee_oid"] != 0:
            errors.append(f"{label}: public_grantee_grantor_unresolved requires grantee OID 0: {key!r}")
        if status == "resolved" and (grantee is None or grantor is None):
            errors.append(f"{label}: resolved ACL role status requires both role names: {key!r}")
    for key in acl_by_object:
        if key not in inventory_by_key:
            errors.append(f"{label}: ACL evidence has no inventory object: {key!r}")
    for key, item in inventory_by_key.items():
        entries = acl_by_object.get(key, [])
        state = item["acl_state"]
        if state == "explicit" and not entries:
            errors.append(f"{label}: explicit ACL state has no ACL rows: {key!r}")
        if state == "not_applicable" and entries:
            errors.append(f"{label}: not_applicable ACL state has ACL rows: {key!r}")
        if state == "null_default" and item["acl_source"] is None:
            errors.append(f"{label}: null_default ACL state requires source provenance: {key!r}")
        if state == "no_catalog_row_default_semantics" and item["object_type"] != "configuration_parameter":
            errors.append(f"{label}: no_catalog_row_default_semantics is reserved for parameters: {key!r}")
        if entries and state != "explicit":
            errors.append(f"{label}: ACL rows require explicit ACL state: {key!r}")
    coverage = doc.get("effective_privilege_coverage", [])
    for row in coverage:
        object_key = (row["object_type"], row["object_identity"])
        inventory_item = inventory_by_key.get(object_key)
        if inventory_item is None:
            errors.append(f"{label}: effective coverage has no matching inventory object: {object_key!r}")
        elif not inventory_item["in_approved_scope"]:
            errors.append(f"{label}: effective coverage references an excluded inventory object: {object_key!r}")
    policy_count = doc.get("effective_privilege_policy_manifest", {}).get("expected_tuple_count")
    if policy_count != len(coverage): errors.append(f"{label}: effective coverage count differs from policy manifest")
    results = index_rows(doc.get("effective_privileges", []), ROW_KEYS["effective_privileges"], "effective_privileges", label, errors)
    coverage_keys = set()
    for row in coverage:
        key = tuple(row[field] for field in ROW_KEYS["effective_privilege_coverage"])
        if key in coverage_keys: errors.append(f"{label}: duplicate effective coverage tuple {key!r}")
        coverage_keys.add(key)
        status = row["evaluation_status"]
        if status in ("unsupported", "unobservable"): errors.append(f"{label}: effective coverage {status}: {key!r}")
        if status == "evaluated":
            if key not in results: errors.append(f"{label}: evaluated tuple has no boolean result: {key!r}")
            elif results[key]["evaluation_method"] != row["evaluation_method"]:
                errors.append(f"{label}: effective result method differs from coverage method: {key!r}")
        if status == "not_applicable":
            if not row["reason"]: errors.append(f"{label}: not_applicable tuple needs reason: {key!r}")
            if key in results: errors.append(f"{label}: not_applicable tuple must not have a boolean result: {key!r}")
    for key in results:
        if key not in coverage_keys: errors.append(f"{label}: result has no declared coverage tuple: {key!r}")
    counts = {family: 0 for family in FAMILIES}
    for row in inventory:
        if not row["in_approved_scope"]: counts[row["object_type"]] += 1
    if doc.get("exclusion_manifest", {}).get("observed_excluded_counts") != counts:
        errors.append(f"{label}: per-family exclusion counts do not match inventory")
    exclusions = doc.get("exclusion_manifest", {}).get("entries", [])
    for row in inventory:
        if not row["in_approved_scope"]:
            family, identity = row["object_type"], row["object_identity"]
            matched = any(e["target_identity"] in (identity, family, "*") for e in exclusions)
            if not matched: errors.append(f"{label}: excluded object lacks reviewed manifest entry: {(family, identity)!r}")
    major = doc.get("engine", {}).get("server_version_num", 0) // 10000
    large = by_family.get("large_object", {})
    if major == 17 and large.get("effective_check_status") == "complete":
        errors.append(f"{label}: PostgreSQL 17 large-object effective check cannot be marked complete without a documented supported inquiry method")

def compare(expected, actual):
    errors = []
    try:
        schema = load(SCHEMA_PATH)
        Draft202012Validator.check_schema(schema)
    except Exception as exc:
        return [f"SCHEMA ERROR: {exc}"]
    validator = Draft202012Validator(schema, format_checker=FormatChecker())
    validate(expected, "expected", validator, errors)
    validate(actual, "actual", validator, errors)
    if errors: return errors
    if expected.get("status") != "approved": errors.append("Expected document status must be approved")
    if actual.get("status") != "snapshot": errors.append("Actual document status must be snapshot")
    if expected.get("format_version") != "2.2" or actual.get("format_version") != "2.2": errors.append("Both documents must use format_version 2.2")
    if expected.get("scope") != actual.get("scope"): errors.append("Scope mismatch")
    ev = expected.get("engine", {}).get("server_version_num")
    av = actual.get("engine", {}).get("server_version_num")
    if isinstance(ev, int) and isinstance(av, int) and ev // 10000 != av // 10000: errors.append("PostgreSQL major-version mismatch")
    else:
        if not isinstance(ev, int) or not isinstance(av, int): errors.append("Engine version number missing or invalid")
    audit_completeness(expected, "expected", errors)
    audit_completeness(actual, "actual", errors)
    for section, fields in ROW_KEYS.items():
        left = index_rows(expected.get(section, []), fields, section, "expected", errors)
        right = index_rows(actual.get(section, []), fields, section, "actual", errors)
        for key in sorted(set(left) - set(right), key=repr): errors.append(f"{section}: expected row missing {key!r}")
        for key in sorted(set(right) - set(left), key=repr): errors.append(f"{section}: unexpected row {key!r}")
        for key in sorted(set(left) & set(right), key=repr):
            a, b = dict(left[key]), dict(right[key])
            if section == "object_inventory":
                a.pop("diagnostic_oid", None); b.pop("diagnostic_oid", None)
            if a != b: errors.append(f"{section}: row mismatch {key!r}")
    for section in ("family_capabilities", "exclusion_manifest", "effective_privilege_policy_manifest", "rls_boundary"):
        if expected.get(section) != actual.get(section): errors.append(f"{section} mismatch")
    return errors

def main():
    if len(sys.argv) != 3:
        print("Usage: python scripts/permission_catalog_v2_2_compare.py approved_expected_v2_2.json actual_snapshot_v2_2.json", file=sys.stderr); return 2
    try: expected, actual = load(sys.argv[1]), load(sys.argv[2])
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"INPUT ERROR: {exc}", file=sys.stderr); return 2
    errors = compare(expected, actual)
    if errors:
        print("FAIL-CLOSED: permission catalog v2.2 comparison did not pass.")
        for error in errors: print("- " + error)
        return 1
    print("PASS: v2.2 permission evidence, family coverage, ACL provenance, effective matrix and exclusions match.")
    print("NOTE: ACL-level results are pre-RLS and do not prove tenant isolation or runtime behavior.")
    return 0

if __name__ == "__main__": raise SystemExit(main())
