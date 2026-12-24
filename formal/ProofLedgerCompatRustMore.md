# Proof Ledger: Compat-Rust More (Lean 4)

**File:** `formal/XDesign/StdlibCompatRustMore.lean`
**Namespace:** `XDesign.Stdlib.CompatRustMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatRustMore.lean
```
**Check result:** exit 0, no errors and no warnings (empty compiler output).
**Checks:** 49 `theorem` declarations (`grep -c "^theorem "` = 49); no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` or `split_ifs`. `#print axioms` on representative theorems reports only subsets of `[propext, Classical.choice, Quot.sound]` (`opsAdd_assoc` -> `[propext, Classical.choice, Quot.sound]`, `ipv4GlobalM_iff` -> `[propext]`, `popByteM_append` -> no axioms, `pollMapOkM_comp` -> no axioms, `fromFnM_getElem?` -> `[propext, Classical.choice]`; additional audit on `rcLifecycle_expires` -> `[propext, Classical.choice, Quot.sound]`, `vecGetM_some_of_lt` -> `[propext, Classical.choice]`).
No existing file (`XDesign.lean`, `README.md`, other `Stdlib*.lean` or ledgers, stdlib sources, compiler/runtime) was modified; only this ledger and `formal/XDesign/StdlibCompatRustMore.lean` were added.

## Relationship to existing ledgers

The following existing ledgers were reviewed first so this pass adds complementary surface rather than restating prior proofs:

- `ProofLedgerCompatRust2.md` (namespace `XDesign.Stdlib.CompatRust2`) already covers substantial parts of `cellx.x`, `netaddr.x`, `rc.x`, `rc2x.x`, `taskx.x`, `vecx.x` plus `OpsAux`/`ByteStrAux`. This pass adds other functions/laws (for example `rc_arc_map`/`try_map`, raw-pointer handoffs, IPv4 packing roundtrip, segment octet length, `try_with_capacity_in`, `vecx_get`, `vecx_from_fn`, `Poll::map_ok`) and does not duplicate those theorem names/statements.
- `ProofLedgerCompatPure.md` (namespace `XDesign.Stdlib.CompatPure`) already covers `opsx.x` (`Bound`, `ControlFlow` map/ref laws) and `bstr.x` (ASCII byte escaping, char-range slicing, strip-circumfix text, string insert/pop/remove/drain/split-off, partition-dedup, shifts). This pass covers other `opsx`/`bstr` surface (slot-assignment commutativity, map-break/map-continue commutation, replace-range/retain, byte pop/insert-range splitting, resize, etc.).
- `ProofLedgerCryptoCoreMore.md` and `ProofLedgerCompatLang.md` were checked for overlap; they cover crypto, rsub, hashx, ascii85, list, compat-c and core-lang modules, not these eight compat-rust modules.

No theorem name in `StdlibCompatRustMore.lean` collides with a declaration in the existing `Stdlib*.lean` files (checked by declaration-name comparison).

## Source under proof

All paths below are under `stdlib/ext/compat-rust/`.

- `opsx.x` (module `opsx`, 288 lines):
  `opsx_add`/`sub`/`mul`/`neg` (36–41), `opsx_add_assign` slot update (56–60), `ControlFlow` choice (18–21), `opsx_controlflow_break_value` (246–251), `opsx_controlflow_continue_value` (253–258), `opsx_controlflow_map_break` (260–265), `opsx_controlflow_map_continue` (267–272).
- `cellx.x` (module `cellx`, 481 lines):
  `Cell`/`Pin` records (13–15, 45–48), `cellx_cell_set` (67–70), `cellx_cell_replace` (72–77), `cellx_cell_update` (94–99), `cellx_refcell_borrow` (121–127), `cellx_refcell_borrow_mut` (129–135), `cellx_ref_clone`/`ref_drop` (236–243), `cellx_refm_drop` (258–260), `cellx_pin_new` (426–429), `cellx_pin_map` (460–462).
- `rc.x` (module `rc`, 356 lines):
  `rc_new` (43–47), `rc_downgrade` (62–65), `rc_upgrade` (67–73), `rc_drop` (75–79), `rc_weak_drop` (150–154), `rc_arc_map` (277–279), `rc_arc_try_map` (281–288).
- `rc2x.x` (module `rc2x`, 375 lines):
  `rc2x_box_as_ptr` (36–38), `rc2x_box_into_raw` (57–59), `rc2x_box_from_raw` (61–64), `rc2x_arc_into_raw` (192–194), `rc2x_arc_from_raw` (196–200), `rc2x_rc_into_raw` (269–271), `rc2x_rc_from_raw` (273–277), `rc2x_weak_into_raw`/`weak_from_raw` (295–302).
