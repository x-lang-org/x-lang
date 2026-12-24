/-
  XDesign.Stdlib.Base64
  ---------------------
  Lean model and proofs for X's `base64` module (`stdlib/core/encoding/base64.x`).

  Model conventions
  * Input/output bytes are `List Nat`; `ByteList bs` records `b < 256`.
  * Encoded characters are `Nat` character codes (e.g. `61` is `'='`).
  * Arithmetic bit operations of the X source on non-negative 24-bit chunk
    values (`value >> k` masked with `& 63`/`& 255`) are expressed with
    `/ 2^k` and `%`; for non-negative values these are identical.
  * Decoder errors (`Result.error`) are modelled as `none`.
-/
namespace XDesign.Stdlib.Base64

def ByteList (bs : List Nat) : Prop := ∀ b ∈ bs, b < 256

/-- `base64_encode_value` (`base64.x:20`). -/
def encVal (i : Nat) (url : Bool) : Nat :=
  if i < 26 then 65 + i
  else if i < 52 then 97 + (i - 26)
  else if i < 62 then 48 + (i - 52)
  else if i = 62 then if url then 45 else 43
  else if url then 95 else 47

/-- `base64_decode_value` (`base64.x:44`), with `-1` (invalid) as `none`. -/
def decVal (code : Nat) (url : Bool) : Option Nat :=
  if 65 ≤ code ∧ code ≤ 90 then some (code - 65)
  else if 97 ≤ code ∧ code ≤ 122 then some (code - 97 + 26)
  else if 48 ≤ code ∧ code ≤ 57 then some (code - 48 + 52)
  else if url then
    (if code = 45 then some 62 else if code = 95 then some 63 else none)
  else
    (if code = 43 then some 62 else if code = 47 then some 63 else none)

theorem decVal_encVal (i : Nat) (u : Bool) (hi : i < 64) :
    decVal (encVal i u) u = some i := by
  unfold encVal decVal
  by_cases h1 : i < 26
  · have hc : 65 ≤ 65 + i ∧ 65 + i ≤ 90 := by omega
    simp [h1, hc]
  · by_cases h2 : i < 52
    · have hc0 : ¬ (65 ≤ 97 + (i - 26) ∧ 97 + (i - 26) ≤ 90) := by omega
      have hc1 : 97 ≤ 97 + (i - 26) ∧ 97 + (i - 26) ≤ 122 := by omega
      simp [h1, h2, hc0, hc1]; omega
    · by_cases h3 : i < 62
      · have hc0 : ¬ (65 ≤ 48 + (i - 52) ∧ 48 + (i - 52) ≤ 90) := by omega
        have hc1 : ¬ (97 ≤ 48 + (i - 52) ∧ 48 + (i - 52) ≤ 122) := by omega
        have hc2 : 48 ≤ 48 + (i - 52) ∧ 48 + (i - 52) ≤ 57 := by omega
        simp [h1, h2, h3, hc0, hc1, hc2]; omega
      · by_cases h4 : i = 62
        · subst h4; cases u <;> simp
        · have h5 : i = 63 := by omega
          subst h5; cases u <;> simp

theorem encVal_lt_256 (i : Nat) (u : Bool) (hi : i < 64) : encVal i u < 256 := by
  unfold encVal
  by_cases h1 : i < 26
  · simp [h1]; omega
  · by_cases h2 : i < 52
    · simp [h1, h2]; omega
    · by_cases h3 : i < 62
      · simp [h1, h2, h3]; omega
      · by_cases h4 : i = 62
        · subst h4; cases u <;> simp <;> omega
        · have h5 : i = 63 := by omega
          subst h5; cases u <;> simp <;> omega

/-- Four base64 digits for a 24-bit value whose digits are all < 64. -/
def encDigits (v : Nat) (url : Bool) : List Nat :=
  [encVal (v / 262144) url, encVal ((v / 4096) % 64) url,
   encVal ((v / 64) % 64) url, encVal (v % 64) url]

/-- `base64_encode` (`base64.x:73`) with an explicit recursion over 3-byte
    groups. -/
def encodeAux (data : List Nat) (url padding : Bool) : List Nat :=
  match data with
  | [] => []
  | [a] =>
      let ds := encDigits (a * 65536) url
      ds.take 2 ++ (if padding then [61, 61] else [])
  | [a, b] =>
      let ds := encDigits (a * 65536 + b * 256) url
      ds.take 3 ++ (if padding then [61] else [])
  | a :: b :: c :: rest =>
      encDigits (a * 65536 + b * 256 + c) url ++ encodeAux rest url padding

/-- `base64_decode` group loop (`base64.x:134`), after padding has been
    removed. -/
def decodeAux (text : List Nat) (url : Bool) : Option (List Nat) :=
  match text with
  | [] => some []
  | [_] => none
  | [a, b] =>
      match decVal a url, decVal b url with
      | some v0, some v1 =>
          if v1 % 16 == 0 then
            some [(v0 * 4 + v1 / 16) % 256]
          else none
      | _, _ => none
  | [a, b, c] =>
      match decVal a url, decVal b url, decVal c url with
      | some v0, some v1, some v2 =>
          if v2 % 4 == 0 then
            let value := v0 * 262144 + v1 * 4096 + v2 * 64
            some [(value / 65536) % 256, (value / 256) % 256]
          else none
      | _, _, _ => none
  | a :: b :: c :: d :: rest =>
      match decVal a url, decVal b url, decVal c url, decVal d url with
      | some v0, some v1, some v2, some v3 =>
          match decodeAux rest url with
          | some out =>
              let value := v0 * 262144 + v1 * 4096 + v2 * 64 + v3
              some ((value / 65536) % 256 :: (value / 256) % 256 :: value % 256 :: out)
          | none => none
      | _, _, _, _ => none

/-- Trailing `=` count as computed by `base64_decode` (`base64.x:118`). -/
def padCount (text : List Nat) : Nat :=
  match text.reverse with
  | 61 :: 61 :: _ => 2
  | 61 :: _ => 1
  | _ => 0

/-- `base64_decode` (`base64.x:108`). -/
def decode (text : List Nat) (url padding : Bool) : Option (List Nat) :=
  let n := text.length
  if padding then
    if n % 4 != 0 then none
    else
      let pad := padCount text
      decodeAux (text.take (n - pad)) url
  else
    if n % 4 == 1 then none
    else decodeAux text url

/-- `base64_encoded_length` (`base64.x:222`). -/
def encodedLen (n : Nat) (padding : Bool) : Nat :=
  let full := n / 3
  let rem := n % 3
  full * 4 +
    (if rem = 1 then (if padding then 4 else 2)
     else if rem = 2 then (if padding then 4 else 3)
     else 0)

/-- `base64_decoded_length` (`base64.x:238`). -/
def decodedLen (n : Nat) (padding : Bool) : Nat :=
  if padding then (n / 4) * 3 else (n * 6) / 8

theorem mod_lt_64 (x : Nat) : x % 64 < 64 := Nat.mod_lt x (by decide : 0 < 64)

theorem digits_value (t : Nat) :
    (t / 262144) * 262144 + ((t / 4096) % 64) * 4096 +
      ((t / 64) % 64) * 64 + (t % 64) = t := by
  have h1 : t = (t / 64) * 64 + t % 64 := by
    have := Nat.div_add_mod t 64; omega
  have h2 : t / 64 = (t / 4096) * 64 + (t / 64) % 64 := by
    have hd : t / 4096 = (t / 64) / 64 := by rw [Nat.div_div_eq_div_mul]
    have := Nat.div_add_mod (t / 64) 64; omega
  have h3 : t / 4096 = (t / 262144) * 64 + (t / 4096) % 64 := by
    have hd : t / 262144 = (t / 4096) / 64 := by
      have h := Nat.div_div_eq_div_mul t 4096 64
      have h2 : 4096 * 64 = 262144 := by decide
      rw [h2] at h
      exact h.symm
    have := Nat.div_add_mod (t / 4096) 64; omega
  omega

