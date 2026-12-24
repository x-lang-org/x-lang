# Proof Ledger: StdlibCompatGoMoreI

**File:** `formal/XDesign/StdlibCompatGoMoreI.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreI`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreI.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 26 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 26 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 15 `[propext, Classical.choice, Quot.sound]`
- 7 `[propext]`
- 3 `[propext, Classical.choice]`
- 1 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `gobuild_is_dir_slash_suffix`: `[propext, Classical.choice]`
- `gobuild_list_contains_iff`: `[propext, Classical.choice, Quot.sound]`
- `gobuild_merge_strings_aux_mem`: `[propext, Classical.choice, Quot.sound]`
- `gobuild_is_known_goos_contract`: `[propext, Classical.choice, Quot.sound]`
- `gobuild_target_separator_contract`: no axioms
- `gobuild_take_until_quote_none`, `gobuild_no_quote_drop`,
  `gobuild_quoted_at_no_quote`: `[propext]`

## Source under proof

`stdlib/ext/compat-go/gobuild.x` (668 lines):

- `gobuild_is_dir` (115-122): structural directory-name predicate.
- `gobuild_split_path_list` (128-133), `target_list_separator` (135-137).
- `gobuild_is_local_import` (139-146): local import path predicate.
- `is_known_goos` (202-210), `is_known_goarch` (212-220).
- `gobuild_arch_char` (286-290), `gobuild_arch_char_error` (292-294).
- `gobuild_to_slash` (302-314): backslash-to-slash loop.
- `gobuild_quoted_at` (401-414): quoted-string extraction from a line.
- `gobuild_list_contains` (441-448), `gobuild_merge_strings` (450-458).

## Model conventions and simplifications

- Strings are `List Nat` code points via `strC`; lists of strings are
  `List (List Nat)`.
- `gBIsDir` mirrors empty/`.`/`..`/trailing `/` or `\` checks using
  `gBLast?`.
- `gBIsLocal` mirrors the first-character cases of `gobuild_is_local_import`:
  leading `.` with exact `.`, `..`, `./...`, `../...`; leading `/` or `\`
  returns true; other values false.
- `gBSplitSemi` models `strings.split(text, ";")` with the source's
  empty-input fast path returning `[]`.
- `gBToSlash` is the character map `92 -> 47`; `gBContains` and `gBMerge`
  mirror linear membership and deduplicating append (`dst` mutated to include
  missing `src` elements in order).
- `gBGoosList`/`gBGoarchList` are the exact source table strings converted to
  code-point lists; `gBIsKnownGoos`/`gBIsKnownGoarch` use `gBContains`.
- `gBTakeUntilQuote`/`gBQuotedAt` mirror the first-quote then second-quote
  scanning; a missing opening or closing quote yields `[]`.

## Theorems

### `GoBuildMoreI` (26)

- Directory/local path:
  - `gBLast?_snoc`, `gobuild_is_dir_examples`,
    `gobuild_is_dir_slash_suffix`,
  - `gobuild_is_local_import_examples`, `gobuild_is_local_import_slash`,
    `gobuild_is_local_import_backslash`.
- Path list splitting:
  - `gobuild_split_path_list_examples`,
    `gobuild_target_separator_contract`.
- Architecture constants:
  - `gobuild_arch_char_contract`.
- Slash normalization:
  - `gobuild_to_slash_length`, `gobuild_to_slash_no_backslash`,
    `gobuild_to_slash_idempotent`, `gobuild_to_slash_examples`.
- Membership/merge:
  - `gobuild_list_contains_iff`, `gobuild_list_contains_examples`,
  - `gobuild_merge_strings_aux_mem`, `gobuild_merge_strings_mem`,
    `gobuild_merge_strings_examples`.
- Known platform tables:
  - `gobuild_is_known_goos_contract`, `gobuild_is_known_goarch_contract`,
    `gobuild_known_lists_length`, `gobuild_is_known_examples`.
- Quoted strings:
  - `gobuild_take_until_quote_none`, `gobuild_no_quote_drop`,
    `gobuild_quoted_at_no_quote`, `gobuild_quoted_at_examples`.

## Honest gaps

- `gobuild_is_abs_path`, `gobuild_join_path`, `gobuild_match_tag`,
  `gobuild_has_go_os_arch_suffix`, `gobuild_match_file`, `gobuild_src_dirs`,
  `gobuild_empty_package`, `gobuild_tool_dir`, `gobuild_has_subdir`,
  `gobuild_open_file`/`read_dir`, `gobuild_package_name`/`package_doc`,
  `gobuild_collect_imports`, `gobuild_sort_entries`, package import
  resolution and all filesystem-dependent functions are not modelled.
  `gBLast?` helper is only used for the dir predicate; `gobuild_split_path_list`
  is modelled for ASCII `;` code 59 and the `strings.split` result convention.
  The path/context record (`GoBuildContext`) and `cgo_enabled`/tags/release
  version logic are not modelled; `is_known_goos`/`goarch` are proved for the
  exact source name tables only.
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
