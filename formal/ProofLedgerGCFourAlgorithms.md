# Proof Ledger: GCFourAlgorithms

**File:** `formal/XDesign/GCFourAlgorithms.lean`
**Namespace:** `XDesign.GC`
**Toolchain:** Lean 4.37.1 (core `Init` only)
**Check command:** `cd formal && PATH="$HOME/.elan/bin:$PATH" lake build` (307 jobs, exit 0)
**Scale:** 163 `theorem` declarations; all 163 checked with `#print axioms` (only subsets of `[propext, Classical.choice, Quot.sound]`; no `sorryAx`, no user axioms).

## Shared heap / marking / sweeping contract

- `Heap := List (Oid × HeapObj)`, `HeapObj {fields : List Oid}`, lookup `heapLookup`, ids `heapIds`.
- `Reachable h roots x` is the inductive root/field reachability relation; `HeapClosed`, `RootsValid`.
- `MarkClosed h M` means every field target of a marked object is marked; `expandMarked` adds fields of marked objects, `expandN` iterates; `markFixpoint h roots` iterates `heapIds.length` times after deduplicated root seeding (`initialMarked`).
- `expandN_closed_of_deficit` proves that when the heap is closed, has unique ids, and roots are in the heap, `markFixpoint` becomes `MarkClosed` within `heapIds.length` expansions (constructive termination of marking).
- `sweepHeap h M` filters objects by mark membership; `heapLookup_sweep_iff`, `sweep_preserves_reachable`, `sweep_heapClosed`, `sweep_roots_valid`, and `mark_sweep_collect_safe` prove reachable objects survive, survivors stay closed (no dangling pointers), and roots remain valid.

## Four algorithm state machines

1. **ZGC** (`ZState`, `ZPtr`, `ZColor`, `colorSet`, `zgcSeed`, `zgcReadBarrier`, `ZgcMarkStep`):
   - `zgcReadBarrier_marks_target` (any allocated target loaded through the colored-pointer read barrier is marked), `zgcReadBarrier_tag_black`, `zgcReadBarrier_heap_unchanged`, `zgcReadBarrier_marked_mono`, `zgcReadBarrier_reachable_equiv`.
   - `ZgcSound`, `zgcMarkStep_sound`, `zgcMarkStep_measure_lt`, `zgc_mark_measure_termination`: each marking step strictly decreases `heapIds.length - marked.length`; `zgc_collect_safe`.
2. **Go Green Tea** (`GTState {heap, roots, marked, pageOf, scannedPages}`, `gtShade`, `gtScanPage`, `GTStep`, `GTInv`, `GTSound`):
   - Page-level marking: `gtShade` marks an object and dirties its page; `gtScanPage` scans all marked objects on a page, marking their fields; `gtInv_shade`, `gtInv_scan`, `greenTea_step_invariant` preserve page-scan invariant; `greenTea_all_scanned_markClosed` and `greenTea_collect_safe` give sweep safety once all pages are scanned.
   - Termination: `foldl_gtShade_progress`, `gtRank`, `gtStep_rank_lt` (strictly decreasing Nat rank `2*unmarked + unscannedMeasure`), `greenTea_collection_terminates` (well-founded step relation).
3. **.NET DATAS** (`DatasState`, `datasNextBudget`, `datasInit`, `datasAllocateN`, `datasShouldCollect`, `datasCollect`):
   - `datasNextBudget_ge_live`, `datasNextBudget_gt_live`, `datasNextBudget_pos`, `datas_collect_adapts_budget` (new budget strictly exceeds live and remains positive), `datasAllocateN_trigger` (allocation triggers collection within budget when starting below budget), `datas_collect_resets_allocated`, `datas_collect_safe`, `datas_collect_heap_not_grows`, `datas_mark_terminates`.
4. **LXR** (`LxrState {heap, roots, regions, rc}`, `incomingCount`, `recomputeRc`, `lxrInit`, `lxrDropRoot`, `lxrCollectRegion`, `LxrStep`):
   - Reference counts: `natLookup_recomputeRc_of_mem`, `LxrRcAccurate`, `lxrInit_rc_accurate`, `lxrDropRoot_rc_accurate`, `incoming_pos_of_reachable`.
   - Memory safety: `removeObj_preserves_closed`, `reachable_removeObj_mono`, `lxr_freeTarget_unreachable`, `lxrDropRoot_safe`, `lxrDropRoot_frees_only_unreachable`, `lxrRegion_collect_safe` (region isolation ⇒ all region objects unreachable; survivors stay reachable/closed/roots valid), `lxrCollectRegion_reachable_subset`.
   - Termination: `lxrDropRoot_decrements_roots`, `lxrStep_measure_lt` (`heap.length + roots.length` strictly decreases), `lxr_collection_terminates` (well-founded step relation).

## Default policy invariant

`GcPolicy := zgc | greenTea | datas | lxr`; `defaultGcPolicy := .lxr`; `selectGcPolicy none = .lxr`; `selectGcPolicy (some p) = p`; `default_gc_is_lxr`, `select_gc_none_is_lxr`, `select_gc_default_invariant`, `default_gc_policy_always_lxr` prove the default selection is always LXR.

## Honest gaps (Round 3 alignment)

- ZGC colored pointers are abstract `ZColor` tags + association-list color map; pointer bit encoding, multi-mapping/remapping, relocation, load-barrier instruction sequences and concurrent store barriers are not modelled.
- Green Tea page scanning uses a global `pageOf : List (Oid × Nat)` association and `scannedPages` set rather than real page metadata/bitmaps/card summaries; mutator write barriers and real concurrent interleavings are only represented by `gtShade`/`GTStep`.
- DATAS adaptive budget is the simplified policy `live + live/2 + 1`; actual .NET survival-ratio/heap-hard-limit/GC timing heuristics and OS memory load are not modelled.
- LXR reference counts are recomputed from the graph after each abstract operation; incremental RC decrement maintenance, field-level drop function, cyclic region ownership, generational/allocator details are not 1:1 modelled. Region collection is an atomic isolate-and-remove operation.
- All heaps are finite association lists with unique-id assumptions where stated; pointer addresses, threading, safepoints, finalizers, allocation failure and real C runtime code are not in the model.
