# Proof Ledger: StdlibCompatGoMoreJ

**File:** `formal/XDesign/StdlibCompatGoMoreJ.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreJ`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreJ.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 22 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 22 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 1 `[propext, Classical.choice, Quot.sound]`
- 14 `[propext]`
- 7 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `gounique_make_twice`: `[propext, Classical.choice, Quot.sound]`
- `goweak_make_value`, `goiter_next_stopped`, `gounique_get_put`: `[propext]`
- `goweak_clear_present`, `goweak_clear_idempotent`,
  `goiter_stop_then_take`, `goextra_available_buffer_contract`,
  `gostructs_host_layout_contract`: no axioms.

## Source under proof

- `stdlib/ext/compat-go/goweak.x` (34 lines): record `GoWeakPointer` (16-19),
  `goweak_make` (21-23), `goweak_pointer_value` (25-30),
  `goweak_pointer_clear` (32-34).
- `stdlib/ext/compat-go/goiter.x` (85 lines): `GoIterSeq` base/record and
  accessors (16-49), `goiter_pull` cursor/stop closures (51-67),
  `goiter_pull2` (69-85).
- `stdlib/ext/compat-go/gounique.x` (74 lines): handle/registry records
  (18-26), `gounique_key` (28-46), `gounique_registry_put` (48-50),
  `gounique_make` (52-70), `gounique_handle_value` (72-74).
- `stdlib/ext/compat-go/goextra.x` (51 lines): available-buffer result (20-22),
  `builder_cap`/`grow` (24-33), `goextra_with_handle` (35-47),
  `goextra_set_global_random` (49-51).
- `stdlib/ext/compat-go/gostructs.x` (17 lines): `GoHostLayout` record (11-13),
  `gostructs_host_layout` (15-17).

## Model conventions and simplifications

- `GoWeakMoreJ`: `WeakPtr` models `GoWeakPointer` as `(value : Nat,
  present : Bool)`. The source `present = value is any` is always true for
  modeled values; `gWeakMake` sets `present := true`, `gWeakValue` returns
  `some value` only when present, and `gWeakClear` returns a structure with
  `present := false` (immutable result of the source's mutable update).
- `GoIterMoreJ`: `IterState` holds the remaining values and stopped flag.
  `gIterNext` models the `next` closure (stopped or exhausted -> `none`;
  otherwise head value and tail state); `gIterStop` models `stop`; `gIterTake`
  repeatedly calls next up to a count to expose the deterministic pull
  sequence.
- `GoUniqueMoreJ`: `UniqueHandle` carries `(key, value)` and `Registry` is an
  association list; `gUniqueGet` mirrors the source `maps.get`, `gUniquePut`
  prepends (map-assignment style newest wins), and `gUniqueMake` reuses an
  existing handle or creates/inserts one for an absent key. The `gounique_key`
  tuple/stringification for the five scalar `any` kinds is abstracted to a
  supplied key; see gaps.
- `GoExtraMoreJ`: `gExtraWithHandle` models the `ExecCmd` `started`/`finished`
  guards with booleans; `gExtraAvailableBuffer` models the always-empty
  available-buffer bytes result as `[]`.
- `GoStructsMoreJ`: `gStructsHostLayoutReserved` models the zero reserved field.

## Theorems

- `GoWeakMoreJ` (5): `goweak_make_value`, `goweak_clear_value`,
  `goweak_clear_present`, `goweak_clear_idempotent`, `goweak_examples`.
- `GoIterMoreJ` (5): `goiter_next_stopped`, `goiter_next_empty`,
  `goiter_next_cons`, `goiter_examples`, `goiter_stop_then_take`.
- `GoUniqueMoreJ` (6): `gounique_get_nil`, `gounique_get_put`,
  `gounique_make_existing`, `gounique_make_new`, `gounique_make_twice`,
  `gounique_examples`.
- `GoExtraMoreJ` (5): `goextra_with_handle_not_started`,
  `goextra_with_handle_finished`, `goextra_with_handle_ok`,
  `goextra_with_handle_contract`, `goextra_available_buffer_contract`.
- `GoStructsMoreJ` (1): `gostructs_host_layout_contract`.

## Honest gaps

- `goweak`: the distinction between Go weak references and X's strong
  retention, GC liveness, `any` runtime type tests, and pointer-like value
  classes beyond `Nat` are not modeled; only the state machine of present/value
  and clear is proved.
- `goiter`: `goiter_seq`/`seq2`/`items`/`pairs`/`empty`/`empty2` record
  wrappers and `goiter_pull2` pair sequences are not given separate theorems
  (pull2 is the same cursor over pairs); closure aliasing/GC behavior and
  concurrent iterator use are not modeled.
- `gounique`: `gounique_key` (the actual `"s:"`/`"i:..."`/`"b:..."`/`"c:"`/
  `"f:..."` key formatting for scalar `any` values, float formatting and
  non-scalar `none` branch), `gounique_handle_value`, the process-global
  `GOUNIQUE_REGISTRY` state, and the `maps` update semantics for duplicate
  keys are not modeled. The model uses an explicit key parameter and abstract
  `Nat` values.
- `goextra`: `goextra_builder_cap`/`grow` (StringBuilder runtime calls and
  negative-grow panic), `goextra_set_global_random`, actual `Bytes`/`ExecCmd`/
  `Random` runtime representations and error messages are not modeled.
- `gostructs`: only the constant reserved-field value is modeled; no memory
  layout/ABI effect is claimed.
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
