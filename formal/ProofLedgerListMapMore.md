# Proof Ledger: StdlibListMapMore

**File:** `formal/XDesign/StdlibListMapMore.lean`
**Namespace:** `XDesign.Stdlib.ListMapMore`
**Toolchain:** Lean 4.37.1 (core/Init plus the existing `XDesign.StdlibCollections`
module; no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibListMapMore.lean
```
**Check result:** exit 0, no errors, no warnings. `grep -c theorem
XDesign/StdlibListMapMore.lean` reports 49. No unproven placeholders, custom
logical assumptions, `native_decide`, `split_ifs`, or `List.set` occur.
Conditionals are handled with `by_cases` plus `rw [ite_eq_left]` /
`rw [ite_eq_right]`; arithmetic bounds use `omega`.
**Checks:** 49 `theorem` declarations (25-50 range). `#print axioms` on five
representative theorems reports only subsets of `[propext, Classical.choice,
Quot.sound]` (exact outputs below).

## Source under proof

- `stdlib/core/data/lists.x` (module `lists`, 954 lines). Modeled helpers:
  `lists_is_empty` (10-12), `lists_reversed` (60-68) and the equivalent
  in-place loop `lists_reverse_in_place` (70-80), `lists_repeat` (97-108),
  `lists_zip` (110-119), `lists_flatten` (128-141), `lists_unique`
  (143-153), `lists_compact` (449-459) and the same adjacent-removal loop
  `lists_dedup` (326-341), `lists_equal` (406-418), `lists_get` (185-190),
  `lists_get_or` (192-197), `lists_strip_prefix` (908-921),
  `lists_strip_suffix` (923-935).
- `stdlib/core/data/maps.x` (module `maps`, 246 lines). Modeled helpers:
  `maps_contains_key` (21-23), `maps_get` (25-30), `maps_set` (39-41, key-set
  preservation on top of the existing `mapSet`), `maps_keys`/`maps_values`/
  `maps_entries` (66-83 snapshot contracts), `maps_from_entries` (124-132),
  `maps_retain` (178-188), `maps_delete_if` (190-200), `maps_filter`
  (202-214), `maps_map_values` (216-226), and the `maps_insert` (162-168)
  fold loop via `foldlSet`.
- `formal/XDesign/StdlibCollections.lean` supplies the reused `MapFn`,
  `MapRep`, `mapSet`, `mapSet_get_self`, `mapSet_get_ne`,
  `listStartsWith`, `listEndsWith`, `listStartsWith_iff`, and
  `listEndsWith_iff`. Existing theorems are not re-proved; this file targets
  helpers and contracts absent from `ProofLedgerCollections.md`.

## Model conventions and assumptions

- **Lists** are pure `List α` values. Mutating loops (`lists_reversed`,
  `lists_compact`, etc.) are modelled by the list transformation the loop
  computes; allocation, capacity, and aliasing are not modelled.
- `listReversed` is `List.reverse` (the reverse push loop reads indices from
  the end). `listRepeat` is `List.replicate`. `listZip` is a custom recursion
  mirroring the `i < min a.length b.length` loop, with exact `getElem?`
  characterisation. `listFlatten` is the nested row loop as a recursion.
- `listUnique` uses an accumulator `listUniqueAux acc`, appending new elements
  to the end of `acc`, so first-occurrence order is preserved exactly as in
  `lists_unique`. `listUniqueAux_nodup_eq` additionally characterises the
  helper when `acc` is Nodup and disjoint from a Nodup input.
- `listCompact` uses `listCompactGo last acc`, tracking the last kept element
  in `Option α`; its membership proof carries the invariant
  `last = some y -> y ∈ acc`. The in-place `lists_dedup` loop has the same
  adjacent-removal contract.
- `listGet` / `listGetOr` take an `Int` index and guard
  `index < 0 ∨ index >= length`, then use `index.toNat`; `listGetOr` returns
  the fallback when the lookup is `none`. Negative counts and runtime failure
  branches are represented by guards/fallback, not by process abort.
- `listStripPrefix` / `listStripSuffix` are `Option`-valued and reuse the
  existing prefix/suffix predicates; a `some rest` result is exactly the
  decomposition witness `items = prefix ++ rest` / `items = pre ++ suffix`.
- **Maps** are `MapFn K V := K → Option V` with the existing
  `MapRep ks m` representation (key-snapshot membership agreement and
  `Nodup ks`). Snapshot order is the supplied key-snapshot order; the hash
  map's internal iteration order is intentionally unspecified.
- `mapValuesOf` / `mapEntriesOf` iterate the key snapshot and emit a value or
  `(key, value)` entry for every present key, skipping `none` bindings.
  Under `MapRep`, every snapshot key is present, giving exact length and
  projection contracts.
- `mapContainsKey` and `mapGetOption` read `m k` directly. `mapSet_MapRep`
  shows a put updates the key list to `ks` if the key existed or to
  `k :: ks` otherwise. `mapFilter`, `mapRetain`, `mapDeleteIf`, and
  `mapMapValues` are functional closures guarded by `x ∈ ks`, matching the
  source's snapshot-key loops; `mapRetain` is literally `mapFilter`, and
  `mapDeleteIf` filters on the negated predicate.
- `foldlSet` is a left fold of `mapSet` over entry pairs. `mapFromEntries`
  starts from the empty map; `maps_insert` is modeled by `foldlSet` with an
  arbitrary initial map (its contract is the pair of `foldlSet_*` theorems).
  Later duplicate keys overwrite earlier ones; keys absent from the entry list
  leave the initial binding untouched.
- Concrete examples use `Nat`/`Int` values and kernel `decide`/`rfl` only.

## Theorem list (49)

**List emptiness (1):** `listIsEmpty_eq_true_iff`.

**List reverse (3):** `listReversed_length`, `listReversed_mem_iff`,
`listReversed_involutive`.

**List repeat (2):** `listRepeat_length`, `listRepeat_mem_iff`.

**List zip (4):** `listZip_length`, `listZip_getElem?_eq`,
`listZip_getElem?_some_iff`, `listZip_mem_subset`.

**List flatten (2):** `listFlatten_mem_iff`, `listFlatten_length`.

**List unique (6):** `listUniqueAux_mem`, `listUnique_mem_iff`,
`listUniqueAux_nodup`, `listUnique_nodup`, `listUniqueAux_nodup_eq`,
`listUnique_idempotent`.

**List equality (1):** `listEqual_eq_true_iff`.

**List checked get / get_or (4):** `listGet_some_iff`, `listGet_none_iff`,
`listGetOr_of_some`, `listGetOr_of_none`.

**List adjacent compaction (4):** `listCompactGo_mem`,
`listCompact_mem_iff`, `listCompactGo_length_le`, `listCompact_length_le`.

**List prefix/suffix stripping (2):** `listStripPrefix_some_iff`,
`listStripSuffix_some_iff`.

**Concrete list examples (5):** `listZip_example`, `listFlatten_example`,
`listRepeat_example`, `listUnique_example`, `listCompact_example`.

**Map entries / values snapshots (2):** `mapEntriesOf_contract`,
`mapValuesOf_contract`.

**Map contains / get (2):** `mapContainsKey_eq_true_iff`,
`mapGetOption_some_iff`.

**Map put key-set preservation (1):** `mapSet_MapRep`.

**Map filter / retain / delete-if (3):** `mapFilter_get_some_iff`,
`mapRetain_get_some_iff`, `mapDeleteIf_get_some_iff`.

**Map value transformation (2):** `mapMapValues_get_some_iff`,
`mapMapValues_MapRep`.

**Map entry fold / from_entries / insert (4):** `foldlSet_get_notin`,
`foldlSet_get_last`, `mapFromEntries_get_last`,
`mapFromEntries_get_none`.

**Concrete map example (1):** `mapFromEntries_example`.

## Key laws

- **Reverse and repeat:** length and membership are preserved by reversal;
  reversing twice is the identity. `listRepeat v n` has length `n` and
  membership `x ∈ listRepeat v n ↔ n ≠ 0 ∧ x = v`.
- **Zip:** `(listZip as bs).length = min as.length bs.length`; the checked
  lookup satisfies `(listZip as bs)[i]? = some (a, b) ↔ as[i]? = some a ∧
  bs[i]? = some b`; every pair in the zip projects into both inputs.
- **Flatten:** membership is `∃ row ∈ m, x ∈ row`, and length is the sum of
  row lengths (`(m.map List.length).sum`).
- **Unique:** `listUnique` preserves membership exactly, produces a `Nodup`
  result, and is idempotent (`listUnique (listUnique l) = listUnique l`). The
  accumulator helper preserves membership and `Nodup`, and equals `acc ++ xs`
  when `acc` is Nodup and disjoint from a Nodup `xs`.
- **List equality:** `listEqual a b = true ↔ a = b`.
- **Checked get:** `listGet items index = some x` iff the index is
  non-negative, its `toNat` is in range, and the element at that `toNat` is
  `x`; `listGet items index = none` iff `index < 0 ∨ length ≤ index`.
  `listGetOr` returns the found value or the fallback accordingly.
- **Adjacent compaction:** membership is unchanged and the output length is
  at most the input length; the accumulator proof uses the last-kept-element
  membership invariant.
- **Prefix/suffix stripping:** `listStripPrefix items pref = some rest ↔
  items = pref ++ rest`; symmetrically
  `listStripSuffix items suff = some pre ↔ items = pre ++ suff`.
- **Entries / values contract:** under `MapRep ks m`,
  `(mapEntriesOf m ks).map Prod.fst = ks`, the entries length equals
  `ks.length`, and `(k, v) ∈ mapEntriesOf m ks ↔ k ∈ ks ∧ m k = some v`.
  The values list has `ks.length` elements under `MapRep`, and
  `v ∈ mapValuesOf m ks ↔ ∃ k ∈ ks, m k = some v`.
- **Map contains / get:** under `MapRep ks m`, contains is true iff the key
  is in `ks`; `mapGetOption m k = some v ↔ k ∈ ks ∧ m k = some v`.
- **Put key-set preservation:** setting `k ↦ v` in a `MapRep ks m` map gives
  `MapRep (if k ∈ ks then ks else k :: ks) (mapSet m k v)`.
- **Filter / retain / delete-if:** each get law gives the exact key/value
  predicate required for a successful lookup, including the snapshot
  membership guard. Retain requires the predicate true; delete-if requires it
  false.
- **Map values transform:** `mapMapValues f ks m x = some w` iff `x ∈ ks`,
  some `v` satisfies `m x = some v` and `f v = w`; when `MapRep ks m` holds,
  the transformed map satisfies `MapRep ks` with the same key list.
- **Entry fold:** if `k` occurs nowhere in the entries, folding leaves `k`'s
  binding equal to the initial map (`foldlSet_get_notin`); if the entries are
  `pre ++ (k, v) :: suf` with no later occurrence of `k` in `suf`, the final
  binding is `some v` (`foldlSet_get_last`, last occurrence wins). This gives
  `mapFromEntries_get_last` and `mapFromEntries_get_none`.
- **Axiom audit (representative):**
```text
'XDesign.Stdlib.ListMapMore.listUnique_idempotent' depends on axioms: [propext, Quot.sound]
'XDesign.Stdlib.ListMapMore.listStripSuffix_some_iff' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.ListMapMore.mapEntriesOf_contract' depends on axioms: [propext]
'XDesign.Stdlib.ListMapMore.mapSet_MapRep' depends on axioms: [propext]
'XDesign.Stdlib.ListMapMore.foldlSet_get_last' depends on axioms: [propext]
```
All are subsets of `[propext, Classical.choice, Quot.sound]`.

## Gaps / simplifications (honest)

- The runtime hash-map implementation (buckets, hashing, load factor,
  resizing, iteration order) is not modelled; maps are pure `MapFn` values
  with key snapshots. Snapshot order is the given key-list order, while the
  source comments specify unordered maps and unspecified snapshot order.
- Remaining `maps.x` helpers are not separately modelled/proved here:
  `maps_get_or` (32-37), `maps_clear` (62-64), `maps_copy` (85-94),
  `maps_merge` (96-111; existing `mapMerge` get laws are in
  `StdlibCollections`, but key-set/entry-level union laws are not added),
  `maps_invert` (113-122), `maps_equal` (134-151), `maps_copy_into`
  (153-160), `maps_equal_func` (229-246), and trivial wrappers for
  `maps_length`/`maps_is_empty` (13-19). Existing `StdlibCollections` results
  already cover `mapSet`, `mapRemove`, `mapOrInsert`, `mapMerge` get laws and
  `mapEqualKeys`.
- For `maps_retain`, `maps_delete_if`, and `maps_filter`, only pointwise get
  laws are proved here; preservation of `MapRep` for the filtered key list is
  not proved (and `mapValuesOf`/`mapEntriesOf` are not shown to equal the
  input map's entry snapshot under duplicate key snapshots; `MapRep` requires
  Nodup keys).
- `lists.x` helpers not treated in this file include predicate/comparator
  helpers (`lists_contains_func`, `lists_index_func`, `lists_equal_func`,
  `lists_compact_func`, `lists_delete_func`, `lists_retain`,
  `lists_min_with`/`lists_max_with`, min/max integers/strings/floats,
  `lists_sum_integers`/`lists_sum_floats`, `lists_compare_*`,
  `lists_partition_point`), structural helpers (`lists_copy`,
  `lists_concat`, `lists_split_at*`, `lists_split_first/last`,
  `lists_chunk*`, `lists_windows`, `lists_chunks_exact`,
  `lists_repeat_items`, `lists_replace`, `lists_drain`, `lists_split_off`,
  `lists_rotate_left/right`, `lists_pop_*`, `lists_dedup` separately,
  `lists_swap*`, `lists_insert/remove`, `lists_delete_range`,
  `lists_truncate/resize/extend/clear`). Existing `StdlibCollections`
  covers several overlapping primitives (`listContains`, `listIndexOf`,
  `listStartsWith`, `listEndsWith`, `listDeleteRange`, `listSwapRemove`,
  `listInsertAt`, `listRemoveAt`, `rotateLeft`/`rotateRight`).
- For `listCompact`/`lists_dedup`, membership and length bound are proved,
  but an explicit adjacent-distinct output invariant and idempotence are not
  stated. For `listUnique`, first-occurrence order is built into the model
  and membership/Nodup/idempotence are proved, but an explicit
  subsequence/first-occurrence characterization against `listContains` is
  not stated.
- Negative `Int` counts/indices are clamped or guarded in models; the
  `_runtime_fail` abort paths (`lists_repeat`, `lists_chunk`,
  `lists_split_at`, `lists_replace`, etc.) and integer overflow are not
  modelled. Mutating aliasing, capacity/allocation, and callback side effects
  are outside the pure list/map models.
- `listReversed` is represented by `List.reverse` rather than a step-by-step
  tail-recursion; the equivalence with the push-from-end loop is documented
  but not separately proved as a lemma (the recursion was simplified during
  trimming to stay within the 50-theorem cap).
