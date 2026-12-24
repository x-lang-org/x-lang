import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 1200000

namespace XDesign.Stdlib.CryptoCoreMoreB

/-!
# X stdlib crypto/core contracts, complementary pure-family pass B

Lean 4 core-only (Init) models and machine-checked contracts for pure
computable pieces of:

* `stdlib/core/data/lists.x` — selected pure list helpers not covered by
  `StdlibCollections` (accessors, reverse, zip/flatten, rotation, split/replace,
  predicate helpers, integer comparison, integer min/max/sum, pop helpers).
* `stdlib/core/data/maps.x` — map lookup, entry enumeration, filtering and
  value mapping over the functional `MapFn`/`MapRep` representation.
* `stdlib/ext/crypto/rsa.x` — PSS option/error records, PKCS#1 v1.5
  encrypt gate and block layout, PKCS#1 v1.5 verify flow, OAEP decrypt
  gates and OAEP DB separator scan soundness.
* `stdlib/ext/crypto/ecdsa.x` — public-key unmarshal wrapper and private
  key equality characterization.
* `stdlib/ext/crypto/des.x` — single/triple-DES key-size gates, error text,
  block size and 24-byte key slice reassembly.
* `stdlib/ext/crypto/ed25519.x` — private-key equality via public-key
  derivation results.
* `stdlib/ext/crypto/elliptic.x` — scalar key-generation zero-candidate gate
  and modular range.

The heavily covered crypto core modules are targeted only at remaining
pure wrapper/gate/record surfaces; `lists.x` and `maps.x` extend low-coverage
core data helpers. BigInt arithmetic, cryptographic hardness, mutable
aliasing, constant-time behavior and runtime FFI are not modelled here.
See `formal/ProofLedgerCryptoCoreMoreB.md`.
-/

/-! ## 1. `stdlib/core/data/lists.x` remaining pure families -/

/-! ## accessors -/

def listsFirst {α : Type} : List α → Option α
  | [] => none
  | x :: _ => some x

def listsLast {α : Type} : List α → Option α := List.getLast?

def listsGet {α : Type} (l : List α) (i : Int) : Option α :=
  if i < 0 then none else l[i.toNat]?

def listsGetOr {α : Type} (l : List α) (i : Int) (d : α) : α :=
  (listsGet l i).getD d

theorem listsFirst_spec {α : Type} :
    listsFirst ([] : List α) = none ∧
      ∀ (x : α) (xs : List α), listsFirst (x :: xs) = some x := by
  constructor
  · rfl
  · intro x xs; rfl

theorem listsLast_spec {α : Type} :
    listsLast ([] : List α) = none ∧
      ∀ (l : List α) (x : α), listsLast (l ++ [x]) = some x := by
  constructor
  · rfl
  · intro l x
    simp [listsLast]

theorem listsGet_some_iff {α : Type} (l : List α) (i : Int) (x : α) :
    listsGet l i = some x ↔
      0 ≤ i ∧ ∃ (hlt : i.toNat < l.length), l[i.toNat]'hlt = x := by
  unfold listsGet
  by_cases h : i < 0
  · rw [ite_eq_left h]
    constructor
    · intro hh; simp at hh
    · rintro ⟨h0, _⟩; omega
  · rw [ite_eq_right h]
    have h0 : 0 ≤ i := by omega
    rw [List.getElem?_eq_some_iff]
    constructor
    · rintro ⟨hlt, hget⟩
      exact ⟨h0, hlt, hget⟩
    · rintro ⟨_, hlt, hget⟩
      exact ⟨hlt, hget⟩

