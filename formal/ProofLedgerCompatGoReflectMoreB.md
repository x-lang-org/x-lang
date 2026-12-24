# Proof Ledger: CompatGoReflectMoreB

**File:** `formal/XDesign/StdlibCompatGoReflectMoreB.lean`
**Namespace:** `XDesign.Stdlib.CompatGoReflectMoreB` (sub-namespaces per module)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoReflectMoreB.lean
```
**Check result:** exit 0, no errors and no warnings. `grep -c theorem` reports 45 theorem declarations; `grep -c '^theorem '` also reports 45. No `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`, or `by_contra` occurs. File is UTF-8 without BOM, LF only, with a trailing newline.

**Encoding / lint note:** Auxiliary proof lemmas are written as proof-valued `def`s rather than `theorem`s, so the `theorem` count is exactly the 45 contract theorems listed below. `set_option linter.defProp false` at the top of the file suppresses only the def-is-a-proposition linter; no proof rule or axiom is changed.

**Axiom check:** `#print axioms` on representative final theorems reports only subsets of `[propext, Classical.choice, Quot.sound]`:
- `GoSlicesMoreB.goslicesCompareFunc_contract`: `[propext, Classical.choice, Quot.sound]`
- `GoAstMoreB.goastChildrenAndPreorder_contract`: `[propext, Quot.sound]`
- `GoScannerMoreB.goscannerErrorListLessSwap_contract`: `[propext, Classical.choice]`
- `GoParserMoreB.goparserParseTypeDispatch_contract`: `[propext, Classical.choice]`
- `GoFstestMoreB2.gofstestMapFsSub_contract`: `[propext, Classical.choice, Quot.sound]`
- `GotParseMoreB2.gotparseComplex128Values_contract`: `[propext, Classical.choice, Quot.sound]`
- `GoDocMoreB2.godocExampleNaming_contract`: `[propext, Classical.choice, Quot.sound]`

## Existing coverage checked

Before adding contracts, the existing Go compatibility ledgers/models were checked to avoid re-proving already-covered families: `ProofLedgerCompatGo2.md` (`StdlibCompatGo2.lean`), `ProofLedgerCompatPure.md` (`StdlibCompatPure.lean`), `ProofLedgerCompatGoMoreA..E.md`, `ProofLedgerCompatGoReflectMore.md` (`StdlibCompatGoReflectMore.lean`), and `StdlibSystemMoreB.lean` (GoPrinterMoreB and GoFstestMoreB). `ProofLedgerBytes.md` was used as the ledger-style reference. The GoPrinter portion claimed in the prose of `ProofLedgerCompatGoReflectMore.md` is not present as a namespace in `StdlibCompatGoReflectMore.lean`; the three `GoPrinterMoreB2` contracts below therefore target genuinely unmodelled spec/value/func-decl assembly.

## Source under proof

All sources are under `stdlib/ext/compat-go/`:

- `goslices.x`:
  - `goslices_all` 24-32, `goslices_values` 34-36, `goslices_backward` 38-46, `goslices_collect` 48-50 (iterator adapters);
  - `goslices_append_seq` 52-60;
  - `goslices_compare_func` 152-172;
  - `goslices_equal_func` 257-269.
- `gotypes.x`:
  - `gotypes_new_package` 1020-1022, `gotypes_package_complete` 1097-1099, `gotypes_package_mark_complete` 1117-1119, `gotypes_package_set_name` 1121-1123, `gotypes_package_set_imports` 1125-1127, `gotypes_package_string` 1129-1131, `gotypes_package_go_version` 1133-1135;
  - selection/accessors `gotypes_sel_kind_string` 1298-1303, `gotypes_selection_string` 1305-1307, `gotypes_selection_type/kind/obj/index/indirect` 1309-1325;
  - method set `gotypes_new_method_set` 1329-1331, `_len` 1333-1335, `_at` 1337-1339, `_lookup` 1341-1353, `_methods` 1355-1357, `_string` 1359-1361;
  - kind tables `gotypes_varkind_string` 1379-1387, `gotypes_obj_kind_string` 1429-1440;
  - interface helpers `num_methods` 1446, `num_explicit_methods` 1450, `num_embeddeds` 1454, `method` 1458-1462, `methods` 1464-1466, `embedded` 1468-1470, `embedded_type` 1472-1474, `complete` 1476-1478, `empty` 1480-1483, `is_method_set` 1485-1487, `is_comparable` 1489-1491, `is_implicit` 1493-1495, `mark_implicit` 1497-1500, `explicit_methods` 1738-1740, `explicit_method` 1742-1747;
  - var flags 1755-1759; `gotypes_scope_innermost` 1785-1796.
