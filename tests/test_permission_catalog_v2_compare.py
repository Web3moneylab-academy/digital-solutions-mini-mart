"""Synthetic tests for the v2 permission catalog comparator; no DB access."""
import copy
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from permission_catalog_v2_compare import compare
from test_permission_catalog_v2_schema import complete_approved_fixture, load_json, SCHEMA_PATH

SCHEMA = load_json(SCHEMA_PATH)


def pair():
    expected = complete_approved_fixture()
    actual = copy.deepcopy(expected)
    actual["status"] = "snapshot"
    return expected, actual


class PermissionCatalogV2ComparatorTests(unittest.TestCase):
    def test_matching_complete_v2_documents_pass(self):
        expected, actual = pair()
        self.assertEqual(compare(expected, actual, SCHEMA), [])

    def test_draft_expected_manifest_fails(self):
        expected, actual = pair()
        expected["status"] = "draft"
        self.assertTrue(any("status must be 'approved'" in e for e in compare(expected, actual, SCHEMA)))

    def test_actual_must_be_snapshot(self):
        expected, actual = pair()
        actual["status"] = "draft"
        self.assertTrue(any("status must be 'snapshot'" in e for e in compare(expected, actual, SCHEMA)))

    def test_format_version_mismatch_fails(self):
        expected, actual = pair()
        actual["format_version"] = 1
        self.assertTrue(compare(expected, actual, SCHEMA))

    def test_scope_mismatch_fails(self):
        expected, actual = pair()
        actual["scope"]["schemas"] = ["public"]
        self.assertTrue(any("Scope mismatch" in e for e in compare(expected, actual, SCHEMA)))

    def test_postgresql_major_version_mismatch_fails(self):
        expected, actual = pair()
        actual["engine"]["server_version_num"] = 160000
        self.assertTrue(any("major-version mismatch" in e for e in compare(expected, actual, SCHEMA)))

    def test_incomplete_capture_visibility_fails(self):
        expected, actual = pair()
        actual["capture"]["catalog_visibility"] = "incomplete"
        self.assertTrue(any("visibility must be complete" in e for e in compare(expected, actual, SCHEMA)))

    def test_incomplete_capability_fails(self):
        expected, actual = pair()
        actual["capabilities"]["raw_acl_entries"]["status"] = "incomplete"
        self.assertTrue(any("raw_acl_entries is not complete" in e for e in compare(expected, actual, SCHEMA)))

    def test_unsupported_capability_fails(self):
        expected, actual = pair()
        actual["capabilities"]["role_membership_options"]["status"] = "unsupported"
        self.assertTrue(any("role_membership_options is not complete" in e for e in compare(expected, actual, SCHEMA)))

    def test_duplicate_membership_key_fails(self):
        expected, actual = pair()
        membership = {
            "granted_role": "mini_mart_function_owner",
            "member_role": "installer",
            "grantor": "postgres",
            "admin_option": False,
            "inherit_option": False,
            "set_option": True
        }
        actual["role_memberships"] = [membership, dict(membership)]
        self.assertTrue(any("duplicate actual key" in e for e in compare(expected, actual, SCHEMA)))

    def test_membership_inherit_set_and_admin_options_are_compared(self):
        expected, actual = pair()
        expected["role_memberships"] = [{
            "granted_role": "trusted_owner", "member_role": "installer",
            "grantor": "postgres", "admin_option": False,
            "inherit_option": False, "set_option": True
        }]
        actual["role_memberships"] = [dict(expected["role_memberships"][0], inherit_option=True)]
        self.assertTrue(any("definition/permission mismatch" in e for e in compare(expected, actual, SCHEMA)))

    def test_duplicate_acl_key_fails(self):
        expected, actual = pair()
        actual["acl_entries"] = [{
            "object_type": "function", "object_identity": "private.f()",
            "privilege": "EXECUTE", "grantee": "PUBLIC", "grantor": "postgres",
            "is_grantable": False, "source_acl": "object_acl", "column_name": None
        }] * 2
        self.assertTrue(any("duplicate actual key" in e for e in compare(expected, actual, SCHEMA)))

    def test_grant_option_difference_fails(self):
        expected, actual = pair()
        row = {
            "object_type": "schema", "object_identity": "public",
            "privilege": "CREATE", "grantee": "authenticated", "grantor": "postgres",
            "is_grantable": False, "source_acl": "object_acl", "column_name": None
        }
        expected["acl_entries"] = [row]
        actual["acl_entries"] = [dict(row, is_grantable=True)]
        errors = compare(expected, actual, SCHEMA)
        self.assertTrue(any("definition/permission mismatch" in e for e in errors))

    def test_default_acl_creating_role_is_part_of_key(self):
        expected, actual = pair()
        row = {
            "creating_role": "postgres", "schema_name": None, "object_type": "function",
            "grantee": "PUBLIC", "privilege": "EXECUTE", "grantor": "postgres",
            "is_grantable": False, "global_scope": True
        }
        expected["default_acl_entries"] = [row]
        actual["default_acl_entries"] = [dict(row, creating_role="authenticated")]
        errors = compare(expected, actual, SCHEMA)
        self.assertTrue(any("missing from snapshot" in e for e in errors))
        self.assertTrue(any("unexpected permission/object" in e for e in errors))

    def test_default_acl_grant_option_difference_fails(self):
        expected, actual = pair()
        row = {
            "creating_role": "postgres", "schema_name": None, "object_type": "function",
            "grantee": "PUBLIC", "privilege": "EXECUTE", "grantor": "postgres",
            "is_grantable": False, "global_scope": True
        }
        expected["default_acl_entries"] = [row]
        actual["default_acl_entries"] = [dict(row, is_grantable=True)]
        errors = compare(expected, actual, SCHEMA)
        self.assertTrue(any("definition/permission mismatch" in e for e in errors))

    def test_column_level_grant_is_distinct(self):
        expected, actual = pair()
        row = {
            "object_type": "table", "object_identity": "public.customers",
            "privilege": "UPDATE", "grantee": "authenticated", "grantor": "postgres",
            "is_grantable": False, "source_acl": "object_acl", "column_name": "phone"
        }
        expected["acl_entries"] = [row]
        actual["acl_entries"] = [dict(row, column_name="email")]
        self.assertTrue(any("missing from snapshot" in e for e in compare(expected, actual, SCHEMA)))

    def test_effective_privilege_difference_fails(self):
        expected, actual = pair()
        row = {
            "principal_role": "anon", "object_type": "table",
            "object_identity": "public.products", "column_name": None,
            "privilege": "SELECT", "is_granted": False,
            "evaluation_method": "has_table_privilege", "coverage_status": "complete"
        }
        expected["effective_privileges"] = [row]
        actual["effective_privileges"] = [dict(row, is_granted=True)]
        self.assertTrue(any("definition/permission mismatch" in e for e in compare(expected, actual, SCHEMA)))

    def test_object_owner_change_fails(self):
        expected, actual = pair()
        row = {
            "object_type": "function", "schema_name": "private",
            "object_name": "create_business", "identity_arguments": "text",
            "owner_role": "mini_mart_function_owner", "in_approved_scope": True
        }
        expected["object_owners"] = [row]
        actual["object_owners"] = [dict(row, owner_role="postgres")]
        self.assertTrue(any("definition/permission mismatch" in e for e in compare(expected, actual, SCHEMA)))

    def test_missing_section_fails_schema_validation(self):
        expected, actual = pair()
        del actual["acl_entries"]
        self.assertTrue(any("schema validation failed" in e for e in compare(expected, actual, SCHEMA)))

    def test_unknown_fields_fail_schema_validation(self):
        expected, actual = pair()
        actual["acl_entries"] = [{
            "object_type": "function", "object_identity": "private.f()",
            "privilege": "EXECUTE", "grantee": "PUBLIC", "grantor": "postgres",
            "is_grantable": False, "source_acl": "object_acl", "column_name": None,
            "unreviewed": True
        }]
        self.assertTrue(any("schema validation failed" in e for e in compare(expected, actual, SCHEMA)))

    def test_non_object_input_fails(self):
        self.assertTrue(compare([], {}, SCHEMA))


if __name__ == "__main__":
    unittest.main()
