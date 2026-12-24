import Init

/-!
# Compat-Rust stdlib: complementary Lean 4 contract models (more D)

Pure contract models for further unmodeled surface of
`stdlib/ext/compat-rust/{int128,simd,intops,plat3x,os3x,netaddr,bstr,rc2x,cellx,opsx}.x`,
complementing `StdlibCompatRust2.lean`, `StdlibCompatPure.lean`,
`StdlibCompatRustMore.lean`, `StdlibCompatRustMoreB.lean`,
`StdlibCompatRustMoreC.lean` and `StdlibInt128More.lean`.  The theorem names
and statements here are new; source line mappings, model conventions and the
honest unmodelled gaps are recorded in `formal/ProofLedgerCompatRustMoreD.md`.

Lean core/Init only.  Branches are handled with `by_cases` and
`ite_eq_left`/`ite_eq_right`, and arithmetic goals with `omega`.
-/

namespace XDesign.Stdlib.CompatRustMoreD

/-! ## `Int128MoreD` -/

namespace Int128MoreD

def M128 : Nat := 2 ^ 128

def digitCharM (d : Nat) : Nat :=
  if d < 10 then 48 + d else 87 + d

def digitValueOpt (code : Nat) : Option Nat :=
  if 48 ≤ code ∧ code ≤ 57 then some (code - 48)
  else if 97 ≤ code ∧ code ≤ 122 then some (code - 97 + 10)
  else if 65 ≤ code ∧ code ≤ 90 then some (code - 65 + 10)
  else none

def toStrRadixM (v radix : Nat) : List Nat :=
  if v = 0 then [48]
  else if radix < 2 then []
  else if v < radix then [digitCharM v]
  else toStrRadixM (v / radix) radix ++ [digitCharM (v % radix)]
termination_by v
decreasing_by
  rename_i _ hradix hge
  exact Nat.div_lt_self (by omega) (by omega)

