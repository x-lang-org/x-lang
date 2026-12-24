/-
  XDesign.StdlibArchMoreE
  -----------------------
  Additional Lean 4 contract models (core/Init only, no Mathlib) for selected
  pure function families in X's `stdlib/ext/arch` capability modules that were
  not modelled by `StdlibExtMop.lean`, `StdlibArchMore.lean`,
  `StdlibArchMoreB.lean`, `StdlibArchMoreC.lean`, or `StdlibArchMoreD.lean`
  (see `formal/ProofLedgerArchMoreE.md`):

  * `arch.x`      — `arch_r2_rotl8` immediate rotate-left-8 helper and
                    `arch_sat_add_u64` / `arch_sat_sub_u64` unsigned 64-bit
                    saturating arithmetic.
  * `loongv.x`    — ternary integer engine `loongv_i_tern`, 8-bit bit-select
                    `loongv_bitsel`.
  * `aarch64.x`   — SVE index constructor (`index`), predicate XOR
                    (`peor`), predicate zero (`pred_zero`), and the byte table
                    lookup `vtbl` (the helper used by `sve_tbl`).
  * `armv.x`      — DSP bit-select `dsp_sel` (actually a bytewise OR) and
                    32-bit signed saturating add `dsp_qadd`.
  * `powerpc.x` / `powerpc64.x` — merge-high/low lane interleave
                    (`merge_half`) and element insert (`vec_insert`).
  * `s390x.x`     — vector immediate splats (`vec_splat_s*/u*`), element
                    reverse (`vec_reve`), element extract/insert.
  * `riscv32.x` / `riscv64.x` — halfword/byte swaps (`swap16`, `swap8`) and
                    the 64-bit halfword-swap chunk loop.
  * `hexagonv.x`  — predicate bit tests (`p_bitsset`, `p_bitsclr`,
                    `p_tstbit`).
  * `x86half.x`   — half lane resize (`resize_half`), `si_dwords` packing,
                    AES `rotword` and `rcon` table lookup.

  Conventions
  * Lane/bit patterns are `Nat` low-bit values (`uxW v w = v % 2^w`) for the
    unsigned width-selected helpers.  Signed 32-bit interpretations where
    used are `Int`; signedness details are stated in the ledger.
  * Vectors are `List Nat`; binary/triple lane operations stop at the shortest
    list, matching the source `while i < a.length() and ...` loops.
  * Fixed-count loops are modelled structurally or with `List.range` maps.
    The file stays in core/Init: every proof is a kernel proof, condition
    splits use explicit `by_cases` with `ite_eq_left`/`ite_eq_right`, and no
    proof escapes or custom assumptions are used.
  * Out-of-range source array accesses are treated only where the source has a
    defensive fallback; panic/trap paths are not modelled.
-/
import Init

namespace XDesign.Stdlib.ArchMoreE

-- ===========================================================================
-- 0. Shared low-bit and triple-zip helpers
-- ===========================================================================

/-- Unsigned low-`w`-bit truncation (`arch.ux`). -/
def uxW (v w : Nat) : Nat := v % 2 ^ w

theorem uxW_lt (v w : Nat) : uxW v w < 2 ^ w := by
  unfold uxW
  exact Nat.mod_lt v (Nat.two_pow_pos w)

/-- Three-list zip that stops at the shortest list (source `while i < len a and
i < len b and i < len c` loops). -/
def zip3 (f : Nat → Nat → Nat → Nat) (a b c : List Nat) : List Nat :=
  List.zipWith (fun x yz => f x yz.1 yz.2) a
    (List.zipWith (fun y z => (y, z)) b c)

theorem zip3_length (f : Nat → Nat → Nat → Nat) (a b c : List Nat) :
    (zip3 f a b c).length = min a.length (min b.length c.length) := by
  unfold zip3
  rw [List.length_zipWith, List.length_zipWith]

theorem zip3_get? (f : Nat → Nat → Nat → Nat) (a b c : List Nat) (i : Nat)
    (h : i < min a.length (min b.length c.length)) :
    (zip3 f a b c)[i]? =
      some (f (a.getD i 0) (b.getD i 0) (c.getD i 0)) := by
  unfold zip3
  rw [List.getElem?_zipWith]
  have ha : i < a.length := Nat.lt_of_lt_of_le h (Nat.min_le_left _ _)
  have hbc : i < min b.length c.length :=
    Nat.lt_of_lt_of_le h (Nat.min_le_right _ _)
  have hb : i < b.length := Nat.lt_of_lt_of_le hbc (Nat.min_le_left _ _)
  have hc : i < c.length := Nat.lt_of_lt_of_le hbc (Nat.min_le_right _ _)
  rw [List.getElem?_eq_getElem ha, List.getElem?_zipWith,
      List.getElem?_eq_getElem hb, List.getElem?_eq_getElem hc]
  simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
    List.getElem?_eq_getElem hb, List.getElem?_eq_getElem hc]

theorem zip3_mem_lt (f : Nat → Nat → Nat → Nat) (B : Nat)
    (a b c : List Nat) (hf : ∀ x y z, f x y z < B) :
    ∀ z ∈ zip3 f a b c, z < B := by
  intro z hz
  rw [List.mem_iff_getElem?] at hz
  obtain ⟨i, hi⟩ := hz
  by_cases h : i < min a.length (min b.length c.length)
  · rw [zip3_get? f a b c i h] at hi
    injection hi with hi
    rw [← hi]
    exact hf _ _ _
  · have hlen : (zip3 f a b c).length ≤ i := by
      rw [zip3_length]
      omega
    rw [List.getElem?_eq_none_iff.mpr hlen] at hi
    contradiction

-- ===========================================================================
-- 1. arch.x — rotl8 immediate helper and unsigned 64-bit saturating ops
-- ===========================================================================

/-- `arch_r2_rotl8(x, n)` for `0 ≤ n ≤ 8`.  For `n > 8` the source's
`v >> (8 - n)` uses a negative shift that is not modelled here (returns 0). -/
def archRotl8 (x n : Nat) : Nat :=
  if n = 0 then uxW x 8
  else if n < 8 then
    uxW (uxW x 8 * 2 ^ n + uxW x 8 / 2 ^ (8 - n)) 8
  else if n = 8 then uxW x 8
  else 0

