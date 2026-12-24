/-
  XDesign.Stdlib.BytesMore
  ------------------------
  Higher-level contract proofs for `stdlib/core/data/bytes.x` (module `bytes`),
  building on the core model in `XDesign.Stdlib.Bytes`:

  * `bytes_find`: completeness and minimality of `findSub`.
  * `bytes_compare`: lexicographic order laws over byte lists.
  * derived helpers mirroring X code: `bjoin`, `endsWith` / `cutPrefix` /
    `cutSuffix` / `cut`, `trimLeft` / `trimRight` / `trimSpace`, ASCII case
    folding (`beqFold`, `toLowerBytes`, `toUpperBytes`), and `countSub`
    (`bytes_count`).

  Model conventions are inherited from `StdlibBytes.lean`; byte lists are
  `List Nat`, indices are `Nat` (negative runtime arguments are out of scope).
-/

import XDesign.StdlibBytes

namespace XDesign.Stdlib.BytesMore

open XDesign.Stdlib.Bytes

/-! ## `bytes_find`: completeness and minimality of `findSub` -/

theorem matchAt_nil_needle (data : List Nat) (pos : Nat) :
    matchAt data [] pos = true := by
  simp [matchAt, matchPrefix]

theorem matchAt_zero_cons (x : Nat) (xs needle : List Nat) :
    matchAt (x :: xs) needle 0 = matchPrefix (x :: xs) needle := rfl

theorem matchAt_succ_cons (x : Nat) (xs needle : List Nat) (pos : Nat) :
    matchAt (x :: xs) needle (pos + 1) = matchAt xs needle pos := rfl

theorem findSub_cons_eq (x : Nat) (xs : List Nat) (y : Nat) (ys : List Nat) :
    findSub (x :: xs) (y :: ys) =
      if (x == y) && matchPrefix xs ys then some 0
      else (findSub xs (y :: ys)).map (fun i => i + 1) := by
  have hbase : findSub (x :: xs) (y :: ys) =
      (if (x == y) && matchPrefix xs ys then some 0
       else match findSub xs (y :: ys) with
            | some i => some (i + 1)
            | none => none) := rfl
  rw [hbase]
  by_cases h : ((x == y) && matchPrefix xs ys) = true
  · simp only [h, ↓reduceIte]
  · simp only [h, Bool.false_eq_true, ↓reduceIte]
    cases findSub xs (y :: ys) <;> rfl

theorem findSub_none_iff : ∀ (data needle : List Nat),
    findSub data needle = none ↔ ∀ pos, matchAt data needle pos = false
  | data, [] => by
      constructor
      · intro h
        rw [findSub_empty] at h
        exact absurd h (by simp)
      · intro hall
        have h0 := hall 0
        rw [matchAt_nil_needle] at h0
        exact Bool.noConfusion h0
  | [], y :: ys => by
      constructor
      · intro _ pos
        simp [matchAt, matchPrefix]
      · intro _
        rfl
  | x :: xs, y :: ys => by
      rw [findSub_cons_eq]
      by_cases hm : ((x == y) && matchPrefix xs ys) = true
      · have hpre : matchPrefix (x :: xs) (y :: ys) = true := hm
        simp only [hm, ↓reduceIte, reduceCtorEq, false_iff]
        intro hall
        have h0 := hall 0
        rw [matchAt_zero_cons, hpre] at h0
        exact Bool.noConfusion h0
      · have hmp : matchPrefix (x :: xs) (y :: ys) = false := by
          show ((x == y) && matchPrefix xs ys) = false
          cases hb : ((x == y) && matchPrefix xs ys) <;> simp_all
        simp only [hm]
        constructor
        · intro hnone
          have hf : findSub xs (y :: ys) = none := by
            cases hfs : findSub xs (y :: ys) with
            | none => rfl
            | some k =>
                rw [hfs] at hnone
                simp at hnone
          have hall := (findSub_none_iff xs (y :: ys)).1 hf
          intro pos
          cases pos with
          | zero =>
              rw [matchAt_zero_cons]
              exact hmp
          | succ q =>
              rw [matchAt_succ_cons]
              exact hall q
        · intro hall
          have hf : findSub xs (y :: ys) = none := by
            rw [findSub_none_iff]
            intro q
            have hq := hall (q + 1)
            rwa [matchAt_succ_cons] at hq
          rw [hf]
          rfl

