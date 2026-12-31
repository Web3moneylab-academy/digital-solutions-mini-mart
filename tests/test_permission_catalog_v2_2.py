"""Synthetic/offline v2.2 contract tests. Never connects to Supabase."""
import copy, json, sys, unittest
from pathlib import Path
from jsonschema import Draft202012Validator, FormatChecker
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from permission_catalog_v2_2_compare import compare, FAMILIES
SCHEMA = json.loads((ROOT / "docs/schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.2.schema.json").read_text())
INTERPRETATION = "effective privilege results are PostgreSQL ACL-level/pre-RLS; they do not prove row access or tenant isolation"

def fixture(status="approved"):
    capabilities = []
    for family in FAMILIES:
        in_scope = family == "configuration_parameter"
        acl = "complete" if in_scope else "not_in_scope"
        effective = "complete" if in_scope else "not_in_scope"
        count = 2 if in_scope else 0
        capabilities.append({"family": family, "catalog_inventory_status": "complete", "observed_object_count": count, "acl_capture_status": acl, "effective_check_status": effective, "reason": "synthetic parameter family" if in_scope else "family excluded from synthetic application baseline"})
    inventory = [
      {"object_type":"configuration_parameter","object_identity":"parameter.max_connections","parent_identity":None,"owner_role":None,"owner_oid":None,"acl_source":"pg_parameter_acl.paracl","acl_state":"explicit","in_approved_scope":True,"exclusion_reason":None,"diagnostic_oid":None},
      {"object_type":"configuration_parameter","object_identity":"parameter.work_mem","parent_identity":None,"owner_role":None,"owner_oid":None,"acl_source":"pg_parameter_acl lookup","acl_state":"no_catalog_row_default_semantics","in_approved_scope":True,"exclusion_reason":None,"diagnostic_oid":None}
    ]
    coverage = [
      {"principal_role":"anon","object_type":"configuration_parameter","object_identity":"parameter.max_connections","column_name":None,"privilege":"SET","evaluation_status":"evaluated","evaluation_method":"has_parameter_privilege","reason":None},
      {"principal_role":"anon","object_type":"configuration_parameter","object_identity":"parameter.work_mem","column_name":None,"privilege":"SET","evaluation_status":"evaluated","evaluation_method":"has_parameter_privilege","reason":None}
    ]
    effective = [
      {"principal_role":"anon","object_type":"configuration_parameter","object_identity":"parameter.max_connections","column_name":None,"privilege":"SET","is_granted":False,"evaluation_method":"has_parameter_privilege","coverage_status":"evaluated"},
      {"principal_role":"anon","object_type":"configuration_parameter","object_identity":"parameter.work_mem","column_name":None,"privilege":"SET","is_granted":True,"evaluation_method":"has_parameter_privilege","coverage_status":"evaluated"}
    ]
    return {
      "format_version":"2.2","status":status,
      "engine":{"product":"PostgreSQL","server_version":"17.12","server_version_num":170012},
      "scope":{"schemas":["public","private"],"platform_schemas_excluded":True,"required_object_families":["configuration_parameter"],"parameter_names":["max_connections","work_mem"]},
      "capture":{"connection_role":"synthetic_reader","catalog_visibility":"complete","captured_at":"2026-12-31T00:00:00Z","catalog_visibility_basis":"synthetic complete catalog fixture"},
      "family_capabilities":capabilities,"role_memberships":[],"object_inventory":inventory,"object_owners":[],
      "acl_entries":[{"object_type":"configuration_parameter","object_identity":"parameter.max_connections","privilege":"SET","grantee":None,"grantee_oid":0,"grantor":"postgres","grantor_oid":10,"role_resolution_status":"public_grantee","is_grantable":False,"source_acl":"pg_parameter_acl.paracl","column_name":None}],
      "default_acl_entries":[],"effective_privilege_coverage":coverage,"effective_privileges":effective,
      "exclusion_manifest":{"manifest_id":"synthetic-exclusions","revision":1,"entries":[{"target_type":"object_family","target_identity":f,"category":"unsupported_by_postgresql_version" if f == "large_object" else "outside_approved_application_scope","reason":"excluded from synthetic application baseline","reviewer_decision_reference":"synthetic-review-1"} for f in FAMILIES if f != "configuration_parameter"],"observed_excluded_counts":{f:0 for f in FAMILIES}},
      "effective_privilege_policy_manifest":{"manifest_id":"synthetic-parameter-matrix","revision":1,"expected_tuple_count":2},
      "rls_boundary":{"interpretation":INTERPRETATION,"rls_acceptance_status":"not_evaluated","rls_acceptance_reference":None}
    }

