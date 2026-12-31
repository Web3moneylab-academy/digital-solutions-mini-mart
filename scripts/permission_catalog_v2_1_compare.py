#!/usr/bin/env python3
"""Fail-closed, offline comparator for permission catalog v2.1. No DB access."""
import json, sys
from pathlib import Path
try:
    from jsonschema import Draft202012Validator, FormatChecker
except ImportError:
    Draft202012Validator = None
    FormatChecker = None

SCHEMA_PATH = Path(__file__).resolve().parents[1] / "docs" / "schemas" / "REUSABLE-KIT-PERMISSION-CATALOG-V2.1.schema.json"
CAPABILITIES = ("schema_acl","relation_acl","column_acl","sequence_privileges","routine_acl","type_acl","role_visibility","schema_visibility","object_inventory_visibility","membership_visibility","default_acl_visibility","effective_schema_privileges","effective_relation_privileges","effective_column_privileges","effective_sequence_privileges","effective_routine_privileges","effective_type_privileges")
SECTIONS = {
 "role_memberships":("granted_role","member_role","grantor"),
 "object_owners":("object_type","schema_name","object_name","identity_arguments"),
 "acl_entries":("object_type","object_identity","privilege","grantee","grantor","source_acl","column_name"),
 "default_acl_entries":("creating_role","schema_name","object_type","grantee","privilege","grantor"),
 "effective_privileges":("principal_role","object_type","object_identity","column_name","privilege"),
 "object_inventory":("object_type","object_identity"),
 "effective_privilege_coverage":("principal_role","object_type","object_identity","column_name","privilege")
}
FAMILY_TO_CAP = {"schema":"schema_acl","relation":"relation_acl","column":"column_acl","sequence":"sequence_privileges","routine":"routine_acl","type":"type_acl"}

def load(path):
    with Path(path).open(encoding="utf-8") as f: value=json.load(f)
    if not isinstance(value,dict): raise ValueError(f"{path}: top-level value must be an object")
    return value

def validate(doc,label,validator):
    errs=sorted(validator.iter_errors(doc),key=lambda e:list(e.path)); out=[]
    for e in errs:
        loc=".".join(map(str,e.path)) or "<root>"
        out.append(f"{label}: schema validation failed at {loc}: {e.message}")
    return out

def indexed(section, rows, fields, label, errors):
    if not isinstance(rows,list):
        errors.append(f"{label}: {section} must be an array."); return {}
    result={}
    for i,row in enumerate(rows):
        if not isinstance(row,dict):
            errors.append(f"{label}: {section} row {i} is not an object."); continue
        try: key=tuple(row[f] for f in fields)
        except KeyError as exc:
            errors.append(f"{label}: {section} row {i} missing key {exc.args[0]}."); continue
        if any(v=="" for v in key):
            errors.append(f"{label}: {section} row {i} has empty stable-key component."); continue
        if key in result:
            errors.append(f"{label}: {section} duplicate stable key {key!r}."); continue
        result[key]=row
    return result

def compare_rows(section, fields, expected, actual, errors):
    em=indexed(section,expected.get(section),fields,"expected",errors)
    am=indexed(section,actual.get(section),fields,"actual",errors)
    for key in sorted(set(em)-set(am),key=repr): errors.append(f"{section}: expected row missing from snapshot: {key!r}.")
    for key in sorted(set(am)-set(em),key=repr): errors.append(f"{section}: unexpected snapshot row: {key!r}.")
    for key in sorted(set(em)&set(am),key=repr):
        left=dict(em[key]); right=dict(am[key])
        if section=="object_inventory":
            left.pop("diagnostic_oid",None); right.pop("diagnostic_oid",None)
        if left!=right: errors.append(f"{section}: row value mismatch for {key!r}.")
    return em,am