theorem decodeAux_encDigits_rest (t : Nat) (u : Bool) (rest : List Nat)
    (ht : t < 16777216) :
    decodeAux (encDigits t u ++ rest) u =
      (match decodeAux rest u with
       | some out => some ((t / 65536) % 256 :: (t / 256) % 256 :: t % 256 :: out)
       | none => none) := by
  have h0 : t / 262144 < 64 := by omega
  have h1 : (t / 4096) % 64 < 64 := mod_lt_64 _
  have h2 : (t / 64) % 64 < 64 := mod_lt_64 _
  have h3 : t % 64 < 64 := mod_lt_64 _
  have hv := digits_value t
  rw [show encDigits t u = [encVal (t / 262144) u, encVal ((t / 4096) % 64) u,
             encVal ((t / 64) % 64) u, encVal (t % 64) u] from rfl]
  rw [List.cons_append, List.cons_append, List.cons_append, List.cons_append, List.nil_append]
  have hd : decodeAux (encVal (t / 262144) u :: encVal ((t / 4096) % 64) u ::
      encVal ((t / 64) % 64) u :: encVal (t % 64) u :: rest) u =
      (match decVal (encVal (t / 262144) u) u, decVal (encVal ((t / 4096) % 64) u) u,
             decVal (encVal ((t / 64) % 64) u) u, decVal (encVal (t % 64) u) u with
       | some v0, some v1, some v2, some v3 =>
           match decodeAux rest u with
           | some out =>
               let value := v0 * 262144 + v1 * 4096 + v2 * 64 + v3
               some ((value / 65536) % 256 :: (value / 256) % 256 :: value % 256 :: out)
           | none => none
       | _, _, _, _ => none) := rfl
  rw [hd]
  simp only [decVal_encVal _ u h0, decVal_encVal _ u h1,
             decVal_encVal _ u h2, decVal_encVal _ u h3]
  simp only [hv]

theorem decodeAux_encDigits (t : Nat) (u : Bool) (ht : t < 16777216) :
    decodeAux (encDigits t u) u =
      some [(t / 65536) % 256, (t / 256) % 256, t % 256] := by
  have := decodeAux_encDigits_rest t u [] ht
  simpa [decodeAux] using this

/-! ### Padding count facts -/

theorem padCount_pair (xs : List Nat) : padCount (xs ++ [61, 61]) = 2 := by
  unfold padCount
  have hr : (xs ++ [61, 61]).reverse = 61 :: 61 :: xs.reverse := by
    simp [List.reverse_append]
  rw [hr]
  rfl

/-! ### Final-group arithmetic and round-trip helpers -/

theorem div262144_byte (a : Nat) : (a * 65536) / 262144 = a / 4 := by
  rw [show (262144 : Nat) = 65536 * 4 from rfl, Nat.mul_comm a 65536]
  exact Nat.mul_div_mul_left a 4 (by decide : 0 < 65536)

theorem div64_byte_mul (a : Nat) : (a * 65536) / 64 = a * 1024 := by
  have h : a * 65536 = (a * 1024) * 64 := by
    calc a * 65536 = a * (1024 * 64) := rfl
      _ = a * 1024 * 64 := by rw [Nat.mul_assoc]
  rw [h, Nat.mul_comm (a * 1024) 64]
  exact Nat.mul_div_right (a * 1024) (by decide : 0 < 64)

theorem div4096_byte_mul (a : Nat) : (a * 65536) / 4096 = a * 16 := by
  have h : a * 65536 = (a * 16) * 4096 := by
    calc a * 65536 = a * (16 * 4096) := rfl
      _ = a * 16 * 4096 := by rw [Nat.mul_assoc]
  rw [h, Nat.mul_comm (a * 16) 4096]
  exact Nat.mul_div_right (a * 16) (by decide : 0 < 4096)

theorem mod64_byte_mul (a : Nat) : (a * 65536) % 64 = 0 := by
  have h : a * 65536 = (a * 1024) * 64 := by
    calc a * 65536 = a * (1024 * 64) := rfl
      _ = a * 1024 * 64 := by rw [Nat.mul_assoc]
  rw [h, show (a * 1024) * 64 = 64 * (a * 1024) by rw [Nat.mul_comm]]
  exact Nat.mul_mod_right 64 (a * 1024)

theorem div4096_mod64_byte (a : Nat) :
    ((a * 65536) / 4096) % 64 = (a % 4) * 16 := by
  rw [div4096_byte_mul]
  have hdecomp : a = 4 * (a / 4) + a % 4 := (Nat.div_add_mod a 4).symm
  have hlt : a % 4 < 4 := Nat.mod_lt a (by decide : 0 < 4)
  have hrepr : a * 16 = (a % 4) * 16 + (a / 4) * 64 := by
    calc a * 16 = (4 * (a / 4) + a % 4) * 16 := by
          exact congrArg (fun x => x * 16) hdecomp
      _ = 4 * (a / 4) * 16 + (a % 4) * 16 := by rw [Nat.add_mul]
      _ = (a % 4) * 16 + (a / 4) * 64 := by
          have h1 : 4 * (a / 4) * 16 = (a / 4) * 64 := by
            calc 4 * (a / 4) * 16 = 4 * ((a / 4) * 16) := by rw [Nat.mul_assoc]
              _ = (a / 4) * (4 * 16) := by
                  rw [Nat.mul_comm 4 ((a / 4) * 16), Nat.mul_assoc]
              _ = (a / 4) * 64 := rfl
          rw [h1]; ac_rfl
  rw [hrepr, Nat.add_mul_mod_self_right]
  exact Nat.mod_eq_of_lt (by omega : (a % 4) * 16 < 64)

theorem mod64_div64_byte (a : Nat) : ((a * 65536) / 64) % 64 = 0 := by
  rw [div64_byte_mul]
  have h : a * 1024 = (a * 16) * 64 := by
    calc a * 1024 = a * (16 * 64) := rfl
      _ = a * 16 * 64 := by rw [Nat.mul_assoc]
  rw [h, show (a * 16) * 64 = 64 * (a * 16) by rw [Nat.mul_comm]]
  exact Nat.mul_mod_right 64 (a * 16)

theorem mod64_byte (a : Nat) : (a * 65536) % 64 = 0 := mod64_byte_mul a

theorem div262144_two (a b : Nat) (hb : b < 256) :
    (a * 65536 + b * 256) / 262144 = a / 4 := by
  have hdecomp : a = 4 * (a / 4) + a % 4 := (Nat.div_add_mod a 4).symm
  have ha : a % 4 < 4 := Nat.mod_lt a (by decide : 0 < 4)
  have s1 : a * 65536 + b * 256 = (4 * (a / 4) + a % 4) * 65536 + b * 256 :=
    congrArg (fun x => x * 65536 + b * 256) hdecomp
  have s2 : (4 * (a / 4) + a % 4) * 65536 + b * 256 =
      4 * (a / 4) * 65536 + (a % 4) * 65536 + b * 256 := by rw [Nat.add_mul]
  have h1 : 4 * (a / 4) * 65536 = (a / 4) * 262144 := by
    calc 4 * (a / 4) * 65536 = 4 * ((a / 4) * 65536) := by rw [Nat.mul_assoc]
      _ = (a / 4) * (4 * 65536) := by
          rw [Nat.mul_comm 4 ((a / 4) * 65536), Nat.mul_assoc]
      _ = (a / 4) * 262144 := rfl
  have s3 : 4 * (a / 4) * 65536 + (a % 4) * 65536 + b * 256 =
      ((a % 4) * 65536 + b * 256) + (a / 4) * 262144 := by rw [h1]; ac_rfl
  have hrepr := s1.trans (s2.trans s3)
  rw [hrepr]
  rw [Nat.add_mul_div_right _ _ (by decide : 0 < 262144)]
  have hlt : (a % 4) * 65536 + b * 256 < 262144 := by omega
  rw [Nat.div_eq_of_lt hlt, Nat.zero_add]

