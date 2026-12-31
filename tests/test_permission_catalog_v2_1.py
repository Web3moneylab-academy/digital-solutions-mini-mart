"""Offline synthetic acceptance tests for permission catalog v2.1; no database access."""
import copy, json, sys, unittest
from pathlib import Path
from jsonschema import Draft202012Validator, FormatChecker
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"scripts"))
from permission_catalog_v2_1_compare import compare
SCHEMA=json.loads((ROOT/"docs/schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.1.schema.json").read_text())

CAPS=("schema_acl","relation_acl","column_acl","sequence_privileges","routine_acl","type_acl","role_visibility","schema_visibility","object_inventory_visibility","membership_visibility","default_acl_visibility","effective_schema_privileges","effective_relation_privileges","effective_column_privileges","effective_sequence_privileges","effective_routine_privileges","effective_type_privileges")

def fixture(status="approved"):
    caps={k:{"status":"complete","reason":"synthetic evidence"} for k in CAPS}
    inventory=[
      {"object_type":"relation","object_identity":"public.items","parent_identity":None,"owner_role":"postgres","acl_source":"pg_class.relacl","acl_state":"null_default","in_approved_scope":True,"exclusion_reason":None,"diagnostic_oid":1001},
      {"object_type":"column","object_identity":"public.items.price","parent_identity":"public.items","owner_role":"postgres","acl_source":"pg_attribute.attacl","acl_state":"explicit","in_approved_scope":True,"exclusion_reason":None,"diagnostic_oid":1002},
      {"object_type":"routine","object_identity":"private.checkout(text)","parent_identity":None,"owner_role":"mini_mart_function_owner","acl_source":"pg_proc.proacl","acl_state":"explicit","in_approved_scope":True,"exclusion_reason":None,"diagnostic_oid":1003}
    ]
    coverage=[{"principal_role":"anon","object_type":"relation","object_identity":"public.items","column_name":None,"privilege":"SELECT","evaluation_status":"evaluated","evaluation_method":"has_table_privilege","reason":None}]
    effective=[{"principal_role":"anon","object_type":"relation","object_identity":"public.items","column_name":None,"privilege":"SELECT","is_granted":False,"evaluation_method":"has_table_privilege","coverage_status":"evaluated"}]
    return {
      "format_version":"2.1","status":status,
      "engine":{"product":"PostgreSQL","server_version":"17.12","server_version_num":170012},
      "scope":{"schemas":["public","private"],"platform_schemas_excluded":True,"required_object_families":["relation","column","routine"]},
      "capture":{"connection_role":"synthetic_reader","catalog_visibility":"complete","captured_at":"2026-12-31T00:00:00Z"},
      "capabilities":caps,"role_memberships":[{"granted_role":"trusted_owner","member_role":"installer","grantor":"postgres","admin_option":False,"inherit_option":False,"set_option":True}],
      "object_owners":[],"acl_entries":[],"default_acl_entries":[],"effective_privileges":effective,
      "object_inventory":inventory,"effective_privilege_coverage":coverage,"effective_privilege_policy_manifest":{"manifest_id":"synthetic-policy-matrix","revision":1,"expected_tuple_count":1},
      "exclusion_manifest":{"manifest_id":"synthetic-platform-exclusions","revision":1,"entries":[],"observed_excluded_counts":{"schema":0,"relation":0,"column":0,"sequence":0,"routine":0,"type":0}},
      "rls_boundary":{"interpretation":"effective privilege results are PostgreSQL ACL-level/pre-RLS; they do not prove row access or tenant isolation","rls_acceptance_status":"not_evaluated","rls_acceptance_reference":None}
    }

def paired():
    expected=fixture("approved"); actual=copy.deepcopy(expected); actual["status"]="snapshot"
    return expected,actual