theorem findSub_some_match (data needle : List Nat) (i : Nat)
    (h : findSub data needle = some i) : matchAt data needle i = true := by
  rcases findSub_sound data needle i h with ⟨_, rest, hdrop⟩
  rw [matchAt_true_iff]
  exact ⟨rest, hdrop⟩

theorem findSub_minimal : ∀ (data needle : List Nat) (i : Nat),
    findSub data needle = some i → ∀ j, j < i → matchAt data needle j = false
  | data, [], i, h => by
      have hi : i = 0 := by
        simpa [findSub_empty] using h.symm
      intro j hj
      omega
  | [], y :: ys, i, h => by
      simp [findSub] at h
  | x :: xs, y :: ys, i, h => by
      rw [findSub_cons_eq] at h
      by_cases hm : ((x == y) && matchPrefix xs ys) = true
      · simp only [hm, ↓reduceIte, Option.some.injEq] at h
        intro j hj
        omega
      · have hmp : matchPrefix (x :: xs) (y :: ys) = false := by
          show ((x == y) && matchPrefix xs ys) = false
          cases hb : ((x == y) && matchPrefix xs ys) <;> simp_all
        simp only [hm] at h
        cases hf : findSub xs (y :: ys) with
        | none =>
            rw [hf] at h
            simp at h
        | some k =>
            rw [hf] at h
            simp only [Option.map_some] at h
            have hik : i = k + 1 := by simpa using h.symm
            intro j hj
            cases j with
            | zero =>
                rw [matchAt_zero_cons]
                exact hmp
            | succ q =>
                rw [matchAt_succ_cons]
                exact findSub_minimal xs (y :: ys) k hf q (by omega)

theorem findSub_some_iff_min (data needle : List Nat) (i : Nat) :
    findSub data needle = some i ↔
      matchAt data needle i = true ∧ ∀ j, j < i → matchAt data needle j = false := by
  constructor
  · intro h
    exact ⟨findSub_some_match data needle i h, findSub_minimal data needle i h⟩
  · rintro ⟨hmi, hmin⟩
    cases hf : findSub data needle with
    | none =>
        have hall := (findSub_none_iff data needle).1 hf
        have hfalse := hall i
        rw [hfalse] at hmi
        exact Bool.noConfusion hmi
    | some k =>
        have hmk := findSub_some_match data needle k hf
        have hminimal := findSub_minimal data needle k hf
        have hik : i = k := by
          by_cases h1 : k < i
          · have hf' := hmin k h1
            rw [hmk] at hf'
            exact Bool.noConfusion hf'
          · by_cases h2 : i < k
            · have hf' := hminimal i h2
              rw [hmi] at hf'
              exact Bool.noConfusion hf'
            · omega
        simp [hik]

theorem findSub_some_of_match (data needle : List Nat) (pos : Nat)
    (hp : matchAt data needle pos = true) :
    ∃ i, findSub data needle = some i := by
  cases hf : findSub data needle with
  | some i => exact ⟨i, rfl⟩
  | none =>
      have hall := (findSub_none_iff data needle).1 hf
      have hfalse := hall pos
      rw [hfalse] at hp
      exact Bool.noConfusion hp

theorem findSub_some_le_of_match (data needle : List Nat) (pos : Nat)
    (hp : matchAt data needle pos = true) :
    ∃ i, findSub data needle = some i ∧ i ≤ pos := by
  cases hf : findSub data needle with
  | none =>
      have hall := (findSub_none_iff data needle).1 hf
      have hfalse := hall pos
      rw [hfalse] at hp
      exact Bool.noConfusion hp
  | some i =>
      refine ⟨i, rfl, ?_⟩
      by_cases hlt : pos < i
      · have hfalse := findSub_minimal data needle i hf pos hlt
        rw [hfalse] at hp
        exact Bool.noConfusion hp
      · omega

theorem findSub_none_of_length_gt (data needle : List Nat)
    (h : data.length < needle.length) : findSub data needle = none := by
  rw [findSub_none_iff]
  intro pos
  cases hm : matchAt data needle pos with
  | false => rfl
  | true =>
      exfalso
      rcases (matchAt_true_iff data needle pos).1 hm with ⟨rest, hdrop⟩
      have hlen : (data.drop pos).length = needle.length + rest.length := by
        rw [hdrop, List.length_append]
      have hle : (data.drop pos).length ≤ data.length := by
        rw [List.length_drop]
        exact Nat.sub_le _ _
      omega

