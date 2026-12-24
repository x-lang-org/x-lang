# Proof Ledger: StdlibLangDataMore

**File:** `formal/XDesign/StdlibLangDataMore.lean`
**Namespace:** `XDesign.Stdlib.LangDataMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibLangDataMore.lean
```
**Check result:** exit 0, no errors and no warnings (the file imports only `Init`; `XDesign.lean` was not modified, so `lake build` was not run with an added import).
**Checks:** 49 `theorem` declarations (`grep -c '^theorem '` = 49); no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` and no `split_ifs` (branch proofs use `by_cases` with `rw [ite_eq_left]` / `rw [ite_eq_right]`, and `omega` for `Nat` arithmetic). `#print axioms` on representative theorems (`doclinkParseInline_wellFormed`, `doclinkParseInline_plain`, `jsonx_number_like_true_iff`, `memx_find_diff_spec`, `memx_alignment_of_laws`) reports only subsets of `[propext, Classical.choice, Quot.sound]`.

## Source under proof

- `stdlib/core/lang/doclink.x` (module `doclink`, 157 lines):
  span records `DocSpanPlain`/`DocSpanItalic`/`DocSpanLink`/`DocSpanDocLink`/`DocSpanList`
  (`doclink.x:9-34`), `doclink_span_list` (`:36-38`), `doclink_parse_inline` (`:40-142`),
  `doclink_spans_text` (`:144-152`), `doclink_span_link` (`:154-156`).
- `stdlib/core/data/jsonx.x` (module `jsonx`, 42 lines):
  `jsonx_is_digit` (`jsonx.x:8-11`), `jsonx_is_number_formatted_like_integer` (`:15-41`).
- `stdlib/core/lang/memx.x` (module `memx`, 194 lines):
  `memx_align_backward` (`memx.x:8-13`), `memx_align_forward` (`:15-24`),
  `memx_align_*_any_align` (`:26-32`), `memx_pow2` (`:34-42`), `memx_align_*_log2` (`:44-56`),
  `memx_align_pointer` (`:58-63`), `memx_copy_forwards`/`backwards` (`:65-87`),
  `memx_find_diff` (`:89-102`), `memx_collapse_repeats` (`:104-116`),
  `memx_contains_at_least_integers` (`:118-147`), `memx_concat_with_sentinel` (`:149-163`),
  `memx_is_valid_align` (`:165-170`), `memx_is_aligned` (`:172-177`),
  `memx_alignment_of` (`:179-188`), `memx_min` (`:190-193`).

## Model conventions and assumptions

- Text is `List Nat` of character codes (`Str`), with ASCII marker constants written as
  decimal numbers (`*`=42, `[`=91, `]`=93, `(`=40, `)`=41, space=32, LF=10, TAB=9, `h`=104,
  `-`=45, `0`=48, `9`=57). Non-ASCII code points are ordinary payload. `cs : String → Str`
  converts literals for concrete tests.
- **doclink.** `DocSpanList` has four parallel lists `kinds/texts/urls/extra`;
  `WellFormed` says all four lengths agree. Span variants are encoded by kind tag
  `0`=plain, `1`=italic, `2`=link/auto-URL, `3`=doc link. The imperative parser
  (`i`, `plain_start`, mutable `spans` pushes) is rewritten as the fuel-indexed suffix
  parser `doclinkParseLoop` carrying a `pending` plain buffer (`pending` = `text[plain_start..i]`)
  and the accumulated spans. `doclinkBreakStop` models the inner scan loops (star, bracket,
  paren, URL-whitespace stops); `doclinkMatchStar`, `doclinkMatchBracket`, `doclinkMatchUrl`
  and `doclinkUrlLen` model the three construct tests (`doclinkUrlLen` uses bounded
  `take 8`/`take 7` comparisons for `https://`/`http://`); `doclinkFlush` models the
  `if i > plain_start` and trailing `if plain_start < length` plain-span emissions.
  Fuel is `text.length + 1`; every parser step consumes at least one input character.
  `doclinkSpansText` concatenates only `texts`, matching `doclink_spans_text`; `doclinkSpanLink`
  returns its argument unchanged.
- **jsonx.** `jsonxIsDigit c := decide (48 ≤ c ∧ c ≤ 57)` (`code >= 48 and code <= 57`).
  The mutable `pos`/`i` loop is rewritten as structural recursion:
  `jsonxUnsignedInteger (c :: rest)` tests the leading zero / first-digit case and then
  `rest.all jsonxIsDigit`; `jsonxNumberLike` strips one optional leading `45` (`'-'`) and
  calls `jsonxUnsignedInteger`. `Option` is not needed because the function is total `Bool`.
