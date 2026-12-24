# Proof Ledger: StdlibCompatGoMoreF

**File:** `formal/XDesign/StdlibCompatGoMoreF.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreF`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreF.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`; all contract theorems themselves are verified without warnings.
**Checks:** 31 `theorem` declarations (all named below); no `sorry`, `admit`,
custom `axiom`, `native_decide`, `List.set`, or `split_ifs` in code. `#print axioms`
on representative theorems (`goprinter_field_list_contract`,
`goscanner_scan_number_contract`, `goreflect_append_contract`,
`gotypes_basic_info_string_contract`, `goast_spec_position_contract`) reports
only subsets of `[propext, Classical.choice, Quot.sound]` (the last reports
`[propext, Classical.choice]`).

## Source under proof

All sources are under `stdlib/ext/compat-go/`:

- `goprinter.x` (508 lines): `goprinter_field_list` / `_with_parens`
  (129-146), `goprinter_block` (148-161), `goprinter_if` (208-232),
  `goprinter_block_contents` (247-265), `goprinter_for` (291-332),
  `goprinter_range` (334-361), `goprinter_gen_decl` (375-392),
  `goprinter_spec` and `goprinter_fprint`/`_config_fprint` (403-508),
  `goprinter_default_config` (32-34).
- `goscanner.x` (547 lines): comment branches of `goscanner_scan`
  (129-179), identifier branch (180-198), `goscanner_scan_number`
  (317-404), `goscanner_scan_string` / `goscanner_scan_char` (406-432),
  `goscanner_scan_raw_string` (434-451).
- `gofstest.x` (867 lines): `gofstest_split_compat` / `_split_slash`
  and `gofstest_has_child_prefix` / `_starts_with` (184-239),
  `gofstest_list_dir` (240-336), `gofstest_all_names` (564-589),
  `gofstest_pattern_valid` and `gofstest_map_fs_glob` (601-651).
- `goslices.x` (551 lines): `goslices_max` / `_max_func` and
  `goslices_min` / `_min_func` (354-414),
  `goslices_binary_search_func` (530-544).
- `gotypes.x` (1895 lines): `gotypes_basic_info_string` (587-617),
  `gotypes_lookup_method` / `_func_method_name` and
  `gotypes_lookup_field_or_method` (894-941),
  `gotypes_struct_*`, `gotypes_tuple_*`, `gotypes_union_*` and
  `gotypes_named_*` accessors (1501-1544, 1552-1560).
- `goreflect.x` (2855 lines): `goreflect_make_slice` (1479-1495),
  `goreflect_append` (1706-1732), `goreflect_copy` (1733-1742),
  `goreflect_value_field_by_index` (1993-2009).
- `goast.x` (1819 lines): option/field/field-list/basic-lit/comment
  helpers (496-584), block/empty/return/case-clause ends (699-703,
  815-838), function-type/declaration/if/composite/ident helpers
  (713-755), and declaration/spec/branch/ellipsis/assign/gen-decl helpers
  (757-844).

Earlier ledgers inspected before choosing these targets:
`ProofLedgerCompatGo2.md`, `ProofLedgerCompatPure.md`,
`ProofLedgerCompatGoMore.md` through `ProofLedgerCompatGoMoreE.md`,
`ProofLedgerCompatGoReflectMore.md`, `ProofLedgerCompatGoReflectMoreB.md`.
The contracts below target families not already modelled there and do not
repeat existing theorem names.

## Model conventions and assumptions

- Strings, bytes, identifiers, comments and literal text are `List Nat`;
  `strC` converts Lean strings to code points. Optional values use
  `Option`; positions and lengths are `Nat`, with `0` used as the
  "missing/zero" position where the Go compatibility source does so.
- Every model is pure. Stateful scanners/printers return the observable
  result (or result plus remaining input); callbacks abstract over
  sub-renderers, indentation, token lookup, path matchers and comparators.
  No runtime mutation, panic/exit, FFI, aliasing or allocation failure is
  modelled.