def completeness(doc,label,errors):
    if doc.get("status") not in ("snapshot","approved"): return
    if doc.get("capture",{}).get("catalog_visibility")!="complete": errors.append(f"{label}: catalog visibility is not complete.")
    caps=doc.get("capabilities",{})
    for c in CAPABILITIES:
        if caps.get(c,{}).get("status")!="complete": errors.append(f"{label}: required capability {c} is not complete.")
    inv=doc.get("object_inventory",[])
    seen={}
    for row in inv:
        family=row["object_type"]; key=(family,row["object_identity"])
        seen[key]=seen.get(key,0)+1
        if row["acl_state"]=="unobservable": errors.append(f"{label}: unobservable ACL provenance for {key!r}.")
        if row["in_approved_scope"] and row["exclusion_reason"] is not None: errors.append(f"{label}: in-scope object has exclusion reason: {key!r}.")
        if not row["in_approved_scope"] and not row["exclusion_reason"]: errors.append(f"{label}: excluded object lacks reason: {key!r}.")
    for key,count in seen.items():
        if count!=1: errors.append(f"{label}: inventory identity is not unique: {key!r}.")
    families=set(doc.get("scope",{}).get("required_object_families",[]))
    observed={r["object_type"] for r in inv if r["in_approved_scope"]}
    for family in sorted(families-observed): errors.append(f"{label}: required object family has no in-scope inventory evidence: {family}.")
    coverage=doc.get("effective_privilege_coverage",[])
    policy=doc.get("effective_privilege_policy_manifest",{})
    if policy.get("expected_tuple_count")!=len(coverage): errors.append(f"{label}: effective coverage tuple count does not match approved policy manifest.")
    results={ (r["principal_role"],r["object_type"],r["object_identity"],r["column_name"],r["privilege"]):r for r in doc.get("effective_privileges",[]) }
    for row in coverage:
        key=(row["principal_role"],row["object_type"],row["object_identity"],row["column_name"],row["privilege"])
        status=row["evaluation_status"]
        if status in ("unsupported","unobservable"): errors.append(f"{label}: required effective coverage is {status}: {key!r}.")
        if status=="evaluated":
            result=results.get(key)
            if result is None: errors.append(f"{label}: evaluated coverage has no effective result: {key!r}.")
            elif result["coverage_status"]!="evaluated" or result["evaluation_method"]!=row["evaluation_method"]:
                errors.append(f"{label}: effective result does not match coverage declaration: {key!r}.")
        if status=="not_applicable" and not row["reason"]: errors.append(f"{label}: not_applicable coverage requires a reason: {key!r}.")
    for key in results:
        if key not in {(r["principal_role"],r["object_type"],r["object_identity"],r["column_name"],r["privilege"]) for r in coverage}:
            errors.append(f"{label}: effective result has no expected coverage tuple: {key!r}.")
    manifest=doc.get("exclusion_manifest",{})
    entries=manifest.get("entries",[])
    for row in inv:
        if not row["in_approved_scope"]:
            family=row["object_type"]; identity=row["object_identity"]
            if not any(e["target_identity"] in (identity,family) or e["target_identity"]=="*" for e in entries):
                errors.append(f"{label}: excluded inventory object is absent from exclusion manifest: {(family,identity)!r}.")
    counts={k:0 for k in ("schema","relation","column","sequence","routine","type")}
    for row in inv:
        if not row["in_approved_scope"]: counts[row["object_type"]]+=1
    if manifest.get("observed_excluded_counts")!=counts: errors.append(f"{label}: exclusion manifest observed counts do not match inventory.")
    if doc.get("status")=="approved":
        for row in coverage:
            if row["evaluation_status"] not in ("evaluated","not_applicable"):
                errors.append(f"{label}: approved catalog has non-accounted coverage tuple.")

def compare(expected,actual,schema=None):
    if not isinstance(expected,dict) or not isinstance(actual,dict): return ["Expected and actual must be JSON objects."]
    if Draft202012Validator is None: return ["DEPENDENCY ERROR: install requirements-dev.txt."]
    errors=[]
    try:
        if schema is None:
            schema=load(SCHEMA_PATH); Draft202012Validator.check_schema(schema)
    except (OSError,ValueError,json.JSONDecodeError) as exc: return [f"SCHEMA ERROR: {exc}"]
    v=Draft202012Validator(schema,format_checker=FormatChecker())
    errors+=validate(expected,"expected",v); errors+=validate(actual,"actual",v)
    if expected.get("status")!="approved": errors.append("Expected manifest status must be 'approved'.")
    if actual.get("status")!="snapshot": errors.append("Actual document status must be 'snapshot'.")
    if expected.get("format_version")!="2.1" or actual.get("format_version")!="2.1": errors.append("Both documents must use format_version 2.1.")
    if expected.get("scope")!=actual.get("scope"): errors.append("Scope mismatch.")
    en=expected.get("engine",{}).get("server_version_num"); an=actual.get("engine",{}).get("server_version_num")
    if isinstance(en,int) and isinstance(an,int) and en//10000!=an//10000: errors.append("PostgreSQL major-version mismatch.")
    elif not isinstance(en,int) or not isinstance(an,int): errors.append("Engine version numbers are missing or invalid.")
    completeness(expected,"expected",errors); completeness(actual,"actual",errors)
    for section,fields in SECTIONS.items(): compare_rows(section,fields,expected,actual,errors)
    if expected.get("exclusion_manifest")!=actual.get("exclusion_manifest"): errors.append("Exclusion manifest or observed counts differ.")
    if expected.get("effective_privilege_policy_manifest")!=actual.get("effective_privilege_policy_manifest"): errors.append("Effective privilege policy manifest differs.")
    if expected.get("rls_boundary",{}).get("interpretation")!=actual.get("rls_boundary",{}).get("interpretation"): errors.append("RLS interpretation boundary mismatch.")
    return errors

def main():
    if len(sys.argv)!=3:
        print("Usage: python scripts/permission_catalog_v2_1_compare.py approved_expected_v2_1.json actual_snapshot_v2_1.json",file=sys.stderr); return 2
    try: expected,actual=load(sys.argv[1]),load(sys.argv[2])
    except (OSError,ValueError,json.JSONDecodeError) as exc: print(f"INPUT ERROR: {exc}",file=sys.stderr); return 2
    errors=compare(expected,actual)
    if errors:
        print("FAIL-CLOSED: permission catalog v2.1 comparison did not pass.")
        for e in errors: print(f"- {e}")
        return 1
    print("PASS: v2.1 inventory, ACL provenance, capability, effective coverage, exclusions and RLS boundary match.")
    print("NOTE: ACL-level results are pre-RLS and do not prove tenant isolation or runtime behaviour.")
    return 0
if __name__=="__main__": raise SystemExit(main())
