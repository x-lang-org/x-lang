# Proof Ledger: Compat-Rust Deterministic Pure Helpers, Second Extension (Lean 4)

This ledger covers the new Lean 4 development
`formal/XDesign/StdlibCompatRust2.lean` (namespace
`XDesign.Stdlib.CompatRust2`) and the compat-rust source modules it models.
The development imports only Lean 4 core (`import Init`), uses no Mathlib, no
`sorry`/`admit`, no custom axioms and no `native_decide`, and was checked with
Lean 4.37.1. A follow-up authorized source-fix pass updated the compat-rust
source modules and added `test/stdlib/compat_rust2_fixes_test.x`; a subsequent
residual pass made the `transmutex.x` capability correspondence table executable
and formally modeled, rechecked and documented the `mem3x.x` reflection stubs
(no fake reflection), and added `test/stdlib/residual_fixes_test.x`; a wave-4
source update then made `mem3x_discriminant_value` dynamically inspect the
concrete `Option`/`Result` choices and made `mem3x_forget_unsized` delegate to
`memaux.forget`, with the model/ledger updated and `test/stdlib/stub_cleanup2_test.x`
covering it; no existing formal file (including `formal/XDesign.lean`) or build
root was modified. The only new formal files are
`formal/XDesign/StdlibCompatRust2.lean` and this ledger; all temporary files
were removed before completion.

## Check result and axiom audit

Checked with the required command (no `lake build`, no build-root edits):

```text
cd formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibCompatRust2.lean
```

Result: exit code 0, with only linter/deprecation warnings (old `if_pos`/`if_neg`/
`if_true`/`if_false` names, unused simp arguments and unused hypothesis names) and
no errors.

Declaration totals in the Lean file: **1,442 theorems**, **594 definitions**,
**51 structures**, **13 inductives** (9,848 lines). The 1,442 theorems comprise
22 module namespaces, 4 shared root lemmas, plus seven augmentation namespaces
(`OpsAux`, `NumbersAux`, `RangeAux`, `StrAux`, `SliceAux`, `ByteStrAux`,
`CStrAux`); `traitsx.x` remains interface-only and is covered by the rationale
in this ledger and the final comment in the Lean file. Six augmentation
namespaces (`OpsAux` 11, `NumbersAux` 14, `RangeAux` 6, `StrAux` 6, `SliceAux`
7, `ByteStrAux` 6) are new pure-helper models; `CStrAux` (6) covers the
NUL-terminated content-end scan.

Axiom audit: a temporary copy outside the repository was generated with
`#print axioms` for all **1,133** theorems present at the prior pass; the
temporary copy was checked with Lean and exited successfully. Breakdown:

- **464** theorems depend on no axioms.
- **288** depend only on `propext`.
- **146** depend only on `propext, Classical.choice`.
- **13** depend only on `propext, Quot.sound`.
- **222** depend on `propext, Classical.choice, Quot.sound`.

No theorem depends on `sorryAx`, `Lean.ofReduceBool`, `native_decide` or any
custom axiom. The only axioms appearing are the standard Lean core axioms
`propext`, `Classical.choice` and `Quot.sound`. The 3 residual capability-table
theorems and the 7 wave-4 `mem3x` discriminant/forget theorems use ordinary
kernel proofs (`rfl`/`decide`) and the file compiles without
`sorry`/`admit`/custom axioms; the full axiom distribution was not recomputed
for those 10 additions. The 106 deepening additions recorded below (total
**1,249** theorems) are ordinary kernel proofs under `import Init`; the file
recompiles exit 0 with no `sorry`/`admit`/`native_decide`/custom axioms, though
the full `#print axioms` distribution was not recomputed for those additions.
The subsequent deepening pass of 2026-12-23 adds 181 more ordinary kernel
theorems (total **1,442**) plus 25 definitions, 1 structure and 2 inductives,
all under the same `import Init`/no-sorry/no-custom-axiom discipline; the file
recompiles exit 0, and the full `#print axioms` distribution was not recomputed
for those 181 additions.

## Scope, representation and relationship to existing ledgers

The task scope is the deterministic pure algorithmic/contract code in:

`stdlib/ext/compat-rust/{asyncx,cellx,coll2x,collx,f128x,f16x,int128x,layoutx,mem3x,memaux,mirx,net3x,netaddr,os3x,plat3x,rc,rc2x,simd,taskx,traitsx,transmutex,typeinfox,vecx}.x`

(The source file is `int128.x`.) Existing ledgers
`ProofLedgerCollections.md`, `ProofLedgerNumerics.md`, `ProofLedgerCompatPure.md`
and `ProofLedgerIO2.md`, together with `formal/README.md`, were reviewed first.
This development does not alter those files. Where the existing ledgers already
state first-order laws for a helper (for example sorted collection operations,
bigint/int128 numeric identities or range/core iterator laws), the models here
focus on the additional capacity, state-transition, round-trip, classification,
boundary, acceptance/rejection and wrapper contracts needed by the second
extension; notably `collx.x`/`coll2x.x` capacity/entry/range/wrapper laws,
`int128.x` checked/saturating/power-of-two wrappers, and the later compat-rust
modules not previously indexed.

Representation conventions: byte/octet and small bit fields are `Nat` with
explicit masks/range predicates; lists stand for slices/sequences; generic
elements are specialized where the source helper is element-agnostic; pure
state machines such as `Cell`, `RefCell`, `OnceCell`, `Rc`, `Vec` and SIMD lanes
are records over lists/numbers. Source runtime failures, allocation, FFI, OS
calls, async wakeups, pointer provenance, borrow checking and UB assumptions are
not executable in Lean: they are represented as `Option`/`Bool`/predicate
branches or explicit pure contracts. Each module section below records the
modelled declarations, key laws, remaining gaps and any source anomaly.

## Source defects fixed in this follow-up

The authorized source fixes were applied in the compat-rust modules below and
covered by the new focused regression test
`test/stdlib/compat_rust2_fixes_test.x`. The Lean models here were updated to
the fixed contracts; the existing formal files (including
`StdlibCollections.lean`) were not edited.

1. **`stdlib/ext/compat-rust/f16x.x:354-370` (`f16x_next_up`/`f16x_next_down`) —
   negative zero.** The `bits_v == 32768` branch now returns bits `1` (smallest
   positive subnormal), and `f16x_next_down` follows through negation. Model
   theorems: `f16NextUp_neg_zero` (`f16NextUp 32768 = 1`),
   `f16NextUp_neg_zero_not_nan`, `f16NextDown_zero` (`f16NextDown 0 = 32769`),
   `f16NextDown_neg_zero`.
2. **`stdlib/ext/compat-rust/f128x.x:80-87, 200-204` (`f128x_sub`, `f128x_neg`,
   `f128x_div_euclid`).** `f128x_neg` flips the sign bits of `hi`/`lo` with
   `math.to_bits`/`math.from_bits` instead of `0.0 - x`, preserving signed zero;
   `f128x_sub` delegates to `f128x_neg(b)`. `f128x_div_euclid` returns
   `floor(q.hi)` for positive divisors and `ceil(q.hi)` for negative divisors
   instead of the fractional value. Model theorems: `f128FlipSignBits_zero`,
   `f128FlipSignBits_negZero`, `f128FlipSignBits_involutive`,
   `f128DivEuclidZ_neg_seven_three`, `f128DivEuclidZ_seven_neg_three`,
   `f128DivEuclidZ_neg_seven_neg_three`.
3. **`stdlib/ext/compat-rust/int128.x:539-545, 826-860, 860-895, 985-1140`
   (`int128_checked_mul`, `int128_next_power_of_two`, saturating arithmetic,
   signed division/remainder).** Signed `checked_mul` checks the unsigned
   magnitude product fits in 128 bits and enforces `H128`/`H128 - 1` bounds;
   `next_power_of_two` returns `shl(1, bit_width)`; saturating operations now
   return `max_signed`/`min` for signed overflow, `M - 1` for unsigned overflow
   and `0` for unsigned subtraction underflow; added
   `int128_div_trunc_signed`/`int128_rem_trunc_signed` and wired checked,
   wrapping, overflowing, saturating and unchecked-exact signed division/rem to
   Rust truncating semantics; `int128_div_floor_signed` rounds toward `-∞`;
   explicit euclidean wrappers retain Euclidean semantics. Model theorems
   include `checkedMul_signed_accept_valid_negative`,
   `checkedMul_signed_reject_min_times_minus_one`, `nextPowerOfTwoSource_eq`,
   `nextPowerOfTwoSource_three_width`, `saturatingSub_unsigned_underflow_fixed`,
   `saturatingMul_unsigned_overflow_fixed`,
   `saturatingAdd_signed_positive_overflow_fixed`,
   `saturatingSub_signed_positive_overflow_fixed`,
   `saturatingMul_signed_negative_overflow_fixed`, `divTruncSigned_*`,
   `remTruncSigned_*`, `checkedDivSigned_*`, `checkedRemSigned_*`,
   `divFloorSigned_*`.
4. **`stdlib/ext/compat-rust/coll2x.x:171-215, 330-365`
   (`coll2x_deque_swap_remove_front`, `coll2x_heap_peekmut_pop`).**
   `swap_remove_front` swaps the indexed element with the front (when nonzero)
   and removes the front, matching Rust `VecDeque::swap_remove_front`; heap
   peek-mut pop performs max-heap root extraction/sift-down matching
   `heap_peekmut_refresh` and Rust `BinaryHeap::PeekMut::pop`. Model theorems:
   `dequeSwapRemoveFrontList_example_two`,
   `dequeSwapRemoveFrontList_example_zero`,
   `dequeSwapRemoveFrontList_none_of_out_of_range`,
   `dequeSwapRemoveFrontList_length`. Heap pop is fixed and tested in X and is
   formalized in the deepening follow-up below (`heapPeekMutPop`,
   `heapPeekMutPop_examples`, `heapSiftLoop_length`, `heapSiftLoop_mem`, plus
   `heapPeekMutRefresh` laws). `coll2x_vec_peekmut_pop` returning the last
   element is correct for Rust's `Vec` `PeekMut`.
5. **`stdlib/ext/compat-rust/os3x.x:291-303, 569-602`
   (`os3x_permissions_readonly`, `os3x_permissions_set_readonly`,
   `os3x_data_home_dir`).** Readonly checks all write bits
   (`mode & 0o222 == 0`), set-readonly clears/sets `0o222` while preserving
   other bits, and data home uses `APPDATA`/`XDG_DATA_HOME` with
   `AppData/Roaming` or `.local/share` fallback. Model theorems:
   `perms_setReadonly_true`, `perms_setReadonly_false`,
   `perms_setReadonly_false_of_readonly`, `perms_setReadonly_true_idempotent`,
   `perms_setReadonly_examples` (`setReadonly 0 false = 146`,
   `setReadonly 420 true = 292`, `permReadonly 292`, `¬ permReadonly 420`).
6. **`stdlib/ext/compat-rust/mem3x.x:79-81` (`mem3x_assume_and`).** Combined
   assumption flags use bitwise OR (matching Rust `Assume::and`). Model
   theorems: `assumeAnd_comm`, `assumeAnd_idempotent`,
   `assumeAnd_nothing_left/right` (identity), `assumeAnd_assoc`,
   `assumeAnd_alignment_safety`, `assumeAnd_alignment_safety_mask` (5),
   `assumeButNot_subset`.
7. **`stdlib/ext/compat-rust/rc2x.x:187-190, 264-267`
   (`rc2x_arc_decrement_strong_count`, `rc2x_rc_decrement_strong_count`).**
   Decrements guard `counts[0] > 0`, preventing negative counters. Model
   `decrementStrong` now clamps at zero; `decrementStrong_clamps_zero`,
   `decrementStrong_strong_le`, `incrementStrong_decrementStrong` (with
   `0 ≤ strong` premise), `decrementStrong_preserves`.
8. **`stdlib/ext/compat-rust/transmutex.x` capability table.** Made the
   capability correspondence executable: added `TransmuteCapability`,
   `transmutex_capability_table()` (11 entries), `transmutex_capability_find`
   and `transmutex_capability_supported`. Unsupported
   `maybeuninit_as_bytes_mut` is honestly marked `supported: false` (copy-only,
   no aliasing); scalar reinterpret, autodiff and GPU metadata helpers are
   marked supported with notes. Modeled by `CapabilityM`, `capabilityTableM`,
   `capabilityFindM`, `capabilitySupportedM` and three theorems; regression in
   `test/stdlib/residual_fixes_test.x`.
9. **`stdlib/ext/compat-rust/traitsx.x`** remains interface-only (147
   declarations); rationale below.

Remaining unmodelled/known gaps after fixes:

- `stdlib/ext/compat-rust/mem3x.x`: `mem3x_variant_count` remains a constant
  stub returning `0` because there is no runtime total-variant query. The
  wave-4 update gave `mem3x_discriminant_value` dynamic `is Option`/`is Result`
  tests (source variant order: `Option.some`/`Result.ok` = 0,
  `Option.none`/`Result.error` = 1), while other choices retain the explicit
  `0` fallback; the model abstracts these runtime shapes with
  `DiscriminantChoiceM`. `mem3x_forget_unsized` now delegates to
  `memaux.forget` and is modeled by `forgetUnsized`/`forgetUnsized_delegates`.
  The existing reflection helpers (`intr3x.type_name_of_val`,
  `typeinfox.type_of`, `miscx.any_type_id`) only return placeholder/name-based
  values and cannot inspect arbitrary generic `T`, so arbitrary user choices
  are not dynamically reflected.
- `coll2x_heap_peekmut_pop` max-heap sift-down is fixed and tested in X but not
  formalized in Lean. The existing `StdlibCollections.lean` model
  `coll2xSwapRemoveFront` describes the pre-fix loop and was not edited per
  task constraints; `dequeSwapRemoveFrontList` in this namespace models the
  fixed behavior.
- `transmutex.x` capability table is now executable and modeled for
  name/category/supported/helper lookup; free-form `note` strings are not part
  of the Lean model. Generic transmute provenance/UB remains abstract.
- Full `f128x.x` double-double arithmetic and special-value corner semantics
  beyond the fixed negation/subtraction/Euclidean helpers remain unmodelled.

## Shared root helpers

The root namespace `XDesign.Stdlib.CompatRust2` contains list/support lemmas used by the module models.

**Modelled support lemmas:** membership through `take`/`drop`, map first-component membership, and filter length counting.

**Key laws:** `mem_of_mem_take`, `mem_of_mem_drop`, `mem_of_mem_map_fst`, `filter_not_length_add`.

**Theorems (4):** `mem_of_mem_take`, `mem_of_mem_drop`, `mem_of_mem_map_fst`, `filter_not_length_add`.

