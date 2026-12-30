"""Synthetic tests for the proposed v2 permission catalog JSON Schema.

These tests validate document shape and the approval completeness gate only.
They do not validate live database permissions or certify tenant isolation.
"""
import copy
import json
import unittest
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = ROOT / "docs" / "schemas" / "REUSABLE-KIT-PERMISSION-CATALOG-V2.schema.json"
DRAFT_PATH = ROOT / "docs" / "REUSABLE-KIT-PERMISSION-CATALOG-V2-DRAFT.json"


def load_json(path):
    with path.open(encoding="utf-8") as stream:
        return json.load(stream)


def validator():
    schema = load_json(SCHEMA_PATH)
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema, format_checker=FormatChecker())


def complete_approved_fixture():
    document = load_json(DRAFT_PATH)
    document["status"] = "approved"
    document["capture"]["catalog_visibility"] = "complete"
    for capability in document["capabilities"].values():
        capability["status"] = "complete"
        capability["reason"] = "Synthetic test evidence only"
    return document


class PermissionCatalogV2SchemaTests(unittest.TestCase):
    def test_schema_is_valid_draft_2020_12(self):
        schema = load_json(SCHEMA_PATH)
        Draft202012Validator.check_schema(schema)

    def test_deliberately_incomplete_draft_fixture_has_valid_shape(self):
        document = load_json(DRAFT_PATH)
        self.assertEqual(document["status"], "draft")
        self.assertTrue(list(validator().iter_errors(document)) == [])

    def test_draft_fixture_cannot_be_promoted_while_incomplete(self):
        document = load_json(DRAFT_PATH)
        document["status"] = "approved"
        errors = list(validator().iter_errors(document))
        self.assertTrue(errors, "Approval must fail while visibility/capabilities are incomplete")

    def test_complete_synthetic_approved_document_passes_shape_gate(self):
        document = complete_approved_fixture()
        self.assertEqual(list(validator().iter_errors(document)), [])

    def test_missing_required_section_fails(self):
        document = complete_approved_fixture()
        del document["acl_entries"]
        self.assertTrue(list(validator().iter_errors(document)))

    def test_unknown_top_level_property_fails(self):
        document = complete_approved_fixture()
        document["unreviewed_extension"] = True
        self.assertTrue(list(validator().iter_errors(document)))

    def test_unsupported_format_version_fails(self):
        document = complete_approved_fixture()
        document["format_version"] = 1
        self.assertTrue(list(validator().iter_errors(document)))

    def test_membership_row_requires_inherit_and_set_options(self):
        document = complete_approved_fixture()
        document["role_memberships"] = [{
            "granted_role": "authenticated",
            "member_role": "mini_mart_function_owner",
            "grantor": "postgres",
            "admin_option": False
        }]
        self.assertTrue(list(validator().iter_errors(document)))

    def test_membership_option_must_be_boolean(self):
        document = complete_approved_fixture()
        document["role_memberships"] = [{
            "granted_role": "authenticated",
            "member_role": "mini_mart_function_owner",
            "grantor": "postgres",
            "admin_option": False,
            "inherit_option": "yes",
            "set_option": True
        }]
        self.assertTrue(list(validator().iter_errors(document)))

    def test_invalid_capture_timestamp_fails_format_check(self):
        document = complete_approved_fixture()
        document["capture"]["captured_at"] = "not-a-timestamp"
        self.assertTrue(list(validator().iter_errors(document)))

    def test_approved_document_with_incomplete_acl_capability_fails(self):
        document = complete_approved_fixture()
        document["capabilities"]["raw_acl_entries"]["status"] = "incomplete"
        self.assertTrue(list(validator().iter_errors(document)))

    def test_approved_document_with_incomplete_catalog_visibility_fails(self):
        document = complete_approved_fixture()
        document["capture"]["catalog_visibility"] = "pending_review"
        self.assertTrue(list(validator().iter_errors(document)))

    def test_approved_document_with_unsupported_membership_capability_fails(self):
        document = complete_approved_fixture()
        document["capabilities"]["role_membership_options"]["status"] = "unsupported"
        self.assertTrue(list(validator().iter_errors(document)))

    def test_every_required_capability_must_be_complete_for_approval(self):
        base = complete_approved_fixture()
        for capability_name in base["capabilities"]:
            with self.subTest(capability=capability_name):
                document = copy.deepcopy(base)
                document["capabilities"][capability_name]["status"] = "incomplete"
                self.assertTrue(list(validator().iter_errors(document)))


if __name__ == "__main__":
    unittest.main()