/-! ## `bytes_compare`: lexicographic order laws -/

/-- `bytes_compare(a, b)`: lexicographic comparison of two byte lists. -/
def bcompare : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | x :: xs, y :: ys =>
      if x < y then -1
      else if x > y then 1
      else bcompare xs ys

theorem bcompare_nil_nil : bcompare [] [] = 0 := rfl

theorem bcompare_nil_cons (y : Nat) (ys : List Nat) : bcompare [] (y :: ys) = -1 := rfl

theorem bcompare_cons_nil (x : Nat) (xs : List Nat) : bcompare (x :: xs) [] = 1 := rfl

theorem bcompare_cons_cons (x : Nat) (xs : List Nat) (y : Nat) (ys : List Nat) :
    bcompare (x :: xs) (y :: ys) =
      if x < y then -1 else if x > y then 1 else bcompare xs ys := rfl

theorem bcompare_cons_neg_iff (x : Nat) (xs : List Nat) (y : Nat) (ys : List Nat) :
    bcompare (x :: xs) (y :: ys) = -1 ↔
      x < y ∨ (x = y ∧ bcompare xs ys = -1) := by
  rw [bcompare_cons_cons]
  by_cases hlt : x < y
  · simp [hlt]
  · by_cases hgt : x > y
    · have hne : x ≠ y := by omega
      simp [hlt, hgt, hne]
    · have heq : x = y := by omega
      subst y
      simp

theorem bcompare_cons_pos_iff (x : Nat) (xs : List Nat) (y : Nat) (ys : List Nat) :
    bcompare (x :: xs) (y :: ys) = 1 ↔
      y < x ∨ (x = y ∧ bcompare xs ys = 1) := by
  rw [bcompare_cons_cons]
  by_cases hlt : x < y
  · have hyx : ¬ y < x := by omega
    have hne : x ≠ y := by omega
    simp [hlt, hyx, hne]
  · by_cases hgt : x > y
    · simp [hlt, hgt]
    · have heq : x = y := by omega
      subst y
      simp

theorem bcompare_cons_zero_iff (x : Nat) (xs : List Nat) (y : Nat) (ys : List Nat) :
    bcompare (x :: xs) (y :: ys) = 0 ↔ x = y ∧ bcompare xs ys = 0 := by
  rw [bcompare_cons_cons]
  by_cases hlt : x < y
  · have hne : x ≠ y := by omega
    simp [hlt, hne]
  · by_cases hgt : x > y
    · have hne : x ≠ y := by omega
      simp [hlt, hgt, hne]
    · have heq : x = y := by omega
      subst y
      simp

theorem bcompare_self : ∀ (a : List Nat), bcompare a a = 0
  | [] => rfl
  | x :: xs => by
      rw [bcompare_cons_cons]
      simp [bcompare_self xs]

theorem bcompare_eq_zero_iff : ∀ (a b : List Nat), bcompare a b = 0 ↔ a = b
  | [], [] => by simp [bcompare]
  | [], _ :: _ => by simp [bcompare]
  | _ :: _, [] => by simp [bcompare]
  | x :: xs, y :: ys => by
      rw [bcompare_cons_zero_iff]
      constructor
      · rintro ⟨hxy, hrest⟩
        have hxs := (bcompare_eq_zero_iff xs ys).1 hrest
        simp [hxy, hxs]
      · intro h
        injection h with hxy hxs
        exact ⟨hxy, (bcompare_eq_zero_iff xs ys).2 hxs⟩

theorem bcompare_eq_zero_iff_beq (a b : List Nat) :
    bcompare a b = 0 ↔ beq a b = true := by
  rw [bcompare_eq_zero_iff, beq_true_iff]

theorem bcompare_antisymm : ∀ (a b : List Nat), bcompare a b = - bcompare b a
  | [], [] => rfl
  | [], _ :: _ => by simp [bcompare]
  | _ :: _, [] => by simp [bcompare]
  | x :: xs, y :: ys => by
      rw [bcompare_cons_cons, bcompare_cons_cons]
      by_cases hlt : x < y
      · have hyx : ¬ y < x := by omega
        simp [hlt, hyx]
      · by_cases hgt : x > y
        · simp [hlt, hgt]
        · have heq : x = y := by omega
          subst y
          simp only [Nat.lt_irrefl, ite_false]
          exact bcompare_antisymm xs ys