## Module coverage and theorem index

Namespace prefix for every module below is `XDesign.Stdlib.CompatRust2`; theorem names are within the module namespace shown in each heading unless marked root. Source files live under `stdlib/ext/compat-rust/`.

### `asyncx.x` (`XDesign.Stdlib.CompatRust2.AsyncX`)

**Source:** `stdlib/ext/compat-rust/asyncx.x`.

**Modelled definitions/functions:** `Poll` inductive plus `pollIsReady`, `pollIsPending`, `fromIter`, `intoAsyncIter`, `pollNext`, `sizeHint`; async iterators are represented by a list of values and a cursor index.

**Key laws:** Cursor in-range/out-of-range characterization; `pollNext` returns `some` of the current item, advances exactly once on success, preserves membership, is monotone in the cursor, never passes the end, and is stable at end; `pollNext` is `some` iff the cursor is in range; `sizeHint` reports remaining length in range and zero at end; `fromIter`/`intoAsyncIter` preserve the underlying sequence.

**Unmodelled gaps and assumptions:** The async runtime, wakeups, Future polling context, suspension points and callback effects are not modelled. The model covers the deterministic cursor/size-hint contract only; generic `T` is specialized to Lean values and the actual `Poll` runtime states are pure data.

**Theorems (17):** `fromIter_index_zero`, `intoAsyncIter_preserves`, `pollNext_in_range`, `pollNext_out_of_range`, `pollNext_some_mem`, `pollNext_none_iff`, `pollNext_index_mono`, `pollNext_index_le_max`, `pollNext_at_end_stable`, `pollNext_advances_once`, `sizeHint_in_range`, `sizeHint_out_of_range`, `sizeHint_fst_le_len`, `sizeHint_eq_zero_at_end`, `pollNext_isSome_in_range`, `pollIsReady_iff`, `pollIsPending_iff`.

### `cellx.x` (`XDesign.Stdlib.CompatRust2.CellX`)

**Source:** `stdlib/ext/compat-rust/cellx.x`.

**Modelled definitions/functions:** Cell operations `cellNew`, `cellGet`, `cellSet`, `cellReplace`, `cellTake`, `cellSwap`, `cellUpdate`, `cellAsArray`; RefCell borrow counters and guards `refBorrow*`, `refClone`, `refDrop`, `refMutDrop`, `refUndoLeak`, `refTryBorrow*`, `refReplaceAllowed`, `refSwapAllowed`; `OnceCell` (`onceSet`, `onceTryInsert`, `onceGetOrInit`, `onceGetOrTryInit`, `onceTake`); `LazyCell` (`lazyForce`); `Pin` (`PinState`, `pinNew`, `pinGetRef`, `pinGetMut`, `pinSet`, `pinIntoInner`) and `UnsafeCell` (`unsafeNew`, `unsafeReplace`).

**Key laws:** Cell get/set/replace/take/swap/update round-trips and old-value laws; `cellSwap` is an involution with component exchange; `cellAsArray` length/membership and element lookup; RefCell shared/mutable borrow acceptance and rejection by current counter, guard drop restores counters, leaked-borrow compensation, unguarded-try and replace/swap permission predicates; OnceCell set/try-insert idempotence, preservation of an existing value, get-or-init/try-init success and idempotence, take clears; Lazy force only on uninitialized state; Pin hook restrictions and unchecked set/replace behavior; UnsafeCell get/replace/round-trip laws.

**Unmodelled gaps and assumptions:** Real interior mutability, aliasing, lifetimes, borrow-checker errors/panics, destructor timing and thread safety are abstracted. Borrow guards are pure counter state rather than addresses/references, and `RefCell` overflow/runtime-failure branches are not modelled. `OnceCell`/`LazyCell` initializer callbacks are pure or supplied values; side effects and failure propagation beyond the returned `Option`/`Result` branches are omitted.

**Theorems (63):** `cellNew_get`, `cellSet_sets`, `cellReplace_old`, `cellReplace_get_new`, `cellTake_old`, `cellTake_twice_empty`, `cellSwap_involutive`, `cellSwap_components`, `cellUpdate_some`, `cellUpdate_none`, `cellUpdate_get`, `cellAsArray_length`, `cellAsArray_mem_some`, `cellAsArray_getElem?`, `refBorrow_neg_none`, `refBorrow_nonneg_some`, `refBorrow_result_pos`, `refBorrowMut_zero`, `refBorrowMut_nonzero_none`, `refBorrowMut_result_neg`, `refBorrow_blocks_mut`, `refBorrowMut_blocks_shared`, `refClone_drop_restore`, `refBorrow_drop_restore`, `refOutstanding_positive`, `refMutDrop_after_borrow_mut`, `refUndoLeak_neg`, `refUndoLeak_nonneg`, `refUndoLeak_minus_one`, `refTryBorrowOk_iff`, `refTryBorrowMutOk_iff`, `refTryBorrowUnguarded_iff`, `refReplaceAllowed_iff`, `refSwapAllowed_iff`, `refSwapAllowed_symm`, `onceSet_none`, `onceSet_some`, `onceSet_preserves_existing`, `onceSet_get_after_none`, `onceTryInsert_eq_onceSet`, `onceGetOrInit_some`, `onceGetOrInit_none`, `onceGetOrInit_idempotent`, `onceGetOrInit_stores_value`, `onceGetOrTryInit_existing`, `onceGetOrTryInit_none_ok`, `onceGetOrTryInit_none_err`, `onceTake_clears`, `lazyForce_some`, `lazyForce_none`, `pinNew_hooked_false`, `pinNew_getMut`, `pinNew_getRef`, `pinHooked_getMut_none`, `pinHooked_set_none`, `pinUnhooked_set_updates`, `pinUnhooked_set_value`, `pinGetRef_ignores_hook`, `pinIntoInner_ignores_hook`, `unsafeNew_get`, `unsafeReplace_returns_old`, `unsafeReplace_new_value`, `unsafeReplace_twice`.

### `collx.x` (`XDesign.Stdlib.CompatRust2.CollX`)

**Source:** `stdlib/ext/compat-rust/collx.x`.

**Modelled definitions/functions:** Sorted-map/set helpers over ordered association lists: `keysOf`, `lowerBound`, `upperBound`, `inRange`, `keysInRange`, `isBelow`, `splitOffAux`, `assocGet`, `assocSet`, `fromEntries`, `tryInsert`, `mapAppend`, `setAdd`, `setGetOrInsert`, `setAppend`.

**Key laws:** `lowerBound`: a returned entry is in the list and satisfies `k ≤ key`, while `none` means every entry has key `< k`; corresponding `upperBound` laws with `< k`/`≤ k`; existence characterization of returned bounds; range membership/length bound; `splitOffAux` first/second membership, coverage, lengths, and partition bounds; `assocGet` soundness and set-self/set-other lookups; key-set laws for `assocSet`/`fromEntries`; `tryInsert` present/absent update and preservation; map append key laws; set add membership and flag truths, get-or-insert return/membership/presence, and append nil/cons/subset/preservation/change laws.

**Unmodelled gaps and assumptions:** Keys and values are specialized to `Int`/lists rather than a generic ordered type with a comparator. Sortedness is a source-level invariant and is not built into every list operation as a separate data structure; the pure models describe list-order behavior and its membership/partition contracts. Hashing, balanced-tree memory layout, iterator borrowing and runtime allocation are not modelled.

**Theorems (49):** `lowerBound_some_spec`, `lowerBound_none_spec`, `lowerBound_exists_some`, `upperBound_some_spec`, `upperBound_none_spec`, `upperBound_exists_some`, `lowerBound_append_below`, `keysInRange_mem`, `keysInRange_length_le`, `splitOffAux_fst_iff`, `splitOffAux_snd_iff`, `splitOffAux_fst_mem`, `splitOffAux_snd_mem`, `splitOffAux_cover`, `splitOffAux_lengths`, `splitOffAux_left_le`, `splitOffAux_right_le`, `assocGet_some_mem`, `assocGet_set_self`, `assocGet_set_ne`, `keysOf_assocSet`, `keysOf_fromEntries`, `tryInsert_present`, `tryInsert_absent`, `tryInsert_absent_lookup`, `tryInsert_absent_preserves`, `tryInsert_present_unchanged`, `assocSet_mem_key`, `tryInsert_always_has_key`, `mapAppend_keys`, `mapAppend_single_get`, `setAdd_present`, `setAdd_absent`, `setAdd_flag_true_iff`, `setAdd_flag_false_iff`, `setAdd_mem_self`, `setAdd_preserves`, `setAdd_mem_iff`, `setGetOrInsert_returns`, `setGetOrInsert_mem`, `setGetOrInsert_present`, `setGetOrInsert_absent`, `setAppend_nil`, `setAppend_cons`, `setAppend_mem_subset`, `setAppend_preserves`, `setAppend_adds`, `setAppend_changed_sound`, `setAppend_no_change`.

### `coll2x.x` (`XDesign.Stdlib.CompatRust2.Coll2X`)

**Source:** `stdlib/ext/compat-rust/coll2x.x`.

**Modelled definitions/functions:** Capacity arithmetic and reservation predicates (`MAX_I64`, `reserveAccept`, `tryReserveResult`, `shrinkAccept`); deque/range helpers `dequeRangeList`, `dequeSwapRemoveFrontList` (fixed Rust swap-remove-front model), `extendWithinList`, `dequeRangeValid`, `spliceRemoved`, `spliceResult`; map helpers `mapGetDisjoint`, `extractIfRemoved`, `extractIfKept`, `setEntry`; Vec/parts helpers `vecPeekMutPop`, `vecFromPartsIn`, `vecIntoParts`, `vecDrainAsSlice`, `vecDrainKeepRest`, `vecSplitAtSpareMut`; entry/cursor wrappers `cursorMutWithMutableKey`, `occupiedNew`, `vacantNew`.

**Key laws:** Reservation acceptance iff non-negative and within `i64` overflow bound, with rejection examples and boundary; `tryReserve` result conversion; shrink acceptance predicate; range length/membership/empty cases; fixed swap-remove-front out-of-range `none`, concrete Rust examples (`swap_remove_front(2)` on `[1,2,3,4]` gives removed `3` and `[2,1,4]`; index `0` removes front), and remaining length `len - 1`; extend-prefix membership/length; splice removed-membership/length and new-result length/contains/decomposition; disjoint map lookup length and `getElem?` lookup; extract-if extracted/kept membership/disjointness and partition length; `vecPeekMutPop` empty/nonempty/membership/getLast characterization (last element is correct for Rust `Vec` `PeekMut`); parts round-trip and capacity; entry and cursor constructor/key laws; drain preservation and split-at spare-mut projections.

**Unmodelled gaps and assumptions:** Deque capacity limits and allocation behavior
are arithmetic/abstract contracts, not actual buffers; the deepening pass now
formalizes the max-heap `coll2x_heap_peekmut_pop` sift-down and
`coll2x_heap_peekmut_refresh` swap-down loops (`heapLeft`/`heapRight`/`heapChild`,
`heapSiftLoop`/`heapSiftDown`, `heapPeekMutPop`, `heapRefreshLoop`,
`heapPeekMutRefresh`) with child-selection bounds, length/membership
preservation, head/top membership, singleton/empty and concrete examples; full
general max-heap ordering preservation is not proved, and callback predicates/
transforms are pure Lean functions; iterator/Drain/splice mutable runtime state
and borrow effects are omitted. Core deque retain/extract/splice laws already
present in `StdlibCollections.lean` were reviewed; its `coll2xSwapRemoveFront`
model reflects the pre-fix source loop and was not edited.

**Theorems (79):** `reserveAccept_iff`, `reserveAccept_negative_false`, `reserveAccept_overflow_false`, `reserveAccept_boundary`, `tryReserve_some_iff`, `tryReserve_none_iff`, `shrinkAccept_iff`, `shrinkAccept_negative_false`, `dequeRangeList_length_le`, `dequeRangeList_mem`, `dequeRangeList_empty_of_ge`, `dequeRangeList_nil_of_start_ge`, `dequeRangeList_take_self`, `dequeSwapRemoveFrontList_none_of_out_of_range`, `dequeSwapRemoveFrontList_example_two`, `dequeSwapRemoveFrontList_example_zero`, `dequeSwapRemoveFrontList_length`, `extendWithinList_prefix`, `extendWithinList_mem`, `extendWithinList_length`, `extendWithinList_start_ge_nil`, `dequeRangeValid_mem`, `spliceRemoved_mem`, `spliceRemoved_length`, `spliceResult_length`, `spliceResult_contains_replacement`, `spliceResult_contains_prefix`, `spliceResult_contains_suffix`, `splice_drop_drop`, `splice_items_decomposition`, `mapGetDisjoint_length`, `mapGetDisjoint_getElem?`, `mapGetDisjoint_some_iff`, `extractIfRemoved_mem`, `extractIfKept_mem`, `extractIf_disjoint`, `extractIf_length_partition`, `vecPeekMutPop_empty`, `vecPeekMutPop_nonempty`, `vecPeekMutPop_nonempty_some`, `vecPeekMutPop_mem`, `vecPeekMutPop_eq_getLast?`, `vecIntoParts_after_fromParts`, `vecFromPartsIn_capacity`, `setEntry_iff`, `cursorMutWithMutableKey_key`, `occupiedNew_fields`, `vacantNew_key`, `vecDrainKeepRest_preserves`, `vecSplitAtSpareMut_fst`, `vecSplitAtSpareMut_snd_items`, heapChild_lt, heapChild_eq_left_or_right, heapChild_ge_left, heapChild_ge_right, heapSiftLoop_zero, heapSiftLoop_succ_noleft, heapSiftLoop_succ_stop, heapSiftLoop_succ_step, heapSiftLoop_length, getD_mem_of_lt, heapSiftLoop_mem, heapSiftDown_length, heapSiftDown_mem, heapPeekMutPop_nil, heapPeekMutPop_fst_cons, heapPeekMutPop_snd_cons, heapPeekMutPop_singleton, heapPeekMutPop_length, heapPeekMutPop_snd_mem, heapPeekMutPop_fst_mem, heapPeekMutPop_examples, heapRefreshLoop_length, heapRefreshLoop_mem, heapPeekMutRefresh_length, heapPeekMutRefresh_mem, heapPeekMutRefresh_nil, heapPeekMutRefresh_singleton, heapPeekMutRefresh_examples.

### `layoutx.x` (`XDesign.Stdlib.CompatRust2.LayoutX`)

**Source:** `stdlib/ext/compat-rust/layoutx.x`.

