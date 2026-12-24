import Init

/-!
# Compat-Rust / platform stdlib: complementary Lean 4 contract models (more B)

Pure contract models for previously uncovered surface of
`stdlib/ext/compat-rust/{simd,intops,plat3x,os3x}.x`.  This pass is
complementary to `StdlibCompatRust2.lean`, `StdlibCompatPure.lean` (IntOps),
`StdlibCompatLang.lean` (cinttypes) and `StdlibNumerics.lean`; theorem names and
statements are new.  `stdlib/ext/compat-c/cinttypes.x` was inspected and
skipped because it is almost entirely constant PRI*/SCN* wrappers already
covered by `ProofLedgerCompatLang.md`.

See `formal/ProofLedgerCompatRustMoreB.md` for source locations, model
conventions, the theorem inventory and the list of unmodelled effects.
-/

namespace XDesign.Stdlib.CompatRustMoreB

/-! ## `simd.x`: lane-wise arithmetic, shuffles, checked swizzles and reductions -/

namespace SimdMore

def absDiffI (a b : Int) : Int := if b ≤ a then a - b else b - a

theorem absDiffI_comm (a b : Int) : absDiffI a b = absDiffI b a := by
  unfold absDiffI
  by_cases hba : b ≤ a
  · by_cases hab : a ≤ b
    · have heq : a = b := Int.le_antisymm hab hba
      subst heq
      simp
    · rw [ite_eq_left hba, ite_eq_right hab]
  · have hab : a ≤ b := by omega
    rw [ite_eq_right hba, ite_eq_left hab]

theorem absDiffI_nonneg (a b : Int) : 0 ≤ absDiffI a b := by
  unfold absDiffI
  by_cases h : b ≤ a
  · rw [ite_eq_left h]
    omega
  · rw [ite_eq_right h]
    omega

theorem absDiffI_eq_zero_iff (a b : Int) : absDiffI a b = 0 ↔ a = b := by
  unfold absDiffI
  by_cases h : b ≤ a
  · rw [ite_eq_left h]
    constructor
    · intro hz; omega
    · intro heq; subst heq; omega
  · rw [ite_eq_right h]
    constructor
    · intro hz; omega
    · intro heq; subst heq; omega

def deinterleave {α : Type} : List α → List α × List α
  | [] => ([], [])
  | [x] => ([x], [])
  | x :: y :: rest =>
      match deinterleave rest with
      | (e, o) => (x :: e, y :: o)

def weave {α : Type} : List α → List α → List α
  | [], ys => ys
  | x :: xs, [] => x :: xs
  | x :: xs, y :: ys => x :: y :: weave xs ys

theorem deinterleave_length_sum {α : Type} (xs : List α) :
    (deinterleave xs).1.length + (deinterleave xs).2.length = xs.length := by
  induction xs using deinterleave.induct with
  | case1 => rfl
  | case2 x => rfl
  | case3 x y rest e o hrest ih =>
      have ih' : e.length + o.length = rest.length := by
        rw [hrest] at ih
        simpa using ih
      simp [deinterleave, hrest]
      omega

