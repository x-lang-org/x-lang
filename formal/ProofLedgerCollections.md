# Proof Ledger: Collections and Algorithms (Lean 4)

This ledger covers `formal/XDesign/StdlibCollections.lean` (namespace
`XDesign.Stdlib.Collections`). The development uses only Lean 4 core (no
Mathlib, no `sorry`/`admit`, no custom axioms) and builds with Lean 4.37.1.

Build command:

```text
cd formal
PATH=<lean-4.37.1>/bin:$PATH lake build XDesign.StdlibCollections
```

Result (final run): `Build completed successfully (4 jobs).`

## Files

- `formal/XDesign/StdlibCollections.lean` — definitions, models, and proofs.
- `formal/ProofLedgerCollections.md` — this coverage/assumption ledger.

`formal/XDesign.lean` and existing formal files were not modified.

## Coverage by source module

### `stdlib/core/data/collections.x`

Models and proved invariants (in `SetModel`, `DequeModel`, `BitSetModel`,
`SortedContainers`, `PriorityQueue`):

- **Set**: `SetFn α = α -> Bool` plus representation invariant
  `SetRep ks f` (membership agreement and `Nodup ks`). Proved apply laws for
  `addKeys`/`setFromList`, `setAdd`/`setRemove` (membership, changed flag,
  idempotence, remove-after-add/remove), clone/extend/select/intersection/
  difference/retain against `SetRep`, subset/disjoint checks, and Boolean set
  algebra laws (`setUnion`/`setIntersection`/`setDifference`/`setSymDiff`:
  membership iff, commutativity, associativity, idempotence, absorption,
  difference disjointness, empty representation).
- **Deque**: push front/back (membership, length), pop front/back
  (decomposition, length, permutation, nil cases), peek/contains, index-guarded
  insert/remove (length, membership, permutation/decomposition), `swapAt`
  (`getElem?` characterisation, involutive, membership iff), rotate
  left/right (length, permutation, membership, zero/full-cycle), clamped
  `split_off` (join, lengths, membership), truncate, extend, and retain
  (membership, length bound).
- **PriorityQueue**: min-heap model with `IsHeap lt` (parent/child order
  `lt child parent = false`). Proved `heap_top_le_getElem` and
  `heap_top_le_mem` (root is a global minimum along the parent chain).
  Modelled push as swap-based sift-up (`siftUpGo`/`pqPush`) and pop as
  last-to-root sift-down (`siftDownGo`/`pqPop`) using the same parent/child
  traversal as the X loops; proved sift length/membership preservation,
  `pqPush` length/membership, pop first-component/length/membership subset,
  and `pqPop_returns_heap_min` (heap top returned by pop is <= all elements).
  Note: these are functional list models of the in-place loops; full
  parent/child heap preservation for push/pop and `heapx_init`/`fix`/`remove`
  are not proved (see Gaps).
- **BitSet**: allocated bit list `Flags`; padding, `set`/`test`, `clear`,
  `toggle`, `count`, and highest-set-bit (`bsLength`) specifications:
  test after set/clear/toggle (same and distinct indices), length growth,
  count bounded by list length, zero-count iff no true bits, count under
  padding, `lastTrueFrom` bounds/no-true-above, and `bsLength` bounds and
  characterisation (`bsTest_true_lt_bsLength`,
  `bsTest_false_of_ge_bsLength`, zero iff no true bits, top bound).
- **SortedMap**: entry lists sorted by key order (`SortedEntries`), insertion
  (`sortedMapSetList`) sortedness, key membership, lookup after set
  (self/other key), case analysis of insertion results.
- **SortedSet**: sorted key lists (`SortedKeys`), sorted insertion
  (`sortedSetAddList`) sortedness/membership/changed flag (changed iff
  absent), index scan `sortedSetIndexOfList` specification (not found or
  exact prefix-before-key decomposition), `sortedKeys_head_lt_all`.

### `stdlib/ext/compat-rust/collx.x`

- Generic `firstWhere` and its full specification: either absent and all
  predicates false, or a witness decomposition with the first true element and
  all preceding predicates false.
- `sortedMapLowerBound`, `sortedMapUpperBound` specifications (first entry
  satisfying `>= key` / `> key`, or absent and all false), and
  `sortedMapKeysInRange_mem_iff`.