class PermissionCatalogV22Tests(unittest.TestCase):
    def validator(self):
        Draft202012Validator.check_schema(SCHEMA)
        return Draft202012Validator(SCHEMA, format_checker=FormatChecker())
    def test_schema_is_valid(self): self.validator()
    def test_synthetic_v22_document_validates(self): self.assertEqual(list(self.validator().iter_errors(fixture())), [])
    def test_unknown_top_level_field_rejected(self):
        d=fixture(); d["unexpected"]=True; self.assertTrue(list(self.validator().iter_errors(d)))
    def test_all_thirteen_families_required_by_fixture(self): self.assertEqual(set(r["family"] for r in fixture()["family_capabilities"]), set(FAMILIES))
    def test_public_acl_oid_zero_is_preserved(self):
        row=fixture()["acl_entries"][0]; self.assertEqual(row["grantee_oid"],0); self.assertEqual(row["role_resolution_status"],"public_grantee")
    def test_parameter_without_catalog_acl_row_is_not_empty_access_claim(self):
        row=next(r for r in fixture()["object_inventory"] if r["object_identity"].endswith("work_mem"))
        self.assertEqual(row["acl_state"],"no_catalog_row_default_semantics"); self.assertIsNone(row["owner_role"])
    def test_large_object_effective_check_not_falsely_complete_on_pg17(self):
        d=fixture(); row=next(r for r in d["family_capabilities"] if r["family"]=="large_object")
        row["effective_check_status"]="complete"
        self.assertTrue(any("large-object effective check cannot be marked complete" in e for e in compare(fixture(), d)))
    def test_duplicate_family_capability_fails_comparator(self):
        d=fixture(); d["family_capabilities"].append(copy.deepcopy(d["family_capabilities"][0]))
        self.assertTrue(any("duplicate family capability" in e for e in compare(fixture(), d)))
    def test_missing_boolean_result_fails(self):
        d=fixture(); d["effective_privileges"].pop()
        self.assertTrue(any("evaluated tuple has no boolean result" in e for e in compare(fixture(), d)))
    def test_unsupported_coverage_fails_closed(self):
        d=fixture("snapshot"); d["effective_privilege_coverage"][0]["evaluation_status"]="unsupported"
        self.assertTrue(any("effective coverage unsupported" in e for e in compare(fixture(), d)))
    def test_acl_oid_resolution_does_not_drop_source_row(self):
        d=fixture(); d["acl_entries"][0]["grantee_oid"]=12345; d["acl_entries"][0]["grantee"]=None; d["acl_entries"][0]["role_resolution_status"]="grantee_unresolved"
        self.assertEqual(len(d["acl_entries"]),1); self.assertEqual(d["acl_entries"][0]["grantee_oid"],12345)
    def test_actual_must_be_snapshot(self):
        d=fixture("approved"); self.assertTrue(any("Actual document status must be snapshot" in e for e in compare(fixture(), d)))
    def test_pre_rls_boundary_is_fixed(self):
        d=fixture(); self.assertIn("pre-RLS", d["rls_boundary"]["interpretation"])

    def test_parameter_owner_evidence_is_rejected(self):
        d=fixture()
        d["object_owners"].append({"object_type":"configuration_parameter","object_identity":"parameter.max_connections","owner_role":"postgres","owner_oid":10,"owner_name_resolution_status":"resolved","in_approved_scope":True})
        self.assertTrue(any("configuration parameters must not have owner evidence" in e for e in compare(d, d)))
    def test_explicit_acl_without_acl_rows_is_rejected(self):
        d=fixture(); d["acl_entries"]=[]
        self.assertTrue(any("explicit ACL state has no ACL rows" in e for e in compare(d, d)))
    def test_acl_evidence_without_inventory_object_is_rejected(self):
        d=fixture(); d["acl_entries"][0]["object_identity"]="parameter.orphan"
        self.assertTrue(any("ACL evidence has no inventory object" in e for e in compare(d, d)))
    def test_acl_rows_require_explicit_provenance(self):
        d=fixture(); d["object_inventory"][0]["acl_state"]="null_default"
        self.assertTrue(any("ACL rows require explicit ACL state" in e for e in compare(d, d)))
    def test_acl_role_resolution_status_must_match_names(self):
        d=fixture(); row=d["acl_entries"][0]
        row["grantee_oid"]=12345; row["grantee"]="anon"
        row["role_resolution_status"]="grantee_unresolved"
        self.assertTrue(any("resolved grantee name conflicts with unresolved status" in e for e in compare(d, d)))
    def test_parameter_inventory_cannot_claim_an_owner_oid(self):
        d=fixture(); d["object_inventory"][0]["owner_oid"]=10
        self.assertTrue(any("configuration parameter inventory must not invent an owner" in e for e in compare(d, d)))
    def test_inventory_owner_name_without_oid_is_rejected(self):
        d=fixture()
        d["object_inventory"].append({"object_type":"relation","object_identity":"public.sample","parent_identity":"public","owner_role":"postgres","owner_oid":None,"acl_source":None,"acl_state":"not_applicable","in_approved_scope":False,"exclusion_reason":"synthetic excluded object","diagnostic_oid":None})
        d["object_owners"].append({"object_type":"relation","object_identity":"public.sample","owner_role":"postgres","owner_oid":None,"owner_name_resolution_status":"not_applicable","in_approved_scope":False})
        next(r for r in d["family_capabilities"] if r["family"]=="relation")["observed_object_count"]=1
        d["exclusion_manifest"]["observed_excluded_counts"]["relation"]=1
        d["exclusion_manifest"]["entries"].append({"target_type":"object","target_identity":"public.sample","category":"outside_approved_application_scope","reason":"synthetic excluded object","reviewer_decision_reference":"synthetic-review-2"})
        self.assertTrue(any("inventory owner name cannot exist without owner OID" in e for e in compare(d, d)))
    def test_public_grantee_with_unresolved_grantor_has_distinct_status(self):
        d=fixture(); row=d["acl_entries"][0]; row["grantor"]=None
        row["role_resolution_status"]="public_grantee_grantor_unresolved"
        errors=compare(d, d)
        self.assertFalse(any("missing grantor name must be marked unresolved" in e for e in errors))
        self.assertFalse(any("grantee OID 0 must be represented as PUBLIC" in e for e in errors))
        row["role_resolution_status"]="public_grantee"
        self.assertTrue(any("PUBLIC grantee with unresolved grantor requires distinct combined status" in e for e in compare(d, d)))
    def test_unresolved_acl_grantee_preserves_raw_oid_and_validates(self):
        d=fixture(); row=d["acl_entries"][0]
        row["grantee_oid"]=12345; row["grantee"]=None
        row["role_resolution_status"]="grantee_unresolved"
        self.assertFalse(any("missing grantee name must be marked unresolved" in e for e in compare(d, d)))
    def test_effective_coverage_must_reference_in_scope_inventory_object(self):
        d=fixture()
        d["effective_privilege_coverage"][0]["object_identity"]="parameter.missing"
        self.assertTrue(any("effective coverage has no matching inventory object" in e for e in compare(d, d)))
    def test_owner_evidence_scope_must_match_inventory(self):
        d=fixture()
        d["object_inventory"].append({"object_type":"relation","object_identity":"public.sample","parent_identity":"public","owner_role":"postgres","owner_oid":10,"acl_source":None,"acl_state":"not_applicable","in_approved_scope":False,"exclusion_reason":"synthetic excluded object","diagnostic_oid":None})
        d["object_owners"].append({"object_type":"relation","object_identity":"public.sample","owner_role":"postgres","owner_oid":10,"owner_name_resolution_status":"resolved","in_approved_scope":True})
        next(r for r in d["family_capabilities"] if r["family"]=="relation")["observed_object_count"]=1
        d["exclusion_manifest"]["observed_excluded_counts"]["relation"]=1
        d["exclusion_manifest"]["entries"].append({"target_type":"object","target_identity":"public.sample","category":"outside_approved_application_scope","reason":"synthetic excluded object","reviewer_decision_reference":"synthetic-review-3"})
        self.assertTrue(any("owner evidence scope flag differs from inventory" in e for e in compare(d, d)))
    def test_default_acl_rejects_public_as_creating_role_or_grantor(self):
        base={"creating_role":"postgres","creating_role_oid":10,"schema_name":None,"object_type":"relation","grantee":"PUBLIC","grantee_oid":0,"privilege":"SELECT","grantor":"postgres","grantor_oid":10,"is_grantable":False,"global_scope":True}
        validator=self.validator()
        for field in ("creating_role_oid","grantor_oid"):
            d=fixture(); row=copy.deepcopy(base); row[field]=0; d["default_acl_entries"]=[row]
            self.assertTrue(any(error.path[-1] == field for error in validator.iter_errors(d)))
    def test_default_acl_public_grantee_and_scope_are_consistent(self):
        base={"creating_role":"postgres","creating_role_oid":10,"schema_name":None,"object_type":"relation","grantee":"PUBLIC","grantee_oid":0,"privilege":"SELECT","grantor":"postgres","grantor_oid":10,"is_grantable":False,"global_scope":True}
        d=fixture(); row=copy.deepcopy(base); row["grantee_oid"]=123; d["default_acl_entries"]=[row]
        self.assertTrue(any("PUBLIC name requires grantee OID 0" in e for e in compare(d, d)))
        d=fixture(); row=copy.deepcopy(base); row["global_scope"]=False; d["default_acl_entries"]=[row]
        self.assertTrue(any("schema-scoped default ACL requires a schema name" in e for e in compare(d, d)))
        d=fixture(); row=copy.deepcopy(base); row["schema_name"]="public"; d["default_acl_entries"]=[row]
        self.assertTrue(any("global default ACL must not name a schema" in e for e in compare(d, d)))
    def test_effective_result_method_must_match_coverage(self):
        d=fixture(); d["effective_privileges"][0]["evaluation_method"]="different_method"
        self.assertTrue(any("effective result method differs from coverage method" in e for e in compare(d, d)))
    def test_not_applicable_coverage_cannot_have_boolean_result(self):
        d=fixture(); d["effective_privilege_coverage"][0]["evaluation_status"]="not_applicable"
        d["effective_privilege_coverage"][0]["reason"]="not relevant to this principal"
        self.assertTrue(any("not_applicable tuple must not have a boolean result" in e for e in compare(d, d)))

if __name__ == "__main__": unittest.main()