theorem archRotl8_laws (x : Nat) :
    archRotl8 x 0 = uxW x 8 ∧ archRotl8 x 8 = uxW x 8 ∧
      ∀ n, archRotl8 x n < 2 ^ 8 := by
  constructor
  · unfold archRotl8
    rw [ite_eq_left rfl]
  · constructor
    · unfold archRotl8
      have h0 : ¬ (8 = 0) := by decide
      have hlt : ¬ (8 < 8) := by decide
      rw [ite_eq_right h0, ite_eq_right hlt, ite_eq_left rfl]
    · intro n
      unfold archRotl8
      by_cases h0 : n = 0
      · rw [ite_eq_left h0]
        exact uxW_lt x 8
      · rw [ite_eq_right h0]
        by_cases h1 : n < 8
        · rw [ite_eq_left h1]
          exact uxW_lt _ 8
        · rw [ite_eq_right h1]
          by_cases h2 : n = 8
          · rw [ite_eq_left h2]
            exact uxW_lt x 8
          · rw [ite_eq_right h2]
            decide

/-- `arch_sat_add_u64(x, y)`: low 64-bit sum; overflow (`lo < x`) yields
the all-ones pattern `-1` (represented as `2^64 - 1`). -/
def archSatAddU64 (x y : Nat) : Nat :=
  if uxW (x + y) 64 < uxW x 64 then 2 ^ 64 - 1 else uxW (x + y) 64

/-- `arch_sat_sub_u64(x, y)`: underflow (`x < y`) yields 0. -/
def archSatSubU64 (x y : Nat) : Nat :=
  if uxW x 64 < uxW y 64 then 0 else uxW (x - y) 64

theorem archSatU64_bounds (x y : Nat) :
    archSatAddU64 x y < 2 ^ 64 ∧ archSatSubU64 x y < 2 ^ 64 := by
  constructor
  · unfold archSatAddU64
    by_cases h : uxW (x + y) 64 < uxW x 64
    · rw [ite_eq_left h]
      have hp : 0 < 2 ^ 64 := Nat.two_pow_pos 64
      omega
    · rw [ite_eq_right h]
      exact uxW_lt (x + y) 64
  · unfold archSatSubU64
    by_cases h : uxW x 64 < uxW y 64
    · rw [ite_eq_left h]
      have hp : 0 < 2 ^ 64 := Nat.two_pow_pos 64
      omega
    · rw [ite_eq_right h]
      exact uxW_lt (x - y) 64

theorem archSatU64_identities (x : Nat) :
    archSatAddU64 x 0 = uxW x 64 ∧ archSatSubU64 x x = 0 := by
  constructor
  · unfold archSatAddU64
    have h : ¬ (uxW (x + 0) 64 < uxW x 64) := by
      rw [Nat.add_zero]
      exact Nat.lt_irrefl _
    rw [ite_eq_right h, Nat.add_zero]
  · unfold archSatSubU64
    have h : ¬ (uxW x 64 < uxW x 64) := Nat.lt_irrefl _
    rw [ite_eq_right h, Nat.sub_self, uxW]

-- ===========================================================================
-- 2. loongv.x — ternary integer engine and 8-bit bit-select
-- ===========================================================================

/-- Lane of `loongv_i_tern`: `a + (b * c)` for opcode 1 (`LOONGV_BIN_ADD`),
otherwise `a - (b * c)`, all reduced to `w` bits.  For standard widths
8/16/32/64 this agrees with the source's `arch.umul(..., 64)` then
`arch.uadd/usub(..., w)` followed by `arch.ux(..., w)`. -/
def loongvITernLane (a b c op w : Nat) : Nat :=
  if op = 1 then
    uxW (a + uxW (b * c) w) w
  else
    uxW (a + 2 ^ w - uxW (b * c) w) w

def loongvITern (a b c : List Nat) (op w : Nat) : List Nat :=
  zip3 (fun x y z => loongvITernLane x y z op w) a b c

theorem loongvITern_shape (a b c : List Nat) (op w : Nat) :
    (loongvITern a b c op w).length =
        min a.length (min b.length c.length) ∧
      ∀ z ∈ loongvITern a b c op w, z < 2 ^ w := by
  constructor
  · unfold loongvITern
    exact zip3_length _ a b c
  · unfold loongvITern
    apply zip3_mem_lt
    intro x y z
    unfold loongvITernLane
    by_cases h : op = 1
    · rw [ite_eq_left h]
      exact uxW_lt _ w
    · rw [ite_eq_right h]
      exact uxW_lt _ w

theorem loongvITern_get? (a b c : List Nat) (op w i : Nat)
    (h : i < min a.length (min b.length c.length)) :
    (loongvITern a b c op w)[i]? =
      some (loongvITernLane (a.getD i 0) (b.getD i 0) (c.getD i 0) op w) := by
  unfold loongvITern
  exact zip3_get? _ a b c i h

theorem loongvITern_lane_add_sub (x y z op w : Nat) :
    (op = 1 → loongvITernLane x y z op w = uxW (x + uxW (y * z) w) w) ∧
    (op ≠ 1 → loongvITernLane x y z op w =
      uxW (x + 2 ^ w - uxW (y * z) w) w) := by
  constructor
  · intro h
    unfold loongvITernLane
    rw [ite_eq_left h]
  · intro h
    unfold loongvITernLane
    rw [ite_eq_right h]

/-- `loongv_bitsel` lane: `(b & c) | (a & ~c)` on 8-bit lanes. -/
def loongvBitselLane (a b c : Nat) : Nat :=
  ((uxW b 8) &&& (uxW c 8)) ||| ((uxW a 8) &&& (255 ^^^ (uxW c 8)))

def loongvBitsel (a b c : List Nat) : List Nat :=
  zip3 (fun x y z => loongvBitselLane x y z) a b c

theorem loongvBitsel_shape (a b c : List Nat) :
    (loongvBitsel a b c).length = min a.length (min b.length c.length) ∧
      ∀ z ∈ loongvBitsel a b c, z < 2 ^ 8 := by
  have hlane : ∀ x y z : Nat, loongvBitselLane x y z < 2 ^ 8 := by
    intro x y z
    unfold loongvBitselLane
    have ha := uxW_lt x 8
    have hb := uxW_lt y 8
    have hc := uxW_lt z 8
    have hxor : (255 ^^^ uxW z 8) < 2 ^ 8 := by
      apply Nat.xor_lt_two_pow
      · decide
      · exact hc
    have hleft : ((uxW y 8) &&& (uxW z 8)) < 2 ^ 8 :=
      Nat.and_lt_two_pow _ hc
    have hright : ((uxW x 8) &&& (255 ^^^ uxW z 8)) < 2 ^ 8 :=
      Nat.and_lt_two_pow _ hxor
    exact Nat.or_lt_two_pow hleft hright
  constructor
  · unfold loongvBitsel
    exact zip3_length _ a b c
  · unfold loongvBitsel
    apply zip3_mem_lt
    exact hlane