- **memx alignment.** `integer` is `Int`; `%` is `Int.tmod` and division for proofs is
  `Int.tdiv` (truncating toward zero, matching the existing memx model in
  `StdlibCompatLang.lean`). `memxPow2` is `1` for non-positive exponents and iterates
  doubling `memxPow2Nat exponent.toNat` otherwise. `memxIsValidAlign` tests
  `0 < alignment ∧ Nat.land alignment.toNat (alignment.toNat - 1) = 0`; the source's
  `alignment & (alignment - 1)` is represented on positive `Int` values via `.toNat`.
  `memxIsAligned` first checks validity, then `address.tmod alignment = 0`.
  `memxAlignmentOf` models the doubling loop with fuel `size.toNat + 1` starting at `1`,
  cast back to `Int`; `size ≤ 1` returns `1`.
- **memx mutable slices.** Generic `[T]` helpers use `List α` with `DecidableEq α` where the
  source uses `==`/`!=`. `memxCopyForwards`/`memxCopyBackwards` both return
  `source.take (min |dest| |source|) ++ dest.drop (min |dest| |source|)`; the overwrite order
  (forwards increasing vs backwards decreasing indices) has the same pure result.
  `memxFindDiff` returns `Option Nat` from structural recursion `memxFindDiffAux` and then
  reports `min` lengths when the common prefix matches but lengths differ.
  `memxCollapseRepeats` is `List.foldl` with `memxCollapseStep`, using `out.getLast? = some element`
  for `out.length() > 0 && out[out.length()-1] == element`.
  `memxContainsAtLeastIntegers` is the nested-loop search `memxSearchLoop` with fuel
  `haystack.length + 1` and `memxMatchesAt` using `drop/take`; `expectedCount`/`found` are `Int`.
  `memxConcatWithSentinel` is `memxConcatSlices slices ++ [sentinel]`, with helper
  `memxSliceLenSum` for concatenated lengths.

## Theorem list (49)

**doclink span-list model and text rendering (7):** `docSpanEmpty_wellFormed`,
`pushSpan_wellFormed`, `docConcat_append_single`, `doclinkSpansText_empty`,
`doclinkSpansText_pushSpan`, `doclink_span_link_id`, `doclink_span_list_fields`.

**doclink scan helpers, flush and well-formedness (7):** `doclinkBreakStop_append`,
`doclinkBreakStop_fst_forall`, `doclinkBreakStop_snd`, `doclinkFlush_wellFormed`,
`doclinkSpansText_flush`, `doclinkParseLoop_wellFormed`, `doclinkParseInline_wellFormed`.

**doclink examples and plain-text roundtrip (5):** `doclinkParseInline_nil`,
`doclinkParseInline_examples`, `doclinkParseInline_spansText_examples`,
`doclinkParseLoop_plain`, `doclinkParseInline_plain`.

**jsonx digit predicate and unsigned recognizer (4):** `jsonx_is_digit_iff`,
`jsonx_is_digit_examples`, `jsonx_all_digits_iff`, `jsonx_unsigned_true_iff`.

**jsonx signed recognizer, rejection laws and examples (4):**
`jsonx_number_like_true_iff`, `jsonx_leading_zero_rejected`,
`jsonx_plus_and_bare_minus_rejected`, `jsonx_number_examples`.

**memx alignment, pow2, log2 and pointer (8):** `memx_align_basic`,
`memx_align_tmod_zero`, `memx_align_idempotent`, `memx_align_bounds`,
`memx_pow2_laws`, `memx_align_log2_nonpos`, `memx_align_pointer_cases`,
`memx_align_examples`.

**memx slice copy (2):** `memx_copy_laws`, `memx_copy_examples`.

**memx diff (2):** `memx_find_diff_spec`, `memx_find_diff_examples`.

**memx repeat collapsing (2):** `memx_collapse_repeats_laws`,
`memx_collapse_repeats_examples`.

**memx substring counting (2):** `memx_contains_at_least_simple`,
`memx_contains_at_least_examples`.

**memx concat with sentinel (2):** `memx_concat_with_sentinel_laws`,
`memx_concat_with_sentinel_examples`.

**memx alignment predicates (2):** `memx_valid_align_and_aligned_iff`,
`memx_valid_aligned_examples`.

**memx alignment-of and min (2):** `memx_alignment_of_laws`, `memx_min_laws`.

## Key laws

- **doclink well-formedness:** every emitted span goes through `pushSpan`, preserving
  `WellFormed` (`docSpanEmpty_wellFormed`, `pushSpan_wellFormed`); `doclinkFlush_wellFormed`
  and the fuel induction `doclinkParseLoop_wellFormed` give `doclinkParseInline_wellFormed`
  for all inputs: `kinds`, `texts`, `urls`, `extra` always have equal length.
