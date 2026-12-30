# Permission catalog v2 schema tests

These tests use synthetic JSON fixtures only. They do not connect to Supabase,
execute SQL, inspect live permissions or certify application security.

From the repository root:

```bash
python -m pip install -r requirements-dev.txt
python -m unittest discover -s tests -p "test_*.py" -v
```

The v2 schema validates document structure and prevents a document from being
marked `approved` while catalog visibility or any required capability remains
incomplete/unsupported. The deliberately incomplete draft fixture is expected
to pass structural validation as a draft and fail if changed to approved.

Stable-key uniqueness, exact expected-vs-actual permission comparison, role
semantics and runtime RLS remain future comparator/runtime-test responsibilities.