**Modelled definitions/functions:** `Layout` record and `LAYOUT_MAX`; `isPowerOfTwoNat`, `isPowerOfTwo`; alignment arithmetic `roundUp`, `paddingNeededFor`, `padToAlign`; construction/acceptance `fromSizeAlignAccept`, `fromSizeAlign`; composition `extend`, `repeatLayout`, `arrayLayout`, `adjustAlignment`, `alignTo`; pointer/hook/allocation predicates `danglingPtr`, `allocatorAllocateAccept`, `allocatorGrowAccept`, `allocatorShrinkAccept`, `setHook`, `takeHook`, `dispatchHook`.

**Key laws:** Power-of-two characterization and examples; `roundUp` identity when aligned, modular residue, lower/upper bounds, idempotence and padding equivalence; `paddingNeededFor` `< align` and zero iff aligned; `padToAlign` alignment/size/bounds/idempotence; `fromSizeAlign` reject invalid align/negative size/overflow and acceptance iff, with exact size/align projections; `extend` alignment is `max`, size/offset formulas, offset bounds/modulus, packing-free total bounds; `repeatLayout` zero/one/two, stride bounds/residue and total bound; `arrayLayout` size/align/mod-eight/zero/monotonicity; `adjustAlignment` size/align/ge old/ge new/no-op; `alignTo` offset/size; `danglingPtr` nonpos/pos example; allocator accept/reject contracts; hook stack length/last/set/dispatch laws and take semantics.

**Unmodelled gaps and assumptions:** Actual allocator calls, operating-system memory mapping, pointers, zeroed allocation and destructors are abstracted as predicates/hook stacks. `Layout` size and alignment are `Nat` with guarded rejection; type-level `align_of`/`size_of`, packed layouts, allocation failure beyond acceptance predicates, and `for_value_raw` pointer provenance are not modelled. The model follows the source's checked arithmetic constants and rejects negative/overflowing inputs rather than representing machine-word wraparound.

**Theorems (84):** `isPowerOfTwo_nonpos_false`, `isPowerOfTwoNat_zero`, `isPowerOfTwoNat_one`, `isPowerOfTwoNat_two`, `isPowerOfTwoNat_four`, `isPowerOfTwoNat_three`, `isPowerOfTwoNat_true_ne_zero`, `isPowerOfTwo_one`, `isPowerOfTwo_four`, `isPowerOfTwo_three`, `isPowerOfTwo_neg_one`, `roundUp_eq_self_of_mod_zero`, `roundUp_mod_align`, `roundUp_ge`, `roundUp_le_add`, `roundUp_lt_add`, `roundUp_zero`, `roundUp_idempotent`, `roundUp_eq_of_mod_eq`, `roundUp_eq_add_padding`, `paddingNeededFor_lt_align`, `paddingNeededFor_zero_iff`, `padToAlign_align`, `padToAlign_ge`, `padToAlign_size_mod`, `padToAlign_idempotent`, `padToAlign_size_zero`, `fromSizeAlign_invalid_align_none`, `fromSizeAlign_negative_size_none`, `fromSizeAlign_overflow_none`, `fromSizeAlign_accept_iff`, `fromSizeAlign_accept_example`, `fromSizeAlign_reject_align_three`, `fromSizeAlign_reject_negative_size`, `fromSizeAlign_some_size_eq`, `fromSizeAlign_some_align_eq`, `extend_align_eq_max`, `extend_size_eq`, `extend_offset_eq`, `extend_offset_ge_first`, `extend_offset_mod_second`, `extend_offset_eq_size_of_aligned`, `extend_total_ge_second`, `extend_total_ge_first`, `extend_offset_le_total`, `extend_padding_lt`, `repeatLayout_zero`, `repeatLayout_one`, `repeatLayout_two`, `repeatLayout_stride_ge_size`, `repeatLayout_stride_mod`, `repeatLayout_total_le`, `repeatLayout_total_mod`, `arrayLayout_size`, `arrayLayout_align`, `arrayLayout_mod_eight`, `arrayLayout_zero`, `arrayLayout_mono`, `adjustAlignment_size`, `adjustAlignment_align`, `adjustAlignment_ge_old`, `adjustAlignment_ge_new`, `adjustAlignment_noop_of_le`, `alignTo_offset`, `alignTo_size`, `danglingPtr_nonpos`, `danglingPtr_pos`, `allocatorAllocate_positive`, `allocatorAllocate_nonpos`, `allocatorGrow_reject_smaller`, `allocatorGrow_reject_overflow`, `allocatorGrow_accept`, `allocatorShrink_reject_larger`, `allocatorShrink_reject_negative`, `allocatorShrink_accept`, `setHook_length`, `setHook_getLast`, `dispatchHook_setHook`, `dispatchHook_nil`, `dispatchHook_some_mem`, `dispatchHook_snoc`, `takeHook_nil`, `takeHook_none_iff`, `takeHook_some_removes_last`.

### `memaux.x` (`XDesign.Stdlib.CompatRust2.MemAuxX`)

**Source:** `stdlib/ext/compat-rust/memaux.x`.

**Modelled definitions/functions:** Alignment helpers (`isValidAlignment`, `alignmentNew`, `alignmentMin`, `alignmentMask`, `log2Aux`, `alignmentLog2`, `alignmentOfValue`); MaybeUninit state (`muNew`, `muUninit`, `muZeroed`, `muWrite`, `muRead`, `muReadState`, `muDrop`); ManuallyDrop (`mdNew`, `mdIntoInner`, `mdTake`, `mdDrop`); dangling handles (`danglingNew`, `danglingIntoInner`, `danglingAsRef`, `danglingAsMut`); slot operations `swapFirst`, `takeSlot`, `replaceSlot`; destructor contracts `needsDrop`, `forgetValue`, `dropValue`.

**Key laws:** Valid alignment iff positive power of two; `alignmentNew` accepts only valid alignments and has examples for 1, 8, rejection of 0/3/negative; minimal alignment and mask bounds; log2 values for 1/2/4/8; `alignmentOfValue` valid; MaybeUninit read/write/read-state/drop transitions including clearing a taken value and overwrite behavior; ManuallyDrop into-inner/take preservation; dangling access; `swapFirst` preserves lengths, is involutive on values, and preserves membership; `takeSlot` returns old and clears; `replaceSlot` old/new behavior; forget/drop laws.

**Unmodelled gaps and assumptions:** Uninitialized memory bytes, validity invariants, lifetimes, pointer provenance and actual Rust `Drop` execution are abstracted. `MaybeUninit` is a presence/absence `Option`, not a byte-level representation; `ManuallyDrop` and `Dangling` are value wrappers; `alignmentOfValue` is an abstract layout rule; runtime panics/undefined behavior from invalid assumptions are not represented.

**Theorems (52):** `isValidAlignment_iff`, `alignmentNew_some_iff`, `alignmentNew_nonpos_none`, `alignmentNew_accepts_one`, `alignmentNew_accepts_eight`, `alignmentNew_rejects_three`, `alignmentNew_rejects_zero`, `alignmentNew_rejects_negative`, `alignmentMin_valid`, `alignmentMask_lt`, `alignmentMask_one`, `alignmentLog2_one`, `alignmentLog2_two`, `alignmentLog2_four`, `alignmentLog2_eight`, `alignmentOfValue_valid`, `muUninit_none`, `muZeroed_none`, `muNew_read`, `muWrite_read`, `muRead_uninit`, `muReadState_clears`, `muReadState_returns`, `muReadState_twice_none`, `muReadState_some`, `muDrop_none`, `muWrite_after_drop`, `muWrite_overwrites`, `mdNew_intoInner`, `mdTake_returns`, `mdDrop_preserves`, `danglingNew_intoInner`, `danglingAsRef_new`, `danglingAsMut_new`, `swapFirst_cons`, `swapFirst_empty_left`, `swapFirst_empty_right`, `swapFirst_lengths`, `swapFirst_involutive`, `swapFirst_union_mem`, `takeSlot_old`, `takeSlot_clears`, `takeSlot_twice_empty`, `replaceSlot_some`, `replaceSlot_none`, `replaceSlot_returns_old`, `replaceSlot_some_stores`, `replaceSlot_none_fails`, `replaceSlot_after_store_returns_stored`, `needsDrop_false`, `forgetValue_eq`, `dropValue_eq`.

### `mem3x.x` (`XDesign.Stdlib.CompatRust2.Mem3X`)

**Source:** `stdlib/ext/compat-rust/mem3x.x`.

**Modelled definitions/functions:** Layout assumptions/intrinsics `memSizeOf`, `memAlignOf`, `memMinAlign`; `forgetUnsized` (`mem3x_forget_unsized` delegation to `MemAuxX.forgetValue`); `Assume` bit flags and `assumeNothing`, `assumeAlignment`, `assumeLifetimes`, `assumeSafety`, `assumeValidity`, `assumeAnd` (fixed bitwise OR), `assumeButNot`, `assumeMaskValue`; `DropGuard` (`dropguardNew`, `dropguardDismiss`); `arrayAssumeInit`, `transposeMaybeUninit`; `MirDiscriminant` (`discriminantNew`, `discriminantOfValue` over `DiscriminantChoiceM`); `DynMeta` (`dynmetaNew`, `dynmetaSize`, `dynmetaAlign`, `dynmetaLayout`).

**Key laws:** Pointer-size assumptions (`memSizeOf`/`memAlignOf` equal 8, size multiple of eight, align power of two); `forgetUnsized` delegates to shared `MemAuxX.forgetValue` and preserves the value identity; each assume flag has its exact bit mask and masks are distinct/combine correctly; `assumeAnd` is bitwise OR, hence commutative, associative, idempotent, identity for nothing, alignment+safety combines to mask 5; `assumeButNot` self/right/left/subset laws and concrete examples; DropGuard starts undismissed, dismissal sets flag and is idempotent while preserving the value; initialized-array conversion length/all-initialized output/remaining-none shapes; transpose cases (`some`/`none`); discriminant constructor/value laws and dynamic core-choice mapping (`optionSome`/`resultOk` = 0, `optionNone`/`resultError` = 1, other fallback = 0); dynamic metadata new/size/align/layout laws.

**Unmodelled gaps and assumptions:** Compiler intrinsic semantics (`assume` UB
assumptions, actual layout of generic types, validity/discriminant reflection)
are not executed; `memSizeOf`/`memAlignOf` model the source's constant 8
assumptions. `mem3x_variant_count` remains a hardcoded stub returning 0 because
no runtime total-variant query exists. `discriminant_value` dynamically
distinguishes the concrete core `Option`/`Result` choices (modeled with
`DiscriminantChoiceM`); arbitrary user choices fall back to discriminant 0 and
cannot be dynamically matched without compile-time type knowledge. The deepening
pass adds exhaustive choice classification, constructor injectivity/
extensionality, exact zero/one iff laws, Option/Result/other collision laws, and
`forgetUnsized` iteration/composition/after-drop/dropguard delegation laws. The
existing reflection helpers (`intr3x.type_name_of_val`, `typeinfox.type_of`,
`miscx.any_type_id`) only return placeholder/name-based values, so generic `T`
reflection is not faked. Uninitialized memory, MIR assumptions and dyn metadata
pointers are abstract.

**Theorems (61):** `memSizeOf_eq_eight`, `memAlignOf_eq_eight`, `memSizeOf_mod_eight`, `memAlignOf_power_two`, `memMinAlign_eq_eight`, `forgetUnsized_delegates`, `forgetUnsized_eq`, `assumeNothing_mask`, `assumeAlignment_mask`, `assumeLifetimes_mask`, `assumeSafety_mask`, `assumeValidity_mask`, `assumeAnd_comm`, `assumeAnd_idempotent`, `assumeAnd_nothing_left`, `assumeAnd_nothing_right`, `assumeAnd_assoc`, `assumeAnd_alignment_safety`, `assumeAnd_alignment_safety_mask`, `assumeButNot_self`, `assumeButNot_nothing_right`, `assumeButNot_nothing_left`, `bool_or_and_not_self`, `assumeButNot_subset`, `assumeAlignment_but_not_safety`, `assumeValidity_but_not_lifetimes`, `dropguardNew_not_dismissed`, `dropguardNew_value`, `dropguardDismiss_sets_true`, `dropguardDismiss_preserves_value`, `dropguardDismiss_idempotent`, `arrayAssumeInit_fst_eq`, `arrayAssumeInit_lengths`, `arrayAssumeInit_remaining_none`, `arrayAssumeInit_all_some_output_some`, `transposeMaybeUninit_some_some`, `transposeMaybeUninit_some_none`, `transposeMaybeUninit_none`, `transposeMaybeUninit_isSome_iff`, `discriminantNew_value`, `discriminantOfValue_option_some`, `discriminantOfValue_option_none`, `discriminantOfValue_result_ok`, `discriminantOfValue_result_error`, `discriminantOfValue_zero`, `discriminantOfValue_examples`, `dynmetaNew_size`, `dynmetaNew_align`, `dynmetaNew_layout`, discriminantChoiceM_exhaustive, discriminantNew_injective, mirDiscriminant_ext, discriminantOfValue_eq_new, discriminantOfValue_value_zero_or_one, discriminantOfValue_value_eq_zero_iff, discriminantOfValue_value_eq_one_iff, discriminantOfValue_option_result_collision, forgetUnsized_forgetUnsized, forgetUnsized_comp, forgetUnsized_after_drop, forgetUnsized_dropguardNew.

### `mirx.x` (`XDesign.Stdlib.CompatRust2.MirX`)

**Source:** `stdlib/ext/compat-rust/mirx.x`.

**Modelled definitions/functions:** `MirOp`/`MirPlace` and `BasicBlock`/`UnwindTerminateReason` constructors; `mirAssume`, `basicBlockNormal`, `basicBlockCleanup`, `basicBlockIndex`, `basicBlockIsNormal`; MIR instruction builders `mirCall`, `mirCast*`, `mirChecked`, `mirDiscriminant`, `mirDrop`, `mirField`, `mirGoto`, `mirMove`, `mirOffset`, `mirPtrMetadata`, `mirReturnTo*`, `mirSetDiscriminant`, `mirStatic`, `mirStaticMut`, `mirStorageDead`, `mirStorageLive`, `mirTailCall`, `mirVariant`, `mirRaw`, `mirPlace`, `mirUnwindTerminateReasonOp`; `mirrorRustcPeek`.

**Key laws:** Assume flag truth/rejection; normal and cleanup basic-block indices; normal/cleanup distinction and non-equality; constructor field-projection/round-trip laws for call, casts, checked instructions, discriminant, drop, field, goto, move, offset, return, static length, storage, tail call, variant, raw and place builders; `mirrorRustcPeek_id`; unwind reason ABI/cleanup values and opcode.