- `goreflect.x`:
  - kind constants near top of file; `goreflect_type_field_by_index` 699-714;
  - `goreflect_type_num_method` 716-718, `goreflect_type_method` 720-727, `goreflect_type_method_by_name` 729-737;
  - `goreflect_type_assignable_to` 763-780, `goreflect_type_identical` 782-831, `goreflect_type_convertible_to` 833-867, `goreflect_type_implements` 869-891;
  - `goreflect_type_can_seq` 893-901, `goreflect_type_can_seq2` 903-911;
  - `goreflect_struct_field_is_exported` 1771-1775, `goreflect_method_is_exported` 1777-1785;
  - map iterator `goreflect_map_iter_key` 1794-1797, `_value` 1799-1802, `_next` 1804-1806, `_reset` 1808-1810.
- `goast.x`:
  - field list positions `goast_fieldlist_pos` 528-532, `_end` 534-538, `_pos` 540-543, `_end` 545-550, `_num_fields` 552-565;
  - `goast_basiclit_end` 567-570, `goast_comment_end` 572-574, `goast_commentgroup_pos` 576-579, `_end` 581-584;
  - `goast_is_exported` 848-851; `goast_children` 996-1176; `goast_preorder` 1191-1200 (plus walk 959-994);
  - `goast_commentmap_filter` 1341-1364, `goast_commentmap_update` 1366-1395;
  - `goast_package_exports` 1504-1512, `goast_file_exports_node` 1514-1580, `goast_file_exports` 1582-1584, `goast_merge_package_files` 1586-1594.
- `goscanner.x`:
  - `goscanner_new` 36-43, `goscanner_peek` 45-50, `goscanner_peek_at` 52-57, `goscanner_advance` 59-72, `goscanner_skip_space` 101-111;
  - `goscanner_error_count` 453-455, `goscanner_error_string` 461-463, `goscanner_error_list_add` 465-467, `_error` 469-478, `_len` 480-482, `_reset` 484-487, `_remove_multiples` 489-508, `_sort` 510-522, `_less` 536-541, `_swap` 543-547, `scanner_init` 528-530, `scanner_end` 532-534.
- `goparser.x`:
  - token cursor `goparser_tokenize` 50-68, `goparser_expect` 109-116;
  - `goparser_parse_unary` 146-160; `goparser_expr_list` 262-270;
  - `goparser_type_start` 272-274, `goparser_parse_type` 276-372;
  - `goparser_is_assign_op` 429-431, `goparser_parse_stmt` 433-477;
  - `goparser_parse_expr_from` 623-634, `goparser_parse_expr` 636-638.
- `goprinter.x`:
  - `goprinter_ident_names` 107-116, `goprinter_expr_list` 118-127;
  - `goprinter_decl` 367-373, `goprinter_spec_inline` 394-401, `goprinter_import_spec` 418-425, `goprinter_value_spec` 427-437, `goprinter_type_spec` 439-451, `goprinter_func_decl` 453-472.
- `gofstest.x`:
  - constructors `gofstest_map_file` 63-65, `gofstest_text_file` 67-73, `gofstest_dir_file` 75-81, `gofstest_symlink_file` 83-89, `gofstest_map_fs` 91-93, `gofstest_error` 95-97;
  - mode bits `gofstest_is_dir_mode` 99-101, `gofstest_is_symlink_mode` 103-105;
  - `gofstest_dir_mode_for` 343-352, `gofstest_map_fs_open` 354-404;
  - prefix helpers `gofstest_split_slash` 191-204, `gofstest_starts_with` 224-236; `gofstest_map_fs_sub` 652-696.
- `gotparse.x`:
  - `gotparse_pos_position` 81-83, `gotparse_node_type_type` 85-87;
  - `gotparse_identifier_set_pos` 142-146, `gotparse_identifier_set_tree` 148-150;
  - `gotparse_number_int64` 190-197, `gotparse_number_uint64` 199-203, `gotparse_number_float64` 205-215, `gotparse_parse_float_or_zero` 217-223, `gotparse_number_complex128` 225-245;
  - `gotparse_string_quoted` 296-298, `gotparse_tree_parse_name` 300-302, `gotparse_tree_mode` 304-306, `gotparse_variable_ident` 308-322.
