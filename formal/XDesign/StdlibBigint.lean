/-
  XDesign.Stdlib.Bigint
  ---------------------
  Lean model and proofs for X's `bigint` module (`stdlib/core/math/bigint.x`).

  Model conventions
  * X `BigInt` is sign-magnitude with little-endian base `10^9` limbs.
    Lean models magnitudes as `List Nat` (little-endian limbs) and sign
    pairs as `Bool × List Nat` (`true` = negative).
  * `trimLimbs` mirrors `bigint_trim_limbs`; `fromLimbs` mirrors
    `bigint_from_limbs`.
  * `addLimbs` mirrors the magnitude addition loop (`bigint_mag_add`);
    `addLimbs_val` proves it computes mathematical magnitude addition
    (`rawVal (addLimbs xs ys c) = rawVal xs + rawVal ys + c`).
    Subtraction, multiplication, division, shifts, parsing/formatting and
    signed sign-magnitude wrappers are not modelled in this file.
-/
namespace XDesign.Stdlib.Bigint

abbrev B : Nat := 1000000000

abbrev Limbs := List Nat

theorem B_pos : 0 < B := by decide

theorem B_mul_pos {n : Nat} (h : 0 < n) : 0 < B * n :=
  Nat.mul_pos B_pos h

theorem B_mul_mono {m n : Nat} (h : m ≤ n) : B * m ≤ B * n :=
  Nat.mul_le_mul_left B h

/-- Numeric value of little-endian base-`B` limbs. -/
def rawVal (ls : Limbs) : Nat :=
  match ls with
  | [] => 0
  | l :: rest => l + B * rawVal rest

theorem rawVal_nonneg (ls : Limbs) : 0 ≤ rawVal ls :=
  Nat.zero_le _

theorem rawVal_eq_zero_iff (ls : Limbs) : rawVal ls = 0 ↔ ∀ x ∈ ls, x = 0 := by
  induction ls with
  | nil => simp [rawVal]
  | cons l rest ih =>
    simp only [rawVal, List.mem_cons]
    constructor
    · intro h
      by_cases hrest0 : rawVal rest = 0
      · have hrest : ∀ x ∈ rest, x = 0 := ih.mp hrest0
        intro x hx
        rcases hx with hxl | hx
        · rw [hxl]
          have hbl : l + B * rawVal rest = 0 := h
          rw [hrest0] at hbl
          simp at hbl
          exact hbl
        · exact hrest x hx
      · have hpos : 0 < rawVal rest := by omega
        have hm : 0 < B * rawVal rest := B_mul_pos hpos
        omega
    · intro h
      have hrest : ∀ x ∈ rest, x = 0 := fun x hx => h x (Or.inr hx)
      have hrest0 : rawVal rest = 0 := ih.mpr hrest
      have hl : l = 0 := h l (Or.inl rfl)
      show l + B * rawVal rest = 0
      rw [hl, hrest0]
      simp

/-- Core high-zero stripper: returns `[]` iff all limbs are zero. -/
def trimCore : Limbs → Limbs
  | [] => []
  | l :: rest =>
      match trimCore rest with
      | [] => if l = 0 then [] else [l]
      | t => l :: t

/-- `bigint_trim_limbs` (`bigint.x:36`). -/
def trimLimbs (ls : Limbs) : Limbs :=
  match trimCore ls with
  | [] => [0]
  | t => t

theorem trimCore_nil_iff (ls : Limbs) : trimCore ls = [] ↔ rawVal ls = 0 := by
  induction ls with
  | nil => simp [trimCore, rawVal]
  | cons l rest ih =>
    have hdef : trimCore (l :: rest) =
        (match trimCore rest with
         | [] => if l = 0 then [] else [l]
         | t => l :: t) := rfl
    rw [hdef]
    cases h : trimCore rest with
    | nil =>
      have hrest0 : rawVal rest = 0 := ih.mp h
      simp [h, rawVal, hrest0]
    | cons r rs =>
      have hrestn : rawVal rest ≠ 0 := by
        intro hr
        have hn : trimCore rest = [] := ih.mpr hr
        rw [h] at hn
        exact absurd hn (by simp)
      have hpos : 0 < rawVal rest := by omega
      have hm : 0 < B * rawVal rest := B_mul_pos hpos
      have hcons : rawVal (l :: rest) = l + B * rawVal rest := rfl
      simp only [h, List.cons.injEq, reduceCtorEq, false_and]
      constructor
      · intro hc; exact absurd hc (by simp)
      · intro h0; rw [hcons] at h0; omega

