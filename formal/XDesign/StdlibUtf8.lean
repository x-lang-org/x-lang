/-
  XDesign.Stdlib.Utf8
  -------------------
  Lean model and proofs for the strict UTF-8 codec in X's `utf8` module
  (`stdlib/core/text/utf8.x`).

  Model conventions
  * A byte is a `Nat`; the predicates/theorems state the byte range `b < 256`
    explicitly where it matters (X `Bytes` elements are `0..255`).
  * Characters/scalars are `Nat` code points.  `ValidScalar c` is the standard
    Unicode scalar-value condition (`0..0x10FFFF` excluding `0xD800..0xDFFF`),
    matching `utf8_is_valid_scalar`.
  * `encodeScalar` is the canonical UTF-8 encoder (X delegates encoding of a
    `character` to `out.append_char`, whose runtime behaviour is canonical
    UTF-8; the byte-level encoder is made explicit here).
  * `decodeOne` follows `utf8_decode_scalar` branch for branch (leading byte
    ranges, continuation checks, overlong/surrogate/range restrictions, and
    the arithmetic `code = f(first, second, ...)`).
  * `validUTF8` follows `utf8_validation_error_offset` branch for branch, with
    the error offset erasure: it returns `false` exactly when the original
    function would return a non-negative offset.

  Main contract theorems:
  * `validUTF8_iff_decodesAll`: `validUTF8 bs = true` iff `bs` parses via
    `decodeOne` into a sequence of Unicode scalars (`DecodesAll bs cs`);
    `decodesAll_valid` additionally shows every decoded scalar is valid,
    and `decodesAll_unique` shows the decoded scalar list is unique.
  * `decodeOne_encodeScalar` / `decodeOne_eq_some_iff`: decoding is the
    exact inverse of canonical encoding on single scalars (so overlong,
    surrogate, out-of-range, stray-continuation and truncated sequences
    are rejected; see `validUTF8_rejects_*`).
  * `validUTF8_encodeScalar` / `validUTF8_flatMap`: any concatenation of
    canonical scalar encodings is accepted.
-/
namespace XDesign.Stdlib.Utf8


/-- Nat range predicate for X `Bytes` elements. -/
def IsByte (b : Nat) : Prop := b < 256

/-- `utf8_is_continuation` (`utf8.x:23`). -/
def isCont (b : Nat) : Bool := decide (128 ≤ b ∧ b ≤ 191)

/-- `utf8_is_valid_scalar` (`utf8.x:296`): `0..0x10FFFF` minus UTF-16 surrogates. -/
def ValidScalar (c : Nat) : Prop :=
  c ≤ 1114111 ∧ ¬ (55296 ≤ c ∧ c ≤ 57343)

/-- `utf8_encoded_length` (`utf8.x:281`). -/
def encodedLength (c : Nat) : Nat :=
  if c < 128 then 1
  else if c < 2048 then 2
  else if c < 65536 then 3
  else 4

/-- Canonical UTF-8 encoding of a Unicode scalar value. -/
def encodeScalar (c : Nat) : List Nat :=
  if c < 128 then
    [c]
  else if c < 2048 then
    [192 + c / 64, 128 + c % 64]
  else if c < 65536 then
    [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64]
  else
    [240 + c / 262144, 128 + (c / 4096) % 64, 128 + (c / 64) % 64, 128 + c % 64]

/-- Strict single-scalar decoder, mirroring `utf8_decode_scalar` (`utf8.x:173`).
    `none` corresponds to any `Result.error` (offset out of range, truncated
    sequence, invalid second/continuation byte, invalid leading byte). -/
def decodeOne : List Nat → Option (Nat × List Nat)
  | [] => none
  | b0 :: rest =>
      if b0 < 128 then
        some (b0, rest)
      else if 194 ≤ b0 ∧ b0 ≤ 223 then
        match rest with
        | b1 :: r =>
            if isCont b1 then
              some ((b0 - 192) * 64 + (b1 - 128), r)
            else none
        | [] => none
      else if b0 = 224 then
        match rest with
        | b1 :: b2 :: r =>
            if 160 ≤ b1 ∧ b1 ≤ 191 ∧ isCont b2 then
              some ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128), r)
            else none
        | _ => none
      else if (225 ≤ b0 ∧ b0 ≤ 236) ∨ (238 ≤ b0 ∧ b0 ≤ 239) then
        match rest with
        | b1 :: b2 :: r =>
            if isCont b1 ∧ isCont b2 then
              some ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128), r)
            else none
        | _ => none
      else if b0 = 237 then
        match rest with
        | b1 :: b2 :: r =>
            if 128 ≤ b1 ∧ b1 ≤ 159 ∧ isCont b2 then
              some ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128), r)
            else none
        | _ => none
      else if b0 = 240 then
        match rest with
        | b1 :: b2 :: b3 :: r =>
            if 144 ≤ b1 ∧ b1 ≤ 191 ∧ isCont b2 ∧ isCont b3 then
              some ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128), r)
            else none
        | _ => none
      else if 241 ≤ b0 ∧ b0 ≤ 243 then
        match rest with
        | b1 :: b2 :: b3 :: r =>
            if isCont b1 ∧ isCont b2 ∧ isCont b3 then
              some ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128), r)
            else none
        | _ => none
      else if b0 = 244 then
        match rest with
        | b1 :: b2 :: b3 :: r =>
            if 128 ≤ b1 ∧ b1 ≤ 143 ∧ isCont b2 ∧ isCont b3 then
              some ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128), r)
            else none
        | _ => none
      else none

/-- Strict whole-input validator, mirroring `utf8_validation_error_offset`
    (`utf8.x:28`): `validUTF8 bs = true` iff the X function returns `-1`. -/
def validUTF8 : List Nat → Bool
  | [] => true
  | b0 :: rest =>
      if b0 < 128 then
        validUTF8 rest
      else if 194 ≤ b0 ∧ b0 ≤ 223 then
        match rest with
        | b1 :: r => isCont b1 && validUTF8 r
        | [] => false
      else if b0 = 224 then
        match rest with
        | b1 :: b2 :: r =>
            decide (160 ≤ b1 ∧ b1 ≤ 191) && isCont b2 && validUTF8 r
        | _ => false
      else if (225 ≤ b0 ∧ b0 ≤ 236) ∨ (238 ≤ b0 ∧ b0 ≤ 239) then
        match rest with
        | b1 :: b2 :: r => isCont b1 && isCont b2 && validUTF8 r
        | _ => false
      else if b0 = 237 then
        match rest with
        | b1 :: b2 :: r =>
            decide (128 ≤ b1 ∧ b1 ≤ 159) && isCont b2 && validUTF8 r
        | _ => false
      else if b0 = 240 then
        match rest with
        | b1 :: b2 :: b3 :: r =>
            decide (144 ≤ b1 ∧ b1 ≤ 191) && isCont b2 && isCont b3 && validUTF8 r
        | _ => false
      else if 241 ≤ b0 ∧ b0 ≤ 243 then
        match rest with
        | b1 :: b2 :: b3 :: r => isCont b1 && isCont b2 && isCont b3 && validUTF8 r
        | _ => false
      else if b0 = 244 then
        match rest with
        | b1 :: b2 :: b3 :: r =>
            decide (128 ≤ b1 ∧ b1 ≤ 143) && isCont b2 && isCont b3 && validUTF8 r
        | _ => false
      else false

/-- Decodes all scalars (structural recursion on the byte list is avoided by
    presenting it as the least fixed point of single-scalar decoding). -/
inductive DecodesAll : List Nat → List Nat → Prop
  | nil : DecodesAll [] []
  | cons {bs c r cs} :
      decodeOne bs = some (c, r) → DecodesAll r cs → DecodesAll bs (c :: cs)

theorem encodedLength_encodeScalar (c : Nat) :
    (encodeScalar c).length = encodedLength c := by
  unfold encodeScalar encodedLength
  by_cases h1 : c < 128
  · simp [h1]
  · by_cases h2 : c < 2048
    · simp [h1, h2]
    · by_cases h3 : c < 65536
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem isCont_eq_true_iff (b : Nat) :
    isCont b = true ↔ 128 ≤ b ∧ b ≤ 191 := by
  unfold isCont
  simp only [decide_eq_true_eq]

theorem isCont_128_mod64 (c : Nat) : isCont (128 + c % 64) = true := by
  have hm := Nat.mod_lt c (show 0 < 64 by decide)
  unfold isCont
  simp only [decide_eq_true_eq]
  omega

theorem isCont_128_div64_mod64 (c : Nat) : isCont (128 + (c / 64) % 64) = true := by
  have hm := Nat.mod_lt (c / 64) (show 0 < 64 by decide)
  unfold isCont
  simp only [decide_eq_true_eq]
  omega