theorem loongvBitselLane_extremes (a b : Nat) :
    loongvBitselLane a b 0 = uxW a 8 ∧
      loongvBitselLane a b 255 = uxW b 8 := by
  have hc0 : uxW 0 8 = 0 := by decide
  have hc255 : uxW 255 8 = 255 := by decide
  have hmask : 255 = 2 ^ 8 - 1 := by decide
  constructor
  · unfold loongvBitselLane
    rw [hc0]
    have hland0 : (uxW b 8) &&& 0 = 0 := Nat.and_zero _
    have hxor : (255 ^^^ 0) = 255 := Nat.xor_zero 255
    have hlanda : ((uxW a 8) &&& 255) = uxW a 8 := by
      rw [hmask]
      rw [Nat.and_two_pow_sub_one_eq_mod]
      rw [uxW, Nat.mod_mod]
    rw [hland0, hxor, hlanda, Nat.zero_or]
  · unfold loongvBitselLane
    rw [hc255]
    have hlandb : ((uxW b 8) &&& 255) = uxW b 8 := by
      rw [hmask]
      rw [Nat.and_two_pow_sub_one_eq_mod]
      rw [uxW, Nat.mod_mod]
    have hxor : (255 ^^^ 255) = 0 := Nat.xor_self 255
    have hlanda : (uxW a 8) &&& 0 = 0 := Nat.and_zero _
    rw [hlandb, hxor, hlanda, Nat.or_zero]

-- ===========================================================================
-- 3. aarch64.x — index, predicate constructors/Peor, pred_zero, vtbl lookup
-- ===========================================================================

/-- `aarch64_index(start, step, lanes)`: `[start, start+step, ...]`. -/
def a64Index (start step lanes : Nat) : List Nat :=
  (List.range lanes).map (fun i => start + i * step)

theorem a64Index_spec (start step n i : Nat) :
    (a64Index start step n).length = n ∧
      (i < n → (a64Index start step n)[i]? = some (start + i * step)) := by
  constructor
  · unfold a64Index
    rw [List.length_map, List.length_range]
  · intro h
    unfold a64Index
    rw [List.getElem?_map, List.getElem?_range h]
    rfl

/-- `aarch64_peor`: predicate XOR, stopping at the shorter predicate. -/
def a64Peor : List Bool → List Bool → List Bool
  | a :: as, b :: bs => Bool.xor a b :: a64Peor as bs
  | _, _ => []

theorem a64Peor_laws (a b : List Bool) :
    (a64Peor a b).length = min a.length b.length ∧
      a64Peor a b = a64Peor b a := by
  constructor
  · induction a generalizing b with
    | nil => cases b <;> rfl
    | cons x xs ih =>
      cases b with
      | nil => rfl
      | cons y ys =>
        unfold a64Peor
        simp only [List.length_cons]
        rw [ih ys]
        omega
  · induction a generalizing b with
    | nil => cases b <;> rfl
    | cons x xs ih =>
      cases b with
      | nil => rfl
      | cons y ys =>
        unfold a64Peor
        rw [Bool.xor_comm y x, ih ys]

/-- `aarch64_pred_zero(p, a)`: keep `a[i]` where `p[i]` is true, else 0. -/
def a64PredZero : List Bool → List Nat → List Nat
  | p :: ps, x :: xs => (if p then x else 0) :: a64PredZero ps xs
  | _, _ => []

theorem a64PredZero_laws (p : List Bool) (a : List Nat) :
    (a64PredZero p a).length = min p.length a.length ∧
      a64PredZero (List.replicate a.length true) a = a := by
  constructor
  · induction p generalizing a with
    | nil => rfl
    | cons pb ps ih =>
      cases a with
      | nil => rfl
      | cons x xs =>
        unfold a64PredZero
        simp only [List.length_cons]
        rw [ih xs]
        omega
  · induction a with
    | nil => rfl
    | cons x xs ih =>
      have hlen : (x :: xs).length = xs.length + 1 := rfl
      rw [hlen, List.replicate_succ]
      unfold a64PredZero
      rw [ite_eq_left rfl, ih]

/-- `aarch64_vtbl` lane: index is low 8 bits; in-range selects low byte of the
table entry, out-of-range (or beyond `ntab * 16`) yields 0. -/
def a64VtblLane (tables : List Nat) (x ntab : Nat) : Nat :=
  let s := uxW x 8
  if s < ntab * 16 ∧ s < tables.length then uxW (tables.getD s 0) 8 else 0

def a64Vtbl (tables idx : List Nat) (ntab : Nat) : List Nat :=
  idx.map (fun x => a64VtblLane tables x ntab)

theorem a64Vtbl_shape (tables idx : List Nat) (ntab : Nat) :
    (a64Vtbl tables idx ntab).length = idx.length ∧
      ∀ z ∈ a64Vtbl tables idx ntab, z < 2 ^ 8 := by
  constructor
  · unfold a64Vtbl
    rw [List.length_map]
  · intro z hz
    unfold a64Vtbl at hz
    rw [List.mem_map] at hz
    obtain ⟨x, _, hx⟩ := hz
    rw [← hx]
    unfold a64VtblLane
    by_cases h : uxW x 8 < ntab * 16 ∧ uxW x 8 < tables.length
    · rw [ite_eq_left h]
      exact uxW_lt _ 8
    · rw [ite_eq_right h]
      decide

theorem a64Vtbl_spec (tables : List Nat) (x ntab : Nat) :
    (uxW x 8 < ntab * 16 ∧ uxW x 8 < tables.length →
      a64VtblLane tables x ntab = uxW (tables.getD (uxW x 8) 0) 8) ∧
    (¬ (uxW x 8 < ntab * 16 ∧ uxW x 8 < tables.length) →
      a64VtblLane tables x ntab = 0) := by
  constructor
  · intro h
    unfold a64VtblLane
    rw [ite_eq_left h]
  · intro h
    unfold a64VtblLane
    rw [ite_eq_right h]

-- ===========================================================================
-- 4. armv.x — DSP bit-select (bytewise OR) and 32-bit saturating add
-- ===========================================================================

/-- `armv_dsp_sel` lane.  Despite the name and the unused `k % 2` local in the
source, each output bit is set iff the corresponding bit of `x` or `y` is set:
the result is the bytewise OR of the low 8-bit lanes. -/
def armvDspSelLane (x y : Nat) : Nat := (uxW x 8) ||| (uxW y 8)