theorem bcompare_trichotomy : ∀ (a b : List Nat),
    bcompare a b = -1 ∨ bcompare a b = 0 ∨ bcompare a b = 1
  | [], [] => Or.inr (Or.inl rfl)
  | [], _ :: _ => Or.inl rfl
  | _ :: _, [] => Or.inr (Or.inr rfl)
  | x :: xs, y :: ys => by
      rw [bcompare_cons_cons]
      by_cases hlt : x < y
      · simp [hlt]
      · by_cases hgt : x > y
        · simp [hlt, hgt]
        · have heq : x = y := by omega
          subst y
          have ih := bcompare_trichotomy xs ys
          simpa using ih

theorem bcompare_trans_neg : ∀ (a b c : List Nat),
    bcompare a b = -1 → bcompare b c = -1 → bcompare a c = -1
  | [], [], _, h1, _ => by simp [bcompare] at h1
  | [], _ :: _, [], _, h2 => by simp [bcompare] at h2
  | [], _ :: _, _ :: _, _, _ => rfl
  | _ :: _, [], _, h1, _ => by simp [bcompare] at h1
  | _ :: _, _ :: _, [], _, h2 => by simp [bcompare] at h2
  | x :: xs, y :: ys, z :: zs, h1, h2 => by
      rw [bcompare_cons_neg_iff x xs y ys] at h1
      rw [bcompare_cons_neg_iff y ys z zs] at h2
      rcases h1 with hxy | ⟨hxyeq, hxs⟩
      · rcases h2 with hyz | ⟨hyzeq, hys⟩
        · exact (bcompare_cons_neg_iff x xs z zs).2 (Or.inl (by omega))
        · have hxz : x < z := by omega
          exact (bcompare_cons_neg_iff x xs z zs).2 (Or.inl hxz)
      · rcases h2 with hyz | ⟨hyzeq, hys⟩
        · have hxz : x < z := by omega
          exact (bcompare_cons_neg_iff x xs z zs).2 (Or.inl hxz)
        · have hxz : x = z := by omega
          have hxs' := bcompare_trans_neg xs ys zs hxs hys
          exact (bcompare_cons_neg_iff x xs z zs).2 (Or.inr ⟨hxz, hxs'⟩)

theorem bcompare_trans_lt (a b c : List Nat)
    (h1 : bcompare a b < 0) (h2 : bcompare b c < 0) : bcompare a c < 0 := by
  have e1 : bcompare a b = -1 := by
    rcases bcompare_trichotomy a b with h | h | h
    · exact h
    · omega
    · omega
  have e2 : bcompare b c = -1 := by
    rcases bcompare_trichotomy b c with h | h | h
    · exact h
    · omega
    · omega
  have h3 := bcompare_trans_neg a b c e1 e2
  omega

theorem bcompare_lt_iff_gt_swap (a b : List Nat) :
    bcompare a b < 0 ↔ 0 < bcompare b a := by
  rw [bcompare_antisymm a b]
  omega

theorem bcompare_lt_irrefl (a : List Nat) : ¬ bcompare a a < 0 := by
  rw [bcompare_self]
  omega

theorem bcompare_prefix_cancel : ∀ (p a b : List Nat),
    bcompare (p ++ a) (p ++ b) = bcompare a b
  | [], _, _ => rfl
  | x :: ps, a, b => by
      have hcons : bcompare (x :: (ps ++ a)) (x :: (ps ++ b)) =
          bcompare (ps ++ a) (ps ++ b) := by
        rw [bcompare_cons_cons]
        simp
      change bcompare (x :: (ps ++ a)) (x :: (ps ++ b)) = bcompare a b
      rw [hcons]
      exact bcompare_prefix_cancel ps a b

theorem bcompare_prefix_lt (p a b : List Nat) (h : bcompare a b < 0) :
    bcompare (p ++ a) (p ++ b) < 0 := by
  rw [bcompare_prefix_cancel]
  exact h

/-! ## Derived helpers: joining, containment, ASCII case folding -/

theorem bjoin_length : ∀ (sep : List Nat) (xs : List (List Nat)),
    (bjoin sep xs).length =
      (xs.map List.length).sum + (xs.length - 1) * sep.length
  | sep, [] => by simp [bjoin]
  | sep, [l] => by simp [bjoin]
  | sep, l :: m :: rest => by
      have hcons : bjoin sep (l :: m :: rest) =
          l ++ sep ++ bjoin sep (m :: rest) := rfl
      rw [hcons]
      simp only [List.length_append]
      have ih := bjoin_length sep (m :: rest)
      rw [ih]
      simp only [List.map_cons, List.sum_cons, List.length_cons]
      -- now a linear identity in the four lengths with one product
      have h1 : rest.length + 1 - 1 = rest.length := by omega
      have h2 : rest.length + 1 + 1 - 1 = rest.length + 1 := by omega
      rw [h1, h2]
      have h3 : (rest.length + 1) * sep.length =
          rest.length * sep.length + sep.length := Nat.succ_mul _ _
      rw [h3]
      omega

theorem bjoin_bytes_lt : ∀ (sep : List Nat) (xs : List (List Nat)),
    (∀ x ∈ sep, x < 256) → (∀ l ∈ xs, ∀ x ∈ l, x < 256) →
    ∀ x ∈ bjoin sep xs, x < 256
  | sep, [], _, _, x, hx => by simp [bjoin] at hx
  | sep, [l], _, hxs, x, hx => by
      have hxl : x ∈ l := by simpa [bjoin] using hx
      exact hxs l (by simp) x hxl
  | sep, l :: m :: rest, hsep, hxs, x, hx => by
      have hcons : bjoin sep (l :: m :: rest) =
          l ++ sep ++ bjoin sep (m :: rest) := rfl
      rw [hcons] at hx
      simp only [List.mem_append] at hx
      rcases hx with (hxl | hxsep) | hxrest
      · exact hxs l (by simp) x hxl
      · exact hsep x hxsep
      · exact bjoin_bytes_lt sep (m :: rest) hsep
          (fun l' hl' => hxs l' (by simp [hl'])) x hxrest