**Unmodelled gaps and assumptions:** The model is a pure builder/operand representation, not a MIR verifier, type checker, borrow checker, interpreter or code generator. Rustc integration, CFG validity, dominance, place provenance, pointer provenance and runtime effects are not modelled; generic values are represented by the chosen Lean payloads, and `mirAssume` is a Boolean contract only.

**Theorems (29):** `mirAssume_true`, `mirAssume_false`, `mirAssume_accepts`, `basicBlockNormal_index`, `basicBlockCleanup_index`, `basicBlockNormal_isNormal`, `basicBlockCleanup_notNormal`, `basicBlockNormal_ne_cleanup`, `mirCall_fields`, `mirCastTransmute_fields`, `mirCastUnsize_fields`, `mirChecked_fields`, `mirDiscriminant_fields`, `mirDrop_fields`, `mirField_fields`, `mirGoto_fields`, `mirMove_fields`, `mirOffset_fields`, `mirReturnValue_fields`, `mirStatic_length`, `mirStorageLive_fields`, `mirTailCall_fields`, `mirVariant_fields`, `mirRaw_fields`, `mirPlace_fields`, `mirrorRustcPeek_id`, `mirUnwind_abi_value`, `mirUnwind_cleanup_value`, `mirUnwind_opcode`.

### `net3x.x` (`XDesign.Stdlib.CompatRust2.Net3X`)

**Source:** `stdlib/ext/compat-rust/net3x.x`.

**Modelled definitions/functions:** `Shutdown` enum and `shutdownCode`; bool/option integer conversion `optionIntToBool`, `boolToOptionInt`; error mapping `socketErrorFromCode`; socket defaults `tcpTtlDefault`, `listenerTtlDefault`, `udpTtlDefault`, `multicastTtlDefault`, `multicastLoopDefault`, `broadcastDefault`, `listenerOnlyV6Default`; IPv6 helpers `socketV6Flowinfo`, `socketV6ScopeId`, `socketV6SetFlowinfo`, `socketV6SetScopeId`, `ipv6SegmentsFromBits`.

**Key laws:** Shutdown code injectivity and distinctness of read/write/both; option-int-to-bool examples (`0`, `1`, negative) and bool-to-option-int round-trip; socket error zero maps to none while nonzero maps to some preserving code; exact TTL defaults and Boolean defaults; zero flowinfo/scope-id and setter identity laws; IPv6 segment split length, bounds, field positions, and concrete examples for low/high bit patterns.

**Unmodelled gaps and assumptions:** Actual socket syscalls, errno-to-error tables, platform-specific option values, blocking/timeouts and network I/O are abstracted. Only the documented constants, conversions and bit splits are modelled; IPv6 socket structure byte order, option storage errors and OS handle lifetimes are not represented.

**Theorems (34):** `shutdownCode_injective`, `shutdown_read_ne_write`, `shutdown_read_ne_both`, `shutdown_write_ne_both`, `optionIntToBool_zero`, `optionIntToBool_one`, `optionIntToBool_neg_one`, `boolToOptionInt_true`, `boolToOptionInt_false`, `optionIntToBool_roundtrip`, `socketError_zero`, `socketError_nonzero`, `socketError_isSome_iff`, `socketError_preserves_code`, `tcpTtlDefault_eq`, `listenerTtlDefault_eq`, `udpTtlDefault_eq`, `multicastTtlDefault_eq`, `multicastLoopDefault_true`, `broadcastDefault_false`, `listenerOnlyV6Default_false`, `socketV6Flowinfo_zero`, `socketV6ScopeId_zero`, `socketV6SetFlowinfo_identity`, `socketV6SetScopeId_identity`, `ipv6SegmentsFromBits_length`, `ipv6SegmentsFromBits_bounds`, `ipv6SegmentsFromBits_first`, `ipv6SegmentsFromBits_fourth`, `ipv6SegmentsFromBits_fifth`, `ipv6SegmentsFromBits_last`, `ipv6SegmentsFromBits_example_one`, `ipv6SegmentsFromBits_example_low_one`, `ipv6SegmentsFromBits_example_ffff`.

### `netaddr.x` (`XDesign.Stdlib.CompatRust2.NetAddrX`)

**Source:** `stdlib/ext/compat-rust/netaddr.x`.

**Modelled definitions/functions:** IPv4 octet validation/parsing `checkOctets`, `parseOctets`, bit packing/bytes `ipv4ToBits4`, `byteAt`, `ipv4FromBitsOctets`; IPv4 address predicates `ipv4IsBroadcast`, `ipv4IsPrivate`, `ipv4IsLoopback`, `ipv4IsUnspecified`, `ipv4IsLinkLocal`, `ipv4IsMulticast`, `ipv4IsDocumentation`, `ipv4IsBenchmarking`, `ipv4IsShared`, `ipv4IsReserved`, `ipv4IsGlobal`; IPv6 formatting/classification helpers `hexNibbles`, `dropLeadingZeros`, `hexSegmentDigits`, `hexDigitChar`, `ipv6Is*Segments`, `multicastScopeFromSegments`, `ipv4MappedOctets`.

**Key laws:** Octet checker accepts exactly four values in `0..255` and returns their Nat list; rejections for negative, 256 and wrong length; exact accepted localhost/10 examples; bit-packing bounds/max/examples and byte extraction bounds; private/loopback/broadcast/unspecified/link-local/multicast/documentation/benchmarking/shared/reserved/global boundary examples and disjointness (`ipv4_*_not_global`); hex nibble lengths/bounds/leading-zero removal; segment formatting length/bounds and zero/255/4096/4660/ffff examples; digit-char bounds/values; IPv6 predicate examples for loopback, multicast, unique-local, link-local, documentation, benchmarking, IPv4-mapped and global; multicast-scope cases and malformed-length fallback; IPv4-mapped octet extraction and wrong-length empty result.

**Unmodelled gaps and assumptions:** The source string parser is modelled only after splitting into integer octets/segments: decimal/dotted text parsing, IPv6 `::` compression, zone identifiers, embedded IPv4 syntax, Unicode, whitespace and error reporting are not modelled. Addresses are represented by their integer octets/segments, not a full Rust `IpAddr` type; `ipv4IsGlobal` is a composition of the explicit predicates, and DNS/resolution logic is out of scope. The malformed multicast-scope list case is recorded as an example of the source fallback behavior, not as a parser contract.

**Theorems (106):** `checkOctets_map_of_all`, `checkOctets_some_spec`, `parseOctets_some_iff`, `parseOctets_wrong_length_none`, `parseOctets_output_length`, `parseOctets_output_bounds`, `parseOctets_reject_negative`, `parseOctets_reject_256`, `parseOctets_reject_three`, `parseOctets_accept_localhost`, `ipv4ToBits4_lt`, `ipv4ToBits4_max`, `ipv4ToBits4_localhost`, `byteAt_lt`, `ipv4FromBitsOctets_length`, `ipv4FromBitsOctets_bounds`, `ipv4FromBitsOctets_localhost`, `parseOctets_accept_10`, `ipv4_private_not_global`, `ipv4_loopback_not_global`, `ipv4_broadcast_not_global`, `ipv4_multicast_not_global`, `ipv4_unspecified_not_global`, `ipv4_linklocal_not_global`, `ipv4_documentation_not_global`, `ipv4_benchmarking_not_global`, `ipv4_shared_not_global`, `ipv4_reserved_not_global`, `ipv4_private_10`, `ipv4_private_172_16`, `ipv4_private_172_31`, `ipv4_private_172_15_false`, `ipv4_private_172_32_false`, `ipv4_private_192_168`, `ipv4_private_192_169_false`, `ipv4_loopback_127`, `ipv4_loopback_126_false`, `ipv4_broadcast_true`, `ipv4_broadcast_false`, `ipv4_multicast_224`, `ipv4_multicast_239`, `ipv4_multicast_223_false`, `ipv4_multicast_240_false`, `ipv4_shared_100_64`, `ipv4_shared_100_127`, `ipv4_shared_100_63_false`, `ipv4_shared_100_128_false`, `ipv4_documentation_192`, `ipv4_documentation_198`, `ipv4_documentation_203`, `ipv4_benchmarking_18`, `ipv4_benchmarking_19`, `ipv4_benchmarking_20_false`, `ipv4_reserved_240`, `ipv4_reserved_239_false`, `ipv4_global_8_8_8_8`, `ipv4_global_10_0_0_1_false`, `ipv4_linklocal_169_254`, `ipv4_linklocal_169_253_false`, `hexNibbles_length`, `hexNibbles_bounds`, `dropLeadingZeros_length_le`, `dropLeadingZeros_mem_sub`, `hexSegmentDigits_nonempty`, `hexSegmentDigits_length_le`, `hexSegmentDigits_bounds`, `hexSegmentDigits_zero`, `hexSegmentDigits_255`, `hexSegmentDigits_4096`, `hexSegmentDigits_4660`, `hexSegmentDigits_ffff`, `hexDigitChar_bounds`, `hexDigitChar_zero`, `hexDigitChar_ten`, `hexDigitChar_fifteen`, `ipv6_multicast_not_unicast`, `ipv6_unspecified_not_global`, `ipv6_loopback_not_global`, `ipv6_multicast_not_global`, `ipv6_linklocal_not_global`, `ipv6_uniquelocal_not_global`, `ipv6_documentation_not_global`, `ipv6_loopback_true`, `ipv6_loopback_false`, `ipv6_unspecified_true`, `ipv6_multicast_ff00`, `ipv6_multicast_ffff`, `ipv6_multicast_feff_false`, `ipv6_uniquelocal_fc00`, `ipv6_uniquelocal_fd00`, `ipv6_uniquelocal_fbff_false`, `ipv6_linklocal_fe80`, `ipv6_linklocal_fec0_false`, `ipv6_documentation_true`, `ipv6_benchmarking_true`, `ipv6_ipv4mapped_true`, `ipv6_ipv4mapped_false`, `ipv6_global_2001_4860`, `multicastScope_interface_local`, `multicastScope_link_local`, `multicastScope_site_local`, `multicastScope_organization`, `multicastScope_global_fourteen`, `multicastScope_invalid_length`, `ipv4MappedOctets_example`, `ipv4MappedOctets_wrong_length`.

### `f16x.x` (`XDesign.Stdlib.CompatRust2.F16X`)

**Source:** `stdlib/ext/compat-rust/f16x.x`.

**Modelled definitions/functions:** Binary16 bit accessors `f16Bits`, `f16FromBits`, `f16ToBits`, `f16Mag`, `f16Sign`, `f16Exp`, `f16Frac`; classification `f16IsNan`, `f16IsInf`, `f16IsFinite`, `f16IsNormal`, `f16IsSubnormal`, `f16IsZero`, `f16IsSignNeg`, `f16IsSignPos`, `f16IsNanB`; sign/negation/absolute `f16Neg`, `f16Abs`; `f16NextUp`, `f16NextDown`; `f16RoundHalfEven`.

**Key laws:** Bit-field bounds and reconstruction; from/to-bits round-trip; sign bit zero/one characterization; finite/normal/subnormal/zero/inf/nan classification partition, mutual exclusion and negation preservation; `f16Neg` bounds, bit formula, involution, magnitude/exponent/fraction preservation, sign flip, and classification preservation; `f16Abs` bounds/involution/idempotence/magnitude-exponent-fraction preservation; `f16IsNanB` iff; `f16NextUp` special values (positive/negative infinity, NaN, max finite, zero, negative one), NaN stability, fixed negative-zero branch (`f16NextUp 32768 = 1`, not NaN); `f16NextDown` zero/negative-zero examples (`f16NextDown 0 = 32769`); half-even rounding bounds, zero-shift/tie/exact/above-below/sample 53-bit cases.

**Unmodelled gaps and assumptions:** Only the listed bit/classification/negation/
abs/next-up/next-down/half-even-rounding/copysign/category helpers are modelled;
floating-point arithmetic (add/sub/mul/div/rem, sqrt, sin/cos, conversions), NaN
payload/signaling distinctions, subnormal rounding edge cases beyond stated
lemmas, and hardware float behavior are not modelled. The deepening pass adds
`f16Copysign` bit laws (magnitude, sign, neg-a/neg-b commutation, self identity,
category preservation, examples) and `f16FpCategory` (NaN=0, inf=1, zero=2,
subnormal=3, normal=4) with branch equalities, exhaustive iff characterizations,
range/invariance laws and examples. `f16RoundHalfEven` is a sampled/bounded
integer model rather than a proof over every finite input. The former
negative-zero next-up defect is fixed in source and modelled above.

**Theorems (93):** `f16Bits_lt`, `f16Mag_lt`, `f16Exp_lt`, `f16Frac_lt`, `f16Sign_lt`, `f16Mag_decomp`, `f16From_toBits`, `f16To_fromBits`, `f16Sign_eq_zero_iff`, `f16Sign_eq_one_iff`, `f16IsFinite_iff`, `f16_classify_partition`, `f16IsNan_not_inf`, `f16IsNan_not_normal`, `f16IsInf_not_normal`, `f16IsNormal_not_subnormal`, `f16IsNormal_not_zero`, `f16IsSubnormal_not_zero`, `f16Sign_neg_iff`, `f16Sign_zero_iff_pos`, `f16Sign_zero_or_one`, `f16Neg_lt`, `f16Bits_neg`, `f16Neg_of_lt`, `f16Neg_of_ge`, `f16Neg_involutive`, `f16Mag_neg`, `f16Exp_neg`, `f16Frac_neg`, `f16IsNan_neg`, `f16IsInf_neg`, `f16IsFinite_neg`, `f16IsNormal_neg`, `f16IsSubnormal_neg`, `f16IsZero_neg`, `f16IsSignNeg_neg`, `f16Abs_lt`, `f16Abs_neg`, `f16Abs_idempotent`, `f16Mag_abs_eq`, `f16Exp_abs`, `f16Frac_abs`, `f16IsNanB_iff`, `f16NextUp_pos_inf`, `f16NextUp_neg_inf`, `f16NextUp_nan`, `f16NextUp_max_pos`, `f16NextUp_zero`, `f16NextUp_neg_one`, `f16NextUp_nan_stays`, `f16NextUp_neg_zero`, `f16NextUp_neg_zero_not_nan`, `f16NextDown_zero`, `f16NextDown_neg_zero`, `f16RoundHalfEven_zero_shift`, `f16RoundHalfEven_bounds`, `f16RoundHalfEven_sample_ties`, `f16RoundHalfEven_sample_exact`, `f16RoundHalfEven_sample_above_below`, `f16RoundHalfEven_f64_ties`, `f16RoundHalfEven_f64_above_below`, f16Copysign_lt, f16Bits_copysign, f16Mag_copysign, f16Exp_copysign, f16Frac_copysign, f16IsSignNeg_copysign_iff, f16IsNan_copysign, f16IsInf_copysign, f16IsFinite_copysign, f16IsNormal_copysign, f16IsSubnormal_copysign, f16IsZero_copysign, f16Copysign_neg_a, f16Copysign_of_pos, f16Copysign_of_neg, f16Copysign_neg_b, f16Copysign_self, f16Copysign_examples, f16FpCategory_nan, f16FpCategory_inf, f16FpCategory_zero, f16FpCategory_subnormal, f16FpCategory_normal, f16FpCategory_lt_five, f16FpCategory_eq_zero_iff, f16FpCategory_eq_one_iff, f16FpCategory_eq_two_iff, f16FpCategory_eq_three_iff, f16FpCategory_eq_four_iff, f16FpCategory_neg, f16FpCategory_copysign, f16FpCategory_examples.