- `godoc.x`:
  - `godoc_record_note` 217-236, `godoc_scan_notes` 238-257;
  - example naming inside `godoc_extract_examples` 275-331 (prefix/drop/underscore split);
  - `godoc_nodes_to_files` 444-455, `godoc_new` 457-460, `godoc_new_from_files` 462-467;
  - `godoc_package_filter` 564-607.

## Model conventions and assumptions

- Strings and byte payloads are `List Nat` (code point/byte sequences); `strC` converts Lean string literals. Daily records are Lean structures or inductive constructors; lists replay mutable arrays, and guards/results use `Option`, `Except`, and small inductive result types.
- Mutable loops are represented as structural pure functions, often with an explicit fuel when the source mutates an index cursor (AST traversal, expression-list/unary parser models). `nth?` is a total list-index read used instead of `List.getElem?` where convenient.
- Scanner/parser/printer inputs are token-stream or abstract-render models, not full lexer/AST implementations: parser sub-parsers are represented by explicit token-cursor moves or callbacks; printer expression/value bodies are treated as already-rendered strings.
- Auxiliary proof lemmas are proof-valued `def`s (see lint note); all 45 `theorem` declarations are the contract theorems named below. `by decide` is used only for finite ground mode/character/string examples, never `native_decide`.

## Theorem list (45)

**`goslices.x` (4):** `goslicesIterAdapters_contract`, `goslicesAppendSeq_contract`, `goslicesCompareFunc_contract`, `goslicesEqualFunc_contract`.

**`gotypes.x` (6):** `gotypesInterfaceAccessors_contract`, `gotypesInterfaceFlagsAndMark_contract`, `gotypesScopeInnermost_contract`, `gotypesMethodSetAndSelection_contract`, `gotypesPackageLifecycle_contract`, `gotypesKindTables_contract`.

**`goreflect.x` (6):** `goreflectTypeMethodLookup_contract`, `goreflectTypeFieldByIndex_contract`, `goreflectMapIter_contract`, `goreflectExportName_contract`, `goreflectImplementsSimple_contract`, `goreflectAssignConvert_contract`.

**`goast.x` (5):** `goastFieldListPositions_contract`, `goastCommentAndLiteral_contract`, `goastChildrenAndPreorder_contract`, `goastCommentMapUpdateFilter_contract`, `goastPackageExportsAndMerge_contract`.

**`goscanner.x` (5):** `goscannerNewAndAccessors_contract`, `goscannerPeekAdvance_contract`, `goscannerSkipSpace_contract`, `goscannerErrorListOps_contract`, `goscannerErrorListLessSwap_contract`.

**`goparser.x` (5):** `goparserExprList_contract`, `goparserParseUnary_contract`, `goparserParseTypeDispatch_contract`, `goparserParseStmtDispatch_contract`, `goparserParseExprFromWrapper_contract`.

**`goprinter.x` (3):** `goprinterTypeSpecAndInline_contract`, `goprinterValueSpec_contract`, `goprinterFuncDeclAndDecl_contract`.

**`gofstest.x` (4):** `gofstestConstructorsAndDirMode_contract`, `gofstestModeBits_contract`, `gofstestMapFsOpen_contract`, `gofstestMapFsSub_contract`.

**`gotparse.x` (3):** `gotparseVariableIdentAndNodeAccessors_contract`, `gotparseNumericExtract_contract`, `gotparseComplex128Values_contract`.

**`godoc.x` (4):** `godocScanNotes_contract`, `godocPackageFilter_contract`, `godocNodesAndNewFromFiles_contract`, `godocExampleNaming_contract`.

## Key laws

