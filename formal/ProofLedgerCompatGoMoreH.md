# Proof Ledger: StdlibCompatGoMoreH

**File:** `formal/XDesign/StdlibCompatGoMoreH.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreH`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreH.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 39 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 39 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 17 `[propext, Classical.choice, Quot.sound]`
- 2 `[propext, Quot.sound]`
- 11 `[propext]`
- 7 `[propext, Classical.choice]`
- 2 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `goconstraint_op_prec_contract`: `[propext]`
- `goconstraint_has_nl_iff`: `[propext, Classical.choice, Quot.sound]`
- `goconstraint_is_valid_tag_contract`: `[propext, Quot.sound]`
- `goconstraint_is_go_build_prefix`: `[propext, Classical.choice, Quot.sound]`
- `goconstraint_is_plus_build_prefix`: `[propext, Classical.choice, Quot.sound]`
- `goconstraint_is_go_build_examples`: `[propext, Classical.choice, Quot.sound]`
- `goconstraint_is_tag_char_examples`, `goconstraint_prefix_of_nil`: no axioms.

## Source under proof

`stdlib/ext/compat-go/goconstraint.x` (885 lines):

- node constructors `goconstraint_tag` (34-36), `goconstraint_not` (38-40),
  `goconstraint_and` (42-44), `goconstraint_or` (46-48);
- line recognizers `goconstraint_is_go_build` (50-78) and
  `goconstraint_is_plus_build` (80-116);
- tag predicates `goconstraint_is_tag_char` (158-160),
  `goconstraint_is_valid_tag` (162-174);
- operator helpers `goconstraint_op_prec` (176-180),
  `goconstraint_combine` (182-187);
- evaluator `goconstraint_eval` (565-599);
- negation normalization `goconstraint_push_not` (601-649);
- conjunct/disjunct splitting `goconstraint_split_or` (651-674),
  `goconstraint_split_and` (676-699);
- literal recognition `goconstraint_is_literal` (701-712);
- expression rendering `goconstraint_expr_string` (511-563);
- version helpers `goconstraint_go_version` (795-804) and
  `goconstraint_min_version` (806-885).

## Model conventions and simplifications

- `ConstraintNode` is modelled as the inductive `GcNode` with the four
  well-formed constructors `tag`, `not`, `and`, `or`. The source record's
  `kind : integer`, `tag : string`, and `left`/`right : Option ConstraintNode`
  fields are represented structurally; malformed nodes with missing children
  or unknown kind integers are outside the inductive model (their source
  fallback branches return `false`/leave one side unchanged).
- `gGcPushNot` mirrors `goconstraint_push_not` on well-formed nodes: NOT
  pushes the negation into the child with flipped polarity, TAG wraps in
  `not` when negated, AND/OR swap when negated. Note that source's special
  case `inner.kind == TAG and not negate -> return x` coincides with the
  flipped-recursion result on well-formed nodes.
- `gGcSplitOr`/`gGcSplitAnd` return `List GcNode` with append flattening; the
  evaluator over a split list (`gGcListOr`/`gGcListAnd`) folds with `||`/`&&`
  starting from `false`/`true`.
- `gGcOpPrec` models `"||"` as code points `[124, 124]`, `"&&"` as
  `[38, 38]`; `gGcCombine` reflects `&& -> and`, everything else -> `or`.
- Tag characters are modelled for ASCII letters (`A-Z`, `a-z`), ASCII digits,
  `_` (95) and `.` (46). The source delegates to `unicode.is_letter` /
  `unicode.is_decimal_digit`; non-ASCII Unicode code points are not modelled.
- `gGcIsGoBuild`/`gGcIsPlusBuild` use `List Nat` code-point strings, strip one
  trailing `\n` (10), reject any remaining newline, and mirror the prefix
  checks (`//go:build` length 10 and `+build` length 6 after `//` and
  space/tab skipping) with the same allowed next-character set (space 32,
  tab 9, CR 13) and exact-prefix-end acceptance.
- `gGcExprString` renders nodes to `List Nat` code-point strings, matching
  `goconstraint_expr_string` parentheses rules (NOT wraps AND/OR, AND wraps OR
  children, OR wraps AND children, associativity leaves same-kind children
  unwrapped).