### `f128x.x` (`XDesign.Stdlib.CompatRust2.F128X`)

**Source:** `stdlib/ext/compat-rust/f128x.x`.

**Modelled definitions/functions:** Double-double ordered pair `F128Z` and operations `f128Z`, `f128DivEuclidZ` (fixed Euclidean quotient rounding), `f128Neg`, `f128Cmp`, `f128Max`, `f128Min`, `f128Clamp`, `f128Abs`, `f128Copysign`, `f128Split`; bit-view helpers `F128Bits`, `f128FlipSignBits` (fixed sign-bit toggle), masks/decoders `f128ExpMask`, `f128MantMask`, `f128SignMask`, `f128WellBits`, `f128DecodeSignNat`, `f128DecodeExp`, `f128DecodeHigh`, `f128DecodeLow`, `f128BitsZero`, `f128BitsNegZero`, `f128BitsInf`, `f128BitsNan`.

**Key laws:** Lexicographic comparison reflexivity, equality iff both components equal, `<`/`≤` characterizations, antisymmetry and trichotomy; max/min selection/self/idempotence; clamp below/above/mid and returned-value laws; negation involution; absolute value nonnegative high component, idempotence, and sign behavior under nonzero high component; copysign same/different, sign and idempotence laws with nonzero-high assumptions; split fst/snd/recombine; fixed Euclidean quotient examples (`-7/3 → -3`, `7/-3 → -2`, `-7/-3 → 3`); bit masks fit in three limbs, disjointness of sign/exponent/mantissa masks, decoder bounds, well-bits constants, exact zero/negative-zero/infinity/NaN bit-view decodes; fixed sign-bit toggle maps zero ↔ negative zero and is involutive.

**Unmodelled gaps and assumptions:** The actual double-double floating-point arithmetic (`f128x_add`, `mul`, `div`, `rem`, `sqrt`, `pow`, rounding and special-value algebra) is not modelled; `F128Z` uses ordered `Int` components rather than IEEE bit-level double-double semantics. Bit-view lemmas cover constants/masks and selected decoders, not all possible 128-bit values or NaN payloads. The fixed source now preserves signed zero in negation/subtraction/copysign and returns floor/ceil Euclidean quotients; remaining signed-zero behavior inside full arithmetic and NaN corner cases is outside the pure model.

**Theorems (49):** `f128DivEuclidZ_neg_seven_three`, `f128DivEuclidZ_seven_neg_three`, `f128DivEuclidZ_neg_seven_neg_three`, `f128Cmp_refl`, `f128Cmp_eq_zero_iff`, `f128Cmp_lt_iff`, `f128Cmp_le_iff`, `f128Cmp_antisym`, `f128Cmp_trichotomy`, `f128Max_eq_left`, `f128Max_eq_right`, `f128Min_eq_left`, `f128Min_eq_right`, `f128Max_self`, `f128Min_self`, `f128Clamp_below`, `f128Clamp_above`, `f128Clamp_mid`, `f128Clamp_returns`, `f128Neg_involutive`, `f128Abs_hi_nonneg`, `f128Abs_idempotent`, `f128Abs_neg_of_hi_ne`, `f128Copysign_same`, `f128Copysign_diff`, `f128Copysign_sign_of_hi_ne`, `f128Copysign_idempotent`, `f128Split_fst`, `f128Split_snd`, `f128Split_recombine`, `f128FlipSignBits_zero`, `f128FlipSignBits_negZero`, `f128FlipSignBits_involutive`, `f128SignMask_l3`, `f128ExpMask_l3`, `f128MantMask_l3`, `f128MantMask_l0_succ`, `f128ExpMask_disjoint_sign`, `f128MantMask_disjoint_sign`, `f128MantMask_disjoint_exp`, `f128DecodeExp_lt`, `f128DecodeSignNat_lt`, `f128WellBits_constants`, `f128DecodeHigh_lt`, `f128DecodeLow_lt`, `f128BitsZero_decode`, `f128BitsNegZero_decode`, `f128BitsInf_decode`, `f128BitsNan_decode`.

### `int128.x` (`XDesign.Stdlib.CompatRust2.Int128X`)

**Source:** `stdlib/ext/compat-rust/int128.x`.

**Modelled definitions/functions:** Modulus constants `M128`, `H128`, `U64_LIMIT`, `I64_SIGN`; modular arithmetic `mod128`, `add128`, `neg128`, `sub128`, `mul128`, shifts `shl128`, `shr128`; conversions `fitsU64`, `fitsI64`, `fromU64`, `toU64Raw`; sign/comparison/absolute helpers `negBit`, `cmpUnsigned`, `cmpSigned`, `abs128`; signed division helpers `divTruncSigned`, `remTruncSigned`, `divFloorSigned`, `checkedDivSigned`, `checkedRemSigned`; checked operations `checkedAdd`, `checkedSub`, `checkedMul`, `checkedNeg`, `checkedAbs`; saturating operations `saturatingAdd`, `saturatingSub`, `saturatingMul`; power-of-two wrapper `nextPowerOfTwoSource`.

**Key laws:** `M128 = 2^128` positivity and relation to `H128`; modular reduction bounds/idempotence; add/sub/neg/mul closure, commutativity, associativity, identities and inverse/distributivity laws modulo `M128`; shift large/zero and selected round-trip/rounding laws; `fitsU64`/`fitsI64` boundary examples; `fromU64`/`toU64Raw` round-trip and high-bit drop; sign-bit and unsigned/signed comparison laws; fixed signed `checkedMul` accepts valid negative products (`2 * -1 = -2`) and rejects min*-1/overflow; truncating signed quotient/remainder examples (including `-7/3`, `7/-3`, `-7/-3`) and floor division examples; checked/wrapping/overflowing signed division zero and min/-1 rejection; fixed saturating add/sub/mul bounds (unsigned underflow `0`, unsigned overflow all ones, signed overflow `max_signed`/`min`); fixed next-power-of-two width formula (`width 3 → 8`, width 128 → 0) and monotonic bound above the prior power.

**Unmodelled gaps and assumptions:** The four-limb source `Int128` record is
represented by `Nat` modulo `2^128`; only the listed deterministic arithmetic/
comparison/checking/division helpers are modelled, not every int128 method (e.g.
full parsing/formatting, bit-count utilities beyond selected laws, macros and
all overflow/strict wrappers). Explicit Euclidean helpers
(`int128_div_euclid_signed`/`rem_euclid_signed`) are retained for the dedicated
euclid APIs, while checked/wrapping/overflowing/saturating signed division now
use truncating helpers; `int128_div_floor_signed` rounds toward `-∞`. Signed
min/-1 wrapping and overflow-flag branches follow the source's special cases.
The deepening pass adds `checkedNeg`/`checkedAbs` none/some characterization
theorems and saturating-of-checked plus unsigned none-saturation laws for
add/sub/mul.

**Theorems (119):** `M128_pos`, `M128_two_H128`, `H128_lt_M128`, `mod128_lt`, `mod128_is_mod`, `mod128_lt'`, `mod128_mod128`, `add128_well`, `add128_comm`, `add_assoc_mod`, `add128_assoc`, `add128_zero_right`, `add128_zero_left`, `neg128_well`, `neg128_zero`, `neg128_one`, `add128_neg_right`, `add128_neg_left`, `neg128_neg128`, `sub128_well`, `sub128_eq_add_neg`, `sub128_self`, `mul128_well`, `mul128_comm`, `mul_assoc_mod`, `mul128_assoc`, `mul128_one_left`, `mul128_one_right`, `mul128_zero_left`, `mul128_zero_right`, `mul_distrib_add_mod`, `mul128_distrib_add`, `shl128_zero_amount`, `shr128_zero_amount`, `shl128_large`, `shr128_large`, `shl128_well`, `shr128_well`, `shl128_zero`, `shr128_zero`, `shr128_shl128_of_lt`, `shl128_roundtrip_example`, `shl128_roundtrip_example2`, `shr128_roundtrip_boundary`, `fitsU64_zero`, `fitsU64_max`, `fitsU64_rejects_two64`, `fitsI64_max`, `fitsI64_rejects_min_positive`, `fitsI64_min_negative`, `fitsI64_rejects_below_min`, `fromU64_toU64Raw`, `toU64Raw_drops_high_bits`, `negBit_zero`, `negBit_one`, `negBit_min`, `negBit_max`, `divTruncSigned_neg_seven_three`, `remTruncSigned_neg_seven_three`, `divTruncSigned_seven_neg_three`, `remTruncSigned_seven_neg_three`, `divTruncSigned_neg_seven_neg_three`, `remTruncSigned_neg_seven_neg_three`, `checkedDivSigned_neg_seven_three`, `checkedRemSigned_seven_neg_three`, `checkedDivSigned_zero_none`, `checkedDivSigned_min_minus_one_none`, `checkedRemSigned_min_minus_one_none`, `divFloorSigned_seven_neg_three`, `divFloorSigned_neg_seven_three`, `checkedAdd_unsigned_accept_example`, `checkedAdd_unsigned_overflow_example`, `checkedAdd_signed_accept_negative`, `checkedAdd_signed_accept_min_plus_one`, `checkedAdd_signed_reject_positive_overflow`, `checkedAdd_signed_reject_negative_overflow`, `checkedSub_unsigned_accept_example`, `checkedSub_unsigned_underflow_example`, `checkedSub_signed_accept_negative`, `checkedSub_signed_reject_min_minus_one`, `checkedSub_signed_accept_min_minus_neg_one`, `checkedNeg_min_signed_rejects`, `checkedNeg_min_unsigned_accepts`, `checkedNeg_one_signed`, `checkedAbs_min_rejects`, `checkedAbs_minus_one`, `checkedAbs_five`, `checkedMul_unsigned_example`, `checkedMul_unsigned_overflow_example`, `checkedMul_signed_negative_valid_pattern`, `checkedMul_signed_accept_valid_negative`, `checkedMul_signed_accept_minus_one_times_minus_one`, `checkedMul_signed_reject_positive_overflow`, `checkedMul_signed_reject_min_times_two`, `checkedMul_signed_reject_min_times_minus_one`, `saturatingSub_unsigned_underflow_fixed`, `saturatingMul_unsigned_overflow_fixed`, `saturatingAdd_signed_positive_overflow_fixed`, `saturatingSub_signed_positive_overflow_fixed`, `saturatingSub_signed_negative_underflow_fixed`, `saturatingMul_signed_negative_overflow_fixed`, `saturatingMul_signed_positive_overflow_fixed`, `saturatingMul_signed_min_times_minus_one_fixed`, `saturatingAdd_unsigned_example`, `nextPowerOfTwoSource_eq`, `nextPowerOfTwoSource_three_width`, `nextPowerOfTwoSource_two_width`, `nextPowerOfTwoSource_overflow_width`, `nextPowerOfTwoSource_larger_than_input`, checkedNeg_none_iff, checkedNeg_some_neg128, checkedAbs_none_iff, checkedAbs_eq_some_abs128, saturatingAdd_of_checked, saturatingSub_of_checked, saturatingMul_of_checked, saturatingAdd_none_unsigned, saturatingSub_none_unsigned, saturatingMul_none_unsigned.

### `os3x.x` (`XDesign.Stdlib.CompatRust2.Os3X`)

**Source:** `stdlib/ext/compat-rust/os3x.x`.

**Modelled definitions/functions:** Permission mode helpers `modeWritableBits`, `permReadonly`, `setReadonly`; open-option builders/fields `OpenOptX`, `openOptNew`, `openOptCustomFlags`, `openOptMode`, `openOptAccess`, `openOptShare`, `openOptAttrs`, `openOptQos`, `openOptFreezeAccess`, `openOptFreezeWrite`; ancillary state `AncillaryX`, `ancillaryNew`, `ancillaryClear`, `ancillaryIsEmpty`, `ancillaryLen`, `ancillaryCapacity`, `ancillaryAddFds`, `ancillaryAddCred`; exit status `ExitStatusX`, `exitFromRaw`, `exitIntoRaw`, `exitSignal`; directory builders `DirBuilderX`, `dirBuilderNew`, `dirBuilderExtMode`, `DirX`, `dirNew`; Unix socket address `UnixSocketAddrX`, `socketAddrAsPathname`, `socketAddrIsUnnamed`.

**Key laws:** Readonly checks all write bits `mode & 0o222 == 0`; set-readonly clears/sets `0o222` while preserving high/unrelated bits, with truth values, idempotence and examples (`setReadonly 0 false = 146`, `setReadonly 420 true = 292`, `permReadonly 292`, `¬ permReadonly 420`); open option default fields (flags 0, mode 438), each setter updates its field and preserves another, and freeze access/write are identity; ancillary new/clear emptiness and lengths, capacity equals length, adding fds/creds increases length and preserves the other channel; exit raw/into-raw round-trip and signal extraction for negative vs nonnegative raw values; directory builder default mode 511 and extended mode; dir path field; socket address pathname none iff unnamed, some pathname extraction and examples.

**Unmodelled gaps and assumptions:** Filesystem, process, permission-changing syscalls, actual open/stat/dir operations, platform errors, environment variables and Unix socket OS behavior are not modelled. Mode values are `Nat` bitmasks matching Unix `PermissionsExt` (`0o222` write mask); open options are data records with no syscall effect. `os3x_data_home_dir`/`state_home_dir` now follow `APPDATA`/`XDG_DATA_HOME` with platform fallback paths in source and are covered by the regression test, while actual directory existence/creation syscalls remain out of scope. Actual error variants and FFI handles are omitted. The latest pass implemented real XDG directory lists in source: `os3x_config_dirs`/`os3x_data_dirs` split `XDG_CONFIG_DIRS`/`XDG_DATA_DIRS` on `:` with `/etc/xdg` and `/usr/local/share:/usr/share` defaults (empty entries dropped, empty result falls back to defaults), added `os3x_xdg_dirs_iter`/`os3x_xdg_dirs_iter_next`/`os3x_xdg_dirs_iter_remaining` over `XdgDirsIter`, and made the legacy separator helpers return `path.separator()`. The Lean `XdgDirsIterX` section models list filtering and iterator `next`/`remaining` with exhaustion, advance and length laws.