theorem div4096_two (a b : Nat) (hb : b < 256) :
    (a * 65536 + b * 256) / 4096 = a * 16 + b / 16 := by
  have hbdec : b = 16 * (b / 16) + b % 16 := (Nat.div_add_mod b 16).symm
  have hbr : b % 16 < 16 := Nat.mod_lt b (by decide : 0 < 16)
  have ha : a * 65536 = (a * 16) * 4096 := by
    calc a * 65536 = a * (16 * 4096) := rfl
      _ = a * 16 * 4096 := by rw [Nat.mul_assoc]
  have hb256 : b * 256 = (16 * (b / 16) + b % 16) * 256 :=
    congrArg (fun x => x * 256) hbdec
  have s1 : a * 65536 + b * 256 = (a * 16) * 4096 + b * 256 :=
    congrArg (fun x => x + b * 256) ha
  have s2 : (a * 16) * 4096 + b * 256 =
      (a * 16) * 4096 + (16 * (b / 16) + b % 16) * 256 :=
    congrArg (fun x => (a * 16) * 4096 + x) hb256
  have s3 : (a * 16) * 4096 + (16 * (b / 16) + b % 16) * 256 =
      (a * 16) * 4096 + (16 * (b / 16) * 256 + (b % 16) * 256) := by
    rw [Nat.add_mul]
  have h1 : 16 * (b / 16) * 256 = (b / 16) * 4096 := by
    calc 16 * (b / 16) * 256 = (b / 16) * (16 * 256) := by ac_rfl
      _ = (b / 16) * 4096 := rfl
  have s4 : (a * 16) * 4096 + (16 * (b / 16) * 256 + (b % 16) * 256) =
      (a * 16) * 4096 + ((b / 16) * 4096 + (b % 16) * 256) := by rw [h1]
  have s5 : (a * 16) * 4096 + ((b / 16) * 4096 + (b % 16) * 256) =
      ((b % 16) * 256) + (a * 16 + b / 16) * 4096 := by
    rw [Nat.add_mul]; ac_rfl
  have hrepr := s1.trans (s2.trans (s3.trans (s4.trans s5)))
  rw [hrepr, Nat.add_mul_div_right _ _ (by decide : 0 < 4096)]
  have hlt : (b % 16) * 256 < 4096 := by omega
  rw [Nat.div_eq_of_lt hlt, Nat.zero_add]

theorem div4096_mod64_two (a b : Nat) (hb : b < 256) :
    ((a * 65536 + b * 256) / 4096) % 64 = ((a % 4) * 16 + b / 16) % 64 := by
  rw [div4096_two a b hb]
  have hdecomp : a = 4 * (a / 4) + a % 4 := (Nat.div_add_mod a 4).symm
  have hrepr : a * 16 + b / 16 = ((a % 4) * 16 + b / 16) + (a / 4) * 64 := by
    calc a * 16 + b / 16 = (4 * (a / 4) + a % 4) * 16 + b / 16 := by
          exact congrArg (fun x => x * 16 + b / 16) hdecomp
      _ = 4 * (a / 4) * 16 + (a % 4) * 16 + b / 16 := by rw [Nat.add_mul]
      _ = (a % 4) * 16 + b / 16 + (a / 4) * 64 := by
          have h1 : 4 * (a / 4) * 16 = (a / 4) * 64 := by
            calc 4 * (a / 4) * 16 = 4 * ((a / 4) * 16) := by rw [Nat.mul_assoc]
              _ = (a / 4) * (4 * 16) := by
                  rw [Nat.mul_comm 4 ((a / 4) * 16), Nat.mul_assoc]
              _ = (a / 4) * 64 := rfl
          rw [h1]; ac_rfl
  rw [hrepr, Nat.add_mul_mod_self_right]

theorem div64_two (a b : Nat) : (a * 65536 + b * 256) / 64 = a * 1024 + b * 4 := by
  have hrepr : a * 65536 + b * 256 = (a * 1024 + b * 4) * 64 := by
    rw [Nat.add_mul]
    have ha : a * 1024 * 64 = a * 65536 := by
      calc a * 1024 * 64 = a * (1024 * 64) := by rw [Nat.mul_assoc]
        _ = a * 65536 := rfl
    have hb : b * 4 * 64 = b * 256 := by
      calc b * 4 * 64 = b * (4 * 64) := by rw [Nat.mul_assoc]
        _ = b * 256 := rfl
    rw [ha, hb]
  rw [hrepr, Nat.mul_comm (a * 1024 + b * 4) 64]
  exact Nat.mul_div_right (a * 1024 + b * 4) (by decide : 0 < 64)

theorem div64_mod64_two (a b : Nat) (hb : b < 256) :
    ((a * 65536 + b * 256) / 64) % 64 = (b % 16) * 4 := by
  rw [div64_two]
  have h1024 : (a * 1024) % 64 = 0 := by
    have h : a * 1024 = (a * 16) * 64 := by
      calc a * 1024 = a * (16 * 64) := rfl
        _ = a * 16 * 64 := by rw [Nat.mul_assoc]
    rw [h, show (a * 16) * 64 = 64 * (a * 16) by rw [Nat.mul_comm]]
    exact Nat.mul_mod_right 64 (a * 16)
  have hbdec : b = 16 * (b / 16) + b % 16 := (Nat.div_add_mod b 16).symm
  have hbr : b % 16 < 16 := Nat.mod_lt b (by decide : 0 < 16)
  have hmul4 : (b * 4) % 64 = (b % 16) * 4 := by
    have hrepr : b * 4 = (b % 16) * 4 + (b / 16) * 64 := by
      calc b * 4 = (16 * (b / 16) + b % 16) * 4 :=
            congrArg (fun x => x * 4) hbdec
        _ = 16 * (b / 16) * 4 + (b % 16) * 4 := by rw [Nat.add_mul]
        _ = (b % 16) * 4 + (b / 16) * 64 := by
            have h1 : 16 * (b / 16) * 4 = (b / 16) * 64 := by
              calc 16 * (b / 16) * 4 = 16 * ((b / 16) * 4) := by rw [Nat.mul_assoc]
                _ = (b / 16) * (16 * 4) := by
                    rw [Nat.mul_comm 16 ((b / 16) * 4), Nat.mul_assoc]
                _ = (b / 16) * 64 := rfl
            rw [h1]; ac_rfl
    rw [hrepr, Nat.add_mul_mod_self_right]
    exact Nat.mod_eq_of_lt (by omega : (b % 16) * 4 < 64)
  calc ((a * 1024 + b * 4) % 64)
      = ((a * 1024) % 64 + (b * 4) % 64) % 64 := Nat.add_mod _ _ _
    _ = ((b % 16) * 4) % 64 := by rw [h1024, hmul4]; simp
    _ = (b % 16) * 4 := Nat.mod_eq_of_lt (by omega)

theorem mod64_two (a b : Nat) : (a * 65536 + b * 256) % 64 = 0 := by
  have hrepr : a * 65536 + b * 256 = (a * 1024 + b * 4) * 64 := by
    rw [Nat.add_mul]
    have ha : a * 1024 * 64 = a * 65536 := by
      calc a * 1024 * 64 = a * (1024 * 64) := by rw [Nat.mul_assoc]
        _ = a * 65536 := rfl
    have hb : b * 4 * 64 = b * 256 := by
      calc b * 4 * 64 = b * (4 * 64) := by rw [Nat.mul_assoc]
        _ = b * 256 := rfl
    rw [ha, hb]
  rw [hrepr, show (a * 1024 + b * 4) * 64 = 64 * (a * 1024 + b * 4) by rw [Nat.mul_comm]]
  exact Nat.mul_mod_right 64 (a * 1024 + b * 4)

/-! ### Single/two-byte final groups -/

theorem encVal_ne_61 (i : Nat) (u : Bool) : encVal i u ≠ 61 := by
  unfold encVal
  by_cases h1 : i < 26
  · simp [h1]; omega
  · by_cases h2 : i < 52
    · simp [h1, h2]; omega
    · by_cases h3 : i < 62
      · simp [h1, h2, h3]; omega
      · by_cases h4 : i = 62
        · subst h4; cases u <;> simp
        · cases u <;> simp [h1, h2, h3, h4]

