# Proof Ledger: StdlibCompatZigMoreM

**File:** `formal/XDesign/StdlibCompatZigMoreM.lean`
**Namespace:** `XDesign.Stdlib.CompatZigMoreM`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatZigMoreM.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 14 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 14 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 2 `[propext, Classical.choice, Quot.sound]`
- 9 `[propext, Classical.choice]`
- 3 with no axioms
No `sorryAx` or user axioms occurred.

## Source under proof

`stdlib/ext/compat-zig/zigcollapi.x` (374 lines):

- `zigcollapi_bitset_bytes` (19-22), `zigcollapi_bitset_capacity` (31-33),
  `zigcollapi_bitset_byte` (36-44), `zigcollapi_bitset_is_set` (46-51),
  `zigcollapi_bitset_set`/`unset`/`toggle` (53-72),
  `zigcollapi_bitset_set_all`/`unset_all`/`toggle_all` (78-96).
- `zigcollapi_int_is_set` (203-206), `int_set` (208-211),
  `int_unset` (213-216), `int_toggle` (218-221), `int_count` (223-231),
  `int_find_first_set` (233-241), `int_find_last_set` (243-251),
  `int_toggle_first_set` (253-257), `int_complement` (259-265),
  `int_eql`/`union_with`/`intersect_with`/`difference_with`/`xor_with`
  (267-271), `int_subset_of` (273-275), `int_superset_of` (277-279),
  `int_set_all` (281-289).

## Model conventions and simplifications

- Byte sets are `List Nat`; `gZcBitsetBytes cap` mirrors the source formula for
  nonnegative capacities (`cap = 0 -> 0`, else `(cap + 7) / 8`); capacity is
  `length * 8`. `gZcBitsetByte` returns `b % 256` or `0` out of bounds.
- `gZcIsSet` models `index / 8` bounds checks and
  `(byte & (1 << (index % 8))) != 0`; negative indices are outside the `Nat`
  model (source returns false there).
- `gZcSet`/`gZcUnset`/`gZcToggle` return updated byte lists via
  `gZcUpdateByte`; unset is modelled as `v - (v & bit)` (equivalent to
  `v & ~bit` on nonnegative values), toggle as `v ^^^ bit` masked to a byte.
- `gZcToggleAll` maps bytes to `(255 - (v % 256)) % 256`, matching the
  source's `(~v) & 255` for bytes; `gZcSetAll`/`gZcUnsetAll` use
  `List.replicate` of 255/0.
- Integer bitsets use `Nat` bitwise ops restricted to indices `0..62`; indices
  `>= 63` leave the value unchanged and report not-set. `gZcIntUnset` uses
  `value - (value & bit)` and `gZcIntDifference` uses `a - (a & b)`.
  `gZcIntComplement value cap` uses `mask - (value & mask)` with mask 0 for
  `cap = 0`, `2^cap - 1` for `1..62`, and `2^63 - 1 = 9223372036854775807`
  for `cap >= 63`, modeling `(~value) & mask`.
- `gZcPopcountAux` mirrors the `v & (v - 1)` loop with fuel `v + 1`.
  `gZcFindFirstAux`/`gZcFindLastAux` search 63 bits with fuel 63 and return
  `Option Nat` (`none` for the source's `-1`); `gZcToggleFirst` clears the
  first set bit (or returns the value unchanged).

## Theorems

- `zigcollapi_bitset_bytes_examples`,
  `zigcollapi_bitset_capacity_contract`,
  `zigcollapi_bitset_is_set_out_of_range`,
  `zigcollapi_bitset_examples`.
- `zigcollapi_int_is_set_examples`, `zigcollapi_int_oob`,
  `zigcollapi_popcount_examples`, `zigcollapi_find_first_examples`,
  `zigcollapi_find_last_examples`, `zigcollapi_toggle_first_examples`,
  `zigcollapi_complement_examples`, `zigcollapi_set_all_examples`,
  `zigcollapi_int_set_algebra_examples`, `zigcollapi_int_xor_comm`.

## Honest gaps

- Byte bitset union/intersect/difference/xor/subset/superset operations on
  bytes, `zigcollapi_bitset_count`, `find_first_set`/`find_last_set` over
  bytes, and `toggle_first_set` over bytes are not modelled; mutable
  in-place `bytes.set` semantics are represented only by pure returned lists
  for single-byte set/unset/toggle.
- Integer bitset operations are proved by concrete examples, out-of-range
  contracts and `xor` commutativity; general bit algebra laws (associativity,
  distributivity, subset transitivity, popcount bounds, find-first/find-last
  optimality) are not proved. `gZcIntComplement` abstracts `~value` via the
  mask-difference identity; values with bits above 62 and negative integers
  are outside the model.
- Map helpers (`zigcollapi_map_*`, `strmap_*`, `strings_index_of`), enum
  utilities, error paths and panic messages in `zigcollapi.x` are not modelled.
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