**Theorems (42):** `xdgSplitList_nil_raw`, `xdgSplitList_default_of_only_empty`, `xdgSplitList_keeps`, `xdgSplitList_examples`, `xdgDirsIterRemaining_eq_drop`, `xdgDirsIterNext_none_iff`, `xdgDirsIterNext_advances`, `xdgDirsIterNext_at_end`, `xdgDirsIter_remaining_length`, `xdgDirsIter_remaining_le`, `xdgDirsIter_remaining_at_end`, `xdgDirsIter_examples`,  `mode_xor_clear_writable`, `perms_setReadonly_true`, `perms_setReadonly_false`, `perms_setReadonly_false_of_readonly`, `perms_setReadonly_true_idempotent`, `perms_setReadonly_examples`, `openOptNew_fields`, `openOptCustomFlags_fields`, `openOptMode_fields`, `openOptAccess_fields`, `openOptShare_fields`, `openOptAttrs_fields`, `openOptQos_fields`, `openOptFreeze_identity`, `ancillaryNew_empty`, `ancillaryNew_len`, `ancillaryClear_empty`, `ancillaryClear_len`, `ancillaryCapacity_eq_len`, `ancillaryAddFds_len`, `ancillaryAddCred_len`, `ancillaryAddCred_preserves_fds`, `ancillaryAddFds_preserves_creds`, `exitFromInto_roundtrip`, `exitSignal_negative`, `exitSignal_nonnegative`, `exitSignal_neg_positive`, `exitSignal_examples`, `dirBuilderNew_fields`, `dirBuilderExtMode_fields`, `dirNew_path`, `socketAddrAsPathname_none_iff`, `socketAddrAsPathname_some`, `socketAddr_examples`.

### `plat3x.x` (`XDesign.Stdlib.CompatRust2.Plat3X`)

**Source:** `stdlib/ext/compat-rust/plat3x.x`.

**Modelled definitions/functions:** Borrowed buffer `BBufX` (`bbufNew`, `bbufCapacity`, `bbufLen`, `bbufIsInit`, `bbufClear`, `bbufSetInit`, `bbufFilledBytes`, `bbufUnfilledBytes`); borrowed cursor `BCursorX` (`bcurNew`, `bcurAdvance`, `bcurAdvanceChecked`, `bcurCapacity`, `bcurIsInit`, `bcurReborrow`, `bcurEnsureInit`, `bcurAppendMeta`); `TakeX` (`takeNew`, `takeSetLimit`); `ChainX` (`chainNew`); `CursorX` (`cursorNew`, `cursorSplitAt`); seek enum injections `seekFromStart`, `seekFromCurrent`, `seekFromEnd`; I/O list helpers `writeVectoredTotal`, `skipUntil`; environment helpers `envLookup`, `envSet`; command wrappers `cmdNew`, `cmdEnv`, `cmdEnvClear`, `cmdGetCurrentDir`; reservation guard `osReserveOk`.

**Key laws:** Buffer new/clear/init counts and filled/unfilled lengths; cursor initial/advance position, filled/initialized bounds, capacity preservation, checked advance acceptance iff the limit allows it, ensure-init counts and is-init iff, reborrow identity, append-metadata capacity/filled bounds; take/chain fields; cursor split append decomposition and first-length bounds; seek constructors injective; vectored-write length sums for nil/cons/append/single; `skipUntil` nil/head-delimiter/cons/neighbor/length/absent and concrete examples; environment lookup/set same/other keys; command field/lookup/clear/current-dir contracts; `osReserveOk` zero/overflow/additional-bound/examples.

**Unmodelled gaps and assumptions:** Actual I/O buffers, borrow lifetimes, cursor initialization memory, seek operations, OS environment/process spawning/current-directory syscalls and error propagation are abstracted. The models assume well-formed list/record states and use source limits (e.g. integer bounds) without proving every precondition implied by Rust's unsafe buffer APIs. Callback/FFI behavior and real platform I/O results are outside this pure contract layer.

**Theorems (58):** `bbufNew_capacity`, `bbufNew_fields`, `bbufClear_fields`, `bbufClear_not_isInit`, `bbufSetInit_initCount`, `bbufSetInit_filled_le`, `bbufSetInit_isInit_iff`, `bbufSetInit_capacity`, `bbufFilledBytes_length`, `bbufUnfilledBytes_length`, `bcurNew_pos`, `bcurAdvance_pos`, `bcurAdvance_filled`, `bcurAdvance_filled_ge_old`, `bcurAdvance_filled_ge_pos`, `bcurAdvance_capacity`, `bcurAdvanceChecked_some`, `bcurAdvanceChecked_none`, `bcurAdvanceChecked_accepts_iff`, `bcurAdvanceChecked_pos`, `bcurEnsureInit_initCount`, `bcurEnsureInit_isInit_iff`, `bcurReborrow_identity`, `bcurAppendMeta_pos_le_capacity`, `bcurAppendMeta_filled_ge_old`, `bcurAppendMeta_filled_ge_pos`, `bcurAppendMeta_capacity`, `takeNew_fields`, `takeSetLimit_fields`, `chainNew_getters`, `cursorSplit_append`, `cursorSplit_fst_length_le`, `cursorSplit_fst_length_le_at`, `seekFromStart_inj`, `seekFromCurrent_inj`, `seekFromEnd_inj`, `writeVectoredTotal_nil`, `writeVectoredTotal_cons`, `writeVectoredTotal_append`, `writeVectoredTotal_single`, `skipUntil_nil`, `skipUntil_head_delim`, `skipUntil_cons_ne`, `skipUntil_le_length`, `skipUntil_absent`, `skipUntil_examples`, `envLookup_set_same`, `envLookup_set_other`, `cmdNew_fields`, `cmdEnv_preserves_program`, `cmdEnv_lookup_same`, `cmdEnvClear_fields`, `cmdGetCurrentDir_none_iff`, `cmdGetCurrentDir_some`, `osReserveOk_zero`, `osReserveOk_overflow_rejected`, `osReserveOk_additional_bound`, `osReserveOk_examples`.

### `rc.x` (`XDesign.Stdlib.CompatRust2.RC`)

**Source:** `stdlib/ext/compat-rust/rc.x`.

**Modelled definitions/functions:** Reference-count state `RcS` and Box state `BoxS`; Rc helpers `rcNew`, `rcClone`, `rcStrong`, `rcWeakCount`, `rcDowngrade`, `rcUpgrade`, `rcDrop`, `rcWeakDrop`, `rcTryUnwrap`, `rcIntoInner`, `rcUnwrapOrClone`, `rcMakeMut`, `rcGet`, `rcSet`, `rcReplace`, `rcGetMut`, `rcIsUnique`, `rcWeakExpired`, `rcSwap`; Arc aliases/laws `arcNew`, `arcClone`, `arcDowngrade`, `arcUpgrade`, `arcDrop`, `arcWeakDrop`, `arcMakeMut`, `arcGet`; Boxed helpers `boxedNew`, `boxedGet`, `boxedSet`, `boxedIntoInner`, `boxedLeak`, `boxedAsRef`.

**Key laws:** Rc new counts/value; clone increments strong and preserves value/weak; downgrade/upgrade fields, none iff expired, and round-trip; drop positive/nonpositive transitions, preservation and nonnegative strong counts; weak drop counts; try-unwrap ok/none iff and properties; into-inner acceptance; unwrap-or-clone unique vs shared branch values; make-mut unique/shared/shared-result counts; set/get/replace/get-mut/is-unique/weak-expired laws; swap value exchange and involution; Arc count/upgrade/drop/unique-make-mut laws and downgrade-upgrade; Boxed new/get/set/into-inner/leak/as-ref laws.

**Unmodelled gaps and assumptions:** Heap allocation, pointers/handle identity, destructor execution, cycles/leaks, atomic ordering and concurrent access are abstracted. Counts are `Nat` values in a pure record while the source uses mutable list cells whose aliases share state; negative counter behavior and unordered/overflow edge cases are not represented. Generic payloads are specialized in the model, and `Result`/`Option` branches are simplified to the source's observable success/failure contracts.

**Theorems (47):** `rcNew_counts`, `rcNew_value`, `rcClone_strong`, `rcClone_preserves`, `rcDowngrade_fields`, `rcUpgrade_none_iff`, `rcUpgrade_some`, `rcDowngrade_upgrade`, `rcDrop_positive`, `rcDrop_nonpositive`, `rcDrop_preserves`, `rcDrop_strong_nonneg`, `rcWeakDrop_positive`, `rcWeakDrop_nonpositive`, `rcTryUnwrap_ok`, `rcTryUnwrap_none`, `rcTryUnwrap_ok_props`, `rcTryUnwrap_none_iff`, `rcIntoInner_ok`, `rcIntoInner_none`, `rcIntoInner_some_iff`, `rcUnwrapOrClone_unique`, `rcUnwrapOrClone_shared`, `rcMakeMut_unique`, `rcMakeMut_shared`, `rcMakeMut_shared_result`, `rcSet_fields`, `rcGet_matches_value`, `rcGetMut_some_iff`, `rcIsUnique_iff`, `rcWeakExpired_iff`, `rcExpired_after_tryUnwrap`, `rcSwap_values`, `rcSwap_involutive`, `arcNew_counts`, `arcClone_increments`, `arcDowngrade_increments_weak`, `arcUpgrade_none_iff`, `arcDrop_positive`, `arcMakeMut_unique`, `arcDowngrade_upgrade`, `boxedNew_get`, `boxedSet_returns_old`, `boxedGet_set`, `boxedIntoInner_eq_get`, `boxedLeak_eq_get`, `boxedAsRef_eq_get`.

### `rc2x.x` (`XDesign.Stdlib.CompatRust2.RC2X`)

**Source:** `stdlib/ext/compat-rust/rc2x.x`.

**Modelled definitions/functions:** Weak/strong count wrappers `weakNew`, `incrementStrong`, `decrementStrong` (clamped at zero), `resetCounts`; Box constructors/operations `boxNewUninit`, `boxNewZeroed`, `boxNewSlice`, `boxNewZeroedSlice`, `boxMap`, `boxTryMap`, `boxTake`, `boxCloneFromRef`, `boxIntoBoxedSlice`, `boxWrite`; UniqueArc/UniqueRc wrappers `uniqueArcNew`, `uniqueArcIntoArc`, `uniqueArcDowngrade`, `uniqueArcMap`, `uniqueArcTryMap`, `uniqueRcNew`, `uniqueRcIntoRc`, `uniqueRcDowngrade`; iteration `boxedIterNew`, `boxedIterNext`; ThinBox `thinBoxNew`, `thinBoxIntoInner`.

**Key laws:** Weak new counts zero and expired; increment/decrement strong count changes, decrement clamps at zero and never increases count, inverse identity on nonnegative strong counts, with preservation of weak/value; reset-counts fields and idempotence; uninitialized/zeroed box constructors yield none and slice constructors have exact length; map/try-map/take/clone/into-boxed-slice/write projections; UniqueArc/UniqueRc new counts, identity into-wrapper conversions, downgrade weak increment and map value/counts/try-map branches; indexed iterator next none iff out of range with concrete examples; ThinBox round-trip.

**Unmodelled gaps and assumptions:** Raw pointer handoff (`into_raw`/`from_raw`/`as_ptr`/`NonNull`), allocator parameters, actual uninitialized/zeroed allocation, unique aliasing guarantees and ThinBox layout are abstracted or omitted. Source decrement helpers now guard `counts[0] > 0`; model counters are `Int` records with zero-clamping and do not model negative/invalid raw counts or concurrent atomics. Calls such as `rc.boxed_new` follow X's module-qualified spelling for `rc_boxed_new` (verified by the module naming convention), not a missing declaration.

**Theorems (36):** `weakNew_counts`, `weakNew_expired`, `incrementStrong_count`, `decrementStrong_clamps_zero`, `decrementStrong_strong_le`, `incrementStrong_decrementStrong`, `decrementStrong_preserves`, `incrementStrong_preserves`, `resetCounts_fields`, `resetCounts_idempotent`, `boxNewUninit_isNone`, `boxNewZeroed_isNone`, `boxNewSlice_length`, `boxNewZeroedSlice_length`, `boxMap_apply`, `boxTryMap_some`, `boxTryMap_none`, `boxTake_some`, `boxCloneFromRef_eq`, `boxIntoBoxedSlice_length`, `boxWrite_fields`, `uniqueArcNew_counts`, `uniqueArcIntoArc_identity`, `uniqueArcDowngrade_weak`, `uniqueArcMap_value`, `uniqueArcMap_counts`, `uniqueArcTryMap_some`, `uniqueArcTryMap_none`, `uniqueRcNew_counts`, `uniqueRcIntoRc_identity`, `uniqueRcDowngrade_weak`, `boxedIterNext_none_iff`, `boxedIterNext_some`, `boxedIterNext_none_out_of_range`, `boxedIterNext_examples`, `thinBoxNew_intoInner`.

### `simd.x` (`XDesign.Stdlib.CompatRust2.SimdX`)

**Source:** `stdlib/ext/compat-rust/simd.x`.

**Modelled definitions/functions:** Lane helpers `simdLength`, `splat`, `mapLanes`, `mapLanes2`, `shiftMod64`, `shlLane`, `shrLane`; reductions `reduceAll`, `reduceAny`; masks `bitAt`, `maskFromBits`, `maskToBitsAux`, `maskToBits`; permutations/fills `reverseLanes`, `rotateLeft`, `rotateRight`, `shiftLeftZeros`, `shiftRightZeros`, `selectLanes`, `interleaveLanes`, `resizeLanes`.

**Key laws:** Length preservation/definition for all lane operations; splat length/all-equal/zero/one; map length/splat/composition; mapLanes2 length and additive commutativity; shift count modulo 64 and add-64 periodicity, zero-shift identities; reduction nil/cons truth laws and append iff laws; mask extraction length, zero mask, and concrete mask-to-bit examples; reverse length/involution; rotate lengths, zero and multiples-of-length cases with examples; zero-fill shift lengths and examples; select length/example; interleave length/example; resize length/example.

**Unmodelled gaps and assumptions:** Hardware SIMD types, lane widths, signed/float arithmetic, saturation/overflow behavior and target intrinsics are not modelled. Lanes are lists of `Nat`/`Bool`-style values with total Lean functions; shift semantics model the source's modulo-64 convention rather than machine-specific vector instructions, and only the listed helpers have contracts. Index/mask validity for out-of-range selections is abstracted into total functions/examples.

