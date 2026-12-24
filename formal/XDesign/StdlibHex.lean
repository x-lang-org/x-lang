/-
  XDesign.Stdlib.Hex
  ------------------
  Lean model and proofs for X's `hex` module (`stdlib/core/encoding/hex.x`).

  Contracts
  * `hex_decode (hex_encode bs) = ok bs` for any byte list
    (`decode_encodeAux`).
  * `hex_encode` produces exactly `2 * bs.length` characters
    (`encodeAux_length`).
  * `hex_decode` rejects odd-length input (`decode_rejects_odd`) and
    non-hex characters (`decode_rejects_invalid`, `decodeAux_some_valid`).
  * `digitValue_digitCode`: each 4-bit nibble round-trips through the digit
    alphabet; `digitValue_lt_16` bounds accepted digits.
-/
namespace XDesign.Stdlib.Hex

def ByteList (bs : List Nat) : Prop := ∀ b ∈ bs, b < 256

/-- `hex_digit_code` (`hex.x:8`). -/
def digitCode (v : Nat) (upper : Bool) : Nat :=
  if v < 10 then 48 + v
  else if upper then 65 + v - 10
  else 97 + v - 10

/-- `hex_digit_value` (`hex.x:18`), with `-1` (invalid) as `none`. -/
def digitValue (code : Nat) : Option Nat :=
  if 48 ≤ code ∧ code ≤ 57 then some (code - 48)
  else if 65 ≤ code ∧ code ≤ 70 then some (code - 65 + 10)
  else if 97 ≤ code ∧ code ≤ 102 then some (code - 97 + 10)
  else none

theorem digitValue_digitCode (v : Nat) (u : Bool) (hv : v < 16) :
    digitValue (digitCode v u) = some v := by
  unfold digitCode digitValue
  by_cases h1 : v < 10
  · have hc : 48 ≤ 48 + v ∧ 48 + v ≤ 57 := by omega
    simp [h1, hc]
  · have hge : 10 ≤ v := by omega
    cases u
    · have hrew : 97 + v - 10 = 87 + v := by omega
      have hc0 : ¬ (48 ≤ 87 + v ∧ 87 + v ≤ 57) := by omega
      have hc1 : ¬ (65 ≤ 87 + v ∧ 87 + v ≤ 70) := by omega
      have hc2 : 97 ≤ 87 + v ∧ 87 + v ≤ 102 := by omega
      rw [hrew]
      simp [h1, hc0, hc1, hc2]
      omega
    · have hrew : 65 + v - 10 = 55 + v := by omega
      have hc0 : ¬ (48 ≤ 55 + v ∧ 55 + v ≤ 57) := by omega
      have hc1 : 65 ≤ 55 + v ∧ 55 + v ≤ 70 := by omega
      rw [hrew]
      simp [h1, hc0, hc1]
      omega

/-- Pair of hex character codes for one byte. -/
def byteDigits (b : Nat) (u : Bool) : List Nat :=
  [digitCode (b / 16) u, digitCode (b % 16) u]

/-- `hex_encode` (`hex.x:32`). -/
def encodeAux (bs : List Nat) (u : Bool) : List Nat :=
  bs.flatMap (byteDigits · u)

/-- `hex_decode` loop (`hex.x:54`), processing high/low digit pairs. -/
def decodeAux : List Nat → Option (List Nat)
  | [] => some []
  | [_] => none
  | a :: b :: rest =>
      match digitValue a, digitValue b, decodeAux rest with
      | some hi, some lo, some out => some ((hi * 16 + lo) :: out)
      | _, _, _ => none

/-- `hex_decode` (`hex.x:45`). -/
def decode (cs : List Nat) : Option (List Nat) :=
  if cs.length % 2 != 0 then none else decodeAux cs

theorem byteDigits_length (b : Nat) (u : Bool) : (byteDigits b u).length = 2 := rfl

theorem encodeAux_nil (u : Bool) : encodeAux [] u = [] := rfl

theorem encodeAux_cons (b : Nat) (bs : List Nat) (u : Bool) :
    encodeAux (b :: bs) u = byteDigits b u ++ encodeAux bs u := by
  simp [encodeAux]

theorem encodeAux_length (bs : List Nat) (u : Bool) :
    (encodeAux bs u).length = 2 * bs.length := by
  induction bs with
  | nil => simp [encodeAux]
  | cons b rest ih =>
    rw [encodeAux_cons, List.length_append, byteDigits_length, ih, List.length_cons]
    omega

theorem digitValue_lt_16 (code : Nat) (v : Nat)
    (h : digitValue code = some v) : v < 16 := by
  unfold digitValue at h
  split at h
  · simp only [Option.some.injEq] at h; subst h; omega
  · split at h
    · simp only [Option.some.injEq] at h; subst h; omega
    · split at h
      · simp only [Option.some.injEq] at h; subst h; omega
      · simp at h