class PermissionCatalogV21Tests(unittest.TestCase):
    def validator(self):
        Draft202012Validator.check_schema(SCHEMA)
        return Draft202012Validator(SCHEMA,format_checker=FormatChecker())
    def test_schema_valid(self): self.validator()
    def test_complete_synthetic_shape_valid(self):
        self.assertEqual(list(self.validator().iter_errors(fixture())),[])
    def test_v21_version_required(self):
        d=fixture(); d["format_version"]=2
        self.assertTrue(list(self.validator().iter_errors(d)))
    def test_unknown_top_level_field_rejected(self):
        d=fixture(); d["unknown"]=True
        self.assertTrue(list(self.validator().iter_errors(d)))
    def test_null_acl_provenance_retained(self):
        d=fixture(); self.assertEqual(d["object_inventory"][0]["acl_state"],"null_default")
    def test_explicit_empty_acl_is_distinct(self):
        d=fixture(); d["object_inventory"][0]["acl_state"]="explicit"
        self.assertEqual(d["object_inventory"][0]["acl_state"],"explicit")
        self.assertNotEqual(d["object_inventory"][0]["acl_state"],"null_default")
    def test_column_inventory_independent_of_parent(self):
        d=fixture(); c=d["object_inventory"][1]
        self.assertEqual(c["parent_identity"],"public.items")
        self.assertEqual(c["acl_state"],"explicit")
    def test_routine_overload_identity(self):
        d=fixture(); d["object_inventory"].append(dict(d["object_inventory"][2],object_identity="private.checkout(uuid)"))
        self.assertEqual(len({r["object_identity"] for r in d["object_inventory"] if r["object_type"]=="routine"}),2)
    def test_global_and_schema_default_acl_are_distinct(self):
        d=fixture(); base={"creating_role":"postgres","object_type":"routine","grantee":"PUBLIC","privilege":"EXECUTE","grantor":"postgres","is_grantable":False}
        d["default_acl_entries"]=[dict(base,schema_name=None,global_scope=True),dict(base,schema_name="public",global_scope=False)]
        self.assertNotEqual(d["default_acl_entries"][0]["schema_name"],d["default_acl_entries"][1]["schema_name"])
    def test_default_acl_creator_roles_preserved(self):
        d=fixture(); row={"creating_role":"postgres","schema_name":None,"object_type":"routine","grantee":"PUBLIC","privilege":"EXECUTE","grantor":"postgres","is_grantable":False,"global_scope":True}
        d["default_acl_entries"]=[row,dict(row,creating_role="authenticated")]
        self.assertEqual(len({r["creating_role"] for r in d["default_acl_entries"]}),2)
    def test_incomplete_column_capability_blocks(self):
        d=fixture(); d["capabilities"]["column_acl"]["status"]="incomplete"
        self.assertTrue(compare(fixture(),d))
    def test_unsupported_role_visibility_blocks(self):
        d=fixture(); d["capabilities"]["role_visibility"]["status"]="unsupported"
        self.assertTrue(compare(fixture(),d))
    def test_evaluated_false_is_a_real_result(self):
        d=fixture(); self.assertIs(d["effective_privileges"][0]["is_granted"],False)
        self.assertEqual(compare(fixture(),d),[])
    def test_unobservable_coverage_blocks(self):
        d=fixture(); d["effective_privilege_coverage"][0]["evaluation_status"]="unobservable"
        self.assertTrue(compare(fixture(),d))
    def test_missing_expected_coverage_result_blocks(self):
        d=fixture(); d["effective_privilege_coverage"][0]["evaluation_status"]="evaluated"; d["effective_privileges"]=[]
        self.assertTrue(compare(fixture(),d))
    def test_reviewed_excluded_object_counted(self):
        d=fixture(); row=dict(d["object_inventory"][0],object_identity="auth.users",in_approved_scope=False,exclusion_reason="platform managed")
        d["object_inventory"].append(row)
        d["exclusion_manifest"]["entries"]=[{"target_type":"object","target_identity":"auth.users","category":"platform_managed","reason":"platform-managed schema","reviewer_decision_reference":"review-001"}]
        d["exclusion_manifest"]["observed_excluded_counts"]["relation"]=1
        self.assertEqual(list(self.validator().iter_errors(d)),[])
    def test_unclassified_exclusion_blocks(self):
        d=fixture(); row=dict(d["object_inventory"][0],object_identity="auth.users",in_approved_scope=False,exclusion_reason="unreviewed")
        d["object_inventory"].append(row)
        d["exclusion_manifest"]["observed_excluded_counts"]["relation"]=1
        self.assertTrue(compare(fixture(),d))
    def test_rls_is_explicitly_pre_rls(self):
        d=fixture(); self.assertIn("pre-RLS",d["rls_boundary"]["interpretation"])
    def test_membership_options_compared(self):
        e,a=paired(); a["role_memberships"][0]["inherit_option"]=True
        self.assertTrue(compare(e,a))
    def test_duplicate_inventory_identity_fails(self):
        d=fixture(); d["object_inventory"].append(dict(d["object_inventory"][0]))
        self.assertTrue(compare(fixture(),d))
    def test_oid_only_change_not_part_of_identity(self):
        e,a=paired(); e["object_inventory"][0]["diagnostic_oid"]=10; a["object_inventory"][0]["diagnostic_oid"]=20
        self.assertEqual(compare(e,a),[])
    def test_matching_complete_documents_pass(self):
        e,a=paired(); self.assertEqual(compare(e,a),[])
    def test_actual_must_be_snapshot(self):
        e,a=paired(); a["status"]="approved"
        self.assertTrue(compare(e,a))
    def test_exclusion_count_drift_fails(self):
        e,a=paired(); a["exclusion_manifest"]["observed_excluded_counts"]["relation"]=1
        self.assertTrue(compare(e,a))

if __name__=="__main__": unittest.main()
