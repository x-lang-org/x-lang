# Proof Ledger: StdlibCoreAlgMoreD

**File:** `formal/XDesign/StdlibCoreAlgMoreD.lean`
**Namespace:** `XDesign.Stdlib.CoreAlgMoreD`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCoreAlgMoreD.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 29 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 29 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 15 `[propext, Classical.choice, Quot.sound]`
- 5 `[propext]`
- 9 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `sortx_arg_min_aux_index`: `[propext, Classical.choice, Quot.sound]`
- `sortx_equal_range_end_le`: `[propext, Classical.choice, Quot.sound]`
- `sortx_asc_contract`: `[propext]`
- `sortx_desc_eq_asc_swap`: no axioms
- `suffixarray_cmp_aux_eq_zero`: `[propext, Classical.choice, Quot.sound]`
- `suffixarray_cmp_aux_antisym`: `[propext, Classical.choice, Quot.sound]`
- `suffixarray_cmp_pattern_aux_nil`: no axioms
- `suffixarray_cmp_pattern_zero_prefix`: `[propext, Classical.choice, Quot.sound]`

## Source under proof

- `stdlib/core/algorithms/sortx.x` (65 lines):
  - `sortx_arg_min` (10-23), `sortx_arg_max` (25-38): first extremal index
    under a boolean comparator.
  - `sortx_equal_range` (40-57): first start/last-end run of elements
    equivalent to a value under `less`.
  - `sortx_asc` (59-61), `sortx_desc` (63-65): integer comparators.
- `stdlib/core/algorithms/suffixarray.x` (210 lines):
  - `suffixarray_compare_suffix` (19-34): lexicographic byte comparison of
    suffixes at offsets `a` and `b`.
  - `suffixarray_compare_pattern` (93-106): pattern comparison against the
    suffix starting at `pos` (prefix match returns 0; exhausted data returns
    -1).

## Model conventions and simplifications

- `SortxMoreD` models generic lane lists as `List Nat` and comparators as
  `Nat → Nat → Bool`. `gSortxArgMinAux`/`gSortxArgMaxAux` mirror the
  best-index/best-value loop from index 1 onward, preserving the source's
  strict-comparator tie-breaking (first extremal index wins). Indices are
  `Option Nat` (`none` for empty input; negative indices do not occur because
  the loop starts at 0).
- `gSortxEqualRangeAux` keeps an `Option Nat` start (source uses `-1`
  sentinel) and the last end (`i + 1`) updated on every equivalence hit; the
  final `(0, 0)` for "no match" matches the source sentinel fallback.
- `SuffixArrayMoreD` models byte buffers as `List Nat` and offsets as `Nat`;
  `gSuffixCmpAux` is the standard lexicographic comparison on suffix views
  `data.drop a` and `data.drop b`. `gSuffixCmpPatternAux` models the source's
  loop order (pattern index restarts at 0; data offset advances): empty
  pattern returns 0, exhausted data with remaining pattern returns -1, and a
  mismatch returns -1/1. The source `integer` compare functions return
  `-1/0/1`, which the `Int` model preserves.

## Theorems

### `SortxMoreD` (16)

- Extremal index search:
  - `sortx_arg_min_aux_index`, `sortx_arg_max_aux_index` (auxiliary index is
    strictly below the scanned bound),
  - `sortx_arg_min_none_iff`, `sortx_arg_max_none_iff` (`none` iff list empty),
  - `sortx_arg_min_some_lt`, `sortx_arg_max_some_lt` (returned index is in
    range),
  - `sortx_arg_min_examples`, `sortx_arg_max_examples` (ascending/descending
    and tie-first examples), plus length/index helper lemmas.
- Equal range:
  - `sortx_equal_range_aux_end_le`, `sortx_equal_range_end_le` (returned end
    ≤ list length),
  - `sortx_equal_range_examples` (empty, no match, contiguous runs,
    first-position match, `asc`/`desc` comparators).
- Comparators:
  - `sortx_asc_contract`, `sortx_desc_contract`,
    `sortx_desc_eq_asc_swap`, `sortx_asc_irrefl`, `sortx_asc_examples`.

### `SuffixArrayMoreD` (13)

- Lexicographic suffix comparison:
  - `suffixarray_cmp_aux_self`, `suffixarray_cmp_self`,
  - `suffixarray_cmp_aux_eq_zero` (`= 0 ↔ equal lists`),
    `suffixarray_cmp_eq_zero_iff` (`= 0 ↔ equal suffix views`),
  - `suffixarray_cmp_aux_antisym`, `suffixarray_cmp_antisym`
    (`cmp a b = -cmp b a`),
  - `suffixarray_cmp_examples` (self, ordering, prefix-shorter-larger,
    past-end suffixes).
- Pattern comparison:
  - `suffixarray_cmp_pattern_aux_nil`, `suffixarray_cmp_pattern_nil`,
    `suffixarray_cmp_pattern_aux_self`,
    `suffixarray_cmp_pattern_prefix`
    (`pattern` prefix of `p ++ rest` matches with 0),
    `suffixarray_cmp_pattern_zero_prefix`
    (`= 0` implies the data view has the pattern as prefix),
    `suffixarray_cmp_pattern_examples`.

## Honest gaps

- `sortx_arg_min`/`arg_max` are modelled only for `Nat` lanes; the source's
  generic `[T]` and `Option<integer>` negative-index possibility are outside
  the model. Theorems cover index validity/range and concrete comparator
  behavior; a general theorem that a total-order comparator returns a true
  global minimum (and tie/transitivity consequences for `gSortxEqualRange`)
  is not proved. `gSortxEqualRange` does not prove contiguity under a total
  preorder or the `(start > 0 → start < end)` relation beyond concrete cases.
- `suffixarray_compare_suffix`/`compare_pattern` models use `List Nat` byte
  views and `Nat` offsets; the mutable suffix-array construction
  (`suffixarray_new` insertion/merge sort), lookup/binary search, regex-style
  `find_all_index`, and index serialization (`write`/`read`) are not modelled.
  Pattern comparison is proven for zero/prefix/equality cases plus concrete
  examples; a full trichotomy/first-difference characterization is not
  proved.
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