theorem decodeAux_cons (a b : Nat) (rest : List Nat) :
    decodeAux (a :: b :: rest) =
      (match digitValue a, digitValue b, decodeAux rest with
       | some hi, some lo, some out => some ((hi * 16 + lo) :: out)
       | _, _, _ => none) := rfl

theorem decodeAux_encodeAux (bs : List Nat) (u : Bool) (hb : ByteList bs) :
    decodeAux (encodeAux bs u) = some bs := by
  induction bs with
  | nil => rfl
  | cons b tl ih =>
    have hbb : b < 256 := hb b (by simp)
    have hbt : ByteList tl := by
      intro x hx; apply hb x; simp [hx]
    rw [encodeAux_cons]
    have hcons : byteDigits b u ++ encodeAux tl u =
        digitCode (b / 16) u :: digitCode (b % 16) u :: encodeAux tl u := by
      rfl
    rw [hcons, decodeAux_cons]
    have hhi : b / 16 < 16 := by omega
    have hlo : b % 16 < 16 := Nat.mod_lt b (by decide : 0 < 16)
    rw [digitValue_digitCode _ u hhi, digitValue_digitCode _ u hlo, ih hbt]
    have hsum : (b / 16) * 16 + b % 16 = b := by
      have := Nat.div_add_mod b 16; omega
    simp only [Option.bind, Option.map, hsum]

theorem decode_encodeAux (bs : List Nat) (u : Bool) (hb : ByteList bs) :
    decode (encodeAux bs u) = some bs := by
  unfold decode
  have hlen : (encodeAux bs u).length % 2 = 0 := by
    rw [encodeAux_length]; omega
  have hcond : ((encodeAux bs u).length % 2 != 0) = false := by
    simp [hlen]
  simp only [hcond, Bool.false_eq_true, ite_false]
  exact decodeAux_encodeAux bs u hb

theorem decode_rejects_odd (cs : List Nat) (h : cs.length % 2 ≠ 0) :
    decode cs = none := by
  unfold decode
  have hmod : cs.length % 2 < 2 := Nat.mod_lt _ (by decide : 0 < 2)
  have h1 : cs.length % 2 = 1 := by omega
  have hc : (cs.length % 2 != 0) = true := by simp [h1]
  simp [hc]

theorem decode_rejects_invalid (a b : Nat) (rest : List Nat)
    (ha : digitValue a = none) (hpar : rest.length % 2 = 0) :
    decode (a :: b :: rest) = none := by
  unfold decode
  have hlen : (a :: b :: rest).length = 2 + rest.length := by
    simp only [List.length_cons]
    omega
  have hcond : ((a :: b :: rest).length % 2 != 0) = false := by
    rw [hlen]
    have hmod : (2 + rest.length) % 2 = 0 := by omega
    simp [hmod]
  simp only [hcond, Bool.false_eq_true, ite_false, decodeAux_cons]
  simp [ha]

theorem decodeAux_some_valid (cs : List Nat) (out : List Nat)
    (h : decodeAux cs = some out) : ∀ c ∈ cs, ∃ v, digitValue c = some v := by
  have H : ∀ n, (∀ (cs : List Nat) (out : List Nat), cs.length = n →
      decodeAux cs = some out → ∀ c ∈ cs, ∃ v, digitValue c = some v) := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro cs out hlen h c hc
      cases cs with
      | nil => simp at hc
      | cons a tl =>
        cases tl with
        | nil => simp [decodeAux] at h
        | cons b rest =>
          rw [decodeAux_cons] at h
          have hrestlen : rest.length < n := by
            simp only [List.length_cons] at hlen
            omega
          cases hv1 : digitValue a with
          | none => simp [hv1] at h
          | some hi =>
            cases hv2 : digitValue b with
            | none => simp [hv1, hv2] at h
            | some lo =>
              cases hv3 : decodeAux rest with
              | none => simp [hv1, hv2, hv3] at h
              | some out' =>
                simp only [hv1, hv2, hv3, Option.some.injEq] at h
                subst h
                simp only [List.mem_cons] at hc
                rcases hc with rfl | rfl | hmem
                · exact ⟨hi, hv1⟩
                · exact ⟨lo, hv2⟩
                · exact ih rest.length hrestlen rest out' rfl hv3 c hmem
  exact H cs.length cs out rfl h

theorem decode_some_valid (cs : List Nat) (out : List Nat)
    (h : decode cs = some out) : ∀ c ∈ cs, ∃ v, digitValue c = some v := by
  unfold decode at h
  by_cases hodd : (cs.length % 2 != 0) = true
  · simp [hodd] at h
  · have hcond : (cs.length % 2 != 0) = false := by
      cases hv : (cs.length % 2 != 0) <;> simp_all
    simp only [hodd, Bool.false_eq_true, ite_false] at h
    exact decodeAux_some_valid cs out h

end XDesign.Stdlib.Hex