def armvDspSel : List Nat → List Nat → List Nat
  | x :: xs, y :: ys => armvDspSelLane x y :: armvDspSel xs ys
  | _, _ => []

theorem armvDspSel_laws (a b : List Nat) :
    (armvDspSel a b).length = min a.length b.length ∧
      armvDspSel a b = armvDspSel b a := by
  constructor
  · induction a generalizing b with
    | nil => cases b <;> rfl
    | cons x xs ih =>
      cases b with
      | nil => rfl
      | cons y ys =>
        unfold armvDspSel
        simp only [List.length_cons]
        rw [ih ys]
        omega
  · induction a generalizing b with
    | nil => cases b <;> rfl
    | cons x xs ih =>
      cases b with
      | nil => rfl
      | cons y ys =>
        unfold armvDspSel armvDspSelLane
        rw [Nat.or_comm (uxW x 8) (uxW y 8), ih ys]

/-- Signed 32-bit interpretation of a lane bit pattern (`arch.sx(_, 32)`). -/
def armvSx32 (v : Nat) : Int :=
  if v % 4294967296 < 2147483648 then ((v % 4294967296 : Nat) : Int)
  else ((v % 4294967296 : Nat) : Int) - 4294967296

/-- Signed saturating conversion to the 32-bit range (`arch.sat_s(_, 32)`). -/
def armvSatS32 (z : Int) : Int :=
  if z > 2147483647 then 2147483647
  else if z < -2147483648 then -2147483648
  else z

def armvQadd (a b : Nat) : Int := armvSatS32 (armvSx32 a + armvSx32 b)

theorem armvQadd_bounds (a b : Nat) :
    -2147483648 ≤ armvQadd a b ∧ armvQadd a b ≤ 2147483647 := by
  have hsx : ∀ x : Nat,
      -2147483648 ≤ armvSx32 x ∧ armvSx32 x ≤ 2147483647 := by
    intro x
    unfold armvSx32
    have hx : x % 4294967296 < 4294967296 :=
      Nat.mod_lt x (by decide)
    by_cases h : x % 4294967296 < 2147483648
    · rw [ite_eq_left h]
      constructor <;> omega
    · rw [ite_eq_right h]
      constructor <;> omega
  have ha := hsx a
  have hb := hsx b
  unfold armvQadd armvSatS32
  by_cases h1 : armvSx32 a + armvSx32 b > 2147483647
  · rw [ite_eq_left h1]
    constructor <;> omega
  · rw [ite_eq_right h1]
    by_cases h2 : armvSx32 a + armvSx32 b < -2147483648
    · rw [ite_eq_left h2]
      constructor <;> omega
    · rw [ite_eq_right h2]
      omega

theorem armvQadd_sat_hi (a b : Nat)
    (h : armvSx32 a + armvSx32 b > 2147483647) :
    armvQadd a b = 2147483647 := by
  unfold armvQadd armvSatS32
  rw [ite_eq_left h]

-- ===========================================================================
-- 5. powerpc.x / powerpc64.x — merge_half and vec_insert
-- ===========================================================================

/-- Recursive merge helper: emits `a[off+t], b[off+t]` for `t = 0..k-1`. -/
def ppcMergeHalfAux : Nat → List Nat → List Nat → Nat → List Nat
  | 0, _, _, _ => []
  | k + 1, a, b, off =>
      a.getD off 0 :: b.getD off 0 :: ppcMergeHalfAux k a b (off + 1)

/-- `powerpc_merge_half(a, b, high)`: interleave the low (`high = false`) or
high (`high = true`) halves of `a` and `b`, using `n = a.length / 2`. -/
def ppcMergeHalf (a b : List Nat) (high : Bool) : List Nat :=
  ppcMergeHalfAux (a.length / 2) a b (if high then 0 else a.length / 2)

theorem ppcMergeHalf_length (a b : List Nat) (high : Bool) :
    (ppcMergeHalf a b high).length = 2 * (a.length / 2) := by
  have haux : ∀ (k : Nat) (a b : List Nat) (off : Nat),
      (ppcMergeHalfAux k a b off).length = 2 * k := by
    intro k
    induction k with
    | zero =>
      intro a b off
      rfl
    | succ k ih =>
      intro a b off
      unfold ppcMergeHalfAux
      simp only [List.length_cons]
      rw [ih a b (off + 1)]
      omega
  unfold ppcMergeHalf
  exact haux (a.length / 2) a b _

theorem ppcMergeHalfAux_spec (k : Nat) (a b : List Nat) (off : Nat) :
    ∀ j, j < k →
      (ppcMergeHalfAux k a b off)[2 * j]? = some (a.getD (off + j) 0) ∧
      (ppcMergeHalfAux k a b off)[2 * j + 1]? = some (b.getD (off + j) 0) := by
  induction k generalizing off with
  | zero =>
    intro j hj
    omega
  | succ k ih =>
    intro j hj
    cases j with
    | zero =>
      unfold ppcMergeHalfAux
      constructor
      · rw [Nat.mul_zero, Nat.add_zero, List.getElem?_cons_zero, Nat.add_zero]
      · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero, Nat.add_zero]
    | succ j =>
      have hjlt : j < k := by omega
      have hrec := ih (off + 1) j hjlt
      unfold ppcMergeHalfAux
      have hidx1 : 2 * (j + 1) = (2 * j + 1) + 1 := by omega
      have hidx2 : 2 * (j + 1) + 1 = (2 * j + 2) + 1 := by omega
      have hidx3 : 2 * j + 2 = (2 * j + 1) + 1 := by omega
      have hoff : off + (j + 1) = (off + 1) + j := by omega
      constructor
      · rw [hidx1, List.getElem?_cons_succ, List.getElem?_cons_succ, hrec.1, hoff]
      · rw [hidx2, List.getElem?_cons_succ, hidx3, List.getElem?_cons_succ,
          hrec.2, hoff]

theorem ppcMergeHalf_get (a b : List Nat) (high : Bool) (j : Nat)
    (hj : j < a.length / 2) :
    (ppcMergeHalf a b high)[2 * j]? =
        some (a.getD ((if high then 0 else a.length / 2) + j) 0) ∧
      (ppcMergeHalf a b high)[2 * j + 1]? =
        some (b.getD ((if high then 0 else a.length / 2) + j) 0) := by
  unfold ppcMergeHalf
  exact ppcMergeHalfAux_spec (a.length / 2) a b _ j hj

/-- Recursive insert helper for `powerpc_vec_insert`. -/
def ppcInsertGo (v w target : Nat) : Nat → List Nat → List Nat
  | _, [] => []
  | i, x :: xs =>
      (if i = target then uxW v w else x) :: ppcInsertGo v w target (i + 1) xs