**Theorems (46):** `simdLength_eq`, `splat_length`, `splat_zero`, `splat_one`, `splat_all_eq`, `mapLanes_length`, `mapLanes_splat`, `mapLanes_map`, `mapLanes2_length`, `mapLanes2_add_comm`, `shiftMod64_add64`, `shlLane_add64`, `shrLane_add64`, `shlLane_zero`, `shrLane_zero`, `reduceAll_nil`, `reduceAll_true_cons`, `reduceAll_false_cons`, `reduceAny_nil`, `reduceAny_true_cons`, `reduceAny_false_cons`, `reduceAll_append`, `reduceAny_append`, `reduceAll_append_iff`, `reduceAny_append_iff`, `maskFromBits_length`, `maskFromBits_zero`, `maskToBits_nil`, `maskToBits_examples`, `reverseLanes_length`, `reverseLanes_involutive`, `rotateLeft_length`, `rotateLeft_zero`, `rotateLeft_length_multiple`, `rotateRight_length`, `rotate_examples`, `shiftLeftZeros_length`, `shiftRightZeros_length`, `shiftZeros_examples`, `selectLanes_length`, `selectLanes_example`, `interleaveLanes_length`, `interleaveLanes_example`, `resizeLanes_length`, `resizeLanes_example`, `mapLanes_lanes_example`.

### `taskx.x` (`XDesign.Stdlib.CompatRust2.TaskX`)

**Source:** `stdlib/ext/compat-rust/taskx.x`.

**Modelled definitions/functions:** `PollT` inductive and helpers `pollIsReady`, `pollIsPending`, `pollMap`, `pollJoin`; waker records/builders `wakerNew`, `wakerFromFnPtr`, `wakerFromRaw`, `wakerNoop`, `localWakerNew`, `localWakerFromRaw`, `localWakerNoop`, `rawWakerNew`, `rawWakerVTableNew`, `wakerWillWake`, `localWakerWillWake`; contexts `contextNew`, `contextFromWaker`, `contextBuilderNew`, `builderWaker`, `builderLocal`, `builderExt`, `builderBuild`; futures/tasks `futureReady`, `futurePoll`, `futureReadyIntoInner`, `pollFnNew`, `pollFnCall`, `futureAsyncDrop`.

**Key laws:** Ready/pending predicates and negation; poll map ready/pending and ready preservation; join ready iff both ready, value extraction for ready pairs, pending propagation from left/right; waker field builders, noop/from-raw fields, will-wake reflexive/symmetric/transitive, same-waker and from-raw iff; local/raw waker fields and reflexive will-wake; context and builder fields/build; ready-future value/into-inner/poll/ready laws; poll function application; async-drop identity.

**Unmodelled gaps and assumptions:** Async executor scheduling, actual wake callbacks/vtables, pointer identity, thread safety/atomics, lifetimes, pinning and async-drop runtime effects are not modelled. Wakers and contexts are pure records whose wake relation is an equivalence-style predicate; generic values are specialized in Lean and `fromFnPtr`/`fromRaw` abstract external function pointers. No actual future suspension or polling loop is executed.

**Theorems (38):** `pollIsReady_ready`, `pollIsReady_pending`, `pollIsPending_ready`, `pollIsPending_pending`, `pollIsPending_iff_not_ready`, `pollMap_ready`, `pollMap_pending`, `pollMap_preserves_ready`, `pollJoin_ready_iff`, `pollJoin_value`, `pollJoin_pending_left`, `pollJoin_pending_right`, `wakerNew_fields`, `wakerFromRaw_fields`, `wakerNoop_fields`, `wakerWillWake_refl`, `wakerWillWake_symm`, `wakerWillWake_trans`, `wakerNew_willWake_same`, `wakerWillWake_fromRaw_iff`, `localWakerNew_fields`, `localWakerNoop_fields`, `localWakerWillWake_refl`, `rawWakerNew_fields`, `rawWakerVTable_fields`, `contextNew_fields`, `contextFromWaker_eq`, `contextBuilderNew_fields`, `builderWaker_fields`, `builderLocal_fields`, `builderExt_fields`, `builderBuild_fields`, `futureReady_value`, `futureReady_intoInner`, `futurePoll_ready`, `futurePoll_isReady`, `pollFnCall_apply`, `futureAsyncDrop_identity`.

### `transmutex.x` (`XDesign.Stdlib.CompatRust2.TransmuteX`)

**Source:** `stdlib/ext/compat-rust/transmutex.x`.

**Modelled definitions/functions:** Integer/byte conversions `bytesToIntAux`, `bytesToInteger`, `integerToBytes`, `integerToBool`, `boolToInteger`, `integerToChar`, `charToInteger`, `u8ToChar`, `charToU8`, `f16ToU16`; transmute family `transmuteCopyBits`, `transmuteIdentity`, `transmuteUnchecked`, `transmuteCopy`, `transmutePrefix`, `transmuteNeo`; dual numbers `DualI`, `dualNew`, `dualConst`, `dualVariable`, `dualAdd`, `dualSub`, `dualMul`, `autoDeriv`; workgroup `WorkgroupConfigX`, `workgroupSize`, `workgroupMem`, `dispatchPointer`; executable capability table `CapabilityM`, `capabilityTableM` (11 entries), `capabilityFindM`, `capabilitySupportedM`.

**Key laws:** Byte encoding length 8 and recursive bytes-to-integer nil/cons/rejection/acceptance iff with examples; bool/int round-trip, even/odd integer predicates and bool integer range; char/u8 range and mutual conversion laws; f16-to-u16 bound; char/u8 examples; transmute identity/copy families; dual constructor/add/sub fields, multiplication value and derivative product rules, constant derivative and variable/constant laws, auto-deriv variable/constant/identity; workgroup size rejection/acceptance iff/fields, memory equality, pointer equality and group-memory multiplication; capability list has length 11 and includes supported scalar/autodiff/GPU entries while `maybeuninit_as_bytes_mut` is unsupported, lookup finds exact entries and unknown names are unsupported.

**Unmodelled gaps and assumptions:** The source capability table is now executable
and modeled for `name`/`category`/`supported`/`helper`; free-form `note` text
from source entries is omitted from the Lean record. The deepening pass adds
table category/supported counts, find membership/name/none-iff, supported
dispatch and concrete entry laws; dual-number commutative-ring and
auto-derivativity laws (add/sub/mul/square/linear), and positive workgroup
pointer law. Generic `transmuteUnchecked`, pointer provenance, type-size/
alignment compatibility and UB are abstracted by identity/copy families; scalar
conversions model the source's integer ranges, not full Unicode scalar
semantics. Auto-differentiation covers simple first-order dual arithmetic, not
higher-order or generic differentiable programs; workgroup geometry assumes the
source's positive bounds/divisibility checks.

**Theorems (66):** `integerToBytes_length`, `bytesToIntAux_nil`, `bytesToIntAux_cons`, `bytesToInteger_reject`, `bytesToInteger_accept`, `bytesToInteger_some_iff`, `transmutex_bytes_examples`, `boolToInteger_roundtrip`, `integerToBool_even`, `integerToBool_odd`, `boolToInteger_range`, `integerToChar_lt`, `u8ToChar_lt`, `charToU8_lt`, `charToU8_u8ToChar`, `u8ToChar_charToU8`, `f16ToU16_lt`, `transmutex_char_examples`, `transmute_identity_family`, `transmute_copy_family`, `dualConst_der`, `dualVariable_der`, `dualNew_fields`, `dualAdd_fields`, `dualSub_fields`, `dualMul_value`, `dualMul_derivative`, `dualMul_const_derivative`, `dualMul_variable_const`, `autoDeriv_variable`, `autoDeriv_constant`, `autoDeriv_identity`, `workgroupSize_none_iff`, `workgroupSize_some`, `workgroupSize_fields`, `workgroupMem_eq`, `dispatchPointer_eq`, `dispatchPointer_eq_mem_mul_groups`, `workgroupSize_ptr_eq`, `transmutex_capability_table_length`, `transmutex_capability_supported_examples`, `transmutex_capability_find_example`, dualAdd_comm, dualAdd_assoc, dualAdd_zero_right, dualAdd_zero_left, dualMul_comm, dualMul_assoc, dualMul_one_left, dualMul_one_right, autoDeriv_add, autoDeriv_sub, autoDeriv_mul, autoDeriv_square, autoDeriv_linear, workgroupSize_ptr_pos, capabilityTableM_category_counts, capabilityTableM_supported_counts, capabilityTableM_supported_entries, capabilityFindM_some_mem, capabilityFindM_some_name, capabilityFindM_none_iff, capabilitySupportedM_of_findM_none, capabilitySupportedM_of_findM_some, capabilityFindM_maybeuninit_as_bytes_mut, capabilityFindM_autodiff.

### `typeinfox.x` (`XDesign.Stdlib.CompatRust2.TypeInfoX`)

**Source:** `stdlib/ext/compat-rust/typeinfox.x`.

**Modelled definitions/functions:** Type descriptors `TypeKindX`, `AbiX`, `GenericX` constructors; `typekindArray`, `typekindBool`, `typekindChar`, `typekindFnPtr`, `typekindInt`; ABI constants `abiExternC`, `abiExternRust`, `abiNamed`; generic constructors `genericConst`, `genericLifetime`, `genericType`; `FieldIdX` and `fieldIdNew`/getters; `FnPtrInfoX` and `fnPtrNew`/`fnPtrSplatted`; `TraitImplX` and `traitImplNew`/`traitImplVtable`; `TypeX` and `typeOf`, `typeName`, `typeKind`, `typeSize`.

**Key laws:** Constructor distinctness for type kinds and ABI forms; injectivity of named ABI and generic constants/lifetimes/types; distinctness between generic const/type and lifetime/type; field descriptor constructor/projection/eta/round-trip; function-pointer getter/eta; trait-implementation getter/eta; type descriptor fields/getter round-trip and eta.

**Unmodelled gaps and assumptions:** Type metadata is a synthetic descriptor model, not compiler type reflection or a type checker: generic substitution, trait resolution, ABI calling conventions, layout calculation, name interning and runtime dynamic type identity are not modelled. `typeOf`/constructors build descriptors with abstract payloads; vtable/function-pointer pointer values are abstract and no borrow/ownership checks are performed.

**Theorems (19):** `typekind_constructor_distinct`, `abi_extern_distinct`, `abi_named_inj`, `named_abi_constructor_distinct`, `generic_const_inj`, `generic_lifetime_inj`, `generic_type_inj`, `generic_const_ne_type`, `generic_lifetime_ne_type`, `fieldIdNew_fields`, `fieldId_eta`, `fieldId_getters_roundtrip`, `fnPtrNew_getter`, `fnPtr_eta`, `traitImplNew_getter`, `traitImpl_eta`, `typeOf_fields`, `type_getters_roundtrip`, `typeOf_eta`.

### `vecx.x` (`XDesign.Stdlib.CompatRust2.VecX`)

**Source:** `stdlib/ext/compat-rust/vecx.x`.

**Modelled definitions/functions:** `VecX` record (`items`, `capacity`) and `vecNew`, `vecWithCapacity`, `vecLen`, `vecCapacity`, `vecIsEmpty`, `vecInv`; growth `growTo`; operations `vecPush`, `vecPushWithin`, `vecPop`, `vecClear`, `listInsertAt`, `vecInsert`, `listRemoveAt`, `vecRemove`, `vecExtend`, `vecTruncate`, `vecResize`, `vecReserve`, `vecTryReserve`, `vecShrinkToFit`, `vecShrinkTo`, `vecSetLen`, `vecSplitOff`, `vecRetain`, `vecAppend`, `vecDrain`, `vecPopIf`, `vecExtractIf`.

**Key laws:** New/with-capacity fields and invariant; emptiness iff length zero; `growTo` preserves items, capacity ≥ needed and old, no-op when enough capacity, grows to at least 4, preserves invariant; push/pushWithin items/length/capacity/invariant and full rejection; insert length/capacity/out-of-range unchanged; clear fields/emptiness; remove/insert length and none cases; extend items/length/capacity; truncate length/capacity/invariant; resize length/capacity; reserve/try-reserve capacity/items/no-op and acceptance; shrink-to-fit fields and shrink-to bounds under invariant; set-len success/failure; split-off partition/tail capacity/items; retain length bound/capacity/invariant; append dst/src items/capacities/length; drain capacity; pop-if capacity; extract-if length/capacity.

**Unmodelled gaps and assumptions:** The model uses `List Nat`/`Nat` capacity with total functions, not a byte-level heap buffer or generic element type. Allocation failure is not modelled (`vecTryReserve` always returns `some` of the reserved state), and runtime capacity limits/overflow behavior are abstracted. Capacity invariants are exposed as hypotheses where needed (e.g. shrink-to); methods that allocate/grow copy source growth arithmetic rather than proving allocator or `Drop` semantics; slices/iterators/borrows into the Vec are outside the pure state model.

**Theorems (66):** `vecNew_fields`, `vecWithCapacity_fields`, `vecWithCapacity_inv`, `vecIsEmpty_iff_len_zero`, `vecLen_eq_capacity`, `growTo_items`, `growTo_capacity_ge_needed`, `growTo_capacity_ge_old`, `growTo_noop`, `growTo_capacity_four_if_grows`, `growTo_preserves_inv`, `vecPush_items`, `vecPush_length`, `vecPush_capacity_ge_len`, `vecPush_preserves_inv`, `vecPushWithin_some`, `vecPushWithin_none`, `vecPushWithin_none_iff_full`, `vecPushWithin_capacity_eq`, `vecInsert_length`, `vecInsert_capacity_ge_length`, `vecInsert_out_of_range`, `vecClear_fields`, `vecClear_isEmpty`, `listRemoveAt_length`, `vecRemove_length`, `vecRemove_none`, `vecPop_nil`, `vecPop_capacity`, `vecExtend_items`, `vecExtend_length`, `vecExtend_capacity_ge_len`, `vecTruncate_length_le`, `vecTruncate_capacity`, `vecTruncate_preserves_inv`, `vecResize_length`, `vecResize_capacity_ge_length`, `vecResize_capacity_ge_old`, `vecReserve_capacity_ge_target`, `vecReserve_capacity_ge_old`, `vecReserve_preserves_items`, `vecReserve_noop`, `vecTryReserve_some`, `vecTryReserve_capacity_ge_target`, `vecShrinkToFit_fields`, `vecShrinkTo_capacity_le_old`, `vecShrinkTo_capacity_ge_len`, `vecSetLen_some`, `vecSetLen_none`, `vecSetLen_some_length`, `vecSplitOff_partition`, `vecSplitOff_tail_capacity`, `vecSplitOff_tail_items`, `vecSplitOff_rest_items`, `vecRetain_length_le`, `vecRetain_capacity`, `vecRetain_preserves_inv`, `vecAppend_dst_items`, `vecAppend_src_items`, `vecAppend_src_capacity`, `vecAppend_dst_capacity_ge_len`, `vecAppend_dst_length`, `vecDrain_capacity`, `vecPopIf_capacity`, `vecExtractIf_length_le`, `vecExtractIf_capacity`.

