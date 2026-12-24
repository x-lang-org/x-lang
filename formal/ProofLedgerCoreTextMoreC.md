# Proof Ledger: StdlibCoreTextMoreC

**File:** `formal/XDesign/StdlibCoreTextMoreC.lean`
**Namespace:** `XDesign.Stdlib.CoreTextMoreC`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCoreTextMoreC.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 72 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 72 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 21 `[propext, Classical.choice, Quot.sound]`
- 4 `[propext, Quot.sound]`
- 22 `[propext]`
- 5 `[propext, Classical.choice]`
- 20 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `simdx_iota_length`: `[propext]`
- `simdx_prefix_scan_with_add`: `[propext]`
- `simdx_rotate_right_length`: `[propext]`
- `simdx_min_le_left`: `[propext, Classical.choice, Quot.sound]`
- `simdx_merge_shift_large`: `[propext, Classical.choice, Quot.sound]`
- `simdx_iota_examples`, `simdx_suggest_examples`: no axioms

## Source under proof

`stdlib/core/algorithms/simdx.x` (309 lines):

- `simdx_len` (12-14) — list length view.
- `simdx_iota` (16-24) — `0..count-1` construction.
- `simdx_repeat` (26-34) — repeated lane value.
- `simdx_extract` (36-41) — bounds-checked lane lookup.
- `simdx_join` (43-56) — concatenation.
- `simdx_interlace` (58-68) — interleave up to min length.
- `simdx_deinterlace` (70-83) — even/odd lane split.
- `simdx_count_trues` (85-95), `simdx_first_true` (97-106),
  `simdx_last_true` (108-117) — boolean mask queries.
- `simdx_count_elements_with_value` (119-129),
  `simdx_first_index_of_value` (131-140),
  `simdx_last_index_of_value` (142-151) — value scans.
- `simdx_reverse_order` (153-161).
- `simdx_rotate_elements_left` (163-179),
  `simdx_rotate_elements_right` (181-192).
- `simdx_shift_elements_left` (194-214),
  `simdx_shift_elements_right` (216-233).
- `simdx_prefix_scan` (235-245), `simdx_prefix_scan_with_func` (247-259).
- `simdx_merge_shift` (261-274).
- `simdx_suggest_vector_length` (276-285),
  `simdx_suggest_vector_length_for_cpu` (287-289).
- `simdx_min_int` (291-294), `simdx_zeros` (296-304).

## Model conventions and simplifications

- Generic lanes are modelled as `List Nat`; masks are `List Bool`.
- `gSxIota`/`gSxRepeat`/`gSxZeros` use core `List.range`/`List.replicate`
  and prove their length/membership characterizations against the loop
  semantics in the source.
- `gSxDeinterlace` is a structural two-step recursion matching the even/odd
  accumulation; `simdx_deinterlace_lengths` and the conditional
  `simdx_interlace_deinterlace` are proved using the generated
  `gSxDeinterlace.induct` principle. The interlace/deinterlace inverse requires
  equal even/odd lengths (even-length input), because `simdx_interlace` stops
  at the shorter half.
- `gSxPrefixScanAux`/`gSxPrefixScanWithAux` carry the running accumulator
  (respectively previous value) structurally; the additive specialization is
  related to `gSxPrefixScan` by an auxiliary congruence lemma.