def parseDigitsAcc (radix acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: cs =>
      match digitValueOpt c with
      | none => none
      | some d => if d < radix then parseDigitsAcc radix (acc * radix + d) cs else none

def stripSign (cs : List Nat) : Bool × List Nat :=
  match cs with
  | [] => (false, [])
  | c :: rest =>
      if c = 45 then (true, rest)
      else if c = 43 then (false, rest)
      else (false, c :: rest)

/-- Mod-`2^128` parsing model of `int128_from_str_radix`: accepts optional
    `+`/`-`, optional radix 2..36, and accumulates modulo `2^128` (the source
    uses modular `int128_add`/`int128_mul` and negates negative inputs). -/
def fromStrRadixModM (text : List Nat) (radix : Nat) : Option Nat :=
  if radix < 2 ∨ radix > 36 then none
  else
    let p := stripSign text
    if p.2 = [] then none
    else
      match parseDigitsAcc radix 0 p.2 with
      | none => none
      | some n =>
          if p.1 then (M128 - n % M128) % M128 else n % M128

theorem digitValueOpt_digitCharM (d : Nat) (h : d < 36) :
    digitValueOpt (digitCharM d) = some d := by
  unfold digitValueOpt digitCharM
  by_cases hd : d < 10
  · rw [ite_eq_left hd]
    have h1 : 48 ≤ 48 + d ∧ 48 + d ≤ 57 := by omega
    rw [ite_eq_left h1]
    simp
  · rw [ite_eq_right hd]
    have h1 : ¬ (48 ≤ 87 + d ∧ 87 + d ≤ 57) := by omega
    rw [ite_eq_right h1]
    have h2 : 97 ≤ 87 + d ∧ 87 + d ≤ 122 := by omega
    rw [ite_eq_left h2]
    congr 1
    omega

theorem toStrRadixM_zero (radix : Nat) : toStrRadixM 0 radix = [48] := by
  rw [toStrRadixM]
  simp

theorem parseDigitsAcc_append (radix acc : Nat) (xs ys : List Nat) :
    parseDigitsAcc radix acc (xs ++ ys) =
      match parseDigitsAcc radix acc xs with
      | none => none
      | some a => parseDigitsAcc radix a ys := by
  induction xs generalizing acc with
  | nil => rfl
  | cons c cs ih =>
      simp only [List.cons_append]
      change (match digitValueOpt c with
        | none => none
        | some d => if d < radix then parseDigitsAcc radix (acc * radix + d) (cs ++ ys) else none) =
        (match (match digitValueOpt c with
          | none => none
          | some d => if d < radix then parseDigitsAcc radix (acc * radix + d) cs else none) with
        | none => none
        | some a => parseDigitsAcc radix a ys)
      cases h : digitValueOpt c with
      | none => rfl
      | some d =>
          by_cases hd : d < radix
          · simp only [hd, ite_true]
            exact ih (acc * radix + d)
          · simp only [hd, ite_false]

theorem parseDigitsAcc_toStr (v radix : Nat) (hradix : 2 ≤ radix) (hradix36 : radix ≤ 36) :
    parseDigitsAcc radix 0 (toStrRadixM v radix) = some v := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
      by_cases hv : v = 0
      · subst hv
        rw [toStrRadixM]
        simp only [ite_true]
        have hrpos : 0 < radix := by omega
        simp [parseDigitsAcc, digitValueOpt, hrpos]
      · rw [toStrRadixM]
        rw [ite_eq_right hv]
        have hlt : ¬ radix < 2 := by omega
        rw [ite_eq_right hlt]
        by_cases hvl : v < radix
        · rw [ite_eq_left hvl]
          have hd := digitValueOpt_digitCharM v (by omega)
          unfold parseDigitsAcc
          rw [hd]
          simp only [hvl, ite_true]
          simp [parseDigitsAcc]
        · rw [ite_eq_right hvl]
          rw [parseDigitsAcc_append]
          have hdivlt : v / radix < v := Nat.div_lt_self (by omega) (by omega)
          rw [ih (v / radix) hdivlt]
          have hmodlt : v % radix < radix := Nat.mod_lt v (by omega)
          have hd := digitValueOpt_digitCharM (v % radix) (by omega)
          unfold parseDigitsAcc
          rw [hd]
          simp only [hmodlt, ite_true]
          simp only [parseDigitsAcc]
          congr 1
          have hdecomp := Nat.div_add_mod v radix
          rw [Nat.mul_comm] at hdecomp
          omega

theorem toStrRadixM_ne_nil (v radix : Nat) (hradix : 2 ≤ radix) (hradix36 : radix ≤ 36) :
    toStrRadixM v radix ≠ [] := by
  intro hnil
  have hp := parseDigitsAcc_toStr v radix hradix hradix36
  rw [hnil] at hp
  simp only [parseDigitsAcc, Option.some.injEq] at hp
  subst hp
  rw [toStrRadixM] at hnil
  simp at hnil

theorem toStrRadixM_chars_ge48 (v radix : Nat) (hradix : 2 ≤ radix) (hradix36 : radix ≤ 36) :
    ∀ c, c ∈ toStrRadixM v radix → 48 ≤ c := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
      by_cases hv : v = 0
      · subst hv
        intro c hc
        rw [toStrRadixM_zero] at hc
        simp at hc
        omega
      · rw [toStrRadixM]
        rw [ite_eq_right hv]
        have hlt : ¬ radix < 2 := by omega
        rw [ite_eq_right hlt]
        by_cases hvl : v < radix
        · rw [ite_eq_left hvl]
          intro c hc
          simp only [List.mem_singleton] at hc
          subst hc
          unfold digitCharM
          by_cases h : v < 10
          · rw [ite_eq_left h]; omega
          · rw [ite_eq_right h]; omega
        · rw [ite_eq_right hvl]
          intro c hc
          rw [List.mem_append] at hc
          rcases hc with hc | hc
          · exact ih (v / radix) (Nat.div_lt_self (by omega) (by omega)) c hc
          · simp only [List.mem_singleton] at hc
            subst hc
            unfold digitCharM
            by_cases h : v % radix < 10
            · rw [ite_eq_left h]; omega
            · rw [ite_eq_right h]; omega

theorem stripSign_of_all_ge48 (cs : List Nat) (h : ∀ c, c ∈ cs → 48 ≤ c) :
    stripSign cs = (false, cs) := by
  cases cs with
  | nil => rfl
  | cons c rest =>
      have hc : 48 ≤ c := h c (by simp)
      have h45 : ¬ c = 45 := by omega
      have h43 : ¬ c = 43 := by omega
      change (if c = 45 then (true, rest)
        else if c = 43 then (false, rest) else (false, c :: rest)) = (false, c :: rest)
      rw [ite_eq_right h45, ite_eq_right h43]

theorem fromStrRadixModM_unsigned_roundtrip (v radix : Nat)
    (hradix : 2 ≤ radix) (hradix36 : radix ≤ 36) (hv : v < M128) :
    fromStrRadixModM (toStrRadixM v radix) radix = some v := by
  unfold fromStrRadixModM
  have hbad : ¬ (radix < 2 ∨ radix > 36) := by omega
  rw [ite_eq_right hbad]
  dsimp only
  rw [stripSign_of_all_ge48 (toStrRadixM v radix)
      (toStrRadixM_chars_ge48 v radix hradix hradix36)]
  dsimp only
  have hne : toStrRadixM v radix ≠ [] := toStrRadixM_ne_nil v radix hradix hradix36
  have hne' : ¬ (toStrRadixM v radix = []) := hne
  rw [ite_eq_right hne']
  rw [parseDigitsAcc_toStr v radix hradix hradix36]
  simp only [Bool.false_eq_true, ite_false]
  rw [Nat.mod_eq_of_lt hv]

theorem fromStrRadixModM_negative_roundtrip (v : Nat)
    (hv0 : 0 < v) (hv : v < M128) :
    fromStrRadixModM (45 :: toStrRadixM v 10) 10 = some (M128 - v) := by
  unfold fromStrRadixModM
  have hbad : ¬ (10 < 2 ∨ 10 > 36) := by decide
  rw [ite_eq_right hbad]
  dsimp only
  unfold stripSign
  simp only [ite_true]
  have hne : toStrRadixM v 10 ≠ [] := toStrRadixM_ne_nil v 10 (by decide) (by decide)
  have hne' : ¬ (toStrRadixM v 10 = []) := hne
  rw [ite_eq_right hne']
  rw [parseDigitsAcc_toStr v 10 (by decide) (by decide)]
  dsimp only
  have hm : v % M128 = v := Nat.mod_eq_of_lt hv
  rw [hm]
  have hlt : M128 - v < M128 := by omega
  rw [Nat.mod_eq_of_lt hlt]

theorem fromStrRadixModM_rejects_radix (text : List Nat) :
    fromStrRadixModM text 1 = none ∧ fromStrRadixModM text 37 = none := by
  constructor
  · unfold fromStrRadixModM
    have hbad : (1 : Nat) < 2 ∨ (1 : Nat) > 36 := by omega
    rw [ite_eq_left hbad]
  · unfold fromStrRadixModM
    rw [ite_eq_left (by decide : (37 : Nat) < 2 ∨ (37 : Nat) > 36)]

theorem fromStrRadixModM_rejects_empty_sign :
    fromStrRadixModM [] 10 = none ∧
    fromStrRadixModM [45] 10 = none ∧
    fromStrRadixModM [43] 10 = none := by
  decide

theorem toStrRadixM_examples :
    toStrRadixM 0 10 = [48] ∧
    toStrRadixM 255 16 = [102, 102] ∧
    toStrRadixM 10 2 = [49, 48, 49, 48] := by
  constructor
  · exact toStrRadixM_zero 10
  · constructor
    · rw [toStrRadixM]
      simp only [show ¬ ((255 : Nat) = 0) by decide, ite_false]
      simp only [show ¬ ((16 : Nat) < 2) by decide, ite_false]
      simp only [show ¬ ((255 : Nat) < 16) by decide, ite_false]
      -- need unfold recursive call 255/16=15
      rw [show (255 : Nat) / 16 = 15 by decide]
      rw [toStrRadixM]
      simp only [show ¬ ((15 : Nat) = 0) by decide, ite_false]
      simp only [show ¬ ((16 : Nat) < 2) by decide, ite_false]
      simp only [show ((15 : Nat) < 16) by decide, ite_true]
      simp only [show (255 : Nat) % 16 = 15 by decide]
      decide
    · rw [toStrRadixM]
      simp only [show ¬ ((10 : Nat) = 0) by decide, ite_false]
      simp only [show ¬ ((2 : Nat) < 2) by decide, ite_false]
      simp only [show ¬ ((10 : Nat) < 2) by decide, ite_false]
      rw [show (10 : Nat) / 2 = 5 by decide]
      rw [toStrRadixM]
      simp only [show ¬ ((5 : Nat) = 0) by decide, ite_false]
      simp only [show ¬ ((2 : Nat) < 2) by decide, ite_false]
      simp only [show ¬ ((5 : Nat) < 2) by decide, ite_false]
      rw [show (5 : Nat) / 2 = 2 by decide]
      rw [toStrRadixM]
      simp only [show ¬ ((2 : Nat) = 0) by decide, ite_false]
      simp only [show ¬ ((2 : Nat) < 2) by decide, ite_false]
      -- 2 / 2 = 1; toStr 1 2 = [49]
      rw [show (2 : Nat) / 2 = 1 by decide]
      rw [toStrRadixM]
      simp only [show ¬ ((1 : Nat) = 0) by decide, ite_false]
      simp only [show ¬ ((2 : Nat) < 2) by decide, ite_false]
      simp only [show ((1 : Nat) < 2) by decide, ite_true]
      decide

end Int128MoreD

/-! ## `SimdMoreD` -/

namespace SimdMoreD

def minLane (a b : Int) : Int := if a ≤ b then a else b
def maxLane (a b : Int) : Int := if a ≥ b then a else b

def zipWithI (f : Int → Int → Int) : List Int → List Int → List Int
  | [], _ => []
  | _, [] => []
  | x :: xs, y :: ys => f x y :: zipWithI f xs ys

def simdMinM (a b : List Int) : List Int := zipWithI minLane a b
def simdMaxM (a b : List Int) : List Int := zipWithI maxLane a b

theorem zipWithI_length (f : Int → Int → Int) (xs ys : List Int)
    (h : xs.length = ys.length) :
    (zipWithI f xs ys).length = xs.length := by
  induction xs generalizing ys with
  | nil => cases ys <;> simp [zipWithI]
  | cons x xs ih =>
      cases ys with
      | nil => simp at h
      | cons y ys =>
          have h' : xs.length = ys.length := by simp at h; omega
          simp [zipWithI, ih ys h']

theorem simdMinMax_comm (xs ys : List Int) (h : xs.length = ys.length) :
    simdMinM xs ys = simdMinM ys xs ∧ simdMaxM xs ys = simdMaxM ys xs := by
  have hmin : ∀ a b : Int, minLane a b = minLane b a := by
    intro a b
    unfold minLane
    by_cases hab : a ≤ b
    · by_cases hba : b ≤ a
      · have heq : a = b := Int.le_antisymm hab hba
        subst heq
        rfl
      · rw [ite_eq_left hab, ite_eq_right hba]
    · have hba : b ≤ a := by omega
      rw [ite_eq_right hab, ite_eq_left hba]
  have hmax : ∀ a b : Int, maxLane a b = maxLane b a := by
    intro a b
    unfold maxLane
    by_cases hab : a ≥ b
    · by_cases hba : b ≥ a
      · have heq : a = b := Int.le_antisymm hba hab
        subst heq
        rfl
      · rw [ite_eq_left hab, ite_eq_right hba]
    · have hba : b ≥ a := by omega
      rw [ite_eq_right hab, ite_eq_left hba]
  constructor
  · induction xs generalizing ys with
    | nil => cases ys <;> simp [simdMinM, zipWithI]
    | cons x xs ih =>
        cases ys with
        | nil => simp at h
        | cons y ys =>
            have h' : xs.length = ys.length := by simp at h; omega
            simp only [simdMinM, zipWithI, hmin x y]
            exact congrArg (List.cons (minLane y x)) (ih ys h')
  · induction xs generalizing ys with
    | nil => cases ys <;> simp [simdMaxM, zipWithI]
    | cons x xs ih =>
        cases ys with
        | nil => simp at h
        | cons y ys =>
            have h' : xs.length = ys.length := by simp at h; omega
            simp only [simdMaxM, zipWithI, hmax x y]
            exact congrArg (List.cons (maxLane y x)) (ih ys h')

def foldMin (acc : Int) : List Int → Int
  | [] => acc
  | y :: ys => if y < acc then foldMin y ys else foldMin acc ys

def foldMax (acc : Int) : List Int → Int
  | [] => acc
  | y :: ys => if acc < y then foldMax y ys else foldMax acc ys

def reduceMinM : List Int → Int
  | [] => 0
  | x :: xs => foldMin x xs

def reduceMaxM : List Int → Int
  | [] => 0
  | x :: xs => foldMax x xs

theorem foldMinMax_spec :
    (∀ (acc : Int) (xs : List Int),
      foldMin acc xs ≤ acc ∧
      (∀ y ∈ xs, foldMin acc xs ≤ y) ∧
      (foldMin acc xs = acc ∨ foldMin acc xs ∈ xs)) ∧
    (∀ (acc : Int) (xs : List Int),
      acc ≤ foldMax acc xs ∧
      (∀ y ∈ xs, y ≤ foldMax acc xs) ∧
      (foldMax acc xs = acc ∨ foldMax acc xs ∈ xs)) := by
  constructor
  · intro acc xs
    induction xs generalizing acc with
    | nil => simp [foldMin]
    | cons y ys ih =>
        unfold foldMin
        by_cases h : y < acc
        · rw [ite_eq_left h]
          have hrec := ih y
          refine ⟨by omega, ?_, ?_⟩
          · intro z hz
            rcases List.mem_cons.mp hz with rfl | hz'
            · exact hrec.1
            · exact hrec.2.1 z hz'
          · rcases hrec.2.2 with heq | hmem
            · exact Or.inr (by rw [heq]; exact List.mem_cons.mpr (Or.inl rfl))
            · exact Or.inr (List.mem_cons_of_mem y hmem)
        · rw [ite_eq_right h]
          have hrec := ih acc
          refine ⟨hrec.1, ?_, ?_⟩
          · intro z hz
            rcases List.mem_cons.mp hz with rfl | hz'
            · omega
            · exact hrec.2.1 z hz'
          · rcases hrec.2.2 with heq | hmem
            · exact Or.inl heq
            · exact Or.inr (List.mem_cons_of_mem y hmem)
  · intro acc xs
    induction xs generalizing acc with
    | nil => simp [foldMax]
    | cons y ys ih =>
        unfold foldMax
        by_cases h : acc < y
        · rw [ite_eq_left h]
          have hrec := ih y
          refine ⟨by omega, ?_, ?_⟩
          · intro z hz
            rcases List.mem_cons.mp hz with rfl | hz'
            · exact hrec.1
            · exact hrec.2.1 z hz'
          · rcases hrec.2.2 with heq | hmem
            · exact Or.inr (by rw [heq]; exact List.mem_cons.mpr (Or.inl rfl))
            · exact Or.inr (List.mem_cons_of_mem y hmem)
        · rw [ite_eq_right h]
          have hrec := ih acc
          refine ⟨hrec.1, ?_, ?_⟩
          · intro z hz
            rcases List.mem_cons.mp hz with rfl | hz'
            · omega
            · exact hrec.2.1 z hz'
          · rcases hrec.2.2 with heq | hmem
            · exact Or.inl heq
            · exact Or.inr (List.mem_cons_of_mem y hmem)

theorem reduceMinMax_spec (xs : List Int) :
    ((xs = [] → reduceMinM xs = 0) ∧
      (xs ≠ [] → reduceMinM xs ∈ xs ∧ ∀ y ∈ xs, reduceMinM xs ≤ y)) ∧
    ((xs = [] → reduceMaxM xs = 0) ∧
      (xs ≠ [] → reduceMaxM xs ∈ xs ∧ ∀ y ∈ xs, y ≤ reduceMaxM xs)) := by
  constructor
  · constructor
    · intro h; subst h; rfl
    · intro hne
      cases xs with
      | nil => exact absurd rfl hne
      | cons x rest =>
          have hfold := (foldMinMax_spec.1 x rest)
          change foldMin x rest ∈ x :: rest ∧ ∀ y ∈ x :: rest, foldMin x rest ≤ y
          constructor
          · rcases hfold.2.2 with heq | hmem
            · exact List.mem_cons.mpr (Or.inl heq)
            · exact List.mem_cons_of_mem x hmem
          · intro y hy
            rcases List.mem_cons.mp hy with rfl | hy'
            · exact hfold.1
            · exact hfold.2.1 y hy'
  · constructor
    · intro h; subst h; rfl
    · intro hne
      cases xs with
      | nil => exact absurd rfl hne
      | cons x rest =>
          have hfold := (foldMinMax_spec.2 x rest)
          change foldMax x rest ∈ x :: rest ∧ ∀ y ∈ x :: rest, y ≤ foldMax x rest
          constructor
          · rcases hfold.2.2 with heq | hmem
            · exact List.mem_cons.mpr (Or.inl heq)
            · exact List.mem_cons_of_mem x hmem
          · intro y hy
            rcases List.mem_cons.mp hy with rfl | hy'
            · exact hfold.1
            · exact hfold.2.1 y hy'

def maskLastSet : List Bool → Option Nat
  | [] => none
  | b :: bs =>
      match maskLastSet bs with
      | some j => some (j + 1)
      | none => if b then some 0 else none

theorem maskLastSet_spec (m : List Bool) (j : Nat) (h : maskLastSet m = some j) :
    j < m.length ∧ m[j]? = some true ∧
      ∀ k, k < m.length → j < k → m[k]? = some false := by
  have hnone : ∀ (l : List Bool), maskLastSet l = none → ∀ x ∈ l, x = false := by
    intro l
    induction l with
    | nil => intro _ x hx; simp at hx
    | cons a as iha =>
        intro hl
        unfold maskLastSet at hl
        cases hr2 : maskLastSet as with
        | some j2 =>
            rw [hr2] at hl
            simp at hl
        | none =>
            rw [hr2] at hl
            have has := iha hr2
            intro x hx
            rcases List.mem_cons.mp hx with hxa | hx'
            · subst hxa
              cases x with
              | true => simp at hl
              | false => rfl
            · exact has x hx'
  have hgetfalse : ∀ (l : List Bool), (∀ x ∈ l, x = false) →
      ∀ k, k < l.length → l[k]? = some false := by
    intro l
    induction l with
    | nil => intro _ k hk; simp at hk
    | cons a as iha =>
        intro hall k hk
        cases k with
        | zero =>
            have ha : a = false := hall a (by simp)
            simp [ha]
        | succ k' =>
            have hk' : k' < as.length := by simp at hk; omega
            have has : ∀ x ∈ as, x = false := fun x hx => hall x (by simp [hx])
            simp [List.getElem?_cons_succ, iha has k' hk']
  induction m generalizing j with
  | nil => simp [maskLastSet] at h
  | cons b bs ih =>
      unfold maskLastSet at h
      cases hr : maskLastSet bs with
      | some j' =>
          rw [hr] at h
          simp only [Option.some.injEq] at h
          subst h
          have ih' := ih j' hr
          refine ⟨by simp; omega, ?_, ?_⟩
          · simpa [List.getElem?_cons_succ] using ih'.2.1
          · intro k hklt hk
            cases k with
            | zero => omega
            | succ k' =>
                have hk'lt : k' < bs.length := by simp at hklt; omega
                have hk' : j' < k' := by omega
                simpa [List.getElem?_cons_succ] using ih'.2.2 k' hk'lt hk'
      | none =>
          rw [hr] at h
          have hbsfalse := hnone bs hr
          by_cases hb : b
          · rw [ite_eq_left hb] at h
            simp only [Option.some.injEq] at h
            subst h
            refine ⟨by simp, by simp [hb], ?_⟩
            intro k hklt hk
            cases k with
            | zero => omega
            | succ k' =>
                have hk' : k' < bs.length := by simp at hklt; omega
                simp [List.getElem?_cons_succ, hgetfalse bs hbsfalse k' hk']
          · rw [ite_eq_right hb] at h
            simp at h

def maskSetAt : List Bool → Nat → Bool → List Bool
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | b :: xs, k + 1, v => b :: maskSetAt xs k v

def maskSetM (m : List Bool) (index : Int) (v : Bool) : Option (List Bool) :=
  if index < 0 ∨ m.length ≤ index.toNat then none
  else some (maskSetAt m index.toNat v)

theorem maskSetM_in_range_spec (m : List Bool) (index : Int) (v : Bool)
    (h0 : 0 ≤ index) (hlt : index.toNat < m.length) :
    ∃ out, maskSetM m index v = some out ∧
      out.length = m.length ∧ out[index.toNat]? = some v := by
  have hlen : ∀ (l : List Bool) (k : Nat) (w : Bool),
      (maskSetAt l k w).length = l.length := by
    intro l
    induction l with
    | nil => intro k w; rfl
    | cons b bs ih =>
        intro k w
        cases k with
        | zero => rfl
        | succ k' => simp [maskSetAt, ih k' w]
  have hget : ∀ (l : List Bool) (k : Nat) (w : Bool), k < l.length →
      (maskSetAt l k w)[k]? = some w := by
    intro l
    induction l with
    | nil => intro k w hk; simp at hk
    | cons b bs ih =>
        intro k w hk
        cases k with
        | zero => rfl
        | succ k' =>
            have hk' : k' < bs.length := by simp at hk; omega
            simp [maskSetAt, ih k' w hk']
  have hguard : ¬ (index < 0 ∨ m.length ≤ index.toNat) := by omega
  unfold maskSetM
  rw [ite_eq_right hguard]
  exact ⟨maskSetAt m index.toNat v, rfl, hlen m index.toNat v, hget m index.toNat v hlt⟩

theorem maskSetM_out_of_range (m : List Bool) (index : Int) (v : Bool)
    (h : index < 0 ∨ m.length ≤ index.toNat) :
    maskSetM m index v = none := by
  unfold maskSetM
  rw [ite_eq_left h]

end SimdMoreD

/-! ## `IntOpsMoreD` -/

namespace IntOpsMoreD

def ipow (b : Int) : Nat → Int
  | 0 => 1
  | n + 1 => b * ipow b n

def checkedPowM (base exp low high : Int) : Option Int :=
  if exp < 0 then none
  else if exp = 0 then some 1
  else if base = 0 then some 0
  else if base = 1 then some 1
  else if base = -1 then
    (if exp % 2 = 0 then some 1 else some (-1))
  else
    let p := ipow base exp.toNat
    if low ≤ p ∧ p ≤ high then some p else none

def checkedCastM (a low high : Int) : Option Int :=
  if low ≤ a ∧ a ≤ high then some a else none

def extractBitsM (a : Nat) (start stop width : Int) : Nat :=
  if stop ≤ start ∨ start < 0 ∨ stop > width then 0
  else
    let span := (stop - start).toNat
    let x := a % 2 ^ width.toNat
    (x / 2 ^ start.toNat) % 2 ^ span

def funnelShlM (a b shift width : Nat) : Nat :=
  if width = 0 then 0
  else
    let count := shift % width
    if count = 0 then a
    else
      let x := a % 2 ^ width
      let y := b % 2 ^ width
      (x * 2 ^ count + y / 2 ^ (width - count)) % 2 ^ width

def funnelShrM (a b shift width : Nat) : Nat :=
  if width = 0 then 0
  else
    let count := shift % width
    if count = 0 then b
    else
      let x := a % 2 ^ width
      let y := b % 2 ^ width
      (x * 2 ^ (width - count) + y / 2 ^ count) % 2 ^ width

theorem checkedPowM_negative_none (base exp low high : Int) (h : exp < 0) :
    checkedPowM base exp low high = none := by
  unfold checkedPowM
  rw [ite_eq_left h]

theorem checkedPowM_zero_exp (base low high : Int) :
    checkedPowM base 0 low high = some 1 := by
  unfold checkedPowM
  have h1 : ¬ (0 : Int) < 0 := by decide
  rw [ite_eq_right h1]
  rw [ite_eq_left (by decide : (0 : Int) = 0)]

theorem checkedPowM_base_cases (exp low high : Int) (hpos : 0 < exp) :
    checkedPowM 0 exp low high = some 0 ∧
    checkedPowM 1 exp low high = some 1 ∧
    checkedPowM (-1) exp low high =
      (if exp % 2 = 0 then some 1 else some (-1)) := by
  have hneg : ¬ exp < 0 := by omega
  have hne0 : ¬ exp = 0 := by omega
  refine ⟨?_, ?_, ?_⟩
  · unfold checkedPowM
    rw [ite_eq_right hneg, ite_eq_right hne0, ite_eq_left rfl]
  · unfold checkedPowM
    rw [ite_eq_right hneg, ite_eq_right hne0]
    rw [ite_eq_right (by decide : ¬ ((1 : Int) = 0))]
    rw [ite_eq_left rfl]
  · unfold checkedPowM
    rw [ite_eq_right hneg, ite_eq_right hne0]
    rw [ite_eq_right (by decide : ¬ ((-1 : Int) = 0))]
    rw [ite_eq_right (by decide : ¬ ((-1 : Int) = 1))]
    rw [ite_eq_left rfl]

theorem checkedPowM_general_guard (base exp low high : Int)
    (hpos : 0 < exp) (hb0 : base ≠ 0) (hb1 : base ≠ 1) (hbm1 : base ≠ -1) :
    (checkedPowM base exp low high = some (ipow base exp.toNat) ↔
      low ≤ ipow base exp.toNat ∧ ipow base exp.toNat ≤ high) ∧
    (checkedPowM base exp low high = none ↔
      ¬ (low ≤ ipow base exp.toNat ∧ ipow base exp.toNat ≤ high)) := by
  have hneg : ¬ exp < 0 := by omega
  have hne0 : ¬ exp = 0 := by omega
  unfold checkedPowM
  rw [ite_eq_right hneg, ite_eq_right hne0, ite_eq_right hb0,
      ite_eq_right hb1, ite_eq_right hbm1]
  dsimp only
  by_cases hin : low ≤ ipow base exp.toNat ∧ ipow base exp.toNat ≤ high
  · rw [ite_eq_left hin]
    simp [hin]
  · rw [ite_eq_right hin]
    simp [hin]

theorem checkedCastM_some_iff (a low high out : Int) :
    checkedCastM a low high = some out ↔ low ≤ a ∧ a ≤ high ∧ out = a := by
  unfold checkedCastM
  by_cases h : low ≤ a ∧ a ≤ high
  · rw [ite_eq_left h]
    constructor
    · intro ho
      injection ho with heq
      exact ⟨h.1, h.2, heq.symm⟩
    · rintro ⟨_, _, rfl⟩
      rfl
  · rw [ite_eq_right h]
    constructor
    · intro hn; simp at hn
    · rintro ⟨h1, h2, _⟩; exact absurd ⟨h1, h2⟩ h

theorem extractBitsM_invalid (a : Nat) (start stop width : Int)
    (h : stop ≤ start ∨ start < 0 ∨ stop > width) :
    extractBitsM a start stop width = 0 := by
  unfold extractBitsM
  rw [ite_eq_left h]

theorem extractBitsM_lt (a : Nat) (start stop width : Int)
    (hvalid : ¬ (stop ≤ start ∨ start < 0 ∨ stop > width)) :
    extractBitsM a start stop width < 2 ^ (stop - start).toNat := by
  unfold extractBitsM
  rw [ite_eq_right hvalid]
  dsimp only
  have hposInt : 0 < stop - start := by omega
  have hposNat : 0 < (stop - start).toNat := by
    have hcast : ((stop - start).toNat : Int) = stop - start :=
      Int.toNat_of_nonneg (by omega)
    omega
  exact Nat.mod_lt _ (Nat.pow_pos (by decide : 0 < 2))

theorem funnel_zero_count (a b width : Nat) (hwidth : 0 < width)
    (hzero : (3 : Nat) % width = 0) :
    funnelShlM a b 3 width = a ∧ funnelShrM a b 3 width = b := by
  have hw0 : width ≠ 0 := by omega
  simp [funnelShlM, funnelShrM, hw0, hzero]

theorem funnel_periodic (a b shift width : Nat) (hwidth : 0 < width) :
    funnelShlM a b (shift + width) width = funnelShlM a b shift width ∧
    funnelShrM a b (shift + width) width = funnelShrM a b shift width := by
  have hw0 : width ≠ 0 := by omega
  have hmod : (shift + width) % width = shift % width := by
    exact Nat.add_mod_right shift width
  constructor
  · simp [funnelShlM, hw0, hmod]
  · simp [funnelShrM, hw0, hmod]

end IntOpsMoreD

/-! ## `PlatformOsMoreD` -/

namespace PlatformOsMoreD

def os3xStdioSetFdM (handle : Int) : Int := handle
def os3xStdioTakeFdM (handle : Int) : Int := handle
def os3xStdioReplaceFdM (handle _replacement : Int) : Int := handle
def os3xStdioSetHandleM (handle : Int) : Int := handle
def os3xStdioTakeHandleM (handle : Int) : Int := handle
def os3xStdioReplaceHandleM (handle _replacement : Int) : Int := handle

theorem os3x_stdio_handle_helpers_identity (handle replacement : Int) :
    os3xStdioSetFdM handle = handle ∧
    os3xStdioTakeFdM handle = handle ∧
    os3xStdioReplaceFdM handle replacement = handle ∧
    os3xStdioSetHandleM handle = handle ∧
    os3xStdioTakeHandleM handle = handle ∧
    os3xStdioReplaceHandleM handle replacement = handle := by
  simp [os3xStdioSetFdM, os3xStdioTakeFdM, os3xStdioReplaceFdM,
    os3xStdioSetHandleM, os3xStdioTakeHandleM, os3xStdioReplaceHandleM]

structure InvalidHandleErrorD where
  message : String
structure NullHandleErrorD where
  message : String
structure AncillaryErrorD where
  message : String

def os3xInvalidHandleErrorNewM : InvalidHandleErrorD := ⟨"invalid handle"⟩
def os3xNullHandleErrorNewM : NullHandleErrorD := ⟨"null handle"⟩
def os3xAncillaryErrorUnknownM (message : String) : AncillaryErrorD := ⟨message⟩

theorem os3x_error_record_messages (message : String) :
    os3xInvalidHandleErrorNewM.message = "invalid handle" ∧
    os3xNullHandleErrorNewM.message = "null handle" ∧
    (os3xAncillaryErrorUnknownM message).message = message := by
  simp [os3xInvalidHandleErrorNewM, os3xNullHandleErrorNewM, os3xAncillaryErrorUnknownM]


/-- The 44 metadata fallback helpers `os3x_metadata_*` at lines 709-752 all
    return `0`; this list mirrors their results in source order. -/
def os3xMetadataFallbackValuesM (_path : String) : List Int := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

theorem os3x_metadata_fallbacks_zero (path : String) :
    ∀ x, x ∈ os3xMetadataFallbackValuesM path → x = 0 := by
  intro x hx
  simp [os3xMetadataFallbackValuesM] at hx
  exact hx

/-! ### `plat3x.x`: platform constants, stdio choices, exit and command getters -/

def plat3xDllExtensionM : String := ".dll"
def plat3xDllPrefixM : String := ""
def plat3xDllSuffixM : String := ".dll"
def plat3xExeExtensionM : String := ".exe"
def plat3xExeSuffixM : String := ".exe"

theorem plat3x_platform_constants :
    plat3xDllExtensionM = ".dll" ∧
    plat3xDllPrefixM = "" ∧
    plat3xDllSuffixM = ".dll" ∧
    plat3xExeExtensionM = ".exe" ∧
    plat3xExeSuffixM = ".exe" := by
  decide

inductive StdioD where
  | inherit
  | null
  | piped
  deriving DecidableEq

def plat3xStdioInheritM : StdioD := .inherit
def plat3xStdioNullM : StdioD := .null
def plat3xStdioPipedM : StdioD := .piped
def plat3xStdioMakesPipeM : Bool := true

theorem plat3x_stdio_constructors :
    plat3xStdioInheritM = .inherit ∧
    plat3xStdioNullM = .null ∧
    plat3xStdioPipedM = .piped ∧
    plat3xStdioInheritM ≠ plat3xStdioNullM ∧
    plat3xStdioInheritM ≠ plat3xStdioPipedM ∧
    plat3xStdioNullM ≠ plat3xStdioPipedM ∧
    plat3xStdioMakesPipeM = true := by
  decide

structure ExitStatusErrorD where
  status_code : Int

def plat3xExitErrorCodeM (e : ExitStatusErrorD) : Int := e.status_code
def plat3xExitErrorCodeNonzeroM (e : ExitStatusErrorD) : Int := e.status_code
def plat3xExitErrorIntoStatusM (e : ExitStatusErrorD) : Int := e.status_code
def plat3xTerminationReportM (code : Int) : Int := code

structure CommandD where
  program : String
  arguments : List String
  env_clear_flag : Bool

def plat3xCmdGetArgsM (c : CommandD) : List String := c.arguments
def plat3xCmdGetProgramM (c : CommandD) : String := c.program
def plat3xCmdGetEnvClearM (c : CommandD) : Bool := c.env_clear_flag

theorem plat3x_exit_and_command_getters (e : ExitStatusErrorD) (code : Int)
    (c : CommandD) :
    plat3xExitErrorCodeM e = e.status_code ∧
    plat3xExitErrorCodeNonzeroM e = e.status_code ∧
    plat3xExitErrorIntoStatusM e = e.status_code ∧
    plat3xTerminationReportM code = code ∧
    plat3xCmdGetArgsM c = c.arguments ∧
    plat3xCmdGetProgramM c = c.program ∧
    plat3xCmdGetEnvClearM c = c.env_clear_flag := by
  simp [plat3xExitErrorCodeM, plat3xExitErrorCodeNonzeroM,
    plat3xExitErrorIntoStatusM, plat3xTerminationReportM,
    plat3xCmdGetArgsM, plat3xCmdGetProgramM, plat3xCmdGetEnvClearM]

end PlatformOsMoreD

/-! ## `NetAddrMoreD` -/

namespace NetAddrMoreD

def hexDigitChar (d : Nat) : Nat :=
  if d < 10 then 48 + d else 87 + d

def formatHexSegment (v : Nat) : List Nat :=
  let d0 := (v / 4096) % 16
  let d1 := (v / 256) % 16
  let d2 := (v / 16) % 16
  let d3 := v % 16
  (if d0 = 0 then [] else [hexDigitChar d0]) ++
  (if d0 = 0 ∧ d1 = 0 then [] else [hexDigitChar d1]) ++
  (if d0 = 0 ∧ d1 = 0 ∧ d2 = 0 then [] else [hexDigitChar d2]) ++
  [hexDigitChar d3]

theorem formatHexSegment_zero : formatHexSegment 0 = [48] := by decide

theorem formatHexSegment_examples :
    formatHexSegment 10 = [97] ∧
    formatHexSegment 4660 = [49, 50, 51, 52] := by decide

theorem formatHexSegment_length_bounds (v : Nat) (_hv : v < 65536) :
    1 ≤ (formatHexSegment v).length ∧ (formatHexSegment v).length ≤ 4 := by
  have hle : ∀ (c : Prop) [Decidable c] (x : Nat),
      (if c then ([] : List Nat) else [x]).length ≤ 1 := by
    intro c _ x
    by_cases h : c <;> simp [h]
  unfold formatHexSegment
  dsimp only
  have h1 := hle (((v / 4096) % 16) = 0) (hexDigitChar ((v / 4096) % 16))
  have h2 := hle (((v / 4096) % 16) = 0 ∧ ((v / 256) % 16) = 0)
    (hexDigitChar ((v / 256) % 16))
  have h3 := hle (((v / 4096) % 16) = 0 ∧ ((v / 256) % 16) = 0 ∧ ((v / 16) % 16) = 0)
    (hexDigitChar ((v / 16) % 16))
  simp only [List.length_append, List.length_singleton]
  omega

theorem formatHexSegment_chars_valid (v : Nat) (_hv : v < 65536) :
    ∀ c, c ∈ formatHexSegment v →
      (48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) := by
  have hchar : ∀ d, d < 16 → (48 ≤ hexDigitChar d ∧ hexDigitChar d ≤ 57) ∨
      (97 ≤ hexDigitChar d ∧ hexDigitChar d ≤ 102) := by
    intro d hd
    unfold hexDigitChar
    by_cases h : d < 10
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  have hd0 : (v / 4096) % 16 < 16 := Nat.mod_lt _ (by decide)
  have hd1 : (v / 256) % 16 < 16 := Nat.mod_lt _ (by decide)
  have hd2 : (v / 16) % 16 < 16 := Nat.mod_lt _ (by decide)
  have hd3 : v % 16 < 16 := Nat.mod_lt _ (by decide)
  have hmemIf : ∀ (p : Prop) [Decidable p] (d : Nat), d < 16 →
      ∀ x, x ∈ (if p then ([] : List Nat) else [hexDigitChar d]) →
        (48 ≤ x ∧ x ≤ 57) ∨ (97 ≤ x ∧ x ≤ 102) := by
    intro p _ d hd x hx
    by_cases hp : p
    · rw [ite_eq_left hp] at hx
      simp at hx
    · rw [ite_eq_right hp] at hx
      simp only [List.mem_singleton] at hx
      subst hx
      exact hchar d hd
  intro c hc
  unfold formatHexSegment at hc
  dsimp only at hc
  repeat rw [List.mem_append] at hc
  rcases hc with (((h0 | h1) | h2) | h3)
  · exact hmemIf _ _ hd0 c h0
  · exact hmemIf _ _ hd1 c h1
  · exact hmemIf _ _ hd2 c h2
  · simp only [List.mem_singleton] at h3
    subst h3
    exact hchar _ hd3

def decimalDigits (n : Nat) : List Nat :=
  if n < 10 then [48 + n]
  else decimalDigits (n / 10) ++ [48 + n % 10]
termination_by n
decreasing_by
  exact Nat.div_lt_self (by omega) (by decide)

def parseDecAcc (acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then parseDecAcc (acc * 10 + (c - 48)) cs else none

def parseDecimal : List Nat → Option Nat
  | [] => none
  | c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then parseDecAcc (c - 48) cs else none

theorem parseDecAcc_append (acc : Nat) (xs ys : List Nat) :
    parseDecAcc acc (xs ++ ys) =
      match parseDecAcc acc xs with
      | none => none
      | some a => parseDecAcc a ys := by
  induction xs generalizing acc with
  | nil => rfl
  | cons c cs ih =>
      simp only [List.cons_append]
      change (if 48 ≤ c ∧ c ≤ 57 then parseDecAcc (acc * 10 + (c - 48)) (cs ++ ys) else none) =
        (match (if 48 ≤ c ∧ c ≤ 57 then parseDecAcc (acc * 10 + (c - 48)) cs else none) with
        | none => none
        | some a => parseDecAcc a ys)
      by_cases h : 48 ≤ c ∧ c ≤ 57
      · rw [ite_eq_left h]
        have hR : (if 48 ≤ c ∧ c ≤ 57 then
            parseDecAcc (acc * 10 + (c - 48)) cs else none) =
            parseDecAcc (acc * 10 + (c - 48)) cs := ite_eq_left h
        rw [hR]
        exact ih (acc * 10 + (c - 48))
      · rw [ite_eq_right h]
        have hR : (if 48 ≤ c ∧ c ≤ 57 then
            parseDecAcc (acc * 10 + (c - 48)) cs else none) = none := ite_eq_right h
        rw [hR]

theorem decimalDigits_ne_nil (n : Nat) : decimalDigits n ≠ [] := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
      by_cases h : n < 10
      · rw [decimalDigits]
        rw [ite_eq_left h]
        simp
      · rw [decimalDigits]
        rw [ite_eq_right h]
        intro he
        have hqlt : n / 10 < n := Nat.div_lt_self (by omega) (by decide)
        have hne := ih (n / 10) hqlt
        exact hne (List.append_eq_nil_iff.mp he).1

theorem parseDecimal_decimalDigits (n : Nat) :
    parseDecimal (decimalDigits n) = some n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
      by_cases h : n < 10
      · rw [decimalDigits]
        rw [ite_eq_left h]
        unfold parseDecimal
        change (if 48 ≤ 48 + n ∧ 48 + n ≤ 57 then
            parseDecAcc ((48 + n) - 48) [] else none) = some n
        have hh : 48 ≤ 48 + n ∧ 48 + n ≤ 57 := by omega
        rw [ite_eq_left hh]
        change some ((48 + n) - 48) = some n
        congr 1
        omega
      · rw [decimalDigits]
        rw [ite_eq_right h]
        have hqlt : n / 10 < n := Nat.div_lt_self (by omega) (by decide)
        have hq := ih (n / 10) hqlt
        have hne := decimalDigits_ne_nil (n / 10)
        cases hdig : decimalDigits (n / 10) with
        | nil => exact absurd hdig hne
        | cons c cs =>
            rw [hdig] at hq
            change (if 48 ≤ c ∧ c ≤ 57 then
                parseDecAcc (c - 48) (cs ++ [48 + n % 10]) else none) = some n
            by_cases hc : 48 ≤ c ∧ c ≤ 57
            · rw [ite_eq_left hc]
              have hqacc : parseDecAcc (c - 48) cs = some (n / 10) := by
                simpa [parseDecimal, hc] using hq
              rw [parseDecAcc_append, hqacc]
              dsimp only
              have hlast : 48 ≤ 48 + n % 10 ∧ 48 + n % 10 ≤ 57 := by
                have hmod : n % 10 < 10 := Nat.mod_lt n (by decide)
                omega
              unfold parseDecAcc
              rw [ite_eq_left hlast]
              simp only [parseDecAcc]
              congr 1
              have hdecomp := Nat.div_add_mod n 10
              omega
            · rw [ite_eq_right hc]
              have hnone : parseDecimal (c :: cs) = none := by
                simp [parseDecimal, hc]
              rw [hnone] at hq
              simp at hq


def formatIpv4M (a b c d : Nat) : List Nat :=
  decimalDigits a ++ [46] ++ decimalDigits b ++ [46] ++
    decimalDigits c ++ [46] ++ decimalDigits d

theorem formatIpv4M_length_bounds (a b c d : Nat)
    (ha : a < 256) (hb : b < 256) (hc : c < 256) (hd : d < 256) :
    7 ≤ (formatIpv4M a b c d).length ∧
      (formatIpv4M a b c d).length ≤ 15 := by
  have h10 : ∀ n, n < 10 → (decimalDigits n).length = 1 := by
    intro n hn
    rw [decimalDigits]
    rw [ite_eq_left hn]
    simp
  have h100 : ∀ n, n < 100 → (decimalDigits n).length ≤ 2 := by
    intro n hn
    by_cases h : n < 10
    · have hh := h10 n h
      omega
    · rw [decimalDigits]
      rw [ite_eq_right h]
      have hdiv : n / 10 < 10 :=
        (Nat.div_lt_iff_lt_mul (by decide : 0 < 10)).mpr (by omega)
      have hh := h10 (n / 10) hdiv
      simp only [List.length_append, List.length_singleton]
      omega
  have hlen : ∀ n, n < 256 → 1 ≤ (decimalDigits n).length ∧ (decimalDigits n).length ≤ 3 := by
    intro n hn
    constructor
    · cases hd : decimalDigits n with
      | nil => exact absurd hd (decimalDigits_ne_nil n)
      | cons x xs => simp
    · by_cases h : n < 100
      · have hh := h100 n h
        omega
      · rw [decimalDigits]
        rw [ite_eq_right (by omega : ¬ n < 10)]
        have hdiv100 : n / 10 < 100 :=
          Nat.div_lt_of_lt_mul (m := n) (n := 10) (k := 100) (by omega)
        have hh := h100 (n / 10) hdiv100
        simp only [List.length_append, List.length_singleton]
        omega
  have h1 := hlen a ha
  have h2 := hlen b hb
  have h3 := hlen c hc
  have h4 := hlen d hd
  unfold formatIpv4M
  simp only [List.length_append, List.length_singleton]
  omega

end NetAddrMoreD

/-! ## `BStrMoreD` -/

namespace BStrMoreD

def hexDigitLowerM (d : Nat) : Nat :=
  if d < 10 then 48 + d else 87 + d

def escapeAsciiByteM (value : Nat) : List Nat :=
  if value = 9 then [92, 116]
  else if value = 13 then [92, 114]
  else if value = 10 then [92, 110]
  else if value = 92 then [92, 92]
  else if value = 39 then [92, 39]
  else if value = 34 then [92, 34]
  else if 32 ≤ value ∧ value ≤ 126 then [value]
  else
    let hi := value / 16
    let lo := value % 16
    [92, 120, hexDigitLowerM hi, hexDigitLowerM lo]

def concatMapNat (f : Nat → List Nat) : List Nat → List Nat
  | [] => []
  | x :: xs => f x ++ concatMapNat f xs

def escapeAsciiM (xs : List Nat) : List Nat := concatMapNat escapeAsciiByteM xs

theorem escapeAsciiByteM_printable (v : Nat)
    (hlo : 32 ≤ v) (hhi : v ≤ 126) (h92 : v ≠ 92) (h39 : v ≠ 39)
    (h34 : v ≠ 34) :
    escapeAsciiByteM v = [v] := by
  unfold escapeAsciiByteM
  have h9 : ¬ v = 9 := by omega
  have h13 : ¬ v = 13 := by omega
  have h10 : ¬ v = 10 := by omega
  rw [ite_eq_right h9, ite_eq_right h13, ite_eq_right h10,
      ite_eq_right h92, ite_eq_right h39, ite_eq_right h34]
  have hprint : 32 ≤ v ∧ v ≤ 126 := ⟨hlo, hhi⟩
  rw [ite_eq_left hprint]

theorem escapeAsciiM_append (xs ys : List Nat) :
    escapeAsciiM (xs ++ ys) = escapeAsciiM xs ++ escapeAsciiM ys := by
  unfold escapeAsciiM
  induction xs with
  | nil => simp [concatMapNat]
  | cons x xs ih =>
      simp only [List.cons_append, concatMapNat, ih, List.append_assoc]

theorem escapeAsciiM_printable_identity (xs : List Nat)
    (h : ∀ x, x ∈ xs → 32 ≤ x ∧ x ≤ 126 ∧ x ≠ 92 ∧ x ≠ 39 ∧ x ≠ 34) :
    escapeAsciiM xs = xs := by
  unfold escapeAsciiM
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      have hx := h x (by simp)
      have hbyte : escapeAsciiByteM x = [x] :=
        escapeAsciiByteM_printable x hx.1 hx.2.1 hx.2.2.1 hx.2.2.2.1 hx.2.2.2.2
      have hxs : ∀ y, y ∈ xs → 32 ≤ y ∧ y ≤ 126 ∧ y ≠ 92 ∧ y ≠ 39 ∧ y ≠ 34 :=
        fun y hy => h y (by simp [hy])
      simp only [concatMapNat, hbyte, ih hxs]
      rfl

def boundarySumsAux (offset : Nat) : List Nat → List Nat
  | [] => [offset]
  | w :: ws => offset :: boundarySumsAux (offset + w) ws

def boundarySums (ws : List Nat) : List Nat := boundarySumsAux 0 ws

def floorBoundaryLoop (target : Nat) : Nat → List Nat → Nat
  | offset, [] => offset
  | offset, w :: ws =>
      if offset + w > target then offset
      else floorBoundaryLoop target (offset + w) ws

def ceilBoundaryLoop (target : Nat) : Nat → List Nat → Nat
  | offset, [] => offset
  | offset, w :: ws =>
      if offset + w ≥ target then offset + w
      else ceilBoundaryLoop target (offset + w) ws

def floorBoundaryM (ws : List Nat) (index : Int) : Nat :=
  if index < 0 then 0 else floorBoundaryLoop index.toNat 0 ws

def ceilBoundaryM (ws : List Nat) (index : Int) : Nat :=
  if index ≤ 0 then 0 else ceilBoundaryLoop index.toNat 0 ws

theorem charBoundary_floor_ceil_spec (ws : List Nat) (index : Int)
    (hw : ∀ w, w ∈ ws → 0 < w) (hindex : 0 ≤ index)
    (hbound : index.toNat ≤ ws.sum) :
    floorBoundaryM ws index ∈ boundarySums ws ∧
    ceilBoundaryM ws index ∈ boundarySums ws ∧
    floorBoundaryM ws index ≤ index.toNat ∧
    index.toNat ≤ ceilBoundaryM ws index ∧
    floorBoundaryM ws index ≤ ceilBoundaryM ws index := by
  have hprefix_mem : ∀ (pre rest : List Nat),
      pre.sum ∈ boundarySums (pre ++ rest) := by
    have haux : ∀ (offset : Nat) (pre rest : List Nat),
        offset + pre.sum ∈ boundarySumsAux offset (pre ++ rest) := by
      intro offset pre
      induction pre generalizing offset with
      | nil =>
          intro rest
          cases rest with
          | nil => simp [boundarySumsAux]
          | cons w ws => simp [boundarySumsAux]
      | cons w ws ih =>
          intro rest
          simp only [List.cons_append, List.sum_cons, boundarySumsAux]
          have hrec := ih (offset + w) rest
          have heq : offset + w + ws.sum = offset + (w + ws.sum) := by omega
          rw [heq] at hrec
          exact List.mem_cons_of_mem offset hrec
    intro pre rest
    unfold boundarySums
    simpa using haux 0 pre rest
  have hfloor_loop : ∀ (target offset : Nat) (l : List Nat),
      ∃ pre rest, l = pre ++ rest ∧
        floorBoundaryLoop target offset l = offset + pre.sum := by
    intro target offset l
    induction l generalizing offset with
    | nil => exact ⟨[], [], rfl, by simp [floorBoundaryLoop]⟩
    | cons w ws ih =>
        unfold floorBoundaryLoop
        by_cases h : offset + w > target
        · rw [ite_eq_left h]
          exact ⟨[], w :: ws, rfl, by simp⟩
        · rw [ite_eq_right h]
          obtain ⟨pre, rest, hsplit, hres⟩ := ih (offset + w)
          refine ⟨w :: pre, rest, ?_, ?_⟩
          · simp [hsplit]
          · simp only [List.sum_cons] at hres ⊢
            omega
  have hceil_loop : ∀ (target offset : Nat) (l : List Nat),
      ∃ pre rest, l = pre ++ rest ∧
        ceilBoundaryLoop target offset l = offset + pre.sum := by
    intro target offset l
    induction l generalizing offset with
    | nil => exact ⟨[], [], rfl, by simp [ceilBoundaryLoop]⟩
    | cons w ws ih =>
        unfold ceilBoundaryLoop
        by_cases h : offset + w ≥ target
        · rw [ite_eq_left h]
          exact ⟨[w], ws, rfl, by simp⟩
        · rw [ite_eq_right h]
          obtain ⟨pre, rest, hsplit, hres⟩ := ih (offset + w)
          refine ⟨w :: pre, rest, ?_, ?_⟩
          · simp [hsplit]
          · simp only [List.sum_cons] at hres ⊢
            omega
  have hfloor_mem : floorBoundaryM ws index ∈ boundarySums ws := by
    unfold floorBoundaryM
    have hneg : ¬ index < 0 := by omega
    rw [ite_eq_right hneg]
    obtain ⟨pre, rest, hsplit, hres⟩ := hfloor_loop index.toNat 0 ws
    rw [hres]
    have hmem := hprefix_mem pre rest
    rw [← hsplit] at hmem
    simpa using hmem
  have hceil_mem : ceilBoundaryM ws index ∈ boundarySums ws := by
    unfold ceilBoundaryM
    by_cases hle : index ≤ 0
    · rw [ite_eq_left hle]
      have hzero : index = 0 := by omega
      subst hzero
      unfold boundarySums
      cases ws with
      | nil => simp [boundarySumsAux]
      | cons w ws => simp [boundarySumsAux]
    · rw [ite_eq_right hle]
      obtain ⟨pre, rest, hsplit, hres⟩ := hceil_loop index.toNat 0 ws
      rw [hres]
      have hmem := hprefix_mem pre rest
      rw [← hsplit] at hmem
      simpa using hmem
  have hfloor_le : floorBoundaryM ws index ≤ index.toNat := by
    unfold floorBoundaryM
    have hneg : ¬ index < 0 := by omega
    rw [ite_eq_right hneg]
    have hloop : ∀ (target offset : Nat) (l : List Nat),
        offset ≤ target → floorBoundaryLoop target offset l ≤ target := by
      intro target offset l
      induction l generalizing offset with
      | nil => intro hle; simp [floorBoundaryLoop]; exact hle
      | cons w ws ih =>
          intro hle
          unfold floorBoundaryLoop
          by_cases h : offset + w > target
          · rw [ite_eq_left h]; exact hle
          · rw [ite_eq_right h]
            have hle' : offset + w ≤ target := by omega
            exact ih (offset + w) hle'
    exact hloop index.toNat 0 ws (by omega)
  have hceil_ge : index.toNat ≤ ceilBoundaryM ws index := by
    unfold ceilBoundaryM
    by_cases hle : index ≤ 0
    · rw [ite_eq_left hle]
      have hzero : index = 0 := by omega
      subst hzero
      simp
    · rw [ite_eq_right hle]
      have hloop2 : ∀ (target offset : Nat) (l : List Nat),
          target ≤ offset + l.sum → target ≤ ceilBoundaryLoop target offset l := by
        intro target offset l
        induction l generalizing offset with
        | nil =>
            intro hle
            simp [ceilBoundaryLoop]
            exact hle
        | cons w ws ih =>
            intro hle
            unfold ceilBoundaryLoop
            by_cases h : offset + w ≥ target
            · rw [ite_eq_left h]; omega
            · rw [ite_eq_right h]
              have hle' : target ≤ offset + w + ws.sum := by
                simp only [List.sum_cons] at hle
                omega
              exact ih (offset + w) hle'
      exact hloop2 index.toNat 0 ws (by simpa using hbound)
  exact ⟨hfloor_mem, hceil_mem, hfloor_le, hceil_ge,
    Nat.le_trans hfloor_le hceil_ge⟩

end BStrMoreD

/-! ## `Rc2xMoreD`, `CellxMoreD`, `OpsxMoreD` -/

namespace Rc2xMoreD

structure RcHandleD (α : Type) where
  value : Option α
  strong : Nat
  weak : Nat

def arcNewUninitM : RcHandleD Nat := { value := none, strong := 1, weak := 0 }
def arcNewZeroedM : RcHandleD Nat := { value := none, strong := 1, weak := 0 }
def rcNewUninitM : RcHandleD Nat := { value := none, strong := 1, weak := 0 }
def rcNewZeroedM : RcHandleD Nat := { value := none, strong := 1, weak := 0 }

def arcTryNewUninitM : Option (RcHandleD Nat) := some arcNewUninitM
def arcTryNewZeroedM : Option (RcHandleD Nat) := some arcNewZeroedM
def rcTryNewUninitM : Option (RcHandleD Nat) := some rcNewUninitM
def rcTryNewZeroedM : Option (RcHandleD Nat) := some rcNewZeroedM

def uninitSlotsM (n : Nat) : List (Option Nat) := List.replicate n none

def arcNewUninitSliceM (n : Nat) : RcHandleD (List (Option Nat)) :=
  { value := some (uninitSlotsM n), strong := 1, weak := 0 }
def arcNewZeroedSliceM (n : Nat) : RcHandleD (List (Option Nat)) :=
  { value := some (uninitSlotsM n), strong := 1, weak := 0 }
def rcNewUninitSliceM (n : Nat) : RcHandleD (List (Option Nat)) :=
  { value := some (uninitSlotsM n), strong := 1, weak := 0 }
def rcNewZeroedSliceM (n : Nat) : RcHandleD (List (Option Nat)) :=
  { value := some (uninitSlotsM n), strong := 1, weak := 0 }

theorem arcRcUninit_spec (n : Nat) :
    arcNewUninitM.value = none ∧ arcNewUninitM.strong = 1 ∧ arcNewUninitM.weak = 0 ∧
    arcNewZeroedM = arcNewUninitM ∧ rcNewUninitM = arcNewUninitM ∧
    rcNewZeroedM = arcNewUninitM ∧ arcTryNewUninitM = some arcNewUninitM ∧
    arcTryNewZeroedM = some arcNewUninitM ∧ rcTryNewUninitM = some arcNewUninitM ∧
    rcTryNewZeroedM = some arcNewUninitM ∧
    (arcNewUninitSliceM n).value = some (List.replicate n (none : Option Nat)) ∧
    (arcNewZeroedSliceM n) = arcNewUninitSliceM n ∧
    (rcNewUninitSliceM n) = arcNewUninitSliceM n ∧
    (rcNewZeroedSliceM n) = arcNewUninitSliceM n ∧
    (List.replicate n (none : Option Nat)).length = n ∧
    ∀ x, x ∈ List.replicate n (none : Option Nat) → x = (none : Option Nat) := by
  simp [arcNewUninitM, arcNewZeroedM, rcNewUninitM, rcNewZeroedM,
    arcTryNewUninitM, arcTryNewZeroedM, rcTryNewUninitM, rcTryNewZeroedM,
    uninitSlotsM, arcNewUninitSliceM, arcNewZeroedSliceM,
    rcNewUninitSliceM, rcNewZeroedSliceM]

structure HandleD where
  value : Nat
  strong : Nat
  weak : Nat

def uniqueRcNewM (value : Nat) : HandleD := { value := value, strong := 1, weak := 0 }

def uniqueRcMapM (h : HandleD) (f : Nat → Nat) : HandleD :=
  { value := f h.value, strong := 1, weak := 0 }

def arcIntoArrayM (h : HandleD) : List Nat := [h.value]
def rcIntoArrayM (h : HandleD) : List Nat := [h.value]

theorem uniqueRcMap_and_intoArray_spec (h : HandleD) (f : Nat → Nat) :
    (uniqueRcMapM h f).value = f h.value ∧
    (uniqueRcMapM h f).strong = 1 ∧
    (uniqueRcMapM h f).weak = 0 ∧
    arcIntoArrayM h = [h.value] ∧
    rcIntoArrayM h = [h.value] ∧
    (uniqueRcNewM h.value).value = h.value ∧
    (uniqueRcNewM h.value).strong = 1 ∧
    (uniqueRcNewM h.value).weak = 0 := by
  simp [uniqueRcMapM, arcIntoArrayM, rcIntoArrayM, uniqueRcNewM]

end Rc2xMoreD

namespace CellxMoreD

structure RefGuardD where
  payload : Option Nat
  state : Int

def refDerefM (g : RefGuardD) : Option Nat := g.payload
def refMapM (g : RefGuardD) (f : Nat → Nat) : Option Nat :=
  match g.payload with
  | none => none
  | some x => some (f x)
def refmSetM (g : RefGuardD) (v : Nat) : RefGuardD :=
  { g with payload := some v }
def refmDerefM (g : RefGuardD) : Option Nat := g.payload

theorem cellx_ref_guard_spec (g : RefGuardD) (f : Nat → Nat) :
    (∀ x, refDerefM g = some x → refMapM g f = some (f x)) ∧
    (∀ x, refDerefM g = some x → refMapM g (fun z => z) = some x) ∧
    refmDerefM (refmSetM g 7) = some 7 ∧
    (refmSetM g 7).state = g.state := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro x hx
    unfold refDerefM at hx
    unfold refMapM
    rw [hx]
  · intro x hx
    unfold refDerefM at hx
    unfold refMapM
    rw [hx]
  · rfl
  · rfl

end CellxMoreD

namespace OpsxMoreD

inductive CoroutineStateD where
  | yielded (value : Nat)
  | complete (value : Nat)

def coroutineYieldedM (value : Nat) : CoroutineStateD := .yielded value
def coroutineCompleteM (value : Nat) : CoroutineStateD := .complete value

inductive BoundD where
  | included (value : Nat)
  | excluded (value : Nat)
  | unbounded

def boundClonedM (b : BoundD) : BoundD := b
def boundCopiedM (b : BoundD) : BoundD := b

theorem opsx_coroutine_and_bound_wrappers (b : BoundD) (a c : Nat) :
    coroutineYieldedM a = .yielded a ∧
    coroutineCompleteM c = .complete c ∧
    coroutineYieldedM a ≠ coroutineCompleteM c ∧
    boundClonedM b = b ∧
    boundCopiedM b = b := by
  refine ⟨rfl, rfl, ?_, rfl, rfl⟩
  intro h
  cases h

end OpsxMoreD

end XDesign.Stdlib.CompatRustMoreD