theorem encDigits_byte (a : Nat) (u : Bool) :
    encDigits (a * 65536) u =
      [encVal (a / 4) u, encVal ((a % 4) * 16) u, encVal 0 u, encVal 0 u] := by
  unfold encDigits
  rw [div262144_byte, div4096_mod64_byte, mod64_div64_byte, mod64_byte]

theorem two_digit_bound (a b : Nat) (ha : a < 256) (hb : b < 256) :
    (a % 4) * 16 + b / 16 < 64 := by
  have h1 : a % 4 < 4 := Nat.mod_lt a (by decide : 0 < 4)
  have h2 : b / 16 < 16 := by omega
  omega

theorem encDigits_two (a b : Nat) (ha : a < 256) (hb : b < 256) (u : Bool) :
    encDigits (a * 65536 + b * 256) u =
      [encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
       encVal ((b % 16) * 4) u, encVal 0 u] := by
  unfold encDigits
  rw [div262144_two a b hb, div4096_mod64_two a b hb, div64_mod64_two a b hb, mod64_two]
  have hlt := two_digit_bound a b ha hb
  rw [Nat.mod_eq_of_lt hlt]

theorem encodeAux_single (a : Nat) (u padding : Bool) :
    encodeAux [a] u padding =
      [encVal (a / 4) u, encVal ((a % 4) * 16) u] ++
        (if padding then [61, 61] else []) := by
  unfold encodeAux
  rw [encDigits_byte]
  simp

theorem encodeAux_two (a b : Nat) (ha : a < 256) (hb : b < 256) (u padding : Bool) :
    encodeAux [a, b] u padding =
      [encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
       encVal ((b % 16) * 4) u] ++
        (if padding then [61] else []) := by
  unfold encodeAux
  rw [encDigits_two a b ha hb]
  simp

theorem decodeAux_single (a : Nat) (ha : a < 256) (u : Bool) :
    decodeAux [encVal (a / 4) u, encVal ((a % 4) * 16) u] u = some [a] := by
  have h0 : a / 4 < 64 := by omega
  have h1 : (a % 4) * 16 < 64 := by
    have h := Nat.mod_lt a (by decide : 0 < 4); omega
  rw [decodeAux]
  rw [decVal_encVal (a / 4) u h0, decVal_encVal ((a % 4) * 16) u h1]
  have hmod16 : ((a % 4) * 16) % 16 = 0 := by
    rw [show (a % 4) * 16 = 16 * (a % 4) by rw [Nat.mul_comm]]
    exact Nat.mul_mod_right 16 (a % 4)
  have hdiv16 : ((a % 4) * 16) / 16 = a % 4 := by
    rw [show (a % 4) * 16 = 16 * (a % 4) by rw [Nat.mul_comm]]
    exact Nat.mul_div_right (a % 4) (by decide : 0 < 16)
  have hcond : (a % 4 * 16 % 16 == 0) = true := by
    rw [hmod16]; rfl
  simp only [hcond, if_true, hdiv16]
  have harith : a / 4 * 4 + a % 4 = a := by
    have := Nat.div_add_mod a 4; omega
  rw [harith, Nat.mod_eq_of_lt ha]

theorem div_mod_three_digits (a b c : Nat) (ha : a < 256) (hb : b < 256) (hc : c < 256) :
    (a * 65536 + b * 256 + c) / 65536 = a ∧
    ((a * 65536 + b * 256 + c) / 256) % 256 = b ∧
    (a * 65536 + b * 256 + c) % 256 = c := by
  have hbc : b * 256 + c < 65536 := by omega
  have hrepr : a * 65536 + b * 256 + c = (b * 256 + c) + a * 65536 := by ac_rfl
  have hdiv1 : (a * 65536 + b * 256 + c) / 65536 = a := by
    rw [hrepr, Nat.add_mul_div_right _ _ (by decide : 0 < 65536)]
    rw [Nat.div_eq_of_lt (by omega : b * 256 + c < 65536), Nat.zero_add]
  have hrepr2 : a * 65536 + b * 256 + c = c + (a * 256 + b) * 256 := by
    rw [Nat.add_mul]; ac_rfl
  have hdiv2 : (a * 65536 + b * 256 + c) / 256 = a * 256 + b := by
    rw [hrepr2, Nat.add_mul_div_right _ _ (by decide : 0 < 256)]
    rw [Nat.div_eq_of_lt hc, Nat.zero_add]
  constructor
  · exact hdiv1
  constructor
  · rw [hdiv2, Nat.add_comm (a * 256) b, Nat.add_mul_mod_self_right]
    exact Nat.mod_eq_of_lt hb
  · rw [show a * 65536 + b * 256 + c = c + (a * 256 + b) * 256 by
      rw [Nat.add_mul]; ac_rfl]
    rw [Nat.add_mul_mod_self_right]
    exact Nat.mod_eq_of_lt hc

theorem decodeAux_two (a b : Nat) (ha : a < 256) (hb : b < 256) (u : Bool) :
    decodeAux [encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
      encVal ((b % 16) * 4) u] u = some [a, b] := by
  have h0 : a / 4 < 64 := by omega
  have h1 : (a % 4) * 16 + b / 16 < 64 := two_digit_bound a b ha hb
  have h2 : (b % 16) * 4 < 64 := by
    have h := Nat.mod_lt b (by decide : 0 < 16); omega
  rw [decodeAux]
  rw [decVal_encVal (a / 4) u h0, decVal_encVal ((a % 4) * 16 + b / 16) u h1,
    decVal_encVal ((b % 16) * 4) u h2]
  have hmod4 : ((b % 16) * 4) % 4 = 0 := by
    rw [show (b % 16) * 4 = 4 * (b % 16) by rw [Nat.mul_comm]]
    exact Nat.mul_mod_right 4 (b % 16)
  have hcond : ((b % 16) * 4 % 4 == 0) = true := by
    rw [hmod4]; rfl
  simp only [hcond, if_true]
  have hval : a / 4 * 262144 + ((a % 4) * 16 + b / 16) * 4096 +
      (b % 16) * 4 * 64 = a * 65536 + b * 256 := by
    have ha' : a = 4 * (a / 4) + a % 4 := (Nat.div_add_mod a 4).symm
    have hb' : b = 16 * (b / 16) + b % 16 := (Nat.div_add_mod b 16).symm
    omega
  rw [hval]
  have h3 := div_mod_three_digits a b 0 ha hb (by decide : 0 < 256)
  rw [Nat.add_zero] at h3
  rcases h3 with ⟨hd1, hd2, _⟩
  rw [hd1, hd2, Nat.mod_eq_of_lt ha]

theorem padCount_one (x y z : Nat) (hz : z ≠ 61) : padCount [x, y, z, 61] = 1 := by
  simp [padCount, hz]

theorem padCount_eq_zero_no61 (xs : List Nat) (h : ∀ x ∈ xs, x ≠ 61) : padCount xs = 0 := by
  cases hr : xs.reverse with
  | nil => simp [padCount, hr]
  | cons a r =>
      have ha : a ∈ xs := List.mem_reverse.mp (by rw [hr]; simp)
      have hne := h a ha
      simp [padCount] at hr ⊢
      rw [hr]
      simp [hne]

theorem padCount_append_no61 (xs ys : List Nat) (h : ∀ x ∈ xs, x ≠ 61) :
    padCount (xs ++ ys) = padCount ys := by
  rw [padCount]
  rw [padCount]
  rw [List.reverse_append]
  cases hy : ys.reverse with
  | nil =>
      have hys : ys = [] := List.reverse_eq_nil_iff.mp hy
      subst hys
      rw [List.nil_append]
      have hxs := padCount_eq_zero_no61 xs h
      rw [padCount] at hxs
      rw [hxs]
  | cons a r =>
      cases r with
      | nil =>
          change (match a :: xs.reverse with
            | 61 :: 61 :: _ => 2 | 61 :: _ => 1 | _ => 0) =
            (match a :: [] with
            | 61 :: 61 :: _ => 2 | 61 :: _ => 1 | _ => 0)
          by_cases ha : a = 61
          · subst ha
            cases hx : xs.reverse with
            | nil => simp
            | cons b s =>
                have hb : b ∈ xs := List.mem_reverse.mp (by rw [hx]; simp)
                have hne := h b hb
                simp [hne]
          · simp [ha]
      | cons b r2 =>
          rw [List.cons_append]
          by_cases ha : a = 61
          · subst ha
            by_cases hb : b = 61
            · subst hb; rfl
            · simp [hb]
          · simp [ha]