- `goprinter.x`: `GpField` holds pre-rendered names and optional type text;
  `gpFieldText` and `gpJoinComma` reproduce the exact comma-space join and
  the source's trailing blank after rendered names. `gpBlock` takes an
  indentation callback and pre-rendered statement lines. `GpIfM`/`GpElseM`
  use fuel for nested `else if` chains (source recurses structurally on the
  finite AST). `gpGenDecl`, `gpSpecLine` and `gpFprintWith` use callbacks
  for inline/grouped specs and the four fprint node kinds.
- `goscanner.x`: quoted/raw literal models return `(body, closed)` for a
  prefix scan, with explicit error-message lists; line/block comment scans
  return the comment body and termination flag. `gsScanNumber` returns
  `(literal, remaining, tokenTag)` where tags `5`, `6`, `7` stand for
  INT, FLOAT and IMAG. Identifier scanning takes `start`/`cont` predicates
  and separates the consumed prefix from the untouched suffix.
- `gofstest.x`: paths are lists of slash-separated segments
  (`List (List Nat)`); the root `.` is `[]` and valid file paths have
  nonempty non-dot segments. `gfChildOf`/`gfCollect` model directory entry
  extraction and de-duplication with an "implicit/dir" boolean OR flag.
  `gfAllNames` computes ancestor closures over the supplied keys (not a
  filesystem map); `gfGlob` takes pattern-validity and pattern-match
  callbacks so only the filtering shell is asserted.
- `goslices.x`: comparator search uses `gsCmpMono` as an explicit
  monotonicity premise; `gsGet` is total with default `0` for out-of-range
  indices, while all contract claims concern in-range indices. Max/min
  models specialize the generic comparator to integer order and return
  `Option Int`, with `none` exactly for `[]`.
- `gotypes.x`: `basic_info_string` is modelled directly over bit masks
  `1,2,4,8,16,32,64`, preserving the source's exact separator/order and
  the unsigned-only quirk. Struct/named/union/tuple accessors use a safe
  `gtListGet?` returning `Option` rather than runtime bounds failure.
  Method/field lookup is over simplified `GtTyM`/`GtTyF` types (named
  method tables, pointers, structs, other kinds); no full type graph,
  objects, scopes, sizes or identity algorithms are included.
- `goreflect.x`: a slice is `{ items : List Nat, cap : Nat, nilFlag : Bool,
  kind : Nat }` with slice kind `23`; `make_slice` replicates zeros and
  clamps capacity up to length. Append capacity growth is a fuel-bounded
  doubling pass; `copy` copies the shorter length prefix and preserves the
  destination suffix. Field-by-index walks a small record/leaf tree with
  optional child lookup.
- `goast.x`: `GaFieldM`, `GaFieldListM`, `GaFuncTypeM`, `GaFuncDeclM`,
  `GaIfM`, spec records and statement records model only position/end
  metadata with abstract child positions. `gaLastD` selects the last list
  element or a default. Spec position/end contracts are conditional on
  the `Option` fields rather than fixed concrete source values.
- Tactic discipline: no `split_ifs`; case splits use `by_cases` plus
  `ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`, and `by decide`
  is used only on closed concrete goals. All helper facts are private
  `Prop`-valued definitions; the only public `theorem`s are the contract
  theorems listed below.

## Theorem list (31)

**`goprinter.x` (6):** `goprinter_field_list_contract`,
`goprinter_gen_decl_contract`, `goprinter_block_contract`,
`goprinter_if_contract`, `goprinter_for_range_contract`,
`goprinter_spec_fprint_contract`.

**`goscanner.x` (5):** `goscanner_scan_quoted_contract`,
`goscanner_scan_raw_string_contract`, `goscanner_comment_scan_contract`,
`goscanner_scan_identifier_contract`, `goscanner_scan_number_contract`.

**`gofstest.x` (4):** `gofstest_child_extract_contract`,
`gofstest_list_dir_collect_contract`, `gofstest_all_names_contract`,
`gofstest_glob_filter_contract`.

**`goslices.x` (3):** `goslices_binary_search_func_contract`,
`goslices_max_func_contract`, `goslices_min_func_contract`.