/-- `powerpc_vec_insert(v, b, idx)`: replace the lane at `idx mod length(b)`
with `ux(v, w)`, keeping all other lanes unchanged.  As in the source, an
empty input vector yields `[]` (the modulo is never evaluated). -/
def ppcVecInsert (v : Nat) (b : List Nat) (idx w : Nat) : List Nat :=
  if b.length = 0 then []
  else ppcInsertGo v w (idx % b.length) 0 b

theorem ppcInsertGo_length (v w target : Nat) (i : Nat) (b : List Nat) :
    (ppcInsertGo v w target i b).length = b.length := by
  induction b generalizing i with
  | nil => rfl
  | cons x xs ih =>
    unfold ppcInsertGo
    simp only [List.length_cons]
    rw [ih (i + 1)]

theorem ppcVecInsert_laws (v : Nat) (b : List Nat) (idx w : Nat) :
    (ppcVecInsert v b idx w).length = b.length ∧
      (b.length ≠ 0 →
        (ppcVecInsert v b idx w)[idx % b.length]? = some (uxW v w) ∧
          ∀ i, i < b.length → i ≠ idx % b.length →
            (ppcVecInsert v b idx w)[i]? = b[i]?) := by
  constructor
  · unfold ppcVecInsert
    by_cases h : b.length = 0
    · rw [ite_eq_left h]
      have hb : b = [] := List.length_eq_zero_iff.mp h
      rw [hb]
    · rw [ite_eq_right h]
      exact ppcInsertGo_length v w (idx % b.length) 0 b
  · intro hb
    have hmod : idx % b.length < b.length :=
      Nat.mod_lt idx (Nat.pos_of_ne_zero hb)
    have hgo : ∀ (bs : List Nat) (base i : Nat), i < bs.length →
        (ppcInsertGo v w (idx % b.length) base bs)[i]? =
          if base + i = idx % b.length then some (uxW v w) else bs[i]? := by
      intro bs
      induction bs with
      | nil =>
        intro base i hi
        simp only [List.length_nil] at hi
        omega
      | cons x xs ih =>
        intro base i hi
        cases i with
        | zero =>
          unfold ppcInsertGo
          rw [List.getElem?_cons_zero, List.getElem?_cons_zero, Nat.add_zero]
          by_cases h : base = idx % b.length
          · rw [ite_eq_left h, ite_eq_left h]
          · rw [ite_eq_right h, ite_eq_right h]
        | succ i =>
          have hilt : i < xs.length := by
            simp only [List.length_cons] at hi
            omega
          unfold ppcInsertGo
          rw [List.getElem?_cons_succ, List.getElem?_cons_succ]
          rw [ih (base + 1) i hilt]
          by_cases h : base + 1 + i = idx % b.length
          · have h2 : base + (i + 1) = idx % b.length := by omega
            rw [ite_eq_left h, ite_eq_left h2]
          · have h2 : ¬ (base + (i + 1) = idx % b.length) := by omega
            rw [ite_eq_right h, ite_eq_right h2]
    constructor
    · unfold ppcVecInsert
      rw [ite_eq_right hb]
      rw [hgo b 0 (idx % b.length) hmod]
      have hsum : 0 + idx % b.length = idx % b.length := by omega
      rw [ite_eq_left hsum]
    · intro i hi hneq
      unfold ppcVecInsert
      rw [ite_eq_right hb]
      rw [hgo b 0 i hi]
      have hsum : ¬ (0 + i = idx % b.length) := by omega
      rw [ite_eq_right hsum]

/-- The `powerpc64` duplicate body has identical semantics to `powerpc`. -/
def p64MergeHalf (a b : List Nat) (high : Bool) : List Nat :=
  ppcMergeHalf a b high

theorem p64MergeHalf_length (a b : List Nat) (high : Bool) :
    (p64MergeHalf a b high).length = 2 * (a.length / 2) := by
  unfold p64MergeHalf
  exact ppcMergeHalf_length a b high

-- ===========================================================================
-- 6. s390x.x — splat immediates, vec_reve, vec_extract, vec_insert
-- ===========================================================================

/-- `s390x_vec_splat_s*`: repeat the `w`-bit truncated value `128 / w` times. -/
def s390SplatS (v w : Nat) : List Nat :=
  List.replicate (128 / w) (uxW v w)

/-- The unsigned splat variants have the same body as the signed variants. -/
def s390SplatU (v w : Nat) : List Nat :=
  List.replicate (128 / w) (uxW v w)

theorem s390Splat_shape (v w : Nat) :
    (s390SplatS v w).length = 128 / w ∧
      (s390SplatU v w).length = 128 / w ∧
      (∀ z ∈ s390SplatS v w, z < 2 ^ w) ∧
      s390SplatS v w = s390SplatU v w := by
  constructor
  · unfold s390SplatS
    exact List.length_replicate
  · constructor
    · unfold s390SplatU
      exact List.length_replicate
    · constructor
      · intro z hz
        unfold s390SplatS at hz
        rw [List.mem_replicate] at hz
        obtain ⟨_, hz⟩ := hz
        rw [hz]
        exact uxW_lt v w
      · rfl

/-- `s390x_vec_reve`: reverse the lane list. -/
def s390Reve (a : List Nat) : List Nat := a.reverse

theorem s390Reve_laws (a : List Nat) :
    (s390Reve a).length = a.length ∧ s390Reve (s390Reve a) = a := by
  constructor
  · unfold s390Reve
    exact List.length_reverse
  · unfold s390Reve
    exact List.reverse_reverse a

/-- `s390x_vec_extract`: out-of-range index falls back to lane 0. -/
def s390Extract (a : List Nat) (idx : Nat) : Nat :=
  if idx < a.length then a.getD idx 0 else a.getD 0 0

theorem s390Extract_spec (a : List Nat) (idx : Nat) :
    (idx < a.length → s390Extract a idx = a.getD idx 0) ∧
      (a.length ≤ idx → s390Extract a idx = a.getD 0 0) := by
  constructor
  · intro h
    unfold s390Extract
    rw [ite_eq_left h]
  · intro h
    unfold s390Extract
    have hnot : ¬ (idx < a.length) := by omega
    rw [ite_eq_right hnot]

def s390InsertGo (v target : Nat) : Nat → List Nat → List Nat
  | _, [] => []
  | i, x :: xs =>
      (if i = target then v else x) :: s390InsertGo v target (i + 1) xs