theorem weave_deinterleave {α : Type} (xs : List α) :
    weave (deinterleave xs).1 (deinterleave xs).2 = xs := by
  induction xs using deinterleave.induct with
  | case1 => rfl
  | case2 x => rfl
  | case3 x y rest e o hrest ih =>
      have ih' : weave e o = rest := by
        rw [hrest] at ih
        simpa using ih
      simp [deinterleave, hrest, weave, ih']

theorem deinterleave_weave {α : Type} (a b : List α) (h : a.length = b.length) :
    deinterleave (weave a b) = (a, b) := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => rfl
      | cons y ys => simp at h
  | cons x xs ih =>
      cases b with
      | nil => simp at h
      | cons y ys =>
          have h' : xs.length = ys.length := by simp at h; omega
          simp [weave, deinterleave, ih ys h']

def swizzleAux {α : Type} (a : List α) : List Nat → Option (List α)
  | [] => some []
  | i :: is =>
      match a[i]? with
      | none => none
      | some x =>
          match swizzleAux a is with
          | none => none
          | some out => some (x :: out)

def swizzleM {α : Type} (a : List α) (idx : List Nat) : Option (List α) :=
  swizzleAux a idx

theorem swizzleM_some_length {α : Type} (a : List α) (idx : List Nat) (out : List α)
    (h : swizzleM a idx = some out) : out.length = idx.length := by
  induction idx generalizing a out with
  | nil =>
      unfold swizzleM swizzleAux at h
      simp at h
      subst h
      rfl
  | cons i is ih =>
      unfold swizzleM swizzleAux at h
      cases hg : a[i]? with
      | none =>
          rw [hg] at h
          simp at h
      | some x =>
          rw [hg] at h
          cases hr : swizzleAux a is with
          | none =>
              rw [hr] at h
              simp at h
          | some out' =>
              rw [hr] at h
              simp at h
              subst h
              simp [ih a out' hr]

theorem swizzleM_out_of_range {α : Type} (a : List α) (idx : List Nat) (i : Nat)
    (hmem : i ∈ idx) (hge : a.length ≤ i) : swizzleM a idx = none := by
  induction idx with
  | nil => simp at hmem
  | cons j js ih =>
      simp at hmem
      unfold swizzleM
      cases hmem with
      | inl hj =>
          subst hj
          simp [swizzleAux, List.getElem?_eq_none_iff.mpr hge]
      | inr hjs =>
          have hjs' : swizzleAux a js = none := ih hjs
          unfold swizzleAux
          rw [hjs']
          cases a[j]? with
          | none => rfl
          | some x => rfl

def insertLane {α : Type} (a : List α) (idx : Nat) (v : α) : List α :=
  match a, idx with
  | [], _ => []
  | _ :: xs, 0 => v :: xs
  | x :: xs, k + 1 => x :: insertLane xs k v

theorem insertLane_length {α : Type} (a : List α) (idx : Nat) (v : α) :
    (insertLane a idx v).length = a.length := by
  induction a generalizing idx with
  | nil => rfl
  | cons x xs ih =>
      cases idx with
      | zero => simp [insertLane]
      | succ k =>
          simp [insertLane, ih k]

theorem insertLane_get?_self {α : Type} (a : List α) (idx : Nat) (v : α)
    (h : idx < a.length) : (insertLane a idx v)[idx]? = some v := by
  induction a generalizing idx with
  | nil => simp at h
  | cons x xs ih =>
      cases idx with
      | zero => simp [insertLane]
      | succ k =>
          have h' : k < xs.length := by simp at h; omega
          simp [insertLane, ih k h']

theorem insertLane_out_of_range {α : Type} (a : List α) (idx : Nat) (v : α)
    (h : a.length ≤ idx) : insertLane a idx v = a := by
  induction a generalizing idx with
  | nil => rfl
  | cons x xs ih =>
      cases idx with
      | zero => simp at h
      | succ k =>
          have h' : xs.length ≤ k := by simp at h; omega
          simp [insertLane, ih k h']

def reduceSumI : List Int → Int
  | [] => 0
  | x :: xs => x + reduceSumI xs

def reduceProductI : List Int → Int
  | [] => 1
  | x :: xs => x * reduceProductI xs

def reduceOrI : List Nat → Nat
  | [] => 0
  | x :: xs => x ||| reduceOrI xs

def reduceXorI : List Nat → Nat
  | [] => 0
  | x :: xs => x ^^^ reduceXorI xs

def allOnes64 : Nat := 2 ^ 64 - 1

def reduceAndI : List Nat → Nat
  | [] => allOnes64
  | x :: xs => x &&& reduceAndI xs

theorem reduceSumI_append (xs ys : List Int) :
    reduceSumI (xs ++ ys) = reduceSumI xs + reduceSumI ys := by
  induction xs with
  | nil => simp [reduceSumI]
  | cons x xs ih =>
      simp [reduceSumI, ih, Int.add_assoc]

theorem reduceProductI_append (xs ys : List Int) :
    reduceProductI (xs ++ ys) = reduceProductI xs * reduceProductI ys := by
  induction xs with
  | nil => simp [reduceProductI]
  | cons x xs ih =>
      simp [reduceProductI, ih]
      rw [Int.mul_assoc]

theorem reduceOrI_append (xs ys : List Nat) :
    reduceOrI (xs ++ ys) = reduceOrI xs ||| reduceOrI ys := by
  induction xs with
  | nil => simp [reduceOrI]
  | cons x xs ih =>
      simp [reduceOrI, ih, Nat.or_assoc]

theorem reduceXorI_append (xs ys : List Nat) :
    reduceXorI (xs ++ ys) = reduceXorI xs ^^^ reduceXorI ys := by
  induction xs with
  | nil => simp [reduceXorI]
  | cons x xs ih =>
      simp [reduceXorI, ih, Nat.xor_assoc]

theorem reduceAndI_lt_allOnes (xs : List Nat) : reduceAndI xs < 2 ^ 64 := by
  induction xs with
  | nil => simp [reduceAndI, allOnes64]
  | cons x xs ih =>
      exact Nat.lt_of_le_of_lt Nat.and_le_right ih

theorem and_allOnes_of_lt (x : Nat) (h : x < 2 ^ 64) :
    x &&& allOnes64 = x := by
  unfold allOnes64
  rw [Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt h]

theorem reduceAndI_append (xs ys : List Nat) :
    reduceAndI (xs ++ ys) = reduceAndI xs &&& reduceAndI ys := by
  induction xs with
  | nil =>
      simp only [List.nil_append, reduceAndI]
      rw [Nat.and_comm, and_allOnes_of_lt _ (reduceAndI_lt_allOnes ys)]
  | cons x xs ih =>
      simp [reduceAndI, ih, Nat.and_assoc]

def maskFirstSet : List Bool → Option Nat
  | [] => none
  | b :: bs =>
      if b then some 0
      else match maskFirstSet bs with
        | some j => some (j + 1)
        | none => none

theorem maskFirstSet_none_iff (m : List Bool) :
    maskFirstSet m = none ↔ ∀ b ∈ m, b = false := by
  induction m with
  | nil => simp [maskFirstSet]
  | cons b bs ih =>
      cases b with
      | true => simp [maskFirstSet]
      | false =>
          have hcons : (∀ x ∈ false :: bs, x = false) ↔ (∀ x ∈ bs, x = false) := by
            constructor
            · intro h x hx
              exact h x (by rw [List.mem_cons]; exact Or.inr hx)
            · intro h x hx
              rw [List.mem_cons] at hx
              cases hx with
              | inl hxb => subst hxb; rfl
              | inr hxb => exact h x hxb
          rw [hcons]
          cases hr : maskFirstSet bs with
          | none =>
              constructor
              · intro _ x hx; exact ih.mp hr x hx
              · intro _; simp [maskFirstSet, hr]
          | some j =>
              constructor
              · intro h
                simp [maskFirstSet, hr] at h
              · intro hall
                have hnone : maskFirstSet bs = none := ih.mpr hall
                rw [hr] at hnone
                cases hnone

theorem maskFirstSet_spec (m : List Bool) (j : Nat)
    (h : maskFirstSet m = some j) :
    j < m.length ∧ m[j]? = some true ∧
      ∀ k, k < j → m[k]? = some false := by
  induction m generalizing j with
  | nil => simp [maskFirstSet] at h
  | cons b bs ih =>
      cases b with
      | true =>
          simp [maskFirstSet] at h
          subst h
          refine ⟨by simp, by simp, ?_⟩
          intro k hk
          omega
      | false =>
          unfold maskFirstSet at h
          cases hr : maskFirstSet bs with
          | none =>
              rw [hr] at h
              simp at h
          | some j' =>
              rw [hr] at h
              simp at h
              subst h
              have ih' := ih j' hr
              refine ⟨?_, ?_, ?_⟩
              · simp
                omega
              · simp [List.getElem?_cons_succ, ih'.2.1]
              · intro k hk
                cases k with
                | zero => simp
                | succ k' =>
                    have hk' : k' < j' := by omega
                    simpa [List.getElem?_cons_succ] using ih'.2.2 k' hk'

end SimdMore

/-! ## `intops.x`: saturating casts, carry/borrow, widening multiply, Euclidean division and isqrt -/

namespace IntOpsMore

def signedMinW (w : Nat) : Int := -((2 : Int) ^ (w - 1))
def signedMaxW (w : Nat) : Int := (2 : Int) ^ (w - 1) - 1
def unsignedMaxW (w : Nat) : Int := (2 : Int) ^ w - 1

def satCastM (a : Int) (w : Nat) (signed : Bool) : Int :=
  if signed then
    if a < signedMinW w then signedMinW w
    else if a > signedMaxW w then signedMaxW w
    else a
  else
    if a < 0 then 0
    else if a > unsignedMaxW w then unsignedMaxW w
    else a

theorem satCastM_bounds (a : Int) (w : Nat) (signed : Bool) :
    (if signed then signedMinW w else 0) ≤ satCastM a w signed ∧
    satCastM a w signed ≤ (if signed then signedMaxW w else unsignedMaxW w) := by
  cases signed with
  | true =>
      have hp : 0 < (2 : Int) ^ (w - 1) := Int.pow_pos (by decide : (0 : Int) < 2)
      have hle : signedMinW w ≤ signedMaxW w := by
        unfold signedMinW signedMaxW
        omega
      simp only [satCastM, ite_true]
      by_cases h1 : a < signedMinW w
      · rw [ite_eq_left h1]
        exact ⟨Int.le_refl (signedMinW w), hle⟩
      · rw [ite_eq_right h1]
        by_cases h2 : a > signedMaxW w
        · rw [ite_eq_left h2]
          exact ⟨hle, Int.le_refl (signedMaxW w)⟩
        · rw [ite_eq_right h2]
          constructor <;> omega
  | false =>
      have hpw : 0 < (2 : Int) ^ w := Int.pow_pos (by decide : (0 : Int) < 2)
      have hle : (0 : Int) ≤ unsignedMaxW w := by
        unfold unsignedMaxW
        omega
      simp only [satCastM, Bool.false_eq_true, ite_false]
      by_cases h1 : a < (0 : Int)
      · rw [ite_eq_left h1]
        exact ⟨Int.le_refl (0 : Int), hle⟩
      · rw [ite_eq_right h1]
        by_cases h2 : a > unsignedMaxW w
        · rw [ite_eq_left h2]
          exact ⟨hle, Int.le_refl (unsignedMaxW w)⟩
        · rw [ite_eq_right h2]
          constructor <;> omega

theorem satCastM_in_range (a : Int) (w : Nat) (signed : Bool)
    (hlo : (if signed then signedMinW w else 0) ≤ a)
    (hhi : a ≤ (if signed then signedMaxW w else unsignedMaxW w)) :
    satCastM a w signed = a := by
  cases signed with
  | true =>
      simp only [satCastM, ite_true] at hlo hhi ⊢
      have h1 : ¬ a < signedMinW w := by omega
      rw [ite_eq_right h1]
      have h2 : ¬ a > signedMaxW w := by omega
      rw [ite_eq_right h2]
  | false =>
      simp only [satCastM, Bool.false_eq_true, ite_false] at hlo hhi ⊢
      have h1 : ¬ a < (0 : Int) := by omega
      rw [ite_eq_right h1]
      have h2 : ¬ a > unsignedMaxW w := by omega
      rw [ite_eq_right h2]

theorem satCastM_idempotent (a : Int) (w : Nat) (signed : Bool) :
    satCastM (satCastM a w signed) w signed = satCastM a w signed := by
  have hb := satCastM_bounds a w signed
  exact satCastM_in_range (satCastM a w signed) w signed hb.1 hb.2

def wideBase (w : Nat) : Nat := 2 ^ w

def carryingAddM (a b c w : Nat) : Nat × Nat :=
  let sum := a + b + c
  (sum % wideBase w, sum / wideBase w)

theorem carryingAddM_spec (a b c w : Nat)
    (ha : a < 2 ^ w) (hb : b < 2 ^ w) (hc : c < 2) :
    let r := carryingAddM a b c w
    r.1 < 2 ^ w ∧ r.1 + r.2 * 2 ^ w = a + b + c ∧ r.2 ≤ 1 ∧
      (r.2 = 1 ↔ 2 ^ w ≤ a + b + c) := by
  let base := 2 ^ w
  have hbase : 0 < base := Nat.pow_pos (by decide : 0 < 2)
  have hmodlt : (a + b + c) % base < base := Nat.mod_lt _ hbase
  have hs : a + b + c < 2 * base := by
    unfold base
    omega
  have hqlt : (a + b + c) / base < 2 := by
    rw [Nat.div_lt_iff_lt_mul hbase]
    exact hs
  have hqle : (a + b + c) / base ≤ 1 := by omega
  have hrecon : (a + b + c) % base + ((a + b + c) / base) * base = a + b + c := by
    have h := Nat.mod_add_div (a + b + c) base
    rw [Nat.mul_comm] at h
    exact h
  have hiff : (a + b + c) / base = 1 ↔ base ≤ a + b + c := by
    constructor
    · intro hq
      have hge : 1 ≤ (a + b + c) / base := by omega
      have hmul := (Nat.le_div_iff_mul_le (k := base) (x := 1) (y := a + b + c) hbase).mp hge
      simpa using hmul
    · intro hle
      have hge : 1 ≤ (a + b + c) / base :=
        (Nat.le_div_iff_mul_le (k := base) (x := 1) (y := a + b + c) hbase).mpr (by simpa using hle)
      omega
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp only [carryingAddM, wideBase]
    exact hmodlt
  · simp only [carryingAddM, wideBase]
    exact hrecon
  · simp only [carryingAddM, wideBase]
    exact hqle
  · simp only [carryingAddM, wideBase]
    exact hiff

def borrowingSubM (a b br w : Nat) : Nat × Nat :=
  if b + br ≤ a then (a - (b + br), 0)
  else (2 ^ w + a - (b + br), 1)

theorem borrowingSubM_spec (a b br w : Nat)
    (ha : a < 2 ^ w) (hb : b < 2 ^ w) (hbr : br < 2) :
    let r := borrowingSubM a b br w
    r.1 < 2 ^ w ∧ r.2 ≤ 1 ∧
      (r.2 = 1 ↔ a < b + br) ∧
      r.1 + b + br = a + r.2 * 2 ^ w := by
  have hsumle : b + br ≤ 2 ^ w := by omega
  unfold borrowingSubM
  by_cases h : b + br ≤ a
  · rw [ite_eq_left h]
    refine ⟨?_, ?_, ?_, ?_⟩
    · omega
    · omega
    · constructor
      · intro hc; omega
      · intro hlt; omega
    · omega
  · have hlt : a < b + br := by omega
    rw [ite_eq_right h]
    refine ⟨?_, ?_, ?_, ?_⟩
    · omega
    · omega
    · constructor
      · intro _; exact hlt
      · intro _; rfl
    · omega

def wideningMulM (a b w : Nat) : Nat × Nat :=
  ((a * b) % 2 ^ w, (a * b) / 2 ^ w)

theorem wideningMulM_spec (a b w : Nat) :
    (wideningMulM a b w).1 < 2 ^ w ∧
    (wideningMulM a b w).1 + (wideningMulM a b w).2 * 2 ^ w = a * b := by
  constructor
  · unfold wideningMulM
    exact Nat.mod_lt _ (Nat.pow_pos (by decide : 0 < 2))
  · unfold wideningMulM
    have h := Nat.mod_add_div (a * b) (2 ^ w)
    rw [Nat.mul_comm (2 ^ w) ((a * b) / 2 ^ w)] at h
    exact h

def divEuclidM (a b : Int) : Int :=
  if a.tmod b < 0 then (if 0 < b then a.tdiv b - 1 else a.tdiv b + 1)
  else a.tdiv b

def remEuclidM (a b : Int) : Int :=
  if a.tmod b < 0 then (if 0 < b then a.tmod b + b else a.tmod b - b)
  else a.tmod b

def absIntM (b : Int) : Int := if 0 ≤ b then b else -b

theorem remEuclidM_bounds (a b : Int) (hb : b ≠ 0) :
    0 ≤ remEuclidM a b ∧ remEuclidM a b < absIntM b := by
  unfold remEuclidM absIntM
  by_cases hr : a.tmod b < 0
  · rw [ite_eq_left hr]
    by_cases hbpos : 0 < b
    · have hle0 : 0 ≤ b := by omega
      have hlo := Int.lt_tmod_of_pos a hbpos
      have hhi := Int.tmod_lt_of_pos a hbpos
      simp only [ite_eq_left hbpos, ite_eq_left hle0]
      omega
    · have hbneg : b < 0 := by omega
      have hle0 : ¬ (0 ≤ b) := by omega
      have hlo : b < a.tmod b := by
        have hp : 0 < -b := by omega
        have h := Int.lt_tmod_of_pos a (b := -b) hp
        rw [Int.tmod_neg] at h
        omega
      simp only [ite_eq_right hbpos, ite_eq_right hle0]
      omega
  · have hrge : 0 ≤ a.tmod b := by omega
    rw [ite_eq_right hr]
    by_cases hbpos : 0 < b
    · have hle0 : 0 ≤ b := by omega
      have hhi := Int.tmod_lt_of_pos a hbpos
      simp only [ite_eq_left hle0]
      exact ⟨hrge, hhi⟩
    · have hbneg : b < 0 := by omega
      have hle0 : ¬ (0 ≤ b) := by omega
      simp only [ite_eq_right hle0]
      have hhi : a.tmod b < -b := by
        have hp : 0 < -b := by omega
        have h := Int.tmod_lt_of_pos a (b := -b) hp
        rw [Int.tmod_neg] at h
        omega
      exact ⟨hrge, hhi⟩

theorem divEuclidM_spec (a b : Int) :
    a = divEuclidM a b * b + remEuclidM a b := by
  have hrec : a.tdiv b * b + a.tmod b = a := by
    rw [Int.mul_comm]
    exact Int.mul_tdiv_add_tmod a b
  unfold divEuclidM remEuclidM
  by_cases hr : a.tmod b < 0
  · rw [ite_eq_left hr]
    by_cases hbpos : 0 < b
    · rw [ite_eq_left hbpos]
      rw [Int.sub_mul, Int.one_mul]
      omega
    · rw [ite_eq_right hbpos]
      rw [Int.add_mul, Int.one_mul]
      omega
  · rw [ite_eq_right hr]
    omega

def isqrtM (x : Nat) : Nat := Nat.sqrt x

theorem isqrtM_sq_le (x : Nat) : isqrtM x * isqrtM x ≤ x :=
  Nat.sqrt_le x

theorem isqrtM_lt_succ_sq (x : Nat) :
    x < (isqrtM x + 1) * (isqrtM x + 1) :=
  Nat.lt_succ_sqrt x

def checkedIsqrtM (x : Int) : Option Nat :=
  if x < 0 then none else some (isqrtM x.toNat)

theorem checkedIsqrtM_spec (x : Int) :
    (x < 0 → checkedIsqrtM x = none) ∧
    (0 ≤ x → checkedIsqrtM x = some (isqrtM x.toNat)) := by
  constructor
  · intro h
    unfold checkedIsqrtM
    exact ite_eq_left h
  · intro h
    unfold checkedIsqrtM
    exact ite_eq_right (by omega)

theorem intOpsExamples :
    satCastM 300 8 false = 255 ∧ satCastM (-5) 8 false = 0 ∧
    satCastM 200 8 true = 127 ∧ satCastM (-200) 8 true = -128 ∧
    satCastM 127 8 true = 127 ∧ satCastM 255 8 false = 255 ∧
    divEuclidM (-7) 3 = -3 ∧ remEuclidM (-7) 3 = 2 ∧
    divEuclidM 7 (-3) = -2 ∧ remEuclidM 7 (-3) = 1 ∧
    divEuclidM (-7) (-3) = 3 ∧ remEuclidM (-7) (-3) = 2 ∧
    divEuclidM 6 3 = 2 ∧ remEuclidM 6 3 = 0 ∧
    wideningMulM 200 200 8 = (64, 156) := by
  decide

end IntOpsMore

/-! ## `plat3x.x`: terminal predicate, component/prefix enums, I/O wrapper state, capacity and command/env helpers -/

namespace Plat3More

def isTerminalM (h : Int) : Bool :=
  decide (h = 0) || decide (h = 1) || decide (h = 2)

theorem isTerminalM_iff (h : Int) :
    isTerminalM h = true ↔ h = 0 ∨ h = 1 ∨ h = 2 := by
  unfold isTerminalM
  rw [Bool.or_eq_true, Bool.or_eq_true, decide_eq_true_eq, decide_eq_true_eq,
    decide_eq_true_eq]
  constructor
  · intro hh
    cases hh with
    | inl hh1 =>
        cases hh1 with
        | inl h0 => exact Or.inl h0
        | inr h1 => exact Or.inr (Or.inl h1)
    | inr h2 => exact Or.inr (Or.inr h2)
  · intro hh
    cases hh with
    | inl h0 => exact Or.inl (Or.inl h0)
    | inr hh1 =>
        cases hh1 with
        | inl h1 => exact Or.inl (Or.inr h1)
        | inr h2 => exact Or.inr h2

inductive ComponentM where
  | curDir
  | parentDir
  | rootDir
  | prefix (value : String)
  | normal (value : String)

def componentAsOsStrM : ComponentM → String
  | .curDir => "."
  | .parentDir => ".."
  | .rootDir => "/"
  | .prefix v => v
  | .normal v => v

theorem componentAsOsStrM_spec :
    componentAsOsStrM .curDir = "." ∧
    componentAsOsStrM .parentDir = ".." ∧
    componentAsOsStrM .rootDir = "/" ∧
    (∀ v, componentAsOsStrM (.prefix v) = v ∧ componentAsOsStrM (.normal v) = v) := by
  refine ⟨rfl, rfl, rfl, ?_⟩
  intro v
  exact ⟨rfl, rfl⟩

inductive PrefixM where
  | verbatim
  | disk (value : String)
  | unc (value : String)
  | deviceNs (value : String)
  | verbatimDisk (value : String)
  | verbatimUnc (value : String)

def prefixIsVerbatimM : PrefixM → Bool
  | .verbatim => true
  | .disk _ => false
  | .unc _ => false
  | .deviceNs _ => false
  | .verbatimDisk _ => true
  | .verbatimUnc _ => true

theorem prefixIsVerbatimM_iff (p : PrefixM) :
    prefixIsVerbatimM p = true ↔
      p = .verbatim ∨ (∃ v, p = .verbatimDisk v) ∨ (∃ v, p = .verbatimUnc v) := by
  cases p with
  | verbatim => simp [prefixIsVerbatimM]
  | disk v => simp [prefixIsVerbatimM]
  | unc v => simp [prefixIsVerbatimM]
  | deviceNs v => simp [prefixIsVerbatimM]
  | verbatimDisk v => simp [prefixIsVerbatimM]
  | verbatimUnc v => simp [prefixIsVerbatimM]

structure BufReaderM where
  inner : Int

structure BufWriterM where
  inner : Int
  buffer : List Nat

structure LineWriterM where
  inner : Int

def bufReaderNewM (_buf : List Nat) : BufReaderM := ⟨0⟩
def bufReaderGetRefM (r : BufReaderM) : Int := r.inner
def bufReaderIntoInnerM (r : BufReaderM) : Int := r.inner

def bufWriterNewM (buf : List Nat) : BufWriterM := ⟨0, buf⟩
def bufWriterBufferM (w : BufWriterM) : List Nat := w.buffer
def bufWriterGetRefM (w : BufWriterM) : Int := w.inner
def bufWriterIntoInnerM (w : BufWriterM) : Int := w.inner
def bufWriterIntoPartsM (w : BufWriterM) : Int × List Nat := (w.inner, w.buffer)

def lineWriterNewM (_buf : List Nat) : LineWriterM := ⟨0⟩
def lineWriterIntoInnerM (w : LineWriterM) : Int := w.inner

theorem ioWrapperNew_getters (buf : List Nat) :
    bufReaderGetRefM (bufReaderNewM buf) = 0 ∧
    bufReaderIntoInnerM (bufReaderNewM buf) = 0 ∧
    bufWriterGetRefM (bufWriterNewM buf) = 0 ∧
    bufWriterIntoInnerM (bufWriterNewM buf) = 0 ∧
    bufWriterBufferM (bufWriterNewM buf) = buf ∧
    lineWriterIntoInnerM (lineWriterNewM buf) = 0 ∧
    (bufWriterIntoPartsM (bufWriterNewM buf)).1 =
      bufWriterGetRefM (bufWriterNewM buf) ∧
    (bufWriterIntoPartsM (bufWriterNewM buf)).2 =
      bufWriterBufferM (bufWriterNewM buf) := by
  simp [bufReaderGetRefM, bufReaderIntoInnerM, bufReaderNewM,
    bufWriterGetRefM, bufWriterIntoInnerM, bufWriterBufferM, bufWriterNewM,
    lineWriterIntoInnerM, lineWriterNewM, bufWriterIntoPartsM]

def osstringTryReserveOkM (len additional : Int) : Prop :=
  ¬ (additional < 0 ∨ len > 9223372036854775807 - additional)

theorem osstringTryReserveOkM_iff (len additional : Int) :
    osstringTryReserveOkM len additional ↔
      0 ≤ additional ∧ len + additional ≤ 9223372036854775807 := by
  unfold osstringTryReserveOkM
  constructor <;> intro h <;> omega

def envLookupM (k : Nat) : List (Nat × Nat) → Option Nat
  | [] => none
  | (k', v) :: rest => if k' = k then some v else envLookupM k rest

def envRemoveM (k : Nat) : List (Nat × Nat) → List (Nat × Nat)
  | [] => []
  | (k', v) :: rest =>
      if k' = k then envRemoveM k rest else (k', v) :: envRemoveM k rest

theorem envRemoveM_lookup_same (k : Nat) (l : List (Nat × Nat)) :
    envLookupM k (envRemoveM k l) = none := by
  induction l with
  | nil => rw [envRemoveM.eq_1, envLookupM.eq_1]
  | cons kv rest ih =>
      cases kv with
      | mk k' v =>
          have hrem := envRemoveM.eq_2 k k' v rest
          rw [hrem]
          by_cases h : k' = k
          · rw [ite_eq_left h]
            exact ih
          · rw [ite_eq_right h]
            rw [envLookupM.eq_2, ite_eq_right h]
            exact ih

theorem envRemoveM_lookup_other (k k' : Nat) (h : k' ≠ k)
    (l : List (Nat × Nat)) :
    envLookupM k' (envRemoveM k l) = envLookupM k' l := by
  induction l with
  | nil => rw [envRemoveM.eq_1]
  | cons kv rest ih =>
      cases kv with
      | mk k1 v =>
          have hrem := envRemoveM.eq_2 k k1 v rest
          rw [hrem]
          by_cases h1 : k1 = k
          · rw [ite_eq_left h1]
            have h1' : k1 ≠ k' := by intro hk; apply h; rw [← hk]; exact h1
            rw [envLookupM.eq_2, ite_eq_right h1']
            exact ih
          · rw [ite_eq_right h1]
            rw [envLookupM.eq_2, envLookupM.eq_2]
            by_cases h1' : k1 = k'
            · rw [ite_eq_left h1', ite_eq_left h1']
            · rw [ite_eq_right h1', ite_eq_right h1']
              exact ih

inductive StdioM where
  | inherit
  | null
  | piped
  | makePipe

structure CommandM where
  program : Nat
  args : List Nat
  cwd : Nat
  env : List (Nat × Nat)
  envClear : Bool
  stdout : StdioM
  stderr : StdioM

def commandNewM (program : Nat) : CommandM :=
  { program := program, args := [], cwd := 0, env := [],
    envClear := false, stdout := .inherit, stderr := .inherit }

def commandEnvRemoveM (c : CommandM) (k : Nat) : CommandM :=
  { c with env := envRemoveM k c.env }

def commandStdoutM (c : CommandM) (m : StdioM) : CommandM := { c with stdout := m }
def commandStderrM (c : CommandM) (m : StdioM) : CommandM := { c with stderr := m }

theorem commandEnvRemoveM_spec (c : CommandM) (k : Nat) :
    envLookupM k (commandEnvRemoveM c k).env = none ∧
    (commandEnvRemoveM c k).program = c.program ∧
    (commandEnvRemoveM c k).args = c.args ∧
    (commandEnvRemoveM c k).cwd = c.cwd ∧
    (commandEnvRemoveM c k).envClear = c.envClear ∧
    (commandEnvRemoveM c k).stdout = c.stdout ∧
    (commandEnvRemoveM c k).stderr = c.stderr := by
  simp [commandEnvRemoveM, envRemoveM_lookup_same]

theorem commandStdioSetters_spec (c : CommandM) (m : StdioM) :
    (commandStdoutM c m).stdout = m ∧
    (commandStdoutM c m).stderr = c.stderr ∧
    (commandStdoutM c m).program = c.program ∧
    (commandStdoutM c m).env = c.env ∧
    (commandStdoutM c m).envClear = c.envClear ∧
    (commandStderrM c m).stderr = m ∧
    (commandStderrM c m).stdout = c.stdout ∧
    (commandStderrM c m).program = c.program ∧
    (commandStderrM c m).env = c.env ∧
    (commandStderrM c m).envClear = c.envClear := by
  simp [commandStdoutM, commandStderrM]

end Plat3More

/-! ## `os3x.x`: raw-handle roundtrips, permissions, socket pathname, exit flags, constants and attribute builder -/

namespace Os3More

def asFdM (h : Int) : Int := h
def asRawFdM (h : Int) : Int := h
def fromRawFdM (fd : Int) : Int := fd
def intoRawFdM (h : Int) : Int := h
def borrowRawM (fd : Int) : Int := fd
def asHandleM (h : Int) : Int := h
def asRawHandleM (h : Int) : Int := h
def fromRawHandleM (h : Int) : Int := h
def intoRawHandleM (h : Int) : Int := h
def asSocketM (s : Int) : Int := s
def asRawSocketM (s : Int) : Int := s
def fromRawSocketM (s : Int) : Int := s
def intoRawSocketM (s : Int) : Int := s
def borrowRawHandleM (h : Int) : Int := h
def borrowRawSocketM (s : Int) : Int := s
def handleOrInvalidFromRawM (h : Int) : Int := h
def handleOrNullFromRawM (h : Int) : Int := h

def tryCloneM (h : Int) : Option Int := some h
def tryCloneToOwnedM (h : Int) : Option Int := some h

theorem rawHandles_roundtrip (h : Int) :
    fromRawFdM (intoRawFdM h) = h ∧
    asRawFdM (fromRawFdM h) = h ∧
    borrowRawM h = h ∧
    fromRawHandleM (intoRawHandleM h) = h ∧
    asRawHandleM (fromRawHandleM h) = h ∧
    fromRawSocketM (intoRawSocketM h) = h ∧
    asRawSocketM (fromRawSocketM h) = h ∧
    borrowRawHandleM h = h ∧
    borrowRawSocketM h = h ∧
    handleOrInvalidFromRawM h = h ∧
    handleOrNullFromRawM h = h := by
  simp [fromRawFdM, intoRawFdM, asRawFdM, borrowRawM,
    fromRawHandleM, intoRawHandleM, asRawHandleM, borrowRawHandleM,
    fromRawSocketM, intoRawSocketM, asRawSocketM, borrowRawSocketM,
    handleOrInvalidFromRawM, handleOrNullFromRawM]

theorem tryClone_some (h : Int) :
    tryCloneM h = some h ∧ tryCloneToOwnedM h = some h := by
  simp [tryCloneM, tryCloneToOwnedM]

structure PermM where
  mode : Int

def permFromModeM (m : Int) : PermM := ⟨m⟩
def permModeM (p : PermM) : Int := p.mode
def permSetModeM (p : PermM) (m : Int) : PermM := { p with mode := m }
def permFileAttrsM (p : PermM) : Int := p.mode
def permFromFileAttrsM (a : Int) : PermM := permFromModeM a
def permSetFileAttrsM (p : PermM) (a : Int) : PermM := permSetModeM p a

theorem permissions_mode_roundtrip (m : Int) :
    permModeM (permFromModeM m) = m ∧
    permFileAttrsM (permFromFileAttrsM m) = m ∧
    permModeM (permSetModeM (permFromModeM 0) m) = m ∧
    permModeM (permSetFileAttrsM (permFromModeM 0) m) = m := by
  simp [permModeM, permFromModeM, permFileAttrsM, permFromFileAttrsM,
    permSetModeM, permSetFileAttrsM]

structure UnixSocketAddrB where
  socketPath : String

def socketAddrFromPathnameM (p : String) : UnixSocketAddrB := ⟨p⟩
def socketAddrAsPathnameM (a : UnixSocketAddrB) : Option String :=
  if a.socketPath = "" then none else some a.socketPath
def socketAddrIsUnnamedM (a : UnixSocketAddrB) : Bool :=
  decide (a.socketPath = "")

theorem socketAddrFromPathname_spec (p : String) :
    socketAddrAsPathnameM (socketAddrFromPathnameM p) =
      (if p = "" then none else some p) ∧
    (socketAddrIsUnnamedM (socketAddrFromPathnameM p) = true ↔ p = "") := by
  unfold socketAddrFromPathnameM socketAddrAsPathnameM socketAddrIsUnnamedM
  by_cases h : p = ""
  · simp [h]
  · simp [h]

structure ExitStatusB where
  rawCode : Int

def exitStatusFromRawM (raw : Int) : ExitStatusB := ⟨raw⟩
def exitStatusIntoRawM (s : ExitStatusB) : Int := s.rawCode
def exitStatusCoreDumpedM (_s : ExitStatusB) : Bool := false
def exitStatusStoppedSignalM (_s : ExitStatusB) : Option Int := none
def exitStatusContinuedM (_s : ExitStatusB) : Bool := false
def exitCodeFromRawM (code : Int) : Int := code

theorem exitStatus_contract (s : ExitStatusB) (raw : Int) :
    exitStatusCoreDumpedM s = false ∧
    exitStatusStoppedSignalM s = none ∧
    exitStatusContinuedM s = false ∧
    exitStatusIntoRawM (exitStatusFromRawM raw) = raw ∧
    exitCodeFromRawM raw = raw := by
  simp [exitStatusCoreDumpedM, exitStatusStoppedSignalM, exitStatusContinuedM,
    exitStatusIntoRawM, exitStatusFromRawM, exitCodeFromRawM]

def os3xStdinM : Int := 0
def os3xStdoutM : Int := 1
def os3xStderrM : Int := 2
def dirEntryInoM (_path : String) : Int := 0
def fileTypeIsBlockDeviceM (_path : String) : Bool := false
def fileTypeIsCharDeviceM (_path : String) : Bool := false
def fileTypeIsFifoM (_path : String) : Bool := false
def fileTypeIsSocketM (_path : String) : Bool := false

theorem os3xPlatformConstants (path : String) :
    os3xStdinM = 0 ∧ os3xStdoutM = 1 ∧ os3xStderrM = 2 ∧
    dirEntryInoM path = 0 ∧
    fileTypeIsBlockDeviceM path = false ∧
    fileTypeIsCharDeviceM path = false ∧
    fileTypeIsFifoM path = false ∧
    fileTypeIsSocketM path = false := by
  simp [os3xStdinM, os3xStdoutM, os3xStderrM, dirEntryInoM,
    fileTypeIsBlockDeviceM, fileTypeIsCharDeviceM, fileTypeIsFifoM,
    fileTypeIsSocketM]

structure PtAttrListM where
  attributes : List Nat

structure PtAttrBuilderM where
  attributes : List Nat

def ptAttrBuilderNewM : PtAttrBuilderM := ⟨[]⟩
def ptAttrBuilderAttributeM (b : PtAttrBuilderM) (a : Nat) : PtAttrBuilderM :=
  { b with attributes := b.attributes ++ [a] }
def ptAttrBuilderRawAttributeM (b : PtAttrBuilderM) (a : Nat) : PtAttrBuilderM :=
  ptAttrBuilderAttributeM b a
def ptAttrBuilderFinishM (b : PtAttrBuilderM) : PtAttrListM := ⟨b.attributes⟩
def ptAttrBuildM (l : PtAttrListM) : PtAttrListM := l

theorem ptAttrBuilder_spec (b : PtAttrBuilderM) (a : Nat) :
    (ptAttrBuilderAttributeM b a).attributes = b.attributes ++ [a] ∧
    (ptAttrBuilderRawAttributeM b a).attributes = b.attributes ++ [a] ∧
    (ptAttrBuilderAttributeM b a).attributes.length = b.attributes.length + 1 ∧
    (ptAttrBuilderFinishM b).attributes = b.attributes ∧
    ptAttrBuildM (ptAttrBuilderFinishM b) = ptAttrBuilderFinishM b := by
  simp [ptAttrBuilderAttributeM, ptAttrBuilderRawAttributeM,
    ptAttrBuilderFinishM, ptAttrBuildM]

def commandFlagM (value : Int) : Int := value
def commandArg0M (c : Int) (_value : Int) : Int := c
def commandBeforeExecM (c : Int) (_hook : Int) : Int := c
def commandGidM (c : Int) (_value : Int) : Int := c
def commandGroupsM (c : Int) (_values : List Int) : Int := c
def commandPreExecM (c : Int) (_hook : Int) : Int := c
def commandProcessGroupM (c : Int) (_value : Int) : Int := c
def commandSetsidM (c : Int) : Int := c
def commandUidM (c : Int) (_value : Int) : Int := c
def asPthreadTM (h : Int) : Int := h
def intoPthreadTM (h : Int) : Int := h

theorem commandExtensions_identity (c : Int) (v : Int) (vals : List Int) :
    commandFlagM v = v ∧
    commandArg0M c v = c ∧
    commandBeforeExecM c v = c ∧
    commandGidM c v = c ∧
    commandGroupsM c vals = c ∧
    commandPreExecM c v = c ∧
    commandProcessGroupM c v = c ∧
    commandSetsidM c = c ∧
    commandUidM c v = c ∧
    intoPthreadTM (asPthreadTM v) = v := by
  simp [commandFlagM, commandArg0M, commandBeforeExecM, commandGidM,
    commandGroupsM, commandPreExecM, commandProcessGroupM, commandSetsidM,
    commandUidM, asPthreadTM, intoPthreadTM]

end Os3More
end XDesign.Stdlib.CompatRustMoreB