- `netaddr.x` (module `netaddr`, 621 lines):
  constants (17–23), `netaddr_ipv4_new` (65–70), `netaddr_ipv4_from_octets` (87–92, represented by `ipv4FromOctetsM`), `netaddr_ipv4_to_bits`/`from_bits` (94–106), IPv4 special predicates (108–178; `netaddr_ipv4_is_global` 156–168), `netaddr_ipv6_is_multicast` (392–396), `netaddr_ipv6_is_unicast` (431–433), `netaddr_ipv6_octets` (340–350), `netaddr_ipv6_from_octets` (352–368; pair packing at 364), `netaddr_split_nonempty` (269–279), `netaddr_socket_set_ip`/`set_port` (567–573). Other netaddr helpers/predicates are cited for context but not re-proved here.
- `bstr.x` (module `bstr`, 772 lines):
  `bstr_string_replace_range` (511–521), `bstr_string_retain` (523–532), `bstr_pop_byte` (595–601), `bstr_pop_byte_if` (603–617), `bstr_resize_bytes` (642–654), `bstr_split_at_checked_bytes` (732–736).
- `taskx.x` (module `taskx`, 275 lines):
  `Poll` choice (12–15), `taskx_poll_map_ok` (210–220).
- `vecx.x` (module `vecx`, 261 lines):
  `VecEx` record (15–18), `vecx_try_with_capacity_in` (41–46), `vecx_get` (86–88), `vecx_from_fn` (217–225).

## Model conventions and assumptions

- The file imports Lean core `Init` only. Proofs use `by_cases` with `ite_eq_left`/`ite_eq_right`, structural induction/case analysis, and `omega`; no Mathlib, `List.set`, `split_ifs`, `sorry`, `admit`, custom axioms, or `native_decide`.
- Generic strings/byte strings are `List α`; byte data is `List Nat`; characters/bytes are represented by `Nat` codes. Mutable state is functional: mutating helpers return updated states/records or result pairs.
- Source runtime traps (`_runtime_fail`) are modelled as `none`/`Option` rejection or as side conditions on well-formed inputs; the trap/exit effect itself is not modelled. `Result` values are `Option`, an explicit `MapOutcomeM`, or a local result branch; error payloads/messages are not modelled.
- `opsx`: integer operator wrappers are modelled on unbounded `Int`; 64-bit overflow/wrapping and bitwise/shift/float semantics are not represented. `opsAddAssignState` models only the observable stored slot value of `opsx_add_assign` and its return.
- `cellx`: `Cell` state is `Option α` (empty only via take/none); `RefCell` borrow state is an `Int` counter (0 = unborrowed, positive = shared borrows, -1 = mutable borrow), matching the source's `state[0]`; `PinM` keeps `value`/`hooked`.
- `rc`/`rc2x`: shared handles are pure records with `Nat` value and `Int` strong/weak counters; `Arc`/`Rc` payloads are specialized to `Nat`, and `rc`/`rc2x` aliases are read through their observable fields. `PtrM` is an abstract `(items, pos)` pair; `boxFromRaw`/`arcFromRaw`/`rcFromRaw` return `none` for an out-of-range position rather than reproducing a runtime panic. Pointer identity, aliasing, allocation, destructive free and atomic ordering are not represented.
- `netaddr`: `IpAddress`/`SocketAddress` are represented by validated octet/segment lists and a small `SocketM` record. Decimal/hex parsing, `network.parse_ip`, `network.socket_address`, `strings.split`, `strings.find` and string builders are abstracted at their pure contract boundary; `ipv4NewM`'s `some` result is the validated `[a,b,c,d]` octet list (canonical text parse assumed successful after validation). IPv4 bit packing uses `Nat` arithmetic on nonnegative bit patterns (source shifts/masks on 64-bit signed integers).
- `bstr`: `replaceRangeM`/`splitAtM` take `Nat` bounds after the source's nonnegative/ordering guards, returning `none` for invalid ranges; byte-level pop/resize models work on `List Nat`. `String`/`Bytes` mutation in the source is represented by returned lists/states rather than aliasing.
- `taskx`: `Poll<Result<T,E>>` is `PollResM α β` with `ResultM α β`; the transform is pure (no executor/callback effects). `vecx`: `VecM α` has `items : List α` and `capacity : Nat`; `vecx_from_fn` is represented by its loop outcome (`List.range count` mapped by `gen`, capacity `count`), on the observation that the initial `with_capacity(count)` already covers all pushes. `vecx_get` uses `List.getElem?` with negative indices mapped to `none`.