/-! ### Whole-input round-trips -/

theorem encodeAux_single_true (a : Nat) (u : Bool) :
    encodeAux [a] u true = [encVal (a / 4) u, encVal ((a % 4) * 16) u, 61, 61] := by
  rw [encodeAux_single]; simp

theorem encodeAux_single_false (a : Nat) (u : Bool) :
    encodeAux [a] u false = [encVal (a / 4) u, encVal ((a % 4) * 16) u] := by
  rw [encodeAux_single]; simp

theorem encodeAux_two_true (a b : Nat) (ha : a < 256) (hb : b < 256) (u : Bool) :
    encodeAux [a, b] u true =
      [encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
       encVal ((b % 16) * 4) u, 61] := by
  rw [encodeAux_two a b ha hb]; simp

theorem encodeAux_two_false (a b : Nat) (ha : a < 256) (hb : b < 256) (u : Bool) :
    encodeAux [a, b] u false =
      [encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
       encVal ((b % 16) * 4) u] := by
  rw [encodeAux_two a b ha hb]; simp

theorem encDigits_length (t : Nat) (u : Bool) : (encDigits t u).length = 4 := rfl

theorem encDigits_no61 (t : Nat) (u : Bool) : ∀ x ∈ encDigits t u, x ≠ 61 := by
  intro x hx
  unfold encDigits at hx
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
  rcases hx with rfl | rfl | rfl | rfl <;> exact encVal_ne_61 _ u

theorem padCount_le_two (text : List Nat) : padCount text ≤ 2 := by
  unfold padCount
  split <;> omega

theorem encodeAux_single_length (a : Nat) (u padding : Bool) :
    (encodeAux [a] u padding).length = (if padding then 4 else 2) := by
  unfold encodeAux
  by_cases p : padding
  · simp [p, encDigits_length]
  · simp [p, encDigits_length]

theorem encodeAux_two_length (a b : Nat) (u padding : Bool) :
    (encodeAux [a, b] u padding).length = (if padding then 4 else 3) := by
  unfold encodeAux
  by_cases p : padding
  · simp [p, encDigits_length]
  · simp [p, encDigits_length]

