#!/usr/bin/env python3
"""Fail-closed comparison of read-only catalog snapshot JSON against an approved manifest.

Usage:
  python3 scripts/schema_catalog_compare.py expected.json actual.json

Expected manifest must have status="approved", format_version=1, and all required
sections. A draft/empty manifest intentionally fails rather than treating missing
expectations as success. No database connection or writes are performed.
"""
import json
import sys
from pathlib import Path

SECTIONS = {
    "relations": ("nspname", "relname"),
    "columns": ("nspname", "relname", "ordinal_position"),
    "constraints": ("nspname", "relname", "conname"),
    "indexes": ("nspname", "table_name", "index_name"),
    "triggers": ("nspname", "table_name", "trigger_name"),
    "policies": ("nspname", "table_name", "policy_name"),
    "functions": ("nspname", "function_name", "identity_arguments"),
    "roles": ("rolname",),
}


def load(path):
    with Path(path).open(encoding="utf-8") as stream:
        document = json.load(stream)
    if not isinstance(document, dict):
        raise ValueError(f"{path}: top-level JSON value must be an object")
    return document


def key(row, fields):
    return tuple(row.get(field) for field in fields)


def compare(expected, actual):
    if not isinstance(expected, dict) or not isinstance(actual, dict):
        return ["Expected manifest and actual snapshot must both be JSON objects."]

    errors = []
    if expected.get("status") != "approved":
        errors.append("Expected manifest is not explicitly approved (status must be 'approved').")
    if expected.get("format_version") != 1 or actual.get("format_version") != 1:
        errors.append("Unsupported or missing format_version; expected version 1.")
    if expected.get("scope") != actual.get("scope"):
        errors.append("Scope mismatch.")

    for section, fields in SECTIONS.items():
        exp_rows = expected.get(section)
        act_rows = actual.get(section)
        if not isinstance(exp_rows, list) or not exp_rows:
            errors.append(f"{section}: expected manifest section is missing or empty.")
            continue
        if not isinstance(act_rows, list):
            errors.append(f"{section}: actual snapshot section is missing or malformed.")
            continue

        exp_map, act_map = {}, {}
        for index, row in enumerate(exp_rows):
            if not isinstance(row, dict):
                errors.append(f"{section}: expected row {index} is not an object.")
                continue
            k = key(row, fields)
            if any(value is None for value in k) or k in exp_map:
                errors.append(f"{section}: invalid or duplicate expected key {k!r}.")
                continue
            exp_map[k] = row

        for index, row in enumerate(act_rows):
            if not isinstance(row, dict):
                errors.append(f"{section}: actual row {index} is not an object.")
                continue
            k = key(row, fields)
            if any(value is None for value in k) or k in act_map:
                errors.append(f"{section}: invalid or duplicate actual key {k!r}.")
                continue
            act_map[k] = row

        for k in sorted(set(exp_map) - set(act_map), key=repr):
            errors.append(f"{section}: missing object {k!r}.")
        for k in sorted(set(act_map) - set(exp_map), key=repr):
            errors.append(f"{section}: unexpected object {k!r}.")
        for k in sorted(set(exp_map) & set(act_map), key=repr):
            if exp_map[k] != act_map[k]:
                errors.append(f"{section}: definition mismatch for {k!r}.")
    return errors


def main():
    if len(sys.argv) != 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        expected, actual = load(sys.argv[1]), load(sys.argv[2])
    except (OSError, json.JSONDecodeError, ValueError) as exc:
        print(f"INPUT ERROR: {exc}", file=sys.stderr)
        return 2
    errors = compare(expected, actual)
    if errors:
        print("FAIL-CLOSED: catalog comparison did not pass.")
        for error in errors:
            print(f"- {error}")
        return 1
    print("PASS: all required catalog sections match the approved manifest.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