theorem listsGetOr_spec {α : Type} (l : List α) (i : Int) (d : α) :
    (i < 0 → listsGetOr l i d = d) ∧
    (0 ≤ i → l.length ≤ i.toNat → listsGetOr l i d = d) ∧
    (0 ≤ i → (hlt : i.toNat < l.length) → listsGetOr l i d = l[i.toNat]'hlt) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold listsGetOr listsGet
    rw [ite_eq_left h]
    rfl
  · intro h0 hle
    unfold listsGetOr listsGet
    have hn : ¬ i < 0 := by omega
    rw [ite_eq_right hn]
    have hnone : l[i.toNat]? = none := List.getElem?_eq_none hle
    rw [hnone]
    rfl
  · intro h0 hlt
    unfold listsGetOr listsGet
    have hn : ¬ i < 0 := by omega
    rw [ite_eq_right hn]
    rw [List.getElem?_eq_getElem hlt]
    rfl

/-! ## reversed -/

def listsReversed {α : Type} : List α → List α
  | [] => []
  | x :: xs => listsReversed xs ++ [x]

theorem listsReversed_eq_reverse {α : Type} (l : List α) :
    listsReversed l = l.reverse := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
      simp [listsReversed, ih, List.reverse_cons]

theorem listsReversed_length {α : Type} (l : List α) :
    (listsReversed l).length = l.length := by
  rw [listsReversed_eq_reverse, List.length_reverse]

theorem listsReversed_involutive {α : Type} (l : List α) :
    listsReversed (listsReversed l) = l := by
  rw [listsReversed_eq_reverse, listsReversed_eq_reverse, List.reverse_reverse]

theorem listsReversed_mem {α : Type} (l : List α) (x : α) :
    x ∈ listsReversed l ↔ x ∈ l := by
  rw [listsReversed_eq_reverse, List.mem_reverse]

/-! ## zip and flatten -/

def listsMinNat (a b : Nat) : Nat := if a < b then a else b

theorem listsMinNat_succ_left_succ_right (a b : Nat) :
    listsMinNat (a + 1) (b + 1) = listsMinNat a b + 1 := by
  unfold listsMinNat
  by_cases h : a < b
  · have h' : a + 1 < b + 1 := by omega
    rw [ite_eq_left h', ite_eq_left h]
  · have h' : ¬ a + 1 < b + 1 := by omega
    rw [ite_eq_right h', ite_eq_right h]

def listsZip {α β : Type} : List α → List β → List (α × β)
  | [], _ => []
  | _, [] => []
  | a :: as, b :: bs => (a, b) :: listsZip as bs

theorem listsZip_spec {α β : Type} (a : List α) (b : List β) :
    (listsZip a b).length = listsMinNat a.length b.length ∧
    (listsZip a b).map Prod.fst = a.take (listsMinNat a.length b.length) ∧
    (listsZip a b).map Prod.snd = b.take (listsMinNat a.length b.length) := by
  have hzeroL : ∀ n : Nat, listsMinNat 0 n = 0 := by
    intro n
    unfold listsMinNat
    by_cases h : 0 < n
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      omega
  have hzeroR : ∀ n : Nat, listsMinNat n 0 = 0 := by
    intro n
    unfold listsMinNat
    have h : ¬ n < 0 := by omega
    rw [ite_eq_right h]
  induction a generalizing b with
  | nil =>
      refine ⟨?_, ?_, ?_⟩
      · simp [listsZip, hzeroL]
      · simp [listsZip, hzeroL]
      · simp [listsZip, hzeroL]
  | cons x xs ih =>
      cases b with
      | nil =>
          refine ⟨?_, ?_, ?_⟩
          · simp [listsZip, hzeroR]
          · simp [listsZip, hzeroR]
          · simp [listsZip, hzeroR]
      | cons y ys =>
          have hl := ih ys
          have hmin : listsMinNat (x :: xs).length (y :: ys).length =
              listsMinNat xs.length ys.length + 1 := by
            simpa using listsMinNat_succ_left_succ_right xs.length ys.length
          by_cases hlt : xs.length < ys.length
          · have hlt' : listsMinNat xs.length ys.length = xs.length := by
              unfold listsMinNat; rw [ite_eq_left hlt]
            have htakeA : List.take (listsMinNat (x :: xs).length (y :: ys).length)
                (x :: xs) = x :: List.take (listsMinNat xs.length ys.length) xs := by
              rw [hmin]
              rw [List.take_succ_cons]
            have htakeB : List.take (listsMinNat (x :: xs).length (y :: ys).length)
                (y :: ys) = y :: List.take (listsMinNat xs.length ys.length) ys := by
              rw [hmin]
              rw [List.take_succ_cons]
            refine ⟨?_, ?_, ?_⟩
            · simp only [listsZip, List.length_cons]
              rw [hl.1]
              exact (listsMinNat_succ_left_succ_right xs.length ys.length).symm
            · simp only [listsZip, List.map_cons, htakeA, hl.2.1]
            · simp only [listsZip, List.map_cons, htakeB, hl.2.2]
          · have hmin' : listsMinNat xs.length ys.length = ys.length := by
              unfold listsMinNat
              rw [ite_eq_right hlt]
            have htakeA : List.take (listsMinNat (x :: xs).length (y :: ys).length)
                (x :: xs) = x :: List.take (listsMinNat xs.length ys.length) xs := by
              rw [hmin]
              rw [List.take_succ_cons]
            have htakeB : List.take (listsMinNat (x :: xs).length (y :: ys).length)
                (y :: ys) = y :: List.take (listsMinNat xs.length ys.length) ys := by
              rw [hmin]
              rw [List.take_succ_cons]
            refine ⟨?_, ?_, ?_⟩
            · simp only [listsZip, List.length_cons]
              rw [hl.1]
              exact (listsMinNat_succ_left_succ_right xs.length ys.length).symm
            · simp only [listsZip, List.map_cons, htakeA, hl.2.1]
            · simp only [listsZip, List.map_cons, htakeB, hl.2.2]

def listsFlatten {α : Type} : List (List α) → List α
  | [] => []
  | row :: rows => row ++ listsFlatten rows

def listsSumLengths {α : Type} : List (List α) → Nat
  | [] => 0
  | row :: rows => row.length + listsSumLengths rows

theorem listsFlatten_length {α : Type} (m : List (List α)) :
    (listsFlatten m).length = listsSumLengths m := by
  induction m with
  | nil => rfl
  | cons row rows ih =>
      simp [listsFlatten, listsSumLengths, ih, List.length_append]

theorem listsFlatten_mem {α : Type} (m : List (List α)) (x : α) :
    x ∈ listsFlatten m ↔ ∃ row ∈ m, x ∈ row := by
  induction m with
  | nil => simp [listsFlatten]
  | cons row rows ih =>
      simp [listsFlatten, ih]

/-! ## rotate -/

def listsRotateLeft {α : Type} (l : List α) (k : Nat) : List α :=
  let s := k % l.length
  l.drop s ++ l.take s

def listsRotateRight {α : Type} (l : List α) (k : Nat) : List α :=
  if l.length = 0 then l
  else listsRotateLeft l (l.length - k % l.length)

theorem listsRotateLeft_length {α : Type} (l : List α) (k : Nat) :
    (listsRotateLeft l k).length = l.length := by
  unfold listsRotateLeft
  dsimp only
  rw [List.length_append, List.length_drop, List.length_take]
  by_cases h : l.length = 0
  · simp [h]
  · have hlt : k % l.length < l.length := Nat.mod_lt k (by omega)
    omega

theorem listsRotateLeft_perm {α : Type} (l : List α) (k : Nat) :
    (listsRotateLeft l k).Perm l := by
  unfold listsRotateLeft
  dsimp only
  have hp := List.perm_append_comm (l₁ := l.drop (k % l.length))
    (l₂ := l.take (k % l.length))
  have hsplit : l.take (k % l.length) ++ l.drop (k % l.length) = l :=
    List.take_append_drop (k % l.length) l
  rw [hsplit] at hp
  exact hp


theorem listsRotateLeft_zero {α : Type} (l : List α) :
    listsRotateLeft l 0 = l := by
  unfold listsRotateLeft
  dsimp only
  have h0 : 0 % l.length = 0 := by
    by_cases h : l.length = 0
    · simp [h]
    · exact Nat.zero_mod _
  rw [h0]
  simp


/-! ## split -/

def listsSplitAt {α : Type} (l : List α) (i : Nat) : List α × List α :=
  (l.take i, l.drop i)

def listsSplitAtChecked {α : Type} (l : List α) (i : Int) :
    Option (List α × List α) :=
  if i < 0 then none
  else if l.length < i.toNat then none
  else some (l.take i.toNat, l.drop i.toNat)

theorem listsSplitAt_spec {α : Type} (l : List α) (i : Nat) :
    (listsSplitAt l i).1.length = min i l.length ∧
    (listsSplitAt l i).2.length = l.length - min i l.length ∧
    (listsSplitAt l i).1 ++ (listsSplitAt l i).2 = l := by
  refine ⟨?_, ?_, ?_⟩
  · simp [listsSplitAt]
  · unfold listsSplitAt
    dsimp only
    rw [List.length_drop]
    by_cases h : i < l.length
    · have hmin : min i l.length = i := Nat.min_eq_left (by omega)
      rw [hmin]
    · have hmin : min i l.length = l.length :=
        Nat.min_eq_right (by omega)
      rw [hmin]
      omega
  · simp [listsSplitAt]

theorem listsSplitAtChecked_iff {α : Type} (l : List α) (i : Int)
    (a b : List α) :
    listsSplitAtChecked l i = some (a, b) ↔
      0 ≤ i ∧ i.toNat ≤ l.length ∧ a = l.take i.toNat ∧ b = l.drop i.toNat := by
  unfold listsSplitAtChecked
  by_cases hneg : i < 0
  · rw [ite_eq_left hneg]
    constructor
    · intro h; simp at h
    · rintro ⟨h0, _⟩; omega
  · rw [ite_eq_right hneg]
    have h0 : 0 ≤ i := by omega
    by_cases hgt : l.length < i.toNat
    · rw [ite_eq_left hgt]
      constructor
      · intro h; simp at h
      · rintro ⟨_, hle, _⟩; omega
    · rw [ite_eq_right hgt]
      have hle : i.toNat ≤ l.length := by omega
      simp only [Option.some.injEq, Prod.mk.injEq]
      constructor
      · rintro ⟨rfl, rfl⟩
        exact ⟨h0, hle, rfl, rfl⟩
      · rintro ⟨_, _, rfl, rfl⟩
        exact ⟨rfl, rfl⟩

def listsSplitFirst {α : Type} : List α → Option (α × List α)
  | [] => none
  | x :: xs => some (x, xs)

def listsSplitLast {α : Type} (l : List α) : Option (α × List α) :=
  match l.getLast? with
  | none => none
  | some last => some (last, l.dropLast)


theorem listsSplitLast_spec {α : Type} (l : List α) (x : α) :
    listsSplitLast (l ++ [x]) = some (x, l) := by
  unfold listsSplitLast
  rw [List.getLast?_concat]
  simp


/-! ## replace -/

def listsReplace {α : Type} (l : List α) (start stop : Nat) (repl : List α) : List α :=
  l.take start ++ repl ++ l.drop stop

theorem listsReplace_spec {α : Type} (l : List α) (start stop : Nat)
    (repl : List α) (hle : start ≤ stop) (hstop : stop ≤ l.length) :
    (listsReplace l start stop repl).length =
        l.length - (stop - start) + repl.length ∧
      ∀ x : α, x ∈ listsReplace l start stop repl ↔
        x ∈ l.take start ∨ x ∈ repl ∨ x ∈ l.drop stop := by
  constructor
  · unfold listsReplace
    rw [List.length_append, List.length_append, List.length_take, List.length_drop]
    have hmin : min start l.length = start := Nat.min_eq_left (by omega)
    rw [hmin]
    omega
  · intro x
    unfold listsReplace
    simp [List.mem_append]

/-! ## predicate helpers -/

def listsContainsFunc {α : Type} (p : α → Bool) : List α → Bool
  | [] => false
  | x :: xs => if p x then true else listsContainsFunc p xs

theorem listsContainsFunc_true_iff {α : Type} (p : α → Bool) (l : List α) :
    listsContainsFunc p l = true ↔ ∃ x ∈ l, p x = true := by
  induction l with
  | nil => simp [listsContainsFunc]
  | cons x xs ih =>
      unfold listsContainsFunc
      by_cases h : p x = true
      · rw [ite_eq_left h]
        constructor
        · intro _; exact ⟨x, by simp, h⟩
        · intro _; rfl
      · rw [ite_eq_right h]
        constructor
        · intro hx
          rcases ih.mp hx with ⟨y, hy, hp⟩
          exact ⟨y, by simp [hy], hp⟩
        · rintro ⟨y, hy, hp⟩
          simp only [List.mem_cons] at hy
          rcases hy with rfl | hy
          · exact absurd hp h
          · exact ih.mpr ⟨y, hy, hp⟩

def listsIndexFunc {α : Type} (p : α → Bool) : List α → Option Nat
  | [] => none
  | x :: xs => if p x then some 0 else (listsIndexFunc p xs).map (fun k => k + 1)

theorem listsIndexFunc_spec {α : Type} (p : α → Bool) (l : List α) :
    (listsIndexFunc p l = none ∧ ∀ x ∈ l, p x = false) ∨
    ∃ (pre : List α) (x : α) (suf : List α),
      l = pre ++ x :: suf ∧ listsIndexFunc p l = some pre.length ∧
      p x = true ∧ ∀ y ∈ pre, p y = false := by
  induction l with
  | nil => exact Or.inl ⟨rfl, by simp⟩
  | cons x xs ih =>
      unfold listsIndexFunc
      by_cases h : p x = true
      · rw [ite_eq_left h]
        exact Or.inr ⟨[], x, xs, by simp, rfl, h, by simp⟩
      · rw [ite_eq_right h]
        have hf : p x = false := by cases hp : p x <;> simp_all
        rcases ih with ⟨hnone, hall⟩ | ⟨pre, y, suf, hl, hidx, hy, hpre⟩
        · left
          refine ⟨by simp [hnone], ?_⟩
          intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hf
          · exact hall z hz
        · right
          refine ⟨x :: pre, y, suf, ?_, ?_, hy, ?_⟩
          · simp [hl]
          · simp [hidx]
          · intro z hz
            simp only [List.mem_cons] at hz
            rcases hz with rfl | hz
            · exact hf
            · exact hpre z hz

def listsEqualFunc {α : Type} (eq : α → α → Bool) : List α → List α → Bool
  | [], [] => true
  | x :: xs, y :: ys => if eq x y then listsEqualFunc eq xs ys else false
  | _, _ => false

theorem listsEqualFunc_true_iff {α : Type} (eq : α → α → Bool)
    (heq : ∀ a b, eq a b = true ↔ a = b) (a b : List α) :
    listsEqualFunc eq a b = true ↔ a = b := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => simp [listsEqualFunc]
      | cons y ys => simp [listsEqualFunc]
  | cons x xs ih =>
      cases b with
      | nil => simp [listsEqualFunc]
      | cons y ys =>
          unfold listsEqualFunc
          by_cases h : eq x y = true
          · rw [ite_eq_left h]
            have hxy : x = y := (heq x y).mp h
            subst hxy
            simp [ih]
          · rw [ite_eq_right h]
            constructor
            · intro hf; exact absurd hf (by simp)
            · intro hlist
              injection hlist with hx _
              exact absurd ((heq x y).mpr hx) h

/-! ## compare lists of integers -/

def listsCompareInts : List Int → List Int → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | x :: xs, y :: ys =>
      if x < y then -1
      else if x > y then 1
      else listsCompareInts xs ys


theorem listsCompareInts_eq_zero_iff (a b : List Int) :
    listsCompareInts a b = 0 ↔ a = b := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => simp [listsCompareInts]
      | cons y ys => simp [listsCompareInts]
  | cons x xs ih =>
      cases b with
      | nil => simp [listsCompareInts]
      | cons y ys =>
          unfold listsCompareInts
          by_cases hlt : x < y
          · rw [ite_eq_left hlt]
            constructor
            · intro h
              have h10 : (-1 : Int) = 0 := h
              omega
            · intro h; simp at h; omega
          · rw [ite_eq_right hlt]
            by_cases hgt : x > y
            · rw [ite_eq_left hgt]
              constructor
              · intro h
                have h10 : (1 : Int) = 0 := h
                omega
              · intro h; simp at h; omega
            · rw [ite_eq_right hgt]
              have hxy : x = y := by omega
              subst hxy
              simp [ih]

/-! ## min/max/sum integers -/

def listsMinInts : List Int → Option Int
  | [] => none
  | x :: xs =>
      match listsMinInts xs with
      | none => some x
      | some m => some (if x < m then x else m)

def listsMaxInts : List Int → Option Int
  | [] => none
  | x :: xs =>
      match listsMaxInts xs with
      | none => some x
      | some m => some (if x > m then x else m)

theorem listsMinInts_none_iff (l : List Int) :
    listsMinInts l = none ↔ l = [] := by
  cases l with
  | nil => simp [listsMinInts]
  | cons y ys =>
      unfold listsMinInts
      cases listsMinInts ys <;> simp

theorem listsMaxInts_none_iff (l : List Int) :
    listsMaxInts l = none ↔ l = [] := by
  cases l with
  | nil => simp [listsMaxInts]
  | cons y ys =>
      unfold listsMaxInts
      cases listsMaxInts ys <;> simp

theorem listsMinInts_spec (l : List Int) (x : Int)
    (h : listsMinInts l = some x) :
    x ∈ l ∧ ∀ v ∈ l, x ≤ v := by
  induction l generalizing x with
  | nil => simp [listsMinInts] at h
  | cons y ys ih =>
      unfold listsMinInts at h
      cases hr : listsMinInts ys with
      | none =>
          rw [hr] at h
          simp only [Option.some.injEq] at h
          subst h
          refine ⟨by simp, ?_⟩
          intro v hv
          simp only [List.mem_cons] at hv
          rcases hv with rfl | hv
          · exact Int.le_refl v
          · have hempty : ys = [] := (listsMinInts_none_iff ys).mp hr
            subst hempty
            simp at hv
      | some m =>
          rw [hr] at h
          have hspec := ih m hr
          simp only [Option.some.injEq] at h
          by_cases hy : y < m
          · rw [ite_eq_left hy] at h
            subst h
            refine ⟨by simp, ?_⟩
            intro v hv
            simp only [List.mem_cons] at hv
            rcases hv with rfl | hv
            · exact Int.le_refl v
            · have hv' := hspec.2 v hv
              omega
          · rw [ite_eq_right hy] at h
            subst h
            refine ⟨by simp [hspec.1], ?_⟩
            intro v hv
            simp only [List.mem_cons] at hv
            rcases hv with rfl | hv
            · omega
            · exact hspec.2 v hv

theorem listsMaxInts_spec (l : List Int) (x : Int)
    (h : listsMaxInts l = some x) :
    x ∈ l ∧ ∀ v ∈ l, v ≤ x := by
  induction l generalizing x with
  | nil => simp [listsMaxInts] at h
  | cons y ys ih =>
      unfold listsMaxInts at h
      cases hr : listsMaxInts ys with
      | none =>
          rw [hr] at h
          simp only [Option.some.injEq] at h
          subst h
          refine ⟨by simp, ?_⟩
          intro v hv
          simp only [List.mem_cons] at hv
          rcases hv with rfl | hv
          · exact Int.le_refl v
          · have hempty : ys = [] := (listsMaxInts_none_iff ys).mp hr
            subst hempty
            simp at hv
      | some m =>
          rw [hr] at h
          have hspec := ih m hr
          simp only [Option.some.injEq] at h
          by_cases hy : y > m
          · rw [ite_eq_left hy] at h
            subst h
            refine ⟨by simp, ?_⟩
            intro v hv
            simp only [List.mem_cons] at hv
            rcases hv with rfl | hv
            · exact Int.le_refl v
            · have hv' := hspec.2 v hv
              omega
          · rw [ite_eq_right hy] at h
            subst h
            refine ⟨by simp [hspec.1], ?_⟩
            intro v hv
            simp only [List.mem_cons] at hv
            rcases hv with rfl | hv
            · omega
            · exact hspec.2 v hv

def listsSumInts : List Int → Int
  | [] => 0
  | x :: xs => x + listsSumInts xs

theorem listsSumInts_append (a b : List Int) :
    listsSumInts (a ++ b) = listsSumInts a + listsSumInts b := by
  induction a with
  | nil => simp [listsSumInts]
  | cons x xs ih =>
      simp only [List.cons_append, listsSumInts]
      rw [ih]
      simp [Int.add_assoc]

/-! ## pop helpers -/

def listsPopIf {α : Type} (p : α → Bool) (l : List α) : Option α × List α :=
  match listsSplitLast l with
  | none => (none, l)
  | some (last, pre) => if p last then (some last, pre) else (none, l)

def listsPopFirst {α : Type} (l : List α) : Option α × List α :=
  match listsSplitFirst l with
  | none => (none, l)
  | some (x, xs) => (some x, xs)

def listsPopLast {α : Type} (l : List α) : Option α × List α :=
  match listsSplitLast l with
  | none => (none, l)
  | some (last, pre) => (some last, pre)

theorem listsPopIf_spec {α : Type} (p : α → Bool) (l : List α) :
    (l = [] → listsPopIf p l = (none, [])) ∧
    ∀ (pre : List α) (x : α), l = pre ++ [x] →
      (p x = true → listsPopIf p l = (some x, pre)) ∧
      (p x = false → listsPopIf p l = (none, pre ++ [x])) := by
  constructor
  · intro hl
    subst hl
    rfl
  · intro pre x hl
    subst hl
    have hspl := listsSplitLast_spec pre x
    unfold listsPopIf
    rw [hspl]
    dsimp only
    constructor
    · intro hp
      rw [ite_eq_left hp]
    · intro hnf
      have hnot : ¬ p x = true := by simp [hnf]
      rw [ite_eq_right hnot]

theorem listsPopEnds_spec {α : Type} :
    listsPopFirst ([] : List α) = (none, []) ∧
    (∀ (x : α) (xs : List α), listsPopFirst (x :: xs) = (some x, xs)) ∧
    listsPopLast ([] : List α) = (none, []) ∧
    (∀ (l : List α) (x : α), listsPopLast (l ++ [x]) = (some x, l)) := by
  refine ⟨rfl, ?_, rfl, ?_⟩
  · intro x xs; rfl
  · intro l x
    unfold listsPopLast
    rw [listsSplitLast_spec l x]

/-! ## 2. `stdlib/core/data/maps.x` bulk helpers -/

abbrev MapFn (K V : Type) := K → Option V

def MapRep [DecidableEq K] (ks : List K) (m : MapFn K V) : Prop :=
  (∀ k, k ∈ ks ↔ ∃ v, m k = some v) ∧ ks.Nodup

def mapsContainsKey {K V : Type} (m : MapFn K V) (k : K) : Bool :=
  decide (m k).isSome

def mapsGet {K V : Type} (m : MapFn K V) (k : K) : Option V := m k

theorem maps_containsKey_iff {K V : Type} [DecidableEq K] (ks : List K)
    (m : MapFn K V) (hrep : MapRep ks m) (k : K) :
    mapsContainsKey m k = true ↔ k ∈ ks := by
  unfold mapsContainsKey
  cases hm : m k with
  | none =>
      simp only [Option.isSome_none, decide_false, Bool.false_eq_true, false_iff]
      intro hk
      rcases (hrep.1 k).mp hk with ⟨w, hw⟩
      rw [hm] at hw
      simp at hw
  | some v =>
      simp only [Option.isSome_some, decide_true, true_iff]
      exact (hrep.1 k).mpr ⟨v, hm⟩

theorem maps_get_spec {K V : Type} [DecidableEq K] (ks : List K)
    (m : MapFn K V) (hrep : MapRep ks m) (k : K) (v : V) :
    (mapsGet m k = some v ↔ k ∈ ks ∧ m k = some v) ∧
    (mapsGet m k = none ↔ k ∉ ks) := by
  constructor
  · constructor
    · intro h
      exact ⟨(hrep.1 k).mpr ⟨v, h⟩, h⟩
    · rintro ⟨_, h⟩
      exact h
  · constructor
    · intro h hmem
      rcases (hrep.1 k).mp hmem with ⟨w, hw⟩
      have h' : m k = none := h
      rw [h'] at hw
      simp at hw
    · intro hnot
      cases hm : m k with
      | none => unfold mapsGet; exact hm
      | some w =>
          exact absurd ((hrep.1 k).mpr ⟨w, hm⟩) hnot

def mapsEntries {K V : Type} (ks : List K) (m : MapFn K V) : List (K × V) :=
  match ks with
  | [] => []
  | k :: rest =>
      match m k with
      | none => mapsEntries rest m
      | some v => (k, v) :: mapsEntries rest m

theorem maps_entries_mem_iff {K V : Type} (ks : List K) (m : MapFn K V)
    (pk : K) (pv : V) :
    (pk, pv) ∈ mapsEntries ks m ↔ pk ∈ ks ∧ m pk = some pv := by
  induction ks with
  | nil => simp [mapsEntries]
  | cons k rest ih =>
      unfold mapsEntries
      cases hm : m k with
      | none =>
          constructor
          · intro hp
            have h := ih.mp hp
            exact ⟨by simp [h.1], h.2⟩
          · rintro ⟨hpk, hpm⟩
            simp only [List.mem_cons] at hpk
            rcases hpk with rfl | hkr
            · rw [hm] at hpm
              simp at hpm
            · exact ih.mpr ⟨hkr, hpm⟩
      | some v =>
          simp only [List.mem_cons]
          constructor
          · rintro (heq | hp)
            · cases heq
              exact ⟨Or.inl rfl, hm⟩
            · have h := ih.mp hp
              exact ⟨Or.inr h.1, h.2⟩
          · rintro ⟨hpk, hpm⟩
            rcases hpk with hpk_eq | hkr
            · left
              rw [hpk_eq] at hpm
              rw [hm] at hpm
              injection hpm with hvp
              cases hpk_eq
              subst hvp
              rfl
            · right
              exact ih.mpr ⟨hkr, hpm⟩

theorem maps_entries_length {K V : Type} (ks : List K) (m : MapFn K V)
    (hkeys : ∀ k ∈ ks, ∃ v, m k = some v) :
    (mapsEntries ks m).length = ks.length := by
  induction ks with
  | nil => rfl
  | cons k rest ih =>
      unfold mapsEntries
      have hk := hkeys k (by simp)
      cases hm : m k with
      | none =>
          rcases hk with ⟨v, hv⟩
          rw [hm] at hv
          simp at hv
      | some v =>
          have hrest : ∀ x ∈ rest, ∃ w, m x = some w :=
            fun x hx => hkeys x (by simp [hx])
          simp [ih hrest]

def mapsFilter [DecidableEq K] (p : K → V → Bool) (ks : List K)
    (m : MapFn K V) : List K × MapFn K V :=
  (ks.filter (fun k => match m k with
      | none => false
      | some v => p k v),
   fun k => match m k with
      | none => none
      | some v => if p k v then some v else none)

theorem maps_filter_lookup_iff {K V : Type} [DecidableEq K]
    (p : K → V → Bool) (ks : List K) (m : MapFn K V) (k : K) (v : V) :
    (mapsFilter p ks m).2 k = some v ↔ m k = some v ∧ p k v = true := by
  unfold mapsFilter
  dsimp only
  cases hm : m k with
  | none =>
      simp
  | some w =>
      dsimp only
      by_cases hp : p k w = true
      · rw [ite_eq_left hp]
        constructor
        · intro h
          injection h with hwv
          subst hwv
          exact ⟨rfl, hp⟩
        · rintro ⟨h, _⟩
          exact h
      · rw [ite_eq_right hp]
        constructor
        · intro h
          simp at h
        · rintro ⟨h, hpv⟩
          injection h with hwv
          subst hwv
          exact absurd hpv hp

def mapsMapValues {K W V : Type} (f : V → W) (ks : List K)
    (m : MapFn K V) : List K × MapFn K W :=
  (ks, fun k => (m k).map f)

theorem maps_mapValues_spec {K V W : Type} [DecidableEq K]
    (f : V → W) (ks : List K) (m : MapFn K V) (hrep : MapRep ks m) :
    (mapsMapValues f ks m).1 = ks ∧
    (∀ k w, (mapsMapValues f ks m).2 k = some w ↔
      ∃ v, m k = some v ∧ f v = w) ∧
    MapRep ks (mapsMapValues f ks m).2 := by
  refine ⟨rfl, ?_, ?_⟩
  · intro k w
    unfold mapsMapValues
    dsimp only
    cases hm : m k with
    | none => simp
    | some v => simp
  · constructor
    · intro k
      constructor
      · intro hk
        rcases (hrep.1 k).mp hk with ⟨v, hv⟩
        exact ⟨f v, by simp [mapsMapValues, hv]⟩
      · rintro ⟨w, hw⟩
        have hw' : (m k).map f = some w := hw
        cases hm : m k with
        | none => simp [hm] at hw'
        | some v => exact (hrep.1 k).mpr ⟨v, hm⟩
    · exact hrep.2

theorem maps_filter_preserves_rep {K V : Type} [DecidableEq K]
    (p : K → V → Bool) (ks : List K) (m : MapFn K V) (hrep : MapRep ks m) :
    MapRep (mapsFilter p ks m).1 (mapsFilter p ks m).2 := by
  have hkey : ∀ k : K,
      k ∈ (mapsFilter p ks m).1 ↔ ∃ v, m k = some v ∧ p k v = true := by
    intro k
    unfold mapsFilter
    dsimp only
    rw [List.mem_filter]
    constructor
    · rintro ⟨hk, hp⟩
      rcases (hrep.1 k).mp hk with ⟨v, hv⟩
      refine ⟨v, hv, ?_⟩
      rw [hv] at hp
      exact hp
    · rintro ⟨v, hv, hp⟩
      refine ⟨(hrep.1 k).mpr ⟨v, hv⟩, ?_⟩
      rw [hv]
      exact hp
  constructor
  · intro k
    rw [hkey k]
    constructor
    · rintro ⟨v, hv, hp⟩
      exact ⟨v, (maps_filter_lookup_iff p ks m k v).mpr ⟨hv, hp⟩⟩
    · rintro ⟨w, hw⟩
      have hspec := (maps_filter_lookup_iff p ks m k w).mp hw
      exact ⟨w, hspec.1, hspec.2⟩
  · unfold mapsFilter
    dsimp only
    exact List.Nodup.sublist List.filter_sublist hrep.2

/-! ## 3. `stdlib/ext/crypto` remaining pure wrapper/gate surfaces -/

/-! ## RSA -/

structure RsaPssOptionsB where
  hashKind : String

def rsaPssOptionsHashFuncB (o : RsaPssOptionsB) : String := o.hashKind

inductive RsaKindB where
  | invalidInput
  | invalidData

structure RsaErrB where
  kind : RsaKindB
  message : String

def rsaInputErrorB (m : String) : RsaErrB := ⟨RsaKindB.invalidInput, m⟩
def rsaVerificationErrorB : RsaErrB :=
  ⟨RsaKindB.invalidData, "crypto/rsa: verification error"⟩
def rsaErrDecryptionB : RsaErrB :=
  ⟨RsaKindB.invalidData, "crypto/rsa: decryption error"⟩
def rsaErrTooLongB : RsaErrB :=
  ⟨RsaKindB.invalidInput, "crypto/rsa: message too long for RSA key size"⟩
def rsaEncryptPkcs1v15ErrorB : RsaErrB :=
  ⟨RsaKindB.invalidInput, "rsa: message too long for RSA key size"⟩

theorem rsa_pss_options_and_errors_spec (o : RsaPssOptionsB) :
    rsaPssOptionsHashFuncB o = o.hashKind ∧
    (∀ m : String,
      (rsaInputErrorB m).kind = RsaKindB.invalidInput ∧
      (rsaInputErrorB m).message = m) ∧
    rsaVerificationErrorB.kind = RsaKindB.invalidData ∧
    rsaVerificationErrorB.message = "crypto/rsa: verification error" ∧
    rsaErrDecryptionB.kind = RsaKindB.invalidData ∧
    rsaErrDecryptionB.message = "crypto/rsa: decryption error" ∧
    rsaErrTooLongB.kind = RsaKindB.invalidInput ∧
    rsaErrTooLongB.message = "crypto/rsa: message too long for RSA key size" ∧
    rsaEncryptPkcs1v15ErrorB.kind = RsaKindB.invalidInput ∧
    rsaEncryptPkcs1v15ErrorB.message = "rsa: message too long for RSA key size" := by
  simp [rsaPssOptionsHashFuncB, rsaInputErrorB, rsaVerificationErrorB,
    rsaErrDecryptionB, rsaErrTooLongB, rsaEncryptPkcs1v15ErrorB]

def rsaEncryptPkcs1v15GateB (size : Int) (msgLen : Nat) : Option RsaErrB :=
  if (msgLen : Int) > size - 11 then some rsaEncryptPkcs1v15ErrorB else none

theorem rsa_encrypt_pkcs1v15_gate_spec (size : Int) (msgLen : Nat) :
    ((msgLen : Int) > size - 11 →
      rsaEncryptPkcs1v15GateB size msgLen = some rsaEncryptPkcs1v15ErrorB) ∧
    ((msgLen : Int) ≤ size - 11 →
      rsaEncryptPkcs1v15GateB size msgLen = none) := by
  constructor
  · intro h
    unfold rsaEncryptPkcs1v15GateB
    rw [ite_eq_left h]
  · intro h
    unfold rsaEncryptPkcs1v15GateB
    have hnot : ¬ (msgLen : Int) > size - 11 := by omega
    rw [ite_eq_right hnot]

def rsaPkcs1v15EncryptBlockB (message ps : List Nat) : List Nat :=
  ([0, 2] ++ ps) ++ (0 :: message)

theorem rsa_pkcs1v15_encrypt_layout_spec (size : Nat) (message ps : List Nat)
    (hm : 11 ≤ size) (hlen : message.length ≤ size - 11)
    (hps : ps.length = size - 3 - message.length)
    (hnz : ∀ b ∈ ps, b ≠ 0) :
    (rsaPkcs1v15EncryptBlockB message ps).length = size ∧
    (rsaPkcs1v15EncryptBlockB message ps).take 2 = [0, 2] ∧
    (rsaPkcs1v15EncryptBlockB message ps).drop (2 + ps.length) = 0 :: message ∧
    (∀ b ∈ ps, b ≠ 0) := by
  refine ⟨?_, ?_, ?_, hnz⟩
  · unfold rsaPkcs1v15EncryptBlockB
    simp only [List.length_append, List.length_cons, List.length_nil, hps]
    omega
  · unfold rsaPkcs1v15EncryptBlockB
    simp
  · unfold rsaPkcs1v15EncryptBlockB
    have hprefix : ([0, 2] ++ ps).length = 2 + ps.length := by simp; omega
    rw [← hprefix]
    exact List.drop_left

inductive RsaResultB where
  | ok
  | err (e : RsaErrB)

def rsaVerifyPkcs1v15FlowB (size sigLen : Nat) (n s : Nat)
    (expected : List Nat) (pow : Nat → Nat)
    (i2osp : Nat → Option (List Nat))
    (eqBytes : List Nat → List Nat → Bool) : RsaResultB :=
  if sigLen ≠ size then .err rsaVerificationErrorB
  else if n ≤ s then .err rsaVerificationErrorB
  else
    match i2osp (pow s) with
    | none => .err rsaVerificationErrorB
    | some actual =>
        if eqBytes actual expected = true then .ok else .err rsaVerificationErrorB

theorem rsa_verify_pkcs1v15_flow_spec (size sigLen n s : Nat)
    (expected : List Nat) (pow : Nat → Nat)
    (i2osp : Nat → Option (List Nat))
    (eqBytes : List Nat → List Nat → Bool) :
    (sigLen ≠ size →
      rsaVerifyPkcs1v15FlowB size sigLen n s expected pow i2osp eqBytes =
        .err rsaVerificationErrorB) ∧
    (sigLen = size → n ≤ s →
      rsaVerifyPkcs1v15FlowB size sigLen n s expected pow i2osp eqBytes =
        .err rsaVerificationErrorB) ∧
    (sigLen = size → s < n → i2osp (pow s) = none →
      rsaVerifyPkcs1v15FlowB size sigLen n s expected pow i2osp eqBytes =
        .err rsaVerificationErrorB) ∧
    (sigLen = size → s < n → ∀ actual, i2osp (pow s) = some actual →
      rsaVerifyPkcs1v15FlowB size sigLen n s expected pow i2osp eqBytes =
        (if eqBytes actual expected = true then RsaResultB.ok
          else .err rsaVerificationErrorB)) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold rsaVerifyPkcs1v15FlowB
    rw [ite_eq_left h]
  · intro hsize hle
    unfold rsaVerifyPkcs1v15FlowB
    have hne : ¬ sigLen ≠ size := by omega
    rw [ite_eq_right hne, ite_eq_left hle]
  · intro hsize hslt hnone
    unfold rsaVerifyPkcs1v15FlowB
    have hne : ¬ sigLen ≠ size := by omega
    have hnle : ¬ n ≤ s := by omega
    rw [ite_eq_right hne, ite_eq_right hnle]
    rw [hnone]
  · intro hsize hslt actual hactual
    unfold rsaVerifyPkcs1v15FlowB
    have hne : ¬ sigLen ≠ size := by omega
    have hnle : ¬ n ≤ s := by omega
    rw [ite_eq_right hne, ite_eq_right hnle]
    rw [hactual]

def rsaOaepScanDbGo (db : List Nat) : Nat → Nat → Option Nat
  | 0, _ => none
  | fuel + 1, i =>
      if db.length ≤ i then none
      else
        let b := db.getD i 0
        if b = 1 then some i
        else if b = 0 then rsaOaepScanDbGo db fuel (i + 1)
        else none

def rsaOaepScanDbB (hlen : Nat) (db : List Nat) : Option Nat :=
  rsaOaepScanDbGo db (db.length + 1) hlen

theorem rsa_oaep_scanDB_sound (hlen : Nat) (db : List Nat) (sep : Nat)
    (h : rsaOaepScanDbB hlen db = some sep) :
    hlen ≤ sep ∧ sep < db.length ∧ db.getD sep 0 = 1 ∧
      ∀ i, hlen ≤ i → i < sep → db.getD i 0 = 0 := by
  unfold rsaOaepScanDbB at h
  have gen : ∀ (fuel i sep : Nat),
      rsaOaepScanDbGo db fuel i = some sep →
      i ≤ sep ∧ sep < db.length ∧ db.getD sep 0 = 1 ∧
        ∀ j, i ≤ j → j < sep → db.getD j 0 = 0 := by
    intro fuel
    induction fuel with
    | zero =>
        intro i sep hgo
        simp [rsaOaepScanDbGo] at hgo
    | succ fuel ih =>
        intro i sep hgo
        unfold rsaOaepScanDbGo at hgo
        by_cases hlenI : db.length ≤ i
        · rw [ite_eq_left hlenI] at hgo
          simp at hgo
        · rw [ite_eq_right hlenI] at hgo
          dsimp only at hgo
          by_cases hb1 : db.getD i 0 = 1
          · rw [ite_eq_left hb1] at hgo
            simp only [Option.some.injEq] at hgo
            subst hgo
            refine ⟨Nat.le_refl i, by omega, hb1, ?_⟩
            intro j hj1 hj2
            omega
          · rw [ite_eq_right hb1] at hgo
            by_cases hb0 : db.getD i 0 = 0
            · rw [ite_eq_left hb0] at hgo
              have hrec := ih (i + 1) sep hgo
              refine ⟨by omega, hrec.2.1, hrec.2.2.1, ?_⟩
              intro j hj1 hj2
              by_cases hji : j = i
              · subst hji
                exact hb0
              · exact hrec.2.2.2 j (by omega) hj2
            · rw [ite_eq_right hb0] at hgo
              simp at hgo
  exact gen (db.length + 1) hlen sep h

def rsaOaepDecryptLengthGateB (size ctLen : Nat) : Option RsaErrB :=
  if ctLen ≠ size then some rsaErrDecryptionB else none

def rsaOaepDecryptGateB (size hLen em0 : Nat) : Option RsaErrB :=
  if size < 2 * hLen + 2 then some rsaErrDecryptionB
  else if em0 ≠ 0 then some rsaErrDecryptionB
  else none

theorem rsa_oaep_decrypt_gate_spec (size hLen em0 ctLen : Nat) :
    (ctLen ≠ size →
      rsaOaepDecryptLengthGateB size ctLen = some rsaErrDecryptionB) ∧
    (ctLen = size →
      (rsaOaepDecryptGateB size hLen em0 = none ↔
        2 * hLen + 2 ≤ size ∧ em0 = 0)) ∧
    (size < 2 * hLen + 2 →
      rsaOaepDecryptGateB size hLen em0 = some rsaErrDecryptionB) ∧
    (2 * hLen + 2 ≤ size → em0 ≠ 0 →
      rsaOaepDecryptGateB size hLen em0 = some rsaErrDecryptionB) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold rsaOaepDecryptLengthGateB
    rw [ite_eq_left h]
  · intro _
    unfold rsaOaepDecryptGateB
    by_cases hsize : size < 2 * hLen + 2
    · rw [ite_eq_left hsize]
      constructor
      · intro h; simp at h
      · rintro ⟨h, _⟩; omega
    · rw [ite_eq_right hsize]
      by_cases hem : em0 ≠ 0
      · rw [ite_eq_left hem]
        constructor
        · intro h; simp at h
        · rintro ⟨_, h0⟩; exact absurd h0 hem
      · rw [ite_eq_right hem]
        have hem0 : em0 = 0 := by omega
        constructor
        · intro _; exact ⟨by omega, hem0⟩
        · intro _; rfl
  · intro h
    unfold rsaOaepDecryptGateB
    rw [ite_eq_left h]
  · intro hle hem
    unfold rsaOaepDecryptGateB
    have hnlt : ¬ size < 2 * hLen + 2 := by omega
    rw [ite_eq_right hnlt, ite_eq_left hem]

/-! ## ECDSA -/

structure EcdsaPointB where
  x : Nat
  y : Nat
  infinity : Bool

structure EcdsaPubKeyB where
  curve : Nat
  point : EcdsaPointB

inductive EcResB (α : Type) where
  | ok (v : α)
  | error (msg : String)

def ecdsaUnmarshalPublicKeyB (curve : Nat) (data : List Nat)
    (unmarshal : List Nat → EcResB EcdsaPointB) : EcResB EcdsaPubKeyB :=
  match unmarshal data with
  | .error e => .error e
  | .ok p => .ok { curve := curve, point := p }

theorem ecdsa_unmarshal_public_key_spec (curve : Nat) (data : List Nat)
    (unmarshal : List Nat → EcResB EcdsaPointB) :
    (∀ e : String, unmarshal data = .error e →
      ecdsaUnmarshalPublicKeyB curve data unmarshal = .error e) ∧
    (∀ p : EcdsaPointB, unmarshal data = .ok p →
      ecdsaUnmarshalPublicKeyB curve data unmarshal =
        .ok { curve := curve, point := p }) := by
  constructor
  · intro e h
    unfold ecdsaUnmarshalPublicKeyB
    rw [h]
  · intro p h
    unfold ecdsaUnmarshalPublicKeyB
    rw [h]

def ecdsaPrivateKeyEqualB (d1 d2 : Nat) (pub1 pub2 : Nat)
    (pubEq : Nat → Nat → Bool) : Bool :=
  decide (d1 = d2) && pubEq pub1 pub2

theorem ecdsa_private_key_equal_iff (d1 d2 pub1 pub2 : Nat)
    (pubEq : Nat → Nat → Bool) :
    ecdsaPrivateKeyEqualB d1 d2 pub1 pub2 pubEq = true ↔
      d1 = d2 ∧ pubEq pub1 pub2 = true := by
  simp [ecdsaPrivateKeyEqualB, Bool.and_eq_true]

/-! ## DES -/

structure DesCipherB where
  keys : List Nat

structure TripleDesCipherB where
  k1 : DesCipherB
  k2 : DesCipherB
  k3 : DesCipherB

inductive DesResB (α : Type) where
  | ok (v : α)
  | error (msg : String)

def desBlockSizeB : Nat := 8

def desKeySizeErrorErrorB (n : Nat) : String :=
  "crypto/des: invalid key size " ++ toString n

def desNewCipherB (key : List Nat)
    (makeKeys : List Nat → List Nat) : DesResB DesCipherB :=
  if key.length ≠ 8 then
    .error ("crypto/des: invalid key size " ++ toString key.length)
  else .ok { keys := makeKeys key }

theorem des_new_cipher_spec (key : List Nat) (makeKeys : List Nat → List Nat) :
    (key.length ≠ 8 →
      desNewCipherB key makeKeys =
        .error ("crypto/des: invalid key size " ++ toString key.length)) ∧
    (key.length = 8 →
      desNewCipherB key makeKeys = .ok { keys := makeKeys key }) := by
  constructor
  · intro h
    unfold desNewCipherB
    rw [ite_eq_left h]
  · intro h
    unfold desNewCipherB
    have hne : ¬ key.length ≠ 8 := by omega
    rw [ite_eq_right hne]

def desSliceB (l : List Nat) (start stop : Nat) : List Nat :=
  (l.drop start).take (stop - start)

def desNewTripleDesCipherB (key : List Nat)
    (makeKeys : List Nat → List Nat) : DesResB TripleDesCipherB :=
  if key.length ≠ 24 then
    .error ("crypto/des: invalid key size " ++ toString key.length)
  else
    .ok { k1 := { keys := makeKeys (desSliceB key 0 8) },
          k2 := { keys := makeKeys (desSliceB key 8 16) },
          k3 := { keys := makeKeys (desSliceB key 16 24) } }

theorem des_new_triple_des_cipher_spec (key : List Nat)
    (makeKeys : List Nat → List Nat) :
    (key.length ≠ 24 →
      desNewTripleDesCipherB key makeKeys =
        .error ("crypto/des: invalid key size " ++ toString key.length)) ∧
    (key.length = 24 →
      desNewTripleDesCipherB key makeKeys =
        .ok { k1 := { keys := makeKeys (key.take 8) },
              k2 := { keys := makeKeys ((key.drop 8).take 8) },
              k3 := { keys := makeKeys (key.drop 16) } } ∧
      key.take 8 ++ (key.drop 8).take 8 ++ key.drop 16 = key) := by
  constructor
  · intro h
    unfold desNewTripleDesCipherB
    rw [ite_eq_left h]
  · intro hlen
    unfold desNewTripleDesCipherB
    have hne : ¬ key.length ≠ 24 := by omega
    rw [ite_eq_right hne]
    have hslice16 : (key.drop 16).take 8 = key.drop 16 := by
      apply List.take_of_length_le
      rw [List.length_drop]
      omega
    have hslice0 : (key.drop 0).take 8 = key.take 8 := by simp
    have hslice8 : (key.drop 8).take (16 - 8) = (key.drop 8).take 8 := by
      rfl
    have hpart : key.take 8 ++ (key.drop 8).take 8 ++ key.drop 16 = key := by
      have h1 : key.take 8 ++ key.drop 8 = key := List.take_append_drop 8 key
      have h2 : (key.drop 8).take 8 ++ key.drop 16 = key.drop 8 := by
        have h2' : (key.drop 8).take 8 ++ (key.drop 8).drop 8 = key.drop 8 :=
          List.take_append_drop 8 (key.drop 8)
        have h3 : (key.drop 8).drop 8 = key.drop 16 := by
          rw [List.drop_drop]
        rw [h3] at h2'
        exact h2'
      rw [List.append_assoc, h2, h1]
    constructor
    · simp only [desSliceB, hslice0, hslice8, hslice16]
    · exact hpart

theorem des_block_size_and_error_spec (n : Nat) :
    desBlockSizeB = 8 ∧
    desKeySizeErrorErrorB n = "crypto/des: invalid key size " ++ toString n := by
  constructor
  · rfl
  · rfl

/-! ## Ed25519 -/

def ed25519PrivateKeyEqualB (first second : List Nat)
    (pubKey : List Nat → Option (List Nat)) : Bool :=
  match pubKey first, pubKey second with
  | some a, some b => decide (a = b)
  | _, _ => false

theorem ed25519_private_key_equal_spec (first second : List Nat)
    (pubKey : List Nat → Option (List Nat)) :
    (ed25519PrivateKeyEqualB first second pubKey = true ↔
      ∃ a b, pubKey first = some a ∧ pubKey second = some b ∧ a = b) ∧
    (pubKey first = none →
      ed25519PrivateKeyEqualB first second pubKey = false) ∧
    (pubKey second = none →
      ed25519PrivateKeyEqualB first second pubKey = false) := by
  constructor
  · unfold ed25519PrivateKeyEqualB
    cases h1 : pubKey first <;> cases h2 : pubKey second <;> simp
  · constructor
    · intro h
      unfold ed25519PrivateKeyEqualB
      rw [h]
    · intro h
      unfold ed25519PrivateKeyEqualB
      cases h1 : pubKey first <;> simp [h]

/-! ## Elliptic -/

inductive EllResB (α : Type) where
  | ok (v : α)
  | error (msg : String)

def ellipticGenerateKeyB (candidate : Nat) (scalarBase : Nat → Nat) :
    EllResB (Nat × Nat) :=
  if candidate = 0 then .error "elliptic: random scalar out of range"
  else .ok (candidate, scalarBase candidate)

theorem elliptic_generate_key_spec (n raw : Nat) (hn : 0 < n)
    (scalarBase : Nat → Nat) :
    let candidate := raw % n
    (candidate = 0 →
      ellipticGenerateKeyB candidate scalarBase =
        .error "elliptic: random scalar out of range") ∧
    (candidate ≠ 0 →
      ellipticGenerateKeyB candidate scalarBase =
          .ok (candidate, scalarBase candidate) ∧
        candidate < n) := by
  dsimp only
  constructor
  · intro h
    unfold ellipticGenerateKeyB
    rw [ite_eq_left h]
  · intro h
    constructor
    · unfold ellipticGenerateKeyB
      rw [ite_eq_right h]
    · exact Nat.mod_lt raw hn

end XDesign.Stdlib.CryptoCoreMoreB
