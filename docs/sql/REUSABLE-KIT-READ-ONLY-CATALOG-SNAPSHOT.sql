-- DIGITAL SOLUTIONS Mini-Mart reusable kit
-- READ-ONLY catalog snapshot for schema acceptance/comparison.
-- STATUS: review utility; safe SELECT-only inventory query, not an installer.
-- Run only against a customer-like disposable project for validation.
-- No CREATE/ALTER/DROP/GRANT/REVOKE/DML, no temp objects, no settings changes.
-- Output: one deterministic JSONB document plus a content digest.
--
-- Scope: application objects in public/private. Supabase platform schemas are
-- intentionally excluded. Review any unexpected public/private object manually.
-- PostgreSQL catalog version differences may require a reviewed query update.

WITH
app_relations AS (
  SELECT c.oid, n.nspname, c.relname, c.relkind, c.relpersistence,
         c.relrowsecurity, c.relforcerowsecurity, pg_get_userbyid(c.relowner) AS owner_name
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname IN ('public','private')
    AND c.relkind IN ('r','p','v','m','f')
),
columns_data AS (
  SELECT r.nspname, r.relname, a.attnum AS ordinal_position,
         a.attname AS column_name, format_type(a.atttypid,a.atttypmod) AS data_type,
         a.attnotnull AS not_null,
         pg_get_expr(d.adbin,d.adrelid) AS default_expression,
         a.attidentity AS identity_kind, a.attgenerated AS generated_kind,
         coll.collname AS collation_name
  FROM app_relations r
  JOIN pg_attribute a ON a.attrelid=r.oid AND a.attnum>0 AND NOT a.attisdropped
  LEFT JOIN pg_attrdef d ON d.adrelid=r.oid AND d.adnum=a.attnum
  LEFT JOIN pg_collation coll ON coll.oid=a.attcollation
),
constraints_data AS (
  SELECT n.nspname, c.relname, con.conname,
         CASE con.contype WHEN 'p' THEN 'primary_key'
           WHEN 'u' THEN 'unique' WHEN 'f' THEN 'foreign_key'
           WHEN 'c' THEN 'check' WHEN 'x' THEN 'exclusion'
           ELSE con.contype::text END AS constraint_type,
         pg_get_constraintdef(con.oid,true) AS definition,
         con.convalidated AS validated, con.condeferrable AS deferrable,
         con.condeferred AS initially_deferred
  FROM pg_constraint con
  JOIN pg_class c ON c.oid=con.conrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN ('public','private')
),
indexes_data AS (
  SELECT n.nspname, t.relname AS table_name, i.relname AS index_name,
         pg_get_indexdef(i.oid) AS definition,
         x.indisprimary AS is_primary, x.indisunique AS is_unique,
         x.indisvalid AS is_valid, x.indisready AS is_ready
  FROM pg_index x
  JOIN pg_class t ON t.oid=x.indrelid
  JOIN pg_class i ON i.oid=x.indexrelid
  JOIN pg_namespace n ON n.oid=t.relnamespace
  WHERE n.nspname IN ('public','private')
),
triggers_data AS (
  SELECT n.nspname, c.relname AS table_name, t.tgname AS trigger_name,
         pg_get_triggerdef(t.oid,true) AS definition,
         p.proname AS function_name, pn.nspname AS function_schema,
         pg_get_userbyid(p.proowner) AS function_owner,
         t.tgenabled AS enabled_state
  FROM pg_trigger t
  JOIN pg_class c ON c.oid=t.tgrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  JOIN pg_proc p ON p.oid=t.tgfoid
  JOIN pg_namespace pn ON pn.oid=p.pronamespace
  WHERE NOT t.tgisinternal AND n.nspname IN ('public','private')
),
policies_data AS (
  SELECT n.nspname, c.relname AS table_name, p.polname AS policy_name,
         p.polcmd AS command, p.polpermissive AS permissive,
         ARRAY(SELECT CASE WHEN role_oid=0 THEN 'PUBLIC'
                           ELSE pg_get_userbyid(role_oid) END
               FROM unnest(p.polroles) role_oid ORDER BY 1) AS roles,
         pg_get_expr(p.polqual,p.polrelid) AS using_expression,
         pg_get_expr(p.polwithcheck,p.polrelid) AS check_expression
  FROM pg_policy p
  JOIN pg_class c ON c.oid=p.polrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN ('public','private')
),
functions_data AS (
  SELECT n.nspname, p.proname AS function_name,
         pg_get_function_identity_arguments(p.oid) AS identity_arguments,
         pg_get_function_result(p.oid) AS result_type,
         pg_get_userbyid(p.proowner) AS owner_name,
         p.prosecdef AS security_definer, p.provolatile AS volatility,
         p.proconfig AS function_settings,
         pg_get_functiondef(p.oid) AS definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN ('public','private')
),
roles_data AS (
  SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb,
         rolcanlogin, rolreplication, rolbypassrls
  FROM pg_roles
  WHERE rolname IN ('anon','authenticated','service_role',
                    'postgres','supabase_admin','mini_mart_function_owner')
),
snapshot AS (
 SELECT jsonb_build_object(
  'format_version',1,
  'scope',jsonb_build_object('schemas',jsonb_build_array('public','private'),
                             'platform_schemas_excluded',true),
  'relations',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY nspname,relname),'[]'::jsonb) FROM app_relations x),
  'columns',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY nspname,relname,ordinal_position),'[]'::jsonb) FROM columns_data x),
  'constraints',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY nspname,relname,conname),'[]'::jsonb) FROM constraints_data x),
  'indexes',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY nspname,table_name,index_name),'[]'::jsonb) FROM indexes_data x),
  'triggers',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY nspname,table_name,trigger_name),'[]'::jsonb) FROM triggers_data x),
  'policies',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY nspname,table_name,policy_name),'[]'::jsonb) FROM policies_data x),
  'functions',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY nspname,function_name,identity_arguments),'[]'::jsonb) FROM functions_data x),
  'roles',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY rolname),'[]'::jsonb) FROM roles_data x)
 ) AS document
)
SELECT document,
       md5(document::text) AS snapshot_md5,
       jsonb_array_length(document->'relations') AS relation_count,
       jsonb_array_length(document->'columns') AS column_count,
       jsonb_array_length(document->'constraints') AS constraint_count,
       jsonb_array_length(document->'indexes') AS index_count,
       jsonb_array_length(document->'triggers') AS trigger_count,
       jsonb_array_length(document->'policies') AS policy_count,
       jsonb_array_length(document->'functions') AS function_count
FROM snapshot;

-- IMPORTANT LIMITATIONS:
-- 1. This exports catalog definitions, not effective privileges. ACL and role
--    membership comparison must be added after the actual migration-owner model
--    and hosted-version compatibility are approved.
-- 2. It does not prove runtime RLS behavior, API exposure, or tenant isolation.
-- 3. The roles section reports attributes only, not membership edges or grants.
-- 4. Hashes are comparison aids, not signatures or security attestations.
