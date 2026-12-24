/-
  XDesign.Stdlib.Serialization
  ----------------------------
  Lean 4 models and proofs for X's serialization/encoding standard library:

  * `stdlib/core/encoding/base32.x`   (Base32 encode/decode, RFC 4648)
  * `stdlib/core/encoding/ascii85.x`  (Ascii85 / Adobe Base85)
  * `stdlib/core/encoding/pem.x`      (PEM block encode/decode)
  * `stdlib/core/data/csv.x`          (RFC 4180-style CSV parse/format)
  * `stdlib/core/data/json.x`         (JSON string escaping, number grammar)
  * `stdlib/core/data/jsoncore.x`     (JSON quote/unquote, HTML escaping)

  Conventions
  * Bytes, characters and encoded text are `List Nat` of character codes.
  * Error results are represented as `none`; success as `some`.
  * The models follow the X sources' control flow; reformulations (blockwise
    encoding formulas, list recursion instead of index loops) are documented
    in `formal/ProofLedgerSerialization.md`.
  * No Mathlib, no `sorry`, no custom axioms.
-/
namespace XDesign.Stdlib.Serialization

/-! ## 1. Base32 (`stdlib/core/encoding/base32.x`) -/

/-- First index of `ch` in an alphabet (X's `base32_decode_value` loop). -/
def b32FindIdx (ch : Nat) : List Nat → Option Nat
  | [] => none
  | x :: xs => if x = ch then some 0 else (b32FindIdx ch xs).map (· + 1)

theorem b32FindIdx_map_succ (ch : Nat) (xs : List Nat) (h : b32FindIdx ch xs = some k) :
    b32FindIdx ch (x :: xs) = if x = ch then some 0 else some (k + 1) := by
  unfold b32FindIdx
  by_cases hx : x = ch
  · simp [hx]
  · simp [hx, h]

/-- `base32_decode_value` (`base32.x:57`), including lowercase fallback.
    `-1` (invalid) is `none`. -/
def b32DecVal (alpha : List Nat) (ch : Nat) : Option Nat :=
  match b32FindIdx ch alpha with
  | some i => some i
  | none =>
      if 97 ≤ ch ∧ ch ≤ 122 then b32FindIdx (ch - 32) alpha else none

/-- `base32_encode_value` (`base32.x:53`). -/
def b32EncVal (alpha : List Nat) (i : Nat) : Nat := alpha.getD i 0

private theorem b32FindIdx_getElem (l : List Nat) (hnd : l.Nodup) :
    ∀ (i : Nat), (hi : i < l.length) → b32FindIdx (l[i]) l = some i := by
  induction l with
  | nil => intro i hi; simp at hi
  | cons x xs ih =>
      intro i hi
      cases i with
      | zero =>
          simp [b32FindIdx]
      | succ i' =>
          have hi' : i' < xs.length := by simp at hi; omega
          have hne : x ≠ xs[i'] := by
            intro h
            have hmem : xs[i'] ∈ xs := List.getElem_mem hi'
            have hnodup := List.nodup_cons.mp hnd
            exact hnodup.1 (h ▸ hmem)
          have ih' := ih (List.nodup_cons.mp hnd).2 i' hi'
          simp only [List.getElem_cons_succ]
          rw [b32FindIdx_map_succ _ xs ih']
          simp [hne]

theorem b32DecVal_encVal (alpha : List Nat) (hnd : alpha.Nodup) (i : Nat)
    (hi : i < alpha.length) :
    b32DecVal alpha (b32EncVal alpha i) = some i := by
  unfold b32DecVal b32EncVal
  have hget : alpha.getD i 0 = alpha[i] := by
    unfold List.getD
    simp [List.getElem?_eq_getElem hi]
  rw [hget]
  simp only [b32FindIdx_getElem alpha hnd i hi]

/-- The two standard alphabets from `base32.x`, as character-code lists. -/
def b32StdAlphabet : List Nat :=
  [65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,81,82,83,84,85,86,87,88,89,90,
   50,51,52,53,54,55]

def b32HexAlphabet : List Nat :=
  [48,49,50,51,52,53,54,55,56,57,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,
   81,82,83,84,85,86]

theorem b32StdAlphabet_valid :
    b32StdAlphabet.Nodup ∧ b32StdAlphabet.length = 32 := by decide

theorem b32HexAlphabet_valid :
    b32HexAlphabet.Nodup ∧ b32HexAlphabet.length = 32 := by decide

/-- A base32 digit within a 40-bit block: one of the eight 5-bit fields. -/
def b32DigitAt (v i : Nat) : Nat := (v / 2 ^ (35 - 5 * i)) % 32

def b32DigitsOf (v m : Nat) : List Nat :=
  (List.range m).map (fun i => b32DigitAt v i)

/-- Decoder phase: pending bit count `0..7` (X's `bits` variable, restricted
    to the eight reachable values). -/
inductive B32Phase : Type where
  | b0 | b1 | b2 | b3 | b4 | b5 | b6 | b7

def B32Phase.toNat : B32Phase → Nat
  | .b0 => 0 | .b1 => 1 | .b2 => 2 | .b3 => 3
  | .b4 => 4 | .b5 => 5 | .b6 => 6 | .b7 => 7

def b32PushByte (r : Nat × B32Phase × List Nat) (byte : Nat) :
    Nat × B32Phase × List Nat :=
  (r.1, r.2.1, byte :: r.2.2)

/-- The digit-accumulation loop of `base32_decode` (`base32.x:157-162`).
    Each digit adds 5 bits; whenever at least 8 bits are pending a byte is
    emitted.  Phase constructors enumerate the pending bit count, matching
    X's `bits` counter (`buffer = buffer * 32 + value`, `bits += 5`,
    emits `(buffer >> (bits - 8)) & 255`). -/
def b32DecodeLoop (ph : B32Phase) (buffer : Nat) : List Nat →
    Nat × B32Phase × List Nat
  | [] => (buffer, ph, [])
  | d :: rest =>
      let buffer := buffer * 32 + d
      match ph with
      | .b0 => b32DecodeLoop .b5 buffer rest
      | .b1 => b32DecodeLoop .b6 buffer rest
      | .b2 => b32DecodeLoop .b7 buffer rest
      | .b3 => b32PushByte (b32DecodeLoop .b0 buffer rest) ((buffer / 1) % 256)
      | .b4 => b32PushByte (b32DecodeLoop .b1 buffer rest) ((buffer / 2) % 256)
      | .b5 => b32PushByte (b32DecodeLoop .b2 buffer rest) ((buffer / 4) % 256)
      | .b6 => b32PushByte (b32DecodeLoop .b3 buffer rest) ((buffer / 8) % 256)
      | .b7 => b32PushByte (b32DecodeLoop .b4 buffer rest) ((buffer / 16) % 256)

/-- `base32_decode`'s final checks (`base32.x:166-172`):
    reject `bits >= 5` and non-zero trailing bits. -/
def b32DecodeDigits (ds : List Nat) : Option (List Nat) :=
  let r := b32DecodeLoop .b0 0 ds
  if r.2.1.toNat < 5 ∧ r.1 % 2 ^ r.2.1.toNat = 0 then some r.2.2 else none

/-- `base32_encode`'s per-block digit extraction (`base32.x:103-121`):
    a block of `k` bytes (`1 <= k <= 5`) is left-aligned to 40 bits and its
    top `ceil(8k/5)` base-32 digits are emitted. -/
def b32BlockVal : List Nat → Nat
  | [] => 0
  | b :: bs => bs.foldl (fun acc x => acc * 256 + x) b

def b32BlockValue (bs : List Nat) : Nat :=
  b32BlockVal bs * 2 ^ (40 - 8 * bs.length)

def b32EncodeBlock (alpha : List Nat) (bs : List Nat) : List Nat :=
  let m := (8 * bs.length + 4) / 5
  (b32DigitsOf (b32BlockValue bs) m).map (fun i => b32EncVal alpha i)

/-- `base32_encode` chunking (`base32.x:103-130`), including padding of the
    final partial block to 8 characters. -/
def b32Encode (alpha : List Nat) (pad : Nat) (padding : Bool) : List Nat → List Nat
  | [] => []
  | a :: b :: c :: d :: e :: rest =>
      b32EncodeBlock alpha [a, b, c, d, e] ++
        b32Encode alpha pad padding rest
  | xs =>
      let out := b32EncodeBlock alpha xs
      if padding then out ++ List.replicate (8 - out.length) pad else out

/-- `base32_decode` text scanner minus newline/padding handling and validity
    checks (`base32.x:141-165`): newlines are skipped, padding characters are
    skipped when padding is enabled, and other characters are mapped through
    the alphabet. -/
def b32StripText (alpha : List Nat) (pad : Nat) (padding : Bool) :
    List Nat → Option (List Nat)
  | [] => some []
  | c :: cs =>
      if c = 10 ∨ c = 13 then b32StripText alpha pad padding cs
      else if padding ∧ c = pad then b32StripText alpha pad padding cs
      else
        match b32DecVal alpha c with
        | some v =>
            match b32StripText alpha pad padding cs with
            | some ds => some (v :: ds)
            | none => none
        | none => none

/-- `base32_decode` (`base32.x:134`) at the text level. -/
def b32DecodeText (alpha : List Nat) (pad : Nat) (padding : Bool)
    (text : List Nat) : Option (List Nat) :=
  match b32StripText alpha pad padding text with
  | some ds => b32DecodeDigits ds
  | none => none

/-! ### Base32 per-block decoder round-trip lemmas -/

private abbrev b32D (bs : List Nat) (i : Nat) : Nat :=
  b32DigitAt (b32BlockValue bs) i

/-- One-byte block: 2 digits decode back to the byte, leaving 2 zero bits. -/
theorem b32DecodeLoop_block1 (A b : Nat) (hb : b < 256) :
    let r := b32DecodeLoop .b0 A (b32DigitsOf (b32BlockValue [b]) 2)
    r.2.1 = .b2 ∧ r.1 % 2 ^ 2 = 0 ∧ r.2.2 = [b] := by
  dsimp only
  rw [show b32DigitsOf (b32BlockValue [b]) 2 =
      [b32D [b] 0, b32D [b] 1] from rfl]
  simp only [b32DecodeLoop, b32PushByte, b32D, b32DigitAt, b32BlockValue, b32BlockVal,
    List.foldl, List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
    List.cons.injEq, and_true, true_and]
  omega

/-- Two-byte block: 4 digits decode back to the two bytes, leaving 4 zero bits. -/
theorem b32DecodeLoop_block2 (A b0 b1 : Nat) (h0 : b0 < 256) (h1 : b1 < 256) :
    let r := b32DecodeLoop .b0 A (b32DigitsOf (b32BlockValue [b0, b1]) 4)
    r.2.1 = .b4 ∧ r.1 % 2 ^ 4 = 0 ∧ r.2.2 = [b0, b1] := by
  dsimp only
  rw [show b32DigitsOf (b32BlockValue [b0, b1]) 4 =
      [b32D [b0, b1] 0, b32D [b0, b1] 1, b32D [b0, b1] 2, b32D [b0, b1] 3] from rfl]
  simp only [b32DecodeLoop, b32PushByte, b32D, b32DigitAt, b32BlockValue, b32BlockVal,
    List.foldl, List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
    List.cons.injEq, and_true, true_and]
  omega

/-- Three-byte block: 5 digits decode back to the three bytes, leaving 1 zero bit. -/
theorem b32DecodeLoop_block3 (A b0 b1 b2 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) :
    let r := b32DecodeLoop .b0 A (b32DigitsOf (b32BlockValue [b0, b1, b2]) 5)
    r.2.1 = .b1 ∧ r.1 % 2 ^ 1 = 0 ∧ r.2.2 = [b0, b1, b2] := by
  dsimp only
  rw [show b32DigitsOf (b32BlockValue [b0, b1, b2]) 5 =
      [b32D [b0, b1, b2] 0, b32D [b0, b1, b2] 1, b32D [b0, b1, b2] 2,
       b32D [b0, b1, b2] 3, b32D [b0, b1, b2] 4] from rfl]
  simp only [b32DecodeLoop, b32PushByte, b32D, b32DigitAt, b32BlockValue, b32BlockVal,
    List.foldl, List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
    List.cons.injEq, and_true, true_and]
  omega

/-- Four-byte block: 7 digits decode back to the four bytes, leaving 3 zero bits. -/
theorem b32DecodeLoop_block4 (A b0 b1 b2 b3 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    let r := b32DecodeLoop .b0 A (b32DigitsOf (b32BlockValue [b0, b1, b2, b3]) 7)
    r.2.1 = .b3 ∧ r.1 % 2 ^ 3 = 0 ∧ r.2.2 = [b0, b1, b2, b3] := by
  dsimp only
  rw [show b32DigitsOf (b32BlockValue [b0, b1, b2, b3]) 7 =
      [b32D [b0, b1, b2, b3] 0, b32D [b0, b1, b2, b3] 1, b32D [b0, b1, b2, b3] 2,
       b32D [b0, b1, b2, b3] 3, b32D [b0, b1, b2, b3] 4, b32D [b0, b1, b2, b3] 5,
       b32D [b0, b1, b2, b3] 6] from rfl]
  simp only [b32DecodeLoop, b32PushByte, b32D, b32DigitAt, b32BlockValue, b32BlockVal,
    List.foldl, List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
    List.cons.injEq, and_true, true_and]
  omega

/-- Five-byte (full) block: 8 digits decode back to the five bytes with no
    pending bits. -/
theorem b32DecodeLoop_block5 (A b0 b1 b2 b3 b4 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) (h4 : b4 < 256) :
    let r := b32DecodeLoop .b0 A
      (b32DigitsOf (b32BlockValue [b0, b1, b2, b3, b4]) 8)
    r.2.1 = .b0 ∧ r.1 % 2 ^ 0 = 0 ∧ r.2.2 = [b0, b1, b2, b3, b4] := by
  dsimp only
  rw [show b32DigitsOf (b32BlockValue [b0, b1, b2, b3, b4]) 8 =
      [b32D [b0, b1, b2, b3, b4] 0, b32D [b0, b1, b2, b3, b4] 1,
       b32D [b0, b1, b2, b3, b4] 2, b32D [b0, b1, b2, b3, b4] 3,
       b32D [b0, b1, b2, b3, b4] 4, b32D [b0, b1, b2, b3, b4] 5,
       b32D [b0, b1, b2, b3, b4] 6, b32D [b0, b1, b2, b3, b4] 7] from rfl]
  simp only [b32DecodeLoop, b32PushByte, b32D, b32DigitAt, b32BlockValue, b32BlockVal,
    List.foldl, List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
    List.cons.injEq, and_true, true_and]
  omega

/-- Block-level acceptance through the full `base32_decode` checks. -/
theorem b32DecodeDigits_block1 (b : Nat) (hb : b < 256) :
    b32DecodeDigits (b32DigitsOf (b32BlockValue [b]) 2) = some [b] := by
  have h := b32DecodeLoop_block1 0 b hb
  dsimp only at h
  simp [b32DecodeDigits, h.1, h.2.1, h.2.2, B32Phase.toNat]

theorem b32DecodeDigits_block2 (b0 b1 : Nat) (h0 : b0 < 256) (h1 : b1 < 256) :
    b32DecodeDigits (b32DigitsOf (b32BlockValue [b0, b1]) 4) = some [b0, b1] := by
  have h := b32DecodeLoop_block2 0 b0 b1 h0 h1
  dsimp only at h
  simp [b32DecodeDigits, h.1, h.2.1, h.2.2, B32Phase.toNat]

theorem b32DecodeDigits_block3 (b0 b1 b2 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) :
    b32DecodeDigits (b32DigitsOf (b32BlockValue [b0, b1, b2]) 5) = some [b0, b1, b2] := by
  have h := b32DecodeLoop_block3 0 b0 b1 b2 h0 h1 h2
  dsimp only at h
  simp [b32DecodeDigits, h.1, h.2.1, h.2.2, B32Phase.toNat]

theorem b32DecodeDigits_block4 (b0 b1 b2 b3 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    b32DecodeDigits (b32DigitsOf (b32BlockValue [b0, b1, b2, b3]) 7) =
      some [b0, b1, b2, b3] := by
  have h := b32DecodeLoop_block4 0 b0 b1 b2 b3 h0 h1 h2 h3
  dsimp only at h
  simp [b32DecodeDigits, h.1, h.2.1, h.2.2, B32Phase.toNat]

theorem b32DecodeDigits_block5 (b0 b1 b2 b3 b4 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) (h4 : b4 < 256) :
    b32DecodeDigits (b32DigitsOf (b32BlockValue [b0, b1, b2, b3, b4]) 8) =
      some [b0, b1, b2, b3, b4] := by
  have h := b32DecodeLoop_block5 0 b0 b1 b2 b3 b4 h0 h1 h2 h3 h4
  dsimp only at h
  simp [b32DecodeDigits, h.1, h.2.1, h.2.2, B32Phase.toNat]

/-! ### Base32 invalid-input rejection -/

/-- A single base32 digit leaves 5 pending bits (`bits >= 5`), rejected by
    `base32_decode` as corrupt input (`base32.x:166`). -/
theorem b32DecodeDigits_reject_single (d : Nat) :
    b32DecodeDigits [d] = none := by
  simp [b32DecodeDigits, b32DecodeLoop, b32PushByte, B32Phase.toNat]

/-- Non-zero trailing bits (`base32.x:169-171`): two digits whose value is not
    a multiple of 4 fail the trailing-bit check. -/
theorem b32DecodeDigits_reject_trailing_bits :
    b32DecodeDigits [0, 1] = none := by
  simp [b32DecodeDigits, b32DecodeLoop, b32PushByte, B32Phase.toNat]

/-- A character outside the alphabet (e.g. code 33 `!`) is rejected by
    `base32_decode` (`base32.x:154`). -/
theorem b32Decode_reject_invalid_char_std :
    b32DecodeText b32StdAlphabet 61 true [33] = none := by decide

/-- RFC 4648 test vector: `"A"` (0x41) encodes as `"IE======"`. -/
theorem b32Encode_std_A :
    b32Encode b32StdAlphabet 61 true [65] =
      [73, 69, 61, 61, 61, 61, 61, 61] := by decide

/-- Decoding that padded text yields the original byte. -/
theorem b32Decode_std_A :
    b32DecodeText b32StdAlphabet 61 true [73, 69, 61, 61, 61, 61, 61, 61] = some [65] := by
  decide


/-! ## 2. Ascii85 (`stdlib/core/encoding/ascii85.x`) -/

/-- Base-85 digit `i` (0 = most significant) of a 32-bit value. -/
def a85DigitAt (v i : Nat) : Nat := (v / 85 ^ (4 - i)) % 85

/-- First `m` base-85 digit values (0..84) of `v`. -/
def a85RawDigits (v m : Nat) : List Nat :=
  (List.range m).map (fun i => a85DigitAt v i)

/-- First `m` base-85 digits of `v`, as printable characters (`+33`). -/
def a85Digits (v m : Nat) : List Nat :=
  (a85RawDigits v m).map (fun d => d + 33)

def a85BlockVal : List Nat → Nat
  | [] => 0
  | b :: bs => bs.foldl (fun acc x => acc * 256 + x) b

def a85BlockValue (bs : List Nat) : Nat :=
  a85BlockVal bs * 2 ^ (32 - 8 * bs.length)

/-- Exact base-85 fold identities for the top 2..5 digits of a value below
    `85^5` (the range guaranteed by 32-bit input groups). -/
theorem a85FoldFacts (v : Nat) (hv : v < 85^5) :
    ((0 + a85DigitAt v 0) * 85 + a85DigitAt v 1 = v / 85^3) ∧
    (((0 + a85DigitAt v 0) * 85 + a85DigitAt v 1) * 85 + a85DigitAt v 2 = v / 85^2) ∧
    ((((0 + a85DigitAt v 0) * 85 + a85DigitAt v 1) * 85 + a85DigitAt v 2) * 85 +
        a85DigitAt v 3 = v / 85) ∧
    (((((0 + a85DigitAt v 0) * 85 + a85DigitAt v 1) * 85 + a85DigitAt v 2) * 85 +
        a85DigitAt v 3) * 85 + a85DigitAt v 4 = v) := by
  simp only [a85DigitAt, Nat.reduceSub, Nat.pow_one, Nat.pow_zero, Nat.div_one]
  have h0 := Nat.div_add_mod v 85
  have h1 := Nat.div_add_mod (v / 85) 85
  have h2 := Nat.div_add_mod (v / 85 / 85) 85
  have h3 := Nat.div_add_mod (v / 85 / 85 / 85) 85
  have h4 := Nat.div_add_mod (v / 85 / 85 / 85 / 85) 85
  have e1 : v / 85^2 = v / 85 / 85 := by
    change v / 7225 = v / 85 / 85
    rw [show 7225 = 85 * 85 by decide, ← Nat.div_div_eq_div_mul]
  have e2 : v / 85^3 = v / 85 / 85 / 85 := by
    change v / 614125 = _
    rw [show 614125 = 7225 * 85 by decide, ← Nat.div_div_eq_div_mul]
    rw [show 7225 = 85^2 by decide, e1]
  have e3 : v / 85^4 = v / 85 / 85 / 85 / 85 := by
    change v / 52200625 = _
    rw [show 52200625 = 614125 * 85 by decide, ← Nat.div_div_eq_div_mul]
    rw [show 614125 = 85^3 by decide, e2]
  have htop : (v / 85 / 85 / 85 / 85) % 85 = v / 85 / 85 / 85 / 85 := by
    rw [← e3]
    apply Nat.mod_eq_of_lt
    rw [Nat.div_lt_iff_lt_mul (show 0 < 52200625 by decide)]
    have hv' : v < 85 * 52200625 := by
      rw [show (85:Nat)^5 = 85 * 52200625 by decide] at hv; exact hv
    omega
  rw [e1, e2, e3, htop]
  omega

/-- `ascii85_encode` per-block conversion (`ascii85.x:39-84`): a full zero
    four-byte group becomes `'z'`; otherwise `min 5 (k+1)` base-85 digits are
    emitted for a block of `k` bytes (`1 <= k <= 4`). -/
def a85EncodeBlock (bs : List Nat) : List Nat :=
  let k := bs.length
  if k = 4 ∧ a85BlockVal bs = 0 then [122]
  else
    let v := a85BlockValue bs
    let m := if k < 4 then k + 1 else 5
    a85Digits v m

/-- `ascii85_encode` driver (`ascii85.x:35`). -/
def a85Encode : List Nat → List Nat
  | [] => []
  | a :: b :: c :: d :: rest =>
      a85EncodeBlock [a, b, c, d] ++ a85Encode rest
  | xs => a85EncodeBlock xs

def a85IsSpace (c : Nat) : Bool :=
  c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13 ∨ c = 11 ∨ c = 12

/-- Pad a final partial chunk with digit value 84 (`'u'-33`) to 5 digits
    (`ascii85.x:143-149`). -/
def a85Pad (chunk : List Nat) : List Nat :=
  chunk ++ List.replicate (5 - chunk.length) 84

def a85Val (chunk : List Nat) : Nat :=
  (a85Pad chunk).foldl (fun acc d => acc * 85 + d) 0

/-- Big-endian bytes emitted for a chunk: `count` bytes, starting at bit
    position `shift` (`ascii85.x:154-160`). -/
def a85BytesFrom (count shift v : Nat) : List Nat :=
  match count with
  | 0 => []
  | count + 1 => (v / 2 ^ shift) % 256 :: a85BytesFrom count (shift - 8) v

/-- Big-endian bytes emitted for a chunk of `n` digits: `n - 1` bytes starting
    at the most significant byte. -/
def a85Bytes (n v : Nat) : List Nat := a85BytesFrom (n - 1) 24 v

/-- Decode one chunk (digit values 0..84, length 0..5): length 1 is corrupt,
    values above `2^32 - 1` overflow (`ascii85.x:136-161`). -/
def a85DecodeChunk (chunk : List Nat) : Option (List Nat) :=
  match chunk.length with
  | 0 => some []
  | 1 => none
  | n =>
      let v := a85Val chunk
      if v > 4294967295 then none else some (a85Bytes n v)

/-- `ascii85_decode` scanner (`ascii85.x:93-163`), with `flush = true` fixed.
    Spaces are ignored, `'z'` at chunk start expands to four zero bytes, and
    other characters must lie in `33..117` (digits 0..84). -/
def a85DecodeAux (chunk : List Nat) : List Nat → Option (List Nat)
  | [] => a85DecodeChunk chunk
  | c :: cs =>
      if a85IsSpace c then a85DecodeAux chunk cs
      else if c = 122 ∧ chunk.isEmpty then
        match a85DecodeAux [] cs with
        | some out => some (0 :: 0 :: 0 :: 0 :: out)
        | none => none
      else if c < 33 ∨ c > 117 then none
      else if chunk.length = 4 then
        match a85DecodeChunk (chunk ++ [c - 33]) with
        | some out =>
            match a85DecodeAux [] cs with
            | some rest => some (out ++ rest)
            | none => none
        | none => none
      else a85DecodeAux (chunk ++ [c - 33]) cs

def a85Decode (text : List Nat) : Option (List Nat) := a85DecodeAux [] text

/-! ### Ascii85 chunk round-trips -/

private abbrev a85D (bs : List Nat) (i : Nat) : Nat :=
  a85DigitAt (a85BlockValue bs) i

/-- `a85Val` over 2 top digits plus three 84 pads equals
    `v - v % 85^3 + (85^3 - 1)` (`ascii85.x:143-149`). -/
theorem a85Val_raw2 (v : Nat) (hv : v < 85^5) :
    a85Val (a85RawDigits v 2) = v - v % 85^3 + (85^3 - 1) := by
  rw [show a85RawDigits v 2 = [a85DigitAt v 0, a85DigitAt v 1] from rfl]
  simp only [a85Val, a85Pad, List.length_cons, List.length_nil,
    List.append_assoc, List.cons_append, List.nil_append, List.replicate,
    List.foldl_cons, List.foldl_nil, Nat.reduceSub, Nat.reduceAdd, Nat.reduceMul,
    Nat.reducePow]
  rw [(a85FoldFacts v hv).1]
  have h := Nat.div_add_mod v (85^3)
  omega

theorem a85Val_raw3 (v : Nat) (hv : v < 85^5) :
    a85Val (a85RawDigits v 3) = v - v % 85^2 + (85^2 - 1) := by
  rw [show a85RawDigits v 3 =
    [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2] from rfl]
  simp only [a85Val, a85Pad, List.length_cons, List.length_nil,
    List.append_assoc, List.cons_append, List.nil_append, List.replicate,
    List.foldl_cons, List.foldl_nil, Nat.reduceSub, Nat.reduceAdd, Nat.reduceMul,
    Nat.reducePow]
  rw [(a85FoldFacts v hv).2.1]
  have h := Nat.div_add_mod v (85^2)
  omega

theorem a85Val_raw4 (v : Nat) (hv : v < 85^5) :
    a85Val (a85RawDigits v 4) = v - v % 85 + (85 - 1) := by
  rw [show a85RawDigits v 4 =
    [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2, a85DigitAt v 3] from rfl]
  simp only [a85Val, a85Pad, List.length_cons, List.length_nil,
    List.append_assoc, List.cons_append, List.nil_append, List.replicate,
    List.foldl_cons, List.foldl_nil, Nat.reduceSub, Nat.reduceAdd, Nat.reduceMul,
    Nat.reducePow]
  rw [(a85FoldFacts v hv).2.2.1]
  have h := Nat.div_add_mod v 85
  omega

theorem a85Val_raw5 (v : Nat) (hv : v < 85^5) :
    a85Val (a85RawDigits v 5) = v - v % 1 := by
  rw [show a85RawDigits v 5 =
    [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2, a85DigitAt v 3,
     a85DigitAt v 4] from rfl]
  simp only [a85Val, a85Pad, List.length_cons, List.length_nil,
    List.append_assoc, List.cons_append, List.nil_append, List.replicate,
    List.foldl_cons, List.foldl_nil, Nat.reduceSub, Nat.reduceAdd, Nat.reduceMul,
    Nat.reducePow]
  rw [Nat.mod_one, Nat.sub_zero]
  exact (a85FoldFacts v hv).2.2.2

theorem a85DecodeChunk_raw2 (v : Nat) (hv : v < 85^5)
    (hle : v - v % 85^3 + (85^3 - 1) ≤ 4294967295) :
    a85DecodeChunk (a85RawDigits v 2) =
      some [((v - v % 85^3 + (85^3 - 1)) / 2 ^ 24) % 256] := by
  unfold a85DecodeChunk
  rw [show (a85RawDigits v 2).length = 2 from rfl]
  dsimp only
  rw [a85Val_raw2 v hv]
  simp only [a85Bytes, a85BytesFrom, Nat.reducePow, Nat.reduceSub, Nat.reduceMul,
    Nat.reduceAdd]
  have hnot : ¬ (v - v % 85^3 + (85^3 - 1) > 4294967295) := by omega
  simp only [hnot, ite_false]

theorem a85DecodeChunk_raw3 (v : Nat) (hv : v < 85^5)
    (hle : v - v % 85^2 + (85^2 - 1) ≤ 4294967295) :
    a85DecodeChunk (a85RawDigits v 3) =
      some [((v - v % 85^2 + (85^2 - 1)) / 2 ^ 24) % 256,
            ((v - v % 85^2 + (85^2 - 1)) / 2 ^ 16) % 256] := by
  unfold a85DecodeChunk
  rw [show (a85RawDigits v 3).length = 3 from rfl]
  dsimp only
  rw [a85Val_raw3 v hv]
  simp only [a85Bytes, a85BytesFrom, Nat.reducePow, Nat.reduceSub, Nat.reduceMul,
    Nat.reduceAdd]
  have hnot : ¬ (v - v % 85^2 + (85^2 - 1) > 4294967295) := by omega
  simp only [hnot, ite_false]

theorem a85DecodeChunk_raw4 (v : Nat) (hv : v < 85^5)
    (hle : v - v % 85 + (85 - 1) ≤ 4294967295) :
    a85DecodeChunk (a85RawDigits v 4) =
      some [((v - v % 85 + (85 - 1)) / 2 ^ 24) % 256,
            ((v - v % 85 + (85 - 1)) / 2 ^ 16) % 256,
            ((v - v % 85 + (85 - 1)) / 2 ^ 8) % 256] := by
  unfold a85DecodeChunk
  rw [show (a85RawDigits v 4).length = 4 from rfl]
  dsimp only
  rw [a85Val_raw4 v hv]
  simp only [a85Bytes, a85BytesFrom, Nat.reducePow, Nat.reduceSub, Nat.reduceMul,
    Nat.reduceAdd]
  have hnot : ¬ (v - v % 85 + (85 - 1) > 4294967295) := by omega
  simp only [hnot, ite_false]

theorem a85DecodeChunk_raw5 (v : Nat) (hv : v < 85^5) (hle : v ≤ 4294967295) :
    a85DecodeChunk (a85RawDigits v 5) =
      some [((v - v % 1) / 2 ^ 24) % 256, ((v - v % 1) / 2 ^ 16) % 256,
            ((v - v % 1) / 2 ^ 8) % 256, (v - v % 1) % 256] := by
  unfold a85DecodeChunk
  rw [show (a85RawDigits v 5).length = 5 from rfl]
  dsimp only
  rw [a85Val_raw5 v hv]
  simp only [a85Bytes, a85BytesFrom, Nat.reducePow, Nat.reduceSub, Nat.reduceMul,
    Nat.reduceAdd, Nat.mod_one, Nat.sub_zero, Nat.div_one]
  have hnot : ¬ (v > 4294967295) := by omega
  simp only [hnot, ite_false]

/-- 4-byte chunk: 5 base-85 digits decode to the original 4 bytes. -/
theorem a85DecodeChunk_block4 (b0 b1 b2 b3 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    a85DecodeChunk (a85RawDigits (a85BlockValue [b0, b1, b2, b3]) 5) =
      some [b0, b1, b2, b3] := by
  have hv : a85BlockValue [b0, b1, b2, b3] =
      ((b0 * 256 + b1) * 256 + b2) * 256 + b3 := by
    simp only [a85BlockValue, a85BlockVal, List.foldl_cons, List.foldl_nil,
      List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
      Nat.mul_one]
  rw [hv, a85DecodeChunk_raw5 _ (by omega) (by omega)]
  simp only [Nat.mod_one, Nat.sub_zero, Option.some.injEq, List.cons.injEq,
    and_true, true_and, Nat.reducePow]
  omega

/-- 1-byte final chunk: 2 base-85 digits decode (flushed with 84s) to 1 byte. -/
theorem a85DecodeChunk_block1 (b : Nat) (hb : b < 256) :
    a85DecodeChunk (a85RawDigits (a85BlockValue [b]) 2) = some [b] := by
  have hv : a85BlockValue [b] = b * 2 ^ 24 := by
    simp only [a85BlockValue, a85BlockVal, List.foldl_cons, List.foldl_nil,
      List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
      Nat.mul_one]
  rw [hv, a85DecodeChunk_raw2 _ (by omega) (by omega)]
  simp only [Option.some.injEq, List.cons.injEq, and_true, true_and]
  have hm := Nat.mod_lt (b * 2 ^ 24) (show 0 < 85^3 by decide)
  have hlo : b * 2 ^ 24 ≤ b * 2 ^ 24 - b * 2 ^ 24 % 85^3 + (85^3 - 1) := by omega
  have hhi : b * 2 ^ 24 - b * 2 ^ 24 % 85^3 + (85^3 - 1) < b * 2 ^ 24 + 2 ^ 24 := by omega
  omega

/-- 2-byte final chunk: 3 base-85 digits decode to 2 bytes. -/
theorem a85DecodeChunk_block2 (b0 b1 : Nat) (h0 : b0 < 256) (h1 : b1 < 256) :
    a85DecodeChunk (a85RawDigits (a85BlockValue [b0, b1]) 3) = some [b0, b1] := by
  have hv : a85BlockValue [b0, b1] = (b0 * 256 + b1) * 2 ^ 16 := by
    simp only [a85BlockValue, a85BlockVal, List.foldl_cons, List.foldl_nil,
      List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
      Nat.mul_one]
  rw [hv, a85DecodeChunk_raw3 _ (by omega) (by omega)]
  simp only [Option.some.injEq, List.cons.injEq, and_true, true_and]
  have hm := Nat.mod_lt ((b0 * 256 + b1) * 2 ^ 16) (show 0 < 85^2 by decide)
  have hlo : (b0 * 256 + b1) * 2 ^ 16 ≤
      (b0 * 256 + b1) * 2 ^ 16 - (b0 * 256 + b1) * 2 ^ 16 % 85^2 + (85^2 - 1) := by omega
  have hhi : (b0 * 256 + b1) * 2 ^ 16 - (b0 * 256 + b1) * 2 ^ 16 % 85^2 + (85^2 - 1) <
      (b0 * 256 + b1) * 2 ^ 16 + 2 ^ 16 := by omega
  omega

/-- 3-byte final chunk: 4 base-85 digits decode to 3 bytes. -/
theorem a85DecodeChunk_block3 (b0 b1 b2 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) :
    a85DecodeChunk (a85RawDigits (a85BlockValue [b0, b1, b2]) 4) = some [b0, b1, b2] := by
  have hv : a85BlockValue [b0, b1, b2] = ((b0 * 256 + b1) * 256 + b2) * 2 ^ 8 := by
    simp only [a85BlockValue, a85BlockVal, List.foldl_cons, List.foldl_nil,
      List.length, Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow,
      Nat.mul_one]
  rw [hv, a85DecodeChunk_raw4 _ (by omega) (by omega)]
  simp only [Option.some.injEq, List.cons.injEq, and_true, true_and]
  have hm := Nat.mod_lt (((b0 * 256 + b1) * 256 + b2) * 2 ^ 8) (show 0 < 85 by decide)
  have hlo : ((b0 * 256 + b1) * 256 + b2) * 2 ^ 8 ≤
      ((b0 * 256 + b1) * 256 + b2) * 2 ^ 8 - ((b0 * 256 + b1) * 256 + b2) * 2 ^ 8 % 85 +
        (85 - 1) := by omega
  have hhi : ((b0 * 256 + b1) * 256 + b2) * 2 ^ 8 -
      ((b0 * 256 + b1) * 256 + b2) * 2 ^ 8 % 85 + (85 - 1) <
      ((b0 * 256 + b1) * 256 + b2) * 2 ^ 8 + 2 ^ 8 := by omega
  omega

/-- The `'z'` shorthand decodes to four zero bytes. -/
theorem a85Decode_z : a85Decode [122] = some [0, 0, 0, 0] := by decide

/-- Reject a non-space control character below `'!'` (`ascii85.x:113-115`). -/
theorem a85Decode_reject_char :
    a85Decode [0] = none := by decide

/-- Reject a character above `'u'` (`ascii85.x:113-115`). -/
theorem a85Decode_reject_char_high :
    a85Decode [126] = none := by decide

/-- Reject overflow: five `'u'` digits encode `85^5 - 1 > 2^32 - 1`
    (`ascii85.x:124-126`). -/
theorem a85Decode_reject_overflow :
    a85Decode [117, 117, 117, 117, 117] = none := by decide

/-- Reject a single trailing digit (`ascii85.x:136-137`). -/
theorem a85Decode_reject_single_33 :
    a85Decode [33] = none := by decide

/-- Full encode/decode example: `"Man "` (0x4d 0x61 0x6e 0x20) is
    `"9jqo^"` in Ascii85. -/
theorem a85Encode_Man :
    a85Encode [77, 97, 110, 32] = [57, 106, 113, 111, 94] := by decide

theorem a85Decode_Man :
    a85Decode [57, 106, 113, 111, 94] = some [77, 97, 110, 32] := by decide


/-! ## 3. CSV (`stdlib/core/data/csv.x`) -/

/-- `csv_validate_delimiter` (`csv.x:13`). -/
def csvValidateDelimiter (d : Nat) : Bool :=
  d != 34 && d != 10 && d != 13

theorem csvValidateDelimiter_iff (d : Nat) :
    csvValidateDelimiter d = true ↔ d ≠ 34 ∧ d ≠ 10 ∧ d ≠ 13 := by
  simp only [csvValidateDelimiter, Bool.and_eq_true, bne_iff_ne]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩; exact ⟨h1, h2, h3⟩
  · rintro ⟨h1, h2, h3⟩; exact ⟨⟨h1, h2⟩, h3⟩

/-- Characters that force `csv_format` to quote a field (`csv.x:137-145`). -/
def csvNeedsQuote (d : Nat) : List Nat → Bool
  | [] => false
  | c :: cs => (c == d || c == 34 || c == 10 || c == 13) || csvNeedsQuote d cs

/-- Fields containing no delimiter, quote, LF, or CR. -/
def csvClean (d : Nat) (f : List Nat) : Prop :=
  ∀ c ∈ f, c ≠ d ∧ c ≠ 34 ∧ c ≠ 10 ∧ c ≠ 13

theorem csvNeedsQuote_false_of_clean (d : Nat) (f : List Nat) (h : csvClean d f) :
    csvNeedsQuote d f = false := by
  induction f with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      have hcs : csvClean d cs := fun x hx => h x (by simp [hx])
      have hbit : (c == d || c == 34 || c == 10 || c == 13) = false := by
        simp [beq_iff_eq, hc.1, hc.2.1, hc.2.2.1, hc.2.2.2]
      rw [csvNeedsQuote]
      simp [hbit, ih hcs]

theorem csvClean_of_needsQuote_false (d : Nat) (f : List Nat)
    (h : csvNeedsQuote d f = false) : csvClean d f := by
  induction f with
  | nil => intro c hc; simp at hc
  | cons c cs ih =>
      rw [csvNeedsQuote] at h
      simp only [Bool.or_eq_false_iff] at h
      have hd1 : (c == d) = false := h.1.1.1.1
      have hd2 : (c == 34) = false := h.1.1.1.2
      have hd3 : (c == 10) = false := h.1.1.2
      have hd4 : (c == 13) = false := h.1.2
      have hcs : csvNeedsQuote d cs = false := h.2
      have hc : c ≠ d ∧ c ≠ 34 ∧ c ≠ 10 ∧ c ≠ 13 := by
        refine ⟨?_, ?_, ?_, ?_⟩
        · intro hh; rw [hh] at hd1; simp at hd1
        · intro hh; rw [hh] at hd2; simp at hd2
        · intro hh; rw [hh] at hd3; simp at hd3
        · intro hh; rw [hh] at hd4; simp at hd4
      intro x hx
      rw [List.mem_cons] at hx
      rcases hx with rfl | hx
      · exact hc
      · exact ih hcs x hx

/-- Double every quote character (`csv.x:149-156`). -/
def csvEscape : List Nat → List Nat
  | [] => []
  | c :: cs => if c = 34 then 34 :: 34 :: csvEscape cs else c :: csvEscape cs

/-- `csv_format`'s per-field rule (`csv.x:137-160`). -/
def csvFormatField (d : Nat) (f : List Nat) : List Nat :=
  if csvNeedsQuote d f = true then 34 :: csvEscape f ++ [34] else f

/-- Behaviour after the closing quote of a quoted field (`csv.x:56-70`). -/
def csvAfterClose (d : Nat) (f : List Nat) : List Nat →
    Option (List Nat × Bool × List Nat)
  | [] => some (f, true, [])
  | c :: rest =>
      if c == d then some (f, false, rest)
      else if c == 10 then some (f, true, rest)
      else if c == 13 then
        match rest with
        | 10 :: r => some (f, true, r)
        | _ => none
      else none

/-- Quoted-field scanner (`csv.x:32-70`), starting just after the opening
    quote. -/
def csvQuotedAux (d : Nat) (acc : List Nat) : List Nat →
    Option (List Nat × Bool × List Nat)
  | [] => none
  | 34 :: 34 :: rest => csvQuotedAux d (acc ++ [34]) rest
  | 34 :: rest => csvAfterClose d acc rest
  | c :: rest => csvQuotedAux d (acc ++ [c]) rest

/-- Unquoted-field scanner (`csv.x:71-94`). -/
def csvBareAux (d : Nat) (acc : List Nat) : List Nat →
    Option (List Nat × Bool × List Nat)
  | [] => some (acc, true, [])
  | c :: rest =>
      if c == d then some (acc, false, rest)
      else if c == 10 then some (acc, true, rest)
      else if c == 13 then
        match rest with
        | 10 :: r => some (acc, true, r)
        | _ => csvBareAux d (acc ++ [13]) rest
      else if c == 34 then none
      else csvBareAux d (acc ++ [c]) rest

/-- `csv_parse` field dispatch (`csv.x:32`). -/
def csvParseField (d : Nat) : List Nat → Option (List Nat × Bool × List Nat)
  | [] => some ([], true, [])
  | 34 :: rest => csvQuotedAux d [] rest
  | rest => csvBareAux d [] rest

/-- Escaped-field scan round-trip: the escaped body followed by the closing
    quote leaves the accumulated field and hands the terminator to
    `csvAfterClose`. -/
theorem csvQuotedAux_escape (d : Nat) (hd : d ≠ 34) (f : List Nat) (acc : List Nat)
    (rest : List Nat) (hrest : ∀ r, rest ≠ 34 :: r) :
    csvQuotedAux d acc (csvEscape f ++ 34 :: rest) = csvAfterClose d (acc ++ f) rest := by
  induction f generalizing acc with
  | nil =>
      cases rest with
      | nil =>
          simp [csvEscape, csvQuotedAux, csvAfterClose, List.append_nil]
      | cons c r =>
          have hc : c ≠ 34 := by
            intro h; exact hrest r (by simp [h])
          simp [csvEscape, csvQuotedAux, csvAfterClose, hc, List.append_nil]
  | cons c cs ih =>
      by_cases hc : c = 34
      · subst hc
        have hred : csvQuotedAux d acc (34 :: 34 :: (csvEscape cs ++ 34 :: rest)) =
            csvQuotedAux d (acc ++ [34]) (csvEscape cs ++ 34 :: rest) := by
          simp [csvQuotedAux]
        rw [show csvEscape (34 :: cs) ++ 34 :: rest =
            34 :: 34 :: (csvEscape cs ++ 34 :: rest) from by simp [csvEscape]]
        rw [hred]
        have h1 := ih (acc ++ [34])
        simpa [List.append_assoc] using h1
      · have hred : csvQuotedAux d acc (c :: (csvEscape cs ++ 34 :: rest)) =
            csvQuotedAux d (acc ++ [c]) (csvEscape cs ++ 34 :: rest) := by
          simp [csvQuotedAux, hc]
        rw [show csvEscape (c :: cs) ++ 34 :: rest =
            c :: (csvEscape cs ++ 34 :: rest) from by simp [csvEscape, hc]]
        rw [hred]
        have h1 := ih (acc ++ [c])
        simpa [List.append_assoc] using h1

/-- A clean field is copied verbatim by the unquoted scanner. -/
theorem csvBareAux_clean (d : Nat) (f : List Nat) (h : csvClean d f) :
    ∀ (acc rest : List Nat), csvBareAux d acc (f ++ rest) = csvBareAux d (acc ++ f) rest := by
  induction f with
  | nil => intro acc rest; simp
  | cons c cs ih =>
      intro acc rest
      have hc := h c (by simp)
      have hcs : csvClean d cs := fun x hx => h x (by simp [hx])
      have hb1 : (c == d) = false := by simp [beq_iff_eq, hc.1]
      have hb2 : (c == 10) = false := by simp [beq_iff_eq, hc.2.2.1]
      have hb3 : (c == 13) = false := by simp [beq_iff_eq, hc.2.2.2]
      have hb4 : (c == 34) = false := by simp [beq_iff_eq, hc.2.1]
      have hstep : csvBareAux d acc (c :: (cs ++ rest)) =
          csvBareAux d (acc ++ [c]) (cs ++ rest) := by
        simp [csvBareAux, hb1, hb2, hb3, hb4]
      rw [List.cons_append, hstep]
      rw [ih hcs (acc ++ [c]) rest]
      simp [List.append_assoc]

/-- Unquoted field round-trip at end of input. -/
theorem csvParseField_format_eof (d : Nat) (hd34 : d ≠ 34) (hd10 : d ≠ 10)
    (f : List Nat) :
    csvParseField d (csvFormatField d f) = some (f, true, []) := by
  by_cases hq : csvNeedsQuote d f = true
  · have hfmt : csvFormatField d f = 34 :: (csvEscape f ++ [34]) := by
      simp [csvFormatField, hq]
    rw [hfmt]
    change csvQuotedAux d [] (csvEscape f ++ 34 :: []) = some (f, true, [])
    rw [csvQuotedAux_escape d hd34 f [] [] (by simp)]
    simp [csvAfterClose]
  · have hfalse : csvNeedsQuote d f = false := by
      cases h : csvNeedsQuote d f <;> simp_all
    have hclean : csvClean d f := csvClean_of_needsQuote_false d f hfalse
    have hfmt : csvFormatField d f = f := by simp [csvFormatField, hfalse]
    rw [hfmt]
    cases f with
    | nil => rfl
    | cons c cs =>
        have hc : c ≠ 34 := (hclean c (by simp)).2.1
        have hred : csvParseField d (c :: cs) = csvBareAux d [] (c :: cs) := by
          simp [csvParseField, hc]
        rw [hred]
        have hb := csvBareAux_clean d (c :: cs) hclean [] []
        simp only [List.append_nil] at hb
        rw [hb]
        rfl

/-- Unquoted field round-trip before a delimiter. -/
theorem csvParseField_format_delim (d : Nat) (hd34 : d ≠ 34) (hd10 : d ≠ 10)
    (f : List Nat) (rest : List Nat) :
    csvParseField d (csvFormatField d f ++ d :: rest) =
      some (f, false, rest) := by
  by_cases hq : csvNeedsQuote d f = true
  · have hfmt : csvFormatField d f ++ d :: rest =
        34 :: (csvEscape f ++ 34 :: (d :: rest)) := by
      simp [csvFormatField, hq, List.append_assoc]
    rw [hfmt]
    change csvQuotedAux d [] (csvEscape f ++ 34 :: (d :: rest)) = some (f, false, rest)
    rw [csvQuotedAux_escape d hd34 f [] (d :: rest) (by
      intro r h; simp at h; exact hd34 h.1)]
    simp [csvAfterClose]
  · have hfalse : csvNeedsQuote d f = false := by
      cases h : csvNeedsQuote d f <;> simp_all
    have hclean : csvClean d f := csvClean_of_needsQuote_false d f hfalse
    have hfmt : csvFormatField d f ++ d :: rest = f ++ (d :: rest) := by
      simp [csvFormatField, hfalse]
    rw [hfmt]
    cases f with
    | nil =>
        change csvParseField d (d :: rest) = some ([], false, rest)
        simp [csvParseField, csvBareAux, hd34]
    | cons c cs =>
        have hc : c ≠ 34 := (hclean c (by simp)).2.1
        change csvParseField d (c :: (cs ++ d :: rest)) = some (c :: cs, false, rest)
        have hred : csvParseField d (c :: (cs ++ d :: rest)) =
            csvBareAux d [] (c :: (cs ++ d :: rest)) := by
          simp [csvParseField, hc]
        rw [hred]
        have hb := csvBareAux_clean d (c :: cs) hclean [] (d :: rest)
        change csvBareAux d [] ((c :: cs) ++ (d :: rest)) = some (c :: cs, false, rest)
        rw [hb]
        simp [csvBareAux]

/-- Unterminated quoted field is rejected (`csv.x:36-40`). -/
theorem csvQuotedAux_unterminated (d : Nat) (acc : List Nat) :
    csvQuotedAux d acc [] = none := rfl

/-- A bare quote in an unquoted field is rejected (`csv.x:84-87`). -/
theorem csvBareAux_reject_quote (d : Nat) (hd : d ≠ 34) (acc : List Nat)
    (rest : List Nat) :
    csvBareAux d acc (34 :: rest) = none := by
  have h1 : ((34 : Nat) == d) = false := by simp [beq_iff_eq]; omega
  have h2 : ((34 : Nat) == 10) = false := by decide
  have h3 : ((34 : Nat) == 13) = false := by decide
  have h4 : ((34 : Nat) == 34) = true := by decide
  simp [csvBareAux, h1, h2, h3, h4]

/-- A character after a closing quote that is neither delimiter nor line
    ending is rejected (`csv.x:66-69`). -/
theorem csvAfterClose_reject (d : Nat) (f : List Nat) (c : Nat) (rest : List Nat)
    (h1 : c ≠ d) (h2 : c ≠ 10) (h3 : c ≠ 13) :
    csvAfterClose d f (c :: rest) = none := by
  have hb1 : (c == d) = false := by simp [beq_iff_eq, h1]
  have hb2 : (c == 10) = false := by simp [beq_iff_eq, h2]
  have hb3 : (c == 13) = false := by simp [beq_iff_eq, h3]
  simp [csvAfterClose, hb1, hb2, hb3]


/-! ## 4. JSON (`stdlib/core/data/jsoncore.x`, `stdlib/core/data/json.x`) -/

/-- Escaping used by `jsoncore_quote` (`jsoncore.x:153-176`):
    `"` `\` LF CR TAB are escaped; other characters are copied verbatim. -/
def jsonQuoteChar (c : Nat) : List Nat :=
  if c = 34 then [92, 34]
  else if c = 92 then [92, 92]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else [c]

def jsonQuoteEsc : List Nat → List Nat
  | [] => []
  | c :: cs => jsonQuoteChar c ++ jsonQuoteEsc cs

def jsonQuote (s : List Nat) : List Nat :=
  34 :: (jsonQuoteEsc s ++ [34])

/-- Single-character unescape table of `jsoncore_unquote` (`jsoncore.x:189-205`). -/
def jsonUnescapeChar (c : Nat) : Nat :=
  if c = 110 then 10
  else if c = 116 then 9
  else if c = 114 then 13
  else if c = 98 then 8
  else if c = 102 then 12
  else if c = 92 then 92
  else if c = 34 then 34
  else if c = 47 then 47
  else c

/-- String-literal scanner matching `jsoncore_unquote` on the modelled escape
    set (`jsoncore.x:178-238`).  `\uXXXX` and surrogate pairs are a documented
    gap. -/
def jsonUnquoteBody : List Nat → Option (List Nat)
  | [] => none
  | c :: cs =>
      if c = 34 then
        if cs.isEmpty then some [] else none
      else if c = 92 then
        match cs with
        | [] => none
        | e :: rest =>
            match jsonUnquoteBody rest with
            | some r => some (jsonUnescapeChar e :: r)
            | none => none
      else
        match jsonUnquoteBody cs with
        | some r => some (c :: r)
        | none => none

def jsonUnquote (text : List Nat) : Option (List Nat) :=
  match text with
  | 34 :: rest => jsonUnquoteBody rest
  | _ => none

theorem jsonUnquoteBody_cons_ne (c : Nat) (rest : List Nat)
    (h1 : c ≠ 34) (h2 : c ≠ 92) :
    jsonUnquoteBody (c :: rest) =
      match jsonUnquoteBody rest with
      | some r => some (c :: r)
      | none => none := by
  cases rest with
  | nil =>
      rw [jsonUnquoteBody.eq_2]
      rw [if_neg h1, if_neg h2]
  | cons e r =>
      rw [jsonUnquoteBody.eq_3]
      rw [if_neg h1, if_neg h2]

theorem jsonUnquoteBody_quoteChar (c : Nat) (rest : List Nat) :
    jsonUnquoteBody (jsonQuoteChar c ++ rest) =
      match jsonUnquoteBody rest with
      | some r => some (c :: r)
      | none => none := by
  by_cases h1 : c = 34
  · subst h1
    simp [jsonQuoteChar, jsonUnquoteBody, jsonUnescapeChar]
  · by_cases h2 : c = 92
    · subst h2
      simp [jsonQuoteChar, jsonUnquoteBody, jsonUnescapeChar]
    · by_cases h3 : c = 10
      · subst h3
        simp [jsonQuoteChar, jsonUnquoteBody, jsonUnescapeChar]
      · by_cases h4 : c = 13
        · subst h4
          simp [jsonQuoteChar, jsonUnquoteBody, jsonUnescapeChar]
        · by_cases h5 : c = 9
          · subst h5
            simp [jsonQuoteChar, jsonUnquoteBody, jsonUnescapeChar]
          · have hq : jsonQuoteChar c = [c] := by
              simp [jsonQuoteChar, h1, h2, h3, h4, h5]
            rw [hq]
            simp only [List.singleton_append]
            exact jsonUnquoteBody_cons_ne c rest h1 h2

theorem jsonUnquoteBody_quoteEsc (s : List Nat) :
    jsonUnquoteBody (jsonQuoteEsc s ++ [34]) = some s := by
  induction s with
  | nil => simp [jsonQuoteEsc, jsonUnquoteBody]
  | cons c cs ih =>
      have hstep := jsonUnquoteBody_quoteChar c (jsonQuoteEsc cs ++ [34])
      rw [show jsonQuoteEsc (c :: cs) ++ [34] =
          jsonQuoteChar c ++ (jsonQuoteEsc cs ++ [34]) from by
        simp [jsonQuoteEsc, List.append_assoc]]
      rw [hstep, ih]

/-- Round-trip: quoting then unquoting a JSON string recovers the original
    characters (`jsoncore_quote` / `jsoncore_unquote`). -/
theorem jsonUnquote_quote (s : List Nat) :
    jsonUnquote (jsonQuote s) = some s := by
  unfold jsonQuote jsonUnquote
  exact jsonUnquoteBody_quoteEsc s

theorem getLast?_append_single (xs : List Nat) (a : Nat) :
    (xs ++ [a]).getLast? = some a := by
  rw [List.getLast?_append]
  rfl

/-- Quoting encloses the result in double quotes. -/
theorem jsonQuote_delimited (s : List Nat) :
    (jsonQuote s).head? = some 34 ∧ (jsonQuote s).getLast? = some 34 := by
  constructor
  · simp [jsonQuote]
  · unfold jsonQuote
    cases hq : jsonQuoteEsc s with
    | nil => simp
    | cons x xs =>
        simp only [List.cons_append, List.getLast?_cons_cons]
        have h := getLast?_append_single (x :: xs) 34
        simpa [List.cons_append] using h

/-- `jsoncore_escape_for_html` (`jsoncore.x:100`), modelled on `jsonEscapeHtml`. -/
def jsonEscapeHtml : List Nat → List Nat
  | [] => []
  | c :: cs =>
      (if c = 60 then [92, 117, 48, 48, 51, 99]
       else if c = 62 then [92, 117, 48, 48, 51, 101]
       else if c = 38 then [92, 117, 48, 48, 50, 54]
       else [c]) ++ jsonEscapeHtml cs

/-- HTML escaping removes all raw `<`, `>`, `&` characters. -/
theorem jsonEscapeHtml_no_specials (s : List Nat) :
    ∀ c ∈ jsonEscapeHtml s, c ≠ 60 ∧ c ≠ 62 ∧ c ≠ 38 := by
  induction s with
  | nil => intro c hc; simp [jsonEscapeHtml] at hc
  | cons x xs ih =>
      intro c hc
      unfold jsonEscapeHtml at hc
      rw [List.mem_append] at hc
      rcases hc with hc | hc
      · by_cases h1 : x = 60
        · subst h1; simp at hc; omega
        · by_cases h2 : x = 62
          · subst h2; simp [h1] at hc; omega
          · by_cases h3 : x = 38
            · subst h3; simp [h1, h2] at hc; omega
            · simp [h1, h2, h3] at hc
              subst hc
              exact ⟨h1, h2, h3⟩
      · exact ih c hc

/-! ### JSON number grammar (`json.x:167-217`) -/

def jsonIsDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def jsonTakeDigits : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
      if jsonIsDigit c then
        let (ds, r) := jsonTakeDigits cs
        (c :: ds, r)
      else ([], c :: cs)

theorem jsonTakeDigits_split (t : List Nat) :
    t = (jsonTakeDigits t).1 ++ (jsonTakeDigits t).2 := by
  induction t with
  | nil => rfl
  | cons c cs ih =>
      unfold jsonTakeDigits
      by_cases h : jsonIsDigit c = true
      · rw [if_pos h]
        dsimp only
        rw [List.cons_append, ← ih]
      · rw [if_neg h]
        rfl

def jsonParseIntPart : List Nat → Option (List Nat × List Nat)
  | [] => none
  | 48 :: [] => some ([48], [])
  | 48 :: c :: cs =>
      if jsonIsDigit c then none else some ([48], c :: cs)
  | c :: cs =>
      if 49 ≤ c ∧ c ≤ 57 then
        let (ds, r) := jsonTakeDigits cs
        some (c :: ds, r)
      else none

def jsonParseFrac : List Nat → Option (List Nat × List Nat)
  | 46 :: rest =>
      let (ds, r) := jsonTakeDigits rest
      if ds.isEmpty then none else some (46 :: ds, r)
  | rest => some ([], rest)

def jsonParseExp : List Nat → Option (List Nat × List Nat)
  | c :: rest =>
      if c = 101 ∨ c = 69 then
        let (sgn, rest1) :=
          match rest with
          | 43 :: r => ([43], r)
          | 45 :: r => ([45], r)
          | r => ([], r)
        let (ds, r) := jsonTakeDigits rest1
        if ds.isEmpty then none else some (c :: (sgn ++ ds), r)
      else some ([], c :: rest)
  | [] => some ([], [])

def jsonParseNumber (input : List Nat) : Option (List Nat × List Nat) :=
  let (sgn, rest) :=
    match input with
    | 45 :: r => ([45], r)
    | r => ([], r)
  match jsonParseIntPart rest with
  | none => none
  | some (ip, rest1) =>
      match jsonParseFrac rest1 with
      | none => none
      | some (fp, rest2) =>
          match jsonParseExp rest2 with
          | none => none
          | some (ep, rest3) => some (sgn ++ ip ++ fp ++ ep, rest3)

/-- Concrete acceptance: `0`, `12`, `-12.5e+3`, `1E9`, `0.5`. -/
theorem jsonParseNumber_accepts :
    jsonParseNumber [48] = some ([48], []) ∧
    jsonParseNumber [49, 50] = some ([49, 50], []) ∧
    jsonParseNumber [45, 49, 50, 46, 53, 101, 43, 51] =
      some ([45, 49, 50, 46, 53, 101, 43, 51], []) ∧
    jsonParseNumber [49, 69, 57] = some ([49, 69, 57], []) ∧
    jsonParseNumber [48, 46, 53] = some ([48, 46, 53], []) := by
  decide

/-- Concrete rejection: leading zero, leading plus, bare minus, missing
    fraction/exponent digits (`json.x:167-217`). -/
theorem jsonParseNumber_rejects :
    jsonParseNumber [48, 49] = none ∧
    jsonParseNumber [43, 49] = none ∧
    jsonParseNumber [45] = none ∧
    jsonParseNumber [49, 46] = none ∧
    jsonParseNumber [49, 101] = none ∧
    jsonParseNumber [49, 101, 43] = none ∧
    jsonParseNumber [45, 48, 48] = none := by
  decide



/-! ## 5. PEM (`stdlib/core/encoding/pem.x`) -/

/-- ASCII codes for `"-----BEGIN "`, `"-----END "`, and `"-----"`. -/
def pemBeginPrefix : List Nat := [45, 45, 45, 45, 45, 66, 69, 71, 73, 78, 32]
def pemEndPrefix : List Nat := [45, 45, 45, 45, 45, 69, 78, 68, 32]
def pemDashes : List Nat := [45, 45, 45, 45, 45]

structure PemBlock where
  blockType : List Nat
  headers : List (List Nat × List Nat)
  data : List Nat

def pemHeaderLine (kv : List Nat × List Nat) : List Nat :=
  kv.1 ++ [58, 32] ++ kv.2

/-- Split a base64 body into 64-column lines (`pem.x:39-48`). -/
def pemChunks64Aux : Nat → List Nat → List (List Nat)
  | 0, s => if s.isEmpty then [] else [s]
  | n + 1, s =>
      if s.isEmpty then [] else s.take 64 :: pemChunks64Aux n (s.drop 64)

def pemChunks64 (s : List Nat) : List (List Nat) :=
  pemChunks64Aux s.length s

theorem pemChunks64Aux_flatten (s : List Nat) :
    ∀ n, s.length ≤ n → (pemChunks64Aux n s).flatMap (fun l => l) = s := by
  intro n
  induction n generalizing s with
  | zero =>
      intro h
      have hs : s = [] := List.length_eq_zero_iff.mp (by omega)
      subst hs
      simp [pemChunks64Aux]
  | succ n ih =>
      intro h
      by_cases he : s.isEmpty = true
      · have hs : s = [] := List.isEmpty_iff.mp he
        subst hs
        simp [pemChunks64Aux]
      · rw [pemChunks64Aux]
        simp only [he, Bool.false_eq_true, if_false]
        have hlen : (s.drop 64).length ≤ n := by
          have hdrop := List.length_drop (i := 64) (l := s)
          have hne : 0 < s.length := by
            cases s with
            | nil => simp at he
            | cons _ _ => simp
          omega
        rw [List.flatMap_cons, ih (s.drop 64) hlen]
        exact List.take_append_drop 64 s

theorem pemChunks64_flatten (s : List Nat) :
    (pemChunks64 s).flatMap (fun l => l) = s :=
  pemChunks64Aux_flatten s s.length (Nat.le_refl _)

/-- Flatten rendered lines, each terminated by LF (`pem.x:19-53`). -/
def pemRenderLines : List (List Nat) → List Nat
  | [] => []
  | l :: ls => l ++ 10 :: pemRenderLines ls

/-- Split text into lines on LF; a trailing LF does not create an empty line. -/
def pemSplitLinesAux (cur : List Nat) : List Nat → List (List Nat)
  | [] => if cur.isEmpty then [] else [cur]
  | c :: cs =>
      if c = 10 then cur :: pemSplitLinesAux [] cs
      else pemSplitLinesAux (cur ++ [c]) cs

def pemSplitLines (text : List Nat) : List (List Nat) :=
  pemSplitLinesAux [] text

theorem pemSplitLinesAux_line (acc l rest : List Nat)
    (hl : ∀ c ∈ l, c ≠ 10) :
    pemSplitLinesAux acc (l ++ 10 :: rest) = (acc ++ l) :: pemSplitLinesAux [] rest := by
  induction l generalizing acc with
  | nil => simp [pemSplitLinesAux]
  | cons c cs ih =>
      have hc : c ≠ 10 := hl c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 10 := fun x hx => hl x (by simp [hx])
      rw [List.cons_append]
      have hstep : pemSplitLinesAux acc (c :: (cs ++ 10 :: rest)) =
          pemSplitLinesAux (acc ++ [c]) (cs ++ 10 :: rest) := by
        simp [pemSplitLinesAux, hc]
      rw [hstep, ih (acc ++ [c]) hcs]
      simp [List.append_assoc]

theorem pemSplitLines_render (lines : List (List Nat))
    (hl : ∀ l ∈ lines, ∀ c ∈ l, c ≠ 10) :
    pemSplitLines (pemRenderLines lines) = lines := by
  induction lines with
  | nil => rfl
  | cons l ls ih =>
      have hline : ∀ c ∈ l, c ≠ 10 := hl l (by simp)
      have hls : ∀ x ∈ ls, ∀ c ∈ x, c ≠ 10 := fun x hx => hl x (by simp [hx])
      change pemSplitLinesAux [] (l ++ 10 :: pemRenderLines ls) = l :: ls
      rw [pemSplitLinesAux_line [] l (pemRenderLines ls) hline]
      simp only [List.nil_append]
      rw [show pemSplitLinesAux [] (pemRenderLines ls) = pemSplitLines (pemRenderLines ls) from rfl]
      rw [ih hls]

/-- Encode a PEM block as lines: BEGIN line, header lines, optional blank
    separator line, 64-column body lines, END line (`pem.x:19-53`). -/
def pemEncodeLines (typ : List Nat) (headers : List (List Nat × List Nat))
    (b64 : List Nat) : List (List Nat) :=
  (pemBeginPrefix ++ typ ++ pemDashes) ::
    (headers.map pemHeaderLine ++
      (if headers.isEmpty then [] else [[]]) ++
      pemChunks64 b64 ++
      [pemEndPrefix ++ typ ++ pemDashes])

/-- Prefix matcher. -/
def pemDropPrefix : List Nat → List Nat → Option (List Nat)
  | [], l => some l
  | p :: ps, l =>
      match l with
      | [] => none
      | c :: cs => if c = p then pemDropPrefix ps cs else none

theorem pemDropPrefix_append (pre rest : List Nat) :
    pemDropPrefix pre (pre ++ rest) = some rest := by
  induction pre with
  | nil => rfl
  | cons p ps ih =>
      simp [pemDropPrefix, ih]

/-- Extract the block type from a BEGIN line (`pem.x:87-115`). -/
def pemBeginType (l : List Nat) : Option (List Nat) :=
  match pemDropPrefix pemBeginPrefix l with
  | none => none
  | some rest =>
      if 5 ≤ rest.length then
        match pemDropPrefix pemDashes rest.reverse with
        | some revTyp => some revTyp.reverse
        | none => none
      else none

theorem pemDashes_reverse : pemDashes.reverse = pemDashes := by decide

theorem pemBeginType_begin (typ : List Nat) :
    pemBeginType (pemBeginPrefix ++ typ ++ pemDashes) = some typ := by
  unfold pemBeginType
  rw [List.append_assoc, pemDropPrefix_append]
  dsimp only
  have hrev : (typ ++ pemDashes).reverse = pemDashes ++ typ.reverse := by
    rw [List.reverse_append, pemDashes_reverse]
  have hlen : 5 ≤ (typ ++ pemDashes).length := by simp [pemDashes]
  rw [if_pos hlen, hrev, pemDropPrefix_append]
  simp

/-- Split a header line at the first `:`; spaces after it are skipped
    (`pem.x:136-149`). -/
def pemDropSpaces : List Nat → List Nat
  | [] => []
  | c :: cs => if c = 32 then pemDropSpaces cs else c :: cs

def pemSplitColon : List Nat → Option (List Nat × List Nat)
  | [] => none
  | c :: cs =>
      if c = 58 then some ([], pemDropSpaces cs)
      else
        match pemSplitColon cs with
        | some (k, v) => some (c :: k, v)
        | none => none

theorem pemDropSpaces_of_not_space (v : List Nat) (hv : ∀ r, v ≠ 32 :: r) :
    pemDropSpaces v = v := by
  cases v with
  | nil => rfl
  | cons c cs =>
      have hc : c ≠ 32 := by
        intro h; exact hv cs (by simp [h])
      simp [pemDropSpaces, hc]

theorem pemSplitColon_append (key rest : List Nat) (hkey : ∀ c ∈ key, c ≠ 58) :
    pemSplitColon (key ++ 58 :: rest) = some (key, pemDropSpaces rest) := by
  induction key with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 58 := hkey c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 58 := fun x hx => hkey x (by simp [hx])
      rw [List.cons_append]
      have hstep : pemSplitColon (c :: (cs ++ 58 :: rest)) =
          (match pemSplitColon (cs ++ 58 :: rest) with
           | some (k, v) => some (c :: k, v)
           | none => none) := by
        simp [pemSplitColon, hc]
      rw [hstep, ih hcs]

theorem pemSplitColon_none_of_no_colon (l : List Nat)
    (h : ∀ c ∈ l, c ≠ 58) : pemSplitColon l = none := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 58 := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 58 := fun x hx => h x (by simp [hx])
      have hstep : pemSplitColon (c :: cs) =
          (match pemSplitColon cs with
           | some (k, v) => some (c :: k, v)
           | none => none) := by
        simp [pemSplitColon, hc]
      rw [hstep, ih hcs]

/-- Parse header lines until a blank or non-header line (`pem.x:118-151`). -/
def pemParseHeaders : List (List Nat) → List (List Nat × List Nat) × List (List Nat)
  | [] => ([], [])
  | l :: ls =>
      if l.isEmpty then ([], ls)
      else
        match pemSplitColon l with
        | some kv =>
            let r := pemParseHeaders ls
            (kv :: r.1, r.2)
        | none => ([], l :: ls)

theorem pemParseHeaders_format (hs : List (List Nat × List Nat)) (rest : List (List Nat))
    (hok : ∀ kv ∈ hs, (∀ c ∈ kv.1, c ≠ 58) ∧ (∀ r, kv.2 ≠ 32 :: r))
    (hrest : rest = [] ∨ ∃ l ls, rest = l :: ls ∧ l ≠ [] ∧ pemSplitColon l = none) :
    pemParseHeaders ((hs.map pemHeaderLine) ++ (if hs.isEmpty then [] else [[]]) ++ rest) =
      (hs, rest) := by
  induction hs with
  | nil =>
      simp only [List.map_nil, List.isEmpty_nil, if_true, List.nil_append]
      rcases hrest with rfl | ⟨l, ls, rfl, hne, hsplit⟩
      · rfl
      · have hne' : l.isEmpty = false := by
          cases l with
          | nil => exact absurd rfl hne
          | cons _ _ => rfl
        rw [pemParseHeaders.eq_2]
        simp [hne', hsplit]
  | cons kv restHs ih =>
      have hkv := hok kv (by simp)
      have hrestHs : ∀ x ∈ restHs, (∀ c ∈ x.1, c ≠ 58) ∧ (∀ r, x.2 ≠ 32 :: r) :=
        fun x hx => hok x (by simp [hx])
      have hline_eq : pemHeaderLine kv = kv.1 ++ 58 :: (32 :: kv.2) := by
        simp [pemHeaderLine, List.append_assoc]
      have hsplit := pemSplitColon_append kv.1 (32 :: kv.2) hkv.1
      have hval : pemDropSpaces (32 :: kv.2) = kv.2 := by
        have hdrop : pemDropSpaces (32 :: kv.2) = pemDropSpaces kv.2 := by
          simp [pemDropSpaces]
        rw [hdrop]
        exact pemDropSpaces_of_not_space kv.2 hkv.2
      have hne : pemHeaderLine kv ≠ [] := by
        simp [pemHeaderLine]
      have hne' : (pemHeaderLine kv).isEmpty = false := by
        cases h : pemHeaderLine kv with
        | nil => exact absurd h hne
        | cons _ _ => rfl
      cases restHs with
      | nil =>
          simp only [List.map_cons, List.map_nil, List.isEmpty_cons, Bool.false_eq_true,
            if_false, List.cons_append, List.nil_append]
          rw [pemParseHeaders.eq_2]
          simp [hne', hline_eq, hsplit, hval]
          rw [pemParseHeaders.eq_2]
          simp
      | cons x xs =>
          have ihx : pemParseHeaders (pemHeaderLine x :: (List.map pemHeaderLine xs ++ [[]] ++ rest)) =
              (x :: xs, rest) := by
            have h0 := ih hrestHs
            simpa [List.map_cons, List.append_assoc] using h0
          simp only [List.map_cons, List.isEmpty_cons, Bool.false_eq_true,
            if_false, List.cons_append]
          rw [pemParseHeaders.eq_2]
          rw [show (pemHeaderLine kv).isEmpty = false from hne']
          simp only [Bool.false_eq_true, if_false]
          rw [hline_eq, hsplit, hval]
          dsimp only
          rw [ihx]

/-- Collect body lines until the END marker line (`pem.x:152-182`). -/
def pemEndLine (typ : List Nat) : List Nat :=
  pemEndPrefix ++ typ ++ pemDashes

def pemCollectBody (typ : List Nat) : List (List Nat) → List Nat →
    List Nat × List (List Nat) × Bool
  | [], acc => (acc, [], false)
  | l :: ls, acc =>
      if l == pemEndLine typ then (acc, ls, true)
      else pemCollectBody typ ls (acc ++ l)

def pemFindBegin : List (List Nat) → Option (List Nat × List (List Nat))
  | [] => none
  | l :: ls =>
      match pemBeginType l with
      | some typ => some (typ, ls)
      | none => pemFindBegin ls

def pemDecodeLines (lines : List (List Nat)) :
    Option (List Nat × List (List Nat × List Nat) × List Nat) :=
  match pemFindBegin lines with
  | none => none
  | some (typ, rest) =>
      let hdr := pemParseHeaders rest
      let body := pemCollectBody typ hdr.2 []
      if body.2.2 then some (typ, hdr.1, body.1) else none

/-- Chunk characters come from the original base64 body. -/
theorem pemChunks64Aux_chars (s : List Nat) :
    ∀ n l, l ∈ pemChunks64Aux n s → ∀ c ∈ l, c ∈ s := by
  intro n
  induction n generalizing s with
  | zero =>
      intro l hl c hc
      by_cases he : s.isEmpty = true
      · simp [pemChunks64Aux, he] at hl
      · simp only [pemChunks64Aux, he, Bool.false_eq_true, if_false,
          List.mem_singleton] at hl
        subst hl
        exact hc
  | succ n ih =>
      intro l hl c hc
      by_cases he : s.isEmpty = true
      · simp [pemChunks64Aux, he] at hl
      · rw [pemChunks64Aux] at hl
        simp only [he, Bool.false_eq_true, if_false, List.mem_cons] at hl
        rcases hl with rfl | hl
        · exact List.mem_of_mem_take hc
        · exact List.mem_of_mem_drop (ih (s.drop 64) l hl c hc)

/-- Chunk lines are non-empty. -/
theorem pemChunks64Aux_nonempty (s : List Nat) :
    ∀ n l, l ∈ pemChunks64Aux n s → l ≠ [] := by
  intro n
  induction n generalizing s with
  | zero =>
      intro l hl
      by_cases he : s.isEmpty = true
      · simp [pemChunks64Aux, he] at hl
      · simp only [pemChunks64Aux, he, Bool.false_eq_true, if_false,
          List.mem_singleton] at hl
        subst hl
        intro h
        apply he
        simp [h]
  | succ n ih =>
      intro l hl
      by_cases he : s.isEmpty = true
      · simp [pemChunks64Aux, he] at hl
      · rw [pemChunks64Aux] at hl
        simp only [he, Bool.false_eq_true, if_false, List.mem_cons] at hl
        rcases hl with rfl | hl
        · intro h
          have hlen : (List.take 64 s).length = 0 := by simp [h]
          rw [List.length_take] at hlen
          have hpos : 0 < s.length := by
            cases s with
            | nil => simp at he
            | cons _ _ => simp
          by_cases hlt : s.length < 64
          · rw [Nat.min_eq_right (Nat.le_of_lt hlt)] at hlen
            omega
          · rw [Nat.min_eq_left (Nat.le_of_not_lt hlt)] at hlen
            omega
        · exact ih (s.drop 64) l hl

theorem pemChunks64_chars (s : List Nat) (l : List Nat) (hl : l ∈ pemChunks64 s) :
    ∀ c ∈ l, c ∈ s :=
  pemChunks64Aux_chars s s.length l hl

theorem pemChunks64_nonempty (s : List Nat) (l : List Nat) (hl : l ∈ pemChunks64 s) :
    l ≠ [] :=
  pemChunks64Aux_nonempty s s.length l hl

/-- Collecting body chunks followed by the matching END line yields the
    concatenation of the chunks. -/
theorem pemCollectBody_chunks (typ : List Nat) (chunks : List (List Nat))
    (acc : List Nat) (hnoend : ∀ l ∈ chunks, l ≠ pemEndLine typ) :
    pemCollectBody typ (chunks ++ [pemEndLine typ]) acc =
      (acc ++ chunks.flatMap (fun l => l), [], true) := by
  induction chunks generalizing acc with
  | nil =>
      simp [pemCollectBody]
  | cons l ls ih =>
      have hl : l ≠ pemEndLine typ := hnoend l (by simp)
      have hne : (l == pemEndLine typ) = false := by
        simp [beq_iff_eq, hl]
      have hls : ∀ x ∈ ls, x ≠ pemEndLine typ := fun x hx => hnoend x (by simp [hx])
      simp only [List.cons_append, pemCollectBody, hne, Bool.false_eq_true, if_false]
      rw [ih (acc ++ l) hls]
      simp [List.flatMap_cons, List.append_assoc]

/-- Reverse of `pemEncodeLines` for blocks without headers (the body lines
    carry only base64 characters: no colon and no dash).  `b64` is the exact
    base64 text that `pem_decode` would feed to `base64.decode`. -/
theorem pemDecodeLines_encode_no_headers (typ : List Nat) (b64 : List Nat)
    (hcolTyp : ∀ c ∈ typ, c ≠ 58)
    (hnoDash : ∀ c ∈ b64, c ≠ 45)
    (hcolB64 : ∀ c ∈ b64, c ≠ 58) :
    pemDecodeLines (pemEncodeLines typ [] b64) = some (typ, [], b64) := by
  have hchunks : pemChunks64 b64 = pemChunks64 b64 := rfl
  have hcharsChunks : ∀ l ∈ pemChunks64 b64, ∀ c ∈ l, c ∈ b64 :=
    fun l hl c hc => pemChunks64_chars b64 l hl c hc
  have hnoDashChunk : ∀ l ∈ pemChunks64 b64, ∀ c ∈ l, c ≠ 45 :=
    fun l hl c hc => hnoDash c (hcharsChunks l hl c hc)
  have hendNoColon : ∀ c ∈ pemEndLine typ, c ≠ 58 := by
    intro c hc
    by_cases hmem : c ∈ typ
    · exact hcolTyp c hmem
    · simp only [pemEndLine, pemEndPrefix, pemDashes, List.mem_append, List.mem_cons,
        List.not_mem_nil, or_false, hmem, or_false] at hc
      omega
  have hchunkNoColon : ∀ l ∈ pemChunks64 b64, ∀ c ∈ l, c ≠ 58 :=
    fun l hl c hc => hcolB64 c (hcharsChunks l hl c hc)
  have hsplitChunks : ∀ l ∈ pemChunks64 b64, pemSplitColon l = none :=
    fun l hl => pemSplitColon_none_of_no_colon l (hchunkNoColon l hl)
  have hsplitEnd : pemSplitColon (pemEndLine typ) = none :=
    pemSplitColon_none_of_no_colon _ hendNoColon
  have hparse : pemParseHeaders (pemChunks64 b64 ++ [pemEndLine typ]) =
      ([], pemChunks64 b64 ++ [pemEndLine typ]) := by
    apply pemParseHeaders_format [] (pemChunks64 b64 ++ [pemEndLine typ])
    · simp
    · cases hc : pemChunks64 b64 with
      | nil =>
          simp only [List.nil_append]
          right
          refine ⟨pemEndLine typ, [], by rfl, ?_, hsplitEnd⟩
          simp [pemEndLine, pemEndPrefix, pemDashes]
      | cons l ls =>
          simp only [List.cons_append]
          right
          refine ⟨l, ls ++ [pemEndLine typ], by rfl, pemChunks64_nonempty b64 l (by simp [hc]), ?_⟩
          exact hsplitChunks l (by simp [hc])
  have hnoEndChunk : ∀ l ∈ pemChunks64 b64, l ≠ pemEndLine typ := by
    intro l hl heq
    have h45 : 45 ∈ pemEndLine typ := by simp [pemEndLine, pemEndPrefix, pemDashes]
    have hmem : 45 ∈ l := by rw [heq]; exact h45
    exact hnoDashChunk l hl 45 hmem rfl
  have hbody := pemCollectBody_chunks typ (pemChunks64 b64) [] hnoEndChunk
  rw [pemChunks64_flatten] at hbody
  -- assemble decode
  unfold pemDecodeLines
  have hfind : pemFindBegin (pemEncodeLines typ [] b64) =
      some (typ, pemChunks64 b64 ++ [pemEndLine typ]) := by
    have hlines : pemEncodeLines typ [] b64 =
        (pemBeginPrefix ++ typ ++ pemDashes) :: (pemChunks64 b64 ++ [pemEndLine typ]) := by
      simp [pemEncodeLines, pemEndLine, List.append_assoc]
    rw [hlines]
    unfold pemFindBegin
    rw [pemBeginType_begin]
  rw [hfind]
  dsimp only
  rw [hparse]
  dsimp only
  rw [hbody]
  rfl

/-- Apply a base64 decoder to the parsed PEM body, mirroring
    `pem_decode`'s final `base64.decode` call (`pem.x:183-190`). -/
def pemDecodeBlock (b64decode : List Nat → Option (List Nat))
    (lines : List (List Nat)) : Option PemBlock :=
  match pemDecodeLines lines with
  | some (typ, hs, b64) =>
      match b64decode b64 with
      | some data => some ⟨typ, hs, data⟩
      | none => none
  | none => none

/-- End-to-end PEM round-trip (no headers) conditional on the base64 codec
    contract: if `b64decode (b64enc d) = some d`, decoding the encoded PEM
    lines recovers the original block type and data. -/
theorem pemDecodeBlock_roundtrip (b64decode : List Nat → Option (List Nat))
    (typ : List Nat) (b64 : List Nat) (data : List Nat)
    (hcolTyp : ∀ c ∈ typ, c ≠ 58)
    (hnoDash : ∀ c ∈ b64, c ≠ 45)
    (hcolB64 : ∀ c ∈ b64, c ≠ 58)
    (hdec : b64decode b64 = some data) :
    pemDecodeBlock b64decode (pemEncodeLines typ [] b64) =
      some ⟨typ, [], data⟩ := by
  unfold pemDecodeBlock
  rw [pemDecodeLines_encode_no_headers typ b64 hcolTyp hnoDash hcolB64]
  simp [hdec]

/-! ### JSON number grammar characterization (second-round deepening) -/

/-- A suffix that cannot be extended by the digit scanner: empty or starts
    with a non-digit character. -/
def jsonNotDigitStart : List Nat → Prop
  | [] => True
  | c :: _ => jsonIsDigit c = false

theorem jsonIsDigit_true_iff' (c : Nat) :
    jsonIsDigit c = true ↔ 48 ≤ c ∧ c ≤ 57 := by
  unfold jsonIsDigit
  simp

theorem jsonIsDigit_false_iff (c : Nat) :
    jsonIsDigit c = false ↔ ¬ (48 ≤ c ∧ c ≤ 57) := by
  unfold jsonIsDigit
  by_cases h : 48 ≤ c ∧ c ≤ 57 <;> simp [h]

/-- Digit scanner characterization: scans an all-digit prefix, then stops at
    the first non-digit. -/
theorem jsonTakeDigits_digits_stop (l rest : List Nat)
    (hdig : ∀ c ∈ l, jsonIsDigit c = true)
    (hstop : jsonNotDigitStart rest) :
    jsonTakeDigits (l ++ rest) = (l, rest) := by
  induction l with
  | nil =>
      cases rest with
      | nil => rfl
      | cons c cs =>
        have hc : jsonIsDigit c = false := hstop
        simp [jsonTakeDigits, hc]
  | cons c cs ih =>
      have hc : jsonIsDigit c = true := hdig c (by simp)
      have hcs : ∀ x ∈ cs, jsonIsDigit x = true := fun x hx => hdig x (by simp [hx])
      rw [List.cons_append]
      simp only [jsonTakeDigits]
      rw [if_pos hc]
      rw [ih hcs]

theorem jsonTakeDigits_digits (t : List Nat) :
    ∀ c ∈ (jsonTakeDigits t).1, jsonIsDigit c = true := by
  induction t with
  | nil => simp [jsonTakeDigits]
  | cons c cs ih =>
      cases hc : jsonIsDigit c with
      | true =>
          simp only [jsonTakeDigits, hc, if_true]
          intro x hx
          simp only [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hc
          · exact ih x hx
      | false =>
          simp [jsonTakeDigits, hc]

theorem jsonTakeDigits_notDigitStart (t : List Nat) :
    jsonNotDigitStart (jsonTakeDigits t).2 := by
  induction t with
  | nil => trivial
  | cons c cs ih =>
      cases hc : jsonIsDigit c with
      | true =>
          simp only [jsonTakeDigits, hc, if_true]
          exact ih
      | false =>
          simp [jsonTakeDigits, hc, jsonNotDigitStart, hc]

/-- Predicate for a JSON integer part (no leading zeros except `0`). -/
def JsonIntPart : List Nat → Prop
  | [] => False
  | c :: cs =>
      if c = 48 then cs = []
      else 49 ≤ c ∧ c ≤ 57 ∧ ∀ d ∈ cs, 48 ≤ d ∧ d ≤ 57

theorem jsonParseIntPart_some_props (t ip r : List Nat)
    (h : jsonParseIntPart t = some (ip, r)) :
    t = ip ++ r ∧ JsonIntPart ip ∧ jsonNotDigitStart r := by
  cases t with
  | nil => simp [jsonParseIntPart] at h
  | cons c cs =>
    by_cases hc : c = 48
    · subst hc
      cases cs with
      | nil =>
          simp only [jsonParseIntPart, Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨rfl, rfl⟩
          exact ⟨rfl, by simp [JsonIntPart], trivial⟩
      | cons c' cs' =>
          cases hd : jsonIsDigit c' with
          | true => simp [jsonParseIntPart, hd] at h
          | false =>
              simp only [jsonParseIntPart, hd, Bool.false_eq_true, if_false,
                Option.some.injEq, Prod.mk.injEq] at h
              rcases h with ⟨rfl, rfl⟩
              exact ⟨rfl, by simp [JsonIntPart], hd⟩
    · have hstep : jsonParseIntPart (c :: cs) =
          if 49 ≤ c ∧ c ≤ 57 then
            (let p := jsonTakeDigits cs; some (c :: p.1, p.2))
          else none := by
        unfold jsonParseIntPart
        simp [hc]
      rw [hstep] at h
      by_cases hrange : 49 ≤ c ∧ c ≤ 57
      · rw [if_pos hrange] at h
        dsimp only at h
        have hsplit := jsonTakeDigits_split cs
        have hdig := jsonTakeDigits_digits cs
        have hrest := jsonTakeDigits_notDigitStart cs
        rw [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨h1, h2⟩
        have hip : ip = c :: (jsonTakeDigits cs).1 := h1.symm
        have hr : r = (jsonTakeDigits cs).2 := h2.symm
        subst ip
        subst r
        refine ⟨?_, ?_, hrest⟩
        · rw [List.cons_append, ← hsplit]
        · simp only [JsonIntPart, hc, if_false]
          refine ⟨hrange.1, hrange.2, ?_⟩
          intro d hd
          exact (jsonIsDigit_true_iff' d).mp (hdig d hd)
      · rw [if_neg hrange] at h
        simp at h

theorem jsonParseIntPart_accepts_append (l tail : List Nat)
    (hl : JsonIntPart l) (hstop : jsonNotDigitStart tail) :
    jsonParseIntPart (l ++ tail) = some (l, tail) := by
  cases l with
  | nil => simp [JsonIntPart] at hl
  | cons c cs =>
    by_cases hc : c = 48
    · subst hc
      simp only [JsonIntPart] at hl
      by_cases hcs : cs = []
      · subst hcs
        cases tail with
        | nil => simp [jsonParseIntPart]
        | cons t ts =>
          have htf : jsonIsDigit t = false := hstop
          simp [jsonParseIntPart, htf]
      · simp [hcs] at hl
    · have hdef : jsonParseIntPart (c :: (cs ++ tail)) =
          if 49 ≤ c ∧ c ≤ 57 then
            (let p := jsonTakeDigits (cs ++ tail); some (c :: p.1, p.2))
          else none := by
        unfold jsonParseIntPart
        simp [hc]
      rw [List.cons_append]
      rw [hdef]
      simp only [JsonIntPart, hc, if_false] at hl
      rcases hl with ⟨h1, h2, hdig⟩
      have hdig' : ∀ d ∈ cs, jsonIsDigit d = true :=
        fun d hd => (jsonIsDigit_true_iff' d).mpr (hdig d hd)
      have htake := jsonTakeDigits_digits_stop cs tail hdig' hstop
      rw [if_pos ⟨h1, h2⟩]
      dsimp only
      rw [htake]

theorem jsonParseIntPart_complete (l : List Nat) (hl : JsonIntPart l) :
    jsonParseIntPart l = some (l, []) := by
  have h := jsonParseIntPart_accepts_append l [] hl trivial
  simpa using h

/-- Predicate for an optional JSON fraction part. -/
def JsonOptFrac : List Nat → Prop
  | [] => True
  | c :: cs =>
      if c = 46 then cs ≠ [] ∧ ∀ d ∈ cs, 48 ≤ d ∧ d ≤ 57
      else False

theorem jsonParseFrac_some_props (t fp r : List Nat)
    (h : jsonParseFrac t = some (fp, r)) :
    t = fp ++ r ∧ JsonOptFrac fp := by
  cases t with
  | nil =>
      simp only [jsonParseFrac, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      exact ⟨rfl, trivial⟩
  | cons c cs =>
    by_cases hc : c = 46
    · subst hc
      unfold jsonParseFrac at h
      dsimp only at h
      cases he : (jsonTakeDigits cs).1.isEmpty with
      | true => simp [he] at h
      | false =>
          simp only [he, Bool.false_eq_true, if_false, Option.some.injEq,
            Prod.mk.injEq] at h
          rcases h with ⟨h1, h2⟩
          have hfp : fp = 46 :: (jsonTakeDigits cs).1 := h1.symm
          have hr : r = (jsonTakeDigits cs).2 := h2.symm
          subst fp
          subst r
          have hsplit := jsonTakeDigits_split cs
          have hdig := jsonTakeDigits_digits cs
          have hne : (jsonTakeDigits cs).1 ≠ [] := by
            intro hnil
            have : (jsonTakeDigits cs).1.isEmpty = true := by simp [hnil]
            rw [he] at this
            exact Bool.noConfusion this
          refine ⟨?_, ?_⟩
          · simp only [List.cons_append]
            rw [← hsplit]
          · simp only [JsonOptFrac, if_pos rfl]
            refine ⟨hne, ?_⟩
            intro d hd
            exact (jsonIsDigit_true_iff' d).mp (hdig d hd)
    · have hdef : jsonParseFrac (c :: cs) = some ([], c :: cs) := by
        unfold jsonParseFrac
        simp [hc]
      rw [hdef] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      exact ⟨rfl, by simp [JsonOptFrac, hc]⟩

theorem jsonParseFrac_accepts_append (l tail : List Nat)
    (hl : JsonOptFrac l) (hstop : jsonNotDigitStart tail)
    (hdot : l = [] → tail = [] ∨ ∃ c cs, tail = c :: cs ∧ c ≠ 46) :
    jsonParseFrac (l ++ tail) = some (l, tail) := by
  cases l with
  | nil =>
      rcases hdot rfl with htail | ⟨c, cs, rfl, hc⟩
      · subst htail; rfl
      · unfold jsonParseFrac
        simp [hc]
  | cons c cs =>
    by_cases hc : c = 46
    · subst hc
      simp only [JsonOptFrac, if_pos rfl] at hl
      rcases hl with ⟨hne, hdig⟩
      have hdig' : ∀ d ∈ cs, jsonIsDigit d = true :=
        fun d hd => (jsonIsDigit_true_iff' d).mpr (hdig d hd)
      have htake := jsonTakeDigits_digits_stop cs tail hdig' hstop
      have hempty : cs.isEmpty = false := by
        cases cs with
        | nil => exact absurd rfl hne
        | cons _ _ => rfl
      change jsonParseFrac (46 :: (cs ++ tail)) = some (46 :: cs, tail)
      simp only [jsonParseFrac, htake, hempty, Bool.false_eq_true, if_false]
    · simp only [JsonOptFrac, if_neg hc] at hl

theorem jsonParseFrac_complete (l : List Nat) (hl : JsonOptFrac l) :
    jsonParseFrac l = some (l, []) := by
  have h := jsonParseFrac_accepts_append l [] hl trivial (fun _ => Or.inl rfl)
  simpa using h

def JsonExpDigits (r : List Nat) : Prop :=
  r ≠ [] ∧ ∀ d ∈ r, 48 ≤ d ∧ d ≤ 57

/-- Predicate for an optional JSON exponent part. -/
def JsonOptExp : List Nat → Prop
  | [] => True
  | c :: rest =>
      if c = 101 ∨ c = 69 then
        if rest.head? = some 43 ∨ rest.head? = some 45 then
          JsonExpDigits rest.tail
        else JsonExpDigits rest
      else False

theorem jsonParseFrac_notDigitStart (t fp r : List Nat)
    (h : jsonParseFrac t = some (fp, r)) (hnd : jsonNotDigitStart t) :
    jsonNotDigitStart r := by
  cases t with
  | nil =>
      simp only [jsonParseFrac, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, rfl⟩
      trivial
  | cons c cs =>
    by_cases hc : c = 46
    · subst hc
      unfold jsonParseFrac at h
      dsimp only at h
      cases he : (jsonTakeDigits cs).1.isEmpty with
      | true => simp [he] at h
      | false =>
          simp only [he, Bool.false_eq_true, if_false, Option.some.injEq,
            Prod.mk.injEq] at h
          rcases h with ⟨_, h2⟩
          rw [← h2]
          exact jsonTakeDigits_notDigitStart cs
    · have hdef : jsonParseFrac (c :: cs) = some ([], c :: cs) := by
        unfold jsonParseFrac
        simp [hc]
      rw [hdef] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, rfl⟩
      exact hnd

def jsonExpSignSplit : List Nat → List Nat × List Nat
  | 43 :: r => ([43], r)
  | 45 :: r => ([45], r)
  | r => ([], r)

theorem jsonExpSignSplit_split (rest : List Nat) :
    rest = (jsonExpSignSplit rest).1 ++ (jsonExpSignSplit rest).2 := by
  cases rest with
  | nil => rfl
  | cons c cs =>
    by_cases h43 : c = 43
    · subst h43; rfl
    · by_cases h45 : c = 45
      · subst h45; rfl
      · simp [jsonExpSignSplit, h43, h45]

theorem jsonExpSignSplit_sign (rest : List Nat) :
    (jsonExpSignSplit rest).1 = [] ∨ (jsonExpSignSplit rest).1 = [43] ∨
      (jsonExpSignSplit rest).1 = [45] := by
  cases rest with
  | nil => left; rfl
  | cons c cs =>
    by_cases h43 : c = 43
    · subst h43; right; left; rfl
    · by_cases h45 : c = 45
      · subst h45; right; right; rfl
      · left; simp [jsonExpSignSplit, h43, h45]

theorem jsonParseExp_cons_eq (c : Nat) (rest : List Nat)
    (hc : c = 101 ∨ c = 69) :
    jsonParseExp (c :: rest) =
      (let p := jsonExpSignSplit rest
       let q := jsonTakeDigits p.2
       if q.1.isEmpty then none else some (c :: (p.1 ++ q.1), q.2)) := by
  unfold jsonParseExp
  dsimp only
  rw [if_pos hc]
  cases rest with
  | nil => rfl
  | cons r0 rs =>
    by_cases h43 : r0 = 43
    · subst h43; rfl
    · by_cases h45 : r0 = 45
      · subst h45; rfl
      · simp [jsonExpSignSplit, h43, h45]

theorem jsonExpDigits_optExp (c : Nat) (ds : List Nat)
    (hc : c = 101 ∨ c = 69) (h : JsonExpDigits ds) :
    JsonOptExp (c :: ds) := by
  rcases h with ⟨hne, hdig⟩
  cases ds with
  | nil => exact absurd rfl hne
  | cons d ds' =>
    have hd := hdig d (by simp)
    have hd43 : d ≠ 43 := by omega
    have hd45 : d ≠ 45 := by omega
    unfold JsonOptExp
    dsimp only
    rw [if_pos hc]
    simp [hd43, hd45]
    refine ⟨?_, ?_⟩
    · intro hnil
      exact hne (by simp [hnil])
    · intro x hx
      exact hdig x (by simp [hx])

theorem jsonExpDigits_prepend (c : Nat) (sgn ds : List Nat)
    (hc : c = 101 ∨ c = 69)
    (hs : sgn = [] ∨ sgn = [43] ∨ sgn = [45])
    (h : JsonExpDigits ds) :
    JsonOptExp (c :: (sgn ++ ds)) := by
  rcases hs with rfl | rfl | rfl
  · simpa using jsonExpDigits_optExp c ds hc h
  · simpa [JsonOptExp, hc] using h
  · simpa [JsonOptExp, hc] using h

theorem jsonParseExp_some_props (t ep r : List Nat)
    (h : jsonParseExp t = some (ep, r)) :
    t = ep ++ r ∧ JsonOptExp ep := by
  cases t with
  | nil =>
      simp only [jsonParseExp, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      exact ⟨rfl, trivial⟩
  | cons c rest =>
    by_cases hc : c = 101 ∨ c = 69
    · rw [jsonParseExp_cons_eq c rest hc] at h
      dsimp only at h
      cases he : (jsonTakeDigits (jsonExpSignSplit rest).2).1.isEmpty with
      | true => simp [he] at h
      | false =>
          simp only [he, Bool.false_eq_true, if_false, Option.some.injEq,
            Prod.mk.injEq] at h
          rcases h with ⟨h1, h2⟩
          have hqsplit := jsonTakeDigits_split (jsonExpSignSplit rest).2
          have hqdig := jsonTakeDigits_digits (jsonExpSignSplit rest).2
          have hqne : (jsonTakeDigits (jsonExpSignSplit rest).2).1 ≠ [] := by
            intro hnil
            have : (jsonTakeDigits (jsonExpSignSplit rest).2).1.isEmpty = true := by
              simp [hnil]
            rw [he] at this
            exact Bool.noConfusion this
          have hp := jsonExpSignSplit_split rest
          have hsign := jsonExpSignSplit_sign rest
          have hep : ep = c :: ((jsonExpSignSplit rest).1 ++
              (jsonTakeDigits (jsonExpSignSplit rest).2).1) := h1.symm
          have hr : r = (jsonTakeDigits (jsonExpSignSplit rest).2).2 := h2.symm
          subst ep
          subst r
          refine ⟨?_, ?_⟩
          · rw [List.cons_append]
            simp only [List.append_assoc]
            rw [← hqsplit, ← hp]
          · have hdigits : JsonExpDigits (jsonTakeDigits (jsonExpSignSplit rest).2).1 :=
              ⟨hqne, fun d hd => (jsonIsDigit_true_iff' d).mp (hqdig d hd)⟩
            exact jsonExpDigits_prepend c _ _ hc hsign hdigits
    · have hdef : jsonParseExp (c :: rest) = some ([], c :: rest) := by
        unfold jsonParseExp
        simp [hc]
      rw [hdef] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      exact ⟨rfl, trivial⟩

theorem jsonParseExp_notDigitStart (t ep r : List Nat)
    (h : jsonParseExp t = some (ep, r)) (hnd : jsonNotDigitStart t) :
    jsonNotDigitStart r := by
  cases t with
  | nil =>
      simp only [jsonParseExp, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, rfl⟩
      trivial
  | cons c rest =>
    by_cases hc : c = 101 ∨ c = 69
    · rw [jsonParseExp_cons_eq c rest hc] at h
      dsimp only at h
      cases he : (jsonTakeDigits (jsonExpSignSplit rest).2).1.isEmpty with
      | true => simp [he] at h
      | false =>
          simp only [he, Bool.false_eq_true, if_false, Option.some.injEq,
            Prod.mk.injEq] at h
          rcases h with ⟨_, h2⟩
          rw [← h2]
          exact jsonTakeDigits_notDigitStart (jsonExpSignSplit rest).2
    · have hdef : jsonParseExp (c :: rest) = some ([], c :: rest) := by
        unfold jsonParseExp
        simp [hc]
      rw [hdef] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, rfl⟩
      exact hnd

theorem jsonParseExp_accepts_append (l tail : List Nat)
    (hl : JsonOptExp l) (hstop : jsonNotDigitStart tail)
    (hne : l = [] → tail = [] ∨ ∃ c cs, tail = c :: cs ∧ c ≠ 101 ∧ c ≠ 69) :
    jsonParseExp (l ++ tail) = some (l, tail) := by
  cases l with
  | nil =>
      rcases hne rfl with htail | ⟨c, cs, rfl, hc1, hc2⟩
      · subst htail; rfl
      · unfold jsonParseExp
        simp [hc1, hc2]
  | cons c rest =>
    by_cases hc : c = 101 ∨ c = 69
    · cases rest with
      | nil =>
          simp [JsonOptExp, hc, JsonExpDigits] at hl
      | cons r0 rs =>
        by_cases h43 : r0 = 43
        · subst h43
          simp only [JsonOptExp, hc, if_true, List.head?_cons, Option.some.injEq,
            or_self, if_true, List.tail_cons, JsonExpDigits] at hl
          have htake := jsonTakeDigits_digits_stop rs tail
            (fun d hd => (jsonIsDigit_true_iff' d).mpr (hl.2 d hd)) hstop
          have hempty : rs.isEmpty = false := by
            cases rs with
            | nil => exact absurd rfl hl.1
            | cons _ _ => rfl
          change jsonParseExp (c :: (43 :: (rs ++ tail))) =
            some (c :: 43 :: rs, tail)
          rw [jsonParseExp_cons_eq c (43 :: (rs ++ tail)) hc]
          simp [jsonExpSignSplit, htake, hempty]
        · by_cases h45 : r0 = 45
          · subst h45
            simp only [JsonOptExp, hc, if_true, List.head?_cons, Option.some.injEq,
              if_true, List.tail_cons, JsonExpDigits] at hl
            have htake := jsonTakeDigits_digits_stop rs tail
              (fun d hd => (jsonIsDigit_true_iff' d).mpr (hl.2 d hd)) hstop
            have hempty : rs.isEmpty = false := by
              cases rs with
              | nil => exact absurd rfl hl.1
              | cons _ _ => rfl
            change jsonParseExp (c :: (45 :: (rs ++ tail))) =
              some (c :: 45 :: rs, tail)
            rw [jsonParseExp_cons_eq c (45 :: (rs ++ tail)) hc]
            simp [jsonExpSignSplit, htake, hempty]
          · have hl' : JsonExpDigits (r0 :: rs) := by
              simpa [JsonOptExp, hc, h43, h45] using hl
            have htake := jsonTakeDigits_digits_stop (r0 :: rs) tail
              (fun d hd => (jsonIsDigit_true_iff' d).mpr (hl'.2 d hd)) hstop
            have hempty : (r0 :: rs).isEmpty = false := rfl
            have htake' : jsonTakeDigits (r0 :: (rs ++ tail)) = (r0 :: rs, tail) := by
              simpa using htake
            change jsonParseExp (c :: (r0 :: (rs ++ tail))) =
              some (c :: r0 :: rs, tail)
            rw [jsonParseExp_cons_eq c (r0 :: (rs ++ tail)) hc]
            simp [jsonExpSignSplit, h43, h45, htake', hempty]
    · simp [JsonOptExp, hc] at hl

theorem jsonParseExp_complete (l : List Nat) (hl : JsonOptExp l) :
    jsonParseExp l = some (l, []) := by
  have h := jsonParseExp_accepts_append l [] hl trivial (fun _ => Or.inl rfl)
  simpa using h


theorem jsonNotDigitStart_append (a b : List Nat)
    (ha : jsonNotDigitStart a) (hb : jsonNotDigitStart b) :
    jsonNotDigitStart (a ++ b) := by
  cases a with
  | nil => exact hb
  | cons c cs => exact ha

theorem jsonOptFrac_notDigitStart (l : List Nat) (h : JsonOptFrac l) :
    jsonNotDigitStart l := by
  cases l with
  | nil => trivial
  | cons c cs =>
    by_cases hc : c = 46
    · subst hc
      have h46 : jsonIsDigit 46 = false := by decide
      exact h46
    · simp [JsonOptFrac, hc] at h

theorem jsonOptExp_notDigitStart (l : List Nat) (h : JsonOptExp l) :
    jsonNotDigitStart l := by
  cases l with
  | nil => trivial
  | cons c rest =>
    by_cases hc : c = 101 ∨ c = 69
    · have hnc : jsonIsDigit c = false := by
        rcases hc with rfl | rfl <;> decide
      exact hnc
    · simp [JsonOptExp, hc] at h

theorem jsonOptExp_head_not_dot (l : List Nat) (h : JsonOptExp l) (hne : l ≠ []) :
    ∃ c cs, l = c :: cs ∧ c ≠ 46 := by
  cases l with
  | nil => exact absurd rfl hne
  | cons c cs =>
    by_cases hc : c = 101 ∨ c = 69
    · refine ⟨c, cs, rfl, ?_⟩
      rcases hc with rfl | rfl <;> decide
    · simp [JsonOptExp, hc] at h

/-- Predicate for a JSON number body after the optional leading minus sign. -/
def JsonNumberTail (l : List Nat) : Prop :=
  ∃ ip fp ep : List Nat,
    JsonIntPart ip ∧ JsonOptFrac fp ∧ JsonOptExp ep ∧ l = ip ++ fp ++ ep

/-- Exact grammar of a complete JSON number (`-? int frac? exp?`). -/
def JsonNumberText (l : List Nat) : Prop :=
  JsonNumberTail l ∨ ∃ t, l = 45 :: t ∧ JsonNumberTail t

/-- The nested parse pipeline after the optional sign has been stripped. -/
def jsonParseNumberTail (sgn rest : List Nat) : Option (List Nat × List Nat) :=
  match jsonParseIntPart rest with
  | none => none
  | some (ip, rest1) =>
      match jsonParseFrac rest1 with
      | none => none
      | some (fp, rest2) =>
          match jsonParseExp rest2 with
          | none => none
          | some (ep, rest3) => some (sgn ++ ip ++ fp ++ ep, rest3)

theorem jsonParseNumber_nil : jsonParseNumber [] = none := by
  simp [jsonParseNumber, jsonParseIntPart]

theorem jsonParseNumber_minus (cs : List Nat) :
    jsonParseNumber (45 :: cs) = jsonParseNumberTail [45] cs := by
  unfold jsonParseNumber jsonParseNumberTail
  simp

theorem jsonParseNumber_cons (c : Nat) (cs : List Nat) (hc : c ≠ 45) :
    jsonParseNumber (c :: cs) = jsonParseNumberTail [] (c :: cs) := by
  unfold jsonParseNumber jsonParseNumberTail
  simp [hc]

theorem jsonParseNumberTail_some_props (sgn rest num r : List Nat)
    (h : jsonParseNumberTail sgn rest = some (num, r)) :
    ∃ ip fp ep : List Nat,
      JsonIntPart ip ∧ JsonOptFrac fp ∧ JsonOptExp ep ∧
      num = sgn ++ ip ++ fp ++ ep ∧
      rest = ip ++ fp ++ ep ++ r ∧ jsonNotDigitStart r := by
  unfold jsonParseNumberTail at h
  cases hi : jsonParseIntPart rest with
  | none => simp [hi] at h
  | some p =>
    rcases p with ⟨ip, rest1⟩
    simp only [hi] at h
    have hipProps := jsonParseIntPart_some_props rest ip rest1 hi
    rcases hipProps with ⟨hrest, hip, hnd1⟩
    cases hf : jsonParseFrac rest1 with
    | none => simp [hf] at h
    | some q =>
      rcases q with ⟨fp, rest2⟩
      simp only [hf] at h
      have hfpProps := jsonParseFrac_some_props rest1 fp rest2 hf
      rcases hfpProps with ⟨hrest1, hfp⟩
      have hnd2 := jsonParseFrac_notDigitStart rest1 fp rest2 hf hnd1
      cases he : jsonParseExp rest2 with
      | none => simp [he] at h
      | some r3p =>
        rcases r3p with ⟨ep, rest3⟩
        simp only [he] at h
        have hepProps := jsonParseExp_some_props rest2 ep rest3 he
        rcases hepProps with ⟨hrest2, hep⟩
        have hnd3 := jsonParseExp_notDigitStart rest2 ep rest3 he hnd2
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hnum, hrr⟩
        refine ⟨ip, fp, ep, hip, hfp, hep, hnum.symm, ?_, ?_⟩
        · calc rest = ip ++ rest1 := hrest
            _ = ip ++ (fp ++ rest2) := by rw [hrest1]
            _ = ip ++ (fp ++ (ep ++ rest3)) := by rw [hrest2]
            _ = (ip ++ fp ++ ep) ++ rest3 := by simp [List.append_assoc]
            _ = (ip ++ fp ++ ep) ++ r := by rw [hrr]
        · rw [← hrr]
          exact hnd3

theorem jsonParseNumber_some_props (input num r : List Nat)
    (h : jsonParseNumber input = some (num, r)) :
    input = num ++ r ∧ JsonNumberText num ∧ jsonNotDigitStart r := by
  cases input with
  | nil =>
      rw [jsonParseNumber_nil] at h
      simp at h
  | cons c cs =>
    by_cases hc : c = 45
    · subst hc
      rw [jsonParseNumber_minus cs] at h
      have ht := jsonParseNumberTail_some_props [45] cs num r h
      rcases ht with ⟨ip, fp, ep, hip, hfp, hep, hnum, hrest, hnd⟩
      refine ⟨?_, Or.inr ⟨ip ++ fp ++ ep, ?_, ⟨ip, fp, ep, hip, hfp, hep, rfl⟩⟩, hnd⟩
      · calc 45 :: cs = [45] ++ cs := rfl
          _ = [45] ++ (ip ++ fp ++ ep ++ r) := by rw [hrest]
          _ = ([45] ++ ip ++ fp ++ ep) ++ r := by simp [List.append_assoc]
          _ = num ++ r := by rw [hnum]
      · rw [hnum]
        simp [List.append_assoc]
    · rw [jsonParseNumber_cons c cs hc] at h
      have ht := jsonParseNumberTail_some_props [] (c :: cs) num r h
      rcases ht with ⟨ip, fp, ep, hip, hfp, hep, hnum, hrest, hnd⟩
      refine ⟨?_, Or.inl ⟨ip, fp, ep, hip, hfp, hep, ?_⟩, hnd⟩
      · calc c :: cs = [] ++ (c :: cs) := rfl
          _ = [] ++ (ip ++ fp ++ ep ++ r) := by rw [hrest]
          _ = ([] ++ ip ++ fp ++ ep) ++ r := by simp [List.append_assoc]
          _ = num ++ r := by rw [hnum]
      · simpa using hnum

theorem jsonParseNumberTail_accepts (sgn rest : List Nat)
    (h : JsonNumberTail rest) :
    jsonParseNumberTail sgn rest = some (sgn ++ rest, []) := by
  rcases h with ⟨ip, fp, ep, hip, hfp, hep, hrest⟩
  have hfpnd : jsonNotDigitStart fp := jsonOptFrac_notDigitStart fp hfp
  have hepnd : jsonNotDigitStart ep := jsonOptExp_notDigitStart ep hep
  have htailnd : jsonNotDigitStart (fp ++ ep) :=
    jsonNotDigitStart_append fp ep hfpnd hepnd
  have h1 : jsonParseIntPart (ip ++ (fp ++ ep)) = some (ip, fp ++ ep) :=
    jsonParseIntPart_accepts_append ip (fp ++ ep) hip htailnd
  have hdot : fp = [] → ep = [] ∨ ∃ c cs, ep = c :: cs ∧ c ≠ 46 := by
    intro hfp0
    by_cases he0 : ep = []
    · exact Or.inl he0
    · exact Or.inr (jsonOptExp_head_not_dot ep hep he0)
  have h2 : jsonParseFrac (fp ++ ep) = some (fp, ep) :=
    jsonParseFrac_accepts_append fp ep hfp hepnd hdot
  have h3 : jsonParseExp ep = some (ep, []) := jsonParseExp_complete ep hep
  rw [hrest]
  unfold jsonParseNumberTail
  rw [show ip ++ fp ++ ep = ip ++ (fp ++ ep) from by simp [List.append_assoc]]
  simp only [h1, h2, h3]
  simp [List.append_assoc]

theorem jsonParseNumber_complete_iff (input : List Nat) :
    jsonParseNumber input = some (input, []) ↔ JsonNumberText input := by
  constructor
  · intro h
    have hp := jsonParseNumber_some_props input input [] h
    exact hp.2.1
  · intro h
    rcases h with ⟨ip, fp, ep, hip, hfp, hep, hinput⟩ | ⟨t, rfl, ht⟩
    · have hipne : ip ≠ [] := by
        intro hnil
        simp [JsonIntPart, hnil] at hip
      cases ip with
      | nil => exact absurd rfl hipne
      | cons c cs =>
        have hc45 : c ≠ 45 := by
          intro h45
          subst h45
          have h48 : (45 : Nat) ≠ 48 := by decide
          simp only [JsonIntPart, if_neg h48] at hip
          omega
        have htail : JsonNumberTail (c :: (cs ++ fp ++ ep)) := by
          refine ⟨c :: cs, fp, ep, hip, hfp, hep, ?_⟩
          simp [List.append_assoc]
        have hinput' : input = c :: (cs ++ fp ++ ep) := by
          rw [hinput]
          simp [List.append_assoc]
        rw [hinput', jsonParseNumber_cons c (cs ++ fp ++ ep) hc45]
        have ha := jsonParseNumberTail_accepts [] (c :: (cs ++ fp ++ ep)) htail
        simpa using ha
    · rw [jsonParseNumber_minus t]
      have ha := jsonParseNumberTail_accepts [45] t ht
      simpa using ha


/-! ### PEM header-bearing round-trip (second-round deepening) -/

theorem pemChunks64_nil : pemChunks64 [] = [] := by
  simp [pemChunks64, pemChunks64Aux]

/-- Reverse of `pemEncodeLines` for blocks with arbitrary headers, under the
    same line-character restrictions plus the header formatting side
    conditions used by `pemParseHeaders_format`. -/
theorem pemDecodeLines_encode_headers (typ : List Nat)
    (hs : List (List Nat × List Nat)) (b64 : List Nat)
    (hcolTyp : ∀ c ∈ typ, c ≠ 58)
    (hnoDash : ∀ c ∈ b64, c ≠ 45)
    (hcolB64 : ∀ c ∈ b64, c ≠ 58)
    (hok : ∀ kv ∈ hs, (∀ c ∈ kv.1, c ≠ 58) ∧ (∀ r, kv.2 ≠ 32 :: r)) :
    pemDecodeLines (pemEncodeLines typ hs b64) = some (typ, hs, b64) := by
  have hcharsChunks : ∀ l ∈ pemChunks64 b64, ∀ c ∈ l, c ∈ b64 :=
    fun l hl c hc => pemChunks64_chars b64 l hl c hc
  have hnoDashChunk : ∀ l ∈ pemChunks64 b64, ∀ c ∈ l, c ≠ 45 :=
    fun l hl c hc => hnoDash c (hcharsChunks l hl c hc)
  have hsplitEnd : pemSplitColon (pemEndLine typ) = none := by
    apply pemSplitColon_none_of_no_colon
    intro c hc
    by_cases hmem : c ∈ typ
    · exact hcolTyp c hmem
    · simp only [pemEndLine, pemEndPrefix, pemDashes, List.mem_append, List.mem_cons,
        List.not_mem_nil, or_false, hmem] at hc
      omega
  have hchunkNoColon : ∀ l ∈ pemChunks64 b64, ∀ c ∈ l, c ≠ 58 :=
    fun l hl c hc => hcolB64 c (hcharsChunks l hl c hc)
  have hsplitChunks : ∀ l ∈ pemChunks64 b64, pemSplitColon l = none :=
    fun l hl => pemSplitColon_none_of_no_colon l (hchunkNoColon l hl)
  have hrestSplit : pemChunks64 b64 ++ [pemEndLine typ] = [] ∨
      ∃ l ls, pemChunks64 b64 ++ [pemEndLine typ] = l :: ls ∧
        l ≠ [] ∧ pemSplitColon l = none := by
    cases hc : pemChunks64 b64 with
    | nil =>
        simp only [List.nil_append]
        right
        refine ⟨pemEndLine typ, [], by rfl, ?_, hsplitEnd⟩
        simp [pemEndLine, pemEndPrefix, pemDashes]
    | cons l ls =>
        simp only [List.cons_append]
        right
        refine ⟨l, ls ++ [pemEndLine typ], by rfl, pemChunks64_nonempty b64 l (by simp [hc]),
          hsplitChunks l (by simp [hc])⟩
  have hparse : pemParseHeaders
      (hs.map pemHeaderLine ++ (if hs.isEmpty then [] else [[]]) ++
        (pemChunks64 b64 ++ [pemEndLine typ])) =
      (hs, pemChunks64 b64 ++ [pemEndLine typ]) :=
    pemParseHeaders_format hs (pemChunks64 b64 ++ [pemEndLine typ]) hok hrestSplit
  have hnoEndChunk : ∀ l ∈ pemChunks64 b64, l ≠ pemEndLine typ := by
    intro l hl heq
    have h45 : 45 ∈ pemEndLine typ := by simp [pemEndLine, pemEndPrefix, pemDashes]
    have hmem : 45 ∈ l := by rw [heq]; exact h45
    exact hnoDashChunk l hl 45 hmem rfl
  have hbody := pemCollectBody_chunks typ (pemChunks64 b64) [] hnoEndChunk
  rw [pemChunks64_flatten] at hbody
  unfold pemDecodeLines
  have hfind : pemFindBegin (pemEncodeLines typ hs b64) =
      some (typ, hs.map pemHeaderLine ++ (if hs.isEmpty then [] else [[]]) ++
        (pemChunks64 b64 ++ [pemEndLine typ])) := by
    have hlines : pemEncodeLines typ hs b64 =
        (pemBeginPrefix ++ typ ++ pemDashes) ::
          (hs.map pemHeaderLine ++ (if hs.isEmpty then [] else [[]]) ++
            (pemChunks64 b64 ++ [pemEndLine typ])) := by
      simp [pemEncodeLines, pemEndLine, List.append_assoc]
    rw [hlines]
    unfold pemFindBegin
    rw [pemBeginType_begin]
  rw [hfind]
  dsimp only
  rw [hparse]
  dsimp only
  rw [hbody]
  rfl

/-- End-to-end PEM round-trip with headers, conditional on the base64 codec
    contract. -/
theorem pemDecodeBlock_roundtrip_headers (b64decode : List Nat → Option (List Nat))
    (typ : List Nat) (hs : List (List Nat × List Nat)) (b64 : List Nat)
    (data : List Nat)
    (hcolTyp : ∀ c ∈ typ, c ≠ 58)
    (hnoDash : ∀ c ∈ b64, c ≠ 45)
    (hcolB64 : ∀ c ∈ b64, c ≠ 58)
    (hok : ∀ kv ∈ hs, (∀ c ∈ kv.1, c ≠ 58) ∧ (∀ r, kv.2 ≠ 32 :: r))
    (hdec : b64decode b64 = some data) :
    pemDecodeBlock b64decode (pemEncodeLines typ hs b64) =
      some ⟨typ, hs, data⟩ := by
  unfold pemDecodeBlock
  rw [pemDecodeLines_encode_headers typ hs b64 hcolTyp hnoDash hcolB64 hok]
  simp [hdec]


/-! ### Ascii85 text-level round-trip (second-round deepening) -/

theorem a85IsSpace_false_of_range {c : Nat} (h1 : 33 ≤ c) (h2 : c ≤ 117) :
    a85IsSpace c = false := by
  unfold a85IsSpace
  have h32 : c ≠ 32 := by omega
  have h9 : c ≠ 9 := by omega
  have h10 : c ≠ 10 := by omega
  have h13 : c ≠ 13 := by omega
  have h11 : c ≠ 11 := by omega
  have h12 : c ≠ 12 := by omega
  simp [h32, h9, h10, h13, h11, h12]

theorem a85DigitAt_lt_85 (v i : Nat) : a85DigitAt v i < 85 := by
  unfold a85DigitAt
  exact Nat.mod_lt _ (by decide)

theorem a85Digits_eq_five (v : Nat) :
    a85Digits v 5 =
      [a85DigitAt v 0 + 33, a85DigitAt v 1 + 33, a85DigitAt v 2 + 33,
       a85DigitAt v 3 + 33, a85DigitAt v 4 + 33] := by
  simp [a85Digits, a85RawDigits, List.range]
  rfl

theorem a85Digits_eq_two (v : Nat) :
    a85Digits v 2 = [a85DigitAt v 0 + 33, a85DigitAt v 1 + 33] := by
  simp [a85Digits, a85RawDigits, List.range]
  rfl

theorem a85Digits_eq_three (v : Nat) :
    a85Digits v 3 =
      [a85DigitAt v 0 + 33, a85DigitAt v 1 + 33, a85DigitAt v 2 + 33] := by
  simp [a85Digits, a85RawDigits, List.range]
  rfl

theorem a85Digits_eq_four (v : Nat) :
    a85Digits v 4 =
      [a85DigitAt v 0 + 33, a85DigitAt v 1 + 33, a85DigitAt v 2 + 33,
       a85DigitAt v 3 + 33] := by
  simp [a85Digits, a85RawDigits, List.range]
  rfl

theorem a85DecodeAux_digit_step (chunk : List Nat) (d : Nat) (rest : List Nat)
    (hd : d < 85) (hlen : chunk.length < 4) :
    a85DecodeAux chunk ((d + 33) :: rest) =
      a85DecodeAux (chunk ++ [d]) rest := by
  conv =>
    lhs
    unfold a85DecodeAux
  have hspace : a85IsSpace (d + 33) = false :=
    a85IsSpace_false_of_range (by omega) (by omega)
  have h122 : d + 33 ≠ 122 := by omega
  have hrange : ¬ (d + 33 < 33 ∨ d + 33 > 117) := by omega
  have hlen4 : chunk.length ≠ 4 := by omega
  simp [hspace, h122, hrange, hlen4]

theorem a85DecodeAux_fifth (chunk : List Nat) (d : Nat) (rest : List Nat)
    (hd : d < 85) (hlen : chunk.length = 4) :
    a85DecodeAux chunk ((d + 33) :: rest) =
      match a85DecodeChunk (chunk ++ [d]) with
      | some out =>
          match a85DecodeAux [] rest with
          | some r => some (out ++ r)
          | none => none
      | none => none := by
  conv =>
    lhs
    unfold a85DecodeAux
  have hspace : a85IsSpace (d + 33) = false :=
    a85IsSpace_false_of_range (by omega) (by omega)
  have h122 : d + 33 ≠ 122 := by omega
  have hrange : ¬ (d + 33 < 33 ∨ d + 33 > 117) := by omega
  simp [hspace, h122, hrange, hlen]

theorem a85DecodeAux_block4_zero (b0 b1 b2 b3 : Nat) (rest : List Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256)
    (hzero : a85BlockVal [b0, b1, b2, b3] = 0) :
    a85DecodeAux [] (a85EncodeBlock [b0, b1, b2, b3] ++ rest) =
      match a85DecodeAux [] rest with
      | some out => some ([b0, b1, b2, b3] ++ out)
      | none => none := by
  have hall : b0 = 0 ∧ b1 = 0 ∧ b2 = 0 ∧ b3 = 0 := by
    unfold a85BlockVal at hzero
    simp only [List.foldl_cons, List.foldl_nil] at hzero
    omega
  rcases hall with ⟨rfl, rfl, rfl, rfl⟩
  have hk : ([0, 0, 0, 0] : List Nat).length = 4 := rfl
  have hval0 : a85BlockVal [0, 0, 0, 0] = 0 := rfl
  simp [a85EncodeBlock, hk, hval0, a85DecodeAux, a85IsSpace]

theorem a85DecodeAux_block4_nonzero (b0 b1 b2 b3 : Nat) (rest : List Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256)
    (hnz : a85BlockVal [b0, b1, b2, b3] ≠ 0) :
    a85DecodeAux [] (a85EncodeBlock [b0, b1, b2, b3] ++ rest) =
      match a85DecodeAux [] rest with
      | some out => some ([b0, b1, b2, b3] ++ out)
      | none => none := by
  have hnotzero : ¬ (([b0, b1, b2, b3] : List Nat).length = 4 ∧
      a85BlockVal [b0, b1, b2, b3] = 0) := by
    intro hh; exact hnz hh.2
  have henc : a85EncodeBlock [b0, b1, b2, b3] =
      a85Digits (a85BlockValue [b0, b1, b2, b3]) 5 := by
    unfold a85EncodeBlock
    dsimp only
    rw [if_neg hnotzero]
    simp
  have hv_bound : a85BlockValue [b0, b1, b2, b3] < 85 ^ 5 := by
    unfold a85BlockValue a85BlockVal
    simp only [List.foldl_cons, List.foldl_nil, List.length_cons, List.length_nil,
      Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow, Nat.mul_one]
    omega
  rw [henc, a85Digits_eq_five]
  let v := a85BlockValue [b0, b1, b2, b3]
  change a85DecodeAux [] ([a85DigitAt v 0 + 33, a85DigitAt v 1 + 33,
    a85DigitAt v 2 + 33, a85DigitAt v 3 + 33, a85DigitAt v 4 + 33] ++ rest) = _
  simp only [List.cons_append, List.nil_append]
  rw [a85DecodeAux_digit_step [] (a85DigitAt v 0) _ (a85DigitAt_lt_85 v 0) (by simp)]
  simp only [List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0] (a85DigitAt v 1) _
    (a85DigitAt_lt_85 v 1) (by simp)]
  simp only [List.cons_append, List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0, a85DigitAt v 1] (a85DigitAt v 2) _
    (a85DigitAt_lt_85 v 2) (by simp)]
  simp only [List.cons_append, List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2]
    (a85DigitAt v 3) _ (a85DigitAt_lt_85 v 3) (by simp)]
  simp only [List.cons_append, List.nil_append]
  rw [a85DecodeAux_fifth [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2,
    a85DigitAt v 3] (a85DigitAt v 4) rest (a85DigitAt_lt_85 v 4) (by simp)]
  have hraw : a85RawDigits v 5 =
      [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2, a85DigitAt v 3,
       a85DigitAt v 4] := rfl
  have hlist : [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2, a85DigitAt v 3] ++
      [a85DigitAt v 4] = a85RawDigits v 5 := by
    rw [hraw]; rfl
  rw [hlist, a85DecodeChunk_block4 b0 b1 b2 b3 h0 h1 h2 h3]
  cases hres : a85DecodeAux [] rest with
  | none => rfl
  | some out => rfl

theorem a85DecodeAux_block4 (b0 b1 b2 b3 : Nat) (rest : List Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    a85DecodeAux [] (a85EncodeBlock [b0, b1, b2, b3] ++ rest) =
      match a85DecodeAux [] rest with
      | some out => some ([b0, b1, b2, b3] ++ out)
      | none => none := by
  by_cases hz : a85BlockVal [b0, b1, b2, b3] = 0
  · exact a85DecodeAux_block4_zero b0 b1 b2 b3 rest h0 h1 h2 h3 hz
  · exact a85DecodeAux_block4_nonzero b0 b1 b2 b3 rest h0 h1 h2 h3 hz

theorem a85DecodeAux_partial1 (b : Nat) (hb : b < 256) :
    a85DecodeAux [] (a85EncodeBlock [b]) = some [b] := by
  have hk : ([b] : List Nat).length ≠ 4 := by simp
  have hklt : ([b] : List Nat).length < 4 := by simp
  have henc : a85EncodeBlock [b] = a85Digits (a85BlockValue [b]) 2 := by
    unfold a85EncodeBlock
    simp [hklt]
  rw [henc, a85Digits_eq_two]
  let v := a85BlockValue [b]
  change a85DecodeAux [] ([a85DigitAt v 0 + 33, a85DigitAt v 1 + 33]) = some [b]
  rw [a85DecodeAux_digit_step [] (a85DigitAt v 0) _ (a85DigitAt_lt_85 v 0) (by simp)]
  simp only [List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0] (a85DigitAt v 1) []
    (a85DigitAt_lt_85 v 1) (by simp)]
  simp only [List.cons_append, List.nil_append]
  have hraw : a85RawDigits v 2 = [a85DigitAt v 0, a85DigitAt v 1] := rfl
  change a85DecodeChunk ([a85DigitAt v 0, a85DigitAt v 1]) = some [b]
  rw [← hraw]
  exact a85DecodeChunk_block1 b hb

theorem a85DecodeAux_partial2 (b0 b1 : Nat) (h0 : b0 < 256) (h1 : b1 < 256) :
    a85DecodeAux [] (a85EncodeBlock [b0, b1]) = some [b0, b1] := by
  have hklt : ([b0, b1] : List Nat).length < 4 := by simp
  have henc : a85EncodeBlock [b0, b1] = a85Digits (a85BlockValue [b0, b1]) 3 := by
    unfold a85EncodeBlock
    simp [hklt]
  rw [henc, a85Digits_eq_three]
  let v := a85BlockValue [b0, b1]
  change a85DecodeAux [] ([a85DigitAt v 0 + 33, a85DigitAt v 1 + 33,
    a85DigitAt v 2 + 33]) = some [b0, b1]
  rw [a85DecodeAux_digit_step [] (a85DigitAt v 0) _ (a85DigitAt_lt_85 v 0) (by simp)]
  simp only [List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0] (a85DigitAt v 1) _
    (a85DigitAt_lt_85 v 1) (by simp)]
  simp only [List.cons_append, List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0, a85DigitAt v 1] (a85DigitAt v 2) []
    (a85DigitAt_lt_85 v 2) (by simp)]
  simp only [List.cons_append, List.nil_append]
  have hraw : a85RawDigits v 3 = [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2] := rfl
  change a85DecodeChunk ([a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2]) = some [b0, b1]
  rw [← hraw]
  exact a85DecodeChunk_block2 b0 b1 h0 h1

theorem a85DecodeAux_partial3 (b0 b1 b2 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) :
    a85DecodeAux [] (a85EncodeBlock [b0, b1, b2]) = some [b0, b1, b2] := by
  have hklt : ([b0, b1, b2] : List Nat).length < 4 := by simp
  have henc : a85EncodeBlock [b0, b1, b2] =
      a85Digits (a85BlockValue [b0, b1, b2]) 4 := by
    unfold a85EncodeBlock
    simp [hklt]
  rw [henc, a85Digits_eq_four]
  let v := a85BlockValue [b0, b1, b2]
  change a85DecodeAux [] ([a85DigitAt v 0 + 33, a85DigitAt v 1 + 33,
    a85DigitAt v 2 + 33, a85DigitAt v 3 + 33]) = some [b0, b1, b2]
  rw [a85DecodeAux_digit_step [] (a85DigitAt v 0) _ (a85DigitAt_lt_85 v 0) (by simp)]
  simp only [List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0] (a85DigitAt v 1) _
    (a85DigitAt_lt_85 v 1) (by simp)]
  simp only [List.cons_append, List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0, a85DigitAt v 1] (a85DigitAt v 2) _
    (a85DigitAt_lt_85 v 2) (by simp)]
  simp only [List.cons_append, List.nil_append]
  rw [a85DecodeAux_digit_step [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2]
    (a85DigitAt v 3) [] (a85DigitAt_lt_85 v 3) (by simp)]
  simp only [List.cons_append, List.nil_append]
  have hraw : a85RawDigits v 4 =
      [a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2, a85DigitAt v 3] := rfl
  change a85DecodeChunk ([a85DigitAt v 0, a85DigitAt v 1, a85DigitAt v 2,
    a85DigitAt v 3]) = some [b0, b1, b2]
  rw [← hraw]
  exact a85DecodeChunk_block3 b0 b1 b2 h0 h1 h2

theorem a85Decode_encode (data : List Nat) (hbytes : ∀ b ∈ data, b < 256) :
    a85Decode (a85Encode data) = some data := by
  have aux : ∀ n data, data.length = n → (∀ b ∈ data, b < 256) →
      a85Decode (a85Encode data) = some data := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro data hlen hbytes
      cases data with
      | nil =>
          simp [a85Encode, a85Decode, a85DecodeAux, a85DecodeChunk]
      | cons a rest1 =>
        cases rest1 with
        | nil =>
            have hb : a < 256 := hbytes a (by simp)
            change a85DecodeAux [] (a85EncodeBlock [a]) = some [a]
            exact a85DecodeAux_partial1 a hb
        | cons b rest2 =>
          cases rest2 with
          | nil =>
              have hb0 : a < 256 := hbytes a (by simp)
              have hb1 : b < 256 := hbytes b (by simp)
              change a85DecodeAux [] (a85EncodeBlock [a, b]) = some [a, b]
              exact a85DecodeAux_partial2 a b hb0 hb1
          | cons c rest3 =>
            cases rest3 with
            | nil =>
                have hb0 : a < 256 := hbytes a (by simp)
                have hb1 : b < 256 := hbytes b (by simp)
                have hb2 : c < 256 := hbytes c (by simp)
                change a85DecodeAux [] (a85EncodeBlock [a, b, c]) = some [a, b, c]
                exact a85DecodeAux_partial3 a b c hb0 hb1 hb2
            | cons d rest4 =>
                have hb0 : a < 256 := hbytes a (by simp)
                have hb1 : b < 256 := hbytes b (by simp)
                have hb2 : c < 256 := hbytes c (by simp)
                have hb3 : d < 256 := hbytes d (by simp)
                have hrestBytes : ∀ x ∈ rest4, x < 256 :=
                  fun x hx => hbytes x (by simp [hx])
                have hlen' : rest4.length + 4 = n := by simpa using hlen
                have hlt : rest4.length < n := by omega
                have ihr := ih rest4.length hlt rest4 rfl hrestBytes
                have hrestDec : a85DecodeAux [] (a85Encode rest4) = some rest4 := by
                  simpa [a85Decode] using ihr
                have henc : a85Encode (a :: b :: c :: d :: rest4) =
                    a85EncodeBlock [a, b, c, d] ++ a85Encode rest4 := rfl
                change a85DecodeAux [] (a85Encode (a :: b :: c :: d :: rest4)) =
                  some (a :: b :: c :: d :: rest4)
                rw [henc, a85DecodeAux_block4 a b c d (a85Encode rest4)
                  hb0 hb1 hb2 hb3, hrestDec]
                simp
  exact aux data.length data rfl hbytes


/-! ### Base32 text-level round-trip (second-round deepening) -/

theorem b32EncVal_getElem (alpha : List Nat) (d : Nat) (hd : d < alpha.length) :
    b32EncVal alpha d = alpha[d] := by
  unfold b32EncVal
  unfold List.getD
  simp [List.getElem?_eq_getElem hd]

theorem b32StripText_cons (alpha : List Nat) (pad : Nat) (padding : Bool)
    (c : Nat) (cs : List Nat) :
    b32StripText alpha pad padding (c :: cs) =
      if c = 10 ∨ c = 13 then b32StripText alpha pad padding cs
      else if padding = true ∧ c = pad then b32StripText alpha pad padding cs
      else
        match b32DecVal alpha c with
        | some v =>
            match b32StripText alpha pad padding cs with
            | some ds => some (v :: ds)
            | none => none
        | none => none := by
  rfl

theorem b32StripText_replicate_pad (alpha : List Nat) (pad : Nat) (k : Nat) :
    b32StripText alpha pad true (List.replicate k pad) = some [] := by
  induction k with
  | zero => rfl
  | succ k ih =>
      rw [List.replicate_succ]
      by_cases hnl : pad = 10 ∨ pad = 13
      · simp [b32StripText_cons, hnl, ih]
      · have hpad : pad = pad := rfl
        simp [b32StripText_cons, hnl, ih]

theorem b32StripText_append (alpha : List Nat) (pad : Nat) (padding : Bool)
    (xs ys : List Nat) :
    b32StripText alpha pad padding (xs ++ ys) =
      match b32StripText alpha pad padding xs with
      | none => none
      | some ds =>
          match b32StripText alpha pad padding ys with
          | none => none
          | some es => some (ds ++ es) := by
  induction xs with
  | nil =>
      cases hs : b32StripText alpha pad padding ys with
      | none => simp [b32StripText, hs]
      | some es => simp [b32StripText, hs]
  | cons c cs ih =>
      rw [List.cons_append, b32StripText_cons, b32StripText_cons]
      by_cases hnl : c = 10 ∨ c = 13
      · simp [hnl, ih]
      · by_cases hp : padding = true ∧ c = pad
        · obtain ⟨rfl, rfl⟩ := hp
          simp [hnl, ih]
        · simp only [hnl, hp, if_false]
          cases hd : b32DecVal alpha c with
          | none => simp [hd]
          | some v =>
              simp only [hd, ih]
              cases h1 : b32StripText alpha pad padding cs with
              | none => simp
              | some ds =>
                  cases h2 : b32StripText alpha pad padding ys with
                  | none => simp
                  | some es => simp [List.cons_append]

theorem b32StripText_encDigits (alpha : List Nat) (pad : Nat)
    (hnd : alpha.Nodup) (hlen : alpha.length = 32)
    (hpad : ∀ c ∈ alpha, c ≠ pad)
    (hnl : ∀ c ∈ alpha, c ≠ 10 ∧ c ≠ 13)
    (ds : List Nat) (hds : ∀ d ∈ ds, d < 32) :
    b32StripText alpha pad true (ds.map (b32EncVal alpha)) = some ds := by
  induction ds with
  | nil => rfl
  | cons d ds ih =>
      have hd : d < 32 := hds d (by simp)
      have hdlen : d < alpha.length := by omega
      have hget : b32EncVal alpha d = alpha[d] := b32EncVal_getElem alpha d hdlen
      have hmem : b32EncVal alpha d ∈ alpha := by
        rw [hget]; exact List.getElem_mem hdlen
      have hne10 : b32EncVal alpha d ≠ 10 := (hnl _ hmem).1
      have hne13 : b32EncVal alpha d ≠ 13 := (hnl _ hmem).2
      have hnePad : b32EncVal alpha d ≠ pad := hpad _ hmem
      have hdec : b32DecVal alpha (b32EncVal alpha d) = some d :=
        b32DecVal_encVal alpha hnd d hdlen
      have ih' : b32StripText alpha pad true (ds.map (b32EncVal alpha)) = some ds :=
        ih (fun x hx => hds x (by simp [hx]))
      rw [List.map_cons, b32StripText_cons]
      have hnl' : ¬ (b32EncVal alpha d = 10 ∨ b32EncVal alpha d = 13) := by omega
      have hpad' : ¬ (true = true ∧ b32EncVal alpha d = pad) := by
        intro hh; exact hnePad hh.2
      rw [if_neg hnl', if_neg hpad']
      simp only [hdec]
      rw [ih']

def b32DigitsChunks : List Nat → List Nat
  | [] => []
  | a :: b :: c :: d :: e :: rest =>
      b32DigitsOf (b32BlockValue [a, b, c, d, e]) 8 ++ b32DigitsChunks rest
  | xs =>
      b32DigitsOf (b32BlockValue xs) ((8 * xs.length + 4) / 5)

theorem b32DigitsOf_lt (v m : Nat) : ∀ d ∈ b32DigitsOf v m, d < 32 := by
  induction m with
  | zero => simp [b32DigitsOf]
  | succ m ih =>
      have hmap : b32DigitsOf v (m + 1) = b32DigitsOf v m ++ [b32DigitAt v m] := by
        unfold b32DigitsOf
        rw [List.range_succ, List.map_append]
        simp
      intro d hd
      rw [hmap] at hd
      simp only [List.mem_append, List.mem_singleton] at hd
      rcases hd with hd | rfl
      · exact ih d hd
      · unfold b32DigitAt
        exact Nat.mod_lt _ (by decide)

theorem b32StripText_encodeBlock (alpha : List Nat) (pad : Nat)
    (hnd : alpha.Nodup) (hlen : alpha.length = 32)
    (hpad : ∀ c ∈ alpha, c ≠ pad)
    (hnl : ∀ c ∈ alpha, c ≠ 10 ∧ c ≠ 13)
    (bs : List Nat) :
    b32StripText alpha pad true (b32EncodeBlock alpha bs) =
      some (b32DigitsOf (b32BlockValue bs) ((8 * bs.length + 4) / 5)) := by
  unfold b32EncodeBlock
  dsimp only
  exact b32StripText_encDigits alpha pad hnd hlen hpad hnl _ (b32DigitsOf_lt _ _)

theorem b32StripText_encode (alpha : List Nat) (pad : Nat)
    (hnd : alpha.Nodup) (hlen : alpha.length = 32)
    (hpad : ∀ c ∈ alpha, c ≠ pad)
    (hnl : ∀ c ∈ alpha, c ≠ 10 ∧ c ≠ 13)
    (data : List Nat) (hbytes : ∀ b ∈ data, b < 256) :
    b32StripText alpha pad true (b32Encode alpha pad true data) =
      some (b32DigitsChunks data) := by
  have aux : ∀ n data, data.length = n → (∀ b ∈ data, b < 256) →
      b32StripText alpha pad true (b32Encode alpha pad true data) =
        some (b32DigitsChunks data) := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro data hlenD hbytes
      cases data with
      | nil => rfl
      | cons a rest1 =>
        cases rest1 with
        | nil =>
            have hstrip := b32StripText_encodeBlock alpha pad hnd hlen hpad hnl [a]
            have hpadr := b32StripText_replicate_pad alpha pad (8 - (b32EncodeBlock alpha [a]).length)
            change b32StripText alpha pad true
              (b32EncodeBlock alpha [a] ++
                List.replicate (8 - (b32EncodeBlock alpha [a]).length) pad) =
              some (b32DigitsChunks [a])
            rw [b32StripText_append, hstrip, hpadr]
            simp [b32DigitsChunks]
        | cons b rest2 =>
          cases rest2 with
          | nil =>
              have hstrip := b32StripText_encodeBlock alpha pad hnd hlen hpad hnl [a, b]
              have hpadr := b32StripText_replicate_pad alpha pad
                (8 - (b32EncodeBlock alpha [a, b]).length)
              change b32StripText alpha pad true
                (b32EncodeBlock alpha [a, b] ++
                  List.replicate (8 - (b32EncodeBlock alpha [a, b]).length) pad) =
                some (b32DigitsChunks [a, b])
              rw [b32StripText_append, hstrip, hpadr]
              simp [b32DigitsChunks]
          | cons c rest3 =>
            cases rest3 with
            | nil =>
                have hstrip := b32StripText_encodeBlock alpha pad hnd hlen hpad hnl [a, b, c]
                have hpadr := b32StripText_replicate_pad alpha pad
                  (8 - (b32EncodeBlock alpha [a, b, c]).length)
                change b32StripText alpha pad true
                  (b32EncodeBlock alpha [a, b, c] ++
                    List.replicate (8 - (b32EncodeBlock alpha [a, b, c]).length) pad) =
                  some (b32DigitsChunks [a, b, c])
                rw [b32StripText_append, hstrip, hpadr]
                simp [b32DigitsChunks]
            | cons d rest4 =>
              cases rest4 with
              | nil =>
                  have hstrip := b32StripText_encodeBlock alpha pad hnd hlen hpad hnl [a, b, c, d]
                  have hpadr := b32StripText_replicate_pad alpha pad
                    (8 - (b32EncodeBlock alpha [a, b, c, d]).length)
                  change b32StripText alpha pad true
                    (b32EncodeBlock alpha [a, b, c, d] ++
                      List.replicate (8 - (b32EncodeBlock alpha [a, b, c, d]).length) pad) =
                    some (b32DigitsChunks [a, b, c, d])
                  rw [b32StripText_append, hstrip, hpadr]
                  simp [b32DigitsChunks]
              | cons e rest5 =>
                  have hbytesRest : ∀ x ∈ rest5, x < 256 :=
                    fun x hx => hbytes x (by simp [hx])
                  have hlen5 : rest5.length + 5 = n := by
                    have h := hlenD
                    simp only [List.length_cons] at h
                    omega
                  have hlt : rest5.length < n := by omega
                  have ihr := ih rest5.length hlt rest5 rfl hbytesRest
                  have hstrip := b32StripText_encodeBlock alpha pad hnd hlen hpad hnl
                    [a, b, c, d, e]
                  change b32StripText alpha pad true
                    (b32EncodeBlock alpha [a, b, c, d, e] ++
                      b32Encode alpha pad true (rest5)) =
                    some (b32DigitsChunks (a :: b :: c :: d :: e :: rest5))
                  rw [b32StripText_append, hstrip, ihr]
                  simp [b32DigitsChunks]
  exact aux data.length data rfl hbytes


/-! ### Base32 decoder text-level round-trip -/

private theorem b32DecodeLoop_cons (ph : B32Phase) (buffer d : Nat) (rest : List Nat) :
    b32DecodeLoop ph buffer (d :: rest) =
      let buffer := buffer * 32 + d
      match ph with
      | .b0 => b32DecodeLoop .b5 buffer rest
      | .b1 => b32DecodeLoop .b6 buffer rest
      | .b2 => b32DecodeLoop .b7 buffer rest
      | .b3 => b32PushByte (b32DecodeLoop .b0 buffer rest) ((buffer / 1) % 256)
      | .b4 => b32PushByte (b32DecodeLoop .b1 buffer rest) ((buffer / 2) % 256)
      | .b5 => b32PushByte (b32DecodeLoop .b2 buffer rest) ((buffer / 4) % 256)
      | .b6 => b32PushByte (b32DecodeLoop .b3 buffer rest) ((buffer / 8) % 256)
      | .b7 => b32PushByte (b32DecodeLoop .b4 buffer rest) ((buffer / 16) % 256) := by
  cases ph <;> rfl

/-- Eight base32 digits advance a `.b0` decoder to `.b0`, prepending the five
    decoded bytes in order before the bytes produced by `rest`. -/
theorem b32DecodeLoop_eight (A d0 d1 d2 d3 d4 d5 d6 d7 : Nat) (rest : List Nat) :
    let B2 := (A * 32 + d0) * 32 + d1
    let B4 := (B2 * 32 + d2) * 32 + d3
    let B5 := B4 * 32 + d4
    let B7 := (B5 * 32 + d5) * 32 + d6
    let B8 := B7 * 32 + d7
    let r := b32DecodeLoop .b0 B8 rest
    b32DecodeLoop .b0 A
        (d0 :: d1 :: d2 :: d3 :: d4 :: d5 :: d6 :: d7 :: rest) =
      (r.1, r.2.1,
        (B2 / 4) % 256 :: (B4 / 16) % 256 :: (B5 / 2) % 256 ::
          (B7 / 8) % 256 :: (B8 / 1) % 256 :: r.2.2) := by
  dsimp only
  simp only [b32DecodeLoop_cons, b32PushByte]

private theorem b32_fold_eight (A d0 d1 d2 d3 d4 d5 d6 d7 : Nat) :
    ((((((((A * 32 + d0) * 32 + d1) * 32 + d2) * 32 + d3) * 32 + d4) * 32 + d5) *
            32 + d6) * 32 + d7) =
      A * 2 ^ 40 + d0 * 2 ^ 35 + d1 * 2 ^ 30 + d2 * 2 ^ 25 + d3 * 2 ^ 20 +
        d4 * 2 ^ 15 + d5 * 2 ^ 10 + d6 * 2 ^ 5 + d7 := by
  simp only [Nat.mul_add, Nat.mul_comm, Nat.mul_left_comm, Nat.reducePow, Nat.reduceMul]

/-- A full five-byte base32 digit block composes with an arbitrary
    continuation: it advances `.b0` to `.b0`, prepends the five bytes, and
    multiplies the accumulator by `2^40` before adding the block value. -/
theorem b32DecodeLoop_block5_append (A a b c d e : Nat)
    (ha : a < 256) (hb : b < 256) (hc : c < 256) (hd : d < 256) (he : e < 256)
    (rest : List Nat) :
    let r := b32DecodeLoop .b0 (A * 2^40 + b32BlockValue [a, b, c, d, e]) rest
    b32DecodeLoop .b0 A
        (b32DigitsOf (b32BlockValue [a, b, c, d, e]) 8 ++ rest) =
      (r.1, r.2.1, a :: b :: c :: d :: e :: r.2.2) := by
  dsimp only
  rw [show b32DigitsOf (b32BlockValue [a, b, c, d, e]) 8 =
      [b32DigitAt (b32BlockValue [a, b, c, d, e]) 0,
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 1,
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 2,
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 3,
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 4,
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 5,
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 6,
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 7] from rfl]
  change b32DecodeLoop .b0 A
      (b32DigitAt (b32BlockValue [a, b, c, d, e]) 0 ::
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 1 ::
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 2 ::
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 3 ::
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 4 ::
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 5 ::
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 6 ::
       b32DigitAt (b32BlockValue [a, b, c, d, e]) 7 :: rest) = _
  generalize hv : b32BlockValue [a, b, c, d, e] = v
  have hvval : v = a * 2 ^ 32 + b * 2 ^ 24 + c * 2 ^ 16 + d * 2 ^ 8 + e := by
    rw [← hv]
    simp only [b32BlockValue, b32BlockVal, List.foldl, List.length,
      Nat.reduceSub, Nat.reduceMul, Nat.reduceAdd, Nat.reducePow]
    omega
  have hd0 : b32DigitAt v 0 = a / 8 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  have hd1 : b32DigitAt v 1 = (a % 8) * 4 + b / 64 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  have hd2 : b32DigitAt v 2 = b / 2 % 32 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  have hd3 : b32DigitAt v 3 = (b % 2) * 16 + c / 16 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  have hd4 : b32DigitAt v 4 = (c % 16) * 2 + d / 128 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  have hd5 : b32DigitAt v 5 = d / 4 % 32 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  have hd6 : b32DigitAt v 6 = (d % 4) * 8 + e / 32 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  have hd7 : b32DigitAt v 7 = e % 32 := by
    rw [hvval]; simp only [b32DigitAt, Nat.reduceSub]; omega
  rw [b32DecodeLoop_eight]
  have hbuf :
      ((((((((A * 32 + b32DigitAt v 0) * 32 + b32DigitAt v 1) * 32 + b32DigitAt v 2) * 32 + b32DigitAt v 3) * 32 + b32DigitAt v 4) * 32 + b32DigitAt v 5) * 32 + b32DigitAt v 6) * 32 + b32DigitAt v 7) = A * 2 ^ 40 + v := by
    rw [b32_fold_eight, hd0, hd1, hd2, hd3, hd4, hd5, hd6, hd7, hvval]
    omega
  have hb0 : ((A * 32 + b32DigitAt v 0) * 32 + b32DigitAt v 1) / 4 % 256 = a := by
    rw [hd0, hd1]
    omega
  have hb1 : ((((A * 32 + b32DigitAt v 0) * 32 + b32DigitAt v 1) * 32 + b32DigitAt v 2) * 32 + b32DigitAt v 3) / 16 % 256 = b := by
    rw [hd0, hd1, hd2, hd3]
    omega
  have hb2 : (((((A * 32 + b32DigitAt v 0) * 32 + b32DigitAt v 1) * 32 + b32DigitAt v 2) * 32 + b32DigitAt v 3) * 32 + b32DigitAt v 4) / 2 % 256 = c := by
    rw [hd0, hd1, hd2, hd3, hd4]
    omega
  have hb3 : (((((((A * 32 + b32DigitAt v 0) * 32 + b32DigitAt v 1) * 32 + b32DigitAt v 2) * 32 + b32DigitAt v 3) * 32 + b32DigitAt v 4) * 32 + b32DigitAt v 5) * 32 + b32DigitAt v 6) / 8 % 256 = d := by
    rw [hd0, hd1, hd2, hd3, hd4, hd5, hd6]
    omega
  have hb4 : ((((((((A * 32 + b32DigitAt v 0) * 32 + b32DigitAt v 1) * 32 + b32DigitAt v 2) * 32 + b32DigitAt v 3) * 32 + b32DigitAt v 4) * 32 + b32DigitAt v 5) * 32 + b32DigitAt v 6) * 32 + b32DigitAt v 7) / 1 % 256 = e := by
    rw [hd0, hd1, hd2, hd3, hd4, hd5, hd6, hd7]
    omega
  rw [hb4, hb3, hb2, hb1, hb0, hbuf]

/-- Generalized decoder chunk evaluation: decoding the digit stream produced by
    `b32DigitsChunks` returns the original bytes, ends in a phase `< 5`, and
    leaves a zero remainder modulo the pending-bit count. -/
theorem b32DecodeLoop_chunks (data : List Nat) (A : Nat)
    (hbytes : ∀ b ∈ data, b < 256) :
    let r := b32DecodeLoop .b0 A (b32DigitsChunks data)
    r.2.2 = data ∧ r.2.1.toNat < 5 ∧ r.1 % 2 ^ r.2.1.toNat = 0 := by
  have aux : ∀ n data A, data.length = n → (∀ b ∈ data, b < 256) →
      let r := b32DecodeLoop .b0 A (b32DigitsChunks data)
      r.2.2 = data ∧ r.2.1.toNat < 5 ∧ r.1 % 2 ^ r.2.1.toNat = 0 := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
      intro data A hlen hbytes
      cases data with
      | nil =>
          simp [b32DigitsChunks, b32DecodeLoop, B32Phase.toNat, Nat.mod_one]
      | cons a r1 =>
        cases r1 with
        | nil =>
            have h := b32DecodeLoop_block1 A a (hbytes a (by simp))
            dsimp only at h
            obtain ⟨hph, hmod, hout⟩ := h
            refine ⟨?_, ?_, ?_⟩
            · simpa [b32DigitsChunks, hout]
            · simpa [b32DigitsChunks, hph, B32Phase.toNat]
            · simpa [b32DigitsChunks, hph, B32Phase.toNat] using hmod
        | cons b r2 =>
          cases r2 with
          | nil =>
              have h := b32DecodeLoop_block2 A a b
                (hbytes a (by simp)) (hbytes b (by simp))
              dsimp only at h
              obtain ⟨hph, hmod, hout⟩ := h
              refine ⟨?_, ?_, ?_⟩
              · simpa [b32DigitsChunks, hout]
              · simpa [b32DigitsChunks, hph, B32Phase.toNat]
              · simpa [b32DigitsChunks, hph, B32Phase.toNat] using hmod
          | cons c r3 =>
            cases r3 with
            | nil =>
                have h := b32DecodeLoop_block3 A a b c
                  (hbytes a (by simp)) (hbytes b (by simp)) (hbytes c (by simp))
                dsimp only at h
                obtain ⟨hph, hmod, hout⟩ := h
                refine ⟨?_, ?_, ?_⟩
                · simpa [b32DigitsChunks, hout]
                · simpa [b32DigitsChunks, hph, B32Phase.toNat]
                · simpa [b32DigitsChunks, hph, B32Phase.toNat] using hmod
            | cons d r4 =>
              cases r4 with
              | nil =>
                  have h := b32DecodeLoop_block4 A a b c d
                    (hbytes a (by simp)) (hbytes b (by simp))
                    (hbytes c (by simp)) (hbytes d (by simp))
                  dsimp only at h
                  obtain ⟨hph, hmod, hout⟩ := h
                  refine ⟨?_, ?_, ?_⟩
                  · simpa [b32DigitsChunks, hout]
                  · simpa [b32DigitsChunks, hph, B32Phase.toNat]
                  · simpa [b32DigitsChunks, hph, B32Phase.toNat] using hmod
              | cons e rest5 =>
                  have hbytesRest : ∀ x ∈ rest5, x < 256 := by
                    intro x hx
                    exact hbytes x (by simp [hx])
                  have hlen5 : rest5.length + 5 = n := by
                    have h := hlen
                    simp only [List.length_cons] at h
                    omega
                  have hlt : rest5.length < n := by omega
                  have ihrest := ih rest5.length hlt rest5
                    (A * 2 ^ 40 + b32BlockValue [a, b, c, d, e]) rfl hbytesRest
                  dsimp only at ihrest
                  obtain ⟨hrout, hroph, hrmod⟩ := ihrest
                  have hstep := b32DecodeLoop_block5_append A a b c d e
                    (hbytes a (by simp)) (hbytes b (by simp))
                    (hbytes c (by simp)) (hbytes d (by simp))
                    (hbytes e (by simp)) (b32DigitsChunks rest5)
                  dsimp only at hstep
                  have hchunks : b32DigitsChunks (a :: b :: c :: d :: e :: rest5) =
                      b32DigitsOf (b32BlockValue [a, b, c, d, e]) 8 ++
                        b32DigitsChunks rest5 := rfl
                  rw [hchunks, hstep]
                  refine ⟨?_, ?_, ?_⟩
                  · simpa [hrout]
                  · simpa using hroph
                  · simpa using hrmod
  exact aux data.length data A rfl hbytes

/-- Full text-level Base32 round-trip: encoding any byte list with padding and
    decoding with the same alphabet returns the original bytes. -/
theorem b32DecodeText_encode (alpha : List Nat) (pad : Nat)
    (hnd : alpha.Nodup) (hlen : alpha.length = 32)
    (hpad : ∀ c ∈ alpha, c ≠ pad)
    (hnl : ∀ c ∈ alpha, c ≠ 10 ∧ c ≠ 13)
    (data : List Nat) (hbytes : ∀ b ∈ data, b < 256) :
    b32DecodeText alpha pad true (b32Encode alpha pad true data) = some data := by
  unfold b32DecodeText
  rw [b32StripText_encode alpha pad hnd hlen hpad hnl data hbytes]
  simp only
  have h := b32DecodeLoop_chunks data 0 hbytes
  dsimp only at h
  obtain ⟨hout, hph, hmod⟩ := h
  simp only [b32DecodeDigits]
  simp [hout, hph, hmod]

namespace XDesign.Stdlib.Serialization

/-! ### Deepening: Base32 lowercase, Ascii85 streaming, CSV rows, JSON escapes, PEM -/

/-- Public helper: with a Nodup alphabet, `b32FindIdx` finds a member at its
    first index. -/
theorem b32FindIdx_nodup_getElem (l : List Nat) (hnd : l.Nodup) :
    ∀ (i : Nat), (hi : i < l.length) → b32FindIdx l[i] l = some i := by
  induction l with
  | nil => intro i hi; simp at hi
  | cons x xs ih =>
      intro i hi
      cases i with
      | zero => simp [b32FindIdx]
      | succ i' =>
          have hi' : i' < xs.length := by simp at hi; omega
          have hne : x ≠ xs[i'] := by
            intro h
            have hmem : xs[i'] ∈ xs := List.getElem_mem hi'
            exact (List.nodup_cons.mp hnd).1 (h ▸ hmem)
          simp only [List.getElem_cons_succ]
          rw [b32FindIdx_map_succ _ xs (ih (List.nodup_cons.mp hnd).2 i' hi')]
          simp [hne]

theorem b32FindIdx_none_of_absent (ch : Nat) (l : List Nat)
    (h : ∀ x ∈ l, x ≠ ch) : b32FindIdx ch l = none := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
      have hx : x ≠ ch := h x (by simp)
      have hxs : ∀ y ∈ xs, y ≠ ch := fun y hy => h y (by simp [hy])
      simp [b32FindIdx, hx, ih hxs]

/-- Case-insensitive decoding (`base32_decode_value`, `base32.x:57-79`):
    a lowercase letter that is the +32 of an uppercase alphabet entry decodes
    to the same index. -/
theorem b32DecVal_lowercase (alpha : List Nat) (hnd : alpha.Nodup)
    (hal : ∀ c ∈ alpha, 65 ≤ c ∧ c ≤ 90)
    (i : Nat) (hi : i < alpha.length) :
    b32DecVal alpha (alpha[i] + 32) = some i := by
  unfold b32DecVal
  have hmem := hal (alpha[i]) (List.getElem_mem hi)
  have hne : ∀ x ∈ alpha, x ≠ alpha[i] + 32 := by
    intro x hx hxeq
    have := hal x hx
    omega
  rw [b32FindIdx_none_of_absent _ alpha hne]
  have hrange : 97 ≤ alpha[i] + 32 ∧ alpha[i] + 32 ≤ 122 := by omega
  rw [ite_eq_left hrange]
  have hsub : alpha[i] + 32 - 32 = alpha[i] := by omega
  rw [hsub]
  exact b32FindIdx_nodup_getElem alpha hnd i hi

/-- Each standard alphabet is Nodup and uppercase. -/
theorem b32StdAlphabet_nodup : b32StdAlphabet.Nodup := by decide
theorem b32StdAlphabet_range : ∀ c ∈ b32StdAlphabet, 50 ≤ c ∧ c ≤ 90 := by decide
theorem b32HexAlphabet_nodup : b32HexAlphabet.Nodup := by decide
theorem b32HexAlphabet_range : ∀ c ∈ b32HexAlphabet, 48 ≤ c ∧ c ≤ 86 := by decide

theorem b32DecVal_std_lower_A : b32DecVal b32StdAlphabet 97 = some 0 := by decide
theorem b32DecVal_hex_lower_a : b32DecVal b32HexAlphabet 97 = some 10 := by decide

/-- `base32_encoded_len` (`base32.x:81-90`): unpadded char count. -/
def b32EncodedLen (len : Int) : Int :=
  if len < 0 then 0 else ((len * 8 + 4) / 5)

theorem b32EncodedLen_neg (len : Int) (h : len < 0) : b32EncodedLen len = 0 := by
  unfold b32EncodedLen; rw [if_pos h]

theorem b32EncodedLen_examples :
    b32EncodedLen 0 = 0 ∧ b32EncodedLen 1 = 2 ∧ b32EncodedLen 5 = 8 ∧ b32EncodedLen 10 = 16 := by decide

theorem b32EncodedLen_nonneg (len : Int) (h : 0 ≤ len) :
    b32EncodedLen len = (len * 8 + 4) / 5 := by
  unfold b32EncodedLen
  have h' : ¬ len < 0 := by omega
  rw [if_neg h']

/-- `base32_decoded_len` (`base32.x:92-100`): floor `len*5/8`. -/
def b32DecodedLen (len : Int) : Int :=
  if len < 0 then 0 else (len * 5) / 8

theorem b32DecodedLen_examples :
    b32DecodedLen 0 = 0 ∧ b32DecodedLen 2 = 1 ∧ b32DecodedLen 8 = 5 ∧ b32DecodedLen 16 = 10 := by decide

/-- Round-trip per encoded block: decoding `b32EncodedLen k` chars gives `k`
    bytes (for k = 1..5). -/
theorem b32DecodedLen_encodedLen (k : Int) (h1 : 1 ≤ k) (h2 : k ≤ 5) :
    b32DecodedLen (b32EncodedLen k) = k := by
  unfold b32DecodedLen b32EncodedLen
  have h1' : ¬ k < 0 := by omega
  have h2' : ¬ ((k * 8 + 4) / 5 < 0) := by omega
  rw [if_neg h1', if_neg h2']
  have hk : 1 ≤ k.toNat ∧ k.toNat ≤ 5 := by omega
  -- decide after substituting k by its 5 cases
  omega

/-- Streaming encoder/decoder records (`ascii85.x:12-23`): the streaming API
    delegates to the whole-buffer codec; hence chunked decode with `flush`
    true is exactly `a85Decode`, and the encoder/decoder constructors start
    empty. -/
theorem ascii85_stream_decode_eq (text : List Nat) :
    a85Decode text = a85DecodeAux [] text := rfl

theorem ascii85_stream_empty_ok : a85Decode [] = some [] := by decide

theorem a85_is_space_six :
    a85IsSpace 32 = true ∧ a85IsSpace 9 = true ∧ a85IsSpace 10 = true ∧
    a85IsSpace 13 = true ∧ a85IsSpace 11 = true ∧ a85IsSpace 12 = true := by decide

theorem a85_is_space_false_33_117 :
    a85IsSpace 33 = false ∧ a85IsSpace 117 = false ∧ a85IsSpace 0 = false := by decide

/-- `ascii85_max_encoded_len` / `ascii85_encoded_len` (`ascii85.x:24-33`). -/
def a85EncodedLen (n : Int) : Int := (n + 3) / 4 * 5
def a85MaxEncodedLen (n : Int) : Int := if n < 0 then 0 else (n + 3) / 4 * 5

theorem a85EncodedLen_examples :
    a85EncodedLen 0 = 0 ∧ a85EncodedLen 1 = 5 ∧ a85EncodedLen 4 = 5 ∧ a85EncodedLen 5 = 10 := by decide

theorem a85MaxEncodedLen_nonneg (n : Int) (h : 0 ≤ n) :
    a85MaxEncodedLen n = a85EncodedLen n := by
  unfold a85MaxEncodedLen a85EncodedLen
  have h' : ¬ n < 0 := by omega
  rw [if_neg h']

theorem a85MaxEncodedLen_neg (n : Int) (h : n < 0) : a85MaxEncodedLen n = 0 := by
  unfold a85MaxEncodedLen; rw [if_pos h]

/-- Encoded length is a multiple of 5 and covers the input. -/
theorem a85EncodedLen_mul5 (n : Int) : a85EncodedLen n = ((n + 3) / 4) * 5 := rfl

theorem a85EncodedLen_ge (n : Int) (h : 0 ≤ n) : 5 * ((n + 3) / 4) ≥ n := by omega

/-- The text-level encoder of a 4-byte block has length 5 (`a85Encode`). -/
theorem a85Encode_length_one (a b c d : Nat) (ha : a < 256) (hb : b < 256)
    (hc : c < 256) (hd : d < 256)
    (hne : ¬ (a85BlockVal [a, b, c, d] = 0)) :
    (a85Encode [a, b, c, d]).length = 5 := by
  unfold a85Encode
  show (a85EncodeBlock [a, b, c, d] ++ a85Encode []).length = 5
  simp only [a85Encode, List.append_nil]
  unfold a85EncodeBlock
  have hcond : ¬ ([a, b, c, d].length = 4 ∧ a85BlockVal [a, b, c, d] = 0) := by
    simp [hne]
  rw [ite_eq_right hcond]
  have hk : ¬ ([a, b, c, d].length < 4) := by simp
  simp only [a85BlockValue, hk, ite_false]
  -- a85Digits v 5 has length 5 (existing a85Digits_eq_five)
  rw [a85Digits_eq_five]
  simp

end XDesign.Stdlib.Serialization

namespace XDesign.Stdlib.Serialization

/-! ### CSV record rows (`csv_parse` outer loops, `csv.x:17-121`) -/

/-- Fuel-driven row parser: parse field unless stack exhausted; on a delim
    keep collecting fields; on record end return fields plus rest. -/
def csvRowAux : Nat → Nat → List (List Nat) → List Nat →
    Option (List (List Nat) × List Nat × Bool)
  | 0, _, _, _ => none
  | fuel + 1, d, fields, rest =>
      match csvParseField d rest with
      | none => none
      | some (f, done, rest') =>
          if done then some (fields ++ [f], rest', true)
          else csvRowAux fuel d (fields ++ [f]) rest'

theorem csvRowAux_nil (d : Nat) (fields : List Nat) (fuel : Nat) :
    csvRowAux (fuel + 1) d [] [] = some ([[]], [], true) := by
  unfold csvRowAux
  simp [csvParseField]

/-- One formatted field at end of input parses to singleton row. -/
theorem csvRowAux_format_eof (d : Nat) (hd34 : d ≠ 34) (hd10 : d ≠ 10)
    (f : List Nat) (fuel : Nat) :
    csvRowAux (fuel + 1) d [] (csvFormatField d f) = some ([f], [], true) := by
  unfold csvRowAux
  rw [csvParseField_format_eof d hd34 hd10 f]
  simp

/-- One formatted field followed by the delimiter continues into the next
    field slot. -/
theorem csvRowAux_format_delim (d : Nat) (hd34 : d ≠ 34) (hd10 : d ≠ 10)
    (f : List Nat) (rest : List Nat) (fuel : Nat) :
    csvRowAux (fuel + 2) d [] (csvFormatField d f ++ d :: rest) =
      csvRowAux (fuel + 1) d [f] rest := by
  show (match csvParseField d (csvFormatField d f ++ d :: rest) with
      | none => none
      | some (f, done, rest') =>
          if done = true then some ([] ++ [f], rest', true) else csvRowAux (fuel + 1) d ([] ++ [f]) rest') = _
  rw [csvParseField_format_delim d hd34 hd10 f rest]
  simp

/-- A formatted field followed by LF completes a row. -/
theorem csvParseField_format_nl (d : Nat) (hd34 : d ≠ 34) (hd10 : d ≠ 10)
    (f : List Nat) (rest : List Nat) :
    csvParseField d (csvFormatField d f ++ 10 :: rest) = some (f, true, rest) := by
  by_cases hq : csvNeedsQuote d f = true
  · have hfmt : csvFormatField d f ++ 10 :: rest =
        34 :: (csvEscape f ++ 34 :: (10 :: rest)) := by
      simp [csvFormatField, hq, List.append_assoc]
    rw [hfmt]
    change csvQuotedAux d [] (csvEscape f ++ 34 :: (10 :: rest)) = some (f, true, rest)
    rw [csvQuotedAux_escape d hd34 f [] (10 :: rest) (by simp)]
    have h10 : ((10 : Nat) == d) = false := by simp [beq_iff_eq]; omega
    simp [csvAfterClose, h10]
  · have hfalse : csvNeedsQuote d f = false := by
      cases h : csvNeedsQuote d f <;> simp_all
    have hclean : csvClean d f := csvClean_of_needsQuote_false d f hfalse
    have hfmt : csvFormatField d f ++ 10 :: rest = f ++ (10 :: rest) := by
      simp [csvFormatField, hfalse]
    rw [hfmt]
    cases f with
    | nil =>
        change csvParseField d (10 :: rest) = some ([], true, rest)
        have h10 : ((10 : Nat) == d) = false := by simp [beq_iff_eq]; omega
        simp [csvParseField, csvBareAux, h10, hd10]
    | cons c cs =>
        have hc : c ≠ 34 := (hclean c (by simp)).2.1
        change csvParseField d (c :: (cs ++ 10 :: rest)) = some (c :: cs, true, rest)
        have hred : csvParseField d (c :: (cs ++ 10 :: rest)) =
            csvBareAux d [] (c :: (cs ++ 10 :: rest)) := by
          simp [csvParseField, hc]
        rw [hred]
        have hb := csvBareAux_clean d (c :: cs) hclean [] (10 :: rest)
        change csvBareAux d [] ((c :: cs) ++ (10 :: rest)) = some (c :: cs, true, rest)
        rw [hb]
        simp only [List.nil_append]
        have h10 : ((10 : Nat) == d) = false := by simp [beq_iff_eq]; omega
        simp [csvBareAux, h10]

theorem csvRowAux_format_nl (d : Nat) (hd34 : d ≠ 34) (hd10 : d ≠ 10)
    (f : List Nat) (rest : List Nat) (fuel : Nat) :
    csvRowAux (fuel + 1) d [] (csvFormatField d f ++ 10 :: rest) =
      some ([f], rest, true) := by
  unfold csvRowAux
  rw [csvParseField_format_nl d hd34 hd10 f rest]
  simp

/-- Two formatted fields separated by delimiter parse as a two-field row. -/
theorem csvRowAux_two_fields (d : Nat) (hd34 : d ≠ 34) (hd10 : d ≠ 10)
    (f g : List Nat) :
    csvRowAux 2 d [] (csvFormatField d f ++ d :: csvFormatField d g) =
      some ([f, g], [], true) := by
  have h := csvRowAux_format_delim d hd34 hd10 f (csvFormatField d g) 0
  rw [h]
  -- csvRowAux 1 d [f] (csvFormatField d g)
  show (match csvParseField d (csvFormatField d g) with
    | none => none
    | some (f', done, rest') =>
        if done = true then some ([f] ++ [f'], rest', true) else _) = some ([f, g], [], true)
  rw [csvParseField_format_eof d hd34 hd10 g]
  simp

/-- `csv_format`'s delimiter validation matches the source (`csv.x:13-15`). -/
theorem csvValidateDelimiter_examples :
    csvValidateDelimiter 44 = true ∧ csvValidateDelimiter 34 = false ∧
    csvValidateDelimiter 10 = false ∧ csvValidateDelimiter 13 = false := by decide

/-- `csvEscape` doubles every quote and copies other bytes. -/
theorem csvEscape_length_ge (f : List Nat) : f.length ≤ (csvEscape f).length := by
  induction f with
  | nil => simp [csvEscape]
  | cons c cs ih =>
      by_cases hc : c = 34
      · subst hc; simp [csvEscape]; omega
      · simp [csvEscape, hc]; omega

theorem csvEscape_length_eq_quotes (f : List Nat) :
    (csvEscape f).length = f.length + f.count 34 := by
  induction f with
  | nil => simp [csvEscape]
  | cons c cs ih =>
      by_cases hc : c = 34
      · subst hc; simp [csvEscape]; omega
      · simp [csvEscape, hc]; omega

/-- Helper equations for `csvEscape`. -/
theorem csvEscape_quote_cons (xs : List Nat) :
    csvEscape (34 :: xs) = 34 :: 34 :: csvEscape xs := by
  show (if (34 : Nat) = 34 then 34 :: 34 :: csvEscape xs else 34 :: csvEscape xs) = _
  rw [ite_eq_left rfl]

theorem csvEscape_cons (x : Nat) (xs : List Nat) (hx : x ≠ 34) :
    csvEscape (x :: xs) = x :: csvEscape xs := by
  show (if x = 34 then 34 :: 34 :: csvEscape xs else x :: csvEscape xs) = _
  rw [ite_eq_right hx]

/-- Escaping is injective. -/
theorem csvEscape_injective (a b : List Nat) (h : csvEscape a = csvEscape b) : a = b := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => rfl
      | cons y ys =>
          by_cases hy : y = 34
          · subst hy
            rw [csvEscape_quote_cons] at h
            simp [csvEscape] at h
          · rw [csvEscape_cons y ys hy] at h
            simp [csvEscape] at h
  | cons x xs ih =>
      cases b with
      | nil =>
          by_cases hx : x = 34
          · subst hx; rw [csvEscape_quote_cons] at h; simp [csvEscape] at h
          · rw [csvEscape_cons x xs hx] at h; simp [csvEscape] at h
      | cons y ys =>
          by_cases hx : x = 34 <;> by_cases hy : y = 34
          · subst hx; subst hy
            rw [csvEscape_quote_cons xs, csvEscape_quote_cons ys] at h
            simp only [List.cons.injEq, true_and] at h
            have := ih ys h
            subst this; rfl
          · subst hx
            rw [csvEscape_quote_cons xs, csvEscape_cons y ys hy] at h
            simp only [List.cons.injEq] at h
            obtain ⟨h1, _⟩ := h
            exact absurd h1.symm hy
          · subst hy
            rw [csvEscape_cons x xs hx, csvEscape_quote_cons ys] at h
            simp only [List.cons.injEq] at h
            obtain ⟨h1, _⟩ := h
            exact absurd h1 hx
          · rw [csvEscape_cons x xs hx, csvEscape_cons y ys hy] at h
            simp only [List.cons.injEq] at h
            obtain ⟨h1, h2⟩ := h
            subst h1
            have := ih ys h2
            subst this; rfl

end XDesign.Stdlib.Serialization

namespace XDesign.Stdlib.Serialization

/-! ### JSON escape completeness (`jsoncore_quote`/`jsoncore_unquote`) -/

/-- Characters escaped by `jsonQuoteChar` produce two-character escapes. -/
theorem jsonQuoteChar_escaped_length (c : Nat) (h : c = 34 ∨ c = 92 ∨ c = 10 ∨ c = 13 ∨ c = 9) :
    (jsonQuoteChar c).length = 2 := by
  unfold jsonQuoteChar
  rcases h with rfl | rfl | rfl | rfl | rfl <;> decide

theorem jsonQuoteChar_plain (c : Nat)
    (h : c ≠ 34 ∧ c ≠ 92 ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 9) :
    jsonQuoteChar c = [c] := by
  unfold jsonQuoteChar
  rcases h with ⟨h1, h2, h3, h4, h5⟩
  rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3, ite_eq_right h4, ite_eq_right h5]

/-- `jsonQuoteEsc` leaves normal printable ASCII characters unchanged. -/
theorem jsonQuoteEsc_printable (s : List Nat) (h : ∀ c ∈ s, c ≠ 34 ∧ c ≠ 92 ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 9) :
    jsonQuoteEsc s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 34 ∧ x ≠ 92 ∧ x ≠ 10 ∧ x ≠ 13 ∧ x ≠ 9 := fun x hx => h x (by simp [hx])
      show jsonQuoteChar c ++ jsonQuoteEsc cs = c :: cs
      rw [jsonQuoteChar_plain c hc, ih hcs]
      rfl

/-- Quoting a printable string only adds the surrounding quotes. -/
theorem jsonQuote_printable (s : List Nat) (h : ∀ c ∈ s, c ≠ 34 ∧ c ≠ 92 ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 9) :
    jsonQuote s = 34 :: (s ++ [34]) := by
  unfold jsonQuote
  rw [jsonQuoteEsc_printable s h]

/-- Single-character escape functions round-trip on the source escape set. -/
theorem jsonUnescapeChar_roundtrip :
    jsonUnescapeChar 110 = 10 ∧ jsonUnescapeChar 116 = 9 ∧
    jsonUnescapeChar 114 = 13 ∧ jsonUnescapeChar 98 = 8 ∧
    jsonUnescapeChar 102 = 12 ∧ jsonUnescapeChar 92 = 92 ∧
    jsonUnescapeChar 34 = 34 ∧ jsonUnescapeChar 47 = 47 ∧
    jsonUnescapeChar 97 = 97 := by decide

/-- Unquoting a quoted string of unescaped plain characters is the identity
    for characters that are not quote, backslash, or escape letters?  We prove
    a simpler sufficient check: no character equals 34 or 92. -/
theorem jsonUnquote_plain (s : List Nat) (h : ∀ c ∈ s, c ≠ 34 ∧ c ≠ 92) :
    jsonUnquote (34 :: (s ++ [34])) = some s := by
  unfold jsonUnquote
  have hbody : ∀ (t : List Nat) (ht : ∀ c ∈ t, c ≠ 34 ∧ c ≠ 92),
      jsonUnquoteBody (t ++ [34]) = some t := by
    intro t
    induction t with
    | nil => intro _; rfl
    | cons c cs ih =>
        intro ht
        have hc := ht c (by simp)
        have hcs' : ∀ x ∈ cs, x ≠ 34 ∧ x ≠ 92 := fun x hx => ht x (by simp [hx])
        simp only [List.cons_append]
        unfold jsonUnquoteBody
        rw [ite_eq_right hc.1, ite_eq_right hc.2]
        simp only [ih hcs']
  exact hbody s h

/-- Escaped-quote-only soundness: the unquoted body of `jsonQuote s` is `s`
    for any string (existing theorem restated as an alias). -/
theorem json_quote_unquote_id (s : List Nat) : jsonUnquote (jsonQuote s) = some s :=
  jsonUnquote_quote s

/-- `jsonEscapeHtml` length grows by 5 per special character (`<>&`). -/
theorem jsonEscapeHtml_length_ge (s : List Nat) :
    s.length ≤ (jsonEscapeHtml s).length := by
  induction s with
  | nil => simp [jsonEscapeHtml]
  | cons x xs ih =>
      have hstep : jsonEscapeHtml (x :: xs) =
          (if x = 60 then [92, 117, 48, 48, 51, 99]
           else if x = 62 then [92, 117, 48, 48, 51, 101]
           else if x = 38 then [92, 117, 48, 48, 50, 54]
           else [x]) ++ jsonEscapeHtml xs := rfl
      rw [hstep]
      have h1 : 1 ≤ (if x = 60 then [92, 117, 48, 48, 51, 99]
           else if x = 62 then [92, 117, 48, 48, 51, 101]
           else if x = 38 then [92, 117, 48, 48, 50, 54]
           else [x]).length := by
        by_cases h60 : x = 60
        · rw [ite_eq_left h60]; decide
        · rw [ite_eq_right h60]
          by_cases h62 : x = 62
          · rw [ite_eq_left h62]; decide
          · rw [ite_eq_right h62]
            by_cases h38 : x = 38
            · rw [ite_eq_left h38]; decide
            · rw [ite_eq_right h38]; simp
      simp only [List.length_append, List.length_cons]
      omega

/-- `jsonEscapeHtml` never introduces raw `<`, `>`, `&` (restated for completeness). -/
theorem jsonEscapeHtml_escapes_lt (s : List Nat) :
    ∀ c ∈ jsonEscapeHtml s, c ≠ 60 := fun c hc => (jsonEscapeHtml_no_specials s c hc).1

end XDesign.Stdlib.Serialization

namespace XDesign.Stdlib.Serialization

/-! ### PEM line parsing details (`pem_decode`, `pem.x:63-160`) -/

theorem pemBeginPrefix_length : pemBeginPrefix.length = 11 := by decide
theorem pemEndPrefix_length : pemEndPrefix.length = 9 := by decide
theorem pemDashes_length : pemDashes.length = 5 := by decide

theorem pemEndLine_length (typ : List Nat) :
    (pemEndLine typ).length = 9 + typ.length + 5 := by
  unfold pemEndLine
  have h1 : pemEndPrefix.length = 9 := by decide
  have h2 : pemDashes.length = 5 := by decide
  simp only [List.length_append, h1, h2]

/-- `pemDropSpaces` only strips leading 32 bytes. -/
theorem pemDropSpaces_cons_nospace (c : Nat) (cs : List Nat) (h : c ≠ 32) :
    pemDropSpaces (c :: cs) = c :: cs := by
  unfold pemDropSpaces
  rw [ite_eq_right h]

theorem pemDropSpaces_step (rest : List Nat) :
    pemDropSpaces (32 :: rest) = pemDropSpaces rest := by
  show (if (32 : Nat) = 32 then pemDropSpaces rest else _) = pemDropSpaces rest
  rw [ite_eq_left rfl]

theorem pemDropSpaces_append_spaces (n : Nat) (rest : List Nat) :
    pemDropSpaces (List.replicate n 32 ++ rest) = pemDropSpaces rest := by
  induction n with
  | zero => rfl
  | succ n ih =>
      rw [List.replicate_succ, List.cons_append]
      rw [pemDropSpaces_step]
      exact ih

/-- `pemSplitColon` on the formatted header line `key ++ ": " ++ value` with
    a colon-free key. -/
theorem pemSplitColon_format (key value : List Nat)
    (hk : ∀ c ∈ key, c ≠ 58) :
    pemSplitColon (key ++ 58 :: (32 :: value)) = some (key, pemDropSpaces value) := by
  induction key with
  | nil =>
      have hstep : pemSplitColon ([] ++ 58 :: (32 :: value)) = some ([], pemDropSpaces (32 :: value)) := by
        show (if (58 : Nat) = 58 then some ([], pemDropSpaces (32 :: value)) else _) = _
        rw [ite_eq_left rfl]
      rw [hstep, pemDropSpaces_step]
  | cons c cs ih =>
      have hc : c ≠ 58 := hk c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 58 := fun x hx => hk x (by simp [hx])
      have hstep : pemSplitColon (c :: (cs ++ 58 :: (32 :: value))) =
          match pemSplitColon (cs ++ 58 :: (32 :: value)) with
          | some (k, v) => some (c :: k, v)
          | none => none := by
        show (if c = 58 then some ([], pemDropSpaces (cs ++ 58 :: (32 :: value)))
              else match pemSplitColon (cs ++ 58 :: (32 :: value)) with
                | some (k, v) => some (c :: k, v)
                | none => none) = _
        rw [ite_eq_right hc]
      show pemSplitColon (c :: (cs ++ 58 :: (32 :: value))) = some (c :: cs, pemDropSpaces value)
      rw [hstep, ih hcs]

/-- `pemSplitColon` rejects colon-free lines (`pem.x:136-149`). -/
theorem pemSplitColon_none_of_no_colon2 (l : List Nat)
    (h : ∀ c ∈ l, c ≠ 58) : pemSplitColon l = none := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 58 := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 58 := fun x hx => h x (by simp [hx])
      show (if c = 58 then some ([], pemDropSpaces cs)
            else match pemSplitColon cs with
              | some (k, v) => some (c :: k, v)
              | none => none) = none
      rw [ite_eq_right hc, ih hcs]

/-- Single header line via the existing formatted-headers theorem. -/
theorem pemParseHeaders_single (key value : List Nat)
    (hk : ∀ c ∈ key, c ≠ 58)
    (hv : ∀ r, value ≠ 32 :: r) :
    pemParseHeaders [key ++ 58 :: (32 :: value), []] = ([(key, value)], []) := by
  have h := pemParseHeaders_format [(key, value)] [] (by
    intro kv hkv; simp only [List.mem_singleton] at hkv; subst hkv; exact ⟨hk, hv⟩)
    (Or.inl rfl)
  simpa [pemHeaderLine] using h

end XDesign.Stdlib.Serialization