**`gotypes.x` (4):** `gotypes_basic_info_string_contract`,
`gotypes_accessors_contract`, `gotypes_lookup_method_contract`,
`gotypes_lookup_field_or_method_contract`.

**`goreflect.x` (4):** `goreflect_make_slice_contract`,
`goreflect_append_contract`, `goreflect_copy_contract`,
`goreflect_field_by_index_contract`.

**`goast.x` (5):** `goast_option_field_positions_contract`,
`goast_block_and_clause_end_contract`, `goast_func_if_end_contract`,
`goast_spec_position_contract`, `goast_decl_assign_end_contract`.

## Key laws

- **Go printer.** `gpJoinComma` and `gpFieldText` give exact comma-space
  joins and the trailing space after names (e.g. `fieldList [a,b]` with
  no type renders `(a, b )`); field lists are parenthesized and
  `gpFieldListWithParens` is definitionally equal to `gpFieldList`.
  `gpGenDecl` has three exact branches: grouped `keyword (\n ... )` when
  `lparen ≠ 0`, bare keyword for no specs, and `keyword <inline spec>` for
  an inline first spec. Blocks emit `{`, skip empty statement lines,
  indent nonempty lines one level, and close at the base level;
  `gpBlockContents` agrees with `gpBlock`. `gpIf`/`gpElse` give exact
  `if [init; ]cond body [else ...]` formatting and nested `else if` with
  fuel. `gpFor`/`gpRange` give exact semicolon/range spacing including
  empty init and cond. Spec lines prepend doc text for import/value/type
  kinds, ignore doc for `other`, always end in `\n`; fprint dispatches
  exactly to file/func/gen/statement renderers and default config is
  `(0, 8, 0)`.
- **Go scanner.** Quoted scanning distinguishes ordinary, escaped and
  unterminated prefixes, returns the exact `string not terminated` error
  text only when unclosed, and handles backslash escapes and closing
  quote/char token selection. Raw scanning stops at the closing backtick,
  reports the exact raw-string error when unclosed, and consumes a prefix
  of the input. Line comments stop before newline and never contain `10`;
  block comments include the closing `*/` and report the exact
  `comment not terminated` error. Identifier scanning partitions input
  into a prefix of `cont`-matching code points and the remaining suffix
  (empty or starting with a non-matching point); `start` decides whether
  any identifier is consumed. Number scanning consumes a prefix (with the
  general prefix law stated for non-`0x/0X` inputs), returns token tags
  for integers/floats/imaginary literals, and concrete checks cover
  `123+`, `12.5+`, `1e+2`, `12e`, `42i`, `0xFF`, `0x1p2`, `0x1.8p1`,
  `0b1010`, `0o77`, `0`, `.5`, `1x` and empty input.
- **Go fstest.** `gfStripPrefix` succeeds with `rest` iff
  `key = pre ++ rest`. Child extraction returns a nonempty first segment
  and a boolean flag; `gfChildEntry` rejects `.` and forces the directory
  flag when `dir = true`. Collection merges duplicate names by boolean OR,
  is duplicate-free, and its membership laws say `(x, true)` occurs iff
  some non-`.` key under `pre` contributes child `x` with
  `implicit || dir = true`; the plain name projection is the
  corresponding existential. `all_names` membership is exactly
  `x = kk.take j` for a valid supplied key `kk` and `1 ≤ j ≤ length kk`;
  the result contains no duplicates and no `[]`, omits ancestors of empty
  keys, and includes each nonempty key. Glob filtering keeps exactly
  matching names, never increases length, returns `.err` for invalid
  patterns, and returns `.ok` with the filtered list for valid patterns.