- **doclink scan decomposition:** `doclinkBreakStop_append` (the split reassembles the input),
  `doclinkBreakStop_fst_forall` (the prefix contains no stop character), and
  `doclinkBreakStop_snd` (the remainder is empty or starts with a stop character).
- **doclink rendering:** `doclinkSpansText_empty`, `doclinkSpansText_pushSpan` (appending one
  span appends exactly its `text`), `doclinkSpansText_flush` (flushing pending text appends
  `pending`), and `doclink_span_link_id` (the link helper is the identity). `doclinkConcat`
  is associative on single-span append (`docConcat_append_single`).
- **doclink parser facts:** `doclinkParseInline_nil` (empty input gives empty spans);
  `doclinkParseInline_examples` covers plain, italic `*b*`, inline link `[txt](url)`, doc link
  `[fmt.Println]`, auto-URL `https://a`, rejected/malformed openers (`a *b`, `* x*`, `**`),
  and malformed `[a](b` falling back to a doc link for `a` plus plain `(b`; the examples also
  check a plain text followed by an auto-URL. `doclinkParseInline_spansText_examples` shows
  marker removal in rendered text. `doclinkParseLoop_plain` / `doclinkParseInline_plain`
  give the general no-marker roundtrip: if input contains no `*`, `[`, or `h`, parsing yields
  `doclinkFlush text docSpanEmpty` and `doclinkSpansText` returns the input unchanged.
- **jsonx exact characterizations:** `jsonx_is_digit_iff` (`48 ≤ c ≤ 57`);
  `jsonx_unsigned_true_iff` (`"0"`, or nonzero digit followed by digits) via
  `jsonx_all_digits_iff`; `jsonx_number_like_true_iff` (optional leading minus plus an
  unsigned integer). `jsonx_leading_zero_rejected` rejects `0` followed by anything, with or
  without a leading minus; `jsonx_plus_and_bare_minus_rejected` rejects any `'+'`-headed text
  and a bare `"-"`; `jsonx_number_examples` checks `0`, `-0`, `7`, `-42`, `1234567890`,
  empty, `00`, `01`, `-01`, `-`, `+1`, `1.0`, `1e3`, and ` 1`.
- **memx alignment arithmetic:** for `alignment ≤ 0`, both align helpers return the address
  unchanged and the `any_align` wrappers are definitionally equal to the base helpers
  (`memx_align_basic`). For `0 < alignment`, both aligned results are divisible by the
  alignment (`memx_align_tmod_zero`), both are idempotent (`memx_align_idempotent`),
  forward alignment never decreases the address, and backward alignment is `≤ address` for
  non-negative addresses (`memx_align_bounds`). `memx_align_examples` also records the
  truncating-remainder negative-address quirk: forward `(-9, 8) = 0`, forward `(-1, 16) = 16`,
  backward `(-9, 8) = -8`.
- **memx pow2 / log2 / pointer:** `memx_pow2_laws` proves `memxPow2 e = 1` for `e ≤ 0`,
  positivity for every `e : Int`, the successor doubling equation for `memxPow2Nat`, and
  values `1, 4, 1024` (plus `memxPow2 0 = 1`, `memxPow2 (-3) = 1`, `memxPow2 1 = 2`).
  `memx_align_log2_nonpos` handles non-positive log2 alignments and `memx_align_pointer_cases`
  gives `none` for `alignment ≤ 0` and `some (align_forward address alignment)` for positive
  alignment; `memx_align_examples` includes log2 and pointer examples.
- **memx copy:** `memx_copy_laws` gives both output lengths equal to `dest.length`, equality of
  the backwards and forwards functional results, exact `take`/`drop` prefix and suffix laws
  for the copied region, and the nil-source/nil-destination identities; `memx_copy_examples`
  checks concrete values including truncation when `dest` is shorter.
- **memx find_diff:** `memx_find_diff_spec` proves `memxFindDiff first second = none ↔ first = second`
  and, whenever the result is `some i`, that `i ≤ min |first| |second|` and all earlier
  positions agree (`∀ j < i, first[j]? = second[j]?`). `memx_find_diff_examples` checks
  mismatching positions, length-only differences (`some min length`), both empty lists, and
  nil/left-right cases.
- **memx collapse:** `memx_collapse_repeats_laws` proves output length never exceeds input
  length, membership is preserved (`x ∈ collapse items element ↔ x ∈ items`), and when
  `element` does not occur the output is the input list. `memx_collapse_repeats_examples`
  checks runs, all-element input, non-element input, empty input, and non-collapsed repeated
  values.