## Theorem list (49)

**OpsMore (6):** `opsAdd_assoc`, `opsNeg_add`, `opsMul_left_distrib`, `opsAddAssign_commute`, `controlMapBreak_mapContinue_comm`, `controlBreakValue_continueValue_disjoint`.

**CellMore (5):** `cellUpdateState_comp`, `cellReplaceOld_after_set`, `refBorrow2_blocksMut`, `refBorrow2_dropAllowsMut`, `pinMapM_ignores_hook`.

**RcMore (5):** `arcMapM_counts`, `arcMapM_comp`, `arcTryMapM_some`, `arcTryMapM_none`, `rcLifecycle_expires`.

**Rc2xMore (4):** `boxFromRaw_boxIntoRaw`, `arcFromRaw_arcIntoRaw`, `rcFromRaw_rcIntoRaw`, `weakFromRaw_roundtrip`.

**NetAddrMore (9):** `ipv4NewM_some_iff`, `ipv4GlobalM_iff`, `ipv6MulticastM_iff`, `ipv6UnicastM_iff`, `ipv4FromBitsM_toBitsM`, `segmentToOctets_pairToSegment`, `segmentsToOctetsM_length`, `socketSetIpPortM_commute`, `splitNonemptyM_mem_ne_nil`.

**BStrMore (10):** `replaceRangeM_valid`, `replaceRangeM_invalid`, `replaceRangeM_length`, `retainM_length_le`, `retainM_mem`, `popByteM_append`, `popByteIfM_true`, `popByteIfM_false`, `splitAtM_roundtrip`, `resizeBytesM_length`.

**TaskMore (4):** `pollMapOkM_pending`, `pollMapOkM_ok`, `pollMapOkM_err`, `pollMapOkM_comp`.

**VecMore (6):** `tryWithCapacityM_negative`, `tryWithCapacityM_nonneg`, `vecGetM_negative`, `vecGetM_some_of_lt`, `fromFnM_length`, `fromFnM_getElem?`.

## Key laws

- **Ops (`opsx.x`):** unbounded integer addition associativity, additive negation distribution and left distributivity; two additive slot updates commute; `map_break` and `map_continue` commute because they act on disjoint `ControlFlow` constructors; `break_value` and `continue_value` are never both `some`.
- **Cells (`cellx.x`):** `cell_update` composes (`g` after `f` equals update by `g ∘ f`); replacing after setting observes the just-set value; two shared borrows drive the counter to 2 and block a mutable borrow, while two drops restore 0 and allow it; `pin_map` ignores the hooked flag, matching the source's direct `cells[0]` read.
- **Reference counts (`rc.x`):** `rc_arc_map` changes only the cell value and preserves strong/weak counts, is functorial (`arcMapM_comp`); `rc_arc_try_map` builds a mapped value on `some` and returns the original handle on `none`; the downgrade/drop lifecycle reaches strong 0, expires weak handles (`upgrade = none`) and drops the weak count to 0.
- **Reference extensions (`rc2x.x`):** `box_into_raw` followed by `box_from_raw` round-trips the box value; Arc and Rc raw/from-raw handoffs return fresh handles with value preserved and fresh counts `[1, 0]`; `weak_from_raw` yields `weak_into_raw = 1` with the pointer's cell list and counts `(1, 0)`.
- **Net addresses (`netaddr.x`):** `ipv4_new` succeeds exactly when all four `Int` inputs lie in `0..255` and returns their `toNat` list; the global-address predicate holds exactly when all ten special-range exclusions fail; IPv6 multicast is `0xff00..0xffff` on an 8-element segment list and unicast is its boolean negation; packing four bounded octets to bits and unpacking returns the octets; byte pairs pack/unpack as `a*256+b` (for `b < 256`); an eight-segment list converts to 16 octets (`2 * segments.length`); socket IP/port setters commute; nonempty split filtering never retains an empty piece.
- **Byte/text extra (`bstr.x`):** valid range replacement returns `take ++ rep ++ drop` and has length `start + rep.length + (len - stop)`, while a too-long stop rejects; retain has length at most the input and membership iff input membership plus predicate; `pop_byte` on `xs ++ [b]` returns `(xs, some b)`; `pop_byte_if` pops when the predicate is true and leaves the original list with `none` when false; a checked split's two halves are the exact `take`/`drop` and recombine to the original; `resize_bytes` yields length `n` in both truncation and padding branches.
- **Tasks (`taskx.x`):** `Poll::map_ok` leaves pending pending, maps only a ready `ok` payload, preserves a ready error payload unchanged, and composes across two maps (`pollMapOkM_comp`).
- **Vectors (`vecx.x`):** negative capacity fails with `none` and nonnegative capacity produces an empty vector with `toNat` capacity; indexed get rejects negative indices and returns the exact element for in-range nonnegative indices; `from_fn` produces `count` elements and element `i` is `gen i` for `i < count`.