- Rotations use `List.drop`/`List.take` with `amount % length` for `Nat`
  amounts; the source's negative-amount adjustment (`shift < 0 -> shift +=
  count`) is outside the `Nat` model. Shifts saturate to zero lanes when the
  amount reaches the lane count, matching the source `simdx_zeros(count)`
  branch.
- `gSxMergeShift` is modelled for `Nat` shift (nonnegative); the source's
  negative shift branch (`i + shift >= 0` lower-bound test) is not modelled.
- `gSxSuggest` models nonnegative `bit_size`/`suggested` (`suggested <= 0` maps
  to `0 -> 1`), and `gSxSuggestForCpu` is the same function, matching the
  source's direct delegation.
- `simdx_min_int` is modelled on `Nat`; its partial-order properties are
  proved via `omega`.

## Theorems

### `SimdxMoreC` (72)

- Construction/selection:
  - `simdx_iota_length`, `simdx_iota_mem`, `simdx_iota_examples`,
  - `simdx_repeat_length`, `simdx_repeat_mem`, `simdx_repeat_examples`,
  - `simdx_extract_out_of_range`, `simdx_extract_examples`,
  - `simdx_zeros_length`, `simdx_zeros_mem`, `simdx_zeros_append`,
    `simdx_zeros_examples`.
- Join/interlace/deinterlace:
  - `simdx_join_length`, `simdx_join_mem`,
  - `simdx_interlace_length`, `simdx_interlace_examples`,
  - `simdx_deinterlace_lengths`, `simdx_interlace_deinterlace`,
    `simdx_deinterlace_examples`.
- Masks:
  - `simdx_count_trues_append`, `simdx_count_trues_le`,
    `simdx_count_trues_zero_iff`, `simdx_count_trues_examples`,
  - `simdx_bool_all_false_iff_not_true`,
  - `simdx_first_true_none_iff`, `simdx_first_true_examples`,
  - `simdx_last_true_none_iff`, `simdx_last_true_examples`.
- Value scans:
  - `simdx_count_value_append`, `simdx_count_value_le`,
    `simdx_count_value_zero_iff`, `simdx_count_value_examples`,
  - `simdx_first_value_none_iff`, `simdx_first_value_examples`,
  - `simdx_last_value_none_iff`, `simdx_last_value_examples`.
- Reversal:
  - `simdx_reverse_length`, `simdx_reverse_involution`, `simdx_reverse_mem`,
    `simdx_reverse_examples`.
- Prefix scans:
  - `simdx_prefix_scan_aux_length`, `simdx_prefix_scan_length`,
    `simdx_prefix_scan_examples`,
  - `simdx_prefix_scan_with_aux_length`, `simdx_prefix_scan_with_length`,
    `simdx_prefix_scan_with_aux_add`, `simdx_prefix_scan_with_add`,
    `simdx_prefix_scan_with_examples`.
- Minimum:
  - `simdx_min_le_left`, `simdx_min_le_right`, `simdx_min_eq`,
    `simdx_min_examples`.
- Rotations:
  - `simdx_rotate_left_length`, `simdx_rotate_right_length`,
    `simdx_rotate_examples`, `simdx_rotate_left_zero`, `simdx_rotate_right_zero`.
- Shifts:
  - `simdx_shift_left_length`, `simdx_shift_right_length`,
    `simdx_shift_examples`, `simdx_shift_left_zero`, `simdx_shift_right_zero`.
- Merge shift:
  - `simdx_merge_shift_aux_length`, `simdx_merge_shift_length`,
    `simdx_merge_shift_large`, `simdx_merge_shift_examples`.
- Vector length suggestion:
  - `simdx_suggest_for_cpu_eq`, `simdx_suggest_le`,
    `simdx_suggest_positive`, `simdx_suggest_keeps`,
    `simdx_suggest_clamps_large`, `simdx_suggest_examples`.

## Honest gaps

- `simdx_len` is not given a separate contract theorem beyond the list-length
  facts used throughout.
- Negative `integer` amounts/offsets are not modelled: rotate negative-amount
  normalization, shift negative-amount clamping to 0, merge negative shift
  lower-bound branches, and negative `count`/`index` results (`simdx_iota`,
  `simdx_repeat`, `simdx_extract`, first/last index) are outside the `Nat`
  model. The source's `Option<integer>` indices are modelled as `Option Nat`.
- `gSxRotateLeft` is modelled via `drop/take` rotation rather than the
  source's modulo-index push loop; the two agree on nonnegative amounts but an
  index-by-index equivalence theorem is not proved. The rotations' general
  inverse/permutation properties beyond length, zero identity and concrete
  examples are not proved.
- Prefix scans are proved for length and additive specialization; general
  aggregate/sum properties (e.g., final accumulator equals list sum) are not
  proved. Deinterlace/interlace inverse is stated for even-length inputs only.
- `simdx_suggest_vector_length` is not modelled for negative `bit_size`
  (source `integer` domain); only `Nat` cases are covered, including the
  `suggested = 0 -> 1` and clamp-to-`bit_size` branches.
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