/-- `s390x_vec_insert(v, b, idx)`: replace lane `idx` with `v` if in range. -/
def s390Insert (v : Nat) (b : List Nat) (idx : Nat) : List Nat :=
  s390InsertGo v idx 0 b

theorem s390Insert_laws (v : Nat) (b : List Nat) (idx : Nat) :
    (s390Insert v b idx).length = b.length ∧
      (idx < b.length → (s390Insert v b idx)[idx]? = some v) ∧
      (∀ i, i < b.length → i ≠ idx →
        (s390Insert v b idx)[i]? = b[i]?) := by
  constructor
  · unfold s390Insert
    have h : ∀ (bs : List Nat) (base : Nat),
        (s390InsertGo v idx base bs).length = bs.length := by
      intro bs
      induction bs with
      | nil =>
        intro base
        rfl
      | cons x xs ih =>
        intro base
        unfold s390InsertGo
        simp only [List.length_cons]
        rw [ih (base + 1)]
    exact h b 0
  · have hgo : ∀ (bs : List Nat) (base i : Nat), i < bs.length →
        (s390InsertGo v idx base bs)[i]? =
          if base + i = idx then some v else bs[i]? := by
      intro bs
      induction bs with
      | nil =>
        intro base i hi
        simp only [List.length_nil] at hi
        omega
      | cons x xs ih =>
        intro base i hi
        cases i with
        | zero =>
          unfold s390InsertGo
          rw [List.getElem?_cons_zero, List.getElem?_cons_zero, Nat.add_zero]
          by_cases h : base = idx
          · rw [ite_eq_left h, ite_eq_left h]
          · rw [ite_eq_right h, ite_eq_right h]
        | succ i =>
          have hilt : i < xs.length := by
            simp only [List.length_cons] at hi
            omega
          unfold s390InsertGo
          rw [List.getElem?_cons_succ, List.getElem?_cons_succ]
          rw [ih (base + 1) i hilt]
          by_cases h : base + 1 + i = idx
          · have h2 : base + (i + 1) = idx := by omega
            rw [ite_eq_left h, ite_eq_left h2]
          · have h2 : ¬ (base + (i + 1) = idx) := by omega
            rw [ite_eq_right h, ite_eq_right h2]
    constructor
    · intro hi
      unfold s390Insert
      rw [hgo b 0 idx hi]
      have h0 : 0 + idx = idx := by omega
      rw [ite_eq_left h0]
    · intro i hi hneq
      unfold s390Insert
      rw [hgo b 0 i hi]
      have h0 : ¬ (0 + i = idx) := by omega
      rw [ite_eq_right h0]

-- ===========================================================================
-- 7. riscv32.x / riscv64.x — swap16 and swap8 (byte/halfword swaps)
-- ===========================================================================

/-- `riscv32_swap16` chunk: swap the two 16-bit halves of a 32-bit pattern. -/
def rvSwap16Chunk (h : Nat) : Nat :=
  (h % 65536) * 65536 + h / 65536

def rvSwap16 (x : Nat) : Nat := rvSwap16Chunk (uxW x 32)

theorem rvSwap16_lt (x : Nat) : rvSwap16 x < 2 ^ 32 := by
  unfold rvSwap16 rvSwap16Chunk
  have hx : uxW x 32 < 4294967296 := uxW_lt x 32
  have hlo : uxW x 32 % 65536 < 65536 := Nat.mod_lt _ (by decide)
  have hhi : uxW x 32 / 65536 < 65536 := by
    apply Nat.div_lt_of_lt_mul
    have hpow : (65536 : Nat) * 65536 = 4294967296 := by decide
    omega
  have hpow2 : (2 : Nat) ^ 32 = 4294967296 := by decide
  rw [hpow2]
  omega

theorem rvSwap16_involutive (x : Nat) :
    rvSwap16 (rvSwap16 x) = uxW x 32 := by
  have hy : rvSwap16 x < 4294967296 := rvSwap16_lt x
  have hux : uxW (rvSwap16 x) 32 = rvSwap16 x := by
    unfold uxW
    exact Nat.mod_eq_of_lt hy
  show rvSwap16Chunk (uxW (rvSwap16 x) 32) = uxW x 32
  rw [hux]
  unfold rvSwap16 rvSwap16Chunk
  have hhi : uxW x 32 / 65536 < 65536 := by
    apply Nat.div_lt_of_lt_mul
    have hpow : (65536 : Nat) * 65536 = 4294967296 := by decide
    have hx : uxW x 32 < 4294967296 := uxW_lt x 32
    omega
  have hmod : ((uxW x 32 % 65536) * 65536 + uxW x 32 / 65536) % 65536 =
      uxW x 32 / 65536 := by
    rw [Nat.add_comm, Nat.add_mul_mod_self_right]
    exact Nat.mod_eq_of_lt hhi
  have hdiv : ((uxW x 32 % 65536) * 65536 + uxW x 32 / 65536) / 65536 =
      uxW x 32 % 65536 := by
    rw [Nat.add_comm]
    rw [Nat.add_mul_div_right (uxW x 32 / 65536) (uxW x 32 % 65536)
      (by decide : 0 < 65536)]
    rw [Nat.div_eq_of_lt hhi, Nat.zero_add]
  rw [hmod, hdiv]
  have hdm := Nat.div_add_mod (uxW x 32) 65536
  rw [Nat.mul_comm] at hdm
  exact hdm

/-- Bits 32..63 of the value as used by `bits.swap_bytes`'s 64-bit byte
reversal, reduced modulo `2^32`. -/
def rvHigh32 (x : Nat) : Nat := (x / 4294967296) % 4294967296

/-- Byte reversal of a 32-bit value (all four bytes, low byte becomes high). -/
def rvSwap8Bytes (h : Nat) : Nat :=
  (h % 256) * 16777216 + ((h / 256) % 256) * 65536 +
    ((h / 65536) % 256) * 256 + ((h / 16777216) % 256)

/-- `riscv32_swap8`: the source calls the 64-bit `bits.swap_bytes`, then
truncates to 32 bits; this keeps the reversed bytes 4..7, i.e. the reversed
high 32 bits of the input, and discards the low 32 bits. -/
def rvSwap8 (x : Nat) : Nat := rvSwap8Bytes (rvHigh32 x)

theorem rvSwap8_lt (x : Nat) : rvSwap8 x < 2 ^ 32 := by
  unfold rvSwap8 rvSwap8Bytes
  have b0 : rvHigh32 x % 256 < 256 := Nat.mod_lt _ (by decide)
  have b1 : (rvHigh32 x / 256) % 256 < 256 := Nat.mod_lt _ (by decide)
  have b2 : (rvHigh32 x / 65536) % 256 < 256 := Nat.mod_lt _ (by decide)
  have b3 : (rvHigh32 x / 16777216) % 256 < 256 := Nat.mod_lt _ (by decide)
  have hpow2 : (2 : Nat) ^ 32 = 4294967296 := by decide
  rw [hpow2]
  omega