## Honest gaps

- **Runtime/allocator/FFI:** real garbage collection, heap addresses, shared mutable list aliasing (`cells`/`counts`/`state`), destructor and drop-glue timing, thread safety/atomics, callbacks, errors' allocated payloads/messages, and `_runtime_fail` exits are not modelled. All state is pure records/lists.
- **`opsx.x`:** bitwise `& | ^ ~ << >>`, division/remainder, float wrappers, `*_assign` variants other than additive slot observation, deref/index/drop/call/resume/async/Try helpers, coroutine helpers (covered in `OpsAux` elsewhere), overflow/wrapping and `Bound` methods are not re-proved here.
- **`cellx.x`:** real `RefCell` aliasing/guards, borrow counter overflow, panic branches and ordering of guard drops; `cell_swap`, `cell_take`, `OnceCell`/`LazyCell` initializer semantics and `UnsafeCell` aliasing are left to existing `CompatRust2` coverage or not modelled; `Ref`/`RefMut` payload cells and `pin_map` transform partiality are abstracted.
- **`rc.x`:** heap allocation, pointer identity (`rc_ptr_eq`/`rc_arc_ptr_eq` compare counts structurally in source, identity not modelled), cycles/leaks, `Weak` upgrade failure details, `Arc`/`Rc` atomics and other methods already covered in `CompatRust2`; payloads specialized to `Nat`.
- **`rc2x.x`:** real raw pointers/NonNull/nullability/provenance and aliasing, allocator methods (`*_allocator` return 0), `box_from_non_null`/`box_as_non_null`, uninitialized/zeroed slices, `UniqueArc`/`UniqueRc`/`ThinBox`, `BoxedArrayIntoIter`, `_in`/cyclic initializer effects and count increment/decrement helpers are not re-proved in this pass; invalid pointer positions become `none` rather than panics.
- **`netaddr.x`:** `network.parse_ip`/`socket_address`, decimal/hex integer parsers, string split/search/substring builders and text canonicalization are abstracted; `netaddr_ipv4_from_octets` is modelled by the `ipv4FromOctetsM` dispatcher but has no standalone theorem; IPv4 bit roundtrip is proved only from bounded octets to bits to octets (not arbitrary 32-bit reverse direction); `netaddr_ipv6_segments_from_text` (`::` expansion), text formatting, IPv4-mapped/compatible conversions, most IPv6 predicates and `socket_parse_ascii` bracket parsing are not modelled; IPv6 segment/octet helpers cover pair arithmetic and length, not full 16-octet validation loops.
- **`bstr.x`:** UTF-8 encoded-length/boundary/char-index/chunk logic, `escape_debug`/`escape_default` whole-string selection, `strip_circumfix` bytes, `chunk_by`, `utf8_chunks`, `select_nth_unstable`, rsplit/rmatch/substring/match-index helpers, `from_utf16_lossy`, `string_bytes`, `string_replace_range` negative-index runtime failure, `resize_bytes` negative-length failure, and mutable byte-buffer aliasing are not modelled; `pop_byte_if`/`split_at`/`resize` are on `List`/`List Nat` rather than mutable `Bytes`.
- **`taskx.x`:** waker callbacks/notification, executor wake effects, `RawWaker`/context/builder/future/join helpers (already covered in `CompatRust2`) and async-drop side effects are not modelled; only the pure `Poll::map_ok` state transform is added.
- **`vecx.x`:** real mutable list push/insert/remove/swap/retain/drain/append effects, allocator capacity growth policy, `try_reserve`/`try_shrink` error payloads, `split_off_mut`, `as_slice`/copies, `try_with_capacity_in`'s error record, `from_fn` capacity-growth loop (modelled by its outcome) and integer overflow of capacity doubling are not proved; `vecx_get` models `lists.get` as `List.getElem?` with negative rejection, and `vecx_from_fn` generic element type plus capacity `count` are assumptions of the model.