theorem rawVal_trimCore (ls : Limbs) : rawVal (trimCore ls) = rawVal ls := by
  induction ls with
  | nil => rfl
  | cons l rest ih =>
    have hdef : trimCore (l :: rest) =
        (match trimCore rest with
         | [] => if l = 0 then [] else [l]
         | t => l :: t) := rfl
    rw [hdef]
    cases h : trimCore rest with
    | nil =>
      have hrest0 : rawVal rest = 0 := (trimCore_nil_iff rest).mp h
      by_cases hl : l = 0
      · subst hl; simp [rawVal, hrest0]
      · simp [hl, rawVal, hrest0]
    | cons r rs =>
      have hih := ih
      rw [h] at hih
      have hraw : rawVal (r :: rs) = r + B * rawVal rs := rfl
      show l + B * (r + B * rawVal rs) = l + B * rawVal rest
      rw [← hraw, hih]

theorem rawVal_trimLimbs (ls : Limbs) : rawVal (trimLimbs ls) = rawVal ls := by
  unfold trimLimbs
  cases h : trimCore ls with
  | nil =>
    have h0 : rawVal ls = 0 := (trimCore_nil_iff ls).mp h
    simp [rawVal, h0]
  | cons r rs =>
    have h1 : rawVal (trimCore ls) = rawVal ls := rawVal_trimCore ls
    rw [← h1]
    simp [h]

theorem trimLimbs_zero_iff (ls : Limbs) : trimLimbs ls = [0] ↔ rawVal ls = 0 := by
  constructor
  · intro h
    have := rawVal_trimLimbs ls
    rw [h] at this
    simp [rawVal] at this
    exact this.symm
  · intro h
    unfold trimLimbs
    have hc : trimCore ls = [] := (trimCore_nil_iff ls).mpr h
    rw [hc]

/-- `bigint_from_limbs` (`bigint.x:50`): normalize limbs, zero sign. -/
def fromLimbs (neg : Bool) (ls : Limbs) : Bool × Limbs :=
  let t := trimLimbs ls
  if t = [0] then (false, t) else (neg, t)

theorem rawVal_fromLimbs (neg : Bool) (ls : Limbs) :
    rawVal (fromLimbs neg ls).2 = rawVal ls := by
  unfold fromLimbs
  by_cases h : trimLimbs ls = [0]
  · simp only [h, ite_true]
    have h0 : rawVal ls = 0 := (trimLimbs_zero_iff ls).mp h
    simp only [rawVal]
    exact h0.symm
  · simp only [h, ite_false]
    exact rawVal_trimLimbs ls

theorem fromLimbs_zero (neg : Bool) (ls : Limbs) (h : rawVal ls = 0) :
    fromLimbs neg ls = (false, [0]) := by
  unfold fromLimbs
  have ht : trimLimbs ls = [0] := (trimLimbs_zero_iff ls).mpr h
  simp [ht]

theorem fromLimbs_nonzero (neg : Bool) (ls : Limbs) (h : rawVal ls ≠ 0) :
    fromLimbs neg ls = (neg, trimLimbs ls) := by
  unfold fromLimbs
  have ht : trimLimbs ls ≠ [0] := fun he => h ((trimLimbs_zero_iff ls).mp he)
  simp [ht]

/-- `bigint_mag_add` (`bigint.x:241`), structural recursion. -/
def addLimbs : Limbs → Limbs → Nat → Limbs
  | [], [], c => if c = 0 then [] else [c]
  | [], y :: ys, c => (y + c) % B :: addLimbs [] ys ((y + c) / B)
  | x :: xs, [], c => (x + c) % B :: addLimbs xs [] ((x + c) / B)
  | x :: xs, y :: ys, c => (x + y + c) % B :: addLimbs xs ys ((x + y + c) / B)

theorem rawVal_pair_val (a b c d : Nat)
    (h : c + B * d = a + B * b) : c + B * d = a + B * b := h

theorem mod_add_mul_div (n : Nat) : n % B + B * (n / B) = n := by
  have h := Nat.div_add_mod n B
  rw [Nat.add_comm] at h
  exact h