theorem containsSub_true_iff (data needle : List Nat) :
    (findSub data needle).isSome = true ↔
      ∃ pos, matchAt data needle pos = true := by
  constructor
  · intro h
    cases hf : findSub data needle with
    | none =>
        rw [hf] at h
        simp at h
    | some i =>
        exact ⟨i, findSub_some_match data needle i hf⟩
  · rintro ⟨pos, hp⟩
    rcases findSub_some_of_match data needle pos hp with ⟨i, hi⟩
    simp [hi]

def foldAscii (x : Nat) : Nat :=
  if 65 ≤ x ∧ x ≤ 90 then x + 32 else x

def upperAscii (x : Nat) : Nat :=
  if 97 ≤ x ∧ x ≤ 122 then x - 32 else x

def beqFold (a b : List Nat) : Bool :=
  beq (a.map foldAscii) (b.map foldAscii)

def toLowerBytes (l : List Nat) : List Nat := l.map foldAscii

def toUpperBytes (l : List Nat) : List Nat := l.map upperAscii

theorem beqFold_true_iff (a b : List Nat) :
    beqFold a b = true ↔ a.map foldAscii = b.map foldAscii := by
  simp [beqFold, beq_true_iff]

theorem toLower_length (l : List Nat) : (toLowerBytes l).length = l.length := by
  simp [toLowerBytes]

theorem toLower_idempotent (l : List Nat) :
    toLowerBytes (toLowerBytes l) = toLowerBytes l := by
  have hidem : ∀ x, foldAscii (foldAscii x) = foldAscii x := by
    intro x
    unfold foldAscii
    by_cases h : 65 ≤ x ∧ x ≤ 90
    · simp [h]
      omega
    · simp [h]
  induction l with
  | nil => rfl
  | cons x xs ih =>
      calc
        toLowerBytes (toLowerBytes (x :: xs))
            = toLowerBytes (foldAscii x :: toLowerBytes xs) := rfl
        _ = foldAscii (foldAscii x) :: toLowerBytes (toLowerBytes xs) := rfl
        _ = foldAscii x :: toLowerBytes xs := by rw [hidem x, ih]
        _ = toLowerBytes (x :: xs) := rfl

