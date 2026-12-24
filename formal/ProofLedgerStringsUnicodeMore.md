# Proof Ledger: StdlibStringsUnicodeMore

**File:** `formal/XDesign/StdlibStringsUnicodeMore.lean`
**Namespace:** `XDesign.Stdlib.StringsUnicodeMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib); imports the existing
`XDesign.StdlibStrings` and `XDesign.StdlibText2` models.
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibStringsUnicodeMore.lean
```
**Check result:** exit 0, no errors and no linter warnings. `grep -c '^theorem '`
(and `grep -c theorem`) reports **49** theorem declarations. No placeholders,
custom axioms, or kernel-bypass evaluation are used.

**Axiom audit:** `#print axioms` was run through a temporary file under
`C:/Users/ixion/workspace/tmp/axiom_check_strings_unicode.lean` (a copy of the
module with print commands appended; the deliverable file is unchanged):

| Theorem | Axioms reported |
| --- | --- |
| `trimAscii_eq_trim_space_of_ascii` | `[propext, Classical.choice, Quot.sound]` |
| `compareIgnoreAsciiCase_neg` | `[propext, Classical.choice, Quot.sound]` |
| `replaceLast_append_old` | `[propext, Classical.choice, Quot.sound]` |
| `indexFunc_some_iff` | `[propext, Classical.choice, Quot.sound]` |
| `unicodeCategoryOf_ge_29` | `[propext, Classical.choice]` |

An additional check on `fieldsFunc_eq_of_agree` reported
`[propext, Quot.sound]`; every sample is a subset of
`[propext, Classical.choice, Quot.sound]`.

## Source under proof

New coverage targets helpers in the two stage0-closure modules that were not
already modelled by `StdlibStrings.lean`, `StdlibText2.lean`, or
`StdlibUnicodeData16.lean` (see `ProofLedgerStrings.md`, `ProofLedgerText2.md`,
and `ProofLedgerUnicodeData16.md`). Existing models are reused rather than
re-proved.

| Source | Functions / lines | What is modelled here |
| --- | --- | --- |
| `stdlib/core/text/strings.x` | `strings_is_space` (27–43); `strings_trim_start/end/trim` (241–274); `strings_trim_ascii_start/end/ascii` (1067–1096) | ASCII-whitespace trimmers `trimAsciiStart`, `trimAsciiEnd`, `trimAscii` and their agreement with the Unicode-space trimmers on ASCII text |
| `stdlib/core/text/strings.x` | `strings_compare_ignore_ascii_case` (973–1001); `strings_starts_with_ignore_ascii_case` (1003–1017); `strings_ends_with_ignore_ascii_case` (1019–1035); `strings_find_ignore_ascii_case` (1037–1065) | `compareIgnoreAsciiCase`, `startsWithIgnoreAsciiCase`, `endsWithIgnoreAsciiCase`, `findIgnoreAsciiCase` |
| `stdlib/core/text/strings.x` | `strings_replace_last` (1312–1336), with `strings_last_find_before` (1098–1121) represented via `lastIndex` | `replaceLast` and its last-occurrence decomposition |
| `stdlib/core/text/strings.x` | `strings_index_func` (799–811); `strings_contains_func` (826–837); `strings_map` (898–912); `strings_is_ascii` (914–925) | `indexFunc`, `containsFunc`, `mapStr`, `isAsciiList` |
| `stdlib/core/text/strings.x` | `strings_internal_ascii_whitespace` (1340–1342); `strings_split_ascii_whitespace` (1344–1346); `strings_fields_func` (876–896) | `splitAsciiWhitespace`, and predicate-agreement laws for the existing `takeRun`/`fieldStep`/`fieldsFunc` model |
| `stdlib/core/text/unicode.x` | `choice UnicodeCategory` (18–49); `unicode_category` (55–87); `unicode_is_upper/lower/titlecase` (165–175); `unicode_is_alphanumeric` (280–284); `unicode_is_ascii_whitespace` (257–263, via Text2 model) | `UnicodeCategory`, `unicodeCategoryTable`, `unicodeCategoryOf`, `uniIsAlphanumericCode`, `uniIsUpperCode`, `uniIsLowerCode`, `uniIsTitlecaseCode` |