theorem addLimbs_val (xs ys : Limbs) (c : Nat) :
    rawVal (addLimbs xs ys c) = rawVal xs + rawVal ys + c := by
  induction xs using List.recOn generalizing ys c with
  | nil =>
    induction ys using List.recOn generalizing c with
    | nil =>
      rw [addLimbs.eq_1]
      by_cases hc : c = 0
      · subst hc; simp [rawVal]
      · simp [rawVal, hc]
    | cons y ys ih =>
      rw [addLimbs.eq_2]
      have hval : rawVal ((y + c) % B :: addLimbs [] ys ((y + c) / B)) =
          (y + c) % B + B * (rawVal [] + rawVal ys + (y + c) / B) := by
        change (y + c) % B + B * rawVal (addLimbs [] ys ((y + c) / B)) = _
        rw [ih]
      rw [hval]
      have hconsy : rawVal (y :: ys) = y + B * rawVal ys := rfl
      rw [hconsy]
      have hzero : rawVal [] = 0 := rfl
      rw [hzero]
      simp only [Nat.zero_add]
      calc
        (y + c) % B + B * (rawVal ys + (y + c) / B)
            = (y + c) % B + (B * rawVal ys + B * ((y + c) / B)) := by rw [Nat.mul_add]
        _ = ((y + c) % B + B * ((y + c) / B)) + B * rawVal ys := by ac_rfl
        _ = (y + c) + B * rawVal ys := by rw [mod_add_mul_div]
        _ = y + B * rawVal ys + c := by ac_rfl
  | cons x xs ih =>
    induction ys using List.recOn generalizing c with
    | nil =>
      rw [addLimbs.eq_3]
      have hval : rawVal ((x + c) % B :: addLimbs xs [] ((x + c) / B)) =
          (x + c) % B + B * (rawVal xs + rawVal [] + (x + c) / B) := by
        change (x + c) % B + B * rawVal (addLimbs xs [] ((x + c) / B)) = _
        rw [ih]
      rw [hval]
      have hconsx : rawVal (x :: xs) = x + B * rawVal xs := rfl
      rw [hconsx]
      have hzero : rawVal [] = 0 := rfl
      rw [hzero, Nat.add_zero]
      calc
        (x + c) % B + B * (rawVal xs + (x + c) / B)
            = (x + c) % B + (B * rawVal xs + B * ((x + c) / B)) := by rw [Nat.mul_add]
        _ = ((x + c) % B + B * ((x + c) / B)) + B * rawVal xs := by ac_rfl
        _ = (x + c) + B * rawVal xs := by rw [mod_add_mul_div]
        _ = x + B * rawVal xs + c := by ac_rfl
    | cons y ys ih2 =>
      rw [addLimbs.eq_4]
      have hval : rawVal ((x + y + c) % B :: addLimbs xs ys ((x + y + c) / B)) =
          (x + y + c) % B + B * (rawVal xs + rawVal ys + (x + y + c) / B) := by
        change (x + y + c) % B + B * rawVal (addLimbs xs ys ((x + y + c) / B)) = _
        rw [ih]
      rw [hval]
      have hconsx : rawVal (x :: xs) = x + B * rawVal xs := rfl
      have hconsy : rawVal (y :: ys) = y + B * rawVal ys := rfl
      rw [hconsx, hconsy]
      calc
        (x + y + c) % B + B * (rawVal xs + rawVal ys + (x + y + c) / B)
            = (x + y + c) % B + (B * (rawVal xs + rawVal ys) + B * ((x + y + c) / B)) := by
              rw [Nat.mul_add]
        _ = ((x + y + c) % B + B * ((x + y + c) / B)) + B * (rawVal xs + rawVal ys) := by ac_rfl
        _ = (x + y + c) + B * (rawVal xs + rawVal ys) := by rw [mod_add_mul_div]
        _ = (x + y + c) + (B * rawVal xs + B * rawVal ys) := by rw [Nat.mul_add]
        _ = (x + B * rawVal xs) + (y + B * rawVal ys) + c := by ac_rfl

/-! ### Limb multiplication by a scalar, exponentiation, gcd and shifts -/

/-- Carry-propagation tail of `bigint_mag_mul_limb`. -/
def carryLimbs (c : Nat) : Limbs :=
  if c = 0 then []
  else (c % B) :: carryLimbs (c / B)
termination_by c
decreasing_by
  have hc : 0 < c := Nat.pos_of_ne_zero (by omega)
  exact Nat.div_lt_self hc (by decide : 1 < B)

theorem carryLimbs_val (c : Nat) : rawVal (carryLimbs c) = c := by
  induction c using Nat.strongRecOn with
  | ind c ih =>
    by_cases hc : c = 0
    · subst hc
      unfold carryLimbs
      rw [if_pos rfl]
      simp [rawVal]
    · have hdiv : c / B < c :=
        Nat.div_lt_self (Nat.pos_of_ne_zero hc) (by decide : 1 < B)
      unfold carryLimbs
      rw [if_neg hc]
      show c % B + B * rawVal (carryLimbs (c / B)) = c
      rw [ih (c / B) hdiv]
      exact mod_add_mul_div c