theorem isCont_128_div4096_mod64 (c : Nat) : isCont (128 + (c / 4096) % 64) = true := by
  have hm := Nat.mod_lt (c / 4096) (show 0 < 64 by decide)
  unfold isCont
  simp only [decide_eq_true_eq]
  omega

theorem decode2_arith (c : Nat) : c / 64 * 64 + c % 64 = c := by
  have hd := Nat.div_add_mod c 64; omega

theorem decode3_arith (c : Nat) :
    c / 4096 * 4096 + (c / 64) % 64 * 64 + c % 64 = c := by
  have hdiv : (c / 64) / 64 = c / 4096 := by rw [Nat.div_div_eq_div_mul]
  have h1 := Nat.div_add_mod c 64
  have h2 := Nat.div_add_mod (c / 64) 64
  rw [hdiv] at h2
  omega

theorem decode3_lo (c : Nat) (hc : c < 262144) :
    c / 4096 % 64 * 4096 + (c / 64) % 64 * 64 + c % 64 = c := by
  have hq : c / 4096 < 64 := by omega
  have hm : c / 4096 % 64 = c / 4096 := Nat.mod_eq_of_lt hq
  rw [hm]
  exact decode3_arith c

theorem decode3_mid (c : Nat) (hc : c < 1048576) :
    c / 262144 * 262144 + c / 4096 % 64 * 4096 + c / 64 % 64 * 64 + c % 64 = c := by
  have hdiv : (c / 4096) / 64 = c / 262144 := by rw [Nat.div_div_eq_div_mul]
  have hq1 : c / 4096 = 64 * (c / 262144) + (c / 4096) % 64 := by
    have h := Nat.div_add_mod (c / 4096) 64
    rw [hdiv] at h
    omega
  have h3 := decode3_arith c
  rw [hq1] at h3
  have hexp : (64 * (c / 262144) + (c / 4096) % 64) * 4096 =
      c / 262144 * 262144 + (c / 4096) % 64 * 4096 := by
    rw [Nat.add_mul]
    have hmul : (64 : Nat) * 4096 = 262144 := rfl
    calc 64 * (c / 262144) * 4096 + c / 4096 % 64 * 4096
        = 64 * ((c / 262144) * 4096) + c / 4096 % 64 * 4096 := by rw [Nat.mul_assoc]
      _ = 64 * (4096 * (c / 262144)) + c / 4096 % 64 * 4096 := by rw [Nat.mul_comm (c / 262144)]
      _ = (64 * 4096) * (c / 262144) + c / 4096 % 64 * 4096 := by rw [← Nat.mul_assoc]
      _ = 262144 * (c / 262144) + c / 4096 % 64 * 4096 := by rw [hmul]
      _ = c / 262144 * 262144 + c / 4096 % 64 * 4096 := by rw [Nat.mul_comm 262144]
  rw [hexp] at h3
  exact h3

theorem decode4_arith (c : Nat) :
    c / 262144 * 262144 + (c / 4096) % 64 * 4096 + (c / 64) % 64 * 64 + c % 64 = c := by
  have hdiv1 : (c / 64) / 64 = c / 4096 := by rw [Nat.div_div_eq_div_mul]
  have hdiv2 : (c / 4096) / 64 = c / 262144 := by rw [Nat.div_div_eq_div_mul]
  have h1 := Nat.div_add_mod c 64
  have h2 := Nat.div_add_mod (c / 64) 64
  have h3 := Nat.div_add_mod (c / 4096) 64
  rw [hdiv1] at h2
  rw [hdiv2] at h3
  omega

/-- Functional spec: encoding a valid scalar and decoding at offset 0 returns
    the scalar and the remaining suffix (`utf8_decode_scalar` inverse law). -/