## Model conventions and assumptions

- X strings are modelled as `List Nat` of Unicode scalar values, matching the
  existing `XDesign.Stdlib.Strings` convention. Inputs `Nat`-valued; source
  checks for negative `integer` counts/indices and `_runtime_fail` panic paths
  are outside the model.
- `unicode_is_ascii_whitespace` is reused from `XDesign.Stdlib.Text2` as
  `uniIsAsciiWhitespace` (`c = 32 ∨ 9 ≤ c ≤ 13`). `strings_is_space` is the
  existing `isSpace` predicate. `isSpace_eq_uniIsAsciiWhitespace_of_lt_128`
  proves the two tables coincide below `128`.
- ASCII case-insensitive helpers are modelled by applying the existing
  pointwise, length-preserving `asciiLowerMap` to the already-verified
  `compareList`, `startsWith`, `endsWith`, and `find` primitives:
  `compareIgnoreAsciiCase a b = compareList (asciiLowerMap a) (asciiLowerMap b)`,
  and analogously for prefix/suffix/find. Since `asciiLowerCode` is exactly
  `unicode_ascii_to_lower` on nonnegative scalar codes and `asciiLowerMap` maps
  elementwise while preserving length, these definitions match the per-scalar
  `unicode.ascii_to_lower` comparison loops in `strings.x`. The existing
  `equalIgnoreAsciiCase_iff` connects them to the already-modelled equality
  helper.
- `replaceLast` uses the existing `lastIndex` model rather than a new mutable
  scan: `some idx → take idx ++ repl ++ drop (idx + old.length)`. This is the
  same before/middle/after split as `strings_replace_last`; the source's
  `strings_last_find_before` scan loop is not modelled separately (see gaps).
  The model is total; the source requires `old ≠ []`, which is only a runtime
  guard.
- `indexFunc` is the structural recursion corresponding to
  `strings_index_func`; the specification `indexFunc_some_iff` is stated with
  `xs.getD i 0`, usable because the theorem also asserts `i < xs.length`.
  `containsFunc` is `xs.any p` (the source loop is a pure predicate scan).
  `mapStr f xs = xs.map f`; `isAsciiList` uses `uniIsAscii` from
  `XDesign.Stdlib.Text2` (i.e. `c ≤ 127`).
- `splitAsciiWhitespace` is `fieldsFunc uniIsAsciiWhitespace text`, reusing the
  existing fuel-indexed field scan. `fieldsFunc_eq_of_agree` is a general
  meta-theorem: pointwise-agreeing separators produce the same field list over
  the existing model. The agreement with `fieldsSpace` is stated for ASCII
  input because Unicode whitespace contains non-ASCII code points.
- `UnicodeCategory` is an inductive type with the 29 source enum values plus
  the `unassigned` fallback. `unicodeCategoryTable` lists the 29 values in
  `unicode.x:57`–`86` order, and `unicodeCategoryOf code` is `getD code
  .unassigned`, matching the branch chain including codes above 28. The
  generated Unicode 16.0.0 data lookup `unicode_data16_category_code` itself is
  not re-encoded here; it is represented by the abstract/detailed models in
  `StdlibUnicodeData16.lean` and `StdlibText2.lean`.
- `uniIsAlphanumericCode`, `uniIsUpperCode`, `uniIsLowerCode`, and
  `uniIsTitlecaseCode` are `Bool` predicates over category codes, matching the
  category-code dispatch in `unicode.x`.
- Concrete examples use `csx` (`String → List Nat`) from `StdlibText2` and
  `by decide`; no `native_decide` is used.

## Theorem list (49)

### 1. ASCII whitespace trimming and predicate agreement (11)