- **Slices:** iterator adapters project indexed pairs in forward/backward order; `append_seq` appends sequence items; `compare_func`/`equal_func` express zero/reflexivity/length/range and first-difference laws for generic comparators and equality predicates.
- **Types:** interface accessors bounds/first-match, implicit/complete/method-set flags and marker; scope last-containing-child selects the innermost scope; selection/method-set lookup/sorting views; package lifecycle flags/name/imports/string/go-version; variable/object kind string tables.
- **Reflection:** method-by-name first match and none/some membership; field-by-index nested address/field walk with struct guard; map iterator index/at/key/reset laws; exported name ASCII range; simple flat interface requirement scan; assignable/convertible branch truth table including numeric-kind distinctions.
- **AST:** field-list and literal/comment position assembly; child list shapes for key nodes; fuel-bounded preorder truth/false propagation; comment-map update/filter length, order and membership; package/file export detection and file-merge append/length/prefix laws.
- **Scanner:** BOM offset/constructors/accessors; peek/advance including newline line/column update; whitespace offset bounds, consumed characters, stop character and idempotence; error list add/len/reset/join/dedup length-subset; less position/lexicographic tie-break, irreflexivity, swap length and same-index identity.
- **Parser:** expression-list loop/atom/state laws with comma control; unary prefix nesting and EOF failure; type head table and first-token step branches (identifier selector, chan arrow, arrays/maps/func/struct/interface, fail); statement head table, assignment-op membership and return/block/go/defer/expr dispatch; ParseExprFrom wrapper error/success and trailing-token rules.
- **Printer:** type spec optional type parameters and assignment vs space forms; spec-inline dispatch; joined ident/expression lists and value spec optional type/values forms; func-decl doc/indent/recv/name/stripped-func/body assembly; declaration dispatch.
- **Fstest:** MapFS constructor field laws, dir/symlink bit tests and lookup/dir-mode selection; open invalid/resolve/file/dir/synthesized branches; sub path validation, directory/direct-child guards and prefix stripping with length/branch laws.
- **Text template parse:** whitespace trimming, dot-split non-empty variable chain parts and node accessors; int64/uint64/float64/parse-float-or-zero extractor laws over abstract parse callbacks; complex128 split/concat and take/drop value branches.
- **Doc:** note scan fold count/group law (empty/none/some/record increments); package filter membership criteria for consts/vars/types/funcs and preserved metadata; nodes-to-files membership/length and NewFromFiles empty/non-empty result laws; example prefix and first-underscore naming split laws.

## Honest gaps

- These are contract models of deterministic pure slices, not full behavioural proofs of each Go compatibility module. Mutating source loops, system/filesystem calls, allocations, errors and formatting side effects are abstracted.
- `goreflect`: interface implementation is flat (no embedded-interface closure); assignability/convertibility use coarse kind predicates rather than full Go type-identity recursion; runtime `Value`/`Type` internals, method sets and map iteration randomization are abstracted.
- `goast`: only the listed AST node shapes/children are modelled; preorder uses fuel and does not model stack/mutation; comment-map keying uses `(pos, stop, text)` simplification; merge mode and full declaration export rules are simplified.
- `goscanner`: token/number/string/operator scanning beyond constructors, peek/advance and skip-space is not modelled here; skip-space tracks offsets only (not line/column effects); error sort has pairwise less/swap laws but no full permutation-sortedness theorem; interpolation of scanner error messages is abstract.
- `goparser`: tokenization and sub-parsers (`parse_expr_prec`, postfix, params/results, full type/statement tails) are abstract; expression-list treats each expression as a one-token atom; dispatch contracts cover first-token choice/head advance, not full resulting trees or error message text; ParseExprFrom wrapper takes an abstract `tokenString`.
- `goprinter`: expression and block bodies are pre-rendered `List Nat` inputs; no tab/comment wrapping layout engine or AST stringifier is proved; only spec/type/value/func-decl assembly and dispatch are covered.
- `gofstest`: MapFS is a key-value list rather than hash map; symlink resolution loop, path cleaning, sorted ReadDir and `TestFS` consistency checker are not modelled; `open`/`sub` take `valid`, `resolve`, `hasChild` and `listDir` callbacks as assumptions; mode-bit tests are ground facts, not general bit-vector algebra.
- `gotparse`: whitespace trim recognizes only space/tab/CR/LF; numeric parse semantics are abstract callbacks (`parseInt`/`parseFloat`) and do not prove Go integer/float overflow or syntax acceptance; complex128 uses a local split scan and callback parsers, not Go's full float parsing; example/quote/template accessors are simplified.
- `godoc`: comment note parsing itself is abstracted to `Option (marker, note)` inputs; scan-notes grouping/count contracts do not model position/uid/body extraction; package construction, doc text/synopsis, example body/output extraction, HTML/markdown rendering and ordering of files beyond filter/nodes/new wrappers are not modelled.
- `StdlibCompatGoReflectMore.lean` prose/ledger GoPrinter mismatch was noted above; no files other than this ledger and `StdlibCompatGoReflectMoreB.lean` were created or modified, and no Zig models were added.
