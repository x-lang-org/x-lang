# Proof Ledger: StdlibBytes

**File:** `formal/XDesign/StdlibBytes.lean`
**Namespace:** `XDesign.Stdlib.Bytes`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibBytes.lean
```
**Check result:** exit 0, no errors (only unused-simp-argument / unused-variable linter warnings). `lake build` (with `import XDesign.StdlibBytes` added to `XDesign.lean`) succeeds: `Build completed successfully (125 jobs)`.
**Checks:** 78 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on representative theorems (`bset_inv`, `bappendByte_inv`, `bslice_inv`, `findSub_sound`, `bmap_inv`, `appendChar_length_bounds`, `beq_true_iff`) reports only subsets of `[propext, Classical.choice, Quot.sound]`.

## Source under proof

`stdlib/core/data/bytes.x` (module `bytes`, 854 lines) — the mutable byte buffer that
is part of the stage0 compiler closure (`bytes`: 12 `_runtime_bytes_*` primitives plus
`_runtime_fail`, 62 call sites; see `doc/x-bootstrap-plan.md` §3.3).  The runtime
implementations are `x_builtin_bytes_new`, `_from_string`, `_to_string`, `_length`,
`_copy`, `_get`, `_set`, `_append_byte`, `_append_bytes`, `_append_string`, `_clear`
and `_slice` in `compiler/lib/runtime_source.ml`.

## Model conventions and assumptions

- `Buf := { data : List Nat, cap : Nat }`.  `data` lists exactly the live bytes
  (`len`); the C runtime's trailing NUL byte is not a live byte.  `cap` is the
  allocated capacity.
- `Inv b := b.data.length ≤ b.cap ∧ ∀ x ∈ b.data, x < 256` — the buffer invariant
  (length fits capacity and every live byte is a valid byte value).  The runtime
  `XBuilder` allocation/growth policy is abstracted as `cap := max cap (new length)`;
  no theorem depends on a particular growth schedule.
- Mutating primitives are modelled as functions returning the updated `Buf`:
  `bnew`, `bfromString`, `bset : … → Option Buf`, `bappendByte : … → Option Buf`,
  `bappendBytes`, `bappendString`, `bslice : … → Option Buf`, `bcopy`, `bclear`,
  `btruncate`, `bfill : … → Option Buf`, `bmap`.  `none` corresponds to the runtime
  panic paths (out-of-range index, value not in 0..255, bad slice bounds); panic /
  `exit(1)` behaviour itself is not modelled.
- String bytes are `List Nat`; `bfromString` normalises each byte modulo 256
  (matching `unsigned char` storage), and `bfromString_exact` proves it is the
  identity on byte lists already in 0..255.
- `setAt` is a structural list update used by `bset` (it is not the Lean core
  `List.set`, whose brecOn definition is hard to reason about); `mem_setAt_of_mem`,
  `setAt_get?_self`, `setAt_get?_ne` give its membership and read-back laws.
- `matchPrefix` / `matchAt` / `findSub` model the nested-loop `bytes_find`:
  `matchPrefix a n` is prefix membership, `matchAt data needle pos` tests the suffix
  `data.drop pos`, and `findSub` searches offsets left to right.
- `appendChar` models the `bytes_append_char` UTF-8 branch selection; `appendChar_ascii`
  and `appendChar_length_bounds` (length ≤ 4) are proved.
- Mutable aliasing of two handles to the same runtime `XBuilder`, GC/liveness, FFI,
  actual runtime allocation failure, and the C runtime's NUL-terminator writes are
  not modelled.

## Theorem list (78)

**Buffer invariant helpers (3):** `inv_length_le_cap`, `inv_byte_lt`, `inv_nil`.

**Construction, length, emptiness (11):** `bnew_inv`, `bnew_length`, `bnew_cap`,
`bfromString_length`, `bfromString_inv`, `map_mod256_eq_self`, `bfromString_exact`,
`blen_eq_length`, `blen_le_cap`, `bisEmpty_eq_true_iff`, `bisEmpty_eq_false_iff`.

**`bytes_get` (4):** `bget?_eq_some`, `bget?_eq_none`, `bget?_some_lt`, `bget?_none_iff`.

**`setAt` helpers (7):** `setAt_length`, `setAt_nil`, `setAt_zero`, `setAt_succ`,
`mem_setAt_of_mem`, `setAt_get?_self`, `setAt_get?_ne`.

**`bytes_set` (6):** `bset_some_iff`, `bset_eq_none_iff`, `bset_inv`, `bset_length`,
`bset_get?_self`, `bset_get?_ne`.

**`bytes_append` (6):** `bappendByte_none_iff`, `bappendByte_some_iff`,
`bappendByte_inv`, `bappendByte_length`, `bappendByte_get?_last`,
`bappendByte_get?_old`.

**`bytes_append_bytes` (5):** `bappendBytes_inv`, `bappendBytes_length`,
`bappendBytes_self_data`, `bappendBytes_get?_left`, `bappendBytes_get?_right`.

**`bytes_append_string` (3):** `bappendString_inv`, `bappendString_length`,
`bappendString_exact`.

**`bytes_slice` (3):** `bslice_some_iff`, `bslice_inv`, `bslice_length`.

**`bytes_copy` / `bytes_clear` (7):** `bcopy_inv`, `bcopy_data`, `bcopy_length`,
`bcopy_idempotent`, `bclear_inv`, `bclear_length`, `bclear_cap`.

**`bytes_truncate` / `bytes_fill` (6):** `btruncate_inv`, `btruncate_length`,
`btruncate_ge_data`, `bfill_some_iff`, `bfill_inv`, `bfill_length`.

**`bytes_equal` / `bytes_starts_with` / `bytes_repeat` (8):** `beq_true_iff`,
`beq_refl`, `startsWith_true_iff`, `startsWith_append`, `startsWith_nil`,
`brepeat_zero`, `brepeat_length`, `brepeat_bytes_lt`.

**`bytes_find` search model (5):** `matchPrefix_true_iff`, `matchAt_true_iff`,
`findSub_empty`, `findSub_some_lt`, `findSub_sound`.

**`bytes_append_char` / `bytes_map` (4):** `appendChar_ascii`,
`appendChar_length_bounds`, `appendChar_ascii_mem`, `bmap_inv`.

## Key laws

- **Invariant preservation:** every mutating operation preserves `Inv` when given a
  valid buffer (`bnew_inv`, `bfromString_inv`, `bset_inv`, `bappendByte_inv`,
  `bappendBytes_inv`, `bappendString_inv`, `bslice_inv`, `bcopy_inv`, `bclear_inv`,
  `btruncate_inv`, `bfill_inv`, `bmap_inv`).
- **Length equations:** `bappendByte_length` (+1), `bappendBytes_length` (sum),
  `bappendString_length` (+ text length), `bset_length` (unchanged),
  `bslice_length` (`stop - start`), `bcopy_length` (unchanged), `bfill_length`
  (unchanged), `brepeat_length` (`n * length`), `btruncate_length`
  (`min n length`).
- **Read-back:** after `bset` at `i`, `bget?` at `i` returns the written value and
  remains unchanged at other indices; append leaves old indices intact and puts
  the new byte at the old length; `bappendBytes` reads each half at its offset;
  `bappendByte_*` and `bappendBytes_*` give the exact old/new element laws.
- **Byte validity:** `bget?_some_lt` (any readable byte is `< 256`), `bappendString_inv`
  and `bfromString_inv` (mod-256 normalisation), `bfill_inv` (fill byte < 256),
  `brepeat_bytes_lt` (repeat keeps bytes < 256), `bmap_inv` (a byte-preserving
  transform keeps bytes < 256).
- **Search soundness:** `findSub_sound` — if `bytes_find(data, needle)` returns
  `some i`, then `i ≤ data.length` and `data.drop i = needle ++ rest` for some
  `rest`; `findSub_empty` — an empty needle matches at offset 0.
- **Equality and prefix:** `beq_true_iff` (bytes_equal true iff list equality),
  `startsWith_true_iff` (starts_with true iff prefix decomposition exists),
  `startsWith_append` / `startsWith_nil`.
- **UTF-8 encode branch:** `appendChar_ascii` (code ≤ 0x7F gives `[code]`),
  `appendChar_length_bounds` (1–4 bytes), `appendChar_ascii_mem`.

## Gaps / simplifications (honest)

- `x_builtin_bytes_*` C runtime bodies (`runtime_source.ml`) are not directly
  verified; the Lean model expresses their observable contracts over `Buf`.
- Panic paths (out-of-range index/value, bad slice bounds) are represented only as
  `Option.none`; process exit codes and error messages are not modelled.
- `bytes_find` completeness (if an occurrence exists, `findSub` returns the earliest
  offset) and `bytes_compare` lexicographic order laws are not proved; only search
  soundness/bounds and equality/prefix laws are.
- Higher-level derived functions in `bytes.x` (`bytes_find`'s use via `bytes_contains`/
  `bytes_index_*`, `bytes_trim_*`, `bytes_split*`, `bytes_replace*`, `bytes_fields`,
  `bytes_lines`, `bytes_to_lower/upper/title`, `bytes_cut*`, `bytes_count`,
  `bytes_append_ints`, `bytes_append_byte_times`, `bytes_index_rune`,
  `bytes_last_index*`, `bytes_contains_func/any`, `bytes_join`) are not modelled in
  this file; several are covered only where they reuse the primitives above.
- `bytes_to_string` UTF-8 validation is modelled separately by `StdlibUtf8.lean`.
- Aliasing (two handles to one buffer), concurrency, GC movement, allocation
  failure, capacity growth policy, and the runtime's NUL terminator byte are not
  modelled.
- Stage0-closure modules `os` and `testing` now have dedicated pure contract
  models in `StdlibOS.lean` (`ProofLedgerOS.md`, 29 theorems) and
  `StdlibTesting.lean` (`ProofLedgerTesting.md`, 37 theorems); their runtime
  FFI (`_runtime_os_*`) and panic abort (`_runtime_fail`) remain unmodelled.
  The closure modules `bytes` (this file), `floattext`, `unicode_data16`, `math`,
  `strings`, `errors`, `bigint`, `format`, `parse`, `lists`, `maps`, `path`,
  `unicode`, `io`, `filesystem`, `time`, `process`, `os`, and `testing` now have
  Lean models or partial models in the `Stdlib*.lean` set.