/-- Limb loop of `bigint_mag_mul_limb` (`bigint.x:409`). -/
def mulLimbLoop : Limbs → Nat → Nat → Limbs
  | [], _, carry => carryLimbs carry
  | x :: xs, factor, carry =>
      ((x * factor + carry) % B) :: mulLimbLoop xs factor ((x * factor + carry) / B)

theorem mulLimbLoop_val (xs : Limbs) (factor carry : Nat) :
    rawVal (mulLimbLoop xs factor carry) = rawVal xs * factor + carry := by
  induction xs generalizing carry with
  | nil =>
    change rawVal (carryLimbs carry) = 0 * factor + carry
    rw [carryLimbs_val]
    simp
  | cons x xs ih =>
    change rawVal (((x * factor + carry) % B) ::
        mulLimbLoop xs factor ((x * factor + carry) / B)) =
      (x + B * rawVal xs) * factor + carry
    have hconsval : rawVal (((x * factor + carry) % B) ::
        mulLimbLoop xs factor ((x * factor + carry) / B)) =
        (x * factor + carry) % B +
          B * rawVal (mulLimbLoop xs factor ((x * factor + carry) / B)) := rfl
    rw [hconsval, ih]
    have hdecomp : (x * factor + carry) % B +
        B * ((x * factor + carry) / B) = x * factor + carry :=
      mod_add_mul_div (x * factor + carry)
    calc
      (x * factor + carry) % B + B * (rawVal xs * factor + (x * factor + carry) / B)
          = (x * factor + carry) % B +
              (B * (rawVal xs * factor) + B * ((x * factor + carry) / B)) := by
            rw [Nat.mul_add]
      _ = ((x * factor + carry) % B + B * ((x * factor + carry) / B)) +
              B * (rawVal xs * factor) := by ac_rfl
      _ = (x * factor + carry) + B * (rawVal xs * factor) := by rw [hdecomp]
      _ = (x + B * rawVal xs) * factor + carry := by
            rw [Nat.add_mul]
            ac_rfl

/-- `bigint_mag_mul_limb` (`bigint.x:409`), including zero padding and trim. -/
def mulLimb (xs : Limbs) (factor : Nat) : Limbs :=
  let r := mulLimbLoop xs factor 0
  trimLimbs (if r = [] then [0] else r)

theorem mulLimb_val (xs : Limbs) (factor : Nat) :
    rawVal (mulLimb xs factor) = rawVal xs * factor := by
  unfold mulLimb
  dsimp only
  have hr : rawVal (mulLimbLoop xs factor 0) = rawVal xs * factor := by
    have := mulLimbLoop_val xs factor 0
    simpa using this
  by_cases he : mulLimbLoop xs factor 0 = []
  · rw [if_pos he]
    rw [rawVal_trimLimbs]
    have h0 : rawVal xs * factor = 0 := by rw [← hr, he]; rfl
    rw [h0]
    simp [rawVal]
  · rw [if_neg he]
    rw [rawVal_trimLimbs]
    exact hr

theorem mulLimb_zero (xs : Limbs) : rawVal (mulLimb xs 0) = 0 := by
  rw [mulLimb_val, Nat.mul_zero]

theorem mulLimb_one (xs : Limbs) : rawVal (mulLimb xs 1) = rawVal xs := by
  rw [mulLimb_val, Nat.mul_one]

/-- Magnitude exponentiation loop of `bigint_pow` (`bigint.x:625`). -/
def powLoop (result factor n : Nat) : Nat :=
  if n = 0 then result
  else
    let result' := if n % 2 = 1 then result * factor else result
    let n' := n / 2
    let factor' := if n' > 0 then factor * factor else factor
    powLoop result' factor' n'
termination_by n
decreasing_by
  have hn : 0 < n := Nat.pos_of_ne_zero (by omega)
  exact Nat.div_lt_self hn (by decide : 1 < 2)

theorem powLoop_zero (result factor : Nat) : powLoop result factor 0 = result := by
  unfold powLoop
  rw [if_pos rfl]

theorem pow_fact_two_mul (factor k : Nat) :
    factor ^ (2 * k) = (factor * factor) ^ k := by
  calc
    factor ^ (2 * k) = (factor ^ 2) ^ k := by rw [Nat.pow_mul]
    _ = (factor * factor) ^ k := by rw [Nat.pow_two]