- Gaps: `split_off`, `from_entries`, `try_insert`, `append`, sorted-set
  bounds/get_or_insert/append wrappers and `map_from_entries` are not
  modelled individually.

### `stdlib/core/data/maps.x`

- Map representation `MapFn`, `MapRep` (key set membership and `Nodup`).
- `mapSet` get-self/get-other/idempotence; `mapRemove` removed result,
  get-self/get-other, remove-after-set, idempotence of the residual map;
  `mapMerge` get laws; `mapOrInsert` present/absent laws; `mapEqualKeys`
  equivalence to pointwise equality on a `MapRep` key set.
- Gaps: no proof of hash-map bucket/load-factor behavior (model is
  functional map); `maps.from_entries`/bulk helpers not separately proved.

### `stdlib/core/data/lists.x`

- `listContains` membership iff; `listIndexOf` specification (none and
  absent, or exact prefix decomposition and index); `listStartsWith` iff
  prefix witness `items = prefix ++ suf`; `listEndsWith` iff suffix witness
  `items = pre ++ suffix`; `listDeleteRange` length bound; `listSwapRemove`
  out-of-range result and length when in range.
- Generic list helper library: `listInsertAt` decomposition/length/perm/mem,
  `listRemoveAt` none/spec/length/permutation.
- Gaps: many remaining `lists.x` operations (sort/partition/join/dedup etc.)
  not individually modelled.

### `stdlib/core/algorithms/sortx.x`

- `StrictTotalOrder` structure (irreflexive, transitive, total) and `leOf`
  derived non-strict order with reflexivity, transitivity, monotonicity;
  order flip for argmax.
- `argMinGo`/`argMinVal`/`argMin`: scanned index is in range, lookup matches
  list value, value is minimal (and `argMax` maximal) under a
  `StrictTotalOrder`; bound and index witnesses.
- First/last match scans (`firstMatchFrom_spec`, `lastMatchFrom_spec`) with
  prefix/suffix decomposition; `equiv`
  commutativity; `equalRangeList` specification characterising equal-range
  boundary scan (`eqRangeGo_eq` and `equalRangeList_spec`).
- Gaps: full array-indexed implementations of sort adapters and all
  comparator variants are represented only through these scan models; no
  proof of stability or generic sort driver beyond the scanned operations.

### `stdlib/core/algorithms/heapx.x`

Covered through `PriorityQueue`/`siftUpGo`/`siftDownGo` above: sift
traversal length/membership preservation, heap root-min theorem, push/pop
membership/length, pop-min property. Gaps: interface callbacks
(`Len`/`Less`/`Swap`/`Push`/`Pop`) are modelled by pure list operations;
`heapx_up`/`heapx_down` heap-preservation invariant, `heapx_init`, `fix`,
`remove` and the generic callback interface are not fully simulated.

### `stdlib/core/algorithms/suffixarray.x`

- Byte sequences modelled as `List Nat`; `lexCompare` with nil/cons equations,
  reflexivity, antisymmetry (if `0 < cmp xs ys` then `cmp ys xs <= 0`), and
  transitivity of `<=`.
- Index-loop `compareSuffixGo` (mirroring `suffixarray_compare_suffix` with
  bounds `a,b` and scanning both suffixes) proved equal to `lexCompare` of
  `data.drop a` and `data.drop b` for sufficient fuel
  (`compareSuffixGo_eq_lex`, `compareSuffix_eq_lex`).
- The `total <= 64` insertion-sort branch of `suffixarray_new` is modelled by
  `suffixInsertionSort` (`insertIdx` + `insertionSortFrom` over
  `List.range data.length`). Proved: insertion permutation, insertion length,
  insertion sortedness, insertion-sort permutation of `List.range`,
  insertion-sort length, and `SortedCmp` recursive adjacent sortedness.
  Also `sortedCmp_adjacent`, `sortedCmp_pairwise` (transitivity lifts
  adjacent sortedness to all index pairs), and sortedness of the full
  insertion sort.
- Binary search part of `suffixarray_lookup`: `lowerBoundGo` and
  `lowerBoundGo_spec` prove the lower-bound split for any monotone predicate
  (left side false, right side true, bounds `lo <= r <= hi`), including
  `lowerBoundGo_succ_eq` and zero-fuel base.
