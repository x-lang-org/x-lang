# Proof Ledger: StdlibCompatGoMoreL

**File:** `formal/XDesign/StdlibCompatGoMoreL.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreL`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreL.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 13 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 13 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 5 `[propext, Classical.choice, Quot.sound]`
- 1 `[propext, Quot.sound]`
- 7 `[propext]`
- 0 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `goregexp_num_subexp_examples`: `[propext, Classical.choice, Quot.sound]`
- `goregexp_subexp_names_length`: `[propext, Classical.choice, Quot.sound]`
- `goregexp_subexp_index_contract`: `[propext]`
- `goregexp_is_meta_contract`: `[propext]`
- `goregexp_literal_prefix_complete_iff`: `[propext]`
- `goregexp_literal_prefix_is_prefix`: `[propext, Classical.choice, Quot.sound]`

## Source under proof

`stdlib/ext/compat-go/goregexp.x` (268 lines):

- `goregexp_num_subexp` (101-129): capturing-group counting scan with
  escape, character-class and `(?` non-capturing handling.
- `goregexp_subexp_names` (131-140), `goregexp_subexp_index` (142-145).
- `goregexp_longest` (147-149), `goregexp_string` (151-153),
  `goregexp_copy` (155-157), `goregexp_marshal_text` (159-161),
  `goregexp_unmarshal_text` (163-165).
- `goregexp_literal_prefix` (167-186): literal-prefix scan until a meta
  character.
- `goregexp_append_text` (188-190).

## Model conventions and simplifications

- `GRx` carries only the original pattern (`List Nat` code points); the
  compiled regex program is abstracted away. All identity/text helpers are
  modelled on the pattern field.
- `gRxNumSubexpAux` mirrors the source scan state machine (`escaped`,
  `inClass`): backslash toggles escape, `[`/`]` enter/leave a character class,
  and `(` followed by `?` is skipped by the source's non-capturing branch
  (including `(?P<...` given the source's empty inner branch — a quirk
  captured by the examples).
- `gRxSubexpNames` returns `gRxNumSubexp p + 1` empty names (source starts
  with `""` and pushes one empty string per captured subexpression).
- `gRxSubexpIndex` returns `0` for the empty name and `-1` otherwise, matching
  the source's name lookup stub.
- `gRxLiteralPrefixAux` stops at the source meta-character set (`.+*?()|[]{}^$\\`)
  and returns `(prefix, complete)` where `complete` is true when the whole
  pattern was literal.

## Theorems

- `goregexp_num_subexp_examples` (empty, plain, captures, `(?:`, nested,
  character classes, escaped parens, `(?P<...>` quirk).
- `goregexp_subexp_names_length`, `goregexp_subexp_names_mem`,
  `goregexp_subexp_names_examples`.
- `goregexp_subexp_index_contract`, `goregexp_subexp_index_examples`.
- `goregexp_string_copy_longest_contract`, `goregexp_append_text_contract`,
  `goregexp_append_text_examples`.
- `goregexp_is_meta_contract`, `goregexp_literal_prefix_examples`,
  `goregexp_literal_prefix_complete_iff`,
  `goregexp_literal_prefix_is_prefix`.

## Honest gaps

- Match/find/find_all/find_all_string/find_all_string_index replace/split
  (`goregexp_match_string`, `goregexp_find_*`, `goregexp_replace_all_*`,
  `goregexp_split_string`), callback/reader variants (`match_reader`,
  `find_reader_index`, `replace_all_string_func`), `goregexp_expand_string`,
  `goregexp_unmarshal_text`/compile-backed program semantics, `goregexp_new`
  wrappers and error paths are not modelled; those depend on the core regex
  engine and string formatting.
- `goregexp_num_subexp` is certified by concrete examples plus source-quirk
  cases, not a general parser-correctness theorem; `gRxSubexpNames` and
  `gRxSubexpIndex` model the source stubs (no real named-group table).
- `goregexp_literal_prefix` models the meta-character set exactly; escape
  semantics for `\\` inside the prefix are captured as stopping at the
  backslash meta (matching the source `is_meta` check).
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