theorem rvSwap8_twice_zero (x : Nat) : rvSwap8 (rvSwap8 x) = 0 := by
  have hy : rvSwap8 x < 4294967296 := rvSwap8_lt x
  have hdiv : rvSwap8 x / 4294967296 = 0 := Nat.div_eq_of_lt hy
  show rvSwap8Bytes (rvHigh32 (rvSwap8 x)) = 0
  unfold rvHigh32 rvSwap8Bytes
  rw [hdiv, Nat.zero_mod]

/-- `riscv64_swap16`: apply the 16-bit half swap independently in each 32-bit
chunk (`count = 2` in the source loop). -/
def rv64Swap16 (x : Nat) : Nat :=
  rvSwap16 x + rvSwap16 (x / 4294967296) * 4294967296

theorem rv64Swap16_lt (x : Nat) : rv64Swap16 x < 2 ^ 64 := by
  unfold rv64Swap16
  have hlo := rvSwap16_lt x
  have hhi := rvSwap16_lt (x / 4294967296)
  have hp64 : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
  rw [hp64]
  omega

theorem rv64Swap16_low_chunk (x : Nat) :
    rv64Swap16 x % 4294967296 = rvSwap16 x := by
  unfold rv64Swap16
  rw [Nat.add_mul_mod_self_right]
  exact Nat.mod_eq_of_lt (rvSwap16_lt x)

-- ===========================================================================
-- 8. hexagonv.x — predicate bit tests
-- ===========================================================================

/-- `hexagonv_p_bitsset(rs, rt, width)`: 1 iff the `width`-bit mask is zero or
all mask bits are set in `rs`. -/
def hexPBitsset (rs rt w : Nat) : Nat :=
  if uxW rt w = 0 then 1
  else if (uxW rs w &&& uxW rt w) = uxW rt w then 1 else 0

theorem hexPBitsset_laws (rs rt w : Nat) :
    hexPBitsset rs rt w < 2 ∧ hexPBitsset rs 0 w = 1 := by
  constructor
  · unfold hexPBitsset
    by_cases h1 : uxW rt w = 0
    · rw [ite_eq_left h1]
      decide
    · rw [ite_eq_right h1]
      by_cases h2 : (uxW rs w &&& uxW rt w) = uxW rt w
      · rw [ite_eq_left h2]
        decide
      · rw [ite_eq_right h2]
        decide
  · unfold hexPBitsset
    have hz : uxW 0 w = 0 := by
      unfold uxW
      exact Nat.zero_mod _
    rw [hz, ite_eq_left rfl]

/-- `hexagonv_p_bitsclr(rs, rt, width)`: 1 iff no mask bit is set in `rs`. -/
def hexPBitsclr (rs rt w : Nat) : Nat :=
  if (uxW rs w &&& uxW rt w) = 0 then 1 else 0

theorem hexPBitsclr_laws (rs rt w : Nat) :
    hexPBitsclr rs rt w < 2 ∧ hexPBitsclr rs 0 w = 1 := by
  constructor
  · unfold hexPBitsclr
    by_cases h : (uxW rs w &&& uxW rt w) = 0
    · rw [ite_eq_left h]
      decide
    · rw [ite_eq_right h]
      decide
  · unfold hexPBitsclr
    have hz : uxW 0 w = 0 := by
      unfold uxW
      exact Nat.zero_mod _
    rw [hz, Nat.and_zero, ite_eq_left rfl]

/-- `hexagonv_p_tstbit(rs, bit, neg)`: test bit `bit & 31` of the low 32 bits,
returning 0/1 and inverting when `neg` is true. -/
def hexPTstbit (rs bit : Nat) (neg : Bool) : Nat :=
  if ((uxW rs 32 / 2 ^ (bit % 32)) % 2 = 1) then
    (if neg then 0 else 1)
  else
    (if neg then 1 else 0)

theorem hexPTstbit_lt2 (rs bit : Nat) (neg : Bool) :
    hexPTstbit rs bit neg < 2 := by
  unfold hexPTstbit
  by_cases h : ((uxW rs 32 / 2 ^ (bit % 32)) % 2 = 1)
  · rw [ite_eq_left h]
    cases neg <;> decide
  · rw [ite_eq_right h]
    cases neg <;> decide

theorem hexPTstbit_neg (rs bit : Nat) :
    hexPTstbit rs bit true + hexPTstbit rs bit false = 1 := by
  unfold hexPTstbit
  by_cases h : ((uxW rs 32 / 2 ^ (bit % 32)) % 2 = 1)
  · rw [ite_eq_left h]
    rw [ite_eq_left h]
    decide
  · rw [ite_eq_right h]
    rw [ite_eq_right h]
    decide

theorem hexPTstbit_mod32 (rs bit : Nat) (neg : Bool) :
    hexPTstbit rs (bit + 32) neg = hexPTstbit rs bit neg := by
  unfold hexPTstbit
  have hmod : (bit + 32) % 32 = bit % 32 := Nat.add_mod_right bit 32
  rw [hmod]

-- ===========================================================================
-- 9. x86half.x — resize_half, si_dwords, aes rotword/rcon
-- ===========================================================================