theorem decodeOne_encodeScalar (c : Nat) (hc : ValidScalar c) (rest : List Nat) :
    decodeOne (encodeScalar c ++ rest) = some (c, rest) := by
  unfold ValidScalar at hc
  have hdiv1 : (c / 64) / 64 = c / 4096 := by rw [Nat.div_div_eq_div_mul]
  have hdiv2 : (c / 4096) / 64 = c / 262144 := by rw [Nat.div_div_eq_div_mul]
  have hm1 := Nat.mod_lt c (show 0 < 64 by decide)
  have hm2 := Nat.mod_lt (c / 64) (show 0 < 64 by decide)
  have hm3 := Nat.mod_lt (c / 4096) (show 0 < 64 by decide)
  have hd1 : 64 * (c / 64) + c % 64 = c := Nat.div_add_mod c 64
  have hd2 : 64 * (c / 4096) + (c / 64) % 64 = c / 64 := by
    have h := Nat.div_add_mod (c / 64) 64
    rw [hdiv1] at h
    exact h
  have hd3 : 64 * (c / 262144) + (c / 4096) % 64 = c / 4096 := by
    have h := Nat.div_add_mod (c / 4096) 64
    rw [hdiv2] at h
    exact h
  by_cases h1 : c < 128
  · simp [encodeScalar, decodeOne, h1] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
  · by_cases h2 : c < 2048
    · have hb0lo : 194 ≤ 192 + c / 64 := by omega
      have hb0hi : 192 + c / 64 ≤ 223 := by omega
      have hb0gt : ¬ (192 + c / 64 < 128) := by omega
      have hcont : isCont (128 + c % 64) = true := isCont_128_mod64 c
      have harith : c / 64 * 64 + c % 64 = c := decode2_arith c
      have hcond : 194 ≤ 192 + c / 64 ∧ 192 + c / 64 ≤ 223 := ⟨hb0lo, hb0hi⟩
      simp [encodeScalar, decodeOne, h1, h2, hb0gt, hcond, hcont, harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
    · by_cases h3 : c < 65536
      · have hnotsur : ¬ (55296 ≤ c ∧ c ≤ 57343) := hc.2
        have harith : c / 4096 * 4096 + (c / 64) % 64 * 64 + c % 64 = c := decode3_arith c
        have hb0gt : ¬ (224 + c / 4096 < 128) := by omega
        have hnot2 : ¬ (194 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 223) := by omega
        by_cases hfirst224 : c < 4096
        · have hb0eq : 224 + c / 4096 = 224 := by omega
          have hcond2 : 160 ≤ 128 + (c / 64) % 64 ∧ 128 + (c / 64) % 64 ≤ 191 := by omega
          have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
          have hmain : 160 ≤ 128 + (c / 64) % 64 ∧ 128 + (c / 64) % 64 ≤ 191 ∧
              isCont (128 + c % 64) = true := ⟨hcond2.1, hcond2.2, hcont3⟩
          simp [encodeScalar, decodeOne, h1, h2, h3, hfirst224, hb0gt, hnot2, hb0eq, hmain, harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
        · by_cases hfirst237 : c < 53248
          · have hb0ge : 225 ≤ 224 + c / 4096 := by omega
            have hb0le : 224 + c / 4096 ≤ 236 := by omega
            have hnot224 : ¬ (224 + c / 4096 = 224) := by omega
            have hcondSep : (225 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 236) ∨
                (238 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 239) := Or.inl ⟨hb0ge, hb0le⟩
            have hcont1 : isCont (128 + (c / 64) % 64) = true := isCont_128_div64_mod64 c
            have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
            have hmain : isCont (128 + (c / 64) % 64) = true ∧
                isCont (128 + c % 64) = true := ⟨hcont1, hcont3⟩
            simp [encodeScalar, decodeOne, h1, h2, h3, hb0gt, hnot2, hnot224, hcondSep, hmain,
              harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
          · by_cases hfirst237' : c < 57344
            · have hlt : c ≤ 55295 := by omega
              have hb0eq : 224 + c / 4096 = 237 := by omega
              have hnot224 : ¬ (224 + c / 4096 = 224) := by omega
              have hnotSep : ¬ ((225 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 236) ∨
                  (238 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 239)) := by omega
              have hcond2 : 128 ≤ 128 + (c / 64) % 64 ∧ 128 + (c / 64) % 64 ≤ 159 := by omega
              have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
              have hmain : 128 ≤ 128 + (c / 64) % 64 ∧
                  128 + (c / 64) % 64 ≤ 159 ∧ isCont (128 + c % 64) = true :=
                ⟨hcond2.1, hcond2.2, hcont3⟩
              simp [encodeScalar, decodeOne, h1, h2, h3, hfirst224, hfirst237, hb0gt, hnot2, hnot224, hnotSep, hb0eq,
                hmain, harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
            · have hge : 57344 ≤ c := by omega
              have hb0ge : 238 ≤ 224 + c / 4096 := by omega
              have hb0le : 224 + c / 4096 ≤ 239 := by omega
              have hnot224 : ¬ (224 + c / 4096 = 224) := by omega
              have hcondSep : (225 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 236) ∨
                  (238 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 239) := Or.inr ⟨hb0ge, hb0le⟩
              have hnot237 : ¬ (224 + c / 4096 = 237) := by omega
              have hcont1 : isCont (128 + (c / 64) % 64) = true := isCont_128_div64_mod64 c
              have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
              have hmain : isCont (128 + (c / 64) % 64) = true ∧
                  isCont (128 + c % 64) = true := ⟨hcont1, hcont3⟩
              simp [encodeScalar, decodeOne, h1, h2, h3, hfirst224, hfirst237, hfirst237', hb0gt, hnot2, hnot224, hcondSep, hnot237,
                hmain, harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
      · have hge4 : 65536 ≤ c := by omega
        have hle := hc.1
        have harith : c / 262144 * 262144 + (c / 4096) % 64 * 4096 + (c / 64) % 64 * 64 + c % 64 = c := decode4_arith c
        have hb0gt : ¬ (240 + c / 262144 < 128) := by omega
        have hnot2 : ¬ (194 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 223) := by omega
        have hnot224 : ¬ (240 + c / 262144 = 224) := by omega
        have hnotSep : ¬ ((225 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 236) ∨
            (238 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 239)) := by omega
        have hnot237 : ¬ (240 + c / 262144 = 237) := by omega
        have hcont2 : isCont (128 + (c / 4096) % 64) = true := isCont_128_div4096_mod64 c
        have hcont3 : isCont (128 + (c / 64) % 64) = true := isCont_128_div64_mod64 c
        have hcont4 : isCont (128 + c % 64) = true := isCont_128_mod64 c
        by_cases hfirst240 : c < 262144
        · have hb0eq : 240 + c / 262144 = 240 := by omega
          have hcond2 : 144 ≤ 128 + (c / 4096) % 64 ∧ 128 + (c / 4096) % 64 ≤ 191 := by omega
          have hmain : 144 ≤ 128 + (c / 4096) % 64 ∧ 128 + (c / 4096) % 64 ≤ 191 ∧
              isCont (128 + (c / 64) % 64) = true ∧ isCont (128 + c % 64) = true :=
            ⟨hcond2.1, hcond2.2, hcont3, hcont4⟩
          simp [encodeScalar, decodeOne, h1, h2, h3, hfirst240, hb0gt, hnot2, hnot224, hnotSep, hnot237,
            hb0eq, hmain, harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
        · by_cases hfirst244 : c < 1048576
          · have hb0ge : 241 ≤ 240 + c / 262144 := by omega
            have hb0le : 240 + c / 262144 ≤ 243 := by omega
            have hb0ne : ¬ (240 + c / 262144 = 240) := by omega
            have hcond2 : 241 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 243 := ⟨hb0ge, hb0le⟩
            have hmain : isCont (128 + (c / 4096) % 64) = true ∧
                isCont (128 + (c / 64) % 64) = true ∧ isCont (128 + c % 64) = true :=
              ⟨hcont2, hcont3, hcont4⟩
            simp [encodeScalar, decodeOne, h1, h2, h3, hfirst240, hfirst244, hb0gt, hnot2, hnot224, hnotSep, hnot237,
              hb0ne, hcond2, hmain, harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)
          · have hb0eq : 240 + c / 262144 = 244 := by omega
            have hnot240 : ¬ (240 + c / 262144 = 240) := by omega
            have hnot241 : ¬ (241 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 243) := by omega
            have hcond2 : 128 ≤ 128 + (c / 4096) % 64 ∧ 128 + (c / 4096) % 64 ≤ 143 := by omega
            have hmain : 128 ≤ 128 + (c / 4096) % 64 ∧ 128 + (c / 4096) % 64 ≤ 143 ∧
                isCont (128 + (c / 64) % 64) = true ∧ isCont (128 + c % 64) = true :=
              ⟨hcond2.1, hcond2.2, hcont3, hcont4⟩
            simp [encodeScalar, decodeOne, h1, h2, h3, hfirst240, hfirst244, hb0gt, hnot2, hnot224, hnotSep, hnot237,
              hnot240, hnot241, hb0eq, hmain, harith] <;> (first | (rw [decode2_arith c]) | (rw [decode3_arith c]) | (rw [decode3_lo c (by omega)]) | (rw [decode3_mid c (by omega)]) | (rw [decode4_arith c]) | omega)


/-! ### Encoder branch equations and byte-decomposition lemmas -/

theorem encodeScalar_one (c : Nat) (h : c < 128) : encodeScalar c = [c] := by
  simp [encodeScalar, h]

theorem encodeScalar_two (c : Nat) (h1 : ¬ c < 128) (h2 : c < 2048) :
    encodeScalar c = [192 + c / 64, 128 + c % 64] := by
  simp [encodeScalar, h1, h2]

theorem encodeScalar_three (c : Nat) (h1 : ¬ c < 128) (h2 : ¬ c < 2048) (h3 : c < 65536) :
    encodeScalar c = [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64] := by
  simp [encodeScalar, h1, h2, h3]

theorem encodeScalar_four (c : Nat) (h1 : ¬ c < 128) (h2 : ¬ c < 2048) (h3 : ¬ c < 65536) :
    encodeScalar c =
      [240 + c / 262144, 128 + (c / 4096) % 64, 128 + (c / 64) % 64, 128 + c % 64] := by
  simp [encodeScalar, h1, h2, h3]

theorem encodeScalar_of_two_bytes (b0 b1 : Nat)
    (h0a : 194 ≤ b0) (h0b : b0 ≤ 223) (h1a : 128 ≤ b1) (h1b : b1 ≤ 191) :
    encodeScalar ((b0 - 192) * 64 + (b1 - 128)) = [b0, b1] := by
  have hc1 : ¬ ((b0 - 192) * 64 + (b1 - 128)) < 128 := by omega
  have hc2 : (b0 - 192) * 64 + (b1 - 128) < 2048 := by omega
  rw [encodeScalar_two _ hc1 hc2]
  have hdiv : ((b0 - 192) * 64 + (b1 - 128)) / 64 = b0 - 192 := by omega
  have hmod : ((b0 - 192) * 64 + (b1 - 128)) % 64 = b1 - 128 := by omega
  rw [hdiv, hmod]
  simp only [List.cons.injEq, List.nil_eq, and_true]
  constructor <;> omega

theorem encodeScalar_of_three_bytes (b0 b1 b2 : Nat)
    (h0a : 224 ≤ b0) (h0b : b0 ≤ 239)
    (h1a : 128 ≤ b1) (h1b : b1 ≤ 191) (h2a : 128 ≤ b2) (h2b : b2 ≤ 191)
    (h224 : b0 = 224 → 160 ≤ b1) :
    encodeScalar ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)) = [b0, b1, b2] := by
  have hc1 : ¬ ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)) < 128 := by omega
  have hc2 : ¬ ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)) < 2048 := by omega
  have hc3 : (b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128) < 65536 := by omega
  rw [encodeScalar_three _ hc1 hc2 hc3]
  have hd : ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)) / 4096 = b0 - 224 := by omega
  have hm1 : ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)) / 64 % 64 = b1 - 128 := by
    have hdiv : ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)) / 64 =
        (b0 - 224) * 64 + (b1 - 128) := by omega
    rw [hdiv]
    have hm : ((b0 - 224) * 64 + (b1 - 128)) % 64 = b1 - 128 := by omega
    rw [hm]
  have hm2 : ((b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)) % 64 = b2 - 128 := by omega
  rw [hd, hm1, hm2]
  simp only [List.cons.injEq, List.nil_eq, and_true]
  refine ⟨?_, ?_, ?_⟩ <;> omega

theorem encodeScalar_of_four_bytes (b0 b1 b2 b3 : Nat)
    (h0a : 240 ≤ b0) (h0b : b0 ≤ 244)
    (h1a : 128 ≤ b1) (h1b : b1 ≤ 191) (h2a : 128 ≤ b2) (h2b : b2 ≤ 191)
    (h3a : 128 ≤ b3) (h3b : b3 ≤ 191)
    (h240 : b0 = 240 → 144 ≤ b1) (h244 : b0 = 244 → b1 ≤ 143) :
    encodeScalar ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) =
      [b0, b1, b2, b3] := by
  have hc1 : ¬ ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) < 128 := by
    omega
  have hc2 : ¬ ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) < 2048 := by
    omega
  have hc3 : ¬ ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) < 65536 := by
    omega
  rw [encodeScalar_four _ hc1 hc2 hc3]
  have hd : ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) / 262144 =
      b0 - 240 := by omega
  have hm1 : ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) / 4096 % 64 =
      b1 - 128 := by
    have hdiv : ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) / 4096 =
        (b0 - 240) * 64 + (b1 - 128) := by omega
    rw [hdiv]
    have hm : ((b0 - 240) * 64 + (b1 - 128)) % 64 = b1 - 128 := by omega
    rw [hm]
  have hm2 : ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) / 64 % 64 =
      b2 - 128 := by
    have hdiv : ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) / 64 =
        (b0 - 240) * 4096 + (b1 - 128) * 64 + (b2 - 128) := by omega
    rw [hdiv]
    have hm : ((b0 - 240) * 4096 + (b1 - 128) * 64 + (b2 - 128)) % 64 = b2 - 128 := by omega
    rw [hm]
  have hm3 : ((b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)) % 64 =
      b3 - 128 := by omega
  rw [hd, hm1, hm2, hm3]
  simp only [List.cons.injEq, List.nil_eq, and_true]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> omega