- **Go slices.** Under the monotonicity premise, comparator binary search
  returns a split point `res` with all left positions comparator-negative,
  all right positions nonnegative, and `found = true` iff the comparator
  reports zero at `res`; the concrete `[1,2,2,4]`, target `2` search
  returns `(1, true)` (duplicate-preserving lower bound, matching the
  model's comparator search). Max/min return `none` exactly for `[]`,
  and any returned extremum is a member of the list and a bound for every
  member (`x ≤ m` for max, `m ≤ x` for min); accumulator fold equations
  and examples are included.
- **Go types.** `basic_info_string` ignores `kind` and reproduces the
  exact flag order and separator quirks: flag `4` alone yields empty
  output, flag `6` yields `is unsigned integer`, flag `7` yields
  `is booleanis integer, is unsigned integer` (missing space after
  `boolean`), and all flags `127` yield the exact concatenated phrase.
  Accessors return `some` for in-range indices, `none` at/after list
  length, exact lengths for struct/named/union/tuple, and concrete lookup
  examples. Method lookup returns `none` iff no method name matches,
  `some` only from an existing name/type entry, prepends the matching
  head, recurses through pointers and returns `none` for other kinds.
  Field-or-method lookup strips named/pointer underlying layers, gives
  fields precedence over methods (concrete test when both exist), falls
  back to methods and returns `none` when neither exists.
- **Go reflect.** `make_slice` has exactly `length` zero items, capacity
  `max length capacity`, is nonnil (`nilFlag = false`), and has kind `23`
  including zero-length cases. A non-slice append is the identity; a slice
  append concatenates values, sets `nilFlag = false`, has capacity at
  least the new length and at least the old capacity, and its membership
  is exactly old-items membership or new-values membership. Copy returns
  the count `min dst.length src.length`, preserves destination length,
  copies exactly the shorter prefix and keeps the destination suffix;
  when `dst.length ≤ src.length` the result is `src.take dst.length`, and
  when `src.length < dst.length` it is `src ++ dst.drop src.length`.
  Field-by-index on `[]` returns the original value; on a record it
  follows a valid child index or returns `none` at/after length; on a leaf
  it returns `none`; any successful result decomposes into a valid first
  child and successful continuation.
- **Go AST.** Option position/end helpers return `0` for `none`; field
  positions prefer names then type; field ends prefer tag end then type
  end; field-list ends use `closing + 1`, otherwise the last field's end
  or `0`, and a closed list's position/end laws track open/close markers.
  Basic literal end prefers `valueEnd` then `valuePos + length`; comment
  end is `slash + text.length`.
  Block end prefers `rbrace + 1`, else last statement end or `lbrace`;
  empty statement, return (`ret + 6` when empty), case clause
  (`colon + 1` when empty) and their nonempty last-element laws are
  proved. Function type/declaration ends prefer result end, body end, or
  fallback parameter/type end; if end prefers else end, composite position
  prefers type position, and ident-to-node preserves the ident tag.
  Import/value spec positions follow doc → name/names → path/type;
  value spec end follows comment → last value → type end; type spec end
  follows comment → type end. Branch and ellipsis ends prefer label/content
  and use token length or `+ 3` fallback. Assignment position/end laws
  cover empty lhs, nonempty lhs, empty rhs, and nonempty rhs last element.
  Gen-decl end is `rparen + 1` when `rparen ≠ 0`, with concrete empty-spec
  and last-spec examples for the fallback.

## Gaps / simplifications (honest)

- **Partial coverage overall.** This file covers seven modules
  (`goprinter.x`, `goscanner.x`, `gofstest.x`, `goslices.x`, `gotypes.x`,
  `goreflect.x`, `goast.x`) and proves 31 bundled contract theorems.
  The other named target modules `gotoken.x`, `gosym.x`, `gofmtx.x`,
  `goconstant.x`, `goiter.x`, `goquick.x`, `goscan.x`, `goimporter.x`,
  `goiotest.x`, `gobx.x`, `goregexp.x`, `goconstraint.x`, `goembed.x`,
  `golog.x`, `gobytesx.x`, `gorand2.x`, `gorand.x`, `gotmpl.x`,
  `goexpvar.x`, `goparser.x`, `gotparse.x`, `godoc.x` and other compat-go
  modules are not modelled in this file. Existing ledgers cover parts of some of them; those
  existing ledgers were inspected but this file does not claim complete
  module coverage.
- **`goprinter.x`:** rendering is abstracted through pre-rendered text and
  callbacks; the full Go AST, comment attachment, raw-format/tabwriter
  behavior, source positions, switch/type-switch/decl/file bodies and
  actual recursive printer state are not modelled. `gpIf` truncates
  nested `else if` beyond its fuel bound. `gpBlockContents` is modelled
  by the shared observable block layout rather than a separate branch.
- **`goscanner.x`:** scanner state (`offset`, line/column, token
  position, accumulated errors) is not modelled; scanners return prefixes
  and closed flags. Number scanning simplifies malformed multi-exponent /
  multi-dot corners; the general prefix theorem excludes initial `0x/0X`
  inputs, while hex forms are checked by concrete examples. Identifier
  character classification and keyword lookup are callbacks, not Unicode
  tables. Operator scanning, whitespace skipping, comment-token mode,
  error sorting/merging and exact error positions are omitted.
- **`gofstest.x`:** paths are segment lists rather than strings; the
  `MapFS` map, resolution (`resolve`), open/read/stat/readlink/sub
  operations and symlink handling are omitted. `all_names` proves
  ancestor membership and uniqueness but not output sorting order; glob
  path matching is a callback, so only pattern-validity dispatch and the
  filtering shell are proved, not the glob-pattern semantics itself.
  `gofstest_contains_text` and error values are omitted.
- **`goslices.x`:** only comparator lower-bound binary search is modelled,
  and only under the explicit monotonicity predicate `gsCmpMono`;
  comparator order and `Int` comparison encoding are abstract. Max/min
  specialise the generic comparator to integer order rather than proving
  generic comparator adaptation. In-place mutation/index errors, sorting,
  stable sort, clone/chunk/compact/delete/insert/replace and iterator
  functions are not modelled.
- **`gotypes.x`:** only `basic_info_string`, four simplified accessor
  families and two simplified lookup functions are modelled. The full
  `GoTypeNode` graph, `underlying`/named/alias/type-param recursion,
  identity/assignability/convertibility/implements/satisfies, sizes,
  scopes, objects, packages, checker and error layers are omitted;
  accessors return `Option` rather than runtime bounds panics and method/
  field lookup flattens named/pointer layers into small records.
  `basic_info_string` ignores `kind` (as the source does) and preserves
  the source's unsigned-only quirk (flag `4` alone gives empty output).
- **`goreflect.x`:** a slice is a flat list model; pointers, aliasing,
  reflection handles, maps, channels, functions, interfaces, struct tags,
  method sets, value conversion/overflow, panic behaviour and runtime
  allocation are omitted. Append capacity growth is fuel-bounded and the
  contract proves lower bounds (at least old capacity and new length)
  plus examples, not the exact final capacity formula for arbitrary
  inputs. `copy` returns a new list rather than mutating a shared slice.
- **`goast.x`:** only coordinate/end helper subsets are modelled; the full
  AST constructors and other end helpers (such as `goast_commclause_end`),
  `goast_pos`/`goast_end` dispatch across all node shapes, comment maps,
  filtering, walking/inspection, stringify/fprint
  and package helpers are omitted. Child positions are abstract `Nat`
  fields; `gaFuncTypeM`/`GaValueSpecM`/etc. collapse several source
  option/struct combinations, and the spec/declaration theorems are
  conditional over these abstract records. `gaValueSpecEnd` uses the
  list-last helper; source token-string lengths are abstracted to
  `tokLen`/`tokPos` fields. `gaAssignStmtEnd` on a nonempty RHS list is
  proved equal to `gaLastD p rhs` after unfolding, with concrete end
  examples; general last-element membership for every AST helper is not
  asserted.
- **General:** error messages are modelled as lists only for the scanner
  families above; error recovery, token positions and scanner state are
  not verified. Runtime panics, `Option.none` error distinctions beyond
  those stated, I/O/filesystem effects, concurrency, FFI and memory
  layout are outside the models. Theorems bundle many conjuncts per
  function family rather than exposing one theorem per individual source
  branch; all bundled names are listed above.