theorem pow_fact_two_mul_succ (factor k : Nat) :
    factor ^ (2 * k + 1) = factor * (factor * factor) ^ k := by
  calc
    factor ^ (2 * k + 1) = factor ^ (2 * k) * factor := by
      rw [Nat.pow_add, Nat.pow_one]
    _ = (factor ^ 2) ^ k * factor := by rw [Nat.pow_mul]
    _ = (factor * factor) ^ k * factor := by rw [Nat.pow_two]
    _ = factor * (factor * factor) ^ k := by rw [Nat.mul_comm]

theorem powLoop_eq (result factor n : Nat) :
    powLoop result factor n = result * factor ^ n := by
  induction n using Nat.strongRecOn generalizing result factor with
  | ind n ih =>
    by_cases hn : n = 0
    · subst hn
      rw [powLoop_zero]
      simp
    · have hnpos : 0 < n := Nat.pos_of_ne_zero hn
      have hdiv : n / 2 < n := Nat.div_lt_self hnpos (by decide : 1 < 2)
      have hmodlt : n % 2 < 2 := Nat.mod_lt n (by decide : 0 < 2)
      have hdecomp : n = 2 * (n / 2) + n % 2 := (Nat.div_add_mod n 2).symm
      unfold powLoop
      rw [if_neg hn]
      dsimp only
      by_cases hodd : n % 2 = 1
      · rw [if_pos hodd]
        by_cases hn' : n / 2 = 0
        · have hn1 : n = 1 := by omega
          rw [if_neg (by omega), hn', powLoop_zero]
          rw [hn1]
          simp
        · have hn'pos : n / 2 > 0 := Nat.pos_of_ne_zero hn'
          rw [if_pos hn'pos]
          have hrec := ih (n / 2) hdiv (result * factor) (factor * factor)
          rw [hrec]
          have hn_eq : n = 2 * (n / 2) + 1 := by omega
          have hpow_odd : factor ^ n = factor * (factor * factor) ^ (n / 2) :=
            (congrArg (fun k => factor ^ k) hn_eq).trans
              (pow_fact_two_mul_succ factor (n / 2))
          rw [hpow_odd]
          ac_rfl
      · have heven : n % 2 = 0 := by omega
        have hn'pos_ne : n / 2 ≠ 0 := by omega
        have hn'pos : n / 2 > 0 := Nat.pos_of_ne_zero hn'pos_ne
        rw [if_neg hodd, if_pos hn'pos]
        have hrec := ih (n / 2) hdiv result (factor * factor)
        rw [hrec]
        have hn_eq : n = 2 * (n / 2) := by omega
        have hpow_even : factor ^ n = (factor * factor) ^ (n / 2) :=
          (congrArg (fun k => factor ^ k) hn_eq).trans
            (pow_fact_two_mul factor (n / 2))
        rw [hpow_even]

theorem powLoop_base (factor n : Nat) :
    powLoop 1 factor n = factor ^ n := by
  rw [powLoop_eq]
  simp

/-- Euclidean gcd loop of `bigint_gcd` (`bigint.x:681`), on magnitudes. -/
def gcdLoop (x y : Nat) : Nat :=
  if y = 0 then x else gcdLoop y (x % y)
termination_by y
decreasing_by
  have hy : 0 < y := Nat.pos_of_ne_zero (by omega)
  exact Nat.mod_lt x hy

theorem gcdLoop_eq (x y : Nat) : gcdLoop x y = Nat.gcd x y := by
  induction y using Nat.strongRecOn generalizing x with
  | ind y ih =>
    by_cases hy : y = 0
    · unfold gcdLoop
      rw [if_pos hy]
      rw [hy]
      exact (Nat.gcd_zero_right x).symm
    · have hmod : x % y < y := Nat.mod_lt x (Nat.pos_of_ne_zero hy)
      unfold gcdLoop
      rw [if_neg hy]
      rw [ih (x % y) hmod y]
      rw [Nat.gcd_comm y (x % y), ← Nat.gcd_rec y x, Nat.gcd_comm y x]

theorem gcdLoop_symm (x y : Nat) : gcdLoop x y = gcdLoop y x := by
  rw [gcdLoop_eq, gcdLoop_eq, Nat.gcd_comm]

theorem gcdLoop_zero_right (x : Nat) : gcdLoop x 0 = x := by
  unfold gcdLoop
  rw [if_pos rfl]

/-- Natural-magnitude models of `bigint_shift_left` (`bigint.x:700`) and
    `bigint_shift_right` (`bigint.x:711`). -/
def shiftLeftMag (v count : Nat) : Nat := v * 2 ^ count
def shiftRightMag (v count : Nat) : Nat := v / 2 ^ count

theorem shiftLeftMag_zero (v : Nat) : shiftLeftMag v 0 = v := by
  unfold shiftLeftMag
  simp

theorem shiftRightMag_zero (v : Nat) : shiftRightMag v 0 = v := by
  unfold shiftRightMag
  simp

theorem shiftLeftMag_add (v a b : Nat) :
    shiftLeftMag v (a + b) = shiftLeftMag (shiftLeftMag v a) b := by
  unfold shiftLeftMag
  rw [Nat.pow_add]
  rw [Nat.mul_assoc]

theorem shiftRightMag_add (v a b : Nat) :
    shiftRightMag v (a + b) = shiftRightMag (shiftRightMag v a) b := by
  unfold shiftRightMag
  rw [Nat.pow_add, Nat.div_div_eq_div_mul]

theorem shiftRightMag_shiftLeftMag (v count : Nat) :
    shiftRightMag (shiftLeftMag v count) count = v := by
  unfold shiftRightMag shiftLeftMag
  exact Nat.mul_div_left v (Nat.pow_pos (by decide : 0 < 2))

theorem shiftLeftMag_lt (v count : Nat) (hv : 0 < v) :
    0 < shiftLeftMag v count := by
  unfold shiftLeftMag
  exact Nat.mul_pos hv (Nat.pow_pos (by decide : 0 < 2))

/-! ### Decimal chunk parsing and formatting -/

/-- Decimal digit lists (digits are numeric `0..9`, not ASCII codes). -/
def Digits (ds : List Nat) : Prop := ∀ d ∈ ds, d < 10

/-- Left-to-right decimal accumulation matching the chunk loop in
    `bigint_parse` (`bigint.x:122`). -/
def digitsValueAux (acc : Nat) : List Nat → Nat
  | [] => acc
  | d :: ds => digitsValueAux (acc * 10 + d) ds

def digitsValue (ds : List Nat) : Nat := digitsValueAux 0 ds

theorem digitsValueAux_append_single (acc : Nat) (xs : List Nat) (d : Nat) :
    digitsValueAux acc (xs ++ [d]) = digitsValueAux acc xs * 10 + d := by
  induction xs generalizing acc with
  | nil => rfl
  | cons x xs ih =>
    change digitsValueAux (acc * 10 + x) (xs ++ [d]) =
      digitsValueAux (acc * 10 + x) xs * 10 + d
    exact ih (acc * 10 + x)

theorem digitsValueAux_lt (acc : Nat) (ds : List Nat) (h : Digits ds) :
    digitsValueAux acc ds < (acc + 1) * 10 ^ ds.length := by
  induction ds generalizing acc with
  | nil => simp [digitsValueAux]
  | cons d ds ih =>
    have hd : d < 10 := h d (by simp)
    have hrest : Digits ds := by
      intro x hx; exact h x (by simp [hx])
    have hrec := ih (acc * 10 + d) hrest
    have hcoeff : acc * 10 + d + 1 ≤ (acc + 1) * 10 := by omega
    have hmul : (acc * 10 + d + 1) * 10 ^ ds.length ≤
        ((acc + 1) * 10) * 10 ^ ds.length :=
      Nat.mul_le_mul_right (10 ^ ds.length) hcoeff
    calc
      digitsValueAux acc (d :: ds)
          = digitsValueAux (acc * 10 + d) ds := rfl
      _ < (acc * 10 + d + 1) * 10 ^ ds.length := hrec
      _ ≤ ((acc + 1) * 10) * 10 ^ ds.length := hmul
      _ = (acc + 1) * 10 ^ (ds.length + 1) := by
            rw [Nat.pow_succ, Nat.mul_assoc, Nat.mul_comm 10 (10 ^ ds.length)]

theorem digitsValue_lt_pow (ds : List Nat) (h : Digits ds) :
    digitsValue ds < 10 ^ ds.length := by
  have hlt := digitsValueAux_lt 0 ds h
  simpa [digitsValue] using hlt

theorem digitsValue_lt_B (ds : List Nat) (h : Digits ds) (hlen : ds.length ≤ 9) :
    digitsValue ds < B := by
  have hlt := digitsValue_lt_pow ds h
  have hle : 10 ^ ds.length ≤ 10 ^ 9 :=
    Nat.pow_le_pow_right (by decide : 0 < 10) hlen
  have hB : (10 : Nat) ^ 9 = B := by decide
  rw [hB] at hle
  omega

/-- Little-endian decimal digit value, used to relate reversed digit lists. -/
def littleValue : List Nat → Nat
  | [] => 0
  | d :: ds => d + 10 * littleValue ds

theorem digitsValueAux_reverse (ds : List Nat) (acc : Nat) :
    digitsValueAux acc ds.reverse = acc * 10 ^ ds.length + littleValue ds := by
  induction ds generalizing acc with
  | nil => simp [digitsValueAux, littleValue]
  | cons d ds ih =>
    rw [List.reverse_cons, digitsValueAux_append_single, ih]
    simp only [List.length_cons, littleValue, Nat.pow_succ]
    calc
      (acc * 10 ^ ds.length + littleValue ds) * 10 + d
          = (acc * 10 ^ ds.length) * 10 + littleValue ds * 10 + d := by
            rw [Nat.add_mul]
      _ = acc * (10 ^ ds.length * 10) + (d + 10 * littleValue ds) := by
            rw [Nat.mul_assoc, Nat.mul_comm (littleValue ds) 10]
            ac_rfl

theorem digitsValue_reverse (ds : List Nat) :
    digitsValue ds.reverse = littleValue ds := by
  unfold digitsValue
  have h := digitsValueAux_reverse ds 0
  simpa using h

/-- `n` low decimal digits, least-significant first. -/
def digitsLeast : Nat → Nat → List Nat
  | 0, _ => []
  | n + 1, v => (v % 10) :: digitsLeast n (v / 10)

theorem littleValue_digitsLeast (n v : Nat) :
    littleValue (digitsLeast n v) = v % 10 ^ n := by
  induction n generalizing v with
  | zero =>
    show 0 = v % 10 ^ 0
    rw [show (10 : Nat) ^ 0 = 1 by decide, Nat.mod_one]
  | succ n ih =>
    change v % 10 + 10 * littleValue (digitsLeast n (v / 10)) =
      v % 10 ^ (n + 1)
    rw [ih (v / 10)]
    have hMpos : 0 < 10 ^ n := Nat.pow_pos (by decide : 0 < 10)
    have hvdecomp : v = (v % 10) + 10 * (v / 10) := by
      have h := Nat.div_add_mod v 10
      rw [Nat.add_comm] at h
      exact h.symm
    have hqdecomp : v / 10 = (v / 10 % 10 ^ n) + 10 ^ n * ((v / 10) / 10 ^ n) := by
      have h := Nat.div_add_mod (v / 10) (10 ^ n)
      rw [Nat.add_comm] at h
      exact h.symm
    have hcombined : v = ((v % 10) + 10 * (v / 10 % 10 ^ n)) +
        (10 * 10 ^ n) * ((v / 10) / 10 ^ n) := by
      calc
        v = (v % 10) + 10 * (v / 10) := hvdecomp
        _ = (v % 10) + 10 * ((v / 10 % 10 ^ n) +
              10 ^ n * ((v / 10) / 10 ^ n)) :=
            congrArg (fun q => (v % 10) + 10 * q) hqdecomp
        _ = ((v % 10) + 10 * (v / 10 % 10 ^ n)) +
              (10 * 10 ^ n) * ((v / 10) / 10 ^ n) := by
            rw [Nat.mul_add, Nat.mul_assoc]
            ac_rfl
    have hqmod := Nat.mod_lt (v / 10) hMpos
    have h2' : v / 10 % 10 ^ n + 1 ≤ 10 ^ n := by omega
    have hm : 10 * (v / 10 % 10 ^ n + 1) ≤ 10 * 10 ^ n :=
      Nat.mul_le_mul_left 10 h2'
    rw [Nat.mul_add, Nat.mul_one] at hm
    have hsmall : (v % 10) + 10 * (v / 10 % 10 ^ n) < 10 * 10 ^ n := by
      have hrem := Nat.mod_lt v (by decide : 0 < 10)
      omega
    have hmod : v % (10 * 10 ^ n) = (v % 10) + 10 * (v / 10 % 10 ^ n) := by
      calc
        v % (10 * 10 ^ n)
            = (((v % 10) + 10 * (v / 10 % 10 ^ n)) +
                (10 * 10 ^ n) * ((v / 10) / 10 ^ n)) % (10 * 10 ^ n) :=
              congrArg (fun x => x % (10 * 10 ^ n)) hcombined
        _ = ((v % 10) + 10 * (v / 10 % 10 ^ n)) % (10 * 10 ^ n) := by
              rw [Nat.mul_comm (10 * 10 ^ n) ((v / 10) / 10 ^ n),
                  Nat.add_mul_mod_self_right]
        _ = (v % 10) + 10 * (v / 10 % 10 ^ n) := Nat.mod_eq_of_lt hsmall
    rw [Nat.pow_succ, Nat.mul_comm (10 ^ n) 10]
    exact hmod.symm

theorem digitsLeast_length (n v : Nat) : (digitsLeast n v).length = n := by
  induction n generalizing v with
  | zero => rfl
  | succ n ih => simp [digitsLeast, ih]

theorem digitsLeast_digits (n v : Nat) : Digits (digitsLeast n v) := by
  induction n generalizing v with
  | zero => intro d hd; simp [digitsLeast] at hd
  | succ n ih =>
    intro d hd
    simp only [digitsLeast, List.mem_cons] at hd
    rcases hd with rfl | hd
    · exact Nat.mod_lt v (by decide : 0 < 10)
    · exact ih (v / 10) d hd

/-- The nine-digit zero-padded chunk emitted by `bigint_to_string`
    (`bigint.x:163`), high digit first. -/
def formatChunkDigits (v : Nat) : List Nat :=
  (digitsLeast 9 v).reverse

/-- ASCII character codes of the formatted 9-digit chunk. -/
def chunkChars (v : Nat) : List Nat :=
  (formatChunkDigits v).map (fun d => 48 + d)

theorem formatChunkDigits_length (v : Nat) : (formatChunkDigits v).length = 9 := by
  unfold formatChunkDigits
  rw [List.length_reverse, digitsLeast_length]

theorem formatChunkDigits_digits (v : Nat) : Digits (formatChunkDigits v) := by
  intro d hd
  unfold formatChunkDigits at hd
  rw [List.mem_reverse] at hd
  exact digitsLeast_digits 9 v d hd

theorem formatChunkDigits_value (v : Nat) (hv : v < B) :
    digitsValue (formatChunkDigits v) = v := by
  unfold formatChunkDigits
  rw [digitsValue_reverse, littleValue_digitsLeast]
  have hB : (10 : Nat) ^ 9 = B := by decide
  rw [hB, Nat.mod_eq_of_lt hv]

theorem chunkChars_length (v : Nat) : (chunkChars v).length = 9 := by
  unfold chunkChars
  rw [List.length_map, formatChunkDigits_length]

theorem chunkChars_valid (v : Nat) :
    ∀ c ∈ chunkChars v, 48 ≤ c ∧ c ≤ 57 := by
  intro c hc
  unfold chunkChars at hc
  rw [List.mem_map] at hc
  rcases hc with ⟨d, hd, rfl⟩
  have hd' : d < 10 := formatChunkDigits_digits v d hd
  omega

/-- ASCII chunk parser matching the validate-and-accumulate loop of
    `bigint_parse` (`bigint.x:122`). -/
def parseDigitsAux : Nat → List Nat → Option Nat
  | acc, [] => some acc
  | acc, c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then
        parseDigitsAux (acc * 10 + (c - 48)) cs
      else none

def parseChunk (cs : List Nat) : Option Nat := parseDigitsAux 0 cs

theorem parseDigitsAux_map (acc : Nat) (ds : List Nat) (h : Digits ds) :
    parseDigitsAux acc (ds.map (fun d => 48 + d)) =
      some (digitsValueAux acc ds) := by
  induction ds generalizing acc with
  | nil => rfl
  | cons d ds ih =>
    have hd : d < 10 := h d (by simp)
    have hrest : Digits ds := by
      intro x hx; exact h x (by simp [hx])
    simp only [List.map_cons, parseDigitsAux, digitsValueAux]
    have hcond : 48 ≤ 48 + d ∧ 48 + d ≤ 57 := by omega
    rw [if_pos hcond]
    have hsub : 48 + d - 48 = d := by omega
    rw [hsub]
    exact ih (acc * 10 + d) hrest

theorem parseChunk_chunkChars (v : Nat) (hv : v < B) :
    parseChunk (chunkChars v) = some v := by
  unfold parseChunk chunkChars
  have hdigits : Digits (formatChunkDigits v) := formatChunkDigits_digits v
  rw [parseDigitsAux_map 0 (formatChunkDigits v) hdigits]
  congr 1
  have hval : digitsValueAux 0 (formatChunkDigits v) = digitsValue (formatChunkDigits v) := rfl
  rw [hval, formatChunkDigits_value v hv]

theorem parseChunk_rejects_non_digit :
    parseChunk [48, 58] = none := by decide


end XDesign.Stdlib.Bigint