- `isSpace_eq_uniIsAsciiWhitespace_of_lt_128`
- `dropWhileP_eq_of_agree`
- `trimAsciiStart_length_le`
- `trimAsciiEnd_length_le`
- `trimAscii_length_le`
- `trimAscii_idem`
- `trimAscii_all`
- `trimAsciiStart_eq_trimStart_space_of_ascii`
- `trimAsciiEnd_eq_trimEnd_space_of_ascii`
- `trimAscii_eq_trim_space_of_ascii`
- `trimAscii_examples`

### 2. ASCII case-insensitive comparison, prefix/suffix, search (14)

- `compareIgnoreAsciiCase_eq_zero_iff`
- `compareIgnoreAsciiCase_self`
- `compareIgnoreAsciiCase_neg`
- `startsWithIgnoreAsciiCase_true_iff`
- `startsWithIgnoreAsciiCase_append`
- `startsWithIgnoreAsciiCase_of_startsWith`
- `endsWithIgnoreAsciiCase_true_iff`
- `endsWithIgnoreAsciiCase_append`
- `endsWithIgnoreAsciiCase_of_endsWith`
- `findIgnoreAsciiCase_some_iff`
- `findIgnoreAsciiCase_none_iff`
- `findIgnoreAsciiCase_empty`
- `findIgnoreAsciiCase_self`
- `ignoreCase_examples`

### 3. Last-occurrence replacement (5)

- `replaceLast_not_found`
- `replaceLast_cutLast`
- `replaceLast_self`
- `replaceLast_append_old`
- `replaceLast_examples`

### 4. Predicate indexing, scalar map, ASCII test (8)

- `indexFunc_some_iff`
- `indexFunc_none_iff`
- `containsFunc_eq_indexFunc`
- `mapStr_length`
- `mapStr_comp`
- `mapStr_idem_of_idem`
- `isAsciiList_true_iff`
- `isAsciiList_examples`

### 5. Predicate-field agreement and ASCII-whitespace splitting (5)

- `takeRun_eq_of_agree`
- `fieldStep_eq_of_agree`
- `fieldsFunc_eq_of_agree`
- `splitAsciiWhitespace_spec`
- `splitAsciiWhitespace_eq_fieldsSpace_of_ascii`

### 6. Unicode category mapping and classification predicates (6)

- `unicodeCategoryOf_ge_29`
- `unicodeCategoryOf_examples`
- `uniIsAlphanumericCode_iff`
- `uniIsAlphanumericCode_disjoint_punct`
- `uniUpperLowerTitle_iff`
- `uniUpperLowerTitle_imp_letter`

## Key laws proved

- **Whitespace tables and trimming:** on scalars `< 128`, `strings_is_space`
  equals `unicode_is_ascii_whitespace`. Pointwise predicate agreement transfers
  through `dropWhileP`; consequently, on ASCII text `trimStart`/`trimEnd`/`trim`
  over Unicode spaces equal `trimAsciiStart`/`trimAsciiEnd`/`trimAscii`.
  Lengths never increase, trimming is idempotent, all-whitespace input becomes
  empty, and concrete leading/trailing/both-side examples reduce.
- **Case-insensitive helpers:** `compareIgnoreAsciiCase a b = 0` iff
  `equalIgnoreAsciiCase a b = true`; comparison is reflexive and negates under
  operand swap. Prefix/suffix queries are characterized by decompositions of
  the lowercased maps, append laws hold, and ordinary prefix/suffix implies the
  ignore-case versions. `findIgnoreAsciiCase` satisfies exact least-occurrence
  `some`/`none` specifications, matches the empty needle at `0`, and finds a
  string in itself at `0`. Concrete mixed-case examples are checked.
- **Last replacement:** absent needle leaves text unchanged; successful
  replacement decomposes through `cutLast`; replacing `old` by itself is the
  identity; `replaceLast (t ++ old) old repl = t ++ repl`; overlapping and
  untouched concrete examples are checked.