- **memx contains_at_least:** `memx_contains_at_least_simple` covers `expectedCount ≤ 0`,
  empty needle, and `0 < expectedCount` with a nonempty needle longer than the haystack;
  `memx_contains_at_least_examples` checks repeated occurrences, overlap/reset behaviour,
  empty needle, nonpositive count, and too-short haystack.
- **memx concat:** `memx_concat_with_sentinel_laws` gives length
  `memxSliceLenSum slices + 1`, sentinel membership, and the membership iff
  `x ∈ result ↔ x = sentinel ∨ ∃ part ∈ slices, x ∈ part`. `memx_concat_with_sentinel_examples`
  checks flattening with empty parts, empty slices, and the length-sum helper.
- **memx alignment predicates:** `memx_valid_align_and_aligned_iff` proves non-positive
  alignments are invalid, positive valid alignments are exactly powers of two via
  `Nat.land`, and `memxIsAligned addr align = true ↔ memxIsValidAlign align = true ∧
  addr.tmod align = 0`. `memx_valid_aligned_examples` checks powers of two, non-powers,
  zero, negative, misaligned addresses, and invalid alignments.
- **memx alignment_of / min:** `memx_alignment_of_laws` proves the loop invariant
  `size ≤ value * 2^fuel → size ≤ memxAlignOfLoopNat size value fuel`, the `≤ 1` branch,
  the lower bound `2 ≤ size → size ≤ memxAlignmentOf size`, and concrete rounding-up
  examples (`2→2, 3→4, 5→8, 9→16, 17→32`). `memx_min_laws` proves the two bound laws and both
  `min_eq` equations for `memxMin`.

## Gaps / simplifications (honest)

- **Prior partial coverage / duplication.** These three modules already had partial models
  elsewhere in the repository: doclink and memx in `StdlibCompatLang.lean` (around
  `doclink.x` section at lines 4189-4440 and `memx.x` section at 5788-6279), and jsonx in
  `StdlibData2.lean` (`jsonx.x` section at 1581-1664). This file is a standalone dedicated
  model in `XDesign.Stdlib.LangDataMore` and imports/edits none of those files; the memx
  alignment model deliberately shares the `Int.tmod` convention.
- **doclink source-semantics gap.** The imperative index loop with mutable `i`, `plain_start`
  and `spans` pushes is rewritten by hand into `doclinkParseLoop`/`doclinkBreakStop`/
  `doclinkMatch*`/`doclinkFlush`; there is no formal X statement semantics proving the rewrite
  equivalent. Fuel sufficiency (`length + 1` steps) is argued by "at least one character is
  consumed per step" but not proved as a standalone theorem. Record variants are encoded by
  kind tags; the `auto` flag of `DocSpanLink` is not represented in parse output, and the
  doc-link `import_path`/`name` fields are not split (the source only stores the label in
  `extra`). General markup roundtrip/removal laws (beyond the no-marker `doclinkParseInline_plain`
  and concrete examples) and `doclink_span_link` behaviour other than identity are not proved.
  Non-ASCII text is treated as ordinary `Nat` codes; no UTF-8 decode is modelled.
- **jsonx scope.** Only ASCII digit codes 48..57 and ASCII `'-'`/`'0'` are modelled; Unicode
  digit classes and UTF encodings are out of scope (the source uses character codes directly).
  The mutable position loop is rewritten structurally; there is no multi-character lookahead
  beyond the structural case split, which the exact iff theorems characterize completely.
- **memx machine semantics.** `Int` arithmetic is unbounded, so 64-bit signed overflow/wrap
  and C/X machine-width bit patterns are not modelled. `memxIsValidAlign` models `&` on
  positive alignments via `Nat.land` of `.toNat`; negative alignments take the explicit
  `≤ 0` branch. `memxCopyForwards`/`backwards` share one pure take/drop result, so in-place
  overlapping source/destination aliasing and write order are not modelled (only the
  post-condition of the copied list). `memxFindDiff` exposes equality-iff-none and
  prefix/bounds for `some`; mismatch-at-an-index is proved internally in the auxiliary
  characterization but not exposed as separate exported conjuncts, and no completeness theorem
  for the `some` index is stated. `memxCollapseRepeats` is modelled as `foldl`; idempotence and
  "no adjacent copies of `element`" are not separately proved. `memxContainsAtLeastIntegers`
  uses fuel `haystack.length + 1`; general fuel adequacy, completeness, and the exact count
  semantics are not proved beyond the trivial/too-short laws and examples.
  `memxAlignmentOf` is not proved to return the *smallest* power of two ≥ `size` (nor that its
  loop result is a power of two); only the lower bound `size ≤ alignment_of size`, the `≤ 1`
  branch, loop invariant, and examples are proved. `memxMin` laws are over unbounded `Int`
  order.