- `gGcMinVersion` mirrors the signed `sign` propagation (`NOT` flips sign,
  `AND` takes min for negative sign and max for positive, `OR` takes max for
  negative and min for positive); tags are parsed by `gGcParseGo1Tag`
  (`go1` -> 0, `go1.<digits>` with no leading zeros -> decimal value, else
  -1). `gGcGoVersionNat` returns the numeric portion as `Option Nat` (`none`
  for the source empty string), not the `"go1"`/`"go1.N"` string itself.

## Theorems

### `GoConstraintMoreH` (32)

- Evaluator and negation:
  - `goconstraint_eval_constructors`, `goconstraint_eval_examples`,
  - `goconstraint_push_not_eval` (evaluation of negated node matches
    `if negate then !eval x else eval x`),
  - `goconstraint_push_not_false_eval`, `goconstraint_push_not_true_eval`,
  - `goconstraint_push_not_examples`.
- Splitting:
  - `goconstraint_list_or_append`, `goconstraint_list_and_append`,
  - `goconstraint_split_or_eval`, `goconstraint_split_and_eval`,
  - `goconstraint_split_or_nonempty`, `goconstraint_split_and_nonempty`,
  - `goconstraint_split_or_no_or`, `goconstraint_split_and_no_and`.
- Literals, precedence and combination:
  - `goconstraint_is_literal_contract`, `goconstraint_is_literal_examples`,
  - `goconstraint_op_prec_contract`, `goconstraint_op_prec_examples`,
  - `goconstraint_combine_and`, `goconstraint_combine_or`,
    `goconstraint_combine_default`.
- Tags:
  - `goconstraint_is_tag_char_contract`, `goconstraint_is_tag_char_examples`,
  - `goconstraint_is_valid_tag_contract`,
    `goconstraint_is_valid_tag_examples`.
- Build-line recognizers and helpers:
  - `goconstraint_has_nl_iff`, `goconstraint_prefix_of_nil`,
    `goconstraint_prefix_of_spec`,
  - `goconstraint_is_go_build_prefix`, `goconstraint_is_plus_build_prefix`,
  - `goconstraint_is_go_build_examples`,
    `goconstraint_is_plus_build_examples`.
- Rendering and versions:
  - `goconstraint_expr_string_tag`, `goconstraint_expr_string_examples`,
  - `goconstraint_parse_go1_tag_examples`, `goconstraint_min_version_not`,
    `goconstraint_min_version_neg_tag`, `goconstraint_min_version_examples`,
    `goconstraint_go_version_examples`.

## Honest gaps

- **Parsing/formatting/rewriting remainder:** `goconstraint_parse_expr`,
  `goconstraint_parse_plus_build_expr`, `goconstraint_parse`,
  `goconstraint_split_go_build`, `goconstraint_split_plus_build`,
  `goconstraint_plus_build_lines`, and error/syntax messages are not
  modelled. `gGcIsLiteral` does not cover malformed `not` nodes with missing
  children; `push_not` likewise. `gGcExprString` examples cover rendering
  precedence/parentheses; general round-trip with the unmodelled parser is
  not proved. `gGcMinVersion`/`gGcGoVersionNat` omit malformed node fallback
  branches and the string `"go1"`/`"go1.N"` output formatting is reduced to
  its numeric `Option Nat` projection; general min/max algebra laws for
  `AND`/`OR` over arbitrary nodes are only covered by the listed concrete
  cases, `rfl` negation lemma and tag lemmas.
- **Malformed node/domain edges:** unknown `kind` integers, `Option.none`
  children, `CONSTRAINT_MAX_SIZE`/`CONSTRAINT_MAX_OLD_SIZE` parse limits and
  panics are outside the `GcNode` model.
- **Unicode tag characters:** `gGcIsTagChar` covers ASCII letters/digits plus
  `_` and `.`; Unicode letter/digit ranges accepted by the source
  `unicode.is_letter`/`is_decimal_digit` are not modelled.
- **Build recognizers:** the string models use code-point lists and ASCII
  whitespace space/tab/CR/newline; other Unicode whitespace handling in
  `strings.trim` (not modeled here) and `is_go_build`/`is_plus_build`
  split-body functions are not covered. General prefix soundness is proved;
  complete iff characterizations against arbitrary invalid leftovers are
  covered by the listed concrete cases and the prefix lemmas, not by a full
  parser theorem.
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
