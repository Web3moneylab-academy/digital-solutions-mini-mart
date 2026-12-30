"""Unit tests for the fail-closed schema catalog comparator.

Synthetic fixtures only: no database or external service is contacted.
"""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from schema_catalog_compare import compare


def sample_document():
    return {
        "format_version": 1,
        "scope": {"schemas": ["public", "private"], "platform_schemas_excluded": True},
        "relations": [{"nspname": "public", "relname": "products", "relkind": "r"}],
        "columns": [{"nspname": "public", "relname": "products", "ordinal_position": 1,
                     "column_name": "id", "data_type": "uuid"}],
        "constraints": [{"nspname": "public", "relname": "products",
                         "conname": "products_pkey", "definition": "PRIMARY KEY (id)"}],
        "indexes": [{"nspname": "public", "table_name": "products",
                     "index_name": "products_pkey", "definition": "CREATE UNIQUE INDEX"}],
        "triggers": [{"nspname": "public", "table_name": "products",
                      "trigger_name": "products_touch_updated_at", "enabled_state": "O"}],
        "policies": [{"nspname": "public", "table_name": "products",
                      "policy_name": "products_member_select", "command": "r"}],
        "functions": [{"nspname": "private", "function_name": "can_access_business",
                       "identity_arguments": "p_business_id uuid", "security_definer": True}],
        "roles": [{"rolname": "mini_mart_function_owner", "rolcanlogin": False,
                   "rolbypassrls": False}],
    }


def approved_pair():
    expected = sample_document()
    expected["status"] = "approved"
    return expected, sample_document()


class CatalogComparatorTests(unittest.TestCase):
    def test_approved_matching_manifest_passes(self):
        expected, actual = approved_pair()
        self.assertEqual(compare(expected, actual), [])

    def test_draft_manifest_fails_closed(self):
        expected, actual = approved_pair()
        expected["status"] = "draft"
        self.assertTrue(any("not explicitly approved" in e for e in compare(expected, actual)))

    def test_missing_object_fails(self):
        expected, actual = approved_pair()
        actual["relations"] = []
        self.assertTrue(any("missing object" in e for e in compare(expected, actual)))

    def test_unexpected_object_fails(self):
        expected, actual = approved_pair()
        actual["relations"].append({"nspname": "public", "relname": "unexpected_table", "relkind": "r"})
        self.assertTrue(any("unexpected object" in e for e in compare(expected, actual)))

    def test_definition_mismatch_fails(self):
        expected, actual = approved_pair()
        actual["columns"][0]["data_type"] = "text"
        self.assertTrue(any("definition mismatch" in e for e in compare(expected, actual)))

    def test_duplicate_keys_fail(self):
        expected, actual = approved_pair()
        actual["relations"].append(dict(actual["relations"][0]))
        self.assertTrue(any("duplicate actual key" in e for e in compare(expected, actual)))

    def test_duplicate_expected_keys_fail(self):
        expected, actual = approved_pair()
        expected["relations"].append(dict(expected["relations"][0]))
        self.assertTrue(any("duplicate expected key" in e for e in compare(expected, actual)))

    def test_missing_required_section_fails(self):
        expected, actual = approved_pair()
        del expected["policies"]
        self.assertTrue(any("policies: expected manifest section" in e for e in compare(expected, actual)))

    def test_missing_actual_section_fails(self):
        expected, actual = approved_pair()
        del actual["policies"]
        self.assertTrue(any("policies: actual snapshot section" in e for e in compare(expected, actual)))

    def test_format_version_and_scope_mismatch_fail(self):
        expected, actual = approved_pair()
        actual["format_version"] = 2
        actual["scope"] = {"schemas": ["public"]}
        errors = compare(expected, actual)
        self.assertTrue(any("format_version" in e for e in errors))
        self.assertTrue(any("Scope mismatch" in e for e in errors))

    def test_missing_key_fields_fail(self):
        expected, actual = approved_pair()
        actual["roles"][0].pop("rolname")
        self.assertTrue(any("invalid or duplicate actual key" in e for e in compare(expected, actual)))

    def test_non_object_rows_fail_cleanly(self):
        expected, actual = approved_pair()
        actual["relations"].append("not-an-object")
        self.assertTrue(any("actual row 1 is not an object" in e for e in compare(expected, actual)))

    def test_non_object_documents_fail_cleanly(self):
        self.assertTrue(compare([], {})[0].startswith("Expected manifest and actual snapshot"))


if __name__ == "__main__":
    unittest.main()