- Gaps: the `total > 64` merge-sort branch is not modelled/proved; the
  pattern comparator `suffixarray_compare_pattern` and monotonicity of the
  lookup predicate along sorted suffixes are not proved, so lookup's
  scan-and-collect and `n` limit are left as a gap; `find_all_index`,
  binary `write`/`read` serialization, and byte masking/runtime failures are
  not modelled.

### `stdlib/ext/compat-rust/coll2x.x`

- `coll2xSwapRemoveBack` (`listSwapRemove`): removed element, length on valid
  range, membership subset, out-of-range result.
- `coll2xSwapRemoveFront`: modelled as `rotateRight 1 (eraseIdx index)`
  matching the shift-and-pop loop; removed element, length, membership subset,
  out-of-range result.
- `coll2xRetainBack`: `List.filter` model with membership and length bound
  (double-reversal order preservation noted in source).
- `coll2xExtractIf`: extracted/kept membership characterisations and
  disjointness.
- `coll2xSplice`: valid-range model with new-list membership decomposition and
  removed-subset membership; out-of-range/int guard loop not modelled.
- `coll2xDequeIterNext`: `(none, [])` / `(some x, xs)` equations, length
  bound and membership subset.
- `coll2xHeapPeekMutRefresh`: modelled as max-heap `siftDownGo (flipLess lt)`;
  length and membership preservation proved.
- Gaps: `retain_back` reverse-scan equivalence to filter is not proved
  operation-by-operation; `deque_extend_from_within`, `range`, `deque_iter-
  next` mutation equivalence beyond list-tail model, allocator/capacity/map/
  set helpers, and heap `peekmut_pop` are not modelled.

### `stdlib/ext/compat-rust/iterators.x`

- `Iter` state (items, index, end) and `iterRemaining`; `iterFromList`.
- `iterNext` steps: nil first result, cons first result `some x`, and
  remaining after consuming cons is `xs`.
- `iterTake`/`iterSkip`: remaining sequence laws on `fromList`
  (`l.take count`, `l.drop count`) with clamped availability.
- `iterChain`: remaining sequence of chained list iterators is
  `l ++ m`.
- Gaps: negative-count panic behavior (counts are `Nat`); integer index/end
  invariants for arbitrary states; `enumerate`, `zip`, `filter`, `map`,
  `fold`, `any`, `all`, `find`, `position`, `last`, `nth`, and the range
  iterator `collect_range` are not proved.

### `stdlib/ext/compat-rust/rangex.x`

- `Range` contains/is_empty/subset Bool characterisations and
  `rangeContains_of_subset` (subset preserves contains); inclusive
  contains/is_empty characterisations.
- `RangeIter`: done short-circuit, exclusive first-step and advance,
  inclusive-at-stop returns `some stop` and marks done, positive remainder
  formula for exclusive unfinished ranges.
- `StepRange` (`iterators_from_range`/`take_range`/`next_range` model):
  exhausted-when-limited-zero, after `take 0` next is none, first-value and
  advance law, limited-remaining decrement, `take_range` limited flag.
- Gaps: RangeFrom/RangeTo/RangeToInclusive/RangeFull wrappers; range
  `remainder` for inclusive done cases; full collected sequence for stepping
  ranges and `collect_range`; runtime failure on zero step and overflow;
  `StepRange` uses unbounded `Int` rather than fixed-width integer wrap.

### Sources not formally covered

- `stdlib/core/data/ring.x` (deque/ring index arithmetic beyond derived deque
  laws), `stdlib/core/data/hash2x.x`, `hashx.x`, `maphash.x`,
  `stdlib/core/algorithms/simdx.x`, and `stdlib/ext/compat-go/list.x`
  (intrusive linked list) are not modelled in this file.

## Key theorem index (representative)

