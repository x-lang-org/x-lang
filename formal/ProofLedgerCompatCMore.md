# Proof Ledger: StdlibCompatCMore

**File:** `formal/XDesign/StdlibCompatCMore.lean`
**Namespace:** `XDesign.Stdlib.CompatCMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatCMore.lean
```
**Check result:** exit 0, no errors, no warnings. `grep -c '^theorem ' XDesign/StdlibCompatCMore.lean` reports 49 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on five representative theorems (a temporary copy outside the repository appended `#print axioms`; checked with the same command, exit 0) reports:
- `fenvxRound_all_modes`: no axioms
- `cfloat_runtime_is_snan_contract`: no axioms
- `stdint_conversions_identity`: no axioms
- `cstddefOffsetof_ok_of_valid`: `[propext, Classical.choice, Quot.sound]`
- `cis646DeMorgan_and`: `[propext, Classical.choice, Quot.sound]`

All reported axioms are subsets of `[propext, Classical.choice, Quot.sound]`. No existing files (including `formal/XDesign.lean`, `formal/README.md`, or existing ledgers) were modified; only the two files named in this task were created.

## Source under proof

All sources are under `stdlib/ext/compat-c/` (plus the `math`/`fenv` helpers they delegate to):

- `stdlib/ext/compat-c/fenvx.x` (48 lines) — module `fenvx`:
  - mode constants `FENVX_TONEARESTFROMZERO = 256`, `FENVX_DOWNWARD = 768`,
    `FENVX_TONEAREST = 0`, `FENVX_UPWARD = 1024`,
    `FENVX_TOWARDZERO = 3072` (lines 16–20);
  - `fenvx_round_mode(x, mode)` if-chain dispatch over those five codes to
    `math.round`, `math.round_ties_even`, `math.floor`, `math.ceil`,
    `math.trunc`, followed by `_runtime_fail` and `return x` (lines 25–43);
  - `fenvx_is_ties_away(mode)` (lines 46–48).
  - Related sources cited for mappings: `stdlib/ext/compat-c/fenv.x`
    classic constants `FENV_TONEAREST/DOWNWARD/UPWARD/TOWARDZERO`
    (lines 23–26), and `stdlib/core/math/math.x` `math_round_mode`
    selectors 0 = roundeven, 1 = floor, 2 = ceil, 3 = trunc, 4 = round
    (lines 1096–1110).
- `stdlib/ext/compat-c/cfloat.x` (56 lines) — module `cfloat`:
  - `CFLOAT_SNAN_BITS = 9218868437227405313`,
    `CFLOAT_NAN_BITS = 9221120237041090560` (lines 15–16);
  - `CFLOAT_SNAN`, `CFLOAT_NAN`, `CFLOAT_FLT_SNAN`, `CFLOAT_DBL_SNAN`,
    `CFLOAT_LDBL_SNAN` all `0.0 / 0.0` (lines 21–25);
  - getters `cfloat_snan`, `cfloat_nan`, `cfloat_flt_snan`,
    `cfloat_dbl_snan`, `cfloat_ldbl_snan` (lines 27–45);
  - `cfloat_is_snan(x)` delegates to `math.is_signaling(x)` (lines 49–51);
  - `cfloat_snan_bits()` returns `CFLOAT_SNAN_BITS` (lines 54–56).
  - Related source: `stdlib/core/math/math.x` `math_is_signaling` returns
    constant `false` because X canonicalises all NaNs (lines 1854–1858).