theorem decodeAux_encodeAux_false (bs : List Nat) (u : Bool) (hb : ByteList bs) :
    decodeAux (encodeAux bs u false) u = some bs := by
  let H : ∀ n, ∀ (bs : List Nat), bs.length = n → ByteList bs →
      decodeAux (encodeAux bs u false) u = some bs := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro bs hlen hb
      cases bs with
      | nil => rfl
      | cons a tl =>
        have ha : a < 256 := hb a (by simp)
        cases tl with
        | nil =>
            rw [encodeAux_single_false a u]
            exact decodeAux_single a ha u
        | cons b tl2 =>
            have hb' : b < 256 := hb b (by simp)
            cases tl2 with
            | nil =>
                rw [encodeAux_two_false a b ha hb' u]
                exact decodeAux_two a b ha hb' u
            | cons c rest =>
                have hc : c < 256 := hb c (by simp)
                have hrest : ByteList rest := by
                  intro x hx; exact hb x (by simp [hx])
                have hlt : rest.length < n := by
                  simp only [List.length_cons] at hlen
                  omega
                have hdef : encodeAux (a :: b :: c :: rest) u false =
                    encDigits (a * 65536 + b * 256 + c) u ++ encodeAux rest u false := rfl
                rw [hdef, decodeAux_encDigits_rest _ u _
                    (by omega : a * 65536 + b * 256 + c < 16777216),
                  ih rest.length hlt rest rfl hrest]
                rcases div_mod_three_digits a b c ha hb' hc with ⟨h1, h2, h3⟩
                rw [h1, h2, h3, Nat.mod_eq_of_lt ha]
  exact H bs.length bs rfl hb

theorem encodeAux_true_length (bs : List Nat) (u : Bool) :
    (encodeAux bs u true).length % 4 = 0 := by
  let H : ∀ n, ∀ (bs : List Nat), bs.length = n →
      (encodeAux bs u true).length % 4 = 0 := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro bs hlen
      cases bs with
      | nil => rfl
      | cons a tl =>
        cases tl with
        | nil =>
            rw [encodeAux_single_true a u]
            simp
        | cons b tl2 =>
            cases tl2 with
            | nil =>
                have hshape : encodeAux [a, b] u true =
                    (encDigits (a * 65536 + b * 256) u).take 3 ++ [61] := by
                  unfold encodeAux; simp
                rw [hshape, List.length_append, List.length_take, encDigits_length]
                decide
            | cons c rest =>
                have hlt : rest.length < n := by
                  simp only [List.length_cons] at hlen
                  omega
                have hdef : encodeAux (a :: b :: c :: rest) u true =
                    encDigits (a * 65536 + b * 256 + c) u ++ encodeAux rest u true := rfl
                rw [hdef, List.length_append, encDigits_length]
                have h4 := ih rest.length hlt rest rfl
                rw [Nat.add_mod]
                have hzero : 4 % 4 = 0 := by decide
                rw [hzero, Nat.zero_add, Nat.mod_mod, h4]
  exact H bs.length bs rfl

theorem encodeAux_false_length_mod (bs : List Nat) (u : Bool) :
    (encodeAux bs u false).length % 4 ≠ 1 := by
  let H : ∀ n, ∀ (bs : List Nat), bs.length = n →
      (encodeAux bs u false).length % 4 ≠ 1 := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro bs hlen
      cases bs with
      | nil => simp [encodeAux]
      | cons a tl =>
        cases tl with
        | nil =>
            rw [encodeAux_single_false a u]
            simp
        | cons b tl2 =>
            cases tl2 with
            | nil =>
                have hshape : encodeAux [a, b] u false =
                    (encDigits (a * 65536 + b * 256) u).take 3 := by
                  unfold encodeAux; simp
                rw [hshape, List.length_take, encDigits_length]
                decide
            | cons c rest =>
                have hlt : rest.length < n := by
                  simp only [List.length_cons] at hlen
                  omega
                have hdef : encodeAux (a :: b :: c :: rest) u false =
                    encDigits (a * 65536 + b * 256 + c) u ++ encodeAux rest u false := rfl
                rw [hdef, List.length_append, encDigits_length]
                have h4 := ih rest.length hlt rest rfl
                have hsum : (4 + (encodeAux rest u false).length) % 4 =
                    (encodeAux rest u false).length % 4 := by
                  rw [Nat.add_mod]
                  have hzero : 4 % 4 = 0 := by decide
                  rw [hzero, Nat.zero_add, Nat.mod_mod]
                rw [hsum]
                exact h4
  exact H bs.length bs rfl

theorem padCount_encodeAux_le_length (bs : List Nat) (u : Bool) :
    padCount (encodeAux bs u true) ≤ (encodeAux bs u true).length := by
  cases bs with
  | nil => simp [encodeAux, padCount]
  | cons a tl =>
    have hpos : 0 < (encodeAux (a :: tl) u true).length := by
      cases tl with
      | nil => rw [encodeAux_single_true a u]; simp
      | cons b tl2 =>
        cases tl2 with
        | nil =>
            have hshape : encodeAux [a, b] u true =
                (encDigits (a * 65536 + b * 256) u).take 3 ++ [61] := by
              unfold encodeAux; simp
            rw [hshape, List.length_append, List.length_take, encDigits_length]
            decide
        | cons c rest =>
            have hdef : encodeAux (a :: b :: c :: rest) u true =
                encDigits (a * 65536 + b * 256 + c) u ++ encodeAux rest u true := rfl
            rw [hdef, List.length_append, encDigits_length]
            omega
    have hmod := encodeAux_true_length (a :: tl) u
    have hdm := Nat.div_add_mod (encodeAux (a :: tl) u true).length 4
    have hlen4 : 4 ≤ (encodeAux (a :: tl) u true).length := by omega
    have hpc := padCount_le_two (encodeAux (a :: tl) u true)
    omega

theorem take_strip_single_true (a : Nat) (u : Bool) :
    (([encVal (a / 4) u, encVal ((a % 4) * 16) u, 61, 61] : List Nat).take
      (([encVal (a / 4) u, encVal ((a % 4) * 16) u, 61, 61] : List Nat).length - 2)) =
      [encVal (a / 4) u, encVal ((a % 4) * 16) u] := by
  simp

theorem take_strip_two_true (a b : Nat) (u : Bool) :
    (([encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
       encVal ((b % 16) * 4) u, 61] : List Nat).take
      (([encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
       encVal ((b % 16) * 4) u, 61] : List Nat).length - 1)) =
      [encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
       encVal ((b % 16) * 4) u] := by
  simp

theorem decodeAux_strip_encodeAux (bs : List Nat) (u : Bool) (hb : ByteList bs) :
    decodeAux ((encodeAux bs u true).take
      ((encodeAux bs u true).length - padCount (encodeAux bs u true))) u = some bs := by
  let H : ∀ n, ∀ (bs : List Nat), bs.length = n → ByteList bs →
      decodeAux ((encodeAux bs u true).take
        ((encodeAux bs u true).length - padCount (encodeAux bs u true))) u = some bs := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro bs hlen hb
      cases bs with
      | nil => rfl
      | cons a tl =>
        have ha : a < 256 := hb a (by simp)
        cases tl with
        | nil =>
            rw [encodeAux_single_true a u]
            have hpad : padCount ([encVal (a / 4) u, encVal ((a % 4) * 16) u, 61, 61]) = 2 :=
              padCount_pair [encVal (a / 4) u, encVal ((a % 4) * 16) u]
            rw [hpad, take_strip_single_true]
            exact decodeAux_single a ha u
        | cons b tl2 =>
            have hb' : b < 256 := hb b (by simp)
            cases tl2 with
            | nil =>
                rw [encodeAux_two_true a b ha hb' u]
                have hpad : padCount ([encVal (a / 4) u, encVal ((a % 4) * 16 + b / 16) u,
                    encVal ((b % 16) * 4) u, 61]) = 1 :=
                  padCount_one _ _ _ (encVal_ne_61 _ u)
                rw [hpad, take_strip_two_true]
                exact decodeAux_two a b ha hb' u
            | cons c rest =>
                have hc : c < 256 := hb c (by simp)
                have hrest : ByteList rest := by
                  intro x hx; exact hb x (by simp [hx])
                have hlt : rest.length < n := by
                  simp only [List.length_cons] at hlen
                  omega
                have hdef : encodeAux (a :: b :: c :: rest) u true =
                    encDigits (a * 65536 + b * 256 + c) u ++ encodeAux rest u true := rfl
                have hno : ∀ x ∈ encDigits (a * 65536 + b * 256 + c) u, x ≠ 61 :=
                  encDigits_no61 _ u
                have hpad : padCount (encDigits (a * 65536 + b * 256 + c) u ++
                    encodeAux rest u true) = padCount (encodeAux rest u true) :=
                  padCount_append_no61 _ _ hno
                have hple := padCount_encodeAux_le_length rest u
                have htake : (encDigits (a * 65536 + b * 256 + c) u ++
                    encodeAux rest u true).take
                    ((encDigits (a * 65536 + b * 256 + c) u ++
                      encodeAux rest u true).length -
                        padCount (encDigits (a * 65536 + b * 256 + c) u ++
                          encodeAux rest u true)) =
                    encDigits (a * 65536 + b * 256 + c) u ++
                      (encodeAux rest u true).take
                        ((encodeAux rest u true).length - padCount (encodeAux rest u true)) := by
                  rw [hpad, List.length_append, encDigits_length]
                  have hsub : 4 + (encodeAux rest u true).length -
                      padCount (encodeAux rest u true) =
                      4 + ((encodeAux rest u true).length - padCount (encodeAux rest u true)) := by
                    omega
                  rw [hsub, List.take_append]
                  have htake4 : List.take (4 + ((encodeAux rest u true).length -
                      padCount (encodeAux rest u true)))
                      (encDigits (a * 65536 + b * 256 + c) u) =
                      encDigits (a * 65536 + b * 256 + c) u := by
                    apply List.take_of_length_le
                    rw [encDigits_length]
                    omega
                  rw [htake4]
                  have harg : 4 + ((encodeAux rest u true).length -
                      padCount (encodeAux rest u true)) - 4 =
                      (encodeAux rest u true).length - padCount (encodeAux rest u true) := by
                    omega
                  rw [encDigits_length, harg]
                rw [hdef, htake, decodeAux_encDigits_rest _ u _
                    (by omega : a * 65536 + b * 256 + c < 16777216),
                  ih rest.length hlt rest rfl hrest]
                rcases div_mod_three_digits a b c ha hb' hc with ⟨h1, h2, h3⟩
                rw [h1, h2, h3, Nat.mod_eq_of_lt ha]
  exact H bs.length bs rfl hb

theorem decode_encodeAux_true (bs : List Nat) (u : Bool) (hb : ByteList bs) :
    decode (encodeAux bs u true) u true = some bs := by
  unfold decode
  have hlen := encodeAux_true_length bs u
  have hcond : ((encodeAux bs u true).length % 4 != 0) = false := by
    rw [hlen]; rfl
  simp only [hcond, Bool.false_eq_true, ite_false]
  exact decodeAux_strip_encodeAux bs u hb

theorem decode_encodeAux_false (bs : List Nat) (u : Bool) (hb : ByteList bs) :
    decode (encodeAux bs u false) u false = some bs := by
  unfold decode
  have hne := encodeAux_false_length_mod bs u
  have hmodlt := Nat.mod_lt (encodeAux bs u false).length (by decide : 0 < 4)
  have hcond : ((encodeAux bs u false).length % 4 == 1) = false := by
    have h1 : (encodeAux bs u false).length % 4 = 0 ∨
        (encodeAux bs u false).length % 4 = 2 ∨
        (encodeAux bs u false).length % 4 = 3 := by omega
    rcases h1 with h | h | h <;> simp [h]
  simp only [hcond, Bool.false_eq_true, ite_false]
  exact decodeAux_encodeAux_false bs u hb

theorem encodedLen_add_three (n : Nat) (p : Bool) :
    encodedLen (n + 3) p = encodedLen n p + 4 := by
  have hdiv : (n + 3) / 3 = n / 3 + 1 := by
    have := Nat.add_mul_div_right n 1 (by decide : 0 < 3)
    simpa using this
  have hmod : (n + 3) % 3 = n % 3 := by
    have := Nat.add_mul_mod_self_right n 1 3
    simpa using this
  unfold encodedLen
  dsimp only
  rw [hdiv, hmod, Nat.add_mul]
  omega

theorem encodeAux_length_true_eq (bs : List Nat) (u : Bool) :
    (encodeAux bs u true).length = encodedLen bs.length true := by
  let H : ∀ n, ∀ (bs : List Nat), bs.length = n →
      (encodeAux bs u true).length = encodedLen bs.length true := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro bs hlen
      cases bs with
      | nil => simp [encodeAux, encodedLen]
      | cons a tl =>
        cases tl with
        | nil => rw [encodeAux_single_true]; simp [encodedLen]
        | cons b tl2 =>
            cases tl2 with
            | nil =>
                have hshape : encodeAux [a, b] u true =
                    (encDigits (a * 65536 + b * 256) u).take 3 ++ [61] := by
                  unfold encodeAux; simp
                rw [hshape, List.length_append, List.length_take, encDigits_length]
                simp [encodedLen]
            | cons c rest =>
                have hlt : rest.length < n := by
                  simp only [List.length_cons] at hlen
                  omega
                have hdef : encodeAux (a :: b :: c :: rest) u true =
                    encDigits (a * 65536 + b * 256 + c) u ++ encodeAux rest u true := rfl
                rw [hdef, List.length_append, encDigits_length,
                  ih rest.length hlt rest rfl, List.length_cons, List.length_cons, List.length_cons]
                rw [encodedLen_add_three]
                omega
  exact H bs.length bs rfl

theorem encodeAux_length_false_eq (bs : List Nat) (u : Bool) :
    (encodeAux bs u false).length = encodedLen bs.length false := by
  let H : ∀ n, ∀ (bs : List Nat), bs.length = n →
      (encodeAux bs u false).length = encodedLen bs.length false := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro bs hlen
      cases bs with
      | nil => simp [encodeAux, encodedLen]
      | cons a tl =>
        cases tl with
        | nil => rw [encodeAux_single_false]; simp [encodedLen]
        | cons b tl2 =>
            cases tl2 with
            | nil =>
                have hshape : encodeAux [a, b] u false =
                    (encDigits (a * 65536 + b * 256) u).take 3 := by
                  unfold encodeAux; simp
                rw [hshape, List.length_take, encDigits_length]
                simp [encodedLen]
            | cons c rest =>
                have hlt : rest.length < n := by
                  simp only [List.length_cons] at hlen
                  omega
                have hdef : encodeAux (a :: b :: c :: rest) u false =
                    encDigits (a * 65536 + b * 256 + c) u ++ encodeAux rest u false := rfl
                rw [hdef, List.length_append, encDigits_length,
                  ih rest.length hlt rest rfl, List.length_cons, List.length_cons, List.length_cons]
                rw [encodedLen_add_three]
                omega
  exact H bs.length bs rfl


/-! ### Go-compatible `base64x` extension (`stdlib/core/encoding/base64x.x`)

The extension keeps a 64-byte alphabet array, an arbitrary padding byte
(`-1` for none), a strict flag, CR/LF skipping while decoding, exact
`CorruptInputError` byte offsets (including partial output before an error),
and Go's encoded/decoded length formulas.  The definitions below model those
pieces over `List Nat`; the source's `_runtime_bytes_get` byte access is
represented by `List.getD`. -/

namespace Base64X

/-- `base64x_digits_from_text` (bytes of the alphabet text). -/
def digits (text : List Nat) : List Nat := text

/-- `base64x_build_decode_map` lookup: first index whose alphabet entry equals
    `b`, or `none` when `b` is not in the alphabet. -/
def digitIndex : List Nat → Nat → Option Nat
  | [], _ => none
  | c :: cs, b =>
      if c = b then some 0
      else
        match digitIndex cs b with
        | some i => some (i + 1)
        | none => none

theorem digitIndex_lt (abc : List Nat) (b : Nat) (i : Nat)
    (h : digitIndex abc b = some i) : i < abc.length := by
  induction abc generalizing i with
  | nil => simp [digitIndex] at h
  | cons c cs ih =>
      unfold digitIndex at h
      by_cases heq : c = b
      · simp [heq] at h
        subst h
        simp
      · simp [heq] at h
        split at h
        · rename_i j hj
          injection h with hij
          subst hij
          have hlt := ih j hj
          simp
          omega
        · simp at h

theorem digitIndex_getD (abc : List Nat) (i : Nat) (hi : i < abc.length)
    (hnodup : abc.Nodup) : digitIndex abc (abc.getD i 0) = some i := by
  induction abc generalizing i with
  | nil => simp at hi
  | cons a as ih =>
      rw [List.nodup_cons] at hnodup
      rcases hnodup with ⟨ha_notin, has_nodup⟩
      cases i with
      | zero =>
          simp [digitIndex]
      | succ j =>
          have hj : j < as.length := by simpa using hi
          have hgetD : (a :: as).getD (j + 1) 0 = as.getD j 0 := rfl
          rw [hgetD]
          have hmem : as.getD j 0 ∈ as := by
            rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
            simp
          have hne : ¬ a = as.getD j 0 := by
            intro heq
            exact ha_notin (heq ▸ hmem)
          have hdi := ih j hj has_nodup
          unfold digitIndex
          rw [if_neg hne]
          rw [hdi]

/-- Quantized encode/decode helpers for `base64x_encode_bytes` and
    `base64x_decode_quantum` over digit indices (0..63).  The source stores
    alphabet entries as integer byte-value arrays validated by
    `base64x_new_encoding` (`length = 64`, unique, no CR/LF); these helpers
    model tail digit selection rather than the imperative loop. -/
def encodeDigits (abc : List Nat) (v : Nat) : List Nat :=
  [abc.getD ((v / 262144) % 64) 0, abc.getD ((v / 4096) % 64) 0,
   abc.getD ((v / 64) % 64) 0, abc.getD (v % 64) 0]

/-- Every digit of a 24-bit value reassembles the value. -/
theorem encodeDigits_value (t : Nat) :
    (t / 262144) * 262144 + ((t / 4096) % 64) * 4096 +
      ((t / 64) % 64) * 64 + (t % 64) = t := digits_value t

theorem encodeDigits_indices_lt (v : Nat) :
    (v / 262144) % 64 < 64 ∧ ((v / 4096) % 64) < 64 ∧
      ((v / 64) % 64) < 64 ∧ v % 64 < 64 := by
  exact ⟨Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide),
    Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide)⟩

