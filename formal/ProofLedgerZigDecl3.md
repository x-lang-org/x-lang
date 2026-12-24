# Proof Ledger: StdlibZigDecl3 (`zalgdecl.x`)

**Lean file:** `formal/XDesign/StdlibZigDecl3.lean`
**Namespace:** `XDesign.Stdlib.ZigDecl3`
**Toolchain:** Lean 4.37.1, core library only (`import Init`, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibZigDecl3.lean
```
**Observed result:** exit 0, no errors; only non-fatal linter warnings about unused simp arguments in the new section-7 lookup proofs.

**Size / counts:** 1124 lines, 155 `theorem` declarations, 31 `def` declarations, 2 `inductive` types (`FieldType`, `Decl`), 1 `structure` (`FieldSpec`). All 155 theorems are named and machine-checked (108 prior + 47 wave-6 layout/lookup/validation theorems); no `sorry`, `admit`, `native_decide`, `partial`, `unsafe`, custom `axiom`, or Mathlib import occurs (kernel `decide` is used only for closed finite tables/examples).

## Module scope

`stdlib/ext/compat-zig/zalgdecl.x` is a declaration-only module (813 lines, 14,312 bytes). Parsing the source shows:

- 90 `record` declarations, all named `ZigAlgDecl_*`, all with exactly the same six fields in the same order:
  `value: integer, code: integer, handle: integer, ptr: integer, size: integer, message: string`.
- No `constant`, `table`, `enum`, `function`, or executable definitions; only one `module zalgdecl` header and comments outside the records.

This formalization models the declaration table, record field schema, name validation, and module/declaration validation predicates, plus rejection examples. It does not model X compiler record layout/ABI/runtime values because the source module declares no executable behavior.

`formal/XDesign.lean`, the compiler/runtime, and all other files were not edited. No source bug was found in `zalgdecl.x`; existing `zalgdecl_test.x` and related tests pass.

## Model correspondence and key laws


### ## 1. Field schema

Defined: `FieldType` (inductive `integer`/`string`), `FieldSpec`, `expectedSchema`, `lookupField`, `fieldAt?`, `validRecordFields`.

Key laws: `expectedSchema` has exactly 6 fields in source order `value, code, handle, ptr, size, message`; field names are distinct; exactly 5 fields have type `integer` and 1 has type `string`; `lookupField` returns each expected type and rejects a missing field; positional `fieldAt?` returns each field 0..5 and `none` at 6; `validRecordFields` is true iff the field list equals `expectedSchema`.

**Theorems (26):**

```text
expectedSchema_length, expectedSchema_names, expectedSchema_nodup, expectedSchema_integer_fields
expectedSchema_string_fields, expectedSchema_integer_count, expectedSchema_string_count
expectedSchema_other_type_count, lookupField_expected_value, lookupField_expected_code
lookupField_expected_handle, lookupField_expected_ptr, lookupField_expected_size
lookupField_expected_message, lookupField_expected_missing, lookupField_cons_head
lookupField_cons_tail, fieldAt?_expected_0, fieldAt?_expected_1, fieldAt?_expected_2
fieldAt?_expected_3, fieldAt?_expected_4, fieldAt?_expected_5, fieldAt?_expected_out_of_range
validRecordFields_expected, validRecordFields_iff
```

### ## 2. Declaration-name validation

Defined: `recordPrefix` (`"ZigAlgDecl_"`), structural `isPrefixChar`, `hasRecordPrefix`, `validRecordName`.

Key laws: `recordPrefix` has length 11; `validRecordName` is exactly "starts with `ZigAlgDecl_` and has a non-empty suffix" (character-level prefix is core-reducible); concrete acceptance examples (`ZigAlgDecl_Random`, `ZigAlgDecl_bit_set_Array`, `ZigAlgDecl_zon`) and rejection examples (no prefix, empty, prefix-only, lowercase prefix, embedded-only, leading space). The syntactic predicate deliberately accepts punctuation/space suffixes such as `ZigAlgDecl_Random.dot` and `ZigAlgDecl_ ` (documented as syntactic examples, matching the source's naming convention rather than enforcing an identifier grammar).

**Theorems (15):**

```text
recordPrefix_length, validRecordName_iff, validRecordName_imp_prefix, validRecordName_imp_length
validRecordName_example_random, validRecordName_example_bit_set_Array, validRecordName_example_zon
validRecordName_reject_no_prefix, validRecordName_reject_empty, validRecordName_reject_prefix_only
validRecordName_reject_lowercase_prefix, validRecordName_suffix_dot_syntactic
validRecordName_reject_embedded_only, validRecordName_suffix_space_syntactic
validRecordName_reject_spaced_prefix
```

### ## 3. Exact declaration-name table from `zalgdecl.x`

Defined: `sourceRecordNames` (all 90 names in source order).

Key laws: `sourceRecordNames` is the exact 90-entry list extracted from `stdlib/ext/compat-zig/zalgdecl.x` in source order; length 90; `Nodup` (all names distinct); first `ZigAlgDecl_Random`, last `ZigAlgDecl_zon_Formatter`; every name satisfies `validRecordName`, has prefix, and has non-empty suffix; representative membership (`Random`, `bit_set_Array`, `meta_Float`, last) and absence of a bogus name.

**Theorems (12):**

```text
sourceRecordNames_length, sourceRecordNames_nodup, sourceRecordNames_first, sourceRecordNames_last
sourceRecordNames_all_valid, sourceRecordNames_all_prefix, sourceRecordNames_all_nonempty_suffix
sourceRecordNames_mem_random, sourceRecordNames_mem_bit_set_Array
sourceRecordNames_mem_meta_Float, sourceRecordNames_mem_last, sourceRecordNames_not_mem_bogus
```

### ## 4. Module declaration AST and source table

Defined: `Decl` (`record`/`constant`/`table`), projection helpers, `isRecord`/`isConstant`/`isTable`, `sourceRecordDecls`, `sourceDecls`, `lookupRecord?`.

Key laws: `Decl` models the declaration kinds; `sourceRecordDecls` maps all 90 names to `.record name expectedSchema`; `sourceDecls` length 90; filtering record names recovers `sourceRecordNames`; all mapped schema fields validate; all declarations are records; filters for constants and tables are empty, with counts 0; record count 90; every member is a record (not constant/table) with exact schema and valid name; `lookupRecord?` finds first/meta_Float entries and returns `none` for a bogus name.

**Theorems (17):**

```text
sourceDecls_length, sourceRecordDecls_filterMap_name, sourceDecls_filterMap_name
sourceDecls_filterMap_fields_all, sourceDecls_all_record, sourceDecls_no_constants
sourceDecls_no_tables, sourceDecls_constant_count, sourceDecls_table_count
sourceDecls_record_count, sourceDecls_member_spec, sourceDecls_member_isRecord
sourceDecls_member_not_constant, sourceDecls_member_not_table, lookupRecord?_source_first
lookupRecord?_source_meta_Float, lookupRecord?_source_absent
```

### ## 5. Declaration/module validation predicates

Defined: `validDecl`, `allValidDecls`, `namesDistinct`, `validateModule`.

Key laws: `validDecl` accepts exactly valid records with exact schema and rejects constants/tables; `allValidDecls` characterization via `List.all_eq_true`; cons/rejection laws; mapping record names preserves validity iff all names are valid; source module is all-valid; `namesDistinct` iff `Nodup`; `validateModule_source` proves the exact source table passes validation; `validateModule_eq_true_iff` characterizes validation as length 90 ∧ all declarations valid ∧ distinct record names; rejection theorems for any constant, any table, duplicate names, and wrong count.

**Theorems (16):**

```text
validDecl_record_iff, validDecl_constant, validDecl_table, allValidDecls_eq_true_iff
allValidDecls_cons, allValidDecls_reject_constant, allValidDecls_reject_table
allValidDecls_map_record_eq, allValidDecls_source, namesDistinct_iff
namesDistinct_sourceRecordNames, validateModule_source, validateModule_eq_true_iff
validateModule_reject_constant, validateModule_reject_table, validateModule_reject_duplicate_names
```

### ## 6. Schema and table rejection examples

Defined: `schemaMissingMessage`, `schemaExtraField`, `schemaWrongTypeMessage`, `schemaSwappedOrder`.

Key laws: each malformed schema (missing message field, extra field, wrong message type, swapped field order) fails `validRecordFields`; a record with wrong schema fails `validDecl` regardless of name; duplicate-name checks fail and distinct pair checks pass; a one-record module fails the 90-record count; generic duplicate witness theorem shows `x ∈ names.erase x` makes `namesDistinct` false; `validateModule` implies every member is a valid record with exact schema and valid name.

**Theorems (10):**

```text
schemaMissingMessage_invalid, schemaExtraField_invalid, schemaWrongTypeMessage_invalid
schemaSwappedOrder_invalid, validDecl_wrong_schema_invalid, validRecordName_duplicate_check
validRecordName_distinct_pair_check, validateModule_reject_wrong_count
namesDistinct_reject_duplicate_general, validateModule_implies_member_spec
```

### ## 7. Expanded declaration-surface completeness proofs

Defined: `lookupPred`, `lookupRecord?_eq_find`, `lookupPred_record_eq`, `lookupRecord?_map_records_mem`, `lookupRecord?_source_mem`, `lookupRecord?_map_records_some`, `lookupRecord?_source_some`, `lookupRecord?_source_isSome_iff`, `sourceDecls_member_fields_eq`, `sourceDecls_member_name_mem`, `validateModule_implies_all_record`.

Key laws: `recordPrefix_chars` exposes the 11-character prefix and `sourceRecordNames_min_length` proves every source name has non-empty suffix length; the predicate rewrite `lookupRecord?_eq_find` turns lookup into `List.find?` and `lookupPred_record_eq` reduces the predicate on a `.record`; `lookupRecord?_map_records_mem` proves that mapping any member name of a list to its record makes lookup return that exact record; consequently `lookupRecord?_source_mem` proves every source name is found with its exact record, and `lookupRecord?_source_some` / `lookupRecord?_source_isSome_iff` prove the converse (any successful source lookup yields the exact record and its name is in `sourceRecordNames`). `sourceDecls_member_fields_eq` and `sourceDecls_member_name_mem` characterize arbitrary members of `sourceDecls`, while `validateModule_implies_all_record` lifts validation to the universal property that every declaration in a valid module is a record with exact schema and a valid name.

**Theorems (12):**

```text
recordPrefix_chars, sourceRecordNames_min_length, lookupRecord?_eq_find
lookupPred_record_eq, lookupRecord?_map_records_mem, lookupRecord?_source_mem
lookupRecord?_map_records_some, lookupRecord?_source_some
lookupRecord?_source_isSome_iff, sourceDecls_member_fields_eq
sourceDecls_member_name_mem, validateModule_implies_all_record
```


### ## 8. Wave-6 record layout, lookup, and validation laws (47 theorems)

Defined: `FieldType.byteSize` (8 for integer, 16 for string), `alignUp8`, `layoutOffsets`,
`recordLayout`, plus helper lemmas and the above lookup/validation composition laws.

Key laws: `alignUp8_ge`, `alignUp8_mod`, `alignUp8_lt`, `alignUp8_of_mod_zero`,
`alignUp8_idem`, `alignUp8_zero`, `alignUp8_small_pos`, `FieldType.byteSize_pos`,
`FieldType.byteSize_mod8`; `layoutOffsets_fst_length`, `layoutOffsets_aligned`
(8-byte alignment preserved from aligned start), `layoutOffsets_total_ge_start`;
`expectedSchema_layout` (`([0,8,16,24,32,40], 56)`), `expectedSchema_layout_total_mod8`,
`expectedSchema_layout_offsets_aligned`; `recordLayout_source`, `recordLayout_constant`,
`recordLayout_table`; `lookupField_nil`, `lookupField_append`,
`lookupField_prefix_agree`, `lookupField_some_spec`, `lookupField_none_iff`,
`lookupField_expected_all`; `fieldAt?_nil`, `fieldAt?_cons_zero`,
`fieldAt?_cons_succ`, `fieldAt?_length_eq_none`, `fieldAt?_some_mem`,
`fieldAt?_some_index_lt`, `fieldAt?_expected_lookup`; `isPrefixChar_nil_left`,
`isPrefixChar_cons_same`, `isPrefixChar_length_le`,
`hasRecordPrefix_imp_length_le`, `hasRecordPrefix_self`;
`validDecl_record_fields_imp`, `validRecordFields_names`,
`validRecordFields_length`, `validRecordFields_lookup_value_message`;
`validateModule_length_eq`, `validateModule_all_valid`,
`validateModule_names_distinct`, `validateModule_implies_nodup_names`,
`namesDistinct_cons_iff`, `namesDistinct_append`,
`validateModule_implies_lookup_consistent`.

Remaining gaps: the layout model assigns fixed scalar sizes (integer=8, string=16) and
8-byte alignment; it does not model recursive/pointer fields, source-level
`@sizeOf`/padding rules beyond the simple aligned scalar layout, ABI calling
conventions, or compiler/runtime layout verification.

## Coverage summary and theorem count

Total: **155 theorems**, grouped by section: 27 + 26 + 15 + 12 + 17 + 16 + 10 + 12 + 47 wave-6 = 155 (the first section gained `lookupField_cons_head`/`lookupField_cons_tail`, prior sections 1-7 plus the 47 wave-6 layout/lookup/validation theorems). Representative results:

- Exact schema: `expectedSchema_length`, `expectedSchema_names`, `expectedSchema_nodup`, `expectedSchema_integer_count`, `expectedSchema_string_count`, `lookupField_expected_value`, `lookupField_expected_message`, `fieldAt?_expected_5`, `validRecordFields_iff`.
- Name validation: `recordPrefix_length`, `validRecordName_iff`, `validRecordName_imp_prefix`, `validRecordName_imp_length`, concrete accept/reject theorems.
- Exact table: `sourceRecordNames_length` (=90), `sourceRecordNames_nodup`, `sourceRecordNames_first`, `sourceRecordNames_last`, `sourceRecordNames_all_valid`, representative membership/absence.
- Module table/AST: `sourceDecls_length` (=90), `sourceDecls_filterMap_name`, `sourceDecls_filterMap_fields_all`, `sourceDecls_all_record`, `sourceDecls_no_constants`, `sourceDecls_no_tables`, `sourceDecls_record_count` (=90), `sourceDecls_member_spec`, `lookupRecord?_source_first`, `lookupRecord?_source_absent`.
- Validation: `validDecl_record_iff`, `allValidDecls_source`, `validateModule_source`, `validateModule_eq_true_iff`, `validateModule_reject_constant`, `validateModule_reject_table`, `validateModule_reject_duplicate_names`, `validateModule_implies_member_spec`, `validateModule_implies_all_record`.
- Rejection: `schemaMissingMessage_invalid`, `schemaExtraField_invalid`, `schemaWrongTypeMessage_invalid`, `schemaSwappedOrder_invalid`, `validDecl_wrong_schema_invalid`, `validRecordName_duplicate_check`, `validateModule_reject_wrong_count`, `namesDistinct_reject_duplicate_general`.

## Uncovered functions and gaps

- **No executable source functions/constants/tables:** `zalgdecl.x` contains only the 90 record declarations; there are no source constants or tables to model, so the "constant/table validation" part is represented by the module AST, empty filtered lists/counts (`sourceDecls_no_constants`, `sourceDecls_no_tables`, counts 0), and generic rejection theorems when a constant/table declaration is added to a module.
- **No X compiler/ABI model:** field types `integer`/`string` are modeled as an inductive tag; record constructor semantics, integer width/signedness, string representation, memory layout, and cross-module symbol resolution are not modeled.
- **Transcription boundary:** `sourceRecordNames` is a manually transcribed exact list from `zalgdecl.x`; Lean proves its length, distinctness, ordering endpoints, membership and prefix/suffix properties, but there is no automated extractor proving the literal list equals the source text byte-for-byte.
- **Name grammar:** `validRecordName` only checks the `ZigAlgDecl_` prefix plus non-empty suffix, matching the convention in the source; it intentionally accepts syntactically weird suffixes (`"ZigAlgDecl_ "`, `"ZigAlgDecl_Random.dot"`), documented by theorems. It does not assert a stricter ASCII identifier grammar.
- **`lookupRecord?` completeness:** section 7 now proves generic source lookup soundness/completeness for every member name (`lookupRecord?_source_mem`, `lookupRecord?_source_some`, `lookupRecord?_source_isSome_iff`) and universal member characterization (`sourceDecls_member_fields_eq`, `validateModule_implies_all_record`); it does not separately enumerate 90 concrete lookup examples, which are instances of the generic theorem.
- **No runtime/compiler integration:** no proof that the X compiler accepts/elaborates these record declarations or that generated code preserves the schema; this is outside the pure declaration-modeling scope.

## Source findings

- `stdlib/ext/compat-zig/zalgdecl.x`: full structured parse confirms 90 `record` declarations, all 90 names distinct, all with the identical six-field schema and no other significant declarations. No concrete source bug or inconsistency found.
- Existing `test/stdlib/zalgdecl_test.x` constructs `ZigAlgDecl_bit_set_Array` and checks its fields; `zalgwrap_test.x` and `ztzalg_test.x` exercise related compat-zig modules. These targeted tests pass; no source or test edits were required.
- Forbidden-construct scan: no `sorry`, `admit`, `native_decide`, `partial`, `unsafe`, custom `axiom`, or Mathlib import in this Lean file.