- `stdlib/ext/compat-c/cstddef.x` (128 lines) — module `cstddef`:
  - constants `CSTDDEF_VERSION = "C23"`, `CSTDDEF_MAX_ALIGN_SIZE = 16`,
    `CSTDDEF_MAX_ALIGNMENT = 8` (lines 24–26);
  - `MaxAlign` record (lines 19–22); `cstddef_max_align` (lines 29–31);
    `cstddef_alignof` (lines 35–37), `cstddef_alignof_value` (lines 39–41),
    `cstddef_alignof_integer` (lines 126–128);
  - `cstddef_offsetof(sizes, alignments, field_index)` (lines 46–82):
    index validation (47–49), length mismatch (50–52), prefix loop
    validating alignment power-of-two then size non-negative and padding
    (55–70), final field alignment check/alignment (71–81);
  - `cstddef_layout_size(sizes, alignments)` (lines 85–112): length check
    (86–88), alignment-only validation and max-alignment tracking plus
    field padding (92–106), tail padding to `max_align` (107–110); note it
    has no `size < 0` validation;
  - `cstddef_alignas(alignment)` (lines 118–123): only positive
    power-of-two validation (despite the comment's "at least the natural
    alignment" wording).
- `stdlib/ext/compat-c/ciso646.x` (55 lines) — module `ciso646`:
  `ciso646_bitand`/`bitor`/`bitxor`/`compl` (lines 19–33),
  `ciso646_not_eq` (lines 35–37), and the slot-updating
  `ciso646_and_eq`/`or_eq`/`xor_eq` (lines 39–55).
- `stdlib/ext/compat-c/stdint.x` (49 lines) — module `stdint`:
  28 type aliases to `integer` (lines 9–36), `STDINT_VERSION = "C23"`
  (line 38), and ten pass-through conversion functions
  (`stdint_int8` … `stdint_uintmax`, lines 40–49).

## Model conventions and assumptions

- **Integers.** X `integer` is modelled as Lean `Int` with unbounded
  precision. `%` uses `Int.tmod`, which matches C/X truncating remainder
  (result has the sign of the dividend). 64-bit signed arithmetic overflow
  panics and the signed bitwise evaluation on negative operands are
  abstracted (see gaps). `BitVec 64` is used for `ciso646` bitwise operators
  to model two's-complement 64-bit bit patterns directly.
- **Arrays/lists.** `[integer]` parameters are `List Int`; `Result<integer, Error>`
  is represented by `CstddefResult` (`ok Int` / `error CstddefErr`) where
  `CstddefErr` records only the error kind (`outOfRange` / `invalidInput`),
  not message strings or `Error` records. Bounds access uses `take`/`getD`;
  the error theorem shows out-of-range checks run before any access.
- **`fenvx` rounding.** The five `math` operations are parameters of an
  abstract `FenvxRoundImpl α` record rather than concretely computed IEEE
  rounding functions. `fenvx_round_mode` is modelled as decoding the mode
  (`fenvxOpOfMode`) and applying the matching operation (`FenvxOp.apply`);
  `_runtime_fail` is `none`. The source's concrete if-chain order is
  represented by the decode order (ties-away 256, nearest 0, down 768,
  up 1024, toward-zero 3072); distinctness of the codes makes the mapping
  unambiguous.
- **`cfloat` floats and bit patterns.** Bit-level predicates operate on
  `Nat` binary64 patterns: exponent `(b / 2^52) % 2048`, fraction
  `b % 2^52`, quiet bit `(b / 2^51) % 2`. `cfIsNaN`, `cfIsSignaling`,
  `cfIsQuietNaN` encode IEEE-754 NaN classification. Runtime `float` values
  are represented by `XFloat := Nat`; the runtime-canonicalised NaN is
  `cfloatCanonicalNaN = CFLOAT_NAN_BITS`. `cfloatIsSnan` delegates to the
  modelled `mathIsSignaling`, which is constantly `false`, faithfully
  mirroring `math.x:1854-1858` rather than the `cfloat.x` header comment
  claiming detection.
- **`cstddef` alignment.** `alignUp off align` follows the source:
  `r := off.tmod align; if r = 0 then off else off + (align - r)`. The
  source power-of-two test `align <= 0 or (align & (align - 1)) != 0` is
  modelled as `isPow2Pos a := 0 < a ∧ Nat.land a.toNat (a.toNat - 1) = 0`,
  which is exact on positive values and false on non-positive values.
  `fieldsValid` captures the `offsetof` prefix validation (positive
  power-of-two alignment and non-negative size); `layoutValid` captures the
  `layout_size` alignment-only validation (lengths equal, alignments
  positive powers of two). Error ordering is modelled: `offsetof` checks
  index range before length mismatch, then prefix fields, then final field
  alignment; `layout_size` checks length mismatch, then alignments.
- **`ciso646` mutable slot.** The source `slot: [integer]` is mutated at
  index 0 and the new value returned. The model treats the input as the
  current `slot[0]` value (`BitVec 64`) and returns the updated value; array
  identity/sharing and out-of-bounds index 0 are not modelled.
  `cis646NotEq` is generic over `[DecidableEq α]`.
- **`stdint` aliases.** All aliases are plain `integer`; the ten wrappers are
  modelled as `Int → Int` identity functions. No width/range truncation is
  inserted because the source performs none.

## Theorem list (49)

**`fenvx.x` (10):**
- Decode/mapping (6): `fenvxOpOfMode_code`, `fenvxOpOfMode_some_code`,
  `fenvxOpOfMode_some_iff`, `fenvxOpOfMode_none_iff`,
  `fenvx_mode_mappings`, `fenvx_is_ties_away_spec`.
- Rounding dispatch (4): `fenvxRound_all_modes`, `fenvxRound_unknown`,
  `fenvxRound_none_iff`, `fenvxRound_of_op`.

**`cfloat.x` (9):**
- Bit-pattern specifications (4): `cfloat_snan_bits_spec`,
  `cfloat_nan_bits_spec`, `cfloat_snan_nan_distinct`,
  `cfloat_snan_bits_accessor`.
- Classification laws (3): `cfIsSignaling_imp_isNaN`,
  `cfIsSignaling_not_quiet`, `cfIsNaN_cases`.
- Runtime predicate and sentinels (2): `cfloat_runtime_is_snan_contract`,
  `cfloat_sentinels_and_getters`.

**`cstddef.x` (18):**
- Alignment and prefix helpers (7): `isPow2Pos_pos`,
  `alignUp_eq_self_iff`, `alignUp_tmod_self`, `alignUp_bounds`,
  `fieldsValid_cons`, `offsetofLoop_some_iff`, `foldOffset_nonneg`.
- `offsetof` contracts and examples (3): `cstddefOffsetof_error_cases`,
  `cstddefOffsetof_ok_of_valid`, `cstddefOffsetof_examples`.
- `layout_size` contracts and examples (6): `layoutLoop_some_iff`,
  `cstddefLayoutSize_length_mismatch`, `cstddefLayoutSize_invalid_align`,
  `cstddefLayoutSize_ok_of_valid`, `cstddefLayoutSize_single_contract`,
  `cstddefLayoutSize_examples`.
- `alignas` and constants/alignof (2): `cstddefAlignas_spec`,
  `cstddef_constants_and_alignof`.

**`ciso646.x` (8):**
- `cis646NotEq_true_iff`, `cis646NotEq_refl`, `cis646_eq_aliases`,
  `cis646_boolean_idempotents`, `cis646XorEq_twice`,
  `cis646Compl_involutive`, `cis646DeMorgan_and`, `cis646_examples`.

**`stdint.x` (4):**
- `stdint_conversions_identity`, `stdint_no_truncation_examples`,
  `stdint_int8_injective`, `stdint_version`.

## Key laws

- **`fenvx` mode decoding and dispatch:** every operation code decodes to
  itself (`fenvxOpOfMode_code`), successful decode is equivalent to mode
  equality (`fenvxOpOfMode_some_iff`), and failure is exactly membership
  outside the five constants (`fenvxOpOfMode_none_iff`). All five constants
  dispatch to their corresponding operation (`fenvxRound_all_modes`), and
  an arbitrary recognised mode applies its decoded operation
  (`fenvxRound_of_op`); unrecognised modes return `none`
  (`fenvxRound_unknown`, `fenvxRound_none_iff`). `fenvx_mode_mappings`
  proves the classic `fenv` equality table (0/768/1024/3072), code ordering
  (`0 < 256 < 768 < 1024 < 3072`, hence all constants distinct), and the
  `math.round_mode` selector table (4/0/1/2/3).
  `fenvx_is_ties_away_spec` characterises `fenvx_is_ties_away` as exactly
  mode 256 / decoded `tiesAway`.
- **`cfloat` binary64 NaN classification:** `CFLOAT_SNAN_BITS` is
  `0x7FF0000000000001` with exponent 2047, fraction 1, quiet bit 0, and is
  signaling and NaN (`cfloat_snan_bits_spec`); `CFLOAT_NAN_BITS` is
  `0x7FF8000000000000` with exponent 2047, fraction `2^51`, quiet bit 1,
  and is quiet NaN, not signaling (`cfloat_nan_bits_spec`); the two patterns
  differ (`cfloat_snan_nan_distinct`). Signaling implies NaN
  (`cfIsSignaling_imp_isNaN`), excludes quiet NaN
  (`cfIsSignaling_not_quiet`), and every NaN is signaling or quiet
  (`cfIsNaN_cases`). The accessor returns the signaling pattern
  (`cfloat_snan_bits_accessor`). At runtime all five sentinels and getters
  are the canonical quiet NaN (`cfloat_sentinels_and_getters`), and
  `cfloat_is_snan` is false for every value, including `CFLOAT_SNAN_BITS`
  (`cfloat_runtime_is_snan_contract`) — the bit-level and runtime
  predicates intentionally disagree and both facts are proved.
- **`cstddef` alignment and layout:** `alignUp` leaves an offset unchanged
  exactly when it is already aligned (`alignUp_eq_self_iff`), always
  produces a value aligned to the modulus (`alignUp_tmod_self`), and for
  non-negative offsets lies in `[off, off + align)` (`alignUp_bounds`).
  Valid field prefixes are inductive (`fieldsValid_cons`); the offset loop
  succeeds iff the prefix is valid and returns the folded offset
  (`offsetofLoop_some_iff`); folding valid prefixes preserves
  non-negativity (`foldOffset_nonneg`). The `offsetof` error theorem proves
  out-of-range precedence, length mismatch, and invalid prefix errors
  (`cstddefOffsetof_error_cases`); the success theorem gives the exact
  folded-and-final-aligned value under valid prefix/final alignment
  (`cstddefOffsetof_ok_of_valid`); examples cover padding, zero alignment,
  non-power-of-two rejection, negative-size rejection, out-of-range and
  length mismatch (`cstddefOffsetof_examples`). For `layout_size`,
  `layoutLoop_some_iff` characterises success, length mismatch and invalid
  alignment fail (`cstddefLayoutSize_length_mismatch`,
  `cstddefLayoutSize_invalid_align`), valid layouts return the folded size
  (`cstddefLayoutSize_ok_of_valid`), and a single field gives exactly
  `alignUp s a` with bounds `s ≤ v`, `v % a = 0`, `v < s + a`
  (`cstddefLayoutSize_single_contract`). `cstddefAlignas_spec` proves
  `alignas` succeeds iff the argument is a positive power of two and shows
  `alignas 1` is accepted; `cstddef_constants_and_alignof` proves 16/8/
  `"C23"`, `max_align` 16/8, and all `alignof` forms return 8.
- **`ciso646` operator aliases:** `not_eq` is true iff inequality and false
  on equal values; the three compound assignments equal the corresponding
  bitwise operations (`and_eq`/`bitor`/`xor`); `and_eq` and `or_eq` are
  idempotent; `xor_eq` twice with the same value restores the slot;
  `compl` is involutive; De Morgan's law holds for the modelled bitwise
  operators; concrete bitwise examples match.
- **`stdint` pass-throughs:** all ten wrappers return their argument
  unchanged (`stdint_conversions_identity`), values outside nominal widths
  are not truncated or rejected (`stdint_no_truncation_examples`),
  `stdint_int8` is injective (`stdint_int8_injective`), and
  `STDINT_VERSION = "C23"`.

## Honest gaps and limitations

- **Runtime FFI / platform behaviour not modelled.** `fenvx.x`'s actual
  floating-point rounding results depend on `math.round`, `math.floor`,
  `math.ceil`, `math.trunc`, `math.round_ties_even`; these are abstract
  parameters. The platform FPU environment and `fenv.x` platform translation
  are out of scope. `fenvx_round_mode`'s `_runtime_fail` panic is modelled
  as `none`; the source's trailing `return x` after the fail is unreachable
  and not separately modelled. Note the source comment at `fenvx.x:22-24`
  says the classic directions delegate to `math.round_mode`, while the code
  at lines 29–39 calls the individual `math.*` functions directly; the model
  follows the code and separately proves the numeric selector mapping to
  `math.round_mode` (`fenvx_mode_mappings`).
- **`cfloat.x` has NaN sentinels only.** Contrary to a generic `<float.h>`
  expectation, this source defines no `FLT_MAX`/`DBL_MAX`/exponent limits or
  limit accessors; only the two NaN bit patterns, five NaN constants, five
  getters, `cfloat_is_snan`, and `cfloat_snan_bits` are present and modelled.
- **`cfloat_is_snan` always false at runtime.** `cfloat.x:49-51` calls
  `math.is_signaling`, and `math.x:1854-1858` returns `false` because X
  canonicalises NaN to a quiet NaN at creation. Thus the modeled runtime
  predicate is constant false even though `CFLOAT_SNAN_BITS` satisfies the
  bit-level signaling predicate. Signaling-NaN payload preservation,
  arithmetic NaN production, and float bit conversions are not modelled;
  the five sentinels' `0.0 / 0.0` initialisers are abstracted to the
  canonical quiet NaN pattern `CFLOAT_NAN_BITS`.
- **`cstddef` integer width, errors, and source quirks.** `Int` is unbounded,
  so 64-bit signed overflow panics (and the exact machine semantics of
  bitwise operations on negative `integer`s) are abstracted; the power-of-two
  test is modelled via `Nat.land` only after the positive check, matching
  the source short-circuit. Error `Error` values/messages and
  `errors.new` are reduced to two kinds. The model preserves two source
  asymmetries: (1) `cstddef_layout_size` does not check `sizes[i] < 0`
  (proved by `cstddefLayoutSize_examples`: `layout_size [-1] [1] = ok (-1)`),
  whereas `cstddef_offsetof` rejects negative prefix sizes; (2)
  `cstddef_alignas`'s comment claims a minimum natural alignment, but the
  implementation only checks a non-zero power of two (proved by
  `cstddefAlignas_spec`: `alignas 1 = ok 1`). `cstddef_offsetof`'s final
  field alignment is only validated/checked when positive; if it is
  non-positive the offset is returned unaligned (modelled exactly). Type
  aliases `SizeT`/`PtrdiffT` are not type-level models (both are `integer`),
  and `unreachable` is only mentioned in the module header comment (no
  definition in the file). Actual runtime allocation alignment is not
  modelled.
- **`ciso646` slot aliasing.** The single-element mutable array `slot` is
  collapsed to its current element value; pointer/array identity, aliasing
  with other handles, and out-of-bounds index 0 are not modelled.
- **`stdint` limits are absent from the source.** `stdint.x` contains only
  type aliases, `STDINT_VERSION`, and ten identity wrappers; there are no
  `INT8_MAX`/`UINT8_MAX`-style limit constants or accessors to model. The
  aliases all denote the same 64-bit `integer`; range enforcement, typed
  truncation/wrapping, and alias distinction are not modelled (and are
  disproved by `stdint_no_truncation_examples`).

## Difficulties encountered

- Lean core only: no `List.set`, no `split_ifs`, no Mathlib. Conditional
  reasoning used explicit `by_cases` with `rw [ite_eq_left]`/`ite_eq_right`
  (and specific condition hypotheses), and `Nat`/`Int` arithmetic used
  `omega` and `Int.tmod` decomposition lemmas (`Int.tdiv_mul_add_tmod`).
- Rewriting `Int.tmod` alignment identities required avoiding self-rewrite
  of `off` inside `off.tmod align`; an explicit `congrArg` decomposition
  was used in `alignUp_tmod_self`.
- `=` binds tighter than `&&`, so definitional equations that place `&&`
  on the right of `=` need parentheses (found while stating
  `fieldsValid_cons`/`layoutLoop_some_iff`).
- Rewriting a loop result inside a `match`/`let` needed direct unfolding
  with `dsimp only` at the offsetof completion step, and rewrite counts
  needed care where the same `if` condition appeared on both sides of the
  `offsetof` success equation.
- `ciso646` BitVec proofs used `ext i` with `BitVec.getElem_and/or/xor/not`
  and `Bool` algebra; the `xor_eq` twice law required `BitVec.xor_assoc`.