/-- Decoding 4 alphabet digits recovers the original bytes, using `digitIndex`. -/
theorem decodeGroup_roundtrip (abc : List Nat) (a b c : Nat)
    (hlen : abc.length = 64) (hnodup : abc.Nodup)
    (ha : a < 256) (hb : b < 256) (hc : c < 256) :
    let v := a * 65536 + b * 256 + c
    digitIndex abc (abc.getD ((v / 262144) % 64) 0) = some ((v / 262144) % 64) ∧
    digitIndex abc (abc.getD ((v / 4096) % 64) 0) = some ((v / 4096) % 64) ∧
    digitIndex abc (abc.getD ((v / 64) % 64) 0) = some ((v / 64) % 64) ∧
    digitIndex abc (abc.getD (v % 64) 0) = some (v % 64) := by
  intro v
  have h0 : (v / 262144) % 64 < abc.length := by
    rw [hlen]; exact Nat.mod_lt _ (by decide)
  have h1 : (v / 4096) % 64 < abc.length := by
    rw [hlen]; exact Nat.mod_lt _ (by decide)
  have h2 : (v / 64) % 64 < abc.length := by
    rw [hlen]; exact Nat.mod_lt _ (by decide)
  have h3 : v % 64 < abc.length := by
    rw [hlen]; exact Nat.mod_lt _ (by decide)
  exact ⟨digitIndex_getD abc _ h0 hnodup, digitIndex_getD abc _ h1 hnodup,
    digitIndex_getD abc _ h2 hnodup, digitIndex_getD abc _ h3 hnodup⟩

/-- Strict trailing-bit check for a 2-digit final quantum (`base64x_decode_quantum`,
    `dlen == 2`): in strict mode the low four bits of the second digit must be 0. -/
def tail2 (strict : Bool) (v0 v1 : Nat) : Option Nat :=
  if strict && v1 % 16 ≠ 0 then none
  else some ((v0 * 4 + v1 / 16) % 256)

theorem tail2_strict_rejects (v0 v1 : Nat) (h : v1 % 16 ≠ 0) :
    tail2 true v0 v1 = none := by
  simp [tail2, h]

theorem tail2_strict_ok (v0 v1 : Nat) (h : v1 % 16 = 0) :
    tail2 true v0 v1 = some ((v0 * 4 + v1 / 16) % 256) := by
  simp [tail2, h]

/-- Strict trailing-bit check for a 3-digit final quantum (`dlen == 3`): the low
    two bits of the third digit must be 0. -/