def x86ResizeAux (v : List Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | k + 1, i =>
      (if i < v.length then v.getD i 0 % 65536 else 0) ::
        x86ResizeAux v k (i + 1)

/-- `x86half_resize_half(v, n)`: truncate/pad to `n` 16-bit lanes. -/
def x86ResizeHalf (v : List Nat) (n : Nat) : List Nat :=
  x86ResizeAux v n 0

theorem x86ResizeHalf_shape (v : List Nat) (n : Nat) :
    (x86ResizeHalf v n).length = n ∧
      ∀ z ∈ x86ResizeHalf v n, z < 65536 := by
  have hlen : ∀ (k i : Nat), (x86ResizeAux v k i).length = k := by
    intro k
    induction k with
    | zero =>
      intro i
      rfl
    | succ k ih =>
      intro i
      unfold x86ResizeAux
      simp only [List.length_cons]
      rw [ih (i + 1)]
  have hmem : ∀ (k i : Nat),
      ∀ z ∈ x86ResizeAux v k i, z < 65536 := by
    intro k
    induction k with
    | zero =>
      intro i z hz
      cases hz
    | succ k ih =>
      intro i z hz
      unfold x86ResizeAux at hz
      rw [List.mem_cons] at hz
      cases hz with
      | inl hz =>
        rw [hz]
        by_cases h : i < v.length
        · rw [ite_eq_left h]
          exact Nat.mod_lt _ (by decide)
        · rw [ite_eq_right h]
          decide
      | inr hz => exact ih (i + 1) z hz
  constructor
  · unfold x86ResizeHalf
    exact hlen n 0
  · intro z hz
    unfold x86ResizeHalf at hz
    exact hmem n 0 z hz

def x86ListI (v : List Nat) (i fb : Nat) : Nat :=
  if i < v.length then v.getD i fb else fb

/-- Little-endian 32-bit word assembled from four bytes (out-of-range bytes
read as 0 via `x86half_list_i`). -/
def x86BytesToU32 (bs : List Nat) (pos : Nat) : Nat :=
  (x86ListI bs pos 0 % 256 +
    (x86ListI bs (pos + 1) 0 % 256) * 256 +
    (x86ListI bs (pos + 2) 0 % 256) * 65536 +
    (x86ListI bs (pos + 3) 0 % 256) * 16777216) % 4294967296

/-- `x86half_si_dwords(v)`: 8 halfwords pack pairwise; ≥16 bytes pack as
little-endian dwords; otherwise the first four lanes are taken modulo 2^32. -/
def x86SiDwords (v : List Nat) : List Nat :=
  if v.length = 8 then
    [((x86ListI v 0 0 % 65536) + (x86ListI v 1 0 % 65536) * 65536) % 4294967296,
     ((x86ListI v 2 0 % 65536) + (x86ListI v 3 0 % 65536) * 65536) % 4294967296,
     ((x86ListI v 4 0 % 65536) + (x86ListI v 5 0 % 65536) * 65536) % 4294967296,
     ((x86ListI v 6 0 % 65536) + (x86ListI v 7 0 % 65536) * 65536) % 4294967296]
  else if 16 ≤ v.length then
    [x86BytesToU32 v 0, x86BytesToU32 v 4,
     x86BytesToU32 v 8, x86BytesToU32 v 12]
  else
    [x86ListI v 0 0 % 4294967296, x86ListI v 1 0 % 4294967296,
     x86ListI v 2 0 % 4294967296, x86ListI v 3 0 % 4294967296]

theorem x86SiDwords_shape (v : List Nat) :
    (x86SiDwords v).length = 4 ∧
      ∀ z ∈ x86SiDwords v, z < 4294967296 := by
  have hbytes : ∀ (bs : List Nat) (pos : Nat),
      x86BytesToU32 bs pos < 4294967296 := by
    intro bs pos
    unfold x86BytesToU32
    exact Nat.mod_lt _ (by decide)
  constructor
  · unfold x86SiDwords
    by_cases h8 : v.length = 8
    · rw [ite_eq_left h8]
      rfl
    · rw [ite_eq_right h8]
      by_cases h16 : 16 ≤ v.length
      · rw [ite_eq_left h16]
        rfl
      · rw [ite_eq_right h16]
        rfl
  · intro z hz
    unfold x86SiDwords at hz
    by_cases h8 : v.length = 8
    · rw [ite_eq_left h8] at hz
      simp only [List.mem_cons, List.mem_nil_iff, or_false] at hz
      cases hz with
      | inl h => rw [h]; exact Nat.mod_lt _ (by decide)
      | inr hz =>
        cases hz with
        | inl h => rw [h]; exact Nat.mod_lt _ (by decide)
        | inr hz =>
          cases hz with
          | inl h => rw [h]; exact Nat.mod_lt _ (by decide)
          | inr h => rw [h]; exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right h8] at hz
      by_cases h16 : 16 ≤ v.length
      · rw [ite_eq_left h16] at hz
        simp only [List.mem_cons, List.mem_nil_iff, or_false] at hz
        cases hz with
        | inl h => rw [h]; exact hbytes v 0
        | inr hz =>
          cases hz with
          | inl h => rw [h]; exact hbytes v 4
          | inr hz =>
            cases hz with
            | inl h => rw [h]; exact hbytes v 8
            | inr h => rw [h]; exact hbytes v 12
      · rw [ite_eq_right h16] at hz
        simp only [List.mem_cons, List.mem_nil_iff, or_false] at hz
        cases hz with
        | inl h => rw [h]; exact Nat.mod_lt _ (by decide)
        | inr hz =>
          cases hz with
          | inl h => rw [h]; exact Nat.mod_lt _ (by decide)
          | inr hz =>
            cases hz with
            | inl h => rw [h]; exact Nat.mod_lt _ (by decide)
            | inr h => rw [h]; exact Nat.mod_lt _ (by decide)

/-- `x86half_aes_rotword(w)`: rotate the low 32 bits right by 8. -/
def x86AesRotword (w : Nat) : Nat :=
  uxW w 32 / 256 + (uxW w 32 % 256) * 16777216

theorem x86AesRotword_laws (w : Nat) :
    x86AesRotword w < 2 ^ 32 ∧ x86AesRotword 0x11223344 = 0x44112233 := by
  constructor
  · unfold x86AesRotword
    have hx : uxW w 32 < 4294967296 := uxW_lt w 32
    have hlo : uxW w 32 % 256 < 256 := Nat.mod_lt _ (by decide)
    have hhi : uxW w 32 / 256 < 16777216 := by
      apply Nat.div_lt_of_lt_mul
      have hpow : (256 : Nat) * 16777216 = 4294967296 := by decide
      omega
    have hp32 : (2 : Nat) ^ 32 = 4294967296 := by decide
    rw [hp32]
    omega
  · decide

def x86RconTable : List Nat :=
  [0, 1, 2, 4, 8, 16, 32, 64, 128, 27, 54, 108, 216, 171, 77]

/-- `x86half_aes_rcon(round)`: table lookup with 0 fallback out of range. -/
def x86AesRcon (round : Nat) : Nat :=
  if round < 15 then x86RconTable.getD round 0 else 0

theorem x86AesRcon_spec :
    (x86AesRcon 0 = 0 ∧ x86AesRcon 1 = 1 ∧ x86AesRcon 8 = 128 ∧
      x86AesRcon 9 = 27 ∧ x86AesRcon 14 = 77) ∧
      (∀ r, 15 ≤ r → x86AesRcon r = 0) := by
  constructor
  · decide
  · intro r hr
    unfold x86AesRcon
    have hnot : ¬ (r < 15) := by omega
    rw [ite_eq_right hnot]

end XDesign.Stdlib.ArchMoreE