### `traitsx.x` (no executable namespace; rationale)

**Source:** `stdlib/ext/compat-rust/traitsx.x` (526 lines).

**Inventory:** 147 `interface` declarations (arithmetic/bitwise/assignment operators, async/fn/deref/drop traits, iterator/collection traits, conversion traits, I/O/socket traits, allocator traits, marker traits, phantom/variance markers, and standard-library trait contracts). The file contains only structural signatures and marker interfaces; there are no function bodies, records with mutable state, constants or branches to model as pure contracts.

**Rationale for no separate namespace:** modelling each declaration as a Lean structure/inductive would duplicate its signature without adding a source-derived theorem, and the concrete implementations/helpers belong to the owning modules (`opsx.x`, `rangex.x`, `sync3x.x`, `ioux.x`, `coll2x.x`, `str2x.x`, etc.), which are covered by this file or the existing ledgers. The Lean file therefore ends with an explanatory comment for this module rather than artificial axioms or interface stubs. No `traitsx.x` executable contract is omitted.

## Deepening follow-up (2026-12-21)

This follow-up modified only `formal/XDesign/StdlibCompatRust2.lean` and this
ledger among the Rust2 deliverables (no `stdlib/`, test, other formal file,
`formal/XDesign.lean`, compiler, or git history changes). The file grew from
1,143 to **1,249 theorems** (+106), with 564 definitions, 49 structures and 11
inductives (8,600 lines); the required `lake env lean
XDesign/StdlibCompatRust2.lean` check exits 0 with no
`sorry`/`admit`/`native_decide`/custom axioms.

Added coverage:

- `F16X` (+32, 61 -> 93): `f16Copysign` bit model and laws (magnitude, signature,
  sign-neg iff, neg-a/neg-b commutation, self identity, classification
  preservation, examples), and IEEE-754 category `f16FpCategory` (NaN=0, inf=1,
  zero=2, subnormal=3, normal=4) with branch equalities, exhaustive iff
  characterizations, range bound, negation/copysign invariance and examples;
  decidable instances for the classification predicates are transparent core
  instances.
- `Coll2X` (+28, 51 -> 79): max-heap child selection (`heapLeft`, `heapRight`,
  `heapChild`, bounds and right/left ordering laws), fueled sift-down
  (`heapSiftLoop`, `heapSiftDown`) with length/membership and step/no-left/stop
  laws, `heapPeekMutPop` (top/head, length, head/tail membership, singleton and
  concrete pop examples), and refresh swap-down (`heapRefreshLoop`,
  `heapPeekMutRefresh`) with length/membership and examples.
- `Mem3X` (+12, 49 -> 61): `DiscriminantChoiceM` exhaustiveness, discriminant
  constructor injectivity/extensionality/value decomposition, exact zero/one
  classifications, Option/Result/other collisions, and `forgetUnsized`
  iteration/composition/after-drop/dropguard delegation laws.
- `TransmuteX` (+24, 42 -> 66): dual-number commutative ring and `autoDeriv`
  linearity/product/square examples, workgroup positive pointer, capability
  table category/supported counts (6 scalar, 2 maybeuninit, 1 intrinsic,
  2 gpu; 10 supported, 1 unsupported), exhaustive supported flags, find
  membership/name/none iff, supported dispatch and concrete capability entries.
- `Int128X` (+10, 109 -> 119): `checkedNeg`/`checkedAbs` none/some
  characterizations and abs128 relation, plus saturating-of-checked and
  unsigned none saturation laws for add/sub/mul.

Updated module gaps record remaining unformalized areas (general max-heap
ordering preservation and deque effects in `Coll2X`, reflection stubs and
`variant_count` in `Mem3X`, f16 arithmetic/rounding edge cases in `F16X`, full
int128 parsing/formatting bits and wrappers in `Int128X`, generic transmute/UB
and free-form capability notes in `TransmuteX`).

## Explicit unmodelled gaps (summary)

- Runtime/FFI effects: allocation, OS/filesystem/network sockets, process/environment syscalls, pointers/provenance, borrow checking, destructors/drop order and thread atomics are represented only by pure state transitions or acceptance predicates.
- Async/task execution: polling, wake scheduling, vtables and pinning are abstract records; no executor runs.
- Generic type parameters and machine word widths: many helpers are specialized to `Nat`/`Int`/lists; source limb layouts, floating-point hardware behavior and full 128-bit IEEE/double-double semantics are not represented.
- Exact parser fronts: `netaddr.x` models octet/segment/bits helpers after tokenization, not full textual IPv4/IPv6 parsers; `os3x.x`/`plat3x.x` model metadata and predicates, not syscalls.
- Compiler/MIR and reflection: `mirx.x`, `mem3x.x` and `typeinfox.x` model builders/descriptors, concrete core Option/Result discriminant shapes, and source stubs, not rustc validation, arbitrary generic reflection or type checking.
- `traitsx.x` is interface-only and covered by the rationale above.
- Source defects fixed in the follow-up are modelled above; remaining gaps are recorded per module and in the remaining-gaps list (notably mem3x `variant_count` stub and arbitrary-choice fallback, general coll2x max-heap ordering preservation beyond the modeled pop/refresh lengths/membership, transmutex free-form capability notes not modeled, f16 arithmetic/rounding edge cases, and full f128 double-double arithmetic).

## Verification checklist

- `formal/XDesign/StdlibCompatRust2.lean` compiles with the exact required command (exit 0; `import Init` only; no Mathlib).
- 1,442 theorem declarations; no `sorry`/`admit`/custom axioms/`native_decide` in executable code.
- Prior full `#print axioms` sweep of 1,133 theorems: only `propext`, `Classical.choice`, `Quot.sound`; 464 axiom-free. The 3 residual capability-table theorems, 7 wave-4 mem3x theorems, and 106 deepening additions are ordinary kernel proofs; file recompiles exit 0 (full axiom distribution not recomputed for the additions).
- Focused source-fix regression tests `test/stdlib/compat_rust2_fixes_test.x`, `test/stdlib/residual_fixes_test.x`, and `test/stdlib/stub_cleanup2_test.x` pass with `compiler/_build/default/bin/x.exe run <test>`, as do the targeted existing tests (`f16x_test.x`, `f128x_test.x`, `int128_test.x`, `collx_test.x`, `rc_test.x`, `rcover_test.x`, `transmutex_test.x`, `own_rust_semantics_test.x`, `opsx_round3_test.x`, `x86half_test.x`).
- Authorized source changes: `stdlib/ext/compat-rust/{f16x,f128x,int128x,coll2x,os3x,mem3x,rc2x,transmutex}.x` (transmutex capability table made executable in the residual pass; wave-4 mem3x dynamic Option/Result discriminant and forget delegation) plus tests `test/stdlib/compat_rust2_fixes_test.x`, `test/stdlib/residual_fixes_test.x`, and `test/stdlib/stub_cleanup2_test.x`. No existing formal file or compiler runtime edited; temporary files removed.


## Deepening follow-up (2026-12-23)

This pass modified only `formal/XDesign/StdlibCompatRust2.lean` and this ledger
among the Rust2 deliverables (no `stdlib/`, test, other formal file,
`formal/XDesign.lean`, compiler, or git history changes). The file grew from
1,261 to **1,442 theorems** (+181: 125 in the indexed module namespaces plus 56
in seven new augmentation namespaces); definition count rose from 569 to 594
(+25), structures from 50 to 51 (+1), inductives from 11 to 13 (+2); line count
9,848. The
required `lake env lean XDesign/StdlibCompatRust2.lean` check exits 0 with no
`sorry`/`admit`/`native_decide`/custom axioms. Existing module counts in the
index above were not changed; the additions below are appended before the final
`end XDesign.Stdlib.CompatRust2`.

Added coverage (numeric totals show prior count -> new count):

- `Coll2X` (+16, 79 -> 95): `MaxHeap` invariant and root-max proofs
  (`maxHeap_nil`, `maxHeap_singleton`, `maxHeap_root_ge`,
  `maxHeap_root_ge_mem`, `maxHeap_map_monotone` for pointwise-monotone maps),
  `heapPeekMutPop_max_root`, `heapPeekMutPop_top_eq`,
  `heapPeekMutPop_when_nonempty`, `heapPeekMutPop_count_after_one_length`,
  heap-sort extraction model `heapSortLoop` with `heapSortLoop_length`,
  `heapSortLoop_mem`, `heapSortLoop_length_le`, and refresh/length helpers
  (`heapPeekMutRefresh_len`, `heapPeekMutRefresh_sorted_head`,
  `heapSiftDown_length_eq`).
- `F16X` (+18, 93 -> 111): round-to-nearest-even accumulator `f16RoundEven11`
  (`f16RoundEven11_range`, `_half_even`, `_half_odd`, `_half_sticky`,
  `_above_half`), sign/abs magnitude laws (`f16Abs_eq_mag`,
  `f16Abs_lt_32768_eq`, `f16Neg_lt_65536_eq`, `f16Neg_of_lt_32768`/`_of_ge_32768`,
  `f16Mag_neg_eq'`, `f16Exp_neg_eq'`, `f16Frac_neg_eq'`), copysign magnitude
  branches (`f16Copysign_eq_mag_pos_b`, `_eq_neg_add`), and total-order key
  `f16TotalCmpKey` with bound/zero/negative-zero laws.
- `F128Z`/`F128X` (+7, 49 -> 56): `f128Neg_involutive'`, `f128Neg_hi'`/`_lo'`,
  `f128Cmp_gt_iff`, `f128Cmp_total`, `f128Cmp_refl_zero`,
  `f128Cmp_eq_zero_fields`.
- `Int128X` (+28, 119 -> 147): modular value normalization (`mod128_of_lt`,
  `mod128_zero`/`one`, `add128_eq_mod`, `neg128_eq_mod`, `mul128_eq_mod`,
  `add128_mod_left`/`mul128_mod_left`, `add128_mod`/`sub128_mod`), shift and
  sign-bit laws, comparator laws (`cmpUnsigned_refl`/`antisym`,
  `cmpSigned_refl`), `abs128` bounds/neg/nonneg, zero-divisor and checked
  division wrappers, and checked add/sub `some` specs (`checkedAdd_some_spec`,
  `checkedSub_some_spec`).
- `TransmuteX` (+10, 66 -> 76): capability-table well-formedness (`all` name/
  category/helper nonempty predicates and per-entry consequences),
  unique-name `Nodup` check, exact supported-lookup characterization
  `capabilitySupportedM_iff_exists_supported`, absent-name false law, and
  supported dispatch from `find`.
- `RC` (+13, 47 -> 60): count state laws (`rcNew_strong_eq_one`,
  `rcClone_increments_strong`, `rcClone_drop_restore_strong`,
  `rcClone_downgrade_upgrade_isSome`, `rcMakeMut_unique_preserves`,
  `rcSwap_fields`, `rcSwap_twice_values`, `rcDrop_le_strong`,
  `rcUpgrade_strong_eq`, `rcWeakExpired_iff_zero_or_neg`, `rcSet_old`/
  `rcReplace_old`, `boxedIntoInner_id`).
- `RC2X` (+11, 36 -> 47): `incrementStrong_count_eq`,
  `decrementStrong_zero_strong`/`weak_preserved`, `resetCounts_idemp`,
  `boxNewSlice_mem`, `boxWrite_returns_old`, `boxMap_const`,
  `uniqueArcNew_inner`/`Downgrade_inner`, `boxedIterNew_items`/`index_zero`.
- `CellX` (+9, 63 -> 72): `cellSet_replaces`, `cellGet_new_of_some`,
  `cellTake_new_correct`, `refMutDrop_borrowMut_cancel`,
  `refUndoLeak_ge_self`, `onceTake_roundtrip`, `onceGetOrInit_twice`,
  `pinNew_state`, `lazyForce_id_some`.
- `AsyncX` (+5, 17 -> 22): `fromIter_zero_items`, `intoAsyncIter_id`,
  `sizeHint_fst_eq_snd`, `pollNext_none_at_end'`,
  `pollNext_sizeHint_zero_at_end`.
- `TaskX` (+8, 38 -> 46): `pollMap_comp`/`pollMap_pending'`,
  `pollJoin_comm`/`assoc`/`ready_values` (commutative monoid structure on
  ready polling), `builderBuild_waker`, `contextNew_ext_zero`,
  `futurePoll_pending_fn`.
- New augmentation namespaces (not counted in the 22-module index):
  - `OpsAux` (+11): coroutine state `CoState`/`coYielded`/`coComplete` with
    value/injectivity/disjointness laws, one-sided bound code injectivity and
    range, `opsIntersectL`/`opsIntoBoundsL` identities.
  - `NumbersAux` (+14): fp-category code range and branch equalities,
    `swap16` range/small/high/examples, saturating non-zero conversion laws,
    integer-error code bounds.
  - `RangeAux` (+6): inclusive range iterator `rangeNextL` done/empty/step/
    advance/value/final-done transition laws.
  - `StrAux` (+6): prefix/suffix helpers, containment search model
    (`containsSubL` nil/self), UTF-16 surrogate-pair value bounds.
  - `SliceAux` (+7): uninitialized slot length/membership, assume-init all-some
    composition, disjoint index check nil/negative/duplicate rejection.
  - `ByteStrAux` (+6): escape length lower bound and tab/LF/CR examples, ASCII
    boundary predicate zero/bounds.
  - `CStrAux` (+6): recursive content-end scan `contentEndL` with length bound,
    nil/leading-zero/later-nonzero/nonzero-append laws.

Remaining gaps after this pass: general heap-order preservation across
`heapSiftDown`/`heapRefreshLoop` (length/membership and root-max were proved;
full preservation of `MaxHeap` after sift-down is still open), full IEEE f16
arithmetic/transcendental rounding bit-exactness, full Int128
parses/formats/rotate/ilog/isqrt bit-level laws, f128 double-double arithmetic
and special values, arbitrary transmute provenance/aliasing and note-string
semantics, raw-pointer/allocator/threading effects in `rc`/`rc2x`/`cellx`,
executor wake semantics in `asyncx`/`taskx`, and full UTF-8/UTF-16 codec and
string/slice algorithms beyond the pure helper models added here. All new
proofs are ordinary kernel proofs (`simp`/`omega`/`decide`/structural
induction) under `import Init`.