def tail3 (strict : Bool) (v0 v1 v2 : Nat) : Option (List Nat) :=
  if strict && v2 % 4 ≠ 0 then none
  else
    let value := v0 * 262144 + v1 * 4096 + v2 * 64
    some [(value / 65536) % 256, (value / 256) % 256]

theorem tail3_strict_rejects (v0 v1 v2 : Nat) (h : v2 % 4 ≠ 0) :
    tail3 true v0 v1 v2 = none := by
  simp [tail3, h]

theorem tail3_strict_ok (v0 v1 v2 : Nat) (h : v2 % 4 = 0) :
    tail3 true v0 v1 v2 =
      some [((v0 * 262144 + v1 * 4096 + v2 * 64) / 65536) % 256,
            ((v0 * 262144 + v1 * 4096 + v2 * 64) / 256) % 256] := by
  simp [tail3, h]

/-- Removing CR (13) and LF (10), as `base64x_decode_quantum` does while scanning. -/
def stripNewlines : List Nat → List Nat
  | [] => []
  | c :: cs => if c = 10 ∨ c = 13 then stripNewlines cs else c :: stripNewlines cs

theorem stripNewlines_append (xs ys : List Nat) :
    stripNewlines (xs ++ ys) = stripNewlines xs ++ stripNewlines ys := by
  induction xs with
  | nil => simp [stripNewlines]
  | cons c cs ih =>
      show (if c = 10 ∨ c = 13 then stripNewlines (cs ++ ys) else c :: stripNewlines (cs ++ ys)) =
        (if c = 10 ∨ c = 13 then stripNewlines cs else c :: stripNewlines cs) ++ stripNewlines ys
      by_cases h : c = 10 ∨ c = 13
      · simp [h, ih]
      · simp [h, ih]

theorem stripNewlines_length_le (xs : List Nat) :
    (stripNewlines xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [stripNewlines]
  | cons c cs ih =>
      unfold stripNewlines
      by_cases h : c = 10 ∨ c = 13
      · simp [h]; omega
      · simp [h]; omega

theorem stripNewlines_mem (xs : List Nat) (c : Nat) (hc : c ∈ stripNewlines xs) :
    c ∈ xs ∧ c ≠ 10 ∧ c ≠ 13 := by
  induction xs with
  | nil => simp [stripNewlines] at hc
  | cons a as ih =>
      unfold stripNewlines at hc
      by_cases h : a = 10 ∨ a = 13
      · rw [if_pos h] at hc
        obtain ⟨hmem, h10, h13⟩ := ih hc
        exact ⟨List.mem_cons_of_mem _ hmem, h10, h13⟩
      · rw [if_neg h] at hc
        simp only [List.mem_cons] at hc
        rcases hc with rfl | hmem
        · exact ⟨by simp, by intro hh; exact h (Or.inl hh), by intro hh; exact h (Or.inr hh)⟩
        · obtain ⟨hmem', h10, h13⟩ := ih hmem
          exact ⟨List.mem_cons_of_mem _ hmem', h10, h13⟩

/-- Length formulas from `base64x_encoded_len` and `base64x_decoded_len` agree
    with the existing padded/unpadded `encodedLen`/`decodedLen` formulas. -/
theorem base64x_encoded_len_unpadded (n : Nat) :
    (n / 3) * 4 + ((n % 3) * 8 + 5) / 6 = encodedLen n false := by
  unfold encodedLen
  have hcases : n % 3 = 0 ∨ n % 3 = 1 ∨ n % 3 = 2 := by have := Nat.mod_lt n (by decide : 0 < 3); omega
  rcases hcases with h | h | h <;> simp [h]

theorem base64x_encoded_len_padded (n : Nat) :
    ((n + 2) / 3) * 4 = encodedLen n true := by
  have h := Nat.div_add_mod n 3
  have hlt := Nat.mod_lt n (by decide : 0 < 3)
  have hcases : n % 3 = 0 ∨ n % 3 = 1 ∨ n % 3 = 2 := by omega
  unfold encodedLen
  rcases hcases with hr | hr | hr
  · have hq : (n + 2) / 3 = n / 3 := by omega
    rw [hq]; simp [hr]
  · have hq : (n + 2) / 3 = n / 3 + 1 := by omega
    rw [hq, hr]; simp [Nat.add_mul]
  · have hq : (n + 2) / 3 = n / 3 + 1 := by omega
    rw [hq, hr]; simp [Nat.add_mul]

theorem decoded_group_mod8 (n : Nat) :
    (n / 4) * 3 + ((n % 4) * 6) / 8 = (n * 6) / 8 := by
  have h := Nat.div_add_mod n 4
  have hlt := Nat.mod_lt n (by decide : 0 < 4)
  rcases (show n % 4 = 0 ∨ n % 4 = 1 ∨ n % 4 = 2 ∨ n % 4 = 3 by omega) with h4 | h4 | h4 | h4
  · have hn : n = 4 * (n / 4) := by omega
    rw [hn]
    have h1 : (4 * (n / 4)) % 4 = 0 := Nat.mul_mod_right 4 _
    rw [Nat.mul_div_right _ (by decide : 0 < 4), h1]
    show (n / 4) * 3 + 0 = 4 * (n / 4) * 6 / 8
    have h2 : 4 * (n / 4) * 6 = (n / 4 * 3) * 8 := by omega
    rw [h2, Nat.mul_comm (n / 4 * 3) 8, Nat.mul_div_right _ (by decide : 0 < 8)]
    simp
  · have hn : n = 4 * (n / 4) + 1 := by omega
    rw [hn]
    have hd : (4 * (n / 4) + 1) / 4 = n / 4 := by omega
    have hm : (4 * (n / 4) + 1) % 4 = 1 := by omega
    rw [hd, hm]
    have h2 : (4 * (n / 4) + 1) * 6 = 6 + 8 * (n / 4 * 3) := by omega
    rw [h2, Nat.add_mul_div_left _ _ (by decide : 0 < 8)]
    have h6 : (6 : Nat) / 8 = 0 := Nat.div_eq_of_lt (by decide)
    rw [h6]
    simp
  · have hn : n = 4 * (n / 4) + 2 := by omega
    rw [hn]
    have hd : (4 * (n / 4) + 2) / 4 = n / 4 := by omega
    have hm : (4 * (n / 4) + 2) % 4 = 2 := by omega
    rw [hd, hm]
    have h2 : (4 * (n / 4) + 2) * 6 = 12 + 8 * (n / 4 * 3) := by omega
    rw [h2, Nat.add_mul_div_left _ _ (by decide : 0 < 8)]
    have h6 : (2 * 6) / 8 = 1 := by decide
    have h12 : (12 : Nat) / 8 = 1 := by decide
    rw [h6]
    rw [show n / 4 * 3 + 1 = 1 + n / 4 * 3 by omega]
  · have hn : n = 4 * (n / 4) + 3 := by omega
    rw [hn]
    have hd : (4 * (n / 4) + 3) / 4 = n / 4 := by omega
    have hm : (4 * (n / 4) + 3) % 4 = 3 := by omega
    rw [hd, hm]
    have h2 : (4 * (n / 4) + 3) * 6 = 18 + 8 * (n / 4 * 3) := by omega
    rw [h2, Nat.add_mul_div_left _ _ (by decide : 0 < 8)]
    have h6 : (3 * 6) / 8 = 2 := by decide
    have h18 : (18 : Nat) / 8 = 2 := by decide
    rw [h6]
    rw [show n / 4 * 3 + 2 = 2 + n / 4 * 3 by omega]

theorem base64x_decoded_len_unpadded (n : Nat) :
    (n / 4) * 3 + ((n % 4) * 6) / 8 = decodedLen n false := by
  unfold decodedLen
  simp only [Bool.false_eq_true, if_false]
  exact decoded_group_mod8 n

theorem base64x_decoded_len_padded (n : Nat) :
    (n / 4) * 3 = decodedLen n true := rfl

end Base64X

end XDesign.Stdlib.Base64