| Area | Theorems |
| --- | --- |
| Set | `setAdd_mem_iff`, `setRemove_mem_iff`, `setUnion_comm`, `setUnion_assoc`, `setIntersection_comm`, `setDifference_disjoint`, `setRep_empty` |
| Deque | `dequePopBack_spec`, `dequePopBack_perm`, `dequeInsert_perm`, `dequeRemove_spec`, `dequeSwapAt_getElem?`, `dequeSwapAt_involutive`, `rotateLeft_perm`, `dequeSplitOff_mem_iff` |
| BitSet | `bsSet_test_iff`, `bsClear_test_ne`, `bsToggle_test_self`, `bsCount_eq_zero_iff`, `bsLength_le_length`, `bsTest_true_lt_bsLength`, `bsLength_eq_zero_iff` |
| Sortx | `argMin_minimal`, `argMax_maximal`, `argMin_val_lookup` (`argMinVal_lookup`), `firstMatchFrom_spec`, `lastMatchFrom_spec`, `equalRangeList_spec` |
| Sorted containers | `sortedMapSetList_sorted`, `sortedMapSetList_keys_mem`, `sortedMapGetList_set_self`, `sortedSetAddList_sorted`, `sortedSetAddList_changed`, `sortedSetIndexOfList_spec` |
| Maps/Lists | `mapSet_idempotent`, `mapRemove_get_ne`, `mapOrInsert_absent`, `mapEqualKeys_eq_true`, `listIndexOf_spec`, `listStartsWith_iff`, `listEndsWith_iff`, `listSwapRemove_length` |
| Heap/PQ | `IsHeap`, `heap_top_le_getElem`, `heap_top_le_mem`, `siftUpGo_length`, `siftDownGo_mem`, `pqPush_mem`, `pqPop_returns_heap_min` |
| Suffix array | `compareSuffixGo_eq_lex`, `lexCompare_le_trans`, `insertIdx_sorted`, `suffixInsertionSort_sorted`, `sortedCmp_pairwise`, `lowerBoundGo_spec` |
| Coll2x | `coll2xSwapRemoveBack_length_of_valid`, `coll2xSwapRemoveFront_mem_subset`, `coll2xRetainBack_length_le`, `coll2xExtractIf_disjoint`, `coll2xSplice_fst_mem`, `coll2xHeapPeekMutRefresh_mem` |
| Iterators/Range | `iterTake_fromList_remaining`, `iterSkip_fromList_remaining`, `iterChain_fromList_remaining`, `rangeContains_of_subset`, `rangeIterNext_exclusive_first`, `stepRangeNext_returns_first` |

## Axiom audit

Checked with `#print axioms` (via a temporary file outside the repository,
removed afterwards) on 24 representative theorems across all sections. No
`sorryAx` or custom axioms occur. Reported dependencies are only Lean's
standard logical axioms, as subsets of:

- `propext`
- `Classical.choice`
- `Quot.sound`

Example outputs:

```text
'setUnion_comm' depends on axioms: [Quot.sound]
'sortedMapSetList_sorted' does not depend on any axioms
'dequeInsert_perm' depends on axioms: [propext, Classical.choice, Quot.sound]
'suffixInsertionSort_sorted' depends on axioms: [propext, Classical.choice, Quot.sound]
'lowerBoundGo_spec' depends on axioms: [propext, Classical.choice, Quot.sound]
```

## Assumptions and modelling limitations

1. X arrays/deques are represented as pure `List`s with functional update
   helpers (`set`, `take`, `drop`, `swapAt`); allocation, capacity limits,
   integer overflow, and `_runtime_fail` paths are not modelled unless stated.
2. Ordering results use an abstract `StrictTotalOrder lt : α → α → Bool`.
   The X numeric `<` is one intended instantiation, but no concrete
   arithmetic order instance is needed for the laws.
3. `suffixarray` bytes are modelled as unbounded `Nat` values in `List Nat`;
   masking with `& 255` and native byte-buffer read/write side effects are not
   represented.
4. `coll2x` swap-remove-front and retain-back are specified by equivalent
   list transformations; the imperative loop bodies are documented in
   comments and futures, not step-simulated with mutable state.
5. Negative integer guards in `collections.x` are modelled with `Int` checks
   where needed (`dequeInsert`, `dequeRemove`, `splitOff`, etc.); counts in
   `iterators.x` are modelled as `Nat` after assuming nonnegative inputs,
   so the runtime failure branches for negative counts are omitted.
6. Full heap property preservation by sift-up/sift-down, suffix-array merge
   sort for lengths > 64, and lookup/find-all index results are the main
   intentionally open proof obligations.

