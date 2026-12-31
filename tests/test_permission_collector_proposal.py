"""Static guardrails for the PostgreSQL 17 collector proposal.

These tests do not parse PostgreSQL grammar, connect to a database, or prove
that the queries execute on Supabase. They only guard the review-only artifact
against obvious write statements and required documentation regressions.
"""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL_PATH = ROOT / "docs/sql/REUSABLE-KIT-PERMISSION-COLLECTOR-V2.1-READ-ONLY-PROPOSAL.sql"


def strip_comments(source: str) -> str:
    source = re.sub(r"/\*[\s\S]*?\*/", "", source)
    return re.sub(r"--[^\n]*", "", source)


def sql_statements(source: str) -> list[str]:
    return [part.strip() for part in strip_comments(source).split(";") if part.strip()]


class CollectorProposalStaticTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = SQL_PATH.read_text(encoding="utf-8")
        cls.statements = sql_statements(cls.source)

    def test_every_statement_is_select_or_with(self):
        self.assertGreaterEqual(len(self.statements), 15)
        for number, statement in enumerate(self.statements, start=1):
            first_token = re.match(r"[A-Za-z]+", statement)
            self.assertIsNotNone(first_token, f"statement {number} has no SQL verb")
            self.assertIn(
                first_token.group(0).upper(),
                {"SELECT", "WITH"},
                f"statement {number} is not read-only",
            )

    def test_role_lookup_joins_are_not_malformed_or_row_dropping(self):
        self.assertNotRegex(self.source, r"\\b(?:LEFT\\s+){2,}JOIN\\b")
        self.assertNotRegex(self.source, r"(?m)^\\s*JOIN pg_catalog\\.pg_roles AS (?:owner_role|grantor)\\b")

    def test_no_mutating_sql_verbs(self):
        # Search statement-leading verbs, not privilege names such as CREATE
        # (a legitimate schema privilege returned by a SELECT).
        forbidden = {
            "CREATE", "ALTER", "DROP", "GRANT", "REVOKE", "INSERT",
            "UPDATE", "DELETE", "TRUNCATE", "MERGE", "CALL", "DO",
            "COPY", "VACUUM", "ANALYZE", "REFRESH",
        }
        for number, statement in enumerate(self.statements, start=1):
            first_token = re.match(r"[A-Za-z]+", statement)
            self.assertIsNotNone(first_token, f"statement {number} has no SQL verb")
            self.assertNotIn(
                first_token.group(0).upper(),
                forbidden,
                f"statement {number} starts with a mutating verb",
            )

    def test_pg17_membership_options_are_collected(self):
        self.assertIn("m.admin_option", self.source)
        self.assertIn("m.inherit_option", self.source)
        self.assertIn("m.set_option", self.source)

    def test_acl_null_provenance_is_explicit(self):
        for acl_column in ("n.nspacl", "c.relacl", "a.attacl", "p.proacl", "t.typacl"):
            self.assertIn(f"{acl_column} IS NULL", self.source)

    def test_null_acls_expand_hardwired_defaults_with_provenance(self):
        for acl_default_type in ("'n'", "'c'", "'f'", "'T'"):
            self.assertIn(f"pg_catalog.acldefault({acl_default_type}", self.source)
        self.assertIn("THEN 's' ELSE 'r' END", self.source)
        self.assertIn("CASE WHEN c.relkind = 'S' THEN 's' ELSE 'r' END", self.source)
        self.assertIn("'hardwired_default'", self.source)
        self.assertIn("'object_acl'", self.source)
        self.assertGreaterEqual(self.source.count("COALESCE("), 5)

    def test_effective_privilege_probes_are_separate_by_family(self):
        for function_name in (
            "has_schema_privilege",
            "has_table_privilege",
            "has_column_privilege",
            "has_sequence_privilege",
            "has_function_privilege",
            "has_type_privilege",
        ):
            self.assertIn(function_name, self.source)

    def test_type_identity_is_schema_qualified_and_routine_text_is_diagnostic(self):
        self.assertIn("current_setting('search_path') AS capture_search_path", self.source)
        self.assertIn("format('%I.%I', n.nspname, t.typname) AS object_identity", self.source)
        self.assertIn("AS diagnostic_formatted_type", self.source)
        self.assertIn("AS diagnostic_identity_arguments", self.source)
        self.assertEqual(self.source.count("AS diagnostic_display_identity"), 3)
        self.assertNotIn("AS object_identity,\n  'routine' AS object_type", self.source)
        self.assertIn("must be normalized from", self.source)
        self.assertIn("NOT yet the canonical cross-installation routine identity", self.source)

    def test_role_name_resolution_never_drops_catalog_or_acl_rows(self):
        self.assertGreaterEqual(self.source.count("LEFT JOIN pg_catalog.pg_roles AS owner_role"), 5)
        self.assertGreaterEqual(self.source.count("owner_name_resolution_status"), 5)
        self.assertNotIn("\nJOIN pg_catalog.pg_roles AS owner_role", self.source)
        self.assertIn("LEFT JOIN pg_catalog.pg_roles AS grantor", self.source)
        self.assertIn("LEFT JOIN pg_catalog.pg_roles AS creator", self.source)
        self.assertIn("x.grantee AS grantee_oid", self.source)
        self.assertIn("x.grantor AS grantor_oid", self.source)
        self.assertIn("role_resolution_status", self.source)
        self.assertNotIn("\\nJOIN pg_catalog.pg_roles AS owner_role", self.source)
        self.assertNotIn("\nJOIN pg_catalog.pg_roles AS grantor", self.source)

    def test_type_probe_uses_declared_target_alias(self):
        q19 = self.source.split("-- Q19.", 1)[1].split("Known limits", 1)[0]
        self.assertIn("format('%I.%I', t.nspname, t.typname) AS object_identity", q19)
        self.assertNotIn("format('%I.%I', n.nspname, t.typname)", q19)

    def test_catalog_visibility_is_not_search_path_visibility(self):
        self.assertIn("search_path name", self.source)
        self.assertIn("hosted platform exposes every row needed by the inventory", self.source)
        self.assertIn("do not measure catalog row visibility", self.source)

    def test_uncovered_acl_families_are_explicitly_documented(self):
        for catalog_family in (
            "pg_database.datacl",
            "pg_largeobject_metadata.lomacl",
            "pg_foreign_data_wrapper.fdwacl",
            "pg_foreign_server.srvacl",
            "pg_language.lanacl",
            "pg_tablespace.spcacl",
            "pg_parameter_acl",
        ):
            self.assertIn(catalog_family, self.source)
        self.assertIn("absence from Q0-Q19 is not evidence of zero", self.source)

    def test_review_only_and_pre_rls_limits_are_documented(self):
        self.assertIn("NOT APPROVED FOR EXECUTION", self.source)
        self.assertIn("pre-RLS", self.source)
        self.assertIn("visibility", self.source.lower())


if __name__ == "__main__":
    unittest.main()