/-! ### Decoder soundness: every successful decode is a canonical encoding -/

theorem decodeOne_sound {bs : List Nat} {c : Nat} {rest : List Nat}
    (h : decodeOne bs = some (c, rest)) :
    ValidScalar c ∧ bs = encodeScalar c ++ rest := by
  cases bs with
  | nil => simp [decodeOne] at h
  | cons b0 tail =>
    simp only [decodeOne] at h
    by_cases hb0 : b0 < 128
    · rw [if_pos hb0] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      refine ⟨?_, ?_⟩
      · unfold ValidScalar; constructor <;> omega
      · simp [encodeScalar, hb0]
    · rw [if_neg hb0] at h
      by_cases h2 : 194 ≤ b0 ∧ b0 ≤ 223
      · rw [if_pos h2] at h
        cases tail with
        | nil => simp at h
        | cons b1 r =>
          dsimp only at h
          by_cases hcont : isCont b1 = true
          · rw [if_pos hcont] at h
            simp only [Option.some.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, rfl⟩
            have h1 : 128 ≤ b1 ∧ b1 ≤ 191 := by simpa [isCont] using hcont
            refine ⟨?_, ?_⟩
            · unfold ValidScalar; constructor <;> omega
            · rw [encodeScalar_of_two_bytes b0 b1 h2.1 h2.2 h1.1 h1.2]; rfl
          · rw [if_neg hcont] at h; simp at h
      · rw [if_neg h2] at h
        by_cases h3 : b0 = 224
        · rw [if_pos h3] at h
          cases tail with
          | nil => simp at h
          | cons b1 tail1 =>
            cases tail1 with
            | nil => simp at h
            | cons b2 r =>
              dsimp only at h
              by_cases hcc : (160 ≤ b1 ∧ b1 ≤ 191 ∧ isCont b2 = true)
              · rw [if_pos hcc] at h
                simp only [Option.some.injEq, Prod.mk.injEq] at h
                rcases h with ⟨rfl, rfl⟩
                have hb2 : 128 ≤ b2 ∧ b2 ≤ 191 := by
                  have := hcc.2.2; simpa [isCont] using this
                refine ⟨?_, ?_⟩
                · unfold ValidScalar; constructor <;> omega
                · rw [encodeScalar_of_three_bytes b0 b1 b2 (by omega) (by omega)
                    (by omega) hcc.2.1 hb2.1 hb2.2 (by intro he; exact hcc.1)]; rfl
              · rw [if_neg hcc] at h; simp at h
        · rw [if_neg h3] at h
          by_cases hsep : (225 ≤ b0 ∧ b0 ≤ 236) ∨ (238 ≤ b0 ∧ b0 ≤ 239)
          · rw [if_pos hsep] at h
            cases tail with
            | nil => simp at h
            | cons b1 tail1 =>
              cases tail1 with
              | nil => simp at h
              | cons b2 r =>
                dsimp only at h
                by_cases hcc : isCont b1 = true ∧ isCont b2 = true
                · rw [if_pos hcc] at h
                  simp only [Option.some.injEq, Prod.mk.injEq] at h
                  rcases h with ⟨rfl, rfl⟩
                  have hb1 : 128 ≤ b1 ∧ b1 ≤ 191 := by simpa [isCont] using hcc.1
                  have hb2 : 128 ≤ b2 ∧ b2 ≤ 191 := by simpa [isCont] using hcc.2
                  refine ⟨?_, ?_⟩
                  · unfold ValidScalar
                    constructor
                    · rcases hsep with ⟨h1', h2'⟩ | ⟨h1', h2'⟩ <;> omega
                    · rcases hsep with ⟨h1', h2'⟩ | ⟨h1', h2'⟩ <;> omega
                  · rw [encodeScalar_of_three_bytes b0 b1 b2 (by omega) (by omega)
                      hb1.1 hb1.2 hb2.1 hb2.2 (by intro he; omega)]; rfl
                · rw [if_neg hcc] at h; simp at h
          · rw [if_neg hsep] at h
            by_cases h237 : b0 = 237
            · rw [if_pos h237] at h
              cases tail with
              | nil => simp at h
              | cons b1 tail1 =>
                cases tail1 with
                | nil => simp at h
                | cons b2 r =>
                  dsimp only at h
                  by_cases hcc : (128 ≤ b1 ∧ b1 ≤ 159 ∧ isCont b2 = true)
                  · rw [if_pos hcc] at h
                    simp only [Option.some.injEq, Prod.mk.injEq] at h
                    rcases h with ⟨rfl, rfl⟩
                    have hb2 : 128 ≤ b2 ∧ b2 ≤ 191 := by
                      have := hcc.2.2; simpa [isCont] using this
                    refine ⟨?_, ?_⟩
                    · unfold ValidScalar; constructor <;> omega
                    · rw [encodeScalar_of_three_bytes b0 b1 b2 (by omega) (by omega)
                        hcc.1 (by omega) hb2.1 hb2.2 (by intro he; omega)]; rfl
                  · rw [if_neg hcc] at h; simp at h
            · rw [if_neg h237] at h
              by_cases h240 : b0 = 240
              · rw [if_pos h240] at h
                cases tail with
                | nil => simp at h
                | cons b1 tail1 =>
                  cases tail1 with
                  | nil => simp at h
                  | cons b2 tail2 =>
                    cases tail2 with
                    | nil => simp at h
                    | cons b3 r =>
                      dsimp only at h
                      by_cases hcc : (144 ≤ b1 ∧ b1 ≤ 191 ∧ isCont b2 = true ∧ isCont b3 = true)
                      · rw [if_pos hcc] at h
                        simp only [Option.some.injEq, Prod.mk.injEq] at h
                        rcases h with ⟨rfl, rfl⟩
                        have hb2 : 128 ≤ b2 ∧ b2 ≤ 191 := by simpa [isCont] using hcc.2.2.1
                        have hb3 : 128 ≤ b3 ∧ b3 ≤ 191 := by simpa [isCont] using hcc.2.2.2
                        refine ⟨?_, ?_⟩
                        · unfold ValidScalar; constructor <;> omega
                        · rw [encodeScalar_of_four_bytes b0 b1 b2 b3 (by omega) (by omega)
                            (by omega) hcc.2.1 hb2.1 hb2.2 hb3.1 hb3.2 (by intro he; exact hcc.1)
                            (by intro he; omega)]; rfl
                      · rw [if_neg hcc] at h; simp at h
              · rw [if_neg h240] at h
                by_cases h243 : 241 ≤ b0 ∧ b0 ≤ 243
                · rw [if_pos h243] at h
                  cases tail with
                  | nil => simp at h
                  | cons b1 tail1 =>
                    cases tail1 with
                    | nil => simp at h
                    | cons b2 tail2 =>
                      cases tail2 with
                      | nil => simp at h
                      | cons b3 r =>
                        dsimp only at h
                        by_cases hcc : isCont b1 = true ∧ isCont b2 = true ∧ isCont b3 = true
                        · rw [if_pos hcc] at h
                          simp only [Option.some.injEq, Prod.mk.injEq] at h
                          rcases h with ⟨rfl, rfl⟩
                          have hb1 : 128 ≤ b1 ∧ b1 ≤ 191 := by simpa [isCont] using hcc.1
                          have hb2 : 128 ≤ b2 ∧ b2 ≤ 191 := by simpa [isCont] using hcc.2.1
                          have hb3 : 128 ≤ b3 ∧ b3 ≤ 191 := by simpa [isCont] using hcc.2.2
                          refine ⟨?_, ?_⟩
                          · unfold ValidScalar; constructor <;> omega
                          · rw [encodeScalar_of_four_bytes b0 b1 b2 b3 (by omega) (by omega)
                              hb1.1 hb1.2 hb2.1 hb2.2 hb3.1 hb3.2 (by intro he; omega)
                              (by intro he; omega)]; rfl
                        · rw [if_neg hcc] at h; simp at h
                · rw [if_neg h243] at h
                  by_cases h244 : b0 = 244
                  · rw [if_pos h244] at h
                    cases tail with
                    | nil => simp at h
                    | cons b1 tail1 =>
                      cases tail1 with
                      | nil => simp at h
                      | cons b2 tail2 =>
                        cases tail2 with
                        | nil => simp at h
                        | cons b3 r =>
                          dsimp only at h
                          by_cases hcc : (128 ≤ b1 ∧ b1 ≤ 143 ∧ isCont b2 = true ∧ isCont b3 = true)
                          · rw [if_pos hcc] at h
                            simp only [Option.some.injEq, Prod.mk.injEq] at h
                            rcases h with ⟨rfl, rfl⟩
                            have hb2 : 128 ≤ b2 ∧ b2 ≤ 191 := by simpa [isCont] using hcc.2.2.1
                            have hb3 : 128 ≤ b3 ∧ b3 ≤ 191 := by simpa [isCont] using hcc.2.2.2
                            refine ⟨?_, ?_⟩
                            · unfold ValidScalar; constructor <;> omega
                            · rw [encodeScalar_of_four_bytes b0 b1 b2 b3 (by omega) (by omega)
                                hcc.1 (by omega) hb2.1 hb2.2 hb3.1 hb3.2 (by intro he; omega)
                                (by intro he; exact hcc.2.1)]; rfl
                          · rw [if_neg hcc] at h; simp at h
                  · rw [if_neg h244] at h; simp at h


/-- Tight decoder contract: `decodeOne` succeeds on `bs` with result `(c, rest)`
    iff `c` is a Unicode scalar value and `bs` is the canonical UTF-8 encoding
    of `c` followed by `rest`. -/
theorem decodeOne_eq_some_iff {bs : List Nat} {c : Nat} {rest : List Nat} :
    decodeOne bs = some (c, rest) ↔ ValidScalar c ∧ bs = encodeScalar c ++ rest := by
  constructor
  · exact decodeOne_sound
  · rintro ⟨hc, rfl⟩
    exact decodeOne_encodeScalar c hc rest


theorem validUTF8_encodeScalar (c : Nat) (hc : ValidScalar c) (rest : List Nat) :
    validUTF8 (encodeScalar c ++ rest) = validUTF8 rest := by
  unfold ValidScalar at hc
  have hdiv1 : (c / 64) / 64 = c / 4096 := by rw [Nat.div_div_eq_div_mul]
  have hdiv2 : (c / 4096) / 64 = c / 262144 := by rw [Nat.div_div_eq_div_mul]
  have hm1 := Nat.mod_lt c (show 0 < 64 by decide)
  have hm2 := Nat.mod_lt (c / 64) (show 0 < 64 by decide)
  have hm3 := Nat.mod_lt (c / 4096) (show 0 < 64 by decide)
  have hd1 : 64 * (c / 64) + c % 64 = c := Nat.div_add_mod c 64
  have hd2 : 64 * (c / 4096) + (c / 64) % 64 = c / 64 := by
    have h := Nat.div_add_mod (c / 64) 64
    rw [hdiv1] at h
    exact h
  have hd3 : 64 * (c / 262144) + (c / 4096) % 64 = c / 4096 := by
    have h := Nat.div_add_mod (c / 4096) 64
    rw [hdiv2] at h
    exact h
  by_cases h1 : c < 128
  · rw [encodeScalar_one c h1, validUTF8.eq_def]
    simp [h1]
  · by_cases h2 : c < 2048
    · have hb0gt : ¬ (192 + c / 64 < 128) := by omega
      have hb0 : 194 ≤ 192 + c / 64 ∧ 192 + c / 64 ≤ 223 := by omega
      have hcont : isCont (128 + c % 64) = true := isCont_128_mod64 c
      simp [encodeScalar, validUTF8, h1, h2, hb0gt, hb0, hcont]
    · by_cases h3 : c < 65536
      · have hb0gt : ¬ (224 + c / 4096 < 128) := by omega
        have hnot2 : ¬ (194 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 223) := by omega
        by_cases hfirst224 : c < 4096
        · have hb0eq : 224 + c / 4096 = 224 := by omega
          have hcond2 : 160 ≤ 128 + (c / 64) % 64 ∧ 128 + (c / 64) % 64 ≤ 191 := by omega
          have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
          simp [encodeScalar, validUTF8, h1, h2, h3, hfirst224, hb0gt, hnot2, hb0eq, hcond2, hcont3]
        · by_cases hfirst237 : c < 53248
          · have hb0ge : 225 ≤ 224 + c / 4096 := by omega
            have hb0le : 224 + c / 4096 ≤ 236 := by omega
            have hnot224 : ¬ (224 + c / 4096 = 224) := by omega
            have hcondSep : (225 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 236) ∨
                (238 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 239) := Or.inl ⟨hb0ge, hb0le⟩
            have hcont1 : isCont (128 + (c / 64) % 64) = true := isCont_128_div64_mod64 c
            have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
            simp [encodeScalar, validUTF8, h1, h2, h3, hfirst224, hfirst237, hb0gt, hnot2, hnot224,
              hcondSep, hcont1, hcont3]
          · by_cases hfirst237' : c < 57344
            · have hb0eq : 224 + c / 4096 = 237 := by omega
              have hnot224 : ¬ (224 + c / 4096 = 224) := by omega
              have hnotSep : ¬ ((225 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 236) ∨
                  (238 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 239)) := by omega
              have hcond2 : 128 ≤ 128 + (c / 64) % 64 ∧ 128 + (c / 64) % 64 ≤ 159 := by omega
              have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
              simp [encodeScalar, validUTF8, h1, h2, h3, hfirst224, hfirst237, hfirst237', hb0gt, hnot2,
                hnot224, hnotSep, hb0eq, hcond2, hcont3]
            · have hb0ge : 238 ≤ 224 + c / 4096 := by omega
              have hb0le : 224 + c / 4096 ≤ 239 := by omega
              have hnot224 : ¬ (224 + c / 4096 = 224) := by omega
              have hcondSep : (225 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 236) ∨
                  (238 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 239) := Or.inr ⟨hb0ge, hb0le⟩
              have hnot237 : ¬ (224 + c / 4096 = 237) := by omega
              have hcont1 : isCont (128 + (c / 64) % 64) = true := isCont_128_div64_mod64 c
              have hcont3 : isCont (128 + c % 64) = true := isCont_128_mod64 c
              simp [encodeScalar, validUTF8, h1, h2, h3, hfirst224, hfirst237, hfirst237', hb0gt, hnot2,
                hnot224, hcondSep, hnot237, hcont1, hcont3]
      · have hge4 : 65536 ≤ c := by omega
        have hle := hc.1
        have hb0gt : ¬ (240 + c / 262144 < 128) := by omega
        have hnot2 : ¬ (194 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 223) := by omega
        have hnot224 : ¬ (240 + c / 262144 = 224) := by omega
        have hnotSep : ¬ ((225 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 236) ∨
            (238 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 239)) := by omega
        have hnot237 : ¬ (240 + c / 262144 = 237) := by omega
        have hcont2 : isCont (128 + (c / 4096) % 64) = true := isCont_128_div4096_mod64 c
        have hcont3 : isCont (128 + (c / 64) % 64) = true := isCont_128_div64_mod64 c
        have hcont4 : isCont (128 + c % 64) = true := isCont_128_mod64 c
        by_cases hfirst240 : c < 262144
        · have hb0eq : 240 + c / 262144 = 240 := by omega
          have hcond2 : 144 ≤ 128 + (c / 4096) % 64 ∧ 128 + (c / 4096) % 64 ≤ 191 := by omega
          simp [encodeScalar, validUTF8, h1, h2, h3, hfirst240, hb0gt, hnot2, hnot224, hnotSep, hnot237,
            hb0eq, hcond2, hcont3, hcont4]
        · by_cases hfirst244 : c < 1048576
          · have hb0ge : 241 ≤ 240 + c / 262144 := by omega
            have hb0le : 240 + c / 262144 ≤ 243 := by omega
            have hb0ne : ¬ (240 + c / 262144 = 240) := by omega
            have hcond2 : 241 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 243 := ⟨hb0ge, hb0le⟩
            simp [encodeScalar, validUTF8, h1, h2, h3, hfirst240, hfirst244, hb0gt, hnot2, hnot224,
              hnotSep, hnot237, hb0ne, hcond2, hcont2, hcont3, hcont4]
          · have hb0eq : 240 + c / 262144 = 244 := by omega
            have hnot240 : ¬ (240 + c / 262144 = 240) := by omega
            have hnot241 : ¬ (241 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 243) := by omega
            have hcond2 : 128 ≤ 128 + (c / 4096) % 64 ∧ 128 + (c / 4096) % 64 ≤ 143 := by omega
            simp [encodeScalar, validUTF8, h1, h2, h3, hfirst240, hfirst244, hb0gt, hnot2, hnot224,
              hnotSep, hnot237, hnot240, hnot241, hb0eq, hcond2, hcont3, hcont4]


/-- A concatenation of canonical scalar encodings leaves the validator result
    unchanged (`validUTF8_encodeScalar` iterated over the scalar list). -/
theorem validUTF8_flatMap_append (cs : List Nat) (h : ∀ c ∈ cs, ValidScalar c)
    (rest : List Nat) :
    validUTF8 (cs.flatMap encodeScalar ++ rest) = validUTF8 rest := by
  induction cs with
  | nil => rfl
  | cons c cs ih =>
    simp only [List.flatMap_cons, List.append_assoc]
    rw [validUTF8_encodeScalar c (h c (by simp)) (cs.flatMap encodeScalar ++ rest)]
    exact ih (fun x hx => h x (by simp [hx]))

/-- Every list of valid scalars encodes to a byte sequence accepted by the
    validator. -/
theorem validUTF8_flatMap (cs : List Nat) (h : ∀ c ∈ cs, ValidScalar c) :
    validUTF8 (cs.flatMap encodeScalar) = true := by
  have := validUTF8_flatMap_append cs h []
  simpa [List.append_nil, validUTF8.eq_1] using this

/-! ### Rejection theorems for malformed UTF-8 -/

/-- Bytes `0x80..0xC1` cannot start a well-formed sequence: they are either
    stray continuation bytes (`0x80..0xBF`) or overlong two-byte leads
    (`0xC0`, `0xC1`). -/
theorem validUTF8_rejects_bad_lead (b0 : Nat) (rest : List Nat)
    (hlo : 128 ≤ b0) (hhi : b0 ≤ 193) :
    validUTF8 (b0 :: rest) = false := by
  rw [validUTF8.eq_def]
  simp only [show ¬ (b0 < 128) by omega, show ¬ (194 ≤ b0 ∧ b0 ≤ 223) by omega,
    show ¬ (b0 = 224) by omega, show ¬ ((225 ≤ b0 ∧ b0 ≤ 236) ∨ (238 ≤ b0 ∧ b0 ≤ 239)) by omega,
    show ¬ (b0 = 237) by omega, show ¬ (b0 = 240) by omega,
    show ¬ (241 ≤ b0 ∧ b0 ≤ 243) by omega, show ¬ (b0 = 244) by omega]
  rfl

/-- Leading bytes `0xF5..0xFF` are outside the Unicode scalar range. -/
theorem validUTF8_rejects_high_lead (b0 : Nat) (rest : List Nat)
    (hlo : 245 ≤ b0) : validUTF8 (b0 :: rest) = false := by
  rw [validUTF8.eq_def]
  simp only [show ¬ (b0 < 128) by omega, show ¬ (194 ≤ b0 ∧ b0 ≤ 223) by omega,
    show ¬ (b0 = 224) by omega, show ¬ ((225 ≤ b0 ∧ b0 ≤ 236) ∨ (238 ≤ b0 ∧ b0 ≤ 239)) by omega,
    show ¬ (b0 = 237) by omega, show ¬ (b0 = 240) by omega,
    show ¬ (241 ≤ b0 ∧ b0 ≤ 243) by omega, show ¬ (b0 = 244) by omega]
  rfl

/-- A two-byte lead followed by a byte outside `0x80..0xBF` is rejected. -/
theorem validUTF8_rejects_bad_continuation (b0 b1 : Nat) (rest : List Nat)
    (h0a : 194 ≤ b0) (h0b : b0 ≤ 223)
    (h1 : ¬ (128 ≤ b1 ∧ b1 ≤ 191)) : validUTF8 (b0 :: b1 :: rest) = false := by
  have hc : isCont b1 = false := by
    unfold isCont
    exact decide_eq_false_iff_not.mpr h1
  rw [validUTF8.eq_def]
  simp only [show ¬ (b0 < 128) by omega, show (194 ≤ b0 ∧ b0 ≤ 223) by omega,
    show ¬ (b0 = 224) by omega]
  simp [hc]

/-- Overlong three-byte form: `0xE0` with a second byte in `0x80..0x9F`. -/
theorem validUTF8_rejects_overlong_224 (b1 b2 : Nat) (rest : List Nat)
    (h1a : 128 ≤ b1) (h1b : b1 ≤ 159) :
    validUTF8 (224 :: b1 :: b2 :: rest) = false := by
  rw [validUTF8.eq_def]
  simp only [show ¬ (224 < 128) by omega, show ¬ (194 ≤ 224 ∧ 224 ≤ 223) by omega,
    show (224 = 224) by omega]
  have hnot : ¬ (160 ≤ b1 ∧ b1 ≤ 191) := by omega
  simp [hnot]

/-- UTF-16 surrogate encodings: `0xED` with a second byte in `0xA0..0xBF`. -/
theorem validUTF8_rejects_surrogate (b1 b2 : Nat) (rest : List Nat)
    (h1a : 160 ≤ b1) (h1b : b1 ≤ 191) :
    validUTF8 (237 :: b1 :: b2 :: rest) = false := by
  rw [validUTF8.eq_def]
  simp only [show ¬ (237 < 128) by omega, show ¬ (194 ≤ 237 ∧ 237 ≤ 223) by omega,
    show ¬ (237 = 224) by omega,
    show ¬ ((225 ≤ 237 ∧ 237 ≤ 236) ∨ (238 ≤ 237 ∧ 237 ≤ 239)) by omega,
    show (237 = 237) by omega]
  have hnot : ¬ (128 ≤ b1 ∧ b1 ≤ 159) := by omega
  simp [hnot]

/-- Overlong four-byte form: `0xF0` with a second byte in `0x80..0x8F`. -/
theorem validUTF8_rejects_overlong_240 (b1 b2 b3 : Nat) (rest : List Nat)
    (h1a : 128 ≤ b1) (h1b : b1 ≤ 143) :
    validUTF8 (240 :: b1 :: b2 :: b3 :: rest) = false := by
  rw [validUTF8.eq_def]
  simp only [show ¬ (240 < 128) by omega, show ¬ (194 ≤ 240 ∧ 240 ≤ 223) by omega,
    show ¬ (240 = 224) by omega,
    show ¬ ((225 ≤ 240 ∧ 240 ≤ 236) ∨ (238 ≤ 240 ∧ 240 ≤ 239)) by omega,
    show ¬ (240 = 237) by omega, show (240 = 240) by omega]
  have hnot : ¬ (144 ≤ b1 ∧ b1 ≤ 191) := by omega
  simp [hnot]

/-- Code points above `U+10FFFF`: `0xF4` with a second byte in `0x90..0xBF`. -/
theorem validUTF8_rejects_above_max (b1 b2 b3 : Nat) (rest : List Nat)
    (h1a : 144 ≤ b1) (h1b : b1 ≤ 191) :
    validUTF8 (244 :: b1 :: b2 :: b3 :: rest) = false := by
  rw [validUTF8.eq_def]
  simp only [show ¬ (244 < 128) by omega, show ¬ (194 ≤ 244 ∧ 244 ≤ 223) by omega,
    show ¬ (244 = 224) by omega,
    show ¬ ((225 ≤ 244 ∧ 244 ≤ 236) ∨ (238 ≤ 244 ∧ 244 ≤ 239)) by omega,
    show ¬ (244 = 237) by omega, show ¬ (244 = 240) by omega,
    show ¬ (241 ≤ 244 ∧ 244 ≤ 243) by omega, show (244 = 244) by omega]
  have hnot : ¬ (128 ≤ b1 ∧ b1 ≤ 143) := by omega
  simp [hnot]

/-! ### Concrete checked examples (kernel reduction, no extra axioms) -/

example : validUTF8 [0xC0, 0xAF] = false := by decide
example : validUTF8 [0xED, 0xA0, 0x80] = false := by decide
example : validUTF8 [0xF4, 0x90, 0x80, 0x80] = false := by decide
example : validUTF8 [0xE2, 0x82] = false := by decide
example : validUTF8 [0xE2, 0x82, 0xAC] = true := by decide
example : decodeOne [0xE2, 0x82, 0xAC] = some (0x20AC, []) := by decide
example : decodeOne [0xE2, 0x82, 0xAC, 0x41] = some (0x20AC, [0x41]) := by decide


/-! ### Whole-input validator completeness and uniqueness -/

theorem validUTF8_step (b0 : Nat) (rest : List Nat)
    (h : validUTF8 (b0 :: rest) = true) :
    ∃ c r, decodeOne (b0 :: rest) = some (c, r) ∧ validUTF8 r = true := by
  rw [validUTF8.eq_def] at h
  dsimp only at h
  by_cases h0 : b0 < 128
  · rw [if_pos h0] at h
    exact ⟨b0, rest, by simp [decodeOne, h0], h⟩
  · rw [if_neg h0] at h
    by_cases h2 : 194 ≤ b0 ∧ b0 ≤ 223
    · rw [if_pos h2] at h
      cases rest with
      | nil => simp at h
      | cons b1 r =>
        by_cases hc : isCont b1 = true
        · simp only [hc, Bool.true_and] at h
          exact ⟨(b0 - 192) * 64 + (b1 - 128), r,
            by simp [decodeOne, h0, h2, hc], h⟩
        · simp [hc] at h
    · rw [if_neg h2] at h
      by_cases h3 : b0 = 224
      · rw [if_pos h3] at h
        cases rest with
        | nil => simp at h
        | cons b1 tail =>
          cases tail with
          | nil => simp at h
          | cons b2 r =>
            simp only [Bool.and_eq_true] at h
            rcases h with ⟨⟨hb1, hb2⟩, hv⟩
            have h121 : 160 ≤ b1 ∧ b1 ≤ 191 := by simpa using hb1
            exact ⟨(b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128), r,
              by simp [decodeOne, h0, h2, h3, h121, hb2], hv⟩
      · rw [if_neg h3] at h
        by_cases h4 : (225 ≤ b0 ∧ b0 ≤ 236) ∨ (238 ≤ b0 ∧ b0 ≤ 239)
        · rw [if_pos h4] at h
          cases rest with
          | nil => simp at h
          | cons b1 tail =>
            cases tail with
            | nil => simp at h
            | cons b2 r =>
              simp only [Bool.and_eq_true] at h
              rcases h with ⟨⟨hb1, hb2⟩, hv⟩
              exact ⟨(b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128), r,
                by simp [decodeOne, h0, h2, h3, h4, hb1, hb2], hv⟩
        · rw [if_neg h4] at h
          by_cases h5 : b0 = 237
          · rw [if_pos h5] at h
            cases rest with
            | nil => simp at h
            | cons b1 tail =>
              cases tail with
              | nil => simp at h
              | cons b2 r =>
                simp only [Bool.and_eq_true] at h
                rcases h with ⟨⟨hb1, hb2⟩, hv⟩
                have h11 : 128 ≤ b1 ∧ b1 ≤ 159 := by simpa using hb1
                exact ⟨(b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128), r,
                  by simp [decodeOne, h0, h2, h3, h4, h5, h11, hb2], hv⟩
          · rw [if_neg h5] at h
            by_cases h6 : b0 = 240
            · rw [if_pos h6] at h
              cases rest with
              | nil => simp at h
              | cons b1 tail =>
                cases tail with
                | nil => simp at h
                | cons b2 tail2 =>
                  cases tail2 with
                  | nil => simp at h
                  | cons b3 r =>
                    simp only [Bool.and_eq_true] at h
                    rcases h with ⟨⟨⟨hb1, hb2⟩, hb3⟩, hv⟩
                    have h11 : 144 ≤ b1 ∧ b1 ≤ 191 := by simpa using hb1
                    exact ⟨(b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128), r,
                      by simp [decodeOne, h0, h2, h3, h4, h5, h6, h11, hb2, hb3], hv⟩
            · rw [if_neg h6] at h
              by_cases h7 : 241 ≤ b0 ∧ b0 ≤ 243
              · rw [if_pos h7] at h
                cases rest with
                | nil => simp at h
                | cons b1 tail =>
                  cases tail with
                  | nil => simp at h
                  | cons b2 tail2 =>
                    cases tail2 with
                    | nil => simp at h
                    | cons b3 r =>
                      simp only [Bool.and_eq_true] at h
                      rcases h with ⟨⟨⟨hb1, hb2⟩, hb3⟩, hv⟩
                      exact ⟨(b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128), r,
                        by simp [decodeOne, h0, h2, h3, h4, h5, h6, h7, hb1, hb2, hb3], hv⟩
              · rw [if_neg h7] at h
                by_cases h8 : b0 = 244
                · rw [if_pos h8] at h
                  cases rest with
                  | nil => simp at h
                  | cons b1 tail =>
                    cases tail with
                    | nil => simp at h
                    | cons b2 tail2 =>
                      cases tail2 with
                      | nil => simp at h
                      | cons b3 r =>
                        simp only [Bool.and_eq_true] at h
                        rcases h with ⟨⟨⟨hb1, hb2⟩, hb3⟩, hv⟩
                        have h11 : 128 ≤ b1 ∧ b1 ≤ 143 := by simpa using hb1
                        exact ⟨(b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128), r,
                          by simp [decodeOne, h0, h2, h3, h4, h5, h6, h7, h8, h11, hb2, hb3], hv⟩
                · rw [if_neg h8] at h
                  simp at h

theorem validUTF8_cons_of_decode (b0 : Nat) (rest : List Nat) (c : Nat) (r : List Nat)
    (hd : decodeOne (b0 :: rest) = some (c, r)) (hv : validUTF8 r = true) :
    validUTF8 (b0 :: rest) = true := by
  have hs := decodeOne_sound hd
  rcases hs with ⟨hvalid, hbs⟩
  rw [hbs, validUTF8_encodeScalar c hvalid r]
  exact hv

theorem validUTF8_decodesAll (bs : List Nat) (h : validUTF8 bs = true) :
    ∃ cs, DecodesAll bs cs := by
  have H : ∀ n, ∀ (bs : List Nat), bs.length = n → validUTF8 bs = true →
      ∃ cs, DecodesAll bs cs := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro bs hlen hv
      cases bs with
      | nil => exact ⟨[], DecodesAll.nil⟩
      | cons b0 rest =>
        obtain ⟨c, r, hd, hvrest⟩ := validUTF8_step b0 rest hv
        have hlt : r.length < n := by
          have hs := decodeOne_sound hd
          have hbs := hs.2
          have hlen' : (b0 :: rest).length = n := hlen
          rw [hbs] at hlen'
          have hpos : (encodeScalar c).length > 0 := by
            have hlen := encodedLength_encodeScalar c
            have : encodedLength c > 0 := by
              unfold encodedLength
              split
              · omega
              · split
                · omega
                · split
                  · omega
                  · omega
            omega
          simp only [List.length_append] at hlen'
          omega
        obtain ⟨cs, hcs⟩ := ih r.length hlt r rfl hvrest
        exact ⟨c :: cs, DecodesAll.cons hd hcs⟩
  exact H bs.length bs rfl h

theorem decodeOne_det (bs : List Nat) (c c' : Nat) (l l' : List Nat)
    (h1 : decodeOne bs = some (c, l)) (h2 : decodeOne bs = some (c', l')) :
    c = c' ∧ l = l' := by
  rw [h1] at h2
  simp only [Option.some.injEq, Prod.mk.injEq] at h2
  exact ⟨h2.1, h2.2⟩

theorem decodesAll_det (bs : List Nat) (cs ds : List Nat)
    (h1 : DecodesAll bs cs) (h2 : DecodesAll bs ds) : cs = ds := by
  induction h1 generalizing ds with
  | nil =>
    cases h2 with
    | nil => rfl
    | cons hd hrest => exact absurd hd (by simp [decodeOne])
  | cons hd hrest ih =>
    rename_i bs0 c r cs0
    cases h2 with
    | nil => exact absurd hd (by simp [decodeOne])
    | cons hd2 hrest2 =>
      have hdet := decodeOne_det bs0 c _ r _ hd hd2
      rcases hdet with ⟨hc, hr⟩
      subst hc; subst hr
      exact congrArg (c :: ·) (ih _ hrest2)

theorem decodesAll_valid (bs cs : List Nat) (h : DecodesAll bs cs) :
    ∀ c ∈ cs, ValidScalar c := by
  induction h with
  | nil => intro c hc; simp at hc
  | cons hd hrest ih =>
    intro x hx
    simp only [List.mem_cons] at hx
    rcases hx with rfl | hx
    · exact (decodeOne_sound hd).1
    · exact ih x hx

theorem decodesAll_validUTF8 (bs cs : List Nat) (h : DecodesAll bs cs) :
    validUTF8 bs = true := by
  induction h with
  | nil => simp [validUTF8]
  | cons hd hrest ih =>
    rename_i bs0 c r cs0
    have hs := decodeOne_sound hd
    rcases hs with ⟨hvalid, hbs⟩
    rw [hbs, validUTF8_encodeScalar c hvalid r]
    exact ih

/-- Main UTF-8 validator contract: `validUTF8 bs = true` iff `bs` parses as
    a unique sequence of Unicode scalars via the strict `decodeOne` decoder
    (every decoded scalar is valid and `bs` is exactly the concatenation of
    its canonical encodings). -/
theorem validUTF8_iff_decodesAll (bs : List Nat) :
    validUTF8 bs = true ↔ ∃ cs, DecodesAll bs cs := by
  constructor
  · exact validUTF8_decodesAll bs
  · rintro ⟨cs, hcs⟩
    exact decodesAll_validUTF8 bs cs hcs

theorem decodesAll_unique (bs cs ds : List Nat)
    (h1 : DecodesAll bs cs) (h2 : DecodesAll bs ds) : cs = ds :=
  decodesAll_det bs cs ds h1 h2


/-! ### Whole-buffer decoding, scalar counting and byte length -/

theorem encodedLength_pos (c : Nat) : 0 < encodedLength c := by
  unfold encodedLength
  split
  · omega
  · split
    · omega
    · split
      · omega
      · omega

theorem encodeScalar_length_pos (c : Nat) : 0 < (encodeScalar c).length := by
  rw [encodedLength_encodeScalar]
  exact encodedLength_pos c

/-- Canonical UTF-8 concatenation of a scalar list (`utf8` encoders used by
    `utf8_to_valid_string` / `utf8_decode_all`). -/
def encodeScalars (cs : List Nat) : List Nat :=
  cs.flatMap encodeScalar

theorem encodeScalars_length (cs : List Nat) :
    (encodeScalars cs).length = (cs.map encodedLength).sum := by
  induction cs with
  | nil => rfl
  | cons c rest ih =>
    change (encodeScalar c ++ encodeScalars rest).length =
      encodedLength c + (List.map encodedLength rest).sum
    rw [List.length_append, encodedLength_encodeScalar, ih]

/-- Fuel-bounded strict whole-input decoder (`utf8_decode_all`). -/
def decodeAllFuel : Nat → List Nat → Option (List Nat)
  | _, [] => some []
  | 0, _ :: _ => none
  | n + 1, bs =>
      match decodeOne bs with
      | some (c, r) =>
          match decodeAllFuel n r with
          | some cs => some (c :: cs)
          | none => none
      | none => none

def decodeAll (bs : List Nat) : Option (List Nat) :=
  decodeAllFuel bs.length bs

theorem decodeAllFuel_sound (n : Nat) :
    ∀ (bs cs : List Nat), decodeAllFuel n bs = some cs → DecodesAll bs cs := by
  induction n with
  | zero =>
    intro bs cs h
    cases bs with
    | nil =>
      simp only [decodeAllFuel, Option.some.injEq] at h
      subst h
      exact DecodesAll.nil
    | cons b rest =>
      simp only [decodeAllFuel] at h
      cases h
  | succ n ih =>
    intro bs cs h
    cases bs with
    | nil =>
      simp only [decodeAllFuel, Option.some.injEq] at h
      subst h
      exact DecodesAll.nil
    | cons b rest =>
      simp only [decodeAllFuel] at h
      cases hd : decodeOne (b :: rest) with
      | none => rw [hd] at h; simp at h
      | some p =>
        rcases p with ⟨c, r⟩
        rw [hd] at h
        simp only at h
        cases hr : decodeAllFuel n r with
        | none => rw [hr] at h; simp at h
        | some cs' =>
          rw [hr] at h
          simp only [Option.some.injEq] at h
          subst h
          exact DecodesAll.cons hd (ih r cs' hr)

theorem decodesAll_length_le (bs cs : List Nat) (h : DecodesAll bs cs) :
    cs.length ≤ bs.length := by
  induction h with
  | nil => simp
  | @cons bs c r cs hd hrest ih =>
    have hs := decodeOne_sound hd
    rw [hs.2]
    have hpos := encodeScalar_length_pos c
    simp only [List.length_append, List.length_cons]
    omega

theorem decodeAllFuel_complete (bs cs : List Nat) (h : DecodesAll bs cs) :
    ∀ n : Nat, bs.length ≤ n → decodeAllFuel n bs = some cs := by
  induction h with
  | nil =>
    intro n _
    cases n <;> rfl
  | @cons bs c r cs hd hrest ih =>
    intro n hlen
    cases n with
    | zero =>
      have : bs.length = 0 := by omega
      exact absurd this (by
        have hs := decodeOne_sound hd
        rw [hs.2]
        have hpos := encodeScalar_length_pos c
        simp only [List.length_append]
        omega)
    | succ m =>
      have hs := decodeOne_sound hd
      have hrlen : r.length ≤ m := by
        have hbs := hs.2
        rw [hbs] at hlen
        simp only [List.length_append] at hlen
        have hpos := encodeScalar_length_pos c
        omega
      cases bs with
      | nil => simp [decodeOne] at hd
      | cons b rest =>
        change (match decodeOne (b :: rest) with
          | some (c', r') =>
              match decodeAllFuel m r' with
              | some cs' => some (c' :: cs')
              | none => none
          | none => none) = some (c :: cs)
        rw [hd]
        dsimp only
        rw [ih m hrlen]

theorem decodeAll_eq_some_iff (bs cs : List Nat) :
    decodeAll bs = some cs ↔ DecodesAll bs cs := by
  constructor
  · intro h
    exact decodeAllFuel_sound bs.length bs cs h
  · intro h
    exact decodeAllFuel_complete bs cs h bs.length (Nat.le_refl _)

theorem decodeAll_encodeScalars (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    decodeAll (encodeScalars cs) = some cs := by
  apply (decodeAll_eq_some_iff (encodeScalars cs) cs).mpr
  induction cs with
  | nil => exact DecodesAll.nil
  | cons c rest ih =>
    have hc : ValidScalar c := h c (by simp)
    have hrest : ∀ x ∈ rest, ValidScalar x := by
      intro x hx; exact h x (by simp [hx])
    unfold encodeScalars
    rw [List.flatMap_cons]
    have hd : decodeOne (encodeScalar c ++ rest.flatMap encodeScalar) =
        some (c, rest.flatMap encodeScalar) := decodeOne_encodeScalar c hc _
    exact DecodesAll.cons hd (ih hrest)

theorem validUTF8_encodeScalars (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    validUTF8 (encodeScalars cs) = true := by
  unfold encodeScalars
  exact validUTF8_flatMap cs h

/-- Strict scalar count of a byte buffer: `some n` iff the buffer decodes to
    `n` scalars. -/
def scalarCount? (bs : List Nat) : Option Nat :=
  match decodeAll bs with
  | some cs => some cs.length
  | none => none

theorem scalarCount?_encodeScalars (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    scalarCount? (encodeScalars cs) = some cs.length := by
  unfold scalarCount?
  rw [decodeAll_encodeScalars cs h]
theorem scalarCount?_eq_some_iff (bs : List Nat) (n : Nat) :
    scalarCount? bs = some n ↔ ∃ cs, DecodesAll bs cs ∧ cs.length = n := by
  unfold scalarCount?
  cases h : decodeAll bs with
  | none =>
    dsimp only
    constructor
    · intro hsome
      cases hsome
    · rintro ⟨cs, hcs, _⟩
      have hd : decodeAll bs = some cs := (decodeAll_eq_some_iff bs cs).mpr hcs
      rw [h] at hd
      cases hd
  | some cs =>
    dsimp only
    constructor
    · intro hsome
      simp only [Option.some.injEq] at hsome
      exact ⟨cs, (decodeAll_eq_some_iff bs cs).mp h, hsome⟩
    · rintro ⟨ds, hds, hlen⟩
      have hd : decodeAll bs = some ds := (decodeAll_eq_some_iff bs ds).mpr hds
      rw [h] at hd
      simp only [Option.some.injEq] at hd
      rw [hd, hlen]

theorem scalarCount?_concrete_ascii_latin_euro :
    scalarCount? [65, 194, 169, 226, 130, 172] = some 3 := by decide

theorem scalarCount?_concrete_invalid :
    scalarCount? [255] = none := by decide


/-- UTF-8 encoded byte length of a scalar list (`utf8_byte_length`). -/
def byteLength : List Nat → Nat
  | [] => 0
  | c :: cs => encodedLength c + byteLength cs

theorem byteLength_append (xs ys : List Nat) :
    byteLength (xs ++ ys) = byteLength xs + byteLength ys := by
  induction xs with
  | nil => simp [byteLength]
  | cons c xs ih =>
    simp only [List.cons_append, byteLength, ih]
    omega

theorem byteLength_eq_encodeScalars_length (cs : List Nat) :
    byteLength cs = (encodeScalars cs).length := by
  induction cs with
  | nil => rfl
  | cons c rest ih =>
    change encodedLength c + byteLength rest =
      (encodeScalar c ++ encodeScalars rest).length
    rw [List.length_append, encodedLength_encodeScalar, ih]

theorem byteLength_le_four_mul (cs : List Nat) :
    byteLength cs ≤ 4 * cs.length := by
  induction cs with
  | nil => simp [byteLength]
  | cons c rest ih =>
    simp only [byteLength, List.length_cons]
    have hle : encodedLength c ≤ 4 := by
      unfold encodedLength
      by_cases h1 : c < 128
      · rw [if_pos h1]; omega
      · rw [if_neg h1]
        by_cases h2 : c < 2048
        · rw [if_pos h2]; omega
        · rw [if_neg h2]
          by_cases h3 : c < 65536
          · rw [if_pos h3]; omega
          · rw [if_neg h3]; omega
    omega


end XDesign.Stdlib.Utf8