theorem toLower_toUpper (l : List Nat) :
    toLowerBytes (toUpperBytes l) = toLowerBytes l := by
  have hstep : ∀ x, foldAscii (upperAscii x) = foldAscii x := by
    intro x
    unfold foldAscii upperAscii
    by_cases h1 : 97 ≤ x ∧ x ≤ 122
    · have h1' : 65 ≤ x - 32 ∧ x - 32 ≤ 90 := by omega
      have h1'' : ¬ (65 ≤ x ∧ x ≤ 90) := by omega
      simp [h1, h1', h1'']
      omega
    · by_cases h0 : 65 ≤ x ∧ x ≤ 90
      · simp [h1, h0]
      · simp [h1, h0]
  induction l with
  | nil => rfl
  | cons x xs ih =>
      calc
        toLowerBytes (toUpperBytes (x :: xs))
            = toLowerBytes (upperAscii x :: toUpperBytes xs) := rfl
        _ = foldAscii (upperAscii x) :: toLowerBytes (toUpperBytes xs) := rfl
        _ = foldAscii x :: toLowerBytes xs := by rw [hstep x, ih]
        _ = toLowerBytes (x :: xs) := rfl

theorem toUpper_toLower (l : List Nat) :
    toUpperBytes (toLowerBytes l) = toUpperBytes l := by
  have hstep : ∀ x, upperAscii (foldAscii x) = upperAscii x := by
    intro x
    unfold foldAscii upperAscii
    by_cases h1 : 65 ≤ x ∧ x ≤ 90
    · have h1' : 97 ≤ x + 32 ∧ x + 32 ≤ 122 := by omega
      have h1'' : ¬ (97 ≤ x ∧ x ≤ 122) := by omega
      simp [h1, h1', h1'']
    · by_cases h0 : 97 ≤ x ∧ x ≤ 122
      · simp [h1, h0]
      · simp [h1, h0]
  induction l with
  | nil => rfl
  | cons x xs ih =>
      calc
        toUpperBytes (toLowerBytes (x :: xs))
            = toUpperBytes (foldAscii x :: toLowerBytes xs) := rfl
        _ = upperAscii (foldAscii x) :: toUpperBytes (toLowerBytes xs) := rfl
        _ = upperAscii x :: toUpperBytes xs := by rw [hstep x, ih]
        _ = toUpperBytes (x :: xs) := rfl

/-! ## Derived helpers: trimming and pre/suffix decomposition -/

def trimLeft (p : Nat → Bool) : List Nat → List Nat
  | [] => []
  | x :: xs => if p x then trimLeft p xs else x :: xs

def trimRight (p : Nat → Bool) (l : List Nat) : List Nat :=
  (trimLeft p l.reverse).reverse

def isSpaceByte (x : Nat) : Bool :=
  x == 32 || x == 9 || x == 10 || x == 11 || x == 12 || x == 13

def trimSpace (l : List Nat) : List Nat :=
  trimRight isSpaceByte (trimLeft isSpaceByte l)

theorem trimLeft_length_le (p : Nat → Bool) : ∀ (l : List Nat),
    (trimLeft p l).length ≤ l.length
  | [] => by simp [trimLeft]
  | x :: xs => by
      by_cases h : p x = true
      · have h1 : trimLeft p (x :: xs) = trimLeft p xs := by simp [trimLeft, h]
        rw [h1]
        have ih := trimLeft_length_le p xs
        simp
        omega
      · have hf : p x = false := by cases hb : p x <;> simp_all
        have h1 : trimLeft p (x :: xs) = x :: xs := by simp [trimLeft, hf]
        rw [h1]
        simp

theorem trimLeft_subset (p : Nat → Bool) : ∀ (l : List Nat) (x : Nat),
    x ∈ trimLeft p l → x ∈ l
  | [], _, hx => by simp [trimLeft] at hx
  | x :: xs, y, hy => by
      by_cases h : p x = true
      · have h1 : trimLeft p (x :: xs) = trimLeft p xs := by simp [trimLeft, h]
        rw [h1] at hy
        exact List.mem_cons_of_mem x (trimLeft_subset p xs y hy)
      · have hf : p x = false := by cases hb : p x <;> simp_all
        have h1 : trimLeft p (x :: xs) = x :: xs := by simp [trimLeft, hf]
        rwa [h1] at hy

theorem trimLeft_idempotent (p : Nat → Bool) : ∀ (l : List Nat),
    trimLeft p (trimLeft p l) = trimLeft p l
  | [] => rfl
  | x :: xs => by
      by_cases h : p x = true
      · have h1 : trimLeft p (x :: xs) = trimLeft p xs := by simp [trimLeft, h]
        rw [h1]
        exact trimLeft_idempotent p xs
      · have hf : p x = false := by cases hb : p x <;> simp_all
        have h1 : trimLeft p (x :: xs) = x :: xs := by simp [trimLeft, hf]
        rw [h1]
        simp [trimLeft, hf]

theorem trimRight_length_le (p : Nat → Bool) (l : List Nat) :
    (trimRight p l).length ≤ l.length := by
  have h := trimLeft_length_le p l.reverse
  simpa [trimRight, List.length_reverse] using h

theorem trimSpace_length_le (l : List Nat) :
    (trimSpace l).length ≤ l.length := by
  unfold trimSpace
  have h1 := trimRight_length_le isSpaceByte (trimLeft isSpaceByte l)
  have h2 := trimLeft_length_le isSpaceByte l
  omega

def endsWith (data suffix : List Nat) : Bool :=
  startsWith data.reverse suffix.reverse

theorem endsWith_true_iff (data suffix : List Nat) :
    endsWith data suffix = true ↔ ∃ pre, data = pre ++ suffix := by
  unfold endsWith
  rw [startsWith_true_iff]
  constructor
  · rintro ⟨rest, hrest⟩
    refine ⟨rest.reverse, ?_⟩
    have h := congrArg List.reverse hrest
    simpa using h
  · rintro ⟨pre, rfl⟩
    refine ⟨pre.reverse, ?_⟩
    simp [List.reverse_append]

def cutPrefix (data pre : List Nat) : Option (List Nat) :=
  if startsWith data pre then some (data.drop pre.length) else none

theorem cutPrefix_some_iff (data pre rest : List Nat) :
    cutPrefix data pre = some rest ↔
      startsWith data pre = true ∧ rest = data.drop pre.length := by
  unfold cutPrefix
  by_cases h : startsWith data pre = true
  · simp only [h, ↓reduceIte, Option.some.injEq, true_and]
    constructor <;> intro e <;> exact e.symm
  · have hf : startsWith data pre = false := by cases hb : startsWith data pre <;> simp_all
    simp [hf]

theorem cutPrefix_some_decomp (data pre rest : List Nat)
    (h : cutPrefix data pre = some rest) :
    data = pre ++ rest := by
  have hdrop : ∀ (p r : List Nat), (p ++ r).drop p.length = r := by
    intro p r
    induction p with
    | nil => rfl
    | cons a as ih => simp
  rcases (cutPrefix_some_iff data pre rest).1 h with ⟨hsw, hrest⟩
  rcases (startsWith_true_iff data pre).1 hsw with ⟨tail, htail⟩
  have htail' : data.drop pre.length = tail := by
    rw [htail]
    exact hdrop pre tail
  rw [hrest, htail', htail]

theorem cutPrefix_length (data pre rest : List Nat)
    (h : cutPrefix data pre = some rest) : rest.length ≤ data.length := by
  rcases (cutPrefix_some_iff data pre rest).1 h with ⟨_, hrest⟩
  rw [hrest, List.length_drop]
  exact Nat.sub_le _ _

/-! ## Derived helpers: `bytes_count` -/

/-- Greedy non-overlapping count loop, with structurally decreasing fuel. -/
def countGo (needle : List Nat) : Nat → List Nat → Nat
  | 0, _ => 0
  | fuel + 1, data =>
      match findSub data needle with
      | none => 0
      | some i => 1 + countGo needle fuel (data.drop (i + needle.length))

/-- `bytes_count(data, needle)`: empty needle counts `length + 1`, otherwise
    greedy non-overlapping occurrences from left to right. -/
def countSub (needle data : List Nat) : Nat :=
  match needle with
  | [] => data.length + 1
  | _ :: _ => countGo needle data.length data

theorem countSub_empty_needle (data : List Nat) :
    countSub [] data = data.length + 1 := rfl

theorem countSub_zero_iff (needle data : List Nat) :
    countSub needle data = 0 ↔ findSub data needle = none := by
  cases needle with
  | nil =>
      simp [countSub, findSub_empty]
  | cons y ys =>
      have aux : ∀ (fuel : Nat) (data : List Nat),
          data.length ≤ fuel →
          (countGo (y :: ys) fuel data = 0 ↔ findSub data (y :: ys) = none) := by
        intro fuel
        induction fuel with
        | zero =>
            intro data hle
            have hnil : data = [] := by
              cases data with
              | nil => rfl
              | cons a as => simp at hle
            subst hnil
            simp [countGo, findSub]
        | succ f _ih =>
            intro data _
            have hstep : countGo (y :: ys) (f + 1) data =
                (match findSub data (y :: ys) with
                 | none => 0
                 | some i =>
                     1 + countGo (y :: ys) f (data.drop (i + (y :: ys).length))) := rfl
            rw [hstep]
            cases hf : findSub data (y :: ys) with
            | none => simp
            | some i =>
                change 1 + countGo (y :: ys) f
                    (data.drop (i + (y :: ys).length)) = 0 ↔ some i = none
                constructor
                · intro h0
                  omega
                · intro hnone
                  simp at hnone
      simpa [countSub] using aux data.length data (Nat.le_refl _)

theorem countSub_pos_iff (needle data : List Nat) :
    0 < countSub needle data ↔ ∃ pos, matchAt data needle pos = true := by
  constructor
  · intro hpos
    have hne : countSub needle data ≠ 0 := by omega
    have hf : findSub data needle ≠ none := by
      intro hnone
      exact hne ((countSub_zero_iff needle data).2 hnone)
    cases hfs : findSub data needle with
    | none => exact absurd hfs hf
    | some i => exact ⟨i, findSub_some_match data needle i hfs⟩
  · rintro ⟨pos, hp⟩
    rcases findSub_some_of_match data needle pos hp with ⟨i, hi⟩
    have hnotnone : findSub data needle ≠ none := by
      rw [hi]
      simp
    have hne : countSub needle data ≠ 0 := by
      intro h0
      exact hnotnone ((countSub_zero_iff needle data).1 h0)
    omega

theorem countSub_mul_le (needle data : List Nat) :
    countSub needle data * needle.length ≤ data.length := by
  cases needle with
  | nil => simp [countSub]
  | cons y ys =>
      have aux : ∀ (fuel : Nat) (data : List Nat),
          data.length ≤ fuel →
          countGo (y :: ys) fuel data * (y :: ys).length ≤ data.length := by
        intro fuel
        induction fuel with
        | zero =>
            intro data hle
            have hnil : data = [] := by
              cases data with
              | nil => rfl
              | cons a as => simp at hle
            subst hnil
            simp [countGo]
        | succ f ih =>
            intro data hle
            have hstep : countGo (y :: ys) (f + 1) data =
                (match findSub data (y :: ys) with
                 | none => 0
                 | some i =>
                     1 + countGo (y :: ys) f (data.drop (i + (y :: ys).length))) := rfl
            rw [hstep]
            cases hf : findSub data (y :: ys) with
            | none => simp
            | some i =>
                change (1 + countGo (y :: ys) f
                    (data.drop (i + (y :: ys).length))) * (y :: ys).length ≤
                  data.length
                rcases findSub_sound data (y :: ys) i hf with ⟨hile, tail, hdrop⟩
                have hdrop_len : (data.drop i).length =
                    (y :: ys).length + tail.length := by
                  rw [hdrop, List.length_append]
                have hlen_drop : (data.drop i).length = data.length - i := List.length_drop
                have hbound : i + (y :: ys).length ≤ data.length := by omega
                have hLpos : 0 < (y :: ys).length := by simp
                have hrestlen : (data.drop (i + (y :: ys).length)).length ≤ f := by
                  rw [List.length_drop]
                  omega
                have hih := ih (data.drop (i + (y :: ys).length)) hrestlen
                rw [Nat.add_mul, Nat.one_mul]
                have hrest_len : (data.drop (i + (y :: ys).length)).length =
                    data.length - (i + (y :: ys).length) := List.length_drop
                omega
      simpa [countSub] using aux data.length data (Nat.le_refl _)

end XDesign.Stdlib.BytesMore
