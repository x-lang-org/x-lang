# Proof Ledger: StdlibCompatGoReflectMore

**File:** `formal/XDesign/StdlibCompatGoReflectMore.lean`
**Namespace:** `XDesign.Stdlib.CompatGoReflectMore` (subnamespaces `GoSlicesMore`,
`GoTypesMore`, `GoReflectMore`, `GoAstMore`, `GoScannerMore`, `GoParserMore`,
`GoFstestMore`, `GotParseMore`, `GoDocMore`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoReflectMore.lean
```
**Check result:** exit 0, no errors and no warnings. **45** `theorem`
declarations (`grep -c theorem` = 45; `grep -c '^theorem '` = 44 plus one
`private theorem bsMid_bounds`); no `sorry`, `admit`, custom `axiom`, or
`native_decide`; no `List.set` or `split_ifs` (case splits use `by_cases`
with `ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`, bounded
quantifiers/list lemmas use core `Init`).  `#print axioms` on six
representative theorems (`goslicesBinarySearch_contract`,
`gotypesScopeInsert_fresh`, `goreflectValueCap_contract`,
`goastCommentMap_contract`, `goparserExpect_contract`,
`godocRecordNote_contract`) reports only subsets of
`[propext, Classical.choice, Quot.sound]` (`gotypesScopeInsert_fresh` uses
only `propext`).  The temporary axiom-check copy was placed under
`C:/Users/ixion/workspace/tmp/` and removed.

Only the two deliverables named above were created.  `formal/XDesign.lean`,
existing `formal/` proofs and ledgers, and `stdlib/` sources were not modified;
no commit or push was made.

## Existing coverage checked (not duplicated)

The following existing models/ledgers were inspected before writing this
file so that only remaining uncovered pure contracts are added:

- `StdlibCompatGo2.lean` / `ProofLedgerCompatGo2.md`: already models
  `GoScanner` character predicates, `scanPlus`, generic list `dedup`,
  `GoParser` mode flags/precedence/`typeStart`/`isAssignOp`/`parseFileControl`/
  parser token cursor and failure stickiness, `GoPrinter` config/unit/indent/
  ident names/expr list/import spec, `GotParse` node-type table and pipeline
  helpers, `GoDoc` unquote/base-type/note-at-comment/predeclared/exported/
  attach-method/startsWith/synopsisCore, `GoTypes` type algebra/underlying/
  identity/assignability/comparability/sizes/alignment/offsetsof/id/
  interface-satisfies/assertable, `GoReflect` kinds/tags/truncation/type
  model/layout/type-string/identity/overflow, `GoAst` exported/object-kind/
  comment text/unparen/scope/directive/filter-spec/generated markers, and
  `GoFstest` mode flags/splitSlash/startsWith/patternValid base examples.
- `StdlibCompatPure.lean` / `ProofLedgerCompatPure.md`: already models
  `GoSlices` contains/index/equal/compare/reverse/concat/delete/repeat/
  compact/is_sorted/min_integer/midpoint/binary-search formula, `*_func`
  variants, max/min selectors, `insertAt`, `replaceRange`, `growModel`,
  `clipModel`.
- `StdlibCompatGoMore*.lean` and `ProofLedgerCompatGoMore{A,B,C,D}.md`
  cover `goembed`, `goquick`, `gofmtsrc`, `gostructs`, `goweak`, `gounique`,
  `goextra`, `goiter`, `goscanner` error/label helpers, `goparser`/`goprinter`
  helper subsets, `gorand*`, `gotmpl`, `goexpvar`, `gotoken`, `gosym`,
  `gofmtx`, `goconstant`, `gosort`, `golog`, `gobytesx`, `gostrconv`,
  `goast` toggle/directive subsets, and `godoc` note/example subsets.

This file complements those results with uncovered helpers in ten modules.
Theorem names are new; no existing theorem is re-proved under the same name.

## Source under proof

All sources are X modules under `stdlib/ext/compat-go/`:

- `goslices.x` (551 lines) — `goslices_chunk` (`:62-84`, guarded size,
  loop chunking, empty-tail handling), `goslices_binary_search` (`:514-528`,
  lower-bound narrowing loop and `found = low < count and items[low] ==
  target`); the comparator variant `goslices_binary_search_func` (`:530-544`)
  shares the same search shape but its comparator is abstracted (see gaps).
- `gotypes.x` (1895 lines) — `gotypes_new_var` exported flag (`:975-979`),
  `gotypes_scope_lookup` (`:1028-1035`), `gotypes_scope_lookup_parent`
  (`:1037-1047`), `gotypes_scope_insert` first-hit/append (`:1049-1055`),
  `gotypes_scope_contains` start/end interval (`:1071-1073`), and
  `gotypes_method_set_lookup` first matching `Option<obj>` entry (`:1341-1353`).
- `goreflect.x` (2855 lines) — `goreflect_value_len` (`:1173-1181`),
  `goreflect_value_cap` (`:1183-1190`), `goreflect_value_index`
  (`:1192-1203`), `goreflect_value_map_index` (`:1209-1216`),
  `goreflect_value_map_keys` (`:1218-1226`), `goreflect_value_field_by_name`
  (`:1228-1235`).
- `goast.x` (1819 lines) — `goast_new_comment_map` best-child selection
  (`:1300-1323`), `goast_filter_comment_groups` (`:1396-1404`),
  `goast_filter_decl_specs` import-removal/type-spec/value-name filtering/
  func-decl branch (`:1420-1465`), `goast_filter_file` decl filtering and
  `decls.length() > 0` flag (`:1471-1482`).
- `goscanner.x` (547 lines) — `goscanner_scan_operator` multi-character
  operator dispatch (`:222-315`), `goscanner_error_string` (`:461-463`),
  `goscanner_error_list_add` (`:465-467`), `goscanner_error_list_error`
  newline join (`:469-478`), `goscanner_error_list_reset` (`:484-487`),
  `goscanner_error_list_sort` stable insertion by position (`:510-522`).
- `goparser.x` (677 lines) — `goparser_tokenize` EOF/comment/token routing
  (`:50-68`), `goparser_expect` match/mismatch/sticky failure message
  (`:109-116`), `goparser_parse_results` parenthesized/single/none shape
  (`:401-412`), `goparser_parse_import_spec` alias choice and
  `pos + lit.length()` end positions (`:479-491`).
- `goprinter.x` (508 lines) — `goprinter_comment_lines` indentation and
  newline per line (`:64-73`), `goprinter_comment_group` (`:75-83`),
  `goprinter_opt_doc`/`goprinter_opt_expr` (`:85-105`),
  `goprinter_value_spec` and `goprinter_type_spec` assembly (`:427-451`),
  `goprinter_func_decl` leading `func` trimming and
  `goprinter_file_with` package header (`:453-491`).
- `gofstest.x` (867 lines) — `gofstest_split_compat` `.` special case
  (`:184-189`), `gofstest_split_slash` (`:191-206`),
  `gofstest_has_child_prefix` `.` vs `name + "/"` scan (`:208-222`),
  `gofstest_starts_with` length/take prefix (`:224-239`),
  `gofstest_pattern_valid` escape/bracket state loop (`:601-630`).
- `gotparse.x` (322 lines) — `gotparse_chain_add` `.` prefix/append
  (`:115-123`), `gotparse_number_is_complex` (`:157-160`),
  `gotparse_number_is_int` (`:162-169`), `gotparse_number_is_uint`
  (`:171-178`), `gotparse_number_is_float` (`:180-188`),
  `gotparse_number_uint64` clamp (`:199-203`), and the `+`/`-` complex
  separator scan of `gotparse_number_complex128` (`:225-245`).
- `godoc.x` (607 lines) — `godoc_opt_doc_text` (`:92-99`),
  `godoc_empty_package` (`:101-103`), `godoc_recv_string` (`:124-132`),
  `godoc_ident_list` (`:177-185`), `godoc_record_note` marker grouping
  (`:217-236`), `godoc_bugs_from_notes` BUG body extraction (`:259-273`).

## Model conventions and assumptions

- Strings and bytes are `List Nat` code points/bytes (`strC` converts a Lean
  string literal), matching the byte/ASCII view used throughout the Go
  compatibility layer.  UTF-8 multibyte decoding and Unicode case tables are
  not modelled.
- `getAt d l i` is a total indexed read with default `d`; bounds theorems
  separately show the guarded accesses stay in range.  Lists use structural
  recursion and append only; no `List.set` is used.
- Mutable state in the source is represented by pure state-transition
  functions returning new records: `GScope`, `GPState`, `GNoteGroup`,
  `GErrList`-style lists, etc.  Aliasing, in-place mutation order, allocation
  failure, and runtime `_runtime_fail` panics are abstracted.  Option/Bool
  results identify guard/error paths (`none`, `false`, or a status tag).
- Type/reflection/value models are abstractions over the concrete runtime
  records: `Ty`/`GObj`/`RVal`/`GTok` keep exactly the fields needed by the
  proved helper contracts (kind, names, starts/ends, item/field lists with
  `Nat` element payloads, etc.).  `RVal` list-backed `items`/`fields`
  represent the runtime `[ReflectValue]` arrays; field values are `Nat`.
- Numeric numeric-class predicates in `GotParseMore` take an abstract parse
  oracle (`parseInt : List Nat → Option Int`, `parseFloat : List Nat →
  Option Nat`) rather than a full Go numeric literal parser; the laws cover
  the suffix/empty/gating logic, non-negativity check, and int⊂float
  containment rather than parser correctness.
- Token ids in `GoScannerMore` and `GoParserMore` follow the `gotoken`
  numbering (`ILLEGAL 0`, `EOF 1`, `COMMENT 2`, `IDENT 4`, operators
  `12...58`, `~ 88`).  `gTokName` is a small subset of `token_string` for
  error messages; scanner positions and literals are abstracted in
  `gTokenize` to `(tok, literal)` pairs, and `gExpectMsg` renders the offset
  via `toString` (the exact decimal text is not split into digits).
- Path models in `GoFstestMore` use byte lists and split at `'/'` (47);
  `gfsPatternOk` models only the escape/bracket state machine of
  `pattern_valid`, not full `path.Match` matching.
- `GodocMore` stores note bodies/markers directly; `godoc_opt_doc_text`
  assumes the comment text was already trimmed, and `gdocEmptyPackage`
  models the scalar/list fields relevant to its constructor law.

## Theorem list (45, grouped)

**Shared list helpers (2):** `getAt_lt`, `getAt_ge`.

**`goslices.x` (`GoSlicesMore`) (9):** `takeN_append_dropN`,
`dropN_length_le`, `dropN_length_lt`, `goslicesChunk_contract`,
`bsMid_bounds` (private midpoint bound), `goslicesLowerBound_bounds`,
`goslicesLowerBound_spec`, `goslicesBinarySearch_contract`,
`goslicesBinarySearch_examples`.

**`gotypes.x` (`GoTypesMore`) (6):** `gotypesScopeInsert_existing`,
`gotypesScopeInsert_fresh`, `gotypesScopeLookupChain_contract`,
`gotypesScopeContains_iff`, `gotypesMethodSetLookup_contract`,
`gotypesNewVar_exported_iff`.

**`goreflect.x` (`GoReflectMore`) (4):** `goreflectValueLen_contract`,
`goreflectValueCap_contract`, `goreflectValueIndex_contract`,
`goreflectValueMapLookup_contract`.

**`goast.x` (`GoAstMore`) (4):** `goastCommentMap_contract`,
`goastFilterCommentGroups_contract`, `goastFilterDeclSpecs_contract`,
`goastFilterFile_contract`.

**`goscanner.x` (`GoScannerMore`) (4):** `goscannerErrorString_contract`,
`goscannerErrorJoin_contract`, `goscannerErrorSort_contract`,
`goscannerScanOp_contract`.

**`goparser.x` (`GoParserMore`) (4):** `goparserExpect_contract`,
`goparserTokenize_contract`, `goparserParseResults_contract`,
`goparserImportSpec_contract`.

**`goprinter.x` (`GoPrinterMore`) (4):** `goprinterCommentLines_contract`,
`goprinterCommentGroup_contract`, `goprinterValueSpec_contract`,
`goprinterFileAndFunc_contract`.

**`gofstest.x` (`GoFstestMore`) (4):** `gofstestSplitCompat_contract`,
`gofstestChildSegment_contract`, `gofstestHasChildPrefix_contract`,
`gofstestPattern_contract`.

**`gotparse.x` (`GotParseMore`) (4):** `gotparseUintClamp_contract`,
`gotparseNumberClass_contract`, `gotparseComplexSplit_contract`,
`gotparseChainAdd_contract`.

**`godoc.x` (`GoDocMore`) (4):** `godocRecordNote_contract`,
`godocBugsFromNotes_contract`, `godocIdentList_contract`,
`godocPackageHelpers_contract`.

## Key laws

- **Chunking (`goslicesChunk_contract`):** for guarded `size ≥ 1`, every chunk
  emitted by the loop is non-empty, has length at most `size`, and flattening
  all chunks reproduces the input list.  `takeN_append_dropN`,
  `dropN_length_le`, `dropN_length_lt` support the recursion budget.
- **Binary search (`goslicesLowerBound_*`, `goslicesBinarySearch_contract`):**
  `lowerBoundAux` stays within its bracket and maintains the lower-bound
  invariant on sorted lists: elements before the result are `< target`,
  elements from the result onward are not `< target` (`¬ (_ < target)`).
  `binarySearch_contract` yields `res.1 ≤ length`, the same lower-bound
  invariant, and `res.2 = true ↔ target ∈ items`; examples pin concrete
  results on `[1,2,2,4]`.
- **Scopes and method sets (`GoTypesMore`):** existing-name insertion returns
  the existing object with the scope unchanged; fresh insertion returns
  `none`, appends one entry, makes lookup find the new object, preserves
  lookup of other names, and increases length by one.  `scopeContains_iff`
  characterizes `pos` in `[start, stop]`.  Parent lookup returns local hits
  first and falls back to the parent object list only on miss.  Method-set
  lookup returns a member with matching name and misses iff no entry has that
  name; `new_var` marks a name exported exactly when its first byte is ASCII
  `A-Z` (and the empty name is unexported).
- **Reflect values (`GoReflectMore`):** value length is the string byte
  length, slice/array/map/chan element count, else 0; capacity is channel
  capacity, max(cap, len) for slice/array, else length; `valueIndex` returns
  the in-range item for slice/array/string and `none` outside or for other
  kinds; `value_map_index`/`field_by_name` first-match lookup and map-key
  membership satisfy member/no-member characterizations, and map keys length
  equals field count.
- **Comment maps and filters (`GoAstMore`):** comment-map entries are one per
  comment group; best-child selection chooses an eligible child (`end ≤ pos`)
  with maximum end (rightmost tie), reports `none` iff no child is eligible,
  and is populated whenever an eligible child exists.  Comment-group filtering
  is membership iff `keep`; decl-spec filtering always drops imports
  (`tok = 75`) and drops a `ValueSpec` whose filtered name list is empty;
  func decls keep iff `f name`; file filtering preserves the kept declarations
  and its `hasDecls` flag is true iff at least one declaration is kept.
- **Scanner errors and operators (`GoScannerMore`):** error string has the
  `"scanner: "` prefix and `+9` length; error joining emits no separator for
  empty/singleton and inserts `'\n'` between adjacent messages, preserves
  first-message prefix length, and add/reset maintain list lengths; insertion
  sort by position preserves length and membership and yields a `Pairwise`
  nondecreasing position list.  The maximal-munch operator model returns the
  expected token/consumed pairs for `++`, `+=`, `&&`, `&^=`, `&^`, `&=`,
  `||`, `<<=`, `<<`, `<-`, `<=`, `>>=`, `>>`, `>=`, `==`, `:=`, `...`, `.`
  and empty input.
- **Parser control (`GoParserMore`):** on a matching current token `expect`
  returns that token and increments the index without touching failure state;
  on mismatch it returns the expected-token dummy, leaves the index, sets
  `failed` if it was not already set, and records `expected <what>, found
  <token> at offset <pos>` (or preserves the first message once failed);
  tokenization stops at EOF, routes comments to the comment list, keeps other
  tokens in order, partitions the consumed prefix, and preserves length when
  no EOF appears; result shape is `params` iff `(`, `single` iff not `(` and
  type-start, else `none`; import alias and end-position laws match the
  `pos + lit.length()` formula.
- **Printer assembly (`GoPrinterMore`):** comment lines emit
  `indent ++ line ++ "\n"` for every line (empty list yields empty), comment
  groups concatenate line output, optional doc/expr are empty for `none` and
  their payload for `some`; value specs assemble names, optional type,
  optional `" = "` values; `func` prefix trimming removes exactly leading
  `func`; file header is `"package " ++ name ++ "\n"` and ends in a newline.
- **Filesystem helpers (`GoFstestMore`):** `.` split-compat returns `["."]`
  and other inputs use slash splitting; no-slash input splits to `[input]`;
  first-segment parsing returns `(rest, false)` without slash and `(a, true)`
  for `a ++ "/" ++ b` with no slash in `a`, and its flag is true iff a slash
  exists; child-prefix scan for non-`.` names matches existence of a key
  starting with `name ++ "/"` (length + take characterization); bracket/escape
  pattern state rejects nested `[`, accepts escaped `[` and rejects trailing
  `\`, and all plain non-bracket/non-escape nonempty patterns are valid.
- **Template parse helpers (`GotParseMore`):** `uint64` clamps negative
  `int64` values to 0, is idempotent, and equals 0 iff input ≤ 0; complex
  suffix `'i'` is equivalent to ending in `[105]`; imaginary text fails
  int/uint/float classes; `is_uint ⇒ is_int ⇒ is_float` and empty text is
  false for all classes; complex separator scan returns the last unescaped
  `+`/`-` (ignoring `e`/`E` predecessors) and no-sign bodies yield `none`;
  chain add creates `"." ++ field` on empty pipelines, appends `.`+field
  otherwise, and always produces a nonempty list with the expected length.
- **Doc helpers (`GoDocMore`):** recording a note appends to the first group
  with the marker, otherwise appends a fresh singleton group; marker presence
  is established and total note count increases by one; bug extraction
  contains exactly bodies from `"BUG"` groups, is empty when no `"BUG"` groups
  exist, and includes every body of a `"BUG"` note; ident list length and
  membership are the projected ident names; receiver/optional-doc/package
  helpers have their constructor and empty/default equations.

## Explicit unmodelled gaps (honest summary)

- **Panics/errors/aliasing:** `_runtime_fail` panic branches (e.g. invalid
  `chunk` size, invalid slice bounds, invalid paths), mutation aliasing,
  allocation failure, integer wrap-around, and FFI/runtime behavior are not
  modelled.  Contracts hold on the guarded paths where the source proceeds.
- **`goslices.x`:** the comparator-driven `binary_search_func` / `_func`
  variants and sorting/iterator adapters (`all`, `values`, `backward`,
  `collect`, `append_seq`, `sorted*`) are not re-modelled beyond the Nat
  lower-bound contract; `min_integer` and the existing Pure `GoSlices` laws
  are not duplicated.
- **`gotypes.x`:** full object/package/type constructors, `scope_lookup_parent`
  chains deeper than one parent, method-set ordering/embedded promotion,
  package imports/completeness, selection/initializer strings, and type
  printing beyond Go2 are not modelled; scope objects here reduce to
  name/kind/exported only.
- **`goreflect.x`:** struct-tag parsing, `value_is_zero`, `value_set_*`,
  `value_convert`, `deep_equal`, `zero`, reflect method dispatch, slice/map
  mutation, map iteration order, and recursive array/struct values are not
  re-proved here (Go2 covers tags/type kind/layout/identity/overflow; the
  same-value recursive helpers remain gaps).
- **`goast.x`:** comment-map node identity/source positions, child traversal
  and stringification, `commentmap_filter/update`, full statement/type AST
  construction, and generator/filter semantics beyond the decl-spec loop are
  not modelled; comment-map children are abstract `(end, id)` pairs.
- **`goscanner.x`:** full scanner state machine (literal scanning, numbers,
  strings, runes, comments, error positions/literal buffers), `error_list_less`
  message tie-breaking, `error_list_swap`, and `print_error` are not modelled;
  `gScanOp` covers the maximal-munch operator prefix table subset only, not
  every punctuation/error branch.
- **`goparser.x`:** expression/statement/type parsing (`parse_expr_prec`,
  `parse_type`, `parse_stmt`, `parse_params`, `parse_block`, `parse_file`
  declarations) and error recovery/token construction are only covered for
  control-flow/shape laws; `gTokenize` abstracts scanner positions and
  `gTokName` is a small subset of `token_string`.
- **`goprinter.x`:** full AST statement/declaration rendering, comment text
  splitting (we model the post-split line list), field-list/paren/block/
  switch/for/range layouts, config indentation interactions beyond the
  Go2/Pure helpers, and exact newline/blank-line preservation are not modelled.
- **`gofstest.x`:** `path.clean`/`path.join`/`resolve` symlink loop,
  `list_dir` insertion sort/all_names, `glob`/`sub`, map-FS open/read/stat,
  directory mode synthesis, and full `path.Match` pattern semantics are not
  modelled; `gfsPatternOk` is the escape/bracket validity loop only.
- **`gotparse.x`:** full numeric literal parsing (`parse.integer`/`parse.float`),
  actual float/int conversion, `variable_ident`, pipeline declaration
  complex cases beyond Go2, and template tree/mode accessors are not modelled
  here; numeric classes use abstract parse oracles, and complex split returns
  the separator index rather than float values.
- **`godoc.x`:** comment text extraction/trimming details, synopsis sentence
  boundary logic (Go2 models synopsisCore only), example extraction, package
  building/filtering, HTML/text/markdown output, and note marker validation
  edge cases (Unicode whitespace) are not modelled.
- **Cross-cutting:** Unicode/UTF-8/UTF-16, IEEE floating-point semantics,
  64-bit two's-complement arithmetic, goroutines/channels, filesystem I/O,
  and concrete runtime memory layout are outside these models.