- **Predicate helpers:** `indexFunc` returns exactly the least satisfying index
  (`some`/`none` specifications with `getD`), and `containsFunc` is true iff
  `indexFunc` returns some index. `mapStr` preserves length, composes, and is
  idempotent whenever the scalar map is idempotent. `isAsciiList` is true iff
  every scalar is at most `127`.
- **Field splitting:** pointwise agreement of separator predicates is preserved
  by `takeRun`, `fieldStep`, and the fuel-indexed `fieldsFunc`. Every field of
  `splitAsciiWhitespace` is non-empty and free of ASCII whitespace, and on ASCII
  text it equals `fieldsSpace`.
- **Unicode category:** category codes at least `29` map to `unassigned`;
  representative codes (`0`, `1`, `8`, `22`, `25`, `27`, `28`, `29`, `100`) are
  checked. Alphanumeric category codes are exactly letter codes `≤ 4` or number
  codes `8..10`, and are disjoint from punctuation codes `11..17`. Upper,
  lower, and titlecase predicates are exactly codes `0`, `1`, and `2`, and each
  implies a letter category.

## Honest gaps and simplifications

- `strings.x` helpers still not modelled in this file: `strings_last_find_before`
  (its scan loop is represented through `lastIndex` in `replaceLast`),
  `strings_rsplit`, `strings_rsplit_n`, `strings_rsplit_terminator`,
  `strings_split_terminator`, `strings_split_inclusive`, `strings_split_after*`
  beyond existing `splitAfterN`, `strings_fields_n`, `strings_find_ignore_ascii_case_from`
  (the `start`-clamped form), `strings_last_index_func`, `strings_trim_start_func` /
  `strings_trim_end_func` / `strings_trim_func` wrappers (the underlying
  `trimStart`/`trimEnd`/`trim` predicate laws already exist in
  `StdlibStrings.lean`), `strings_clone`, `strings_is_empty`, ASCII lower/upper
  Unicode-table wrappers (`strings_to_upper`/`to_lower`/`to_title`), and
  `strings_fixed` (delegates to `floattext`). Existing models for
  `strings_split`, `strings_fields`, `strings_lines`, padding, `strings_replace`,
  limited splits and set/func trimming are not re-proved here.
- The ASCII case-insensitive helpers are defined via `asciiLowerMap` applied to
  the existing primitives rather than by re-translating each source `while`
  loop; the equivalence uses elementwise/length-preserving properties of the
  lower map (`asciiLowerCode` equals `unicode_ascii_to_lower` on nonnegative
  codes) and the existing `equalIgnoreAsciiCase_iff`, but the per-loop
  branch-for-branch induction is not repeated. `compareIgnoreAsciiCase` uses
  `compareList` on lowered maps; its `-1/0/1` outputs are represented as `Int`.
- `replaceLast` is total on all `Nat` lists; the source's `_runtime_fail` for an
  empty `old` is not modelled. The `replaceLast_append_old` law also holds for
  `old = []` in the model, where `lastIndex` treats the empty needle as matching
  at the end.
- `uniIsAlphanumericCode` and the upper/lower/titlecase predicates act on the
  numeric category code; they do not re-run the Unicode data lookup. The
  `UnicodeCategory` enum table is concrete for codes `0..28` and `unassigned`
  for larger codes, but no theorem proves exhaustively that all 29 constructors
  are pairwise distinct in the table beyond the checked representatives and the
  `≥ 29` fallback. Full mapping/expansion behavior for
  `unicode_to_upper/lower/fold/title` remains in the existing
  `StdlibText2.lean` / `StdlibUnicodeData16.lean` models.
- `fieldsFunc_eq_of_agree` and `splitAsciiWhitespace` inherit the existing
  fuel-indexed `fieldsFunc` model with fuel `length + 1`; they are not a direct
  proof of the source's mutable-index loop. Equivalence is only claimed for
  pointwise-agreeing separators on the same list, and ASCII-vs-Unicode
  splitting agreement holds on ASCII input, not for non-ASCII whitespace.
- No theorem covers negative integer inputs or runtime error messages from
  `_runtime_fail`; all models are total functions on `Nat`/`List Nat`.
