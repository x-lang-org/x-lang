import Init

set_option maxRecDepth 200000

/-
  XDesign.Stdlib.Compression
  ---------------------------
  Lean 4 models and machine-checked laws for pure algorithmic helpers in X's
  `stdlib/ext/compression` modules:

  * `flate.x`, `zlib.x`, `gzip.x`  : level clamping, gzip header/trailer checks
  * `compression.x`               : LSB-first bit reader/writer, bit reversal,
                                    Huffman length tables, fixed Huffman codes,
                                    stored-block framing, zlib/gzip wrappers
  * `lzw.x`                       : LZW table hash, MSB/LSB code packing,
                                    literal-width validation, width growth
  * `tar.x`                       : field strings, octal parsing/formatting,
                                    base-256 numbers, 512-byte rounding,
                                    header checksum, PAX lookup, typeflags
  * `zip.x`                       : little-endian integers, DOS date/time
                                    codec, EOCD scan, entry verification,
                                    Unix mode packing, method registry
  * `bzip2.x`                     : "BZh" header validation, MSB-first bit
                                    reader, move-to-front decode, CRC-32 update

  Model conventions (mirroring the X sources)
  * Bytes are `List Nat`; models apply `&&& 255` where X bytes are read through
    `_runtime_bytes_get` / `bytes` accessors, matching the 0..255 invariant.
  * Errors / `Result.error` are represented as `none`.
  * X `integer` values that are used only non-negatively are `Nat`; signed
    parameters (compression levels) and negative sentinels use `Int`; TAR
    octal parsing returns `Int` because `parse.integer` accepts signs.
  * Index loops are expressed as structural recursion over lists or fuel.
  * No Mathlib, no `sorry`, no custom axioms, no `native_decide`.
-/

namespace XDesign.Stdlib.Compression

/-! ## Common list / byte helpers -/

/-- Safe byte read (out-of-range yields 0), masked to a byte. -/
def getByte (bs : List Nat) (i : Nat) : Nat := bs.getD i 0 &&& 255

/-- `bytes.slice(data, start, end)` (exclusive end) on lists. -/
def sliceRange (bs : List Nat) (start stop : Nat) : List Nat :=
  (bs.drop start).take (stop - start)

theorem listGetD_append (xs ys : List Nat) (i d : Nat) :
    (xs ++ ys).getD i d =
      if i < xs.length then xs.getD i d else ys.getD (i - xs.length) d := by
  induction xs generalizing i with
  | nil => simp
  | cons a as ih =>
      cases i with
      | zero => simp
      | succ j =>
          simp only [List.cons_append, List.getD_cons_succ, List.length_cons]
          rw [ih]
          by_cases h : j < as.length
          · have h' : j + 1 < as.length + 1 := by omega
            simp [h, h']
          · have h' : ¬ (j + 1 < as.length + 1) := by omega
            have hidx : j + 1 - (as.length + 1) = j - as.length := by omega
            simp [h, h', hidx]

theorem getByte_append_left (xs ys : List Nat) (i : Nat) (hi : i < xs.length) :
    getByte (xs ++ ys) i = getByte xs i := by
  unfold getByte
  rw [listGetD_append]
  simp [hi]

theorem getByte_append_right (xs ys : List Nat) (i : Nat) (hi : xs.length ≤ i) :
    getByte (xs ++ ys) i = getByte ys (i - xs.length) := by
  unfold getByte
  rw [listGetD_append]
  simp only [show ¬ i < xs.length by omega, if_false]

theorem getByte_cons_zero (a : Nat) (as : List Nat) : getByte (a :: as) 0 = a &&& 255 := by
  simp [getByte, List.getD_cons_zero]

theorem getByte_cons_succ (a : Nat) (as : List Nat) (i : Nat) :
    getByte (a :: as) (i + 1) = getByte as i := by
  simp [getByte, List.getD_cons_succ]

theorem sliceRange_length_of_le (bs : List Nat) (s e : Nat) (h : e ≤ bs.length) :
    (sliceRange bs s e).length = e - s := by
  unfold sliceRange
  rw [List.length_take, List.length_drop]
  have h1 : e - s ≤ bs.length - s := by omega
  exact Nat.min_eq_left h1

theorem sliceRange_length (bs : List Nat) (s e : Nat) :
    (sliceRange bs s e).length ≤ e - s := by
  unfold sliceRange
  rw [List.length_take]
  exact Nat.min_le_left _ _

theorem sliceRange_append_left (xs ys : List Nat) (s e : Nat) (he : e ≤ xs.length) :
    sliceRange (xs ++ ys) s e = sliceRange xs s e := by
  unfold sliceRange
  rw [List.drop_append]
  have hlen : e - s ≤ (xs.drop s).length := by
    rw [List.length_drop]
    omega
  rw [List.take_append_of_le_length hlen]

/-! ## 1. Compression level clamping (`flate_level_value`, `zlib_level_value`, `gzip_level_value`) -/

/-- Shared model of the three identical `*_level_value` helpers:
    negative levels become 6, levels above 9 are clamped to 9. -/
def levelValue (level : Int) : Int :=
  if level < 0 then 6
  else if level > 9 then 9
  else level

def flateLevelValue (level : Int) : Int := levelValue level
def zlibLevelValue (level : Int) : Int := levelValue level
def gzipLevelValue (level : Int) : Int := levelValue level

theorem levelValue_in_range (level : Int) (h0 : 0 ≤ level) (h9 : level ≤ 9) :
    levelValue level = level := by
  unfold levelValue
  have h1 : ¬ level < 0 := by omega
  have h2 : ¬ level > 9 := by omega
  simp [h1, h2]

theorem levelValue_neg (level : Int) (h : level < 0) : levelValue level = 6 := by
  unfold levelValue
  simp [h]

theorem levelValue_high (level : Int) (h : 9 < level) : levelValue level = 9 := by
  unfold levelValue
  have h1 : ¬ level < 0 := by omega
  simp [h1, h]

theorem levelValue_minus_one : levelValue (-1) = 6 := by decide
theorem levelValue_minus_two : levelValue (-2) = 6 := by decide
theorem levelValue_zero : levelValue 0 = 0 := by decide
theorem levelValue_nine : levelValue 9 = 9 := by decide
theorem levelValue_ten : levelValue 10 = 9 := by decide
theorem levelValue_hundred : levelValue 100 = 9 := by decide

theorem levelValue_ge_zero (level : Int) : 0 ≤ levelValue level := by
  unfold levelValue
  split
  · decide
  · split
    · omega
    · omega

theorem levelValue_le_nine (level : Int) : levelValue level ≤ 9 := by
  unfold levelValue
  split
  · decide
  · split
    · omega
    · omega

theorem levelValue_range (level : Int) : 0 ≤ levelValue level ∧ levelValue level ≤ 9 :=
  ⟨levelValue_ge_zero level, levelValue_le_nine level⟩

theorem flate_zlib_gzip_level_agree (level : Int) :
    flateLevelValue level = zlibLevelValue level ∧
    zlibLevelValue level = gzipLevelValue level := by
  exact ⟨rfl, rfl⟩

/-! ## 2. DEFLATE LSB-first bit I/O (`compression.x`) -/

/-- Little-endian byte-list value: `b0 + 256*b1 + 256^2*b2 + ...`. -/
def bytesToNatLE : List Nat → Nat
  | [] => 0
  | b :: rest => (b &&& 255) + 256 * bytesToNatLE rest

theorem bytesToNatLE_append (xs ys : List Nat) :
    bytesToNatLE (xs ++ ys) = bytesToNatLE xs + bytesToNatLE ys * 256 ^ xs.length := by
  induction xs with
  | nil => simp [bytesToNatLE]
  | cons x xt ih =>
      simp only [List.cons_append, bytesToNatLE, List.length_cons]
      rw [ih, Nat.pow_succ, Nat.mul_add]
      rw [Nat.mul_left_comm 256 (bytesToNatLE ys) (256 ^ xt.length)]
      rw [Nat.mul_comm 256 (256 ^ xt.length)]
      omega

theorem bytesToNatLE_lt (xs : List Nat) : bytesToNatLE xs < 256 ^ xs.length := by
  induction xs with
  | nil => simp [bytesToNatLE]
  | cons x xt ih =>
      simp only [bytesToNatLE, List.length_cons]
      have hb : (x &&& 255) < 256 := by
        have h : (255 : Nat) = 2 ^ 8 - 1 := by decide
        rw [h, Nat.and_two_pow_sub_one_eq_mod]
        omega
      rw [Nat.pow_succ]
      have hmul : 256 * bytesToNatLE xt < 256 * 256 ^ xt.length :=
        Nat.mul_lt_mul_of_pos_left ih (by decide)
      rw [Nat.mul_comm 256 (256 ^ xt.length)] at hmul
      omega

theorem pow2_8k (k : Nat) : 2 ^ (8 * k) = 256 ^ k := by
  induction k with
  | zero => simp
  | succ k ih =>
      rw [Nat.mul_succ, Nat.pow_add, ih]
      exact (Nat.pow_succ 256 k).symm

theorem shiftRight_mul_pow (buf k : Nat) : buf >>> (8 * k) = buf / 256 ^ k := by
  rw [Nat.shiftRight_eq_div_pow, pow2_8k]

theorem and255_idem (x : Nat) : (x &&& 255) &&& 255 = x &&& 255 := by
  rw [Nat.and_assoc]
  have h : ((255 : Nat) &&& 255) = 255 := by decide
  rw [h]

theorem and255_eq_mod (x : Nat) : x &&& 255 = x % 256 := by
  have h : (255 : Nat) = 2 ^ 8 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod]

theorem mask_eq_two_pow (n : Nat) : (1 <<< n) - 1 = 2 ^ n - 1 := by
  rw [Nat.shiftLeft_eq]; simp

theorem or_shift_eq_add (a b i : Nat) (hb : b < 2 ^ i) :
    b ||| (a <<< i) = a <<< i + b := by
  rw [Nat.or_comm, ← Nat.shiftLeft_add_eq_or_of_lt hb]

/-- Emit `k` low bytes of `buf`, shifting right by 8 each time. -/
def flushBytesFuel : Nat → Nat → Nat → List Nat
  | 0, _, _ => []
  | n + 1, buf, bits =>
      if 8 ≤ bits then (buf &&& 255) :: flushBytesFuel n (buf >>> 8) (bits - 8) else []

/-- `compression_bw_write_bits`'s inner `while bit_count >= 8` flush loop. -/
def flushBytes (buf bits : Nat) : List Nat := flushBytesFuel (bits / 8) buf bits

theorem flushBytesFuel_len (k buf bits : Nat) (h : k ≤ bits / 8) :
    (flushBytesFuel k buf bits).length = k := by
  induction k generalizing buf bits with
  | zero => simp [flushBytesFuel]
  | succ k ih =>
      have h8 : 8 ≤ bits := by omega
      simp only [flushBytesFuel, if_pos h8, List.length_cons]
      rw [ih]
      omega

theorem flushBytes_len (buf bits : Nat) : (flushBytes buf bits).length = bits / 8 :=
  flushBytesFuel_len (bits / 8) buf bits (Nat.le_refl _)

theorem flushBytesFuel_val (k buf bits : Nat) (h : k ≤ bits / 8) :
    bytesToNatLE (flushBytesFuel k buf bits) = buf % 256 ^ k := by
  induction k generalizing buf bits with
  | zero => simp [flushBytesFuel, bytesToNatLE, Nat.mod_one]
  | succ k ih =>
      have h8 : 8 ≤ bits := by omega
      have hk : k ≤ (bits - 8) / 8 := by omega
      simp only [flushBytesFuel, if_pos h8]
      rw [bytesToNatLE, and255_idem, and255_eq_mod]
      have hih := ih (buf >>> 8) (bits - 8) hk
      rw [hih]
      have hshr : buf >>> 8 = buf / 256 := by
        rw [Nat.shiftRight_eq_div_pow]
      rw [hshr, Nat.pow_succ, Nat.mul_comm (256 ^ k) 256]
      have hmod := Nat.div_add_mod (buf % (256 * 256 ^ k)) 256
      have hxdiv := Nat.mod_mul_right_div_self buf 256 (256 ^ k)
      have hxmod := Nat.mod_mul_right_mod buf 256 (256 ^ k)
      rw [hxdiv, hxmod] at hmod
      rw [← hmod]
      omega

/-- State of `compression_bw_*` (BitWriter record, list-based). -/
structure BWState where
  data : List Nat
  buf : Nat
  bits : Nat
  deriving DecidableEq, Repr

def bwEmpty : BWState := ⟨[], 0, 0⟩

def bwStreamVal (w : BWState) : Nat :=
  bytesToNatLE w.data + w.buf * 256 ^ w.data.length

def bwStreamLen (w : BWState) : Nat :=
  8 * w.data.length + w.bits

def bwCanon (w : BWState) : Prop := w.buf < 2 ^ w.bits

/-- Exact model of `compression_bw_write_bits`:
    append `count` low bits of `value` at the current bit position and flush
    every complete low byte, matching the source's `while bit_count >= 8`. -/
def bwWriteBitsCore (w : BWState) (value count : Nat) : BWState :=
  let mask := (1 <<< count) - 1
  let buf0 := w.buf ||| ((value &&& mask) <<< w.bits)
  let bits0 := w.bits + count
  let k := bits0 / 8
  let emitted := flushBytesFuel k buf0 bits0
  { data := w.data ++ emitted
    buf := buf0 >>> (8 * k)
    bits := bits0 % 8 }

/-- `compression_bw_write_bits`'s argument checks (`count <= 0` no-op,
    `count > 16` runtime failure modelled as `none`). -/
def bwWriteBits (w : BWState) (value : Int) (count : Int) : Option BWState :=
  if count ≤ 0 then some w
  else if count > 16 then none
  else some (bwWriteBitsCore w value.toNat count.toNat)

theorem bwWriteBitsCore_canon_bound (w : BWState) (value count : Nat)
    (hcanon : bwCanon w) :
    w.buf ||| (((value &&& ((1 <<< count) - 1)) <<< w.bits)) <
      2 ^ (w.bits + count) := by
  have h1 : w.buf < 2 ^ (w.bits + count) := by
    have hle : 2 ^ w.bits ≤ 2 ^ (w.bits + count) := by
      apply Nat.pow_le_pow_right (by decide)
      omega
    exact Nat.lt_of_lt_of_le hcanon hle
  have h2 : ((value &&& ((1 <<< count) - 1)) <<< w.bits) < 2 ^ (w.bits + count) := by
    have hmasklt : ((1 <<< count) - 1) < 2 ^ count := by
      rw [Nat.shiftLeft_eq]; simp
      have := Nat.two_pow_pos count
      omega
    have hv : value &&& (((1 <<< count) - 1)) < 2 ^ count :=
      Nat.and_lt_two_pow value hmasklt
    rw [show ((value &&& ((1 <<< count) - 1)) <<< w.bits) =
        (value &&& ((1 <<< count) - 1)) * 2 ^ w.bits from Nat.shiftLeft_eq _ _]
    rw [Nat.pow_add, Nat.mul_comm (2 ^ w.bits) (2 ^ count)]
    exact Nat.mul_lt_mul_of_pos_right hv (Nat.two_pow_pos w.bits)
  exact Nat.or_lt_two_pow h1 h2

theorem div_256pow_lt (x bits k : Nat) (hx : x < 2 ^ bits) (hk : 8 * k ≤ bits) :
    x / 256 ^ k < 2 ^ (bits - 8 * k) := by
  rw [Nat.div_lt_iff_lt_mul (Nat.pow_pos (by decide : 0 < 256))]
  rw [← pow2_8k k, ← Nat.pow_add]
  have hexp : bits - 8 * k + 8 * k = bits := by omega
  rw [hexp]
  exact hx

theorem bwWriteBitsCore_val (w : BWState) (value count : Nat) (hcanon : bwCanon w) :
    bwStreamVal (bwWriteBitsCore w value count) =
      bwStreamVal w + ((value &&& ((1 <<< count) - 1)) <<< bwStreamLen w) := by
  let mask := (1 <<< count) - 1
  let vpart := value &&& mask
  let buf0 := w.buf ||| (vpart <<< w.bits)
  let bits0 := w.bits + count
  let k := bits0 / 8
  let emitted := flushBytesFuel k buf0 bits0
  have hlen : emitted.length = k := flushBytesFuel_len k buf0 bits0 (Nat.le_refl _)
  have hvalem : bytesToNatLE emitted = buf0 % 256 ^ k :=
    flushBytesFuel_val k buf0 bits0 (Nat.le_refl _)
  have hdecomp : buf0 % 256 ^ k + (buf0 / 256 ^ k) * 256 ^ k = buf0 := by
    have h := Nat.mod_add_div buf0 (256 ^ k)
    rw [Nat.mul_comm (256 ^ k) (buf0 / 256 ^ k)] at h
    exact h
  have hcombine : buf0 % 256 ^ k * 256 ^ w.data.length +
      (buf0 / 256 ^ k) * 256 ^ (w.data.length + k) = buf0 * 256 ^ w.data.length := by
    rw [Nat.pow_add,
        ← Nat.mul_assoc (buf0 / 256 ^ k) (256 ^ w.data.length) (256 ^ k),
        Nat.mul_right_comm (buf0 / 256 ^ k) (256 ^ w.data.length) (256 ^ k),
        ← Nat.add_mul, hdecomp]
  have hbuf0eq : buf0 = (vpart <<< w.bits) + w.buf := by
    have h := or_shift_eq_add vpart w.buf w.bits (by simpa [bwCanon] using hcanon)
    rw [← h]
  have hpow : 2 ^ w.bits * 256 ^ w.data.length = 2 ^ bwStreamLen w := by
    unfold bwStreamLen
    rw [← pow2_8k w.data.length, ← Nat.pow_add]
    congr 1
    omega
  have hsplit : bytesToNatLE w.data + ((vpart <<< w.bits) + w.buf) * 256 ^ w.data.length =
      (bytesToNatLE w.data + w.buf * 256 ^ w.data.length) +
        vpart * 2 ^ bwStreamLen w := by
    rw [Nat.add_mul, Nat.mul_comm w.buf (256 ^ w.data.length)]
    rw [show (vpart <<< w.bits) = vpart * 2 ^ w.bits from Nat.shiftLeft_eq _ _]
    rw [Nat.mul_assoc vpart (2 ^ w.bits) (256 ^ w.data.length), hpow]
    omega
  have hunfold : bwStreamVal (bwWriteBitsCore w value count) =
      bytesToNatLE (w.data ++ emitted) +
        (buf0 >>> (8 * k)) * 256 ^ (w.data ++ emitted).length := rfl
  calc
    bwStreamVal (bwWriteBitsCore w value count)
        = bytesToNatLE (w.data ++ emitted) +
            (buf0 >>> (8 * k)) * 256 ^ (w.data ++ emitted).length := hunfold
    _ = bytesToNatLE w.data + (buf0 % 256 ^ k) * 256 ^ w.data.length +
            (buf0 / 256 ^ k) * 256 ^ (w.data.length + k) := by
            rw [bytesToNatLE_append, List.length_append, hlen, hvalem]
            rw [shiftRight_mul_pow]
    _ = bytesToNatLE w.data + buf0 * 256 ^ w.data.length := by
            rw [Nat.add_assoc, hcombine]
    _ = bytesToNatLE w.data + ((vpart <<< w.bits) + w.buf) * 256 ^ w.data.length := by
            rw [hbuf0eq]
    _ = (bytesToNatLE w.data + w.buf * 256 ^ w.data.length) +
            vpart * 2 ^ bwStreamLen w := hsplit
    _ = bwStreamVal w + ((value &&& ((1 <<< count) - 1)) <<< bwStreamLen w) := by
            unfold bwStreamVal
            rw [Nat.shiftLeft_eq]

theorem bwWriteBitsCore_len (w : BWState) (value count : Nat) :
    bwStreamLen (bwWriteBitsCore w value count) = bwStreamLen w + count := by
  let buf0 := w.buf ||| ((value &&& ((1 <<< count) - 1)) <<< w.bits)
  let bits0 := w.bits + count
  let k := bits0 / 8
  let emitted := flushBytesFuel k buf0 bits0
  have hlen : emitted.length = k := flushBytesFuel_len k buf0 bits0 (Nat.le_refl _)
  have hmod := Nat.mod_add_div bits0 8
  have hunfold : bwStreamLen (bwWriteBitsCore w value count) =
      8 * (w.data ++ emitted).length + (bits0 % 8) := rfl
  rw [hunfold, List.length_append, hlen]
  unfold bwStreamLen
  omega

theorem bwWriteBitsCore_bits_lt (w : BWState) (value count : Nat) :
    (bwWriteBitsCore w value count).bits < 8 := by
  have h : (bwWriteBitsCore w value count).bits = (w.bits + count) % 8 := rfl
  rw [h]
  exact Nat.mod_lt _ (by decide)

theorem bwWriteBitsCore_canon (w : BWState) (value count : Nat) (hcanon : bwCanon w) :
    bwCanon (bwWriteBitsCore w value count) := by
  let buf0 := w.buf ||| ((value &&& ((1 <<< count) - 1)) <<< w.bits)
  let bits0 := w.bits + count
  let k := bits0 / 8
  have hlt0 : buf0 < 2 ^ bits0 :=
    bwWriteBitsCore_canon_bound w value count hcanon
  have hk : 8 * k ≤ bits0 := by
    have h := Nat.mod_add_div bits0 8
    omega
  have hdiv := div_256pow_lt buf0 bits0 k hlt0 hk
  have hmod := Nat.mod_add_div bits0 8
  have hsub : bits0 - 8 * k = bits0 % 8 := by omega
  unfold bwCanon
  change (buf0 >>> (8 * k)) < 2 ^ (bits0 % 8)
  rw [shiftRight_mul_pow, ← hsub]
  exact hdiv

theorem bwWriteBitsCore_spec (w : BWState) (value count : Nat) (hcanon : bwCanon w) :
    bwCanon (bwWriteBitsCore w value count) ∧
    (bwWriteBitsCore w value count).bits < 8 ∧
    bwStreamLen (bwWriteBitsCore w value count) = bwStreamLen w + count ∧
    bwStreamVal (bwWriteBitsCore w value count) =
      bwStreamVal w + ((value &&& ((1 <<< count) - 1)) <<< bwStreamLen w) :=
  ⟨bwWriteBitsCore_canon w value count hcanon,
   bwWriteBitsCore_bits_lt w value count,
   bwWriteBitsCore_len w value count,
   bwWriteBitsCore_val w value count hcanon⟩

theorem bwWriteBits_nonpos (w : BWState) (value count : Int) (h : count ≤ 0) :
    bwWriteBits w value count = some w := by
  unfold bwWriteBits
  simp [h]

theorem bwWriteBits_high (w : BWState) (value count : Int) (h : 16 < count) :
    bwWriteBits w value count = none := by
  unfold bwWriteBits
  have h1 : ¬ count ≤ 0 := by omega
  simp [h1, h]

theorem bwWriteBits_core_eq (w : BWState) (value count : Int)
    (h0 : 0 < count) (h16 : count ≤ 16) :
    bwWriteBits w value count =
      some (bwWriteBitsCore w value.toNat count.toNat) := by
  unfold bwWriteBits
  have h1 : ¬ count ≤ 0 := by omega
  have h2 : ¬ count > 16 := by omega
  simp [h1, h2]

theorem bwWriteBits_zero (w : BWState) (value : Int) :
    bwWriteBits w value 0 = some w :=
  bwWriteBits_nonpos w value 0 (by decide)

theorem bwWriteBits_negative (w : BWState) (value : Int) :
    bwWriteBits w value (-3) = some w :=
  bwWriteBits_nonpos w value (-3) (by decide)

theorem bwWriteBits_too_large (w : BWState) (value : Int) :
    bwWriteBits w value 17 = none :=
  bwWriteBits_high w value 17 (by decide)

/-- `compression_bw_align` (padding with a final zero-extended byte). -/
def bwAlign (w : BWState) : BWState :=
  if w.bits = 0 then w
  else { data := w.data ++ [w.buf &&& 255], buf := 0, bits := 0 }

theorem bwAlign_bits (w : BWState) : (bwAlign w).bits = 0 := by
  unfold bwAlign
  by_cases h : w.bits = 0 <;> simp [h]

theorem bwAlign_canon (w : BWState) (hcanon : bwCanon w) : bwCanon (bwAlign w) := by
  unfold bwCanon at *
  unfold bwAlign
  by_cases h : w.bits = 0
  · simp [h] at hcanon ⊢
    omega
  · simp [h]

theorem bwAlign_idem (w : BWState) : bwAlign (bwAlign w) = bwAlign w := by
  unfold bwAlign
  by_cases h : w.bits = 0 <;> simp [h]

theorem bwAlign_streamVal (w : BWState) (hcanon : bwCanon w) (hbits : w.bits < 8) :
    bwStreamVal (bwAlign w) = bwStreamVal w := by
  by_cases h0 : w.bits = 0
  · simp [bwAlign, h0]
  · have hdata : (bwAlign w).data = w.data ++ [w.buf &&& 255] := by
      simp [bwAlign, h0]
    have hbits0 : (bwAlign w).bits = 0 := bwAlign_bits w
    have hbuf0 : (bwAlign w).buf = 0 := by
      simp [bwAlign, h0]
    have hbuf : w.buf < 256 := by
      have h1 : w.buf < 2 ^ w.bits := hcanon
      have h2 : 2 ^ w.bits ≤ 2 ^ 7 := Nat.pow_le_pow_right (by decide) (by omega)
      omega
    have hand : w.buf &&& 255 = w.buf := by
      rw [and255_eq_mod, Nat.mod_eq_of_lt hbuf]
    have hsingle : bytesToNatLE [w.buf] = w.buf := by
      simp [bytesToNatLE, hand]
    unfold bwStreamVal
    rw [hdata, hbuf0, hand, bytesToNatLE_append, hsingle]
    simp

theorem bwAlign_data_len (w : BWState) (hbits : w.bits < 8) :
    (bwAlign w).data.length = w.data.length + (if w.bits = 0 then 0 else 1) := by
  unfold bwAlign
  split <;> simp_all

/-- State of `compression_br_*` (BitReader record, list-based). -/
structure BRState where
  rest : List Nat
  buf : Nat
  bits : Nat
  deriving DecidableEq, Repr

def brCanon (r : BRState) : Prop := r.buf < 2 ^ r.bits

def brVal (r : BRState) : Nat :=
  r.buf + bytesToNatLE r.rest * 2 ^ r.bits

def brLen (r : BRState) : Nat :=
  r.bits + 8 * r.rest.length

def brEmpty (data : List Nat) : BRState := ⟨data, 0, 0⟩

theorem brEmpty_canon (data : List Nat) : brCanon (brEmpty data) := by
  unfold brCanon brEmpty; simp

theorem brEmpty_val (data : List Nat) : brVal (brEmpty data) = bytesToNatLE data := by
  unfold brVal brEmpty; simp

theorem brEmpty_len (data : List Nat) : brLen (brEmpty data) = 8 * data.length := by
  unfold brLen brEmpty; simp

/-- Pull bytes until at least `need` bits are buffered (the source's
    `while bits < count` loop). -/
def brFill (buf bits : Nat) (rest : List Nat) (need : Nat) : Option (Nat × Nat × List Nat) :=
  if need ≤ bits then some (buf, bits, rest)
  else
    match rest with
    | [] => none
    | b :: bs => brFill (buf ||| ((b &&& 255) <<< bits)) (bits + 8) bs need

theorem brFill_isSome_iff (buf bits need : Nat) (rest : List Nat) :
    (brFill buf bits rest need).isSome ↔ need ≤ bits + 8 * rest.length := by
  induction rest generalizing buf bits need with
  | nil =>
      by_cases h : need ≤ bits
      · simp [brFill, h]
      · simp [brFill, h]
  | cons b bs ih =>
      by_cases h : need ≤ bits
      · simp [brFill, h]
        omega
      · simp only [brFill]
        rw [if_neg h]
        rw [ih]
        simp only [List.length_cons]
        omega

theorem brFill_step_bound (buf bits b : Nat) (hb : b &&& 255 < 256)
    (hcanon : buf < 2 ^ bits) :
    (buf ||| ((b &&& 255) <<< bits)) < 2 ^ (bits + 8) := by
  have h1 : buf < 2 ^ (bits + 8) := by
    have hle : 2 ^ bits ≤ 2 ^ (bits + 8) := by
      apply Nat.pow_le_pow_right (by decide)
      omega
    exact Nat.lt_of_lt_of_le hcanon hle
  have h2 : ((b &&& 255) <<< bits) < 2 ^ (bits + 8) := by
    rw [Nat.shiftLeft_eq]
    have hpow : 2 ^ (bits + 8) = 256 * 2 ^ bits := by
      rw [Nat.pow_add]; simp
      omega
    rw [hpow]
    exact Nat.mul_lt_mul_of_pos_right hb (Nat.two_pow_pos bits)
  exact Nat.or_lt_two_pow h1 h2

theorem brFill_spec (buf bits need : Nat) (rest : List Nat) (hcanon : buf < 2 ^ bits) :
    match brFill buf bits rest need with
    | none => need > bits + 8 * rest.length
    | some (v, bits', rest') =>
        v < 2 ^ bits' ∧ need ≤ bits' ∧
        v + bytesToNatLE rest' * 2 ^ bits' = buf + bytesToNatLE rest * 2 ^ bits ∧
        bits' + 8 * rest'.length = bits + 8 * rest.length := by
  induction rest generalizing buf bits need with
  | nil =>
      by_cases h : need ≤ bits
      · simp only [brFill]
        rw [if_pos h]
        refine ⟨hcanon, h, ?_, ?_⟩
        · simp
        · simp
      · simp only [brFill]
        rw [if_neg h]
        simp only [List.length_nil, Nat.mul_zero, Nat.add_zero]
        omega
  | cons b bs ih =>
      by_cases h : need ≤ bits
      · simp only [brFill]
        rw [if_pos h]
        refine ⟨hcanon, h, ?_, ?_⟩
        · simp
        · simp
      · simp only [brFill]
        rw [if_neg h]
        have hb : b &&& 255 < 256 := by
          rw [and255_eq_mod]
          exact Nat.mod_lt _ (by decide)
        have hcanon' := brFill_step_bound buf bits b hb hcanon
        have hval_step : (buf ||| ((b &&& 255) <<< bits)) +
            bytesToNatLE bs * 2 ^ (bits + 8) =
            buf + bytesToNatLE (b :: bs) * 2 ^ bits := by
          have hdisj := or_shift_eq_add (b &&& 255) buf bits (by simpa [brCanon] using hcanon)
          have hpow2 : 2 ^ (bits + 8) = 2 ^ bits * 256 := by rw [Nat.pow_add]
          have hB : bytesToNatLE bs * (2 ^ bits * 256) =
              (256 * bytesToNatLE bs) * 2 ^ bits := by
            rw [Nat.mul_comm (2 ^ bits) 256,
                ← Nat.mul_assoc (bytesToNatLE bs) 256 (2 ^ bits),
                Nat.mul_comm (bytesToNatLE bs) 256]
          calc
            (buf ||| ((b &&& 255) <<< bits)) + bytesToNatLE bs * 2 ^ (bits + 8)
                = (((b &&& 255) <<< bits) + buf) + bytesToNatLE bs * (2 ^ bits * 256) := by
                    rw [hdisj, hpow2]
            _ = ((b &&& 255) * 2 ^ bits + buf) + (256 * bytesToNatLE bs) * 2 ^ bits := by
                    rw [Nat.shiftLeft_eq, hB]
            _ = buf + ((b &&& 255) + 256 * bytesToNatLE bs) * 2 ^ bits := by
                    rw [Nat.add_mul]
                    omega
            _ = buf + bytesToNatLE (b :: bs) * 2 ^ bits := by
                    rw [bytesToNatLE]
        have hstep := ih (buf ||| ((b &&& 255) <<< bits)) (bits + 8) need hcanon'
        cases hres : brFill (buf ||| ((b &&& 255) <<< bits)) (bits + 8) bs need with
        | none =>
            rw [hres] at hstep
            simp only [List.length_cons]
            omega
        | some t =>
            rcases t with ⟨v, bits', rest'⟩
            rw [hres] at hstep
            refine ⟨hstep.1, hstep.2.1, ?_, ?_⟩
            · rw [hstep.2.2.1, hval_step]
            · rw [hstep.2.2.2]
              simp only [List.length_cons]
              omega

theorem div_two_pow_lt (x a b : Nat) (hx : x < 2 ^ a) (hb : b ≤ a) :
    x / 2 ^ b < 2 ^ (a - b) := by
  rw [Nat.div_lt_iff_lt_mul (Nat.two_pow_pos b)]
  rw [← Nat.pow_add]
  have hexp : a - b + b = a := by omega
  rw [hexp]
  exact hx

/-- `compression_br_read_bits` minus its `Int` range wrapper. -/
def brReadBitsCore (r : BRState) (count : Nat) : Option (Nat × BRState) :=
  if count = 0 then some (0, r)
  else
    match brFill r.buf r.bits r.rest count with
    | none => none
    | some (v, bits, rest) =>
        some (v &&& ((1 <<< count) - 1),
              { rest := rest, buf := v >>> count, bits := bits - count })

/-- `compression_br_read_bits` including the `count < 0 or count > 16` guard. -/
def brReadBits (r : BRState) (count : Int) : Option (Nat × BRState) :=
  if count < 0 ∨ count > 16 then none
  else brReadBitsCore r count.toNat

theorem brReadBits_invalid_high (r : BRState) (count : Int) (h : 16 < count) :
    brReadBits r count = none := by
  unfold brReadBits
  simp [show count < 0 ∨ 16 < count by omega]

theorem brReadBits_invalid_neg (r : BRState) (count : Int) (h : count < 0) :
    brReadBits r count = none := by
  unfold brReadBits
  simp [show count < 0 ∨ 16 < count by omega]

theorem brReadBits_zero (r : BRState) : brReadBits r 0 = some (0, r) := by
  unfold brReadBits brReadBitsCore
  simp

theorem brReadBitsCore_some_iff (r : BRState) (count : Nat) :
    (brReadBitsCore r count).isSome ↔ count ≤ brLen r := by
  unfold brReadBitsCore
  by_cases hc : count = 0
  · simp [hc, brLen]
  · simp only [hc, if_false]
    cases hres : brFill r.buf r.bits r.rest count with
    | none =>
        have hiff : ¬ count ≤ brLen r := by
          have h1 := brFill_isSome_iff r.buf r.bits count r.rest
          rw [hres] at h1
          simpa [brLen] using h1
        simp [hres, hiff]
    | some t =>
        have hiff : count ≤ brLen r := by
          have h1 := (brFill_isSome_iff r.buf r.bits count r.rest).mp (by rw [hres]; rfl)
          simpa [brLen] using h1
        simp [hres, hiff]

theorem brReadBitsCore_spec (r : BRState) (count : Nat) (hcanon : brCanon r)
    (hle : count ≤ brLen r) :
    ∃ res r', brReadBitsCore r count = some (res, r') ∧
      res = brVal r &&& ((1 <<< count) - 1) ∧
      brCanon r' ∧
      brVal r' = brVal r >>> count ∧
      brLen r' = brLen r - count := by
  by_cases hc : count = 0
  · subst hc
    refine ⟨0, r, ?_, ?_, hcanon, ?_, ?_⟩
    · simp [brReadBitsCore]
    · simp [mask_eq_two_pow]
    · simp
    · simp [brLen]
  · have hsome : (brFill r.buf r.bits r.rest count).isSome := by
      have := (brFill_isSome_iff r.buf r.bits count r.rest).mpr (by
        unfold brLen at hle
        exact hle)
      exact this
    cases hres : brFill r.buf r.bits r.rest count with
    | none => simp [hres] at hsome
    | some t =>
        rcases t with ⟨v, bits, rest⟩
        have hspec := brFill_spec r.buf r.bits count r.rest hcanon
        rw [hres] at hspec
        rcases hspec with ⟨hvlt, hneed, hval, hlen⟩
        refine ⟨v &&& ((1 <<< count) - 1),
          { rest := rest, buf := v >>> count, bits := bits - count }, ?_, ?_, ?_, ?_, ?_⟩
        · simp only [brReadBitsCore, hc, if_false, hres]
        · have hmask : (1 <<< count) - 1 = 2 ^ count - 1 := mask_eq_two_pow count
          rw [hmask, Nat.and_two_pow_sub_one_eq_mod, Nat.and_two_pow_sub_one_eq_mod]
          unfold brVal
          rw [← hval]
          have hpowadd : 2 ^ bits = 2 ^ (bits - count) * 2 ^ count := by
            rw [← Nat.pow_add]; congr 1; omega
          rw [hpowadd, ← Nat.mul_assoc, Nat.add_mul_mod_self_right]
        · unfold brCanon
          simp only
          have hshift : v >>> count = v / 2 ^ count := Nat.shiftRight_eq_div_pow v count
          rw [hshift]
          exact div_two_pow_lt v bits count hvlt hneed
        · unfold brVal
          simp only
          have hshift : v >>> count = v / 2 ^ count := Nat.shiftRight_eq_div_pow v count
          rw [hshift]
          have hpowadd : 2 ^ bits = 2 ^ (bits - count) * 2 ^ count := by
            rw [← Nat.pow_add]; congr 1; omega
          have hdiv : (v + bytesToNatLE rest * 2 ^ bits) / 2 ^ count =
              v / 2 ^ count + bytesToNatLE rest * 2 ^ (bits - count) := by
            have hrew : v + bytesToNatLE rest * 2 ^ bits =
                v + (bytesToNatLE rest * 2 ^ (bits - count)) * 2 ^ count := by
              rw [hpowadd, Nat.mul_assoc]
            rw [hrew, Nat.add_mul_div_right _ _ (Nat.two_pow_pos count)]
          rw [Nat.shiftRight_eq_div_pow, ← hval]
          exact hdiv.symm
        · unfold brLen
          simp only
          unfold brLen at hle
          omega

theorem brReadBitsCore_none_of_eof (r : BRState) (count : Nat) (h : ¬ count ≤ brLen r) :
    brReadBitsCore r count = none := by
  cases hres : brReadBitsCore r count with
  | none => rfl
  | some t =>
      have hs : (brReadBitsCore r count).isSome := by rw [hres]; rfl
      exact absurd ((brReadBitsCore_some_iff r count).mp hs) h

theorem brReadBitsCore_total (r : BRState) (count : Nat) (hcanon : brCanon r)
    (hle : count ≤ brLen r) :
    brReadBitsCore r count ≠ none := by
  have hs := (brReadBitsCore_some_iff r count).mpr hle
  intro hn
  rw [hn] at hs
  simp at hs

/-! ### Bit-packing round-trips and concrete cross-byte example -/

theorem bwWriteBitsCore_aligned_8 (bs : List Nat) (b : Nat) :
    bwWriteBitsCore ⟨bs, 0, 0⟩ b 8 = ⟨bs ++ [b &&& 255], 0, 0⟩ := by
  have hb : b &&& 255 < 256 := by
    rw [and255_eq_mod]
    exact Nat.mod_lt _ (by decide)
  have hshr : (b &&& 255) >>> 8 = 0 := by
    rw [Nat.shiftRight_eq_div_pow]
    exact Nat.div_eq_of_lt (by simpa using hb)
  unfold bwWriteBitsCore
  rw [show (1 <<< 8) - 1 = 255 by decide]
  simp only [Nat.shiftLeft_zero, Nat.zero_or, Nat.add_zero,
    show (8 : Nat) / 8 = 1 from rfl, show (8 : Nat) % 8 = 0 from rfl,
    show 8 * 1 = 8 from rfl, show 0 + 8 - 8 = 0 from rfl]
  unfold flushBytesFuel
  simp only [show (8 : Nat) ≤ 8 by decide, if_pos, show 8 - 8 = 0 from rfl,
    Nat.zero_add, and255_idem]
  rw [hshr]
  simp [flushBytesFuel]

def bwWriteBytes (w : BWState) : List Nat → BWState
  | [] => w
  | b :: bs => bwWriteBytes (bwWriteBitsCore w b 8) bs

theorem bwWriteBytes_aligned (data bs : List Nat) :
    bwWriteBytes ⟨data, 0, 0⟩ bs = ⟨data ++ bs.map (fun b => b &&& 255), 0, 0⟩ := by
  induction bs generalizing data with
  | nil => simp [bwWriteBytes]
  | cons b bs ih =>
      simp only [bwWriteBytes]
      rw [bwWriteBitsCore_aligned_8]
      rw [ih (data ++ [b &&& 255])]
      simp [List.map_cons, List.append_assoc]

theorem brReadBitsCore_aligned_8 (b : Nat) (rest : List Nat) :
    brReadBitsCore ⟨b :: rest, 0, 0⟩ 8 = some (b &&& 255, ⟨rest, 0, 0⟩) := by
  unfold brReadBitsCore
  have h8 : ¬ ((8 : Nat) = 0) := by decide
  simp only [h8, if_false]
  have hfill : brFill 0 0 (b :: rest) 8 = some (b &&& 255, 8, rest) := by
    simp only [brFill]
    rw [if_neg (by decide : ¬ ((8 : Nat) ≤ 0))]
    have hstep : (0 ||| ((b &&& 255) <<< 0) : Nat) = b &&& 255 := by simp
    rw [hstep]
    change brFill (b &&& 255) 8 rest 8 = some (b &&& 255, 8, rest)
    rw [brFill.eq_def]
    simp
  rw [hfill]
  have hb : b &&& 255 < 256 := by
    rw [and255_eq_mod]
    exact Nat.mod_lt _ (by decide)
  have hshr : (b &&& 255) >>> 8 = 0 := by
    rw [Nat.shiftRight_eq_div_pow]
    exact Nat.div_eq_of_lt (by simpa using hb)
  simp only [mask_eq_two_pow, show (2 ^ 8 - 1 : Nat) = 255 by decide,
    and255_idem, hshr]

def brReadBytes (r : BRState) : List Nat → Option (List Nat × BRState)
  | [] => some ([], r)
  | n :: ns =>
      match brReadBitsCore r 8 with
      | none => none
      | some (v, r') =>
          match brReadBytes r' ns with
          | none => none
          | some (vs, r'') => some (v :: vs, r'')

theorem brReadBytes_roundtrip (bs : List Nat) :
    brReadBytes ⟨bs, 0, 0⟩ (List.replicate bs.length 8) =
      some (bs.map (fun b => b &&& 255), ⟨[], 0, 0⟩) := by
  induction bs with
  | nil => simp [brReadBytes]
  | cons b rest ih =>
      have hrep : List.replicate (rest.length + 1) 8 = 8 :: List.replicate rest.length 8 := by
        rw [List.replicate_succ]
      simp only [List.length_cons, hrep, brReadBytes]
      rw [brReadBitsCore_aligned_8]
      simp only [Option.bind_some]
      rw [ih]
      simp

theorem brReadBytes_roundtrip_masked (bs : List Nat) :
    brReadBytes ⟨bs.map (fun b => b &&& 255), 0, 0⟩
      (List.replicate bs.length 8) =
      some (bs.map (fun b => b &&& 255), ⟨[], 0, 0⟩) := by
  induction bs with
  | nil => simp [brReadBytes]
  | cons b rest ih =>
      have hrep : List.replicate (rest.length + 1) 8 = 8 :: List.replicate rest.length 8 := by
        rw [List.replicate_succ]
      have hm : (b :: rest).map (fun b => b &&& 255) =
          (b &&& 255) :: rest.map (fun b => b &&& 255) := rfl
      simp only [List.length_cons, hrep, brReadBytes, hm]
      rw [brReadBitsCore_aligned_8]
      simp only [Option.bind_some]
      rw [ih]
      simp [and255_idem]

theorem bwWriteBytes_brReadBytes_roundtrip (bs : List Nat) :
    brReadBytes ⟨(bwWriteBytes ⟨[], 0, 0⟩ bs).data, 0, 0⟩
      (List.replicate bs.length 8) =
      some (bs.map (fun b => b &&& 255), ⟨[], 0, 0⟩) := by
  have hout : (bwWriteBytes ⟨[], 0, 0⟩ bs).data = bs.map (fun b => b &&& 255) := by
    rw [bwWriteBytes_aligned]
    simp
  rw [hout]
  exact brReadBytes_roundtrip_masked bs

theorem bwWriteBits_cross_byte_example :
    (bwAlign (bwWriteBitsCore (bwWriteBitsCore bwEmpty 5 3) 85 7)).data = [173, 2] := by
  decide

theorem brReadBits_cross_byte_example_first :
    brReadBitsCore ⟨[173, 2], 0, 0⟩ 3 = some (5, ⟨[2], 21, 5⟩) := by
  decide

theorem brReadBits_cross_byte_example_second :
    brReadBitsCore ⟨[2], 21, 5⟩ 7 = some (85, ⟨[], 0, 6⟩) := by
  decide

theorem brReadBits_eof_example :
    brReadBitsCore ⟨[], 0, 0⟩ 1 = none := by
  decide

theorem bwWriteBits_example_zero_count (w : BWState) :
    bwWriteBits w 1234 0 = some w := by
  apply bwWriteBits_nonpos; omega

/-! ### Bit reversal (`compression_reverse_bits`) -/

def reverseBitsAux : Nat → Nat → Nat → Nat
  | source, result, 0 => result
  | source, result, n + 1 =>
      reverseBitsAux (source >>> 1) ((result <<< 1) ||| (source &&& 1)) n

def reverseBits (value count : Nat) : Nat :=
  reverseBitsAux (value &&& ((1 <<< count) - 1)) 0 count

theorem and1_lt_two (x : Nat) : x &&& 1 < 2 := by
  have h : x &&& 1 < 2 ^ 1 := by
    apply Nat.and_lt_two_pow
    decide
  simpa using h

theorem reverseBitsAux_bound (source result n k : Nat) (h : result < 2 ^ k) :
    reverseBitsAux source result n < 2 ^ (k + n) := by
  induction n generalizing source result k with
  | zero => simpa [reverseBitsAux] using h
  | succ n ih =>
      simp only [reverseBitsAux]
      have hshift : result <<< 1 < 2 ^ (k + 1) := by
        rw [Nat.shiftLeft_eq]
        have hp : 2 ^ (k + 1) = 2 ^ k * 2 := by rw [Nat.pow_succ]
        rw [hp]
        exact Nat.mul_lt_mul_of_pos_right h (by decide)
      have hbit : source &&& 1 < 2 ^ (k + 1) := by
        have h1 := and1_lt_two source
        have hle : 2 ^ 1 ≤ 2 ^ (k + 1) := by
          apply Nat.pow_le_pow_right (by decide)
          omega
        exact Nat.lt_of_lt_of_le h1 hle
      have hor : (result <<< 1) ||| (source &&& 1) < 2 ^ (k + 1) :=
        Nat.or_lt_two_pow hshift hbit
      have hrec := ih (source >>> 1) ((result <<< 1) ||| (source &&& 1)) (k + 1) hor
      have hexp : k + 1 + n = k + (n + 1) := by omega
      rwa [hexp] at hrec

theorem reverseBits_lt (value count : Nat) : reverseBits value count < 2 ^ count := by
  unfold reverseBits
  have h := reverseBitsAux_bound (value &&& ((1 <<< count) - 1)) 0 count 0 (by decide)
  simpa using h

theorem reverseBits_zero (value : Nat) : reverseBits value 0 = 0 := by
  simp [reverseBits, reverseBitsAux]

theorem reverseBitsAux_zero_zero (n : Nat) : reverseBitsAux 0 0 n = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp [reverseBitsAux, ih]

theorem reverseBits_zero_value (count : Nat) : reverseBits 0 count = 0 := by
  unfold reverseBits
  rw [Nat.zero_and]
  exact reverseBitsAux_zero_zero count

theorem and1_idem (x : Nat) : (x &&& 1) &&& 1 = x &&& 1 := by
  rw [Nat.and_assoc]
  have h : ((1 : Nat) &&& 1) = 1 := by decide
  rw [h]

theorem reverseBits_one (value : Nat) : reverseBits value 1 = value &&& 1 := by
  unfold reverseBits
  have hm : (1 <<< 1) - 1 = 1 := by decide
  rw [hm]
  simp only [reverseBitsAux, Nat.zero_shiftLeft, Nat.zero_or, and1_idem]

theorem reverseBits_4_example : reverseBits 11 4 = 13 := by decide
theorem reverseBits_8_example : reverseBits 1 8 = 128 := by decide
theorem reverseBits_0_example : reverseBits 0 5 = 0 := by decide
theorem reverseBits_5_example : reverseBits 21 5 = 21 := by decide

theorem reverseBits_involutive_8 :
    (List.range 256).all (fun v => decide (reverseBits (reverseBits v 8) 8 = v)) = true := by
  decide

/-! ### DEFLATE length/distance tables and fixed Huffman codes -/

def lengthBases : List Nat :=
  [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
   35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]

def lengthExtras : List Nat :=
  [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
   3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]

def distanceBases : List Nat :=
  [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
   257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]

def distanceExtras : List Nat :=
  [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
   7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

theorem lengthBases_length : lengthBases.length = 29 := by decide
theorem lengthExtras_length : lengthExtras.length = 29 := by decide
theorem distanceBases_length : distanceBases.length = 30 := by decide
theorem distanceExtras_length : distanceExtras.length = 30 := by decide

theorem lengthBases_head : lengthBases.getD 0 0 = 3 := by decide
theorem lengthBases_last : lengthBases.getD 28 0 = 258 := by decide
theorem distanceBases_head : distanceBases.getD 0 0 = 1 := by decide
theorem distanceBases_last : distanceBases.getD 29 0 = 24577 := by decide
theorem lengthExtras_last : lengthExtras.getD 28 0 = 0 := by decide
theorem distanceExtras_last : distanceExtras.getD 29 0 = 13 := by decide

theorem lengthBases_le_258 (x : Nat) (hx : x ∈ lengthBases) : x ≤ 258 := by
  have hall : lengthBases.all (fun y => decide (y ≤ 258)) = true := by decide
  have h := (List.all_eq_true.mp hall) x hx
  simpa using h

theorem distanceBases_le (x : Nat) (hx : x ∈ distanceBases) : x ≤ 24577 := by
  have hall : distanceBases.all (fun y => decide (y ≤ 24577)) = true := by decide
  have h := (List.all_eq_true.mp hall) x hx
  simpa using h

theorem lengthExtras_le (x : Nat) (hx : x ∈ lengthExtras) : x ≤ 5 := by
  have hall : lengthExtras.all (fun y => decide (y ≤ 5)) = true := by decide
  have h := (List.all_eq_true.mp hall) x hx
  simpa using h

theorem distanceExtras_le (x : Nat) (hx : x ∈ distanceExtras) : x ≤ 13 := by
  have hall : distanceExtras.all (fun y => decide (y ≤ 13)) = true := by decide
  have h := (List.all_eq_true.mp hall) x hx
  simpa using h

/-- Index selection loop in `compression_write_length` / `compression_write_distance`. -/
def pickTableIndex (bases : List Nat) (value : Nat) : Nat :=
  let rec go : Nat → Nat → Nat
    | 0, i => i
    | f + 1, i =>
        if i + 1 < bases.length ∧ value ≥ bases.getD (i + 1) 0
        then go f (i + 1)
        else i
  go bases.length 0

/-- Finite exhaustive check of the length table selection on 3..258. -/
theorem lengthIndex_range_check :
    (List.range 256).all (fun k =>
      let len := k + 3
      let i := pickTableIndex lengthBases len
      decide (i < 29 ∧ lengthBases.getD i 0 ≤ len ∧
        (i = 28 ∨ len < lengthBases.getD (i + 1) 0) ∧
        len - lengthBases.getD i 0 < 2 ^ lengthExtras.getD i 0)) = true := by
  decide

/-- Every DEFLATE length 3..258 selects a table index whose base, next bound
    and extra-bit count agree with the RFC 1951 tables. -/
theorem lengthIndex_spec (len : Nat) (h3 : 3 ≤ len) (h258 : len ≤ 258) :
    let i := pickTableIndex lengthBases len
    i < 29 ∧ lengthBases.getD i 0 ≤ len ∧
      (i = 28 ∨ len < lengthBases.getD (i + 1) 0) ∧
      len - lengthBases.getD i 0 < 2 ^ lengthExtras.getD i 0 := by
  have hmem : len - 3 ∈ List.range 256 := by
    rw [List.mem_range]
    omega
  have hall := (List.all_eq_true.mp lengthIndex_range_check) (len - 3) hmem
  have heq : len - 3 + 3 = len := by omega
  exact of_decide_eq_true (by simpa [heq] using hall)

theorem lengthIndex_3 : pickTableIndex lengthBases 3 = 0 := by decide
theorem lengthIndex_258 : pickTableIndex lengthBases 258 = 28 := by decide
theorem lengthIndex_227 : pickTableIndex lengthBases 227 = 27 := by decide
theorem distanceIndex_1 : pickTableIndex distanceBases 1 = 0 := by decide
theorem distanceIndex_32768 : pickTableIndex distanceBases 32768 = 29 := by decide


/-! ### Fixed Huffman tables and code assignment (`compression.x:231-294`) -/

/-- Literal/length code length at `symbol`, matching
    `compression_fixed_literal_lengths` (`compression.x:231-247`). -/
def fixedLiteralLength (symbol : Nat) : Nat :=
  if symbol ≤ 143 then 8
  else if symbol ≤ 255 then 9
  else if symbol ≤ 279 then 7
  else 8

/-- The 288 lengths built by `compression_fixed_literal_lengths`. -/
def fixedLiteralLengths : List Nat :=
  List.replicate 144 8 ++ List.replicate 112 9 ++
    List.replicate 24 7 ++ List.replicate 8 8

/-- The 32 distance code lengths (all 5) built by
    `compression_fixed_distance_lengths`. -/
def fixedDistanceLengths : List Nat := List.replicate 32 5

theorem fixedLiteralLengths_length : fixedLiteralLengths.length = 288 := by decide
theorem fixedDistanceLengths_length : fixedDistanceLengths.length = 32 := by decide

theorem fixedLiteralLengths_getD_zero : fixedLiteralLengths.getD 0 0 = 8 := by decide
theorem fixedLiteralLengths_getD_143 : fixedLiteralLengths.getD 143 0 = 8 := by decide
theorem fixedLiteralLengths_getD_144 : fixedLiteralLengths.getD 144 0 = 9 := by decide
theorem fixedLiteralLengths_getD_255 : fixedLiteralLengths.getD 255 0 = 9 := by decide
theorem fixedLiteralLengths_getD_256 : fixedLiteralLengths.getD 256 0 = 7 := by decide
theorem fixedLiteralLengths_getD_279 : fixedLiteralLengths.getD 279 0 = 7 := by decide
theorem fixedLiteralLengths_getD_280 : fixedLiteralLengths.getD 280 0 = 8 := by decide
theorem fixedLiteralLengths_getD_287 : fixedLiteralLengths.getD 287 0 = 8 := by decide
theorem fixedDistanceLengths_getD_zero : fixedDistanceLengths.getD 0 0 = 5 := by decide
theorem fixedDistanceLengths_getD_31 : fixedDistanceLengths.getD 31 0 = 5 := by decide

/-- Every fixed literal-length entry is one of the RFC 1951 lengths 7, 8, 9. -/
theorem fixedLiteralLengths_mem (x : Nat) (hx : x ∈ fixedLiteralLengths) :
    x = 7 ∨ x = 8 ∨ x = 9 := by
  have hall : fixedLiteralLengths.all (fun v => decide (v = 7 ∨ v = 8 ∨ v = 9)) = true := by
    decide
  have h := (List.all_eq_true.mp hall) x hx
  exact of_decide_eq_true h

/-- The generated table agrees with `compression_fixed_literal_lengths`'s
    branch condition at every symbol 0..287. -/
theorem fixedLiteralLength_eq_table (s : Nat) (h : s ≤ 287) :
    fixedLiteralLength s = fixedLiteralLengths.getD s 0 := by
  have hmem : s ∈ List.range 288 := by
    rw [List.mem_range]; omega
  have hall : (List.range 288).all
      (fun i => decide (fixedLiteralLength i = fixedLiteralLengths.getD i 0)) = true := by
    decide
  exact of_decide_eq_true (by simpa using (List.all_eq_true.mp hall s hmem))

/-- Code value and bit length selected by
    `compression_fixed_write_symbol` (`compression.x:277-293`). -/
def fixedSymbolInfo (symbol : Nat) : Nat × Nat :=
  if symbol ≤ 143 then (48 + symbol, 8)
  else if symbol ≤ 255 then (400 + (symbol - 144), 9)
  else if symbol ≤ 279 then (symbol - 256, 7)
  else (192 + (symbol - 280), 8)

def fixedSymbolCode (symbol : Nat) : Nat := (fixedSymbolInfo symbol).1
def fixedSymbolLength (symbol : Nat) : Nat := (fixedSymbolInfo symbol).2

theorem fixedSymbolLength_eq_literalLength (s : Nat) :
    fixedSymbolLength s = fixedLiteralLength s := by
  unfold fixedSymbolLength fixedSymbolInfo fixedLiteralLength
  by_cases h1 : s ≤ 143
  · simp [h1]
  · by_cases h2 : s ≤ 255
    · simp [h1, h2]
    · by_cases h3 : s ≤ 279
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem fixedSymbolLength_bounds (s : Nat) (h : s ≤ 287) :
    7 ≤ fixedSymbolLength s ∧ fixedSymbolLength s ≤ 9 := by
  unfold fixedSymbolLength fixedSymbolInfo
  by_cases h1 : s ≤ 143
  · simp [h1]
  · by_cases h2 : s ≤ 255
    · simp [h1, h2]
    · by_cases h3 : s ≤ 279
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

/-- Every fixed Huffman code fits its declared bit length. -/
theorem fixedSymbolCode_lt (s : Nat) (h : s ≤ 287) :
    fixedSymbolCode s < 2 ^ fixedSymbolLength s := by
  unfold fixedSymbolCode fixedSymbolLength fixedSymbolInfo
  have e8 : (2 : Nat) ^ 8 = 256 := by decide
  have e9 : (2 : Nat) ^ 9 = 512 := by decide
  have e7 : (2 : Nat) ^ 7 = 128 := by decide
  by_cases h1 : s ≤ 143
  · simp [h1, e8]; omega
  · by_cases h2 : s ≤ 255
    · simp [h1, h2, e9]; omega
    · by_cases h3 : s ≤ 279
      · simp [h1, h2, h3, e7]; omega
      · simp [h1, h2, h3, e8]; omega

theorem fixedSymbolCode_literal_example :
    fixedSymbolCode 65 = 113 ∧ fixedSymbolLength 65 = 8 := by decide
theorem fixedSymbolCode_length_example :
    fixedSymbolCode 257 = 1 ∧ fixedSymbolLength 257 = 7 := by decide
theorem fixedSymbolCode_eob_example :
    fixedSymbolCode 256 = 0 ∧ fixedSymbolLength 256 = 7 := by decide
theorem fixedSymbolCode_end_example :
    fixedSymbolCode 287 = 199 ∧ fixedSymbolLength 287 = 8 := by decide

/-- A fixed-symbol write emits the bit-reversed canonical code of its length. -/
def fixedWriteSymbolModel (w : BWState) (symbol : Nat) : BWState :=
  let info := fixedSymbolInfo symbol
  bwWriteBitsCore w (reverseBits info.1 info.2) info.2

/-- The reversal keeps the code within the symbol's bit width, so writing a
    fixed symbol never uses more than the declared number of bits. -/
theorem fixedWriteSymbol_bitlen (symbol : Nat) (h : symbol ≤ 287) :
    reverseBits (fixedSymbolCode symbol) (fixedSymbolLength symbol) <
      2 ^ fixedSymbolLength symbol :=
  reverseBits_lt _ _

/-! ### Huffman length validation and Kraft check (`compression.x:135-202`) -/

/-- First validation loop: all lengths must be at most `maxAllowed`. -/
def huffmanLengthsValid (lengths : List Nat) (maxAllowed : Nat) : Bool :=
  lengths.all (fun l => decide (l ≤ maxAllowed))

def maxLengthList : List Nat → Nat
  | [] => 0
  | x :: xs => Nat.max x (maxLengthList xs)

/-- Counts of each code length `0..maxBits`. -/
def huffmanCounts (lengths : List Nat) (maxBits : Nat) : List Nat :=
  (List.range (maxBits + 1)).map
    (fun i => lengths.countP (fun l => decide (l = i)))

/-- The `left = (left << 1) - counts[length]` loop, returning `none` at the
    first over-subscribed length. -/
def kraftLoopFuel (counts : List Nat) : Nat → Nat → Int → Option Int
  | 0, _, left => some left
  | fuel + 1, i, left =>
      let left' : Int := 2 * left - Int.ofNat (counts.getD i 0)
      if left' < 0 then none
      else kraftLoopFuel counts fuel (i + 1) left'

def kraftResult (lengths : List Nat) (maxBits : Nat) : Option Int :=
  kraftLoopFuel (huffmanCounts lengths maxBits) maxBits 1 1

def huffmanKraftOK (lengths : List Nat) : Bool :=
  (kraftResult lengths (maxLengthList lengths)).isSome

/-- Combined validity predicate corresponding to `compression_build_huffman`
    failing (returning an error) before building symbols. -/
def huffmanBuildOK (lengths : List Nat) (maxAllowed : Nat) : Bool :=
  huffmanLengthsValid lengths maxAllowed && huffmanKraftOK lengths

theorem huffman_empty_ok : huffmanBuildOK [] 15 = true := by decide
theorem huffman_zero_lengths_ok : huffmanBuildOK [0, 0, 0, 0] 15 = true := by decide
theorem huffman_two_ones_ok : huffmanBuildOK [1, 1] 15 = true := by decide
theorem huffman_three_ones_reject : huffmanBuildOK [1, 1, 1] 15 = false := by decide
theorem huffman_complete_2_ok : huffmanBuildOK [2, 2, 2, 2] 15 = true := by decide
theorem huffman_incomplete_ok : huffmanBuildOK [2] 15 = true := by decide
theorem huffman_length_too_large : huffmanBuildOK [16] 15 = false := by decide
theorem huffman_mixed_reject : huffmanBuildOK [1, 1, 1, 0] 15 = false := by decide

theorem huffmanBuildOK_empty_true : huffmanBuildOK [] 15 = true :=
  huffman_empty_ok

/-- The Kraft loop returns the initial `left = 1` when there are no lengths. -/
theorem kraftResult_empty : kraftResult [] 0 = some 1 := by decide

/-- Exact Kraft residual for a complete code. -/
theorem kraftResult_complete_2 :
    kraftResult [2, 2, 2, 2] 2 = some 0 := by decide

/-- Exact Kraft residual for an incomplete code. -/
theorem kraftResult_incomplete_2 :
    kraftResult [2] 2 = some 3 := by decide

/-- Any length above `maxAllowed` makes validation fail. -/
theorem huffmanLengthsValid_reject (lengths : List Nat) (maxAllowed l : Nat)
    (hl : l ∈ lengths) (hgt : maxAllowed < l) :
    huffmanLengthsValid lengths maxAllowed = false := by
  unfold huffmanLengthsValid
  rw [List.all_eq_false]
  refine ⟨l, hl, ?_⟩
  simp only [decide_eq_true_eq, Bool.not_eq_true']
  -- `decide (l ≤ maxAllowed) = false`
  have : ¬ (l ≤ maxAllowed) := by omega
  simpa [decide_eq_false_iff_not] using this

theorem huffmanBuildOK_reject_length (lengths : List Nat) (maxAllowed l : Nat)
    (hl : l ∈ lengths) (hgt : maxAllowed < l) :
    huffmanBuildOK lengths maxAllowed = false := by
  unfold huffmanBuildOK
  rw [huffmanLengthsValid_reject lengths maxAllowed l hl hgt]
  simp

/-- Over-subscription is detected: with three or more 1-bit codes the loop
    cannot remain non-negative past length 1. -/
theorem kraftResult_three_ones :
    kraftResult [1, 1, 1] 1 = none := by decide

/-! ### Stored-block format (`compression.x:393-417`, `631-668`) -/

/-- `nchunk = chunk ^ 65535` in `compression_deflate_stored`. -/
def storedNlen (len : Nat) : Nat := len ^^^ 65535

theorem storedNlen_involutive (len : Nat) : storedNlen (storedNlen len) = len := by
  unfold storedNlen
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem storedNlen_lt (len : Nat) (h : len < 65536) : storedNlen len < 65536 := by
  unfold storedNlen
  have hlen : len < 2 ^ 16 := by
    have : (2 : Nat) ^ 16 = 65536 := by decide
    omega
  have hall : (65535 : Nat) < 2 ^ 16 := by decide
  exact Nat.xor_lt_two_pow hlen hall

theorem storedNlen_ne_self (len : Nat) : storedNlen len ≠ len := by
  intro h
  have hx : storedNlen len ^^^ len = 65535 := by
    unfold storedNlen
    rw [Nat.xor_comm len 65535, Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
  rw [h, Nat.xor_self] at hx
  exact absurd hx (by decide)

/-- The four-byte LEN/NLEN trailer written after the 3-bit stored header. -/
def storedHeaderBytes (len : Nat) : List Nat :=
  [len &&& 255, (len >>> 8) &&& 255,
   storedNlen len &&& 255, (storedNlen len >>> 8) &&& 255]

def readU16LE (bs : List Nat) (off : Nat) : Nat :=
  getByte bs off ||| (getByte bs (off + 1) <<< 8)

/-- Decompose a 16-bit number into its two masked bytes. -/
theorem byte_decomp16 (x : Nat) (h : x < 65536) :
    (x &&& 255) ||| (((x >>> 8) &&& 255) <<< 8) = x := by
  have h128 : (2 : Nat) ^ 8 = 256 := by decide
  have hb : (x >>> 8) &&& 255 = x / 256 := by
    rw [Nat.shiftRight_eq_div_pow, h128, and255_eq_mod]
    have hdiv : x / 256 < 256 := by
      rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 256)]
      have : 256 * 256 = 65536 := by decide
      omega
    exact Nat.mod_eq_of_lt hdiv
  have ha : x &&& 255 = x % 256 := and255_eq_mod x
  rw [ha, hb]
  have hlow : x % 256 < 256 := Nat.mod_lt _ (by decide)
  have hor : (x % 256) ||| ((x / 256) <<< 8) = ((x / 256) <<< 8) + x % 256 :=
    or_shift_eq_add (x / 256) (x % 256) 8 (by simpa using hlow)
  rw [hor]
  have hshift : (x / 256) <<< 8 = 256 * (x / 256) := by
    rw [Nat.shiftLeft_eq, h128]
    exact Nat.mul_comm (x / 256) 256
  rw [hshift]
  have hdivmod := Nat.mod_add_div x 256
  omega

theorem storedHeaderBytes_length (len : Nat) : (storedHeaderBytes len).length = 4 := by
  simp [storedHeaderBytes]

theorem storedHeader_readLen (len : Nat) (h : len < 65536) :
    readU16LE (storedHeaderBytes len) 0 = len := by
  unfold readU16LE storedHeaderBytes
  have hget0 : getByte [len &&& 255, (len >>> 8) &&& 255,
      storedNlen len &&& 255, (storedNlen len >>> 8) &&& 255] 0 = len &&& 255 := by
    simp [getByte, and255_idem]
  have hget1 : getByte [len &&& 255, (len >>> 8) &&& 255,
      storedNlen len &&& 255, (storedNlen len >>> 8) &&& 255] 1 =
        (len >>> 8) &&& 255 := by
    simp [getByte, and255_idem]
  rw [hget0, hget1]
  exact byte_decomp16 len h

theorem storedHeader_readNlen (len : Nat) (h : len < 65536) :
    readU16LE (storedHeaderBytes len) 2 = storedNlen len := by
  unfold readU16LE storedHeaderBytes
  have hget2 : getByte [len &&& 255, (len >>> 8) &&& 255,
      storedNlen len &&& 255, (storedNlen len >>> 8) &&& 255] 2 =
        storedNlen len &&& 255 := by
    simp [getByte, and255_idem]
  have hget3 : getByte [len &&& 255, (len >>> 8) &&& 255,
      storedNlen len &&& 255, (storedNlen len >>> 8) &&& 255] 3 =
        (storedNlen len >>> 8) &&& 255 := by
    simp [getByte, and255_idem]
  rw [hget2, hget3]
  exact byte_decomp16 (storedNlen len) (storedNlen_lt len h)

/-- The stored-block length check `(len ^ 65535) == nlen`. -/
def storedCheck (len nlen : Nat) : Bool := decide ((len ^^^ 65535) = nlen)

theorem storedCheck_accept (len : Nat) (h : len < 65536) :
    storedCheck len (readU16LE (storedHeaderBytes len) 2) = true := by
  rw [storedHeader_readNlen len h]
  unfold storedCheck
  rw [decide_eq_true_eq]
  rfl

/-- If the check accepts, the stored NLEN is forced to be the XOR complement. -/
theorem storedCheck_sound (len nlen : Nat) (h : storedCheck len nlen = true) :
    nlen = storedNlen len := by
  unfold storedCheck at h
  exact (of_decide_eq_true h).symm

/-- Byte header for one deflate stored block: 3 bits (BFINAL, BTYPE=00)
    aligned to a byte, followed by LEN and NLEN. -/
def storedBlockHeaderBytes (isFinal : Bool) (len : Nat) : List Nat :=
  [(if isFinal then 1 else 0)] ++ storedHeaderBytes len

theorem storedBlockHeaderBytes_length (isFinal : Bool) (len : Nat) :
    (storedBlockHeaderBytes isFinal len).length = 5 := by
  simp [storedBlockHeaderBytes, storedHeaderBytes]

theorem storedEmptyBlock_example :
    storedBlockHeaderBytes true 0 = [1, 0, 0, 255, 255] := by decide

theorem storedNonFinalHeader_example :
    storedBlockHeaderBytes false 3 = [0, 3, 0, 252, 255] := by decide


/-! ### 32-bit little/big-endian helpers (`compression.x:740-768`) -/

theorem and255_lt (x : Nat) : x &&& 255 < 256 := by
  rw [and255_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem getByte_lt (bs : List Nat) (i : Nat) : getByte bs i < 256 :=
  and255_lt (bs.getD i 0)

theorem getByte_append_at (xs ys : List Nat) (i : Nat) :
    getByte (xs ++ ys) (xs.length + i) = getByte ys i := by
  unfold getByte
  rw [listGetD_append]
  have h : ¬ (xs.length + i < xs.length) := by omega
  have hidx : xs.length + i - xs.length = i := by omega
  simp [h, hidx]

/-- Byte list appended by `compression_append_u32_le`. -/
def u32LEBytes (v : Nat) : List Nat :=
  [v &&& 255, (v >>> 8) &&& 255, (v >>> 16) &&& 255, (v >>> 24) &&& 255]

/-- Byte list appended by `compression_append_u32_be`. -/
def u32BEBytes (v : Nat) : List Nat :=
  [(v >>> 24) &&& 255, (v >>> 16) &&& 255, (v >>> 8) &&& 255, v &&& 255]

def appendU32LE (out : List Nat) (v : Nat) : List Nat := out ++ u32LEBytes v
def appendU32BE (out : List Nat) (v : Nat) : List Nat := out ++ u32BEBytes v

def readU32LEAt (bs : List Nat) (off : Nat) : Nat :=
  ((getByte bs off ||| (getByte bs (off + 1) <<< 8)) |||
      (getByte bs (off + 2) <<< 16)) ||| (getByte bs (off + 3) <<< 24)

def readU32BEAt (bs : List Nat) (off : Nat) : Nat :=
  (((getByte bs off <<< 24) ||| (getByte bs (off + 1) <<< 16)) |||
      (getByte bs (off + 2) <<< 8)) ||| getByte bs (off + 3)

theorem u32LEBytes_length (v : Nat) : (u32LEBytes v).length = 4 := by simp [u32LEBytes]
theorem u32BEBytes_length (v : Nat) : (u32BEBytes v).length = 4 := by simp [u32BEBytes]
theorem appendU32LE_length (out : List Nat) (v : Nat) :
    (appendU32LE out v).length = out.length + 4 := by
  simp [appendU32LE, u32LEBytes]
theorem appendU32BE_length (out : List Nat) (v : Nat) :
    (appendU32BE out v).length = out.length + 4 := by
  simp [appendU32BE, u32BEBytes]

/-- OR-combination of four little-endian bytes equals their base-256 sum. -/
theorem or4_bytes_eq_sum (a b c d : Nat)
    (ha : a < 256) (hb : b < 256) (hc : c < 256) (hd : d < 256) :
    ((a ||| (b <<< 8)) ||| (c <<< 16)) ||| (d <<< 24) =
      a + 256 * b + 65536 * c + 16777216 * d := by
  have h8 : (2 : Nat) ^ 8 = 256 := by decide
  have h16 : (2 : Nat) ^ 16 = 65536 := by decide
  have h24 : (2 : Nat) ^ 24 = 16777216 := by decide
  have h1 : a ||| (b <<< 8) = a + 256 * b := by
    rw [or_shift_eq_add b a 8 (by simpa using ha), Nat.shiftLeft_eq, h8]
    omega
  have hb1 : a + 256 * b < 2 ^ 16 := by
    have : a + 256 * b < 65536 := by omega
    omega
  have h2 : (a ||| (b <<< 8)) ||| (c <<< 16) =
      a + 256 * b + 65536 * c := by
    rw [h1, or_shift_eq_add c (a + 256 * b) 16 hb1, Nat.shiftLeft_eq, h16]
    omega
  have hb2 : a + 256 * b + 65536 * c < 2 ^ 24 := by
    have : a + 256 * b + 65536 * c < 16777216 := by omega
    omega
  rw [h2, or_shift_eq_add d (a + 256 * b + 65536 * c) 24 hb2,
    Nat.shiftLeft_eq, h24]
  omega

theorem or4_comm_rev (p q r s : Nat) :
    ((p ||| q) ||| r) ||| s = ((s ||| r) ||| q) ||| p := by
  ac_rfl

/-- OR-combination of four big-endian bytes equals their base-256 sum. -/
theorem or4_be_bytes_eq_sum (a b c d : Nat)
    (ha : a < 256) (hb : b < 256) (hc : c < 256) (hd : d < 256) :
    (((a <<< 24) ||| (b <<< 16)) ||| (c <<< 8)) ||| d =
      16777216 * a + 65536 * b + 256 * c + d := by
  have h := or4_bytes_eq_sum d c b a hd hc hb ha
  have hrev : (((a <<< 24) ||| (b <<< 16)) ||| (c <<< 8)) ||| d =
      (((d ||| (c <<< 8)) ||| (b <<< 16)) ||| (a <<< 24)) :=
    or4_comm_rev (a <<< 24) (b <<< 16) (c <<< 8) d
  calc
    (((a <<< 24) ||| (b <<< 16)) ||| (c <<< 8)) ||| d
        = (((d ||| (c <<< 8)) ||| (b <<< 16)) ||| (a <<< 24)) := hrev
    _ = d + 256 * c + 65536 * b + 16777216 * a := h
    _ = 16777216 * a + 65536 * b + 256 * c + d := by omega

theorem readU32LEAt_eq_sum (bs : List Nat) (off : Nat) :
    readU32LEAt bs off =
      getByte bs off + 256 * getByte bs (off + 1) +
        65536 * getByte bs (off + 2) + 16777216 * getByte bs (off + 3) := by
  unfold readU32LEAt
  exact or4_bytes_eq_sum _ _ _ _ (getByte_lt _ _) (getByte_lt _ _)
    (getByte_lt _ _) (getByte_lt _ _)

theorem readU32BEAt_eq_sum (bs : List Nat) (off : Nat) :
    readU32BEAt bs off =
      16777216 * getByte bs off + 65536 * getByte bs (off + 1) +
        256 * getByte bs (off + 2) + getByte bs (off + 3) := by
  unfold readU32BEAt
  have h : (((getByte bs off <<< 24) ||| (getByte bs (off + 1) <<< 16)) |||
      (getByte bs (off + 2) <<< 8)) ||| getByte bs (off + 3) =
      (((getByte bs (off + 3) ||| (getByte bs (off + 2) <<< 8)) |||
        (getByte bs (off + 1) <<< 16)) ||| (getByte bs off <<< 24)) :=
    or4_comm_rev (getByte bs off <<< 24) (getByte bs (off + 1) <<< 16)
      (getByte bs (off + 2) <<< 8) (getByte bs (off + 3))
  rw [h]
  have hd := or4_bytes_eq_sum (getByte bs (off + 3)) (getByte bs (off + 2))
    (getByte bs (off + 1)) (getByte bs off)
    (getByte_lt _ _) (getByte_lt _ _) (getByte_lt _ _) (getByte_lt _ _)
  rw [hd]
  omega

/-- Decompose a natural number into `k` little-endian base-256 digits. -/
def natBytesLE (n : Nat) : Nat → List Nat
  | 0 => []
  | k + 1 => (n % 256) :: natBytesLE (n / 256) k

theorem bytesToNatLE_natBytesLE (n k : Nat) :
    bytesToNatLE (natBytesLE n k) = n % 256 ^ k := by
  induction k generalizing n with
  | zero => simp [natBytesLE, bytesToNatLE, Nat.mod_one]
  | succ k ih =>
      simp only [natBytesLE, bytesToNatLE]
      have hm : (n % 256) &&& 255 = n % 256 := by
        rw [and255_eq_mod]
        exact Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
      rw [hm, ih (n / 256)]
      let M := 256 ^ k
      let n' := n / 256
      let s := n' % M
      let q := n' / M
      have hM : 0 < M := Nat.pow_pos (by decide)
      have hn : 256 * n' + n % 256 = n := Nat.div_add_mod n 256
      have hn' : M * q + s = n' := Nat.div_add_mod n' M
      have hs : s < M := Nat.mod_lt _ hM
      have hr : n % 256 < 256 := Nat.mod_lt _ (by decide)
      have hlt : 256 * s + n % 256 < 256 * M := by
        have hle : s + 1 ≤ M := by omega
        have hmul : 256 * (s + 1) ≤ 256 * M := Nat.mul_le_mul_left 256 hle
        rw [Nat.mul_add, Nat.mul_one] at hmul
        omega
      have hdec : n = (256 * M) * q + (256 * s + n % 256) := by
        calc
          n = 256 * n' + n % 256 := hn.symm
          _ = 256 * (M * q + s) + n % 256 := by rw [hn']
          _ = 256 * (M * q) + 256 * s + n % 256 := by rw [Nat.mul_add]
          _ = (256 * M) * q + 256 * s + n % 256 := by rw [Nat.mul_assoc]
          _ = (256 * M) * q + (256 * s + n % 256) := by rw [Nat.add_assoc]
      have hmod : n % (256 * M) = 256 * s + n % 256 := by
        have hcongr : n % (256 * M) =
            ((256 * M) * q + (256 * s + n % 256)) % (256 * M) :=
          congrArg (fun x => x % (256 * M)) hdec
        rw [hcongr, Nat.mul_comm (256 * M) q]
        exact Nat.mul_add_mod_of_lt hlt
      rw [Nat.pow_succ]
      show (n % 256) + 256 * ((n / 256) % M) = n % (M * 256)
      rw [Nat.mul_comm M 256, hmod]
      change (n % 256) + 256 * ((n / 256) % M) =
        256 * ((n / 256) % M) + n % 256
      exact Nat.add_comm _ _

theorem u32LEBytes_eq_natBytesLE (v : Nat) :
    u32LEBytes v = natBytesLE v 4 := by
  unfold u32LEBytes
  simp only [and255_eq_mod, Nat.shiftRight_eq_div_pow]
  have h8 : (2 : Nat) ^ 8 = 256 := by decide
  have h16 : (2 : Nat) ^ 16 = 65536 := by decide
  have h24 : (2 : Nat) ^ 24 = 16777216 := by decide
  rw [h8, h16, h24]
  simp only [natBytesLE, Nat.div_div_eq_div_mul]

theorem bytesToNatLE_u32LEBytes (v : Nat) :
    bytesToNatLE (u32LEBytes v) = v % 4294967296 := by
  rw [u32LEBytes_eq_natBytesLE]
  have h := bytesToNatLE_natBytesLE v 4
  have hp : (256 : Nat) ^ 4 = 4294967296 := by decide
  rwa [hp] at h

theorem bytesToNatLE_four (a b c d : Nat)
    (ha : a < 256) (hb : b < 256) (hc : c < 256) (hd : d < 256) :
    bytesToNatLE [a, b, c, d] = a + 256 * b + 65536 * c + 16777216 * d := by
  have ha' : a &&& 255 = a := by
    rw [and255_eq_mod]; exact Nat.mod_eq_of_lt ha
  have hb' : b &&& 255 = b := by
    rw [and255_eq_mod]; exact Nat.mod_eq_of_lt hb
  have hc' : c &&& 255 = c := by
    rw [and255_eq_mod]; exact Nat.mod_eq_of_lt hc
  have hd' : d &&& 255 = d := by
    rw [and255_eq_mod]; exact Nat.mod_eq_of_lt hd
  simp only [bytesToNatLE, ha', hb', hc', hd', Nat.mul_zero, Nat.add_zero]
  simp only [Nat.mul_add]
  have hc2 : 256 * (256 * c) = 65536 * c := by
    rw [← Nat.mul_assoc 256 256 c]
  have hd3 : 256 * (256 * (256 * d)) = 16777216 * d := by
    rw [← Nat.mul_assoc 256 256 (256 * d)]
    rw [show 256 * 256 = 65536 by decide]
    rw [← Nat.mul_assoc 65536 256 d]
  rw [hc2, hd3]
  omega

theorem u32LEBytes_sum (v : Nat) :
    (v &&& 255) + 256 * ((v >>> 8) &&& 255) +
      65536 * ((v >>> 16) &&& 255) + 16777216 * ((v >>> 24) &&& 255) =
    v % 4294967296 := by
  have h := bytesToNatLE_u32LEBytes v
  unfold u32LEBytes at h
  have hfour := bytesToNatLE_four (v &&& 255) ((v >>> 8) &&& 255)
    ((v >>> 16) &&& 255) ((v >>> 24) &&& 255)
    (and255_lt _) (and255_lt _) (and255_lt _) (and255_lt _)
  rw [hfour] at h
  exact h

theorem readU32LEAt_u32LEBytes_zero (v : Nat) :
    readU32LEAt (u32LEBytes v) 0 = v % 4294967296 := by
  rw [readU32LEAt_eq_sum]
  simp only [Nat.zero_add]
  have h0 : getByte (u32LEBytes v) 0 = v &&& 255 := by
    simp [u32LEBytes, getByte, and255_idem]
  have h1 : getByte (u32LEBytes v) 1 = (v >>> 8) &&& 255 := by
    simp [u32LEBytes, getByte, and255_idem]
  have h2 : getByte (u32LEBytes v) 2 = (v >>> 16) &&& 255 := by
    simp [u32LEBytes, getByte, and255_idem]
  have h3 : getByte (u32LEBytes v) 3 = (v >>> 24) &&& 255 := by
    simp [u32LEBytes, getByte, and255_idem]
  rw [h0, h1, h2, h3]
  exact u32LEBytes_sum v

theorem readU32LEAt_append_u32LE (out : List Nat) (v : Nat) :
    readU32LEAt (out ++ u32LEBytes v) out.length = v % 4294967296 := by
  rw [readU32LEAt_eq_sum]
  have h0 : getByte (out ++ u32LEBytes v) out.length = getByte (u32LEBytes v) 0 := by
    simpa using getByte_append_at out (u32LEBytes v) 0
  have h1 : getByte (out ++ u32LEBytes v) (out.length + 1) =
      getByte (u32LEBytes v) 1 := getByte_append_at out (u32LEBytes v) 1
  have h2 : getByte (out ++ u32LEBytes v) (out.length + 2) =
      getByte (u32LEBytes v) 2 := getByte_append_at out (u32LEBytes v) 2
  have h3 : getByte (out ++ u32LEBytes v) (out.length + 3) =
      getByte (u32LEBytes v) 3 := getByte_append_at out (u32LEBytes v) 3
  rw [h0, h1, h2, h3]
  have hback : readU32LEAt (u32LEBytes v) 0 =
      getByte (u32LEBytes v) 0 + 256 * getByte (u32LEBytes v) 1 +
        65536 * getByte (u32LEBytes v) 2 + 16777216 * getByte (u32LEBytes v) 3 := by
    rw [readU32LEAt_eq_sum]
  rw [← hback]
  exact readU32LEAt_u32LEBytes_zero v

theorem readU32BEAt_u32BEBytes_zero (v : Nat) :
    readU32BEAt (u32BEBytes v) 0 = v % 4294967296 := by
  rw [readU32BEAt_eq_sum]
  simp only [Nat.zero_add]
  have h0 : getByte (u32BEBytes v) 0 = (v >>> 24) &&& 255 := by
    simp [u32BEBytes, getByte, and255_idem]
  have h1 : getByte (u32BEBytes v) 1 = (v >>> 16) &&& 255 := by
    simp [u32BEBytes, getByte, and255_idem]
  have h2 : getByte (u32BEBytes v) 2 = (v >>> 8) &&& 255 := by
    simp [u32BEBytes, getByte, and255_idem]
  have h3 : getByte (u32BEBytes v) 3 = v &&& 255 := by
    simp [u32BEBytes, getByte, and255_idem]
  rw [h0, h1, h2, h3]
  have hle := u32LEBytes_sum v
  omega

theorem readU32BEAt_append_u32BE (out : List Nat) (v : Nat) :
    readU32BEAt (out ++ u32BEBytes v) out.length = v % 4294967296 := by
  rw [readU32BEAt_eq_sum]
  have h0 : getByte (out ++ u32BEBytes v) out.length = getByte (u32BEBytes v) 0 := by
    simpa using getByte_append_at out (u32BEBytes v) 0
  have h1 : getByte (out ++ u32BEBytes v) (out.length + 1) =
      getByte (u32BEBytes v) 1 := getByte_append_at out (u32BEBytes v) 1
  have h2 : getByte (out ++ u32BEBytes v) (out.length + 2) =
      getByte (u32BEBytes v) 2 := getByte_append_at out (u32BEBytes v) 2
  have h3 : getByte (out ++ u32BEBytes v) (out.length + 3) =
      getByte (u32BEBytes v) 3 := getByte_append_at out (u32BEBytes v) 3
  rw [h0, h1, h2, h3]
  have hback : readU32BEAt (u32BEBytes v) 0 =
      16777216 * getByte (u32BEBytes v) 0 + 65536 * getByte (u32BEBytes v) 1 +
        256 * getByte (u32BEBytes v) 2 + getByte (u32BEBytes v) 3 := by
    rw [readU32BEAt_eq_sum]
  rw [← hback]
  exact readU32BEAt_u32BEBytes_zero v

theorem u32LE_example : appendU32LE [] 0x04034b50 = [80, 75, 3, 4] := by decide
theorem u32BE_example : appendU32BE [] 0x04034b50 = [4, 3, 75, 80] := by decide
theorem readU32LE_example : readU32LEAt [80, 75, 3, 4] 0 = 0x04034b50 := by decide
theorem readU32BE_example : readU32BEAt [4, 3, 75, 80] 0 = 0x04034b50 := by decide
theorem readU32LE_append_example :
    readU32LEAt (appendU32LE [9, 9] 305419896) 2 = 305419896 := by decide

/-! ### zlib header bytes and validation (`compression.x:770-835`) -/

/-- `flevel` selection in `compression_zlib_compress` for non-negative levels. -/
def zlibFlevelNat (level : Nat) : Nat :=
  if level = 0 then 0
  else if level ≤ 3 then 1
  else if 7 ≤ level then 3
  else 2

theorem zlibFlevelNat_le_three (level : Nat) : zlibFlevelNat level ≤ 3 := by
  unfold zlibFlevelNat
  by_cases h0 : level = 0
  · simp [h0]
  · by_cases h1 : level ≤ 3
    · simp [h0, h1]
    · by_cases h2 : 7 ≤ level
      · simp [h0, h1, h2]
      · simp [h0, h1, h2]

theorem zlibFlevelNat_vals :
    zlibFlevelNat 0 = 0 ∧ zlibFlevelNat 1 = 1 ∧
    zlibFlevelNat 3 = 1 ∧ zlibFlevelNat 4 = 2 ∧
    zlibFlevelNat 6 = 2 ∧ zlibFlevelNat 7 = 3 ∧
    zlibFlevelNat 9 = 3 := by decide

/-- The `flg` correction loop from `compression_zlib_compress`:
    if `(cmf << 8) | flg` is not divisible by 31, add `31 - remainder`. -/
def zlibFlgAdjust (cmf flg : Nat) : Nat :=
  let remainder := ((cmf <<< 8) ||| flg) % 31
  if remainder ≠ 0 then flg + (31 - remainder) else flg

def zlibFlgInitial (level : Nat) : Nat := zlibFlevelNat level <<< 6
def zlibFlg (level : Nat) : Nat := zlibFlgAdjust 120 (zlibFlgInitial level)

theorem mod31_adjust (x : Nat) :
    (x + (if x % 31 = 0 then 0 else 31 - x % 31)) % 31 = 0 := by
  by_cases h : x % 31 = 0
  · simp [h]
  · have hlt : x % 31 < 31 := Nat.mod_lt _ (by decide)
    have hpos : 0 < x % 31 := by omega
    have hx := Nat.div_add_mod x 31
    have hsum : x + (31 - x % 31) = 31 * (x / 31 + 1) := by
      rw [Nat.mul_add, Nat.mul_one]
      omega
    rw [if_neg h, hsum]
    exact Nat.mod_eq_zero_of_dvd ⟨x / 31 + 1, rfl⟩

/-- The adjustment always makes the zlib header word divisible by 31,
    provided no carry corrupts the OR into the high byte. -/
theorem zlibFlgAdjust_check (cmf flg : Nat) (hflg : flg < 256)
    (hroom : flg + 30 < 256) :
    ((cmf <<< 8) ||| zlibFlgAdjust cmf flg) % 31 = 0 := by
  unfold zlibFlgAdjust
  have h8 : (2 : Nat) ^ 8 = 256 := by decide
  have hshift : cmf <<< 8 = cmf * 256 := by
    rw [Nat.shiftLeft_eq, h8]
  have hbase : (cmf <<< 8) ||| flg = cmf * 256 + flg := by
    rw [Nat.or_comm, or_shift_eq_add cmf flg 8 (by simpa using hflg), hshift]
  have hrem : ((cmf <<< 8) ||| flg) % 31 = (cmf * 256 + flg) % 31 := by
    rw [hbase]
  by_cases h : (cmf * 256 + flg) % 31 = 0
  · have hcond : ¬ (((cmf <<< 8) ||| flg) % 31 ≠ 0) := by
      rw [hrem]; omega
    rw [if_neg hcond, hrem, h]
  · have hlt : (cmf * 256 + flg) % 31 < 31 := Nat.mod_lt _ (by decide)
    have hpos : 0 < (cmf * 256 + flg) % 31 := by omega
    have hcond : ((cmf <<< 8) ||| flg) % 31 ≠ 0 := by
      rw [hrem]; omega
    have hflg' : flg + (31 - (cmf * 256 + flg) % 31) < 256 := by omega
    rw [if_pos hcond, hrem]
    have hbase' : (cmf <<< 8) ||| (flg + (31 - (cmf * 256 + flg) % 31)) =
        cmf * 256 + (flg + (31 - (cmf * 256 + flg) % 31)) := by
      rw [Nat.or_comm, or_shift_eq_add cmf _ 8 (by simpa using hflg'), hshift]
    rw [hbase']
    have hadj := mod31_adjust (cmf * 256 + flg)
    rw [if_neg h] at hadj
    rw [← Nat.add_assoc]
    exact hadj

/-- Header acceptance predicate from `compression_zlib_decompress`. -/
def zlibHeaderOK (cmf flg : Nat) : Bool :=
  decide ((cmf &&& 15) = 8) &&
  decide (((cmf >>> 4) &&& 15) ≤ 7) &&
  decide ((((cmf <<< 8) ||| flg) % 31) = 0) &&
  decide ((flg &&& 32) = 0)

theorem zlibFlg_zero : zlibFlg 0 = 1 := by decide
theorem zlibFlg_one : zlibFlg 1 = 94 := by decide
theorem zlibFlg_default : zlibFlg 6 = 156 := by decide
theorem zlibFlg_seven : zlibFlg 7 = 218 := by decide
theorem zlibFlg_nine : zlibFlg 9 = 218 := by decide

/-- Every valid level 0..9 produces a header accepted by the decompressor. -/
theorem zlibHeaderOK_generated (level : Nat) (h : level ≤ 9) :
    zlibHeaderOK 120 (zlibFlg level) = true := by
  have hmem : level ∈ List.range 10 := by
    rw [List.mem_range]; omega
  have hall : (List.range 10).all
      (fun l => zlibHeaderOK 120 (zlibFlg l)) = true := by decide
  exact (List.all_eq_true.mp hall) level hmem

theorem zlibHeaderOK_generated_all :
    (List.range 10).all (fun l => zlibHeaderOK 120 (zlibFlg l)) = true := by
  decide

theorem zlibHeaderOK_reject_method (cmf flg : Nat) (h : (cmf &&& 15) ≠ 8) :
    zlibHeaderOK cmf flg = false := by
  unfold zlibHeaderOK
  have hd : decide ((cmf &&& 15) = 8) = false := by
    rw [decide_eq_false_iff_not]; exact h
  simp [hd]

theorem zlibHeaderOK_reject_window (cmf flg : Nat)
    (h : 7 < ((cmf >>> 4) &&& 15)) :
    zlibHeaderOK cmf flg = false := by
  unfold zlibHeaderOK
  have hd : decide (((cmf >>> 4) &&& 15) ≤ 7) = false := by
    rw [decide_eq_false_iff_not]; omega
  simp [hd]

theorem zlibHeaderOK_reject_check (cmf flg : Nat)
    (h : (((cmf <<< 8) ||| flg) % 31) ≠ 0) :
    zlibHeaderOK cmf flg = false := by
  unfold zlibHeaderOK
  have hd : decide ((((cmf <<< 8) ||| flg) % 31) = 0) = false := by
    rw [decide_eq_false_iff_not]; exact h
  simp [hd]

theorem zlibHeaderOK_reject_dictionary (cmf flg : Nat)
    (h : (flg &&& 32) ≠ 0) :
    zlibHeaderOK cmf flg = false := by
  unfold zlibHeaderOK
  have hd : decide ((flg &&& 32) = 0) = false := by
    rw [decide_eq_false_iff_not]; exact h
  simp [hd]

theorem zlibHeaderOK_cmf_119 : zlibHeaderOK 119 0 = false := by decide
theorem zlibHeaderOK_cmf_120_badcheck : zlibHeaderOK 120 0 = false := by decide
theorem zlibHeaderOK_cmf_120_dict : zlibHeaderOK 120 32 = false := by decide

theorem zlibHeaderOK_default :
    zlibHeaderOK 120 (zlibFlg 6) = true := by decide
theorem zlibHeaderOK_reject_window_example :
    zlibHeaderOK 232 156 = false := by decide


/-! ### gzip header scanning and skip helpers (`compression.x:864-947`, `gzip.x:55-146`) -/

/-- Fuel version of the `compression_gzip_skip_zero_terminated` loop. -/
def gzipSkipZeroFuel (data : List Nat) (limit pos : Nat) : Nat → Option Nat
  | 0 => none
  | fuel + 1 =>
      if pos < limit then
        if getByte data pos = 0 then some (pos + 1)
        else gzipSkipZeroFuel data limit (pos + 1) fuel
      else none

def gzipSkipZeroTerminated (data : List Nat) (pos limit : Nat) : Option Nat :=
  if limit ≤ pos then none
  else gzipSkipZeroFuel data limit pos (limit - pos)

theorem gzipSkipZeroFuel_some_bounds (data : List Nat) (limit pos fuel j : Nat)
    (h : gzipSkipZeroFuel data limit pos fuel = some j) :
    pos < j ∧ j ≤ limit := by
  induction fuel generalizing pos with
  | zero => simp [gzipSkipZeroFuel] at h
  | succ fuel ih =>
      unfold gzipSkipZeroFuel at h
      by_cases hp : pos < limit
      · simp only [hp, if_true] at h
        by_cases hz : getByte data pos = 0
        · simp only [hz, if_true] at h
          injection h with hj
          omega
        · simp only [hz, if_false] at h
          have hrec := ih (pos + 1) h
          omega
      · simp [hp] at h

theorem gzipSkipZeroFuel_some_zero (data : List Nat) (limit pos fuel j : Nat)
    (h : gzipSkipZeroFuel data limit pos fuel = some j) :
    getByte data (j - 1) = 0 := by
  induction fuel generalizing pos with
  | zero => simp [gzipSkipZeroFuel] at h
  | succ fuel ih =>
      unfold gzipSkipZeroFuel at h
      by_cases hp : pos < limit
      · simp only [hp, if_true] at h
        by_cases hz : getByte data pos = 0
        · simp only [hz, if_true] at h
          injection h with hj
          have hj' : j = pos + 1 := by omega
          rw [hj']
          have hsub : pos + 1 - 1 = pos := by omega
          rw [hsub]
          exact hz
        · simp only [hz, if_false] at h
          exact ih (pos + 1) h
      · simp [hp] at h

theorem gzipSkipZeroTerminated_some_bounds (data : List Nat) (pos limit j : Nat)
    (h : gzipSkipZeroTerminated data pos limit = some j) :
    pos < j ∧ j ≤ limit := by
  unfold gzipSkipZeroTerminated at h
  by_cases hp : limit ≤ pos
  · simp [hp] at h
  · simp only [hp, if_false] at h
    exact gzipSkipZeroFuel_some_bounds data limit pos (limit - pos) j h

theorem gzipSkipZeroTerminated_some_zero (data : List Nat) (pos limit j : Nat)
    (h : gzipSkipZeroTerminated data pos limit = some j) :
    getByte data (j - 1) = 0 := by
  unfold gzipSkipZeroTerminated at h
  by_cases hp : limit ≤ pos
  · simp [hp] at h
  · simp only [hp, if_false] at h
    exact gzipSkipZeroFuel_some_zero data limit pos (limit - pos) j h

theorem gzipSkipZeroTerminated_zero_here (data : List Nat) (pos limit : Nat)
    (hp : pos < limit) (hz : getByte data pos = 0) :
    gzipSkipZeroTerminated data pos limit = some (pos + 1) := by
  unfold gzipSkipZeroTerminated
  have hnot : ¬ limit ≤ pos := by omega
  rw [if_neg hnot]
  have hfuel : limit - pos = (limit - pos - 1) + 1 := by omega
  rw [hfuel]
  unfold gzipSkipZeroFuel
  have hp' : pos < limit := hp
  have hz' : getByte data pos = 0 := hz
  simp only [hp', if_true, hz', if_true]

theorem gzipSkipZeroFuel_none_of_no_zero (data : List Nat) (limit pos fuel : Nat)
    (hnz : ∀ i, pos ≤ i → i < pos + fuel → getByte data i ≠ 0) :
    gzipSkipZeroFuel data limit pos fuel = none := by
  induction fuel generalizing pos with
  | zero => rfl
  | succ fuel ih =>
      unfold gzipSkipZeroFuel
      by_cases hp : pos < limit
      · have hnz0 : getByte data pos ≠ 0 := hnz pos (by omega) (by omega)
        have hz : ¬ getByte data pos = 0 := hnz0
        simp only [hp, if_true, hz, if_false]
        apply ih (pos + 1)
        intro i hi hit
        apply hnz i (by omega) (by omega)
      · simp [hp]

theorem gzipSkipZeroTerminated_none_of_no_zero (data : List Nat) (pos limit : Nat)
    (hle : pos ≤ limit)
    (hnz : ∀ i, pos ≤ i → i < limit → getByte data i ≠ 0) :
    gzipSkipZeroTerminated data pos limit = none := by
  unfold gzipSkipZeroTerminated
  by_cases hp : limit ≤ pos
  · simp [hp]
  · have hpos : pos < limit := by omega
    rw [if_neg hp]
    apply gzipSkipZeroFuel_none_of_no_zero
    intro i hi hit
    exact hnz i hi (by omega)

theorem gzipSkipZero_examples :
    gzipSkipZeroTerminated [1, 0, 2] 0 3 = some 2 ∧
    gzipSkipZeroTerminated [1, 2, 3] 0 3 = none ∧
    gzipSkipZeroTerminated [0] 0 1 = some 1 ∧
    gzipSkipZeroTerminated [1, 2] 0 0 = none := by decide

/-- Scan loop in `gzip_read_cstring` (`gzip.x:69-82`). -/
def gzipCStringScan (data : List Nat) (limit pos : Nat) : Nat → Nat
  | 0 => pos
  | fuel + 1 =>
      if pos < limit ∧ getByte data pos ≠ 0 then
        gzipCStringScan data limit (pos + 1) fuel
      else pos

def gzipCStringEnd (data : List Nat) (pos limit : Nat) : Nat :=
  gzipCStringScan data limit pos (limit - pos)

def gzipCStringNext (data : List Nat) (pos limit : Nat) : Nat :=
  let e := gzipCStringEnd data pos limit
  if e < limit then e + 1 else e

def gzipCStringRaw (data : List Nat) (pos limit : Nat) : List Nat :=
  sliceRange data pos (gzipCStringEnd data pos limit)

theorem gzipCStringScan_bounds (data : List Nat) (limit pos fuel : Nat)
    (h : pos + fuel ≤ limit) :
    pos ≤ gzipCStringScan data limit pos fuel ∧
      gzipCStringScan data limit pos fuel ≤ limit := by
  induction fuel generalizing pos with
  | zero =>
      simp only [gzipCStringScan]
      omega
  | succ fuel ih =>
      unfold gzipCStringScan
      by_cases hc : pos < limit ∧ getByte data pos ≠ 0
      · rw [if_pos hc]
        have hrec := ih (pos + 1) (by omega)
        omega
      · rw [if_neg hc]
        omega

theorem gzipCStringEnd_bounds (data : List Nat) (pos limit : Nat) (h : pos ≤ limit) :
    pos ≤ gzipCStringEnd data pos limit ∧ gzipCStringEnd data pos limit ≤ limit := by
  unfold gzipCStringEnd
  apply gzipCStringScan_bounds
  omega

theorem gzipCStringNext_bounds (data : List Nat) (pos limit : Nat) (h : pos ≤ limit) :
    pos ≤ gzipCStringNext data pos limit ∧ gzipCStringNext data pos limit ≤ limit := by
  unfold gzipCStringNext
  have hb := gzipCStringEnd_bounds data pos limit h
  by_cases he : gzipCStringEnd data pos limit < limit
  · simp only [he, if_true]
    omega
  · simp only [he, if_false]
    omega

theorem gzipCStringScan_zero_at (data : List Nat) (limit pos fuel : Nat)
    (hp : pos < limit) (hz : getByte data pos = 0) :
    gzipCStringScan data limit pos (fuel + 1) = pos := by
  unfold gzipCStringScan
  have hc : ¬ (pos < limit ∧ getByte data pos ≠ 0) := by
    intro h; exact h.2 hz
  rw [if_neg hc]

theorem gzipCStringEnd_zero_at (data : List Nat) (pos limit : Nat)
    (hp : pos < limit) (hz : getByte data pos = 0) :
    gzipCStringEnd data pos limit = pos := by
  unfold gzipCStringEnd
  have hfuel : limit - pos = (limit - pos - 1) + 1 := by omega
  rw [hfuel]
  exact gzipCStringScan_zero_at data limit pos (limit - pos - 1) hp hz

theorem gzipCStringNext_zero_at (data : List Nat) (pos limit : Nat)
    (hp : pos < limit) (hz : getByte data pos = 0) :
    gzipCStringNext data pos limit = pos + 1 := by
  unfold gzipCStringNext
  rw [gzipCStringEnd_zero_at data pos limit hp hz]
  have hp' : pos < limit := hp
  simp only [hp', if_true]

theorem gzipCStringRaw_zero_at (data : List Nat) (pos limit : Nat)
    (hp : pos < limit) (hz : getByte data pos = 0) :
    gzipCStringRaw data pos limit = [] := by
  unfold gzipCStringRaw sliceRange
  rw [gzipCStringEnd_zero_at data pos limit hp hz]
  simp

theorem gzipCStringScan_no_zero (data : List Nat) (limit pos fuel : Nat)
    (h : pos + fuel ≤ limit)
    (hnz : ∀ i, pos ≤ i → i < pos + fuel → getByte data i ≠ 0) :
    gzipCStringScan data limit pos fuel = pos + fuel := by
  induction fuel generalizing pos with
  | zero => simp [gzipCStringScan]
  | succ fuel ih =>
      unfold gzipCStringScan
      have hp : pos < limit := by omega
      have hz : getByte data pos ≠ 0 := hnz pos (by omega) (by omega)
      have hc : pos < limit ∧ getByte data pos ≠ 0 := ⟨hp, hz⟩
      rw [if_pos hc]
      have hrec := ih (pos + 1) (by omega)
        (by
          intro i hi hit
          apply hnz i (by omega) (by omega))
      rw [hrec]
      omega

theorem gzipCStringEnd_no_zero (data : List Nat) (pos limit : Nat) (h : pos ≤ limit)
    (hnz : ∀ i, pos ≤ i → i < limit → getByte data i ≠ 0) :
    gzipCStringEnd data pos limit = limit := by
  unfold gzipCStringEnd
  have h := gzipCStringScan_no_zero data limit pos (limit - pos) (by omega)
    (by
      intro i hi hit
      exact hnz i hi (by omega))
  rw [h]
  omega

theorem gzipCStringNext_no_zero (data : List Nat) (pos limit : Nat) (h : pos ≤ limit)
    (hnz : ∀ i, pos ≤ i → i < limit → getByte data i ≠ 0) :
    gzipCStringNext data pos limit = limit := by
  unfold gzipCStringNext
  rw [gzipCStringEnd_no_zero data pos limit h hnz]
  have hnot : ¬ limit < limit := by omega
  simp [hnot]

theorem gzipCStringRaw_no_zero (data : List Nat) (pos limit : Nat) (h : pos ≤ limit)
    (hnz : ∀ i, pos ≤ i → i < limit → getByte data i ≠ 0) :
    gzipCStringRaw data pos limit = sliceRange data pos limit := by
  unfold gzipCStringRaw
  rw [gzipCStringEnd_no_zero data pos limit h hnz]

theorem gzipCString_examples :
    gzipCStringEnd [65, 66, 0, 67] 0 4 = 2 ∧
    gzipCStringNext [65, 66, 0, 67] 0 4 = 3 ∧
    gzipCStringEnd [65, 66, 67] 0 3 = 3 ∧
    gzipCStringNext [65, 66, 67] 0 3 = 3 ∧
    gzipCStringRaw [65, 66, 0, 67] 0 4 = [65, 66] := by decide

/-- The ten-byte fixed header written by `compression_gzip_compress`. -/
def gzipHeaderTemplate : List Nat := [31, 139, 8, 0, 0, 0, 0, 0, 0, 255]

theorem gzipHeaderTemplate_length : gzipHeaderTemplate.length = 10 := by decide

/-- Optional gzip extra field (`flags & 4`). -/
def gzipExtraFieldEnd (data : List Nat) (flags pos trailerStart : Nat) : Option Nat :=
  if (flags &&& 4) ≠ 0 then
    if pos + 2 > trailerStart then none
    else
      let extraLength := readU16LE data pos
      let p := pos + 2
      if p + extraLength > trailerStart then none else some (p + extraLength)
  else some pos

/-- Optional gzip NUL-terminated string field (`flags & bit`). -/
def gzipStringFieldEnd (data : List Nat) (flags bit pos trailerStart : Nat) : Option Nat :=
  if (flags &&& bit) ≠ 0 then
    if trailerStart ≤ pos then none
    else some (gzipCStringNext data pos trailerStart)
  else some pos

/-- Optional gzip header CRC field (`flags & 2`), parameterized over the CRC
    function (standard CRC-32 itself is formalized in `StdlibChecksum.lean`). -/
def gzipHeaderCrcFieldEnd (crc32 : List Nat → Nat) (data : List Nat)
    (flags pos trailerStart : Nat) : Option Nat :=
  if (flags &&& 2) ≠ 0 then
    if pos + 2 > trailerStart then none
    else
      let expected := readU16LE data pos
      let actual := (crc32 (sliceRange data 0 pos)) &&& 65535
      if actual = expected then some (pos + 2) else none
  else some pos

/-- Structural model of `gzip_parse_header` / `compression_gzip_decompress`
    header parsing; returns the byte offset where raw DEFLATE begins. -/
def gzipParseHeader (crc32 : List Nat → Nat) (data : List Nat) : Option Nat :=
  let total := data.length
  if total < 18 then none
  else if getByte data 0 ≠ 31 ∨ getByte data 1 ≠ 139 then none
  else if getByte data 2 ≠ 8 then none
  else
    let flags := getByte data 3
    if (flags &&& 224) ≠ 0 then none
    else
      let trailerStart := total - 8
      match gzipExtraFieldEnd data flags 10 trailerStart with
      | none => none
      | some p1 =>
        match gzipStringFieldEnd data flags 8 p1 trailerStart with
        | none => none
        | some p2 =>
          match gzipStringFieldEnd data flags 16 p2 trailerStart with
          | none => none
          | some p3 =>
            match gzipHeaderCrcFieldEnd crc32 data flags p3 trailerStart with
            | none => none
            | some p4 => if p4 > trailerStart then none else some p4

theorem gzipExtraFieldEnd_bounds (data : List Nat) (flags pos trailerStart : Nat)
    (hpos : pos ≤ trailerStart) (p : Nat)
    (h : gzipExtraFieldEnd data flags pos trailerStart = some p) :
    pos ≤ p ∧ p ≤ trailerStart := by
  unfold gzipExtraFieldEnd at h
  by_cases hf : (flags &&& 4) ≠ 0
  · rw [if_pos hf] at h
    by_cases htr : pos + 2 > trailerStart
    · simp [htr] at h
    · rw [if_neg htr] at h
      by_cases htr2 : pos + 2 + readU16LE data pos > trailerStart
      · simp [htr2] at h
      · rw [if_neg htr2] at h
        injection h with hp
        omega
  · rw [if_neg hf] at h
    injection h with hp
    omega

theorem gzipStringFieldEnd_bounds (data : List Nat) (flags bit pos trailerStart : Nat)
    (hpos : pos ≤ trailerStart) (p : Nat)
    (h : gzipStringFieldEnd data flags bit pos trailerStart = some p) :
    pos ≤ p ∧ p ≤ trailerStart := by
  unfold gzipStringFieldEnd at h
  by_cases hf : (flags &&& bit) ≠ 0
  · rw [if_pos hf] at h
    by_cases htr : trailerStart ≤ pos
    · simp [htr] at h
    · rw [if_neg htr] at h
      injection h with hp
      have hb := gzipCStringNext_bounds data pos trailerStart (by omega)
      omega
  · rw [if_neg hf] at h
    injection h with hp
    omega

theorem gzipHeaderCrcFieldEnd_bounds (crc32 : List Nat → Nat) (data : List Nat)
    (flags pos trailerStart : Nat) (hpos : pos ≤ trailerStart) (p : Nat)
    (h : gzipHeaderCrcFieldEnd crc32 data flags pos trailerStart = some p) :
    pos ≤ p ∧ p ≤ trailerStart := by
  unfold gzipHeaderCrcFieldEnd at h
  by_cases hf : (flags &&& 2) ≠ 0
  · rw [if_pos hf] at h
    by_cases htr : pos + 2 > trailerStart
    · simp [htr] at h
    · rw [if_neg htr] at h
      dsimp only at h
      by_cases heq : ((crc32 (sliceRange data 0 pos)) &&& 65535) = readU16LE data pos
      · rw [if_pos heq] at h
        injection h with hp
        omega
      · rw [if_neg heq] at h
        simp at h
  · rw [if_neg hf] at h
    injection h with hp
    omega

theorem gzipParseHeader_some_bounds (crc32 : List Nat → Nat) (data : List Nat)
    (pos : Nat) (h : gzipParseHeader crc32 data = some pos) :
    10 ≤ pos ∧ pos ≤ data.length - 8 := by
  unfold gzipParseHeader at h
  by_cases hlen : data.length < 18
  · rw [if_pos hlen] at h; simp at h
  · rw [if_neg hlen] at h
    by_cases hm : getByte data 0 ≠ 31 ∨ getByte data 1 ≠ 139
    · rw [if_pos hm] at h; simp at h
    · rw [if_neg hm] at h
      by_cases h2 : getByte data 2 ≠ 8
      · rw [if_pos h2] at h; simp at h
      · rw [if_neg h2] at h
        by_cases hfl : (getByte data 3 &&& 224) ≠ 0
        · rw [if_pos hfl] at h; simp at h
        · rw [if_neg hfl] at h
          have hts : 10 ≤ data.length - 8 := by omega
          cases h1 : gzipExtraFieldEnd data (getByte data 3) 10 (data.length - 8) with
          | none => simp [h1] at h
          | some p1 =>
              simp only [h1] at h
              have hb1 := gzipExtraFieldEnd_bounds data (getByte data 3) 10
                (data.length - 8) hts p1 h1
              cases h2' : gzipStringFieldEnd data (getByte data 3) 8 p1
                  (data.length - 8) with
              | none => simp [h2'] at h
              | some p2 =>
                  simp only [h2'] at h
                  have hb2 := gzipStringFieldEnd_bounds data (getByte data 3) 8 p1
                    (data.length - 8) hb1.2 p2 h2'
                  cases h3 : gzipStringFieldEnd data (getByte data 3) 16 p2
                      (data.length - 8) with
                  | none => simp [h3] at h
                  | some p3 =>
                      simp only [h3] at h
                      have hb3 := gzipStringFieldEnd_bounds data (getByte data 3) 16 p2
                        (data.length - 8) hb2.2 p3 h3
                      cases h4 : gzipHeaderCrcFieldEnd crc32 data
                          (getByte data 3) p3 (data.length - 8) with
                      | none => simp [h4] at h
                      | some p4 =>
                          simp only [h4] at h
                          have hb4 := gzipHeaderCrcFieldEnd_bounds crc32 data
                            (getByte data 3) p3 (data.length - 8) hb3.2 p4 h4
                          by_cases hgt : p4 > data.length - 8
                          · rw [if_pos hgt] at h; simp at h
                          · rw [if_neg hgt] at h
                            injection h with hp
                            omega

theorem gzipParseHeader_short (crc32 : List Nat → Nat) (data : List Nat)
    (h : data.length < 18) : gzipParseHeader crc32 data = none := by
  unfold gzipParseHeader
  rw [if_pos h]

theorem gzipParseHeader_bad_magic (crc32 : List Nat → Nat) (data : List Nat)
    (hlen : ¬ data.length < 18)
    (hm : getByte data 0 ≠ 31 ∨ getByte data 1 ≠ 139) :
    gzipParseHeader crc32 data = none := by
  unfold gzipParseHeader
  rw [if_neg hlen, if_pos hm]

theorem gzipParseHeader_bad_method (crc32 : List Nat → Nat) (data : List Nat)
    (hlen : ¬ data.length < 18)
    (h0 : ¬ (getByte data 0 ≠ 31 ∨ getByte data 1 ≠ 139))
    (hm : getByte data 2 ≠ 8) :
    gzipParseHeader crc32 data = none := by
  unfold gzipParseHeader
  rw [if_neg hlen, if_neg h0, if_pos hm]

theorem gzipParseHeader_reserved_flags (crc32 : List Nat → Nat) (data : List Nat)
    (hlen : ¬ data.length < 18)
    (h0 : ¬ (getByte data 0 ≠ 31 ∨ getByte data 1 ≠ 139))
    (h2 : ¬ getByte data 2 ≠ 8)
    (hfl : (getByte data 3 &&& 224) ≠ 0) :
    gzipParseHeader crc32 data = none := by
  unfold gzipParseHeader
  rw [if_neg hlen, if_neg h0, if_neg h2, if_pos hfl]

theorem gzipParseHeader_minimal (crc32 : List Nat → Nat) (trailer : List Nat)
    (htr : trailer.length = 8) :
    gzipParseHeader crc32 (gzipHeaderTemplate ++ trailer) = some 10 := by
  unfold gzipParseHeader gzipExtraFieldEnd gzipStringFieldEnd gzipHeaderCrcFieldEnd
  simp [gzipHeaderTemplate, htr, getByte]

theorem gzipParseHeader_minimal_example :
    gzipParseHeader (fun _ => 0)
      [31, 139, 8, 0, 0, 0, 0, 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0] = some 10 := by
  decide

theorem gzipParseHeader_name_example :
    gzipParseHeader (fun _ => 0)
      [31, 139, 8, 8, 0, 0, 0, 0, 0, 255, 65, 0, 0, 0, 0, 0, 0, 0, 0, 0] = some 12 := by
  decide

theorem gzipParseHeader_extra_example :
    gzipParseHeader (fun _ => 0)
      [31, 139, 8, 4, 0, 0, 0, 0, 0, 255, 2, 0, 1, 2, 0, 0, 0, 0, 0, 0, 0, 0] =
        some 14 := by
  decide

theorem gzipParseHeader_truncated_extra_example :
    gzipParseHeader (fun _ => 0)
      [31, 139, 8, 4, 0, 0, 0, 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0] = none := by
  decide

theorem gzipParseHeader_reserved_flags_example :
    gzipParseHeader (fun _ => 0)
      [31, 139, 8, 32, 0, 0, 0, 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0] = none := by
  decide

theorem gzipParseHeader_bad_magic_example :
    gzipParseHeader (fun _ => 0)
      [0, 139, 8, 0, 0, 0, 0, 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0] = none := by
  decide

theorem gzipParseHeader_header_crc_reject :
    gzipParseHeader (fun _ => 0)
      [31, 139, 8, 2, 0, 0, 0, 0, 0, 255, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] = none := by
  decide

theorem gzipParseHeader_header_crc_accept :
    gzipParseHeader (fun _ => 0)
      [31, 139, 8, 2, 0, 0, 0, 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] = some 12 := by
  decide


/-! ### LZW constants, validation, probe hashing and writer control flow (`lzw.x`) -/

theorem mask16383_eq_mod (x : Nat) : x &&& 16383 = x % 16384 := by
  have h : (16383 : Nat) = 2 ^ 14 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod]

/-- `lzw_table_hash` (`lzw.x:235-237`). -/
def lzwTableHash (key : Nat) : Nat :=
  ((key >>> 12) ^^^ key) &&& 16383

theorem lzwTableHash_lt (key : Nat) : lzwTableHash key < 16384 := by
  unfold lzwTableHash
  rw [mask16383_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem lzwTableHash_examples :
    lzwTableHash 0 = 0 ∧ lzwTableHash 4096 = 4097 ∧
    lzwTableHash 16384 = 4 ∧ lzwTableHash 65535 = 16368 := by decide

/-- Linear-probe step `slot = (slot + 1) & 16383`. -/
def lzwProbeNext (slot : Nat) : Nat := (slot + 1) &&& 16383

theorem lzwProbeNext_lt (slot : Nat) : lzwProbeNext slot < 16384 := by
  unfold lzwProbeNext
  rw [mask16383_eq_mod]
  exact Nat.mod_lt _ (by decide)

def lzwProbeN : Nat → Nat → Nat
  | 0, slot => slot
  | n + 1, slot => lzwProbeN n (lzwProbeNext slot)

theorem lzwProbeN_succ_formula (n slot : Nat) :
    lzwProbeN (n + 1) slot = (slot + (n + 1)) % 16384 := by
  induction n generalizing slot with
  | zero =>
      change lzwProbeN 1 slot = (slot + 1) % 16384
      unfold lzwProbeN lzwProbeNext
      rw [mask16383_eq_mod]
      rfl
  | succ n ih =>
      have hstep : lzwProbeN (n + 2) slot = lzwProbeN (n + 1) (lzwProbeNext slot) := rfl
      rw [hstep, ih (lzwProbeNext slot)]
      unfold lzwProbeNext
      rw [mask16383_eq_mod]
      rw [Nat.mod_add_mod]
      have hsucc : slot + 1 + (n + 1) = slot + (n + 2) := by omega
      rw [hsucc]

theorem lzwProbeN_cycle (slot : Nat) (h : slot < 16384) :
    lzwProbeN 16384 slot = slot := by
  have hform := lzwProbeN_succ_formula 16383 slot
  have heq : 16383 + 1 = 16384 := rfl
  rw [heq] at hform
  rw [hform]
  have h1 : slot + 16384 = slot + 16384 * 1 := by omega
  rw [h1, Nat.add_mul_mod_self_left]
  exact Nat.mod_eq_of_lt h

theorem lzwProbeN_lt_of_pos (n slot : Nat) (hn : 0 < n) :
    lzwProbeN n slot < 16384 := by
  cases n with
  | zero => omega
  | succ n =>
      rw [lzwProbeN_succ_formula]
      exact Nat.mod_lt _ (by decide)

/-- Order and literal-width checks from `lzw_decode_all` / `lzw_new_reader`. -/
def lzwOrderValid (order : Int) : Bool := decide (order = 0 ∨ order = 1)
def lzwLitWidthValid (litWidth : Int) : Bool := decide (2 ≤ litWidth ∧ litWidth ≤ 8)

theorem lzwOrderValid_iff (order : Int) :
    lzwOrderValid order = true ↔ (order = 0 ∨ order = 1) := by
  unfold lzwOrderValid
  rw [decide_eq_true_eq]

theorem lzwOrderValid_examples :
    lzwOrderValid 0 = true ∧ lzwOrderValid 1 = true ∧
    lzwOrderValid (-1) = false ∧ lzwOrderValid 2 = false := by decide

theorem lzwLitWidthValid_iff (litWidth : Int) :
    lzwLitWidthValid litWidth = true ↔ (2 ≤ litWidth ∧ litWidth ≤ 8) := by
  unfold lzwLitWidthValid
  rw [decide_eq_true_eq]

theorem lzwLitWidthValid_examples :
    lzwLitWidthValid 2 = true ∧ lzwLitWidthValid 8 = true ∧
    lzwLitWidthValid 1 = false ∧ lzwLitWidthValid 9 = false ∧
    lzwLitWidthValid (-1) = false := by decide

/-- Initial codes and width of `lzw_lsb_reader` (`lzw.x:46-54`). -/
def lzwClearCode (litWidth : Nat) : Nat := 1 <<< litWidth
def lzwEoiCode (litWidth : Nat) : Nat := lzwClearCode litWidth + 1
def lzwFirstNextCode (litWidth : Nat) : Nat := lzwEoiCode litWidth + 1
def lzwInitialWidth (litWidth : Nat) : Nat := litWidth + 1
def lzwInitialOverflow (litWidth : Nat) : Nat := lzwClearCode litWidth <<< 1
def lzwMaxLit (litWidth : Nat) : Nat := (1 <<< litWidth) - 1

theorem lzwInitial_bounds (w : Nat) (h2 : 2 ≤ w) (h8 : w ≤ 8) :
    lzwClearCode w < lzwInitialOverflow w ∧
    lzwEoiCode w < lzwInitialOverflow w ∧
    lzwFirstNextCode w ≤ lzwInitialOverflow w ∧
    lzwInitialWidth w ≤ 9 := by
  have hp : (2 : Nat) ^ w ≤ 256 := by
    have h := Nat.pow_le_pow_right (by decide : 0 < 2) h8
    have e : (2 : Nat) ^ 8 = 256 := by decide
    rwa [e] at h
  have hge : 4 ≤ 2 ^ w := by
    have h := Nat.pow_le_pow_right (by decide : 0 < 2) h2
    have e : (2 : Nat) ^ 2 = 4 := by decide
    rwa [e] at h
  have hc : lzwClearCode w = 2 ^ w := by
    unfold lzwClearCode
    rw [Nat.shiftLeft_eq]
    omega
  have hsh2 : 2 ^ w <<< 1 = 2 * 2 ^ w := by
    rw [Nat.shiftLeft_eq]
    have e : (2 : Nat) ^ 1 = 2 := by decide
    rw [e]
    exact Nat.mul_comm _ _
  have ho : lzwInitialOverflow w = 2 * 2 ^ w := by
    unfold lzwInitialOverflow
    rw [hc, hsh2]
  have he : lzwEoiCode w = 2 ^ w + 1 := by
    unfold lzwEoiCode
    rw [hc]
  have hn : lzwFirstNextCode w = 2 ^ w + 2 := by
    unfold lzwFirstNextCode
    rw [he]
  have hw : lzwInitialWidth w = w + 1 := rfl
  rw [hc, he, hn, ho, hw]
  omega

theorem lzwInitial_codes_example :
    lzwClearCode 8 = 256 ∧ lzwEoiCode 8 = 257 ∧
    lzwFirstNextCode 8 = 258 ∧ lzwInitialWidth 8 = 9 ∧
    lzwInitialOverflow 8 = 512 := by decide

theorem lzwMaxLit_eight : lzwMaxLit 8 = 255 := by decide
theorem lzwMaxLit_four : lzwMaxLit 4 = 15 := by decide

theorem lzwMaxLit_ne_255 (w : Nat) (h2 : 2 ≤ w) (h7 : w ≤ 7) :
    lzwMaxLit w ≠ 255 := by
  unfold lzwMaxLit
  rw [mask_eq_two_pow]
  have hp : (2 : Nat) ^ w ≤ 2 ^ 7 := Nat.pow_le_pow_right (by decide) (by omega)
  have e7 : (2 : Nat) ^ 7 = 128 := by decide
  omega

/-- Transition and reset logic of `lzw_inc_hi` (`lzw.x:261-282`). -/
structure LzwEncoderState where
  litWidth : Nat
  nextCode : Nat
  width : Nat
  overflow : Nat
  deriving DecidableEq, Repr

def lzwIncHiModel (s : LzwEncoderState) : LzwEncoderState × Bool :=
  let next1 := s.nextCode + 1
  let width1 := if next1 = s.overflow then s.width + 1 else s.width
  let overflow1 := if next1 = s.overflow then s.overflow <<< 1 else s.overflow
  if next1 = 4095 then
    ({ litWidth := s.litWidth,
       nextCode := lzwClearCode s.litWidth + 1,
       width := s.litWidth + 1,
       overflow := lzwClearCode s.litWidth <<< 1 }, false)
  else
    ({ litWidth := s.litWidth, nextCode := next1,
       width := width1, overflow := overflow1 }, true)

def lzwInitialEncoderState (litWidth : Nat) : LzwEncoderState :=
  { litWidth := litWidth,
    nextCode := lzwClearCode litWidth + 1,
    width := litWidth + 1,
    overflow := lzwClearCode litWidth <<< 1 }

theorem lzwIncHiModel_plain (s : LzwEncoderState)
    (hne : s.nextCode + 1 ≠ 4095) (hne2 : s.nextCode + 1 ≠ s.overflow) :
    lzwIncHiModel s =
      ({ litWidth := s.litWidth, nextCode := s.nextCode + 1,
         width := s.width, overflow := s.overflow }, true) := by
  unfold lzwIncHiModel
  simp [hne, hne2]

theorem lzwIncHiModel_grow (s : LzwEncoderState)
    (hne : s.nextCode + 1 ≠ 4095) (heq : s.nextCode + 1 = s.overflow) :
    lzwIncHiModel s =
      ({ litWidth := s.litWidth, nextCode := s.nextCode + 1,
         width := s.width + 1, overflow := s.overflow <<< 1 }, true) := by
  unfold lzwIncHiModel
  have hov : ¬ s.overflow = 4095 := by omega
  simp [hne, hov, heq]

theorem lzwIncHiModel_overflow (s : LzwEncoderState)
    (h4095 : s.nextCode + 1 = 4095) :
    lzwIncHiModel s =
      ({ litWidth := s.litWidth,
         nextCode := lzwClearCode s.litWidth + 1,
         width := s.litWidth + 1,
         overflow := lzwClearCode s.litWidth <<< 1 }, false) := by
  unfold lzwIncHiModel
  simp [h4095]

/-- Encoder width-output invariant: `overflow = 2^width` and code space is
    not exhausted (`nextCode < overflow`) for normal (non-error) states. -/
def lzwEncoderInv (s : LzwEncoderState) : Prop :=
  s.overflow = 2 ^ s.width ∧ s.nextCode < s.overflow

theorem lzwIncHiModel_inv (s : LzwEncoderState) (hinv : lzwEncoderInv s)
    (hne : s.nextCode + 1 ≠ 4095) :
    lzwEncoderInv (lzwIncHiModel s).1 ∧ (lzwIncHiModel s).2 = true := by
  unfold lzwEncoderInv at hinv ⊢
  have hnext_lt := hinv.2
  have overflow_eq := hinv.1
  by_cases heq : s.nextCode + 1 = s.overflow
  · rw [lzwIncHiModel_grow s hne heq]
    constructor
    · constructor
      · simp only
        rw [Nat.shiftLeft_eq]
        have : (2 : Nat) ^ 1 = 2 := by decide
        rw [this, overflow_eq]
        omega
      · simp only
        omega
    · rfl
  · rw [lzwIncHiModel_plain s hne heq]
    constructor
    · constructor
      · exact overflow_eq
      · simp only
        omega
    · rfl

/-- Validation loop of `lzw_writer_write` (`lzw.x:300-308`). -/
def lzwValidateFuel (data : List Nat) (maxLit p : Nat) : Nat → Option Nat
  | 0 => some p
  | fuel + 1 =>
      if p < data.length then
        if getByte data p > maxLit then none
        else lzwValidateFuel data maxLit (p + 1) fuel
      else some p

def lzwValidateFrom (data : List Nat) (maxLit p : Nat) : Option Nat :=
  lzwValidateFuel data maxLit p (data.length - p)

theorem lzwValidateFuel_some_length (data : List Nat) (maxLit p fuel q : Nat)
    (h : lzwValidateFuel data maxLit p fuel = some q)
    (hp : p ≤ data.length) (hf : data.length - p ≤ fuel) :
    q = data.length := by
  induction fuel generalizing p with
  | zero =>
      unfold lzwValidateFuel at h
      injection h with hq
      omega
  | succ fuel ih =>
      unfold lzwValidateFuel at h
      by_cases hlt : p < data.length
      · rw [if_pos hlt] at h
        by_cases hb : getByte data p > maxLit
        · rw [if_pos hb] at h; simp at h
        · rw [if_neg hb] at h
          have hrec := ih (p + 1) h (by omega) (by omega)
          exact hrec
      · rw [if_neg hlt] at h
        injection h with hq
        omega

theorem lzwValidateFuel_some_le (data : List Nat) (maxLit p fuel q : Nat)
    (h : lzwValidateFuel data maxLit p fuel = some q) :
    ∀ i, p ≤ i → i < q → getByte data i ≤ maxLit := by
  induction fuel generalizing p with
  | zero =>
      unfold lzwValidateFuel at h
      injection h with hq
      intro i hi hit
      omega
  | succ fuel ih =>
      unfold lzwValidateFuel at h
      by_cases hlt : p < data.length
      · rw [if_pos hlt] at h
        by_cases hb : getByte data p > maxLit
        · rw [if_pos hb] at h; simp at h
        · rw [if_neg hb] at h
          intro i hi hit
          by_cases hip : i = p
          · subst hip
            omega
          · apply ih (p + 1) h i (by omega) hit
      · rw [if_neg hlt] at h
        injection h with hq
        intro i hi hit
        omega

theorem lzwValidateFrom_some_eq (data : List Nat) (maxLit p q : Nat)
    (h : lzwValidateFrom data maxLit p = some q) (hp : p ≤ data.length) :
    q = data.length :=
  lzwValidateFuel_some_length data maxLit p (data.length - p) q h hp (Nat.le_refl _)

theorem lzwValidateFuel_some_of_all_le (data : List Nat) (maxLit p fuel : Nat)
    (hp : p ≤ data.length) (hf : data.length ≤ p + fuel)
    (hall : ∀ i, p ≤ i → i < data.length → getByte data i ≤ maxLit) :
    lzwValidateFuel data maxLit p fuel = some data.length := by
  induction fuel generalizing p with
  | zero =>
      unfold lzwValidateFuel
      exact congrArg some (by omega : p = data.length)
  | succ fuel ih =>
      unfold lzwValidateFuel
      by_cases hlt : p < data.length
      · have hle := hall p (by omega) hlt
        have hnotgt : ¬ getByte data p > maxLit := by omega
        rw [if_pos hlt, if_neg hnotgt]
        exact ih (p + 1) (by omega) (by omega)
          (by intro i hi hit; exact hall i (by omega) hit)
      · rw [if_neg hlt]
        exact congrArg some (by omega : p = data.length)

theorem lzwValidateFrom_all_le (data : List Nat) (maxLit : Nat)
    (hall : ∀ i, i < data.length → getByte data i ≤ maxLit) :
    lzwValidateFrom data maxLit 0 = some data.length := by
  unfold lzwValidateFrom
  apply lzwValidateFuel_some_of_all_le
  · omega
  · omega
  · intro i hi hit
    exact hall i hit

theorem lzwValidateFuel_none_of_bad (data : List Nat) (maxLit p fuel i : Nat)
    (hpi : p ≤ i) (hi : i < data.length) (hbad : getByte data i > maxLit)
    (hfuel : i - p < fuel) :
    lzwValidateFuel data maxLit p fuel = none := by
  induction fuel generalizing p with
  | zero => omega
  | succ fuel ih =>
      unfold lzwValidateFuel
      have hlt : p < data.length := by omega
      rw [if_pos hlt]
      by_cases hbp : getByte data p > maxLit
      · rw [if_pos hbp]
      · rw [if_neg hbp]
        by_cases heq : p = i
        · subst heq
          omega
        · exact ih (p + 1) (by omega) (by omega)

theorem lzwValidateFrom_none_of_bad (data : List Nat) (maxLit i : Nat)
    (hi : i < data.length) (hbad : getByte data i > maxLit) :
    lzwValidateFrom data maxLit 0 = none := by
  unfold lzwValidateFrom
  exact lzwValidateFuel_none_of_bad data maxLit 0 data.length i
    (by omega) hi hbad (by omega)

/-- Starting index `p` of the main writer loop after validation and the
    `if not writer.started` block (`lzw.x:294-317`). -/
def lzwWriterNextP (data : List Nat) (litWidth : Nat) (started : Bool) : Option Nat :=
  if data.length = 0 then some 0
  else
    let validated :=
      if lzwMaxLit litWidth = 255 then some 0
      else lzwValidateFrom data (lzwMaxLit litWidth) 0
    match validated with
    | none => none
    | some _ =>
        if started then some 0 else some 1

/-- Fresh writer (`started = false`): after validation of a valid nonempty
    input with `litWidth < 8`, the source resets `p` to 1, so the main loop
    processes the remaining bytes. -/
theorem lzwWriterNextP_fresh (data : List Nat) (litWidth : Nat)
    (hne : data.length ≠ 0) (h2 : 2 ≤ litWidth) (h7 : litWidth ≤ 7)
    (hall : ∀ i, i < data.length → getByte data i ≤ lzwMaxLit litWidth) :
    lzwWriterNextP data litWidth false = some 1 := by
  unfold lzwWriterNextP
  have hlen0 : ¬ data.length = 0 := hne
  rw [if_neg hlen0]
  have hne255 : lzwMaxLit litWidth ≠ 255 := lzwMaxLit_ne_255 litWidth h2 h7
  rw [if_neg hne255]
  rw [lzwValidateFrom_all_le data (lzwMaxLit litWidth) hall]
  rfl

/-- Fixed behavior: validation uses a separate cursor and leaves the writer
    loop index `p` at 0. Once `started = true` with `litWidth < 8`, the main
    loop starts at `p = 0` and processes every byte of this call. -/
theorem lzwWriterNextP_started_from_zero (data : List Nat) (litWidth : Nat)
    (hne : data.length ≠ 0) (h2 : 2 ≤ litWidth) (h7 : litWidth ≤ 7)
    (hall : ∀ i, i < data.length → getByte data i ≤ lzwMaxLit litWidth) :
    lzwWriterNextP data litWidth true = some 0 ∧
      data.length - 0 = data.length := by
  unfold lzwWriterNextP
  have hlen0 : ¬ data.length = 0 := hne
  rw [if_neg hlen0]
  have hne255 : lzwMaxLit litWidth ≠ 255 := lzwMaxLit_ne_255 litWidth h2 h7
  rw [if_neg hne255]
  rw [lzwValidateFrom_all_le data (lzwMaxLit litWidth) hall]
  constructor
  · rfl
  · simp

/-- By contrast, at `litWidth = 8` validation is skipped (`max_lit = 255`),
    so a started writer begins at `p = 0` and processes the whole input. -/
theorem lzwWriterNextP_started_width8 (data : List Nat)
    (hne : data.length ≠ 0) :
    lzwWriterNextP data 8 true = some 0 := by
  unfold lzwWriterNextP
  have hlen0 : ¬ data.length = 0 := hne
  rw [if_neg hlen0]
  have hmax : lzwMaxLit 8 = 255 := lzwMaxLit_eight
  rw [if_pos hmax]
  rfl

theorem lzwWriterNextP_fresh_width8 (data : List Nat)
    (hne : data.length ≠ 0) :
    lzwWriterNextP data 8 false = some 1 := by
  unfold lzwWriterNextP
  have hlen0 : ¬ data.length = 0 := hne
  rw [if_neg hlen0]
  have hmax : lzwMaxLit 8 = 255 := lzwMaxLit_eight
  rw [if_pos hmax]
  rfl

theorem lzwWriterNextP_validation_error (data : List Nat) (litWidth : Nat)
    (hne : data.length ≠ 0) (h2 : 2 ≤ litWidth) (h7 : litWidth ≤ 7)
    (i : Nat) (hi : i < data.length)
    (hbad : getByte data i > lzwMaxLit litWidth) :
    lzwWriterNextP data litWidth true = none := by
  unfold lzwWriterNextP
  have hlen0 : ¬ data.length = 0 := hne
  rw [if_neg hlen0]
  have hne255 : lzwMaxLit litWidth ≠ 255 := lzwMaxLit_ne_255 litWidth h2 h7
  rw [if_neg hne255]
  rw [lzwValidateFrom_none_of_bad data (lzwMaxLit litWidth) i hi hbad]

theorem lzwWriterNextP_empty (data : List Nat) (litWidth : Nat) (started : Bool)
    (h : data.length = 0) : lzwWriterNextP data litWidth started = some 0 := by
  unfold lzwWriterNextP
  rw [if_pos h]


/-! ### LZW code bit packing (`lzw.x:239-259`, `399-407`) -/

/-- Insert `width` bits of `value` into an MSB-first buffer. -/
def lzwMSBInsert (buf count value width : Nat) : Nat × Nat :=
  let mask := (1 <<< width) - 1
  ((buf <<< width) ||| (value &&& mask), count + width)

theorem lzwMSBInsert_bound (buf count value width : Nat) (hbuf : buf < 2 ^ count) :
    (lzwMSBInsert buf count value width).1 <
      2 ^ (lzwMSBInsert buf count value width).2 := by
  unfold lzwMSBInsert
  have hshift : buf <<< width < 2 ^ (count + width) := by
    rw [Nat.shiftLeft_eq, Nat.pow_add]
    exact Nat.mul_lt_mul_of_pos_right hbuf (Nat.two_pow_pos width)
  have hmasklt : (1 <<< width) - 1 < 2 ^ width := by
    rw [Nat.shiftLeft_eq]
    simp
    have := Nat.two_pow_pos width
    omega
  have hv : value &&& ((1 <<< width) - 1) < 2 ^ width :=
    Nat.and_lt_two_pow value hmasklt
  have hvle : value &&& ((1 <<< width) - 1) < 2 ^ (count + width) := by
    apply Nat.lt_of_lt_of_le hv
    exact Nat.pow_le_pow_right (by decide) (by omega)
  exact Nat.or_lt_two_pow hshift hvle

/-- Flush complete bytes from an MSB-first buffer (`lzw_emit_code`, MSB branch). -/
def lzwMSBFlush (out : List Nat) (buf count : Nat) : Nat → List Nat × Nat × Nat
  | 0 => (out, buf, count)
  | fuel + 1 =>
      if 8 ≤ count then
        let shift := count - 8
        let b := (buf >>> shift) &&& 255
        let buf' := if shift = 0 then 0 else buf &&& ((1 <<< shift) - 1)
        lzwMSBFlush (out ++ [b]) buf' shift fuel
      else (out, buf, count)

/-- One `lzw_emit_code` call in MSB order (with enough fuel to drain bytes). -/
def lzwEmitMSB (out : List Nat) (buf count value width : Nat) : List Nat × Nat × Nat :=
  let p := lzwMSBInsert buf count value width
  lzwMSBFlush out p.1 p.2 (p.2 / 8)

/-- Final `lzw_writer_close` padding for MSB order. -/
def lzwMSBAlign (out : List Nat) (buf count : Nat) : List Nat × Nat × Nat :=
  if 0 < count then
    (out ++ [((buf <<< (8 - count)) &&& 255)], 0, 0)
  else
    (out, buf, count)

theorem lzwMSBFlush_spec (out : List Nat) (buf count fuel : Nat)
    (hfuel : fuel = count / 8) (hbuf : buf < 2 ^ count) :
    (lzwMSBFlush out buf count fuel).1.length = out.length + fuel ∧
    (lzwMSBFlush out buf count fuel).2.2 = count % 8 ∧
    (lzwMSBFlush out buf count fuel).2.1 < 2 ^ (count % 8) := by
  induction fuel generalizing out buf count with
  | zero =>
      have hc8 : count < 8 := by
        have hdm := Nat.div_add_mod count 8
        have hm := Nat.mod_lt count (by decide : 0 < 8)
        omega
      unfold lzwMSBFlush
      change out.length = out.length + 0 ∧ count = count % 8 ∧
        buf < 2 ^ (count % 8)
      have hmod : count % 8 = count := Nat.mod_eq_of_lt hc8
      constructor
      · omega
      · constructor
        · exact hmod.symm
        · rwa [hmod]
  | succ fuel ih =>
      have hc8 : 8 ≤ count := by
        have hdm := Nat.div_add_mod count 8
        have hm := Nat.mod_lt count (by decide : 0 < 8)
        omega
      have hdiv : (count - 8) / 8 = count / 8 - 1 := by
        have hc : count = (count - 8) + 1 * 8 := by omega
        have h2 : count / 8 = ((count - 8) + 1 * 8) / 8 :=
          congrArg (fun x => x / 8) hc
        rw [h2, Nat.add_mul_div_right _ _ (by decide : 0 < 8)]
        omega
      have hmod : (count - 8) % 8 = count % 8 := by
        have hc : count = (count - 8) + 8 * 1 := by omega
        have h2 : count % 8 = ((count - 8) + 8 * 1) % 8 :=
          congrArg (fun x => x % 8) hc
        rw [h2, Nat.add_mul_mod_self_left]
      have hfuel' : fuel = (count - 8) / 8 := by omega
      let shift := count - 8
      let b := (buf >>> shift) &&& 255
      let buf' := if shift = 0 then 0 else buf &&& ((1 <<< shift) - 1)
      have hshift : shift = count - 8 := rfl
      have hbuf' : buf' < 2 ^ shift := by
        dsimp only [buf']
        by_cases hs : shift = 0
        · simp [hs]
        · rw [if_neg hs]
          have hmask : (1 <<< shift) - 1 < 2 ^ shift := by
            rw [Nat.shiftLeft_eq]
            simp
            have := Nat.two_pow_pos shift
            omega
          exact Nat.and_lt_two_pow buf hmask
      unfold lzwMSBFlush
      rw [if_pos hc8]
      change
        (lzwMSBFlush (out ++ [b]) buf' shift fuel).1.length =
            out.length + (fuel + 1) ∧
          (lzwMSBFlush (out ++ [b]) buf' shift fuel).2.2 = count % 8 ∧
          (lzwMSBFlush (out ++ [b]) buf' shift fuel).2.1 < 2 ^ (count % 8)
      have hrec := ih (out ++ [b]) buf' shift (by omega) hbuf'
      constructor
      · rw [hrec.1]
        simp [List.length_append]
        omega
      · constructor
        · rw [hrec.2.1]
          exact hmod
        · rw [← hmod]
          exact hrec.2.2

theorem lzwEmitMSB_spec (out : List Nat) (buf count value width : Nat)
    (hbuf : buf < 2 ^ count) :
    (lzwEmitMSB out buf count value width).1.length =
        out.length + (count + width) / 8 ∧
    (lzwEmitMSB out buf count value width).2.2 = (count + width) % 8 ∧
    (lzwEmitMSB out buf count value width).2.1 <
      2 ^ ((count + width) % 8) := by
  unfold lzwEmitMSB
  have hp := lzwMSBInsert_bound buf count value width hbuf
  have hp2 : (lzwMSBInsert buf count value width).2 = count + width := rfl
  have hrec := lzwMSBFlush_spec out (lzwMSBInsert buf count value width).1
    (lzwMSBInsert buf count value width).2
    ((lzwMSBInsert buf count value width).2 / 8) rfl hp
  rwa [hp2] at hrec

/-- LSB packing of the same clear code uses the shared low-bit writer. -/
theorem lzwLSB_clear_example :
    (bwAlign (bwWriteBitsCore bwEmpty (lzwClearCode 8) (lzwInitialWidth 8))).data =
      [0, 1] := by decide

/-- LSB clear+EOI at width 9 and `litWidth=8`: three bytes. -/
theorem lzwLSB_clear_eoi_example :
    (bwAlign (bwWriteBitsCore
      (bwWriteBitsCore bwEmpty (lzwClearCode 8) (lzwInitialWidth 8))
      (lzwEoiCode 8) (lzwInitialWidth 8))).data = [0, 3, 2] := by decide

/-- MSB clear code at width 9 yields `[128]` with one buffered zero bit. -/
theorem lzwMSB_clear_example :
    lzwEmitMSB [] 0 0 (lzwClearCode 8) (lzwInitialWidth 8) = ([128], 0, 1) := by decide

/-- MSB clear+EOI at width 9 yields `[128, 64]` with two buffered bits. -/
theorem lzwMSB_clear_eoi_example :
    lzwEmitMSB (lzwEmitMSB [] 0 0 (lzwClearCode 8) (lzwInitialWidth 8)).1
      (lzwEmitMSB [] 0 0 (lzwClearCode 8) (lzwInitialWidth 8)).2.1
      (lzwEmitMSB [] 0 0 (lzwClearCode 8) (lzwInitialWidth 8)).2.2
      (lzwEoiCode 8) (lzwInitialWidth 8) = ([128, 64], 1, 2) := by decide

/-- MSB alignment after clear+EOI pads the final two bits to `[128,64,64]`. -/
theorem lzwMSB_align_example :
    let st := lzwEmitMSB (lzwEmitMSB [] 0 0 (lzwClearCode 8) (lzwInitialWidth 8)).1
      (lzwEmitMSB [] 0 0 (lzwClearCode 8) (lzwInitialWidth 8)).2.1
      (lzwEmitMSB [] 0 0 (lzwClearCode 8) (lzwInitialWidth 8)).2.2
      (lzwEoiCode 8) (lzwInitialWidth 8)
    lzwMSBAlign st.1 st.2.1 st.2.2 = ([128, 64, 64], 0, 0) := by decide

/-- Initial writer width transitions (`lzw_inc_hi`): width grows at the
    overflow boundary and resets at code 4095 with an error. -/
theorem lzwIncHi_example_grow :
    lzwIncHiModel { litWidth := 8, nextCode := 511, width := 9, overflow := 512 } =
      ({ litWidth := 8, nextCode := 512, width := 10, overflow := 1024 }, true) := by
  decide

theorem lzwIncHi_example_plain :
    lzwIncHiModel { litWidth := 8, nextCode := 510, width := 9, overflow := 512 } =
      ({ litWidth := 8, nextCode := 511, width := 9, overflow := 512 }, true) := by
  decide

theorem lzwIncHi_example_reset :
    lzwIncHiModel { litWidth := 8, nextCode := 4094, width := 12, overflow := 4096 } =
      ({ litWidth := 8, nextCode := 257, width := 9, overflow := 512 }, false) := by
  decide


/-! ### TAR helpers (`tar.x`) -/

/-- `tar_round_block`: round a length up to a multiple of 512. -/
def tarRoundBlock (n : Nat) : Nat :=
  if n % 512 = 0 then n else n + (512 - n % 512)

theorem tarRoundBlock_zero : tarRoundBlock 0 = 0 := by decide
theorem tarRoundBlock_512 : tarRoundBlock 512 = 512 := by decide
theorem tarRoundBlock_513 : tarRoundBlock 513 = 1024 := by decide
theorem tarRoundBlock_1024 : tarRoundBlock 1024 = 1024 := by decide
theorem tarRoundBlock_one : tarRoundBlock 1 = 512 := by decide
theorem tarRoundBlock_511 : tarRoundBlock 511 = 512 := by decide

theorem tarRoundBlock_ge (n : Nat) : n ≤ tarRoundBlock n := by
  unfold tarRoundBlock
  split <;> omega

theorem tarRoundBlock_lt (n : Nat) : tarRoundBlock n < n + 512 := by
  unfold tarRoundBlock
  split
  · omega
  · have hm := Nat.mod_lt n (by decide : 0 < 512)
    omega

theorem tarRoundBlock_mod (n : Nat) : tarRoundBlock n % 512 = 0 := by
  unfold tarRoundBlock
  by_cases h : n % 512 = 0
  · rw [if_pos h, h]
  · rw [if_neg h]
    have hdm := Nat.div_add_mod n 512
    have hm := Nat.mod_lt n (by decide : 0 < 512)
    have hdecomp : n + (512 - n % 512) = 512 * (n / 512 + 1) := by
      rw [Nat.mul_add, Nat.mul_one] at *
      omega
    rw [hdecomp]
    exact Nat.mod_eq_zero_of_dvd ⟨n / 512 + 1, rfl⟩

theorem tarRoundBlock_idem (n : Nat) :
    tarRoundBlock (tarRoundBlock n) = tarRoundBlock n := by
  change (if tarRoundBlock n % 512 = 0 then tarRoundBlock n
      else tarRoundBlock n + (512 - tarRoundBlock n % 512)) = tarRoundBlock n
  rw [tarRoundBlock_mod n]
  simp

/-- Last byte of a list, used for the directory-slash test. -/
def tarLastChar : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      match xs with
      | [] => some x
      | _ => tarLastChar xs

theorem tarLastChar_append (pre : List Nat) (c : Nat) :
    tarLastChar (pre ++ [c]) = some c := by
  induction pre with
  | nil => rfl
  | cons x xs ih =>
      cases xs with
      | nil => rfl
      | cons y ys =>
          simp only [List.cons_append]
          unfold tarLastChar
          simpa [List.cons_append] using ih

def tarNameIsDir (name : List Nat) : Bool :=
  match tarLastChar name with
  | none => false
  | some c => decide (c = 47)

theorem tarNameIsDir_append_slash (pre : List Nat) :
    tarNameIsDir (pre ++ [47]) = true := by
  unfold tarNameIsDir
  rw [tarLastChar_append]
  rfl

theorem tarNameIsDir_append_non_slash (pre : List Nat) (c : Nat) (hc : c ≠ 47) :
    tarNameIsDir (pre ++ [c]) = false := by
  unfold tarNameIsDir
  rw [tarLastChar_append]
  have hdec : decide (c = 47) = false := by
    rw [decide_eq_false_iff_not]; exact hc
  simp [hdec]

theorem tarNameIsDir_empty : tarNameIsDir [] = false := rfl

/-- Typeflag promotion for `TypeRegA` (NUL, code 0): directory names become
    `'5'` (53), otherwise `'0'` (48). Other typeflags are unchanged. -/
def tarPromoteTypeflag (code : Nat) (name : List Nat) : Nat :=
  if code = 0 then (if tarNameIsDir name then 53 else 48) else code

theorem tarPromoteTypeflag_zero_dir (name : List Nat) (h : tarNameIsDir name = true) :
    tarPromoteTypeflag 0 name = 53 := by
  unfold tarPromoteTypeflag
  simp [h]

theorem tarPromoteTypeflag_zero_file (name : List Nat) (h : tarNameIsDir name = false) :
    tarPromoteTypeflag 0 name = 48 := by
  unfold tarPromoteTypeflag
  simp [h]

theorem tarPromoteTypeflag_non_nul (code : Nat) (name : List Nat) (h : code ≠ 0) :
    tarPromoteTypeflag code name = code := by
  unfold tarPromoteTypeflag
  simp [h]

theorem tarPromoteTypeflag_examples :
    tarPromoteTypeflag 0 [100, 105, 114, 47] = 53 ∧
    tarPromoteTypeflag 0 [102, 105, 108, 101] = 48 ∧
    tarPromoteTypeflag 120 [120] = 120 := by decide

/-- TAR format constants and `tar_format_string` (`tar.x:3-6`, `81-93`).
    The source is inconsistent: `TAR_FORMAT_USTAR = 4` while
    `tar_format_ustar()` returns 1; both are printed as "FormatUSTAR". -/
def tarFormatUstarConstant : Nat := 4
def tarFormatUstarFunction : Nat := 1
def tarFormatStringModel (format : Nat) : String :=
  if format = 0 then "FormatUnknown"
  else if format = 3 then "FormatGNU"
  else if format = 2 then "FormatPAX"
  else if format = 4 then "FormatUSTAR"
  else if format = 1 then "FormatUSTAR"
  else "FormatUnknown"

theorem tarFormatUstar_mismatch :
    tarFormatUstarConstant = 4 ∧ tarFormatUstarFunction = 1 ∧
      tarFormatUstarConstant ≠ tarFormatUstarFunction := by decide

theorem tarFormatString_examples :
    tarFormatStringModel 0 = "FormatUnknown" ∧
    tarFormatStringModel 1 = "FormatUSTAR" ∧
    tarFormatStringModel 2 = "FormatPAX" ∧
    tarFormatStringModel 3 = "FormatGNU" ∧
    tarFormatStringModel 4 = "FormatUSTAR" ∧
    tarFormatStringModel 5 = "FormatUnknown" := by decide

/-- `tar_field_string` byte scanner (`tar.x:108-126`) on list bytes:
    drop leading NULs, then take until the next NUL, all within `width`. -/
def tarDropZeros : List Nat → List Nat
  | [] => []
  | b :: bs => if b = 0 then tarDropZeros bs else b :: bs

def tarTakeNonzero : List Nat → List Nat
  | [] => []
  | b :: bs => if b = 0 then [] else b :: tarTakeNonzero bs

def tarFieldChars (data : List Nat) (offset width : Nat) : List Nat :=
  tarTakeNonzero (tarDropZeros ((data.drop offset).take width))

theorem tarDropZeros_length_le (xs : List Nat) : (tarDropZeros xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [tarDropZeros]
  | cons b bs ih =>
      unfold tarDropZeros
      by_cases hb : b = 0
      · simp [hb]; exact Nat.le_succ_of_le ih
      · simp [hb]

theorem tarTakeNonzero_length_le (xs : List Nat) :
    (tarTakeNonzero xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [tarTakeNonzero]
  | cons b bs ih =>
      unfold tarTakeNonzero
      by_cases hb : b = 0
      · simp [hb]
      · simp [hb]; exact ih

theorem tarFieldChars_length (data : List Nat) (offset width : Nat) :
    (tarFieldChars data offset width).length ≤ width := by
  unfold tarFieldChars
  have h1 := tarTakeNonzero_length_le (tarDropZeros ((data.drop offset).take width))
  have h2 := tarDropZeros_length_le ((data.drop offset).take width)
  have h3 : ((data.drop offset).take width).length ≤ width := by
    rw [List.length_take]
    exact Nat.min_le_left _ _
  omega

theorem tarFieldChars_examples :
    tarFieldChars [0, 0, 65, 66, 0, 67] 0 6 = [65, 66] ∧
    tarFieldChars [0, 0, 0] 0 3 = [] ∧
    tarFieldChars [65, 66, 67] 0 2 = [65, 66] ∧
    tarFieldChars [0, 65, 0, 66] 1 4 = [65] ∧
    tarFieldChars [] 0 10 = [] := by decide

/-- `tar_put_string` write loop on a zero-initialized output array. -/
def tarPutStringModel (width : Nat) (text : List Nat) : List Nat :=
  text.take width ++ List.replicate (width - Nat.min width text.length) 0

theorem tarPutStringModel_length (width : Nat) (text : List Nat) :
    (tarPutStringModel width text).length = width := by
  unfold tarPutStringModel
  rw [List.length_append, List.length_take, List.length_replicate]
  exact Nat.add_sub_of_le (Nat.min_le_left _ _)

theorem tarDropZeros_replicate_zero (k : Nat) :
    tarDropZeros (List.replicate k 0) = [] := by
  induction k with
  | zero => rfl
  | succ k ih =>
      rw [List.replicate_succ]
      simp only [tarDropZeros, if_true]
      exact ih

theorem tarTakeNonzero_replicate_zero (k : Nat) :
    tarTakeNonzero (List.replicate k 0) = [] := by
  cases k with
  | zero => rfl
  | succ k =>
      rw [List.replicate_succ]
      simp [tarTakeNonzero]

theorem tarDropZeros_of_all_nonzero (xs : List Nat)
    (h : ∀ b ∈ xs, b ≠ 0) : tarDropZeros xs = xs := by
  induction xs with
  | nil => rfl
  | cons b bs ih =>
      have hb : b ≠ 0 := h b (by simp)
      unfold tarDropZeros
      rw [if_neg hb]

theorem tarTakeNonzero_append_replicate_zero (xs : List Nat) (k : Nat)
    (h : ∀ b ∈ xs, b ≠ 0) :
    tarTakeNonzero (xs ++ List.replicate k 0) = xs := by
  induction xs with
  | nil => simp [tarTakeNonzero_replicate_zero]
  | cons b bs ih =>
      have hb : b ≠ 0 := h b (by simp)
      have hrest : ∀ x ∈ bs, x ≠ 0 := by
        intro x hx; exact h x (by simp [hx])
      simp only [List.cons_append]
      unfold tarTakeNonzero
      rw [if_neg hb]
      rw [ih hrest]

theorem tarDropZeros_append_replicate_zero (xs : List Nat) (k : Nat)
    (h : ∀ b ∈ xs, b ≠ 0) :
    tarDropZeros (xs ++ List.replicate k 0) =
      if xs = [] then [] else xs ++ List.replicate k 0 := by
  cases xs with
  | nil => simp [tarDropZeros_replicate_zero]
  | cons b bs =>
      have hb : b ≠ 0 := h b (by simp)
      simp only [List.cons_append, if_neg (List.cons_ne_nil b bs)]
      unfold tarDropZeros
      rw [if_neg hb]

theorem mem_take_imp (xs : List Nat) (w : Nat) (b : Nat)
    (hb : b ∈ xs.take w) : b ∈ xs := by
  induction xs generalizing w with
  | nil => simp at hb
  | cons x xt ih =>
      cases w with
      | zero => simp at hb
      | succ w =>
          rw [List.take_succ_cons] at hb
          cases hb with
          | head => simp
          | tail _ h => exact List.mem_cons_of_mem x (ih w h)

theorem tarFieldChars_putString (width : Nat) (text : List Nat)
    (hnozero : ∀ b ∈ text, b ≠ 0) :
    tarFieldChars (tarPutStringModel width text) 0 width = text.take width := by
  unfold tarFieldChars
  rw [List.drop_zero]
  have hlen := tarPutStringModel_length width text
  rw [List.take_of_length_le (by omega : (tarPutStringModel width text).length ≤ width)]
  unfold tarPutStringModel
  let k := width - Nat.min width text.length
  have htake : ∀ b ∈ text.take width, b ≠ 0 := by
    intro b hb
    exact hnozero b (mem_take_imp text width b hb)
  have hdrop := tarDropZeros_append_replicate_zero (text.take width) k htake
  rw [hdrop]
  by_cases hnil : text.take width = []
  · simp [hnil, tarTakeNonzero]
  · simp only [hnil, if_false]
    exact tarTakeNonzero_append_replicate_zero (text.take width) k htake

/-- Base-8 digit list produced by `tar_octal_field` (`tar.x:525-542`). -/
def tarOctalDigitsGo : Nat → Nat → List Nat → List Nat
  | 0, _, acc => acc
  | fuel + 1, n, acc =>
      if n = 0 then acc
      else tarOctalDigitsGo fuel (n / 8) ((n % 8) :: acc)

def tarOctalDigits (n : Nat) : List Nat :=
  if n = 0 then [0] else tarOctalDigitsGo n n []

theorem tarOctalDigitsGo_succ (fuel n : Nat) (acc : List Nat) :
    tarOctalDigitsGo (fuel + 1) n acc =
      if n = 0 then acc else tarOctalDigitsGo fuel (n / 8) ((n % 8) :: acc) := rfl

theorem tarOctalDigitsGo_acc_nonempty (fuel n : Nat) (acc : List Nat)
    (h : acc ≠ []) : tarOctalDigitsGo fuel n acc ≠ [] := by
  induction fuel generalizing n acc with
  | zero => simpa [tarOctalDigitsGo] using h
  | succ fuel ih =>
      rw [tarOctalDigitsGo_succ]
      by_cases hn : n = 0
      · rw [if_pos hn]; exact h
      · rw [if_neg hn]
        apply ih
        simp

theorem tarOctalDigits_ne_nil (n : Nat) : tarOctalDigits n ≠ [] := by
  unfold tarOctalDigits
  by_cases hn : n = 0
  · simp [hn]
  · rw [if_neg hn]
    cases n with
    | zero => contradiction
    | succ k =>
        change tarOctalDigitsGo (k + 1) (k + 1) [] ≠ []
        rw [tarOctalDigitsGo_succ]
        rw [if_neg (by omega)]
        apply tarOctalDigitsGo_acc_nonempty
        simp

theorem tarOctalDigitsGo_mem_lt (fuel n : Nat) (acc : List Nat)
    (hacc : ∀ d ∈ acc, d < 8) :
    ∀ d ∈ tarOctalDigitsGo fuel n acc, d < 8 := by
  induction fuel generalizing n acc with
  | zero =>
      simpa [tarOctalDigitsGo] using hacc
  | succ fuel ih =>
      rw [tarOctalDigitsGo_succ]
      by_cases hn : n = 0
      · rw [if_pos hn]; exact hacc
      · rw [if_neg hn]
        apply ih
        intro d hd
        simp only [List.mem_cons] at hd
        cases hd with
        | inl h => rw [h]; exact Nat.mod_lt n (by decide : 0 < 8)
        | inr h => exact hacc d h

theorem tarOctalDigits_mem_lt (n : Nat) :
    ∀ d ∈ tarOctalDigits n, d < 8 := by
  unfold tarOctalDigits
  by_cases hn : n = 0
  · simp [hn]
  · rw [if_neg hn]
    apply tarOctalDigitsGo_mem_lt n n []
    simp

theorem tarOctalDigits_zero : tarOctalDigits 0 = [0] := by decide
theorem tarOctalDigits_8 : tarOctalDigits 8 = [1, 0] := by decide
theorem tarOctalDigits_63 : tarOctalDigits 63 = [7, 7] := by decide
theorem tarOctalDigits_64 : tarOctalDigits 64 = [1, 0, 0] := by decide
theorem tarOctalDigits_8pow8 : tarOctalDigits 16777216 = [1,0,0,0,0,0,0,0,0] := by decide

/-- `strings_pad_left(text, target, pad)` on digit lists. -/
def tarPadLeft (digits : List Nat) (target pad : Nat) : List Nat :=
  List.replicate (target - digits.length) pad ++ digits

theorem tarPadLeft_length (digits : List Nat) (target pad : Nat) :
    (tarPadLeft digits target pad).length = Nat.max target digits.length := by
  unfold tarPadLeft
  rw [List.length_append, List.length_replicate]
  by_cases h : digits.length ≤ target
  · have hmax : Nat.max target digits.length = target := Nat.max_eq_left h
    rw [hmax]
    have hsub : target - digits.length + digits.length = target := by omega
    exact hsub
  · have hlt : target < digits.length := by omega
    have hmax : Nat.max target digits.length = digits.length := Nat.max_eq_right (by omega)
    have hsub : target - digits.length = 0 := by omega
    rw [hmax, hsub]
    simp

/-- ASCII digit bytes `48 + d` corresponding to the character construction in
    `tar_octal_field`. -/
def tarAsciiDigits (ds : List Nat) : List Nat :=
  ds.map (fun d => 48 + d)

theorem tarAsciiDigits_length (ds : List Nat) :
    (tarAsciiDigits ds).length = ds.length := by
  simp [tarAsciiDigits]

theorem tarAsciiDigits_mem (ds : List Nat) :
    ∀ c ∈ tarAsciiDigits ds, ∃ d ∈ ds, c = 48 + d := by
  intro c hc
  unfold tarAsciiDigits at hc
  rw [List.mem_map] at hc
  obtain ⟨d, hd, rfl⟩ := hc
  exact ⟨d, hd, rfl⟩

/-- Maximum value representable in the `width - 1` octal digits of a TAR field. -/
def tarMaxOctal (width : Nat) : Nat :=
  if width = 0 then 0 else 8 ^ (width - 1) - 1

/-- GNU base-256 field written by `tar_put_octal` when the value does not fit
    in the octal digits of the field (`tar.x:563-590`). -/
def tarBase256Field (width value : Nat) : List Nat :=
  (List.range width).map fun i =>
    if i = 0 then
      128 ||| ((value >>> (8 * (width - 1))) &&& 127)
    else
      (value >>> (8 * (width - 1 - i))) &&& 255

theorem tarBase256Field_length (width value : Nat) :
    (tarBase256Field width value).length = width := by
  unfold tarBase256Field
  simp

/-- Octal field text including trailing NUL (`tar_octal_field`), padded with
    ASCII `'0'` (48) to `width - 1` characters; oversized values are clamped to
    the maximum representable octal value before formatting. -/
def tarOctalField (value width : Nat) : List Nat :=
  let clamped := Nat.min value (tarMaxOctal width)
  tarPadLeft (tarAsciiDigits (tarOctalDigits clamped)) (width - 1) 48 ++ [0]

theorem tarOctalField_length (value width : Nat) :
    (tarOctalField value width).length =
      Nat.max (width - 1)
        (tarOctalDigits (Nat.min value (tarMaxOctal width))).length + 1 := by
  unfold tarOctalField
  rw [List.length_append, tarPadLeft_length, tarAsciiDigits_length]
  simp

/-- `tar_put_octal` after the fix: values within the octal field capacity are
    written as the padded octal field, while larger non-negative values use
    base-256; every call writes exactly `width` bytes. -/
def tarPutOctalModel (width value : Nat) : List Nat :=
  if width = 0 then []
  else if value ≤ tarMaxOctal width then
    let field := tarOctalField value width
    field.take width ++ List.replicate (width - Nat.min width field.length) 0
  else
    tarBase256Field width value

theorem tarPutOctalModel_length (width value : Nat) :
    (tarPutOctalModel width value).length = width := by
  unfold tarPutOctalModel
  by_cases hw : width = 0
  · simp [hw]
  · rw [if_neg hw]
    by_cases hle : value ≤ tarMaxOctal width
    · rw [if_pos hle]
      dsimp only
      rw [List.length_append, List.length_take, List.length_replicate]
      exact Nat.add_sub_of_le (Nat.min_le_left _ _)
    · rw [if_neg hle]
      exact tarBase256Field_length width value

theorem tarPutOctalModel_large_uses_base256 (width value : Nat)
    (h : tarMaxOctal width < value) :
    tarPutOctalModel width value = tarBase256Field width value := by
  unfold tarPutOctalModel
  by_cases hw : width = 0
  · simp [hw, tarBase256Field]
  · rw [if_neg hw]
    have hnot : ¬ value ≤ tarMaxOctal width := by omega
    rw [if_neg hnot]

theorem tarOctalField_fits_example :
    tarPutOctalModel 8 7 = [48, 48, 48, 48, 48, 48, 55, 0] ∧
    tarOctalField 7 8 = [48, 48, 48, 48, 48, 48, 55, 0] ∧
    tarOctalField 2097151 8 = [55, 55, 55, 55, 55, 55, 55, 0] := by decide

theorem tarPutOctalModel_base256_8pow8 :
    tarMaxOctal 8 = 2097151 ∧
    tarOctalField 16777216 8 = [55, 55, 55, 55, 55, 55, 55, 0] ∧
    tarPutOctalModel 8 16777216 = [128, 0, 0, 0, 1, 0, 0, 0] := by decide

/-- Digit-list parser used by `parse.integer(text, 8)` (without the 64-bit
    range checks; signs are handled by `parseOctalText`). -/
def octalDigitsGo (acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: cs =>
      if 48 ≤ c ∧ c ≤ 55 then octalDigitsGo (acc * 8 + (c - 48)) cs else none

def parseOctalDigits (ds : List Nat) : Option Nat := octalDigitsGo 0 ds

/-- Signed base-8 parsing matching `parse.integer` on trimmed text:
    optional leading `+`/`-`, then at least one ASCII octal digit. -/
def parseOctalText (text : List Nat) : Option Int :=
  match text with
  | [] => none
  | c :: cs =>
      if c = 43 then
        match cs with
        | [] => none
        | _ =>
            match octalDigitsGo 0 cs with
            | some n => some (Int.ofNat n)
            | none => none
      else if c = 45 then
        match cs with
        | [] => none
        | _ =>
            match octalDigitsGo 0 cs with
            | some n => some (-(Int.ofNat n))
            | none => none
      else
        match octalDigitsGo 0 (c :: cs) with
        | some n => some (Int.ofNat n)
        | none => none

theorem octalDigitsGo_total (acc : Nat) (ds : List Nat)
    (h : ∀ c ∈ ds, 48 ≤ c ∧ c ≤ 55) :
    ∃ n, octalDigitsGo acc ds = some n := by
  induction ds generalizing acc with
  | nil => exact ⟨acc, rfl⟩
  | cons c cs ih =>
      have hc : 48 ≤ c ∧ c ≤ 55 := h c (by simp)
      unfold octalDigitsGo
      rw [if_pos hc]
      exact ih (acc * 8 + (c - 48)) (by intro d hd; exact h d (by simp [hd]))

theorem parseOctalText_digits_some (ds : List Nat) (hne : ds ≠ [])
    (hdig : ∀ c ∈ ds, 48 ≤ c ∧ c ≤ 55) :
    ∃ n, parseOctalText ds = some (Int.ofNat n) := by
  cases ds with
  | nil => contradiction
  | cons c cs =>
      have hc := hdig c (by simp)
      have hc43 : ¬ c = 43 := by omega
      have hc45 : ¬ c = 45 := by omega
      simp only [parseOctalText]
      rw [if_neg hc43, if_neg hc45]
      obtain ⟨n, hn⟩ := octalDigitsGo_total 0 (c :: cs) hdig
      rw [hn]
      exact ⟨n, rfl⟩

theorem octalDigitsGo_none_of_bad (acc : Nat) (ds : List Nat) (c : Nat)
    (hc : c ∈ ds) (hbad : ¬ (48 ≤ c ∧ c ≤ 55)) :
    octalDigitsGo acc ds = none := by
  induction ds generalizing acc with
  | nil => simp at hc
  | cons d dt ih =>
      unfold octalDigitsGo
      by_cases hd : 48 ≤ d ∧ d ≤ 55
      · rw [if_pos hd]
        apply ih (acc * 8 + (d - 48))
        cases hc with
        | head => exact absurd hd hbad
        | tail _ h => exact h
      · rw [if_neg hd]

theorem parseOctalText_reject_bad_first (c : Nat) (cs : List Nat)
    (hbad : ¬ (48 ≤ c ∧ c ≤ 55)) (hc43 : c ≠ 43) (hc45 : c ≠ 45) :
    parseOctalText (c :: cs) = none := by
  simp only [parseOctalText]
  rw [if_neg hc43, if_neg hc45]
  have hnone := octalDigitsGo_none_of_bad 0 (c :: cs) c (by simp) hbad
  rw [hnone]

theorem parseOctalText_examples :
    parseOctalText [] = none ∧
    parseOctalText [43] = none ∧
    parseOctalText [45] = none ∧
    parseOctalText [48] = some 0 ∧
    parseOctalText [49, 48] = some 8 ∧
    parseOctalText [43, 49, 48] = some 8 ∧
    parseOctalText [45, 49, 48] = some (-8) ∧
    parseOctalText [48, 55, 55] = some 63 ∧
    parseOctalText [56] = none ∧
    parseOctalText [65] = none := by decide

/-- Concrete bug witness: `tar_octal_field` at width 8 for `8^8` produces
    nine digits plus NUL; `tar_put_octal` truncates to the first eight bytes
    ("10000000", no NUL), which parses as `8^7 = 2097152`, not `8^8`. -/
theorem tarOctalField_8pow7_clamped :
    tarMaxOctal 8 = 2097151 ∧
    tarOctalField 2097152 8 = [55, 55, 55, 55, 55, 55, 55, 0] ∧
    parseOctalText (tarFieldChars (tarOctalField 2097152 8) 0 8) =
      some (Int.ofNat 2097151) := by decide

theorem tarOctalField_canonical_example :
    parseOctalText (tarFieldChars (tarPutOctalModel 8 7) 0 8) =
      some (Int.ofNat 7) := by
  decide


/-- Mirror of `strings_is_space` code-point predicate on byte values
    (the relevant ASCII/byte range plus the higher Unicode space code points). -/
def tarIsSpaceByte (c : Nat) : Bool :=
  c = 32 || decide (9 ≤ c ∧ c ≤ 13) || c = 133 || c = 160 || c = 5760 ||
  decide (8192 ≤ c ∧ c ≤ 8202) || c = 8232 || c = 8233 || c = 8239 ||
  c = 8287 || c = 12288

def tarTrimStart : List Nat → List Nat
  | [] => []
  | c :: cs => if tarIsSpaceByte c then tarTrimStart cs else c :: cs

/-- `strings_trim` = trim end of trim start. -/
def tarTrim (xs : List Nat) : List Nat :=
  (tarTrimStart (tarTrimStart xs).reverse).reverse

theorem tarTrimStart_length_le (xs : List Nat) :
    (tarTrimStart xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [tarTrimStart]
  | cons c cs ih =>
      unfold tarTrimStart
      by_cases h : tarIsSpaceByte c = true
      · simp [h]; omega
      · simp [h]

theorem tarTrim_length_le (xs : List Nat) : (tarTrim xs).length ≤ xs.length := by
  unfold tarTrim
  have h1 := tarTrimStart_length_le (tarTrimStart xs).reverse
  have h2 := tarTrimStart_length_le xs
  rw [List.length_reverse] at h1
  rw [List.length_reverse]
  omega

theorem tarTrim_examples :
    tarTrim [32, 49, 32] = [49] ∧
    tarTrim [9, 10, 48, 32] = [48] ∧
    tarTrim [] = [] ∧
    tarTrim [32, 32] = [] ∧
    tarTrim [49, 50] = [49, 50] := by decide

/-- Octal (non-base-256) branch of `tar_parse_number`: scan field, trim
    Unicode spaces, empty means 0, otherwise signed base-8 `parse.integer`. -/
def tarParseOctalField (data : List Nat) (offset width : Nat) : Option Int :=
  let chars := tarTrim (tarFieldChars data offset width)
  if chars = [] then some 0 else parseOctalText chars

/-- Base-256 big-endian branch of `tar_parse_number` (`tar.x:141-150`).
    The top bit is stripped from the first byte and interpreted as a positive
    magnitude (no two's-complement sign extension). -/
def tarBase256Loop (data : List Nat) (offset i width acc : Nat) : Nat → Nat
  | 0 => acc
  | fuel + 1 =>
      if i < width then
        tarBase256Loop data offset (i + 1) width
          ((acc <<< 8) ||| getByte data (offset + i)) fuel
      else acc

def tarBase256Value (data : List Nat) (offset width : Nat) : Nat :=
  tarBase256Loop data offset 1 width
    (getByte data offset &&& 127) (width - 1)

theorem tarBase256Loop_bound (data : List Nat) (offset i width acc fuel k : Nat)
    (hacc : acc < 2 ^ k) (hfuel : fuel ≤ width - i) (hi : i ≤ width) :
    tarBase256Loop data offset i width acc fuel < 2 ^ (k + 8 * fuel) := by
  induction fuel generalizing i acc k with
  | zero =>
      unfold tarBase256Loop
      simpa using hacc
  | succ fuel ih =>
      unfold tarBase256Loop
      by_cases hlt : i < width
      · rw [if_pos hlt]
        have hrequal : fuel + 1 ≤ width - i := hfuel
        have hshift : acc <<< 8 < 2 ^ (k + 8) := by
          rw [Nat.shiftLeft_eq, Nat.pow_add]
          exact Nat.mul_lt_mul_of_pos_right hacc (Nat.two_pow_pos 8)
        have hbyte : getByte data (offset + i) < 2 ^ (k + 8) := by
          have hb := getByte_lt data (offset + i)
          have hle : (2 : Nat) ^ 8 ≤ 2 ^ (k + 8) :=
            Nat.pow_le_pow_right (by decide) (by omega)
          have e8 : (2 : Nat) ^ 8 = 256 := by decide
          omega
        have hnew : ((acc <<< 8) ||| getByte data (offset + i)) < 2 ^ (k + 8) :=
          Nat.or_lt_two_pow hshift hbyte
        have hrec := ih (i + 1) ((acc <<< 8) ||| getByte data (offset + i))
          (k + 8) hnew (by omega) (by omega)
        have hexp : k + 8 + 8 * fuel = k + 8 * (fuel + 1) := by omega
        rwa [hexp] at hrec
      · rw [if_neg hlt]
        exact Nat.lt_of_lt_of_le hacc (Nat.pow_le_pow_right (by decide) (by omega))

theorem tarBase256Value_lt (data : List Nat) (offset width : Nat)
    (hwidth : 1 ≤ width) :
    tarBase256Value data offset width < 2 ^ (7 + 8 * (width - 1)) := by
  unfold tarBase256Value
  have hacc : (getByte data offset &&& 127) < 2 ^ 7 := by
    have hmask : (127 : Nat) = 2 ^ 7 - 1 := by decide
    rw [hmask, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (by decide)
  exact tarBase256Loop_bound data offset 1 width (getByte data offset &&& 127)
    (width - 1) 7 hacc (by omega) (by omega)

theorem tarBase256_examples :
    tarBase256Value [128, 0, 0, 0] 0 4 = 0 ∧
    tarBase256Value [129, 0, 0, 1] 0 4 = 16777217 ∧
    tarBase256Value [255, 255, 255, 255] 0 4 = 2147483647 ∧
    tarBase256Value [255] 0 0 = 127 := by decide

/-- Model of `tar_parse_number` (`tar.x:139-160`): high-bit-set first byte
    selects base-256; otherwise octal field parsing. -/
def tarParseNumberModel (data : List Nat) (offset width : Nat) : Option Int :=
  let first := getByte data offset
  if (first &&& 128) ≠ 0 then
    some (Int.ofNat (tarBase256Value data offset width))
  else
    tarParseOctalField data offset width

theorem tarParseNumber_examples :
    tarParseNumberModel [48, 49, 48, 0] 0 4 = some 8 ∧
    tarParseNumberModel [43, 49, 48, 0] 0 4 = some 8 ∧
    tarParseNumberModel [45, 49, 48, 0] 0 4 = some (-8) ∧
    tarParseNumberModel [48, 48, 48, 0] 0 4 = some 0 ∧
    tarParseNumberModel [0, 0, 0, 0] 0 4 = some 0 ∧
    tarParseNumberModel [32, 49, 48, 0] 0 4 = some 8 ∧
    tarParseNumberModel [56, 0] 0 2 = none ∧
    tarParseNumberModel [65, 0] 0 2 = none ∧
    tarParseNumberModel [129, 0, 0, 1] 0 4 = some 16777217 ∧
    tarParseNumberModel [255, 255, 255, 255] 0 4 = some 2147483647 := by decide

theorem tarPutOctalModel_base256_parse_roundtrip :
    tarParseNumberModel (tarPutOctalModel 8 16777216) 0 8 =
      some (Int.ofNat 16777216) ∧
    tarParseNumberModel (tarPutOctalModel 12 8589934592) 0 12 =
      some (Int.ofNat 8589934592) := by decide

/-- The TAR header checksum byte loop (`tar_header_from_block`, `tar.x:258-266`):
    bytes at offsets 148..155 count as ASCII space (32). -/
def tarChecksumByte (block : List Nat) (i : Nat) : Nat :=
  if 148 ≤ i ∧ i < 156 then 32 else getByte block i

theorem tarChecksumByte_inside (block : List Nat) (i : Nat)
    (h1 : 148 ≤ i) (h2 : i < 156) : tarChecksumByte block i = 32 := by
  unfold tarChecksumByte
  simp [h1, h2]

theorem tarChecksumByte_outside (block : List Nat) (i : Nat)
    (h : ¬ (148 ≤ i ∧ i < 156)) : tarChecksumByte block i = getByte block i := by
  unfold tarChecksumByte
  simp [h]

theorem tarChecksumByte_le (block : List Nat) (i : Nat) :
    tarChecksumByte block i ≤ 255 := by
  unfold tarChecksumByte
  split
  · omega
  · have := getByte_lt block i; omega

def tarChecksumLoop (block : List Nat) (i : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => tarChecksumByte block i + tarChecksumLoop block (i + 1) n

def tarHeaderChecksum (block : List Nat) : Nat :=
  tarChecksumLoop block 0 512

theorem tarChecksumLoop_le (block : List Nat) (i n : Nat) :
    tarChecksumLoop block i n ≤ n * 255 := by
  induction n generalizing i with
  | zero => simp [tarChecksumLoop]
  | succ n ih =>
      unfold tarChecksumLoop
      have hb := tarChecksumByte_le block i
      have hrec := ih (i + 1)
      rw [Nat.succ_mul]
      omega

theorem tarHeaderChecksum_le (block : List Nat) :
    tarHeaderChecksum block ≤ 512 * 255 := by
  unfold tarHeaderChecksum
  exact tarChecksumLoop_le block 0 512

theorem tarHeaderChecksum_le_numeric (block : List Nat) :
    tarHeaderChecksum block ≤ 130560 := by
  have h := tarHeaderChecksum_le block
  have e : 512 * 255 = 130560 := by decide
  rwa [e] at h

theorem tarHeaderChecksum_zero_block :
    tarHeaderChecksum (List.replicate 512 0) = 256 := by decide

theorem tarHeaderChecksum_first_byte :
    tarHeaderChecksum (65 :: List.replicate 511 0) = 321 := by decide

/-- PAX record lookup by key (`tar_pax_get`, `tar.x:226-235`). -/
def tarPaxGet (records : List (List Nat × List Nat)) (key : List Nat) :
    Option (List Nat) :=
  match records with
  | [] => none
  | (k, v) :: rest => if k = key then some v else tarPaxGet rest key

theorem tarPaxGet_empty (key : List Nat) : tarPaxGet [] key = none := rfl

theorem tarPaxGet_head (key val : List Nat)
    (rest : List (List Nat × List Nat)) :
    tarPaxGet ((key, val) :: rest) key = some val := by
  unfold tarPaxGet
  simp

theorem tarPaxGet_head_miss (k v key : List Nat)
    (rest : List (List Nat × List Nat)) (hk : k ≠ key) :
    tarPaxGet ((k, v) :: rest) key = tarPaxGet rest key := by
  cases rest with
  | nil => simp [tarPaxGet, hk]
  | cons rec rs =>
      obtain ⟨k2, v2⟩ := rec
      simp [tarPaxGet, hk]

theorem tarPaxGet_sound (records : List (List Nat × List Nat)) (key val : List Nat)
    (h : tarPaxGet records key = some val) :
    ∃ k, (k, val) ∈ records ∧ k = key := by
  induction records with
  | nil => simp [tarPaxGet] at h
  | cons rec rest ih =>
      obtain ⟨k, v⟩ := rec
      unfold tarPaxGet at h
      by_cases hk : k = key
      · rw [if_pos hk] at h
        injection h with hv
        subst hv
        exact ⟨k, by simp, hk⟩
      · rw [if_neg hk] at h
        obtain ⟨k', hmem, hk'⟩ := ih h
        exact ⟨k', by simp [hmem], hk'⟩

theorem tarPaxGet_examples :
    tarPaxGet [([107], [1181]), ([107], [1182])] [107] = some [1181] ∧
    tarPaxGet [([107], [1181]), ([115], [1183])] [115] = some [1183] ∧
    tarPaxGet [([107], [1181])] [112] = none ∧
    tarPaxGet [] [107] = none := by decide

/-- `tar_writer_write_header` (`tar.x:634-645`): reject closed writers and
    negative sizes; otherwise succeed with 0. -/
def tarWriterWriteHeaderResult (closed : Bool) (size : Int) : Option Nat :=
  if closed then none
  else if size < 0 then none
  else some 0

theorem tarWriterWriteHeader_reject_closed (size : Int) :
    tarWriterWriteHeaderResult true size = none := by
  unfold tarWriterWriteHeaderResult; simp

theorem tarWriterWriteHeader_reject_negative (size : Int) (h : size < 0) :
    tarWriterWriteHeaderResult false size = none := by
  unfold tarWriterWriteHeaderResult
  simp [h]

theorem tarWriterWriteHeader_accept (size : Int) (h : ¬ size < 0) :
    tarWriterWriteHeaderResult false size = some 0 := by
  unfold tarWriterWriteHeaderResult
  have h' : ¬ size < 0 := h
  simp [h']

theorem tarWriterWriteHeader_examples :
    tarWriterWriteHeaderResult false 0 = some 0 ∧
    tarWriterWriteHeaderResult false 100 = some 0 ∧
    tarWriterWriteHeaderResult false (-1) = none ∧
    tarWriterWriteHeaderResult true 0 = none := by decide

/-- `tar_writer_write` (`tar.x:647-661`): error when closed, no open header,
    or when current + added bytes exceed the header's declared size. -/
def tarWriterWriteResult (closed hasOpen : Bool) (cur added : Nat) (headerSize : Int) :
    Option Nat :=
  if closed then none
  else if hasOpen then
    if Int.ofNat (cur + added) > headerSize then none else some 0
  else none

theorem tarWriterWriteResult_reject_closed (hasOpen : Bool) (cur added : Nat)
    (headerSize : Int) :
    tarWriterWriteResult true hasOpen cur added headerSize = none := by
  unfold tarWriterWriteResult; simp

theorem tarWriterWriteResult_reject_no_header (cur added : Nat) (headerSize : Int) :
    tarWriterWriteResult false false cur added headerSize = none := by
  unfold tarWriterWriteResult; simp

theorem tarWriterWriteResult_reject_too_long (cur added : Nat) (headerSize : Int)
    (h : Int.ofNat (cur + added) > headerSize) :
    tarWriterWriteResult false true cur added headerSize = none := by
  unfold tarWriterWriteResult
  change (if Int.ofNat (cur + added) > headerSize then none else some 0) = none
  rw [if_pos h]

theorem tarWriterWriteResult_accept (cur added : Nat) (headerSize : Int)
    (h : ¬ Int.ofNat (cur + added) > headerSize) :
    tarWriterWriteResult false true cur added headerSize = some 0 := by
  unfold tarWriterWriteResult
  change (if Int.ofNat (cur + added) > headerSize then none else some 0) = some 0
  rw [if_neg h]

theorem tarWriterWriteResult_examples :
    tarWriterWriteResult false true 2 1 3 = some 0 ∧
    tarWriterWriteResult false true 2 2 3 = none ∧
    tarWriterWriteResult false true 0 0 (-1) = none ∧
    tarWriterWriteResult true true 0 1 10 = none ∧
    tarWriterWriteResult false false 0 1 10 = none := by decide

/-- `tar_writer_close` pads each entry using `round_block(actual written length)`
    after the fix (`tar.x:693-716`). -/
def tarClosePadCount (size : Nat) : Nat :=
  tarRoundBlock size - size

theorem tarCloseEntryLength_complete (size : Nat) :
    size + tarClosePadCount size = tarRoundBlock size := by
  unfold tarClosePadCount
  have h := tarRoundBlock_ge size
  omega

theorem tarCloseEntryLength_pads_written (written : Nat) :
    written + tarClosePadCount written = tarRoundBlock written := by
  unfold tarClosePadCount
  have h := tarRoundBlock_ge written
  omega

theorem tarCloseEntryLength_partial_example :
    2 + tarClosePadCount 2 = 512 ∧
    0 + tarClosePadCount 0 = 0 ∧
    512 + tarClosePadCount 512 = 512 := by decide


/-! ### ZIP helpers (`zip.x`) -/

/-- Safe byte read matching `zip_u8` (`zip.x:81-84`). -/
def zipU8 (data : List Nat) (offset : Nat) : Nat := getByte data offset

/-- Little-endian `zip_u16` / `zip_u32` readers (`zip.x:86-92`). -/
def zipU16 (data : List Nat) (offset : Nat) : Nat := readU16LE data offset
def zipU32 (data : List Nat) (offset : Nat) : Nat := readU32LEAt data offset

theorem zipU16_example : zipU16 [80, 75, 3, 4] 0 = 0x4b50 := by decide
theorem zipU32_example : zipU32 [80, 75, 3, 4] 0 = 0x04034b50 := by decide
theorem zipU8_out_of_range : zipU8 [1, 2] 5 = 0 := by decide
theorem zipU16_out_of_range : zipU16 [1, 2] 5 = 0 := by decide
theorem zipU32_out_of_range : zipU32 [1, 2] 5 = 0 := by decide

def u16LEBytes (v : Nat) : List Nat :=
  [v &&& 255, (v >>> 8) &&& 255]

def zipAppendU16 (out : List Nat) (v : Nat) : List Nat := out ++ u16LEBytes v
def zipAppendU32 (out : List Nat) (v : Nat) : List Nat := appendU32LE out v

theorem zipAppendU16_length (out : List Nat) (v : Nat) :
    (zipAppendU16 out v).length = out.length + 2 := by
  simp [zipAppendU16, u16LEBytes]

theorem zipAppendU32_length (out : List Nat) (v : Nat) :
    (zipAppendU32 out v).length = out.length + 4 := by
  simp [zipAppendU32, appendU32LE_length]

theorem zipU16_u16LEBytes_zero (v : Nat) (h : v < 65536) :
    zipU16 (u16LEBytes v) 0 = v := by
  unfold zipU16 readU16LE u16LEBytes
  have h0 : getByte [v &&& 255, (v >>> 8) &&& 255] 0 = v &&& 255 := by
    simp [getByte, and255_idem]
  have h1 : getByte [v &&& 255, (v >>> 8) &&& 255] 1 = (v >>> 8) &&& 255 := by
    simp [getByte, and255_idem]
  rw [h0, h1]
  exact byte_decomp16 v h

theorem zipU16_append_roundtrip (out : List Nat) (v : Nat) (h : v < 65536) :
    zipU16 (zipAppendU16 out v) out.length = v := by
  unfold zipU16 zipAppendU16
  have h0 : getByte (out ++ u16LEBytes v) out.length = getByte (u16LEBytes v) 0 := by
    simpa using getByte_append_at out (u16LEBytes v) 0
  have h1 : getByte (out ++ u16LEBytes v) (out.length + 1) =
      getByte (u16LEBytes v) 1 := getByte_append_at out (u16LEBytes v) 1
  unfold readU16LE
  rw [h0, h1]
  exact zipU16_u16LEBytes_zero v h

theorem zipU32_append_roundtrip (out : List Nat) (v : Nat) :
    zipU32 (zipAppendU32 out v) out.length = v % 4294967296 := by
  exact readU32LEAt_append_u32LE out v

/-- Decimal digit bytes used by DOS timestamp formatting/parsing. -/
def zipDecDigitsGo : Nat → Nat → List Nat → List Nat
  | 0, _, acc => acc
  | fuel + 1, n, acc =>
      if n = 0 then acc
      else zipDecDigitsGo fuel (n / 10) ((48 + n % 10) :: acc)

def zipDecDigits (n : Nat) : List Nat :=
  if n = 0 then [48] else zipDecDigitsGo n n []

def zipPadLeft2 (n : Nat) : List Nat :=
  let ds := zipDecDigits n
  if ds.length ≤ 2 then List.replicate (2 - ds.length) 48 ++ ds else ds

def zipDecDigitsVal (acc : Nat) : List Nat → Nat
  | [] => acc
  | c :: cs => zipDecDigitsVal (acc * 10 + (c - 48)) cs

def zipDecAt (text : List Nat) (off len : Nat) : Nat :=
  zipDecDigitsVal 0 ((text.drop off).take len)

/-- Extract DOS date/time fields (`zip_dos_time_string`, `zip.x:189-197`). -/
def zipDosYear (date : Nat) : Nat := 1980 + ((date >>> 9) &&& 127)
def zipDosMonth (date : Nat) : Nat := (date >>> 5) &&& 15
def zipDosDay (date : Nat) : Nat := date &&& 31
def zipDosHour (time : Nat) : Nat := (time >>> 11) &&& 31
def zipDosMinute (time : Nat) : Nat := (time >>> 5) &&& 63
def zipDosSecond (time : Nat) : Nat := (time &&& 31) * 2

/-- Model of `zip_dos_time_string` as list of byte/ASCII codes. -/
def zipDosTimeStringModel (date time : Nat) : List Nat :=
  zipDecDigits (zipDosYear date) ++ [45] ++
  zipPadLeft2 (zipDosMonth date) ++ [45] ++
  zipPadLeft2 (zipDosDay date) ++ [32] ++
  zipPadLeft2 (zipDosHour time) ++ [58] ++
  zipPadLeft2 (zipDosMinute time) ++ [58] ++
  zipPadLeft2 (zipDosSecond time)

def zipDosDigitPositions : List Nat :=
  [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18]

def zipDosTextShapeOK (text : List Nat) : Bool :=
  decide (text.length = 19) &&
  decide (getByte text 4 = 45) &&
  decide (getByte text 7 = 45) &&
  decide (getByte text 10 = 32) &&
  decide (getByte text 13 = 58) &&
  decide (getByte text 16 = 58) &&
  zipDosDigitPositions.all (fun i =>
    let c := getByte text i
    decide (48 ≤ c ∧ c ≤ 57))

/-- Model of `zip_parse_dos_time_text` (`zip.x:495-529`), returning
    `(dos_time, dos_date)` or `(0, 0)` on malformed/out-of-range input. -/
def zipIsLeapYear (year : Nat) : Bool :=
  decide (year % 4 = 0 ∧ year % 100 ≠ 0) || decide (year % 400 = 0)

def zipMaxDay (year month : Nat) : Nat :=
  let base :=
    if month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11 then 30 else 31
  if month = 2 then
    if zipIsLeapYear year then 29 else 28
  else base

/-- Model of `zip_parse_dos_time_text` after the fix (`zip.x:499-541`): also
    validates calendar days per month (with leap years) and rejects odd seconds
    that DOS time cannot represent. -/
def zipParseDosTimeTextModel (text : List Nat) : Nat × Nat :=
  if zipDosTextShapeOK text then
    let year := zipDecAt text 0 4
    let month := zipDecAt text 5 2
    let day := zipDecAt text 8 2
    let hour := zipDecAt text 11 2
    let minute := zipDecAt text 14 2
    let second := zipDecAt text 17 2
    if year < 1980 ∨ 2107 < year ∨ month < 1 ∨ 12 < month ∨
        day < 1 ∨ day > zipMaxDay year month then
      (0, 0)
    else if 23 < hour ∨ 59 < minute ∨ 59 < second ∨ second % 2 ≠ 0 then
      (0, 0)
    else
      (((hour <<< 11) ||| (minute <<< 5) ||| (second / 2)),
       (((year - 1980) <<< 9) ||| (month <<< 5) ||| day))
  else (0, 0)

theorem zipAndMask_lt (x n : Nat) : x &&& (2 ^ n - 1) < 2 ^ n := by
  rw [Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos n)

theorem zipDosFields_bounds (date time : Nat) :
    1980 ≤ zipDosYear date ∧ zipDosYear date ≤ 2107 ∧
    zipDosMonth date < 16 ∧ zipDosDay date < 32 ∧
    zipDosHour time < 32 ∧ zipDosMinute time < 64 ∧
    zipDosSecond time < 64 := by
  have h7 : (date >>> 9) &&& 127 < 128 := by
    simpa using zipAndMask_lt (date >>> 9) 7
  have h4 : (date >>> 5) &&& 15 < 16 := by
    simpa using zipAndMask_lt (date >>> 5) 4
  have h5 : date &&& 31 < 32 := by
    simpa using zipAndMask_lt date 5
  have hh : (time >>> 11) &&& 31 < 32 := by
    simpa using zipAndMask_lt (time >>> 11) 5
  have hm : (time >>> 5) &&& 63 < 64 := by
    simpa using zipAndMask_lt (time >>> 5) 6
  have hs : time &&& 31 < 32 := by
    simpa using zipAndMask_lt time 5
  unfold zipDosYear zipDosMonth zipDosDay zipDosHour zipDosMinute zipDosSecond
  omega

theorem zipDosTimeText_wrong_length (text : List Nat) (h : text.length ≠ 19) :
    zipParseDosTimeTextModel text = (0, 0) := by
  unfold zipParseDosTimeTextModel zipDosTextShapeOK
  have hd : decide (text.length = 19) = false := by
    rw [decide_eq_false_iff_not]; exact h
  simp [hd]

theorem zipDosTimeText_bad_separator (text : List Nat) (h : text.length = 19)
    (hsep : getByte text 4 ≠ 45) :
    zipParseDosTimeTextModel text = (0, 0) := by
  unfold zipParseDosTimeTextModel zipDosTextShapeOK
  simp [h, hsep]

theorem zipDosTimeText_reject_examples :
    zipParseDosTimeTextModel [49,57,55,57,45,48,49,45,48,49,32,48,48,58,48,48,58,48,48] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,49,51,45,48,49,32,48,48,58,48,48,58,48,48] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,51,50,32,48,48,58,48,48,58,48,48] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,50,57,32,50,52,58,48,48,58,48,48] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,50,57,32,49,50,58,54,48,58,48,48] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,50,57,32,49,50,58,51,52,58,54,48] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,47,48,50,47,50,57,32,49,50,58,51,52,58,53,54] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,50,57] = (0,0) := by decide

theorem zipDosTimeText_valid_examples :
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,50,57,32,49,50,58,51,52,58,53,54] =
      (25692, 22621) ∧
    zipParseDosTimeTextModel [49,57,56,48,45,48,49,45,48,49,32,48,48,58,48,48,58,48,48] =
      (0, 33) := by decide

theorem zipDosTimeString_examples :
    zipDosTimeStringModel 22621 25692 =
      [50,48,50,52,45,48,50,45,50,57,32,49,50,58,51,52,58,53,54] ∧
    zipDosTimeStringModel 33 0 =
      [49,57,56,48,45,48,49,45,48,49,32,48,48,58,48,48,58,48,48] ∧
    zipDosTimeStringModel 0 0 =
      [49,57,56,48,45,48,48,45,48,48,32,48,48,58,48,48,58,48,48] := by decide

/-- Odd seconds are rejected by the fixed parser (DOS time has 2-second
    resolution); the even second `:58` is accepted. -/
theorem zipDosTimeText_rejects_odd_second :
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,50,57,32,49,50,58,51,52,58,53,57] =
      (0, 0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,50,57,32,49,50,58,51,52,58,53,56] =
      (25693, 22621) := by decide

/-- Day 31 is rejected for February (fixed calendar validation). -/
theorem zipDosTimeText_rejects_feb31 :
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,51,49,32,48,48,58,48,48,58,48,48] =
      (0, 0) := by decide

theorem zipDosTimeText_reject_calendar_examples :
    zipParseDosTimeTextModel [50,48,50,52,45,48,50,45,51,48,32,49,50,58,51,52,58,53,54] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,51,45,48,50,45,50,57,32,49,50,58,51,52,58,53,54] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,50,52,45,48,52,45,51,49,32,49,50,58,51,52,58,53,54] = (0,0) ∧
    zipParseDosTimeTextModel [50,49,48,48,45,48,50,45,50,57,32,48,48,58,48,48,58,48,48] = (0,0) ∧
    zipParseDosTimeTextModel [50,48,48,48,45,48,50,45,50,57,32,48,48,58,48,48,58,48,48] =
      (0, 10333) := by decide

/-- EOCD scanner (`zip_find_eocd`, `zip.x:116-133`). -/
def zipFindEocdFrom (data : List Nat) (i lowest : Nat) : Nat → Int
  | 0 => -1
  | fuel + 1 =>
      if lowest ≤ i then
        if readU32LEAt data i = 0x06054b50 then
          let commentLen := readU16LE data (i + 20)
          if i + 22 + commentLen ≤ data.length then Int.ofNat i
          else zipFindEocdFrom data (i - 1) lowest fuel
        else zipFindEocdFrom data (i - 1) lowest fuel
      else -1

def zipFindEocdModel (data : List Nat) : Int :=
  let total := data.length
  if total < 22 then -1
  else
    let start := total - 22
    let lowest := if 65535 < start then start - 65535 else 0
    zipFindEocdFrom data start lowest (start - lowest + 1)

theorem zipFindEocdFrom_sound (data : List Nat) (i lowest fuel res : Nat)
    (h : zipFindEocdFrom data i lowest fuel = Int.ofNat res) :
    readU32LEAt data res = 0x06054b50 ∧
      res + 22 + readU16LE data (res + 20) ≤ data.length := by
  induction fuel generalizing i with
  | zero => simp [zipFindEocdFrom] at h
  | succ fuel ih =>
      unfold zipFindEocdFrom at h
      by_cases hle : lowest ≤ i
      · rw [if_pos hle] at h
        by_cases hsig : readU32LEAt data i = 0x06054b50
        · rw [if_pos hsig] at h
          by_cases hfit : i + 22 + readU16LE data (i + 20) ≤ data.length
          · rw [if_pos hfit] at h
            have hri : res = i := by
              have := Int.ofNat.inj h
              omega
            subst hri
            exact ⟨hsig, hfit⟩
          · rw [if_neg hfit] at h
            exact ih (i - 1) h
        · rw [if_neg hsig] at h
          exact ih (i - 1) h
      · rw [if_neg hle] at h
        simp at h

theorem zipFindEocdModel_sound (data : List Nat) (res : Nat)
    (h : zipFindEocdModel data = Int.ofNat res) :
    readU32LEAt data res = 0x06054b50 ∧
      res + 22 + readU16LE data (res + 20) ≤ data.length := by
  unfold zipFindEocdModel at h
  by_cases hlen : data.length < 22
  · simp [hlen] at h
  · rw [if_neg hlen] at h
    exact zipFindEocdFrom_sound data _ _ _ res h

theorem zipFindEocdModel_short (data : List Nat) (h : data.length < 22) :
    zipFindEocdModel data = -1 := by
  unfold zipFindEocdModel
  simp [h]

theorem zipFindEocd_examples :
    zipFindEocdModel ([80,75,5,6] ++ List.replicate 18 0) = 0 ∧
    zipFindEocdModel ([80,75,5,6] ++ List.replicate 16 0 ++ [3,0] ++ [65,66,67]) = 0 ∧
    zipFindEocdModel ([80,75,5,6] ++ List.replicate 16 0 ++ [1,0]) = -1 ∧
    zipFindEocdModel (List.replicate 22 0) = -1 ∧
    zipFindEocdModel (List.replicate 10 0) = -1 := by decide

/-- Safe text slice `zip_text` (`zip.x:106-114`). -/
def zipTextModel (data : List Nat) (offset length : Nat) : List Nat :=
  if offset + length ≤ data.length then
    sliceRange data offset (offset + length)
  else []

theorem zipTextModel_length_le (data : List Nat) (offset length : Nat) :
    (zipTextModel data offset length).length ≤ length := by
  unfold zipTextModel
  split
  · have h := sliceRange_length data offset (offset + length)
    omega
  · simp

theorem zipTextModel_out_of_range (data : List Nat) (offset length : Nat)
    (h : ¬ offset + length ≤ data.length) :
    zipTextModel data offset length = [] := by
  unfold zipTextModel
  rw [if_neg h]

theorem zipTextModel_examples :
    zipTextModel [65,66,67,68] 1 2 = [66,67] ∧
    zipTextModel [65,66,67,68] 1 5 = [] ∧
    zipTextModel [65,66] 0 0 = [] := by decide

/-- Acceptance conditions of `zip_parse_file` (`zip.x:135-187`) as a boolean
    model (central directory entry at `entry_offset`, local header, data). -/
def zipParseFileAccepted (data : List Nat) (entry_offset : Nat) : Bool :=
  let total := data.length
  decide (entry_offset + 46 ≤ total) &&
  decide (readU32LEAt data entry_offset = 0x02014b50) &&
  let name_len := readU16LE data (entry_offset + 28)
  let extra_len := readU16LE data (entry_offset + 30)
  let comment_len := readU16LE data (entry_offset + 32)
  let comp_size := readU32LEAt data (entry_offset + 20)
  let local_offset := readU32LEAt data (entry_offset + 42)
  let name_offset := entry_offset + 46
  let extra_offset := name_offset + name_len
  let comment_offset := extra_offset + extra_len
  decide (comment_offset + comment_len ≤ total) &&
  decide (local_offset + 30 ≤ total) &&
  decide (readU32LEAt data local_offset = 0x04034b50) &&
  let local_name_len := readU16LE data (local_offset + 26)
  let local_extra_len := readU16LE data (local_offset + 28)
  let data_offset := local_offset + 30 + local_name_len + local_extra_len
  decide (data_offset + comp_size ≤ total)

theorem zipParseFileAccepted_reject_range (data : List Nat) (off : Nat)
    (h : ¬ off + 46 ≤ data.length) :
    zipParseFileAccepted data off = false := by
  unfold zipParseFileAccepted
  have hd : decide (off + 46 ≤ data.length) = false := by
    rw [decide_eq_false_iff_not]; exact h
  simp [hd]

theorem zipParseFileAccepted_reject_magic (data : List Nat) (off : Nat)
    (h : readU32LEAt data off ≠ 0x02014b50) :
    zipParseFileAccepted data off = false := by
  unfold zipParseFileAccepted
  have hd : decide (readU32LEAt data off = 0x02014b50) = false := by
    rw [decide_eq_false_iff_not]; exact h
  by_cases hrange : off + 46 ≤ data.length
  · have h1 : decide (off + 46 ≤ data.length) = true := by
      rw [decide_eq_true_eq]; exact hrange
    simp [h1, hd]
  · exact zipParseFileAccepted_reject_range data off hrange

/-- A minimal 76-byte ZIP (empty stored entry named "" at offset 0), used to
    exercise all acceptance branches of `zipParseFileAccepted`. -/
def zipMinimalEntryBytes : List Nat :=
  ([80,75,1,2] ++ List.replicate 38 0 ++ [46,0,0,0]) ++
  ([80,75,3,4] ++ List.replicate 26 0)

theorem zipParseFileAccepted_accepts_minimal :
    zipParseFileAccepted zipMinimalEntryBytes 0 = true := by decide

theorem zipParseFileAccepted_reject_examples :
    zipParseFileAccepted zipMinimalEntryBytes 1 = false ∧
    zipParseFileAccepted ([80,75,1,2] ++ List.replicate 41 0) 0 = false ∧
    zipParseFileAccepted
      (([81,75,1,2] ++ List.replicate 38 0 ++ [46,0,0,0]) ++
        ([80,75,3,4] ++ List.replicate 26 0)) 0 = false ∧
    zipParseFileAccepted
      (([80,75,1,2] ++ List.replicate 38 0 ++ [46,0,0,0]) ++
        ([81,75,3,4] ++ List.replicate 26 0)) 0 = false ∧
    zipParseFileAccepted
      (([80,75,1,2] ++ List.replicate 16 0 ++ [1] ++ List.replicate 21 0 ++ [46,0,0,0]) ++
        ([80,75,3,4] ++ List.replicate 26 0)) 0 = false ∧
    zipParseFileAccepted
      (([80,75,1,2] ++ List.replicate 38 0 ++ [46,0,0,0]) ++
        ([80,75,3,4] ++ List.replicate 25 0)) 0 = false := by decide

/-- Decode verification logic of `zip_decode_entry` (`zip.x:244-267`),
    parameterized over inflate and CRC-32 (those are formalized elsewhere /
    in this file's checksum section). -/
def zipDecodeEntryModel (inflate : List Nat → Option (List Nat))
    (crc32 : List Nat → Nat) (compressed : List Nat)
    (flags method crc uncompressedSize : Nat) : Option (List Nat) :=
  if (flags &&& 33) ≠ 0 then none
  else
    let rawOpt :=
      if method = 0 then some compressed
      else if method = 8 then inflate compressed
      else none
    match rawOpt with
    | none => none
    | some raw =>
        if raw.length ≠ uncompressedSize then none
        else if crc32 raw ≠ crc then none
        else some raw

theorem zipDecodeEntry_reject_encrypted (inflate crc32 compressed flags method crc size)
    (h : (flags &&& 33) ≠ 0) :
    zipDecodeEntryModel inflate crc32 compressed flags method crc size = none := by
  unfold zipDecodeEntryModel
  rw [if_pos h]

theorem zipDecodeEntry_reject_method (inflate crc32 compressed flags method crc size)
    (hflag : (flags &&& 33) = 0) (h0 : method ≠ 0) (h8 : method ≠ 8) :
    zipDecodeEntryModel inflate crc32 compressed flags method crc size = none := by
  unfold zipDecodeEntryModel
  have hfn : ¬ (flags &&& 33) ≠ 0 := by omega
  rw [if_neg hfn]
  have h0' : ¬ method = 0 := h0
  have h8' : ¬ method = 8 := h8
  simp [h0', h8']

theorem zipDecodeEntry_accept_store (inflate crc32 compressed flags crc size)
    (hflag : (flags &&& 33) = 0) (hsize : compressed.length = size)
    (hcrc : crc32 compressed = crc) :
    zipDecodeEntryModel inflate crc32 compressed flags 0 crc size = some compressed := by
  unfold zipDecodeEntryModel
  have hfn : ¬ (flags &&& 33) ≠ 0 := by omega
  rw [if_neg hfn]
  simp [hsize, hcrc]

theorem zipDecodeEntry_reject_size_store (inflate crc32 compressed flags crc size)
    (hflag : (flags &&& 33) = 0) (hsize : compressed.length ≠ size) :
    zipDecodeEntryModel inflate crc32 compressed flags 0 crc size = none := by
  unfold zipDecodeEntryModel
  have hfn : ¬ (flags &&& 33) ≠ 0 := by omega
  rw [if_neg hfn]
  simp [hsize]

theorem zipDecodeEntry_reject_crc_store (inflate crc32 compressed flags crc size)
    (hflag : (flags &&& 33) = 0) (hsize : compressed.length = size)
    (hcrc : crc32 compressed ≠ crc) :
    zipDecodeEntryModel inflate crc32 compressed flags 0 crc size = none := by
  unfold zipDecodeEntryModel
  have hfn : ¬ (flags &&& 33) ≠ 0 := by omega
  rw [if_neg hfn]
  simp [hsize, hcrc]

theorem zipDecodeEntry_accept_deflate (inflate crc32 compressed flags crc size raw)
    (hflag : (flags &&& 33) = 0) (hinflate : inflate compressed = some raw)
    (hsize : raw.length = size) (hcrc : crc32 raw = crc) :
    zipDecodeEntryModel inflate crc32 compressed flags 8 crc size = some raw := by
  unfold zipDecodeEntryModel
  have hfn : ¬ (flags &&& 33) ≠ 0 := by omega
  rw [if_neg hfn]
  simp [hinflate, hsize, hcrc]

theorem zipDecodeEntry_reject_inflate_none (inflate crc32 compressed flags crc size)
    (hflag : (flags &&& 33) = 0) (hinflate : inflate compressed = none) :
    zipDecodeEntryModel inflate crc32 compressed flags 8 crc size = none := by
  unfold zipDecodeEntryModel
  have hfn : ¬ (flags &&& 33) ≠ 0 := by omega
  rw [if_neg hfn]
  simp [hinflate]

/-- Unix mode packing through ZIP external attributes (`zip.x:542-552`,
    `572-582`). -/
def zipPackMode (mode : Nat) : Nat := (mode &&& 65535) <<< 16
def zipUnpackMode (attrs : Nat) : Nat := (attrs >>> 16) &&& 65535

theorem zipPackMode_eq (mode : Nat) :
    zipPackMode mode = (mode % 65536) * 65536 := by
  unfold zipPackMode
  have h : (65535 : Nat) = 2 ^ 16 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod, Nat.shiftLeft_eq]

theorem zipUnpackMode_eq (attrs : Nat) :
    zipUnpackMode attrs = (attrs / 65536) % 65536 := by
  unfold zipUnpackMode
  have h : (65535 : Nat) = 2 ^ 16 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod, Nat.shiftRight_eq_div_pow]

theorem zipUnpack_pack_mode (mode : Nat) :
    zipUnpackMode (zipPackMode mode) = mode % 65536 := by
  rw [zipUnpackMode_eq, zipPackMode_eq]
  have hdiv : (mode % 65536) * 65536 / 65536 = mode % 65536 :=
    Nat.mul_div_left (mode % 65536) (n := 65536) (by decide : 0 < 65536)
  rw [hdiv]
  exact Nat.mod_mod mode 65536

theorem zipMode_roundtrip (mode : Nat) (h : mode < 65536) :
    zipUnpackMode (zipPackMode mode) = mode := by
  rw [zipUnpack_pack_mode]
  exact Nat.mod_eq_of_lt h

theorem zipMode_examples :
    zipUnpackMode (zipPackMode 493) = 493 ∧
    zipPackMode 493 = 32309248 ∧
    zipUnpackMode (zipPackMode 420) = 420 ∧
    zipUnpackMode (zipPackMode 65536) = 0 := by decide

/-- Compression-method registry (`zip.x:600-608`) and writer defaulting. -/
def zipRegisterModel (method : Nat) : Bool :=
  decide (method = 0 ∨ method = 8)

theorem zipRegister_accept (method : Nat) (h : method = 0 ∨ method = 8) :
    zipRegisterModel method = true := by
  unfold zipRegisterModel
  rw [decide_eq_true_eq]
  exact h

theorem zipRegister_reject (method : Nat) (h0 : method ≠ 0) (h8 : method ≠ 8) :
    zipRegisterModel method = false := by
  unfold zipRegisterModel
  rw [decide_eq_false_iff_not]
  omega

theorem zipRegister_examples :
    zipRegisterModel 0 = true ∧ zipRegisterModel 8 = true ∧
    zipRegisterModel 5 = false ∧ zipRegisterModel 12 = false := by decide

def zipResolveCreateMethod (method : Int) : Int :=
  if method < 0 then 8 else method

theorem zipResolveCreateMethod_default (method : Int) (h : method < 0) :
    zipResolveCreateMethod method = 8 := by
  unfold zipResolveCreateMethod
  simp [h]

theorem zipResolveCreateMethod_nonneg (method : Int) (h : ¬ method < 0) :
    zipResolveCreateMethod method = method := by
  unfold zipResolveCreateMethod
  simp [h]

theorem zipResolveCreateMethod_examples :
    zipResolveCreateMethod (-1) = 8 ∧ zipResolveCreateMethod 0 = 0 ∧
    zipResolveCreateMethod 8 = 8 ∧ zipResolveCreateMethod 12 = 12 := by decide

def zipNameIsDir (name : List Nat) : Bool := tarNameIsDir name

theorem zipNameIsDir_dir (pre : List Nat) :
    zipNameIsDir (pre ++ [47]) = true :=
  tarNameIsDir_append_slash pre

theorem zipNameIsDir_file (pre : List Nat) (c : Nat) (hc : c ≠ 47) :
    zipNameIsDir (pre ++ [c]) = false :=
  tarNameIsDir_append_non_slash pre c hc

theorem zipNameIsDir_examples :
    zipNameIsDir [100,105,114,47] = true ∧
    zipNameIsDir [102,105,108,101] = false ∧
    zipNameIsDir [] = false := by decide


/-! ### BZip2 helpers (`bzip2.x`) -/

/-- Structural header check (`bzip2_check_header`, `bzip2.x:72-85`).
    Returns the block-size digit `level` in `1..9`, or `none`. -/
def bzCheckHeader (data : List Nat) : Option Nat :=
  if data.length < 4 then none
  else if getByte data 0 ≠ 66 ∨ getByte data 1 ≠ 90 ∨ getByte data 2 ≠ 104 then none
  else
    let level := getByte data 3 - 48
    if level < 1 ∨ 9 < level then none else some level

theorem bzCheckHeader_short (data : List Nat) (h : data.length < 4) :
    bzCheckHeader data = none := by
  unfold bzCheckHeader
  rw [if_pos h]

theorem bzCheckHeader_bad_magic (data : List Nat) (h : ¬ data.length < 4)
    (hm : getByte data 0 ≠ 66 ∨ getByte data 1 ≠ 90 ∨ getByte data 2 ≠ 104) :
    bzCheckHeader data = none := by
  unfold bzCheckHeader
  rw [if_neg h, if_pos hm]

theorem bzCheckHeader_some (data : List Nat) (level : Nat)
    (h : bzCheckHeader data = some level) :
    4 ≤ data.length ∧ getByte data 0 = 66 ∧ getByte data 1 = 90 ∧
      getByte data 2 = 104 ∧ 1 ≤ level ∧ level ≤ 9 ∧
      level = getByte data 3 - 48 := by
  unfold bzCheckHeader at h
  by_cases hlen : data.length < 4
  · simp [hlen] at h
  · rw [if_neg hlen] at h
    by_cases hm : getByte data 0 ≠ 66 ∨ getByte data 1 ≠ 90 ∨ getByte data 2 ≠ 104
    · simp [hm] at h
    · rw [if_neg hm] at h
      have h0 : getByte data 0 = 66 := by
        by_cases h0 : getByte data 0 = 66
        · exact h0
        · exact absurd (Or.inl h0) hm
      have h1 : getByte data 1 = 90 := by
        by_cases h1 : getByte data 1 = 90
        · exact h1
        · exact absurd (Or.inr (Or.inl h1)) hm
      have h2 : getByte data 2 = 104 := by
        by_cases h2 : getByte data 2 = 104
        · exact h2
        · exact absurd (Or.inr (Or.inr h2)) hm
      dsimp only at h
      by_cases hr : getByte data 3 - 48 < 1 ∨ 9 < getByte data 3 - 48
      · rw [if_pos hr] at h
        simp at h
      · rw [if_neg hr] at h
        injection h with hlev
        subst hlev
        omega

theorem bzCheckHeader_none_short (data : List Nat) (h : data.length < 4) :
    bzCheckHeader data = none := bzCheckHeader_short data h

theorem bzCheckHeader_examples :
    bzCheckHeader [66,90,104,57] = some 9 ∧
    bzCheckHeader [66,90,104,49] = some 1 ∧
    bzCheckHeader [66,90,104,48] = none ∧
    bzCheckHeader [66,90,104,58] = none ∧
    bzCheckHeader [66,90,120,57] = none ∧
    bzCheckHeader [66,90,104] = none ∧
    bzCheckHeader [] = none := by decide

/-- Model of `bzip2_new_reader` (`bzip2.x:86-98`): returns `(position, block_size)`. -/
def bzNewReaderModel (data : List Nat) : Option (Nat × Nat) :=
  match bzCheckHeader data with
  | none => none
  | some level => some (4, level)

theorem bzNewReader_some (data : List Nat) (pos level : Nat)
    (h : bzNewReaderModel data = some (pos, level)) :
    pos = 4 ∧ bzCheckHeader data = some level := by
  unfold bzNewReaderModel at h
  split at h
  · simp at h
  · rename_i level' heq
    injection h with hp
    injection hp with hpos hlev
    subst hpos
    subst hlev
    exact ⟨rfl, heq⟩

theorem bzNewReader_none (data : List Nat)
    (h : bzCheckHeader data = none) : bzNewReaderModel data = none := by
  unfold bzNewReaderModel
  rw [h]

theorem bzNewReader_examples :
    bzNewReaderModel [66,90,104,57] = some (4, 9) ∧
    bzNewReaderModel [66,90,104,48] = none ∧
    bzNewReaderModel [] = none := by decide

/-- Error-code tags replacing the source error strings. -/
def bzErrNone : Nat := 0
def bzErrInvalidBitCount : Nat := 1
def bzErrUnexpectedEnd : Nat := 2
def bzErrDefaultMessage : Nat := 3

/-- Bit reader state mirroring `Bzip2BitReader` (`bzip2.x:24-32`);
    `err` is an error-code tag (`0` = empty message). -/
structure BzBr where
  data : List Nat
  pos : Nat
  buf : Nat
  bits : Nat
  ok : Bool
  err : Nat
  deriving Repr, DecidableEq

def bzBrNew (data : List Nat) : BzBr :=
  { data := data, pos := 0, buf := 0, bits := 0, ok := true, err := bzErrNone }

def bzBrFail (r : BzBr) (code : Nat) : BzBr :=
  { r with ok := false, err := code }

/-- `bzip2_br_read_bits` inner while loop (`bzip2.x:118-128`).
    `fuel` bounds the number of bytes still available. -/
def bzReadBitsLoop (r : BzBr) (count : Nat) : Nat → Nat × BzBr
  | 0 => (0, r)
  | fuel + 1 =>
      if r.bits < count then
        if r.data.length ≤ r.pos then
          (0, bzBrFail r bzErrUnexpectedEnd)
        else
          let b := getByte r.data r.pos
          let r1 := { r with
            pos := r.pos + 1
            buf := (r.buf <<< 8) ||| b
            bits := r.bits + 8 }
          bzReadBitsLoop r1 count fuel
      else
        let shift := r.bits - count
        let mask := (1 <<< count) - 1
        let result := (r.buf >>> shift) &&& mask
        let r1 := { r with
          bits := shift
          buf := if shift = 0 then 0 else r.buf &&& ((1 <<< shift) - 1) }
        (result, r1)

/-- `bzip2_br_read_bits` (`bzip2.x:109-136`), most-significant-bit first. -/
def bzBrReadBits (r : BzBr) (count : Nat) : Nat × BzBr :=
  if r.ok = false then (0, r)
  else if count = 0 then (0, r)
  else if 56 < count then (0, bzBrFail r bzErrInvalidBitCount)
  else bzReadBitsLoop r count (r.data.length - r.pos + 1)

/-- `bzip2_br_align` (`bzip2.x:138-141`). -/
def bzBrAlign (r : BzBr) : BzBr :=
  { r with buf := 0, bits := 0 }

/-- Error-code image of `bzip2_error_from_reader` (`bzip2.x:143-148`). -/
def bzReaderErrorCode (r : BzBr) : Nat :=
  if r.err = 0 then bzErrDefaultMessage else r.err

theorem bzBrReadBits_zero (r : BzBr) : bzBrReadBits r 0 = (0, r) := by
  unfold bzBrReadBits
  by_cases h : r.ok = false <;> simp [h]

theorem bzBrReadBits_failed (r : BzBr) (count : Nat) (h : r.ok = false) :
    bzBrReadBits r count = (0, r) := by
  unfold bzBrReadBits
  simp [h]

theorem bzBrReadBits_count_gt56_ok (r : BzBr) (count : Nat)
    (hok : r.ok = true) (hc : 56 < count) :
    (bzBrReadBits r count).1 = 0 ∧
    (bzBrReadBits r count).2.ok = false ∧
    (bzBrReadBits r count).2.err = bzErrInvalidBitCount ∧
    (bzBrReadBits r count).2.data = r.data ∧
    (bzBrReadBits r count).2.pos = r.pos ∧
    (bzBrReadBits r count).2.bits = r.bits ∧
    (bzBrReadBits r count).2.buf = r.buf := by
  have hc0 : count ≠ 0 := by omega
  unfold bzBrReadBits bzBrFail
  simp [hok, hc0, hc]

theorem bzBrReadBits_count_gt56_failed (r : BzBr) (count : Nat)
    (hok : r.ok = false) (hc : 56 < count) :
    bzBrReadBits r count = (0, r) :=
  bzBrReadBits_failed r count hok

theorem bzBrAlign_spec (r : BzBr) :
    (bzBrAlign r).buf = 0 ∧ (bzBrAlign r).bits = 0 ∧
    (bzBrAlign r).pos = r.pos ∧ (bzBrAlign r).data = r.data ∧
    (bzBrAlign r).ok = r.ok ∧ (bzBrAlign r).err = r.err := by
  unfold bzBrAlign
  simp

theorem bzReaderErrorCode_default (r : BzBr) (h : r.err = 0) :
    bzReaderErrorCode r = bzErrDefaultMessage := by
  unfold bzReaderErrorCode
  simp [h]

theorem bzReaderErrorCode_explicit (r : BzBr) (h : r.err ≠ 0) :
    bzReaderErrorCode r = r.err := by
  unfold bzReaderErrorCode
  simp [h]

theorem bzReadBitsLoop_data (r : BzBr) (count fuel : Nat) :
    (bzReadBitsLoop r count fuel).2.data = r.data := by
  induction fuel generalizing r with
  | zero => simp [bzReadBitsLoop]
  | succ fuel ih =>
      unfold bzReadBitsLoop
      split
      · split
        · simp [bzBrFail]
        · exact ih _
      · simp

theorem bzReadBitsLoop_pos_le (r : BzBr) (count fuel : Nat)
    (h : r.pos ≤ r.data.length) :
    (bzReadBitsLoop r count fuel).2.pos ≤
      (bzReadBitsLoop r count fuel).2.data.length := by
  induction fuel generalizing r with
  | zero => simp [bzReadBitsLoop]; exact h
  | succ fuel ih =>
      unfold bzReadBitsLoop
      split
      · split
        · simp [bzBrFail]; exact h
        · rename_i hlt
          have hlt' : r.pos < r.data.length := by omega
          have h1 : r.pos + 1 ≤ r.data.length := by omega
          exact ih { r with
            pos := r.pos + 1
            buf := (r.buf <<< 8) ||| getByte r.data r.pos
            bits := r.bits + 8 } h1
      · simp; exact h

/-- Result-width helper: masking by `2^count - 1` yields less than `2^count`. -/
theorem bzShiftMask_lt (x shift count : Nat) :
    (x >>> shift) &&& ((1 <<< count) - 1) < 2 ^ count := by
  have hpow : (1 : Nat) <<< count = 2 ^ count := by
    rw [Nat.shiftLeft_eq]
    simp
  rw [hpow]
  have h : (2 : Nat) ^ count = (2 ^ count - 1) + 1 := by
    have hp : 0 < 2 ^ count := Nat.two_pow_pos count
    omega
  -- use mod characterization
  rw [Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos count)

theorem bzReadBitsLoop_spec (r : BzBr) (count fuel : Nat)
    (hok : r.ok = true) (hc0 : 0 < count) (hc56 : count ≤ 56)
    (hfuel : r.data.length - r.pos + 1 ≤ fuel)
    (hpos : r.pos ≤ r.data.length)
    (hbits : r.bits < count + 8) :
    let o := bzReadBitsLoop r count fuel
    (o.2.ok = true →
      o.1 < 2 ^ count ∧ o.2.bits < 8 ∧ o.2.data = r.data ∧
        r.pos ≤ o.2.pos ∧ o.2.pos ≤ r.data.length) ∧
    (o.2.ok = false →
      o.1 = 0 ∧ o.2.err = bzErrUnexpectedEnd ∧
        o.2.pos = r.data.length ∧ o.2.data = r.data) := by
  induction fuel generalizing r with
  | zero => omega
  | succ fuel ih =>
      unfold bzReadBitsLoop
      split
      · rename_i hbits_lt
        split
        · rename_i hpos_ge
          have heqpos : r.pos = r.data.length := by omega
          constructor
          · intro hokres
            simp [bzBrFail] at hokres
          · intro _
            simp [bzBrFail, heqpos]
        · rename_i hpos_lt
          have hlt : r.pos < r.data.length := by omega
          let r1 : BzBr := { r with
            pos := r.pos + 1
            buf := (r.buf <<< 8) ||| getByte r.data r.pos
            bits := r.bits + 8 }
          have hok1 : r1.ok = true := hok
          have hfuel1 : r1.data.length - r1.pos + 1 ≤ fuel := by
            show r.data.length - (r.pos + 1) + 1 ≤ fuel
            omega
          have hpos1 : r1.pos ≤ r1.data.length := by
            show r.pos + 1 ≤ r.data.length
            omega
          have hbits1 : r1.bits < count + 8 := by
            show r.bits + 8 < count + 8
            omega
          have H := ih r1 hok1 hfuel1 hpos1 hbits1
          dsimp only at H
          constructor
          · intro hokres
            have hs := H.1 hokres
            refine ⟨hs.1, hs.2.1, ?_, ?_, ?_⟩
            · simpa [r1] using hs.2.2.1
            · have hp := hs.2.2.2.1
              show r.pos ≤ (bzReadBitsLoop r1 count fuel).2.pos
              have : r.pos + 1 ≤ (bzReadBitsLoop r1 count fuel).2.pos := hp
              omega
            · exact hs.2.2.2.2
          · intro hfail
            have hf := H.2 hfail
            refine ⟨hf.1, hf.2.1, ?_, ?_⟩
            · rw [hf.2.2.1]
            · simpa [r1] using hf.2.2.2
      · rename_i hbits_ge
        have hcge : count ≤ r.bits := by omega
        dsimp only
        constructor
        · intro hokres
          refine ⟨?_, ?_, rfl, ?_, hpos⟩
          · exact bzShiftMask_lt r.buf (r.bits - count) count
          · show r.bits - count < 8
            omega
          · show r.pos ≤ r.pos
            omega
        · intro hfail
          have htrue : ({ r with
              bits := r.bits - count
              buf := if r.bits - count = 0 then 0
                else r.buf &&& ((1 <<< (r.bits - count)) - 1) } : BzBr).ok = true := hok
          rw [htrue] at hfail
          simp at hfail

theorem bzBrReadBits_fresh_eq (data : List Nat) (count : Nat)
    (hc0 : count ≠ 0) (hnot56 : ¬ 56 < count) :
    bzBrReadBits (bzBrNew data) count =
      bzReadBitsLoop (bzBrNew data) count (data.length + 1) := by
  unfold bzBrReadBits
  simp [bzBrNew, hc0, hnot56]

theorem bzBrReadBits_spec (data : List Nat) (count : Nat)
    (hc0 : 0 < count) (hc56 : count ≤ 56) :
    let o := bzBrReadBits (bzBrNew data) count
    (o.2.ok = true →
      o.1 < 2 ^ count ∧ o.2.bits < 8 ∧ o.2.data = data ∧
        o.2.pos ≤ data.length) ∧
    (o.2.ok = false →
      o.1 = 0 ∧ o.2.err = bzErrUnexpectedEnd ∧ o.2.pos = data.length) := by
  have hne0 : count ≠ 0 := by omega
  have hnot56 : ¬ 56 < count := by omega
  rw [bzBrReadBits_fresh_eq data count hne0 hnot56]
  dsimp only
  have hok0 : (bzBrNew data).ok = true := rfl
  have hfuel0 : (bzBrNew data).data.length - (bzBrNew data).pos + 1 ≤ data.length + 1 := by
    simp [bzBrNew]
  have hpos0 : (bzBrNew data).pos ≤ (bzBrNew data).data.length := by
    simp [bzBrNew]
  have hbits0 : (bzBrNew data).bits < count + 8 := by
    simp [bzBrNew]
  have H := bzReadBitsLoop_spec (bzBrNew data) count (data.length + 1)
    hok0 hc0 hc56 hfuel0 hpos0 hbits0
  dsimp only at H
  constructor
  · intro h
    have hs := H.1 h
    exact ⟨hs.1, hs.2.1, hs.2.2.1, hs.2.2.2.2⟩
  · intro h
    have hf := H.2 h
    exact ⟨hf.1, hf.2.1, hf.2.2.1⟩

theorem bzBrReadBits_empty_fail (count : Nat) (hc0 : 0 < count) (hc56 : count ≤ 56) :
    let o := bzBrReadBits (bzBrNew []) count
    o.1 = 0 ∧ o.2.ok = false ∧ o.2.err = bzErrUnexpectedEnd ∧ o.2.pos = 0 := by
  have hne0 : count ≠ 0 := by omega
  have hnot56 : ¬ 56 < count := by omega
  rw [bzBrReadBits_fresh_eq [] count hne0 hnot56]
  dsimp only
  unfold bzReadBitsLoop
  simp [bzBrNew, hc0, bzBrFail]

theorem bzBrReadBits_examples :
    let r0 := bzBrNew [178, 77]
    let o1 := bzBrReadBits r0 3
    let r1 := o1.2
    o1.1 = 5 ∧ r1.bits = 5 ∧ r1.buf = 18 ∧ r1.pos = 1 ∧ r1.ok = true ∧
    (bzBrReadBits r1 5).1 = 18 ∧
    (bzBrReadBits r1 5).2.bits = 0 ∧
    (bzBrReadBits r1 5).2.pos = 1 ∧
    (bzBrReadBits (bzBrReadBits r0 3).2 5).2.buf = 0 := by decide

theorem bzBrReadBits_cross_byte_example :
    let r0 := bzBrNew [171, 205]
    let o1 := bzBrReadBits r0 4
    let o2 := bzBrReadBits o1.2 8
    o1.1 = 10 ∧ o1.2.bits = 4 ∧ o1.2.buf = 11 ∧
    o2.1 = 188 ∧ o2.2.bits = 4 ∧ o2.2.buf = 13 ∧ o2.2.pos = 2 ∧
    o2.2.ok = true := by decide

theorem bzBrReadBits_eof_example :
    let o := bzBrReadBits (bzBrNew [171]) 9
    o.1 = 0 ∧ o.2.ok = false ∧ o.2.err = bzErrUnexpectedEnd ∧
      o.2.pos = 1 ∧ o.2.bits = 8 ∧ o.2.buf = 171 := by decide

theorem bzBrReadBits_gt56_example :
    let o := bzBrReadBits (bzBrNew [0]) 57
    o.1 = 0 ∧ o.2.ok = false ∧ o.2.err = bzErrInvalidBitCount ∧
      o.2.pos = 0 ∧ o.2.bits = 0 ∧ o.2.buf = 0 := by decide

theorem bzBrReadBits_after_failure :
    let r1 := (bzBrReadBits (bzBrNew [171]) 9).2
    let o2 := bzBrReadBits r1 1
    o2.1 = 0 ∧ o2.2 = r1 := by decide

theorem bzBrAlign_example :
    let r1 := (bzBrReadBits (bzBrNew [178, 77]) 3).2
    let r2 := bzBrAlign r1
    r2.bits = 0 ∧ r2.buf = 0 ∧ r2.pos = 1 ∧
    (bzBrReadBits r2 8).1 = 77 ∧ (bzBrReadBits r2 8).2.pos = 2 := by decide



/-- Move-to-front mutation loop of `bzip2_mtf_decode` (`bzip2.x:151-163`). -/
def bzMtfShift : List Nat → Nat → List Nat
  | l, 0 => l
  | l, i + 1 => bzMtfShift (l.set (i + 1) (l.getD i 0)) i

def bzMtfDecodeLoop (list : List Nat) (index : Nat) : List Nat × Nat :=
  let value := list.getD index 0
  let shifted := (bzMtfShift list index).set 0 value
  (shifted, value)

/-- Direct slice form of the move-to-front result. -/
def bzMtfDecodeList (list : List Nat) (index : Nat) : List Nat :=
  let value := list.getD index 0
  value :: (list.take index ++ list.drop (index + 1))

theorem bzListSet_eq_self_of_le (l : List Nat) (j a : Nat) (h : l.length ≤ j) :
    l.set j a = l := by
  apply List.ext_getElem?
  intro k
  rw [List.getElem?_set]
  by_cases hj : j = k
  · subst hj
    have hnot : ¬ j < l.length := by omega
    have hnone : l[j]? = none := List.getElem?_eq_none h
    simp [hnot, hnone]
  · simp [hj]

theorem bzTake_set_le (l : List Nat) (i j a : Nat) (hij : i ≤ j) :
    (l.set j a).take i = l.take i := by
  rw [List.take_set]
  apply bzListSet_eq_self_of_le
  rw [List.length_take]
  omega

theorem bzDrop_set_self (l : List Nat) (j a : Nat) (h : j < l.length) :
    (l.set j a).drop j = a :: l.drop (j + 1) := by
  induction j generalizing l with
  | zero =>
      cases l with
      | nil => simp at h
      | cons x xs => simp [List.set_cons_zero]
  | succ k ih =>
      cases l with
      | nil => simp at h
      | cons x xs =>
          have hk : k < xs.length := by simp at h; omega
          simp only [List.set_cons_succ, List.drop_succ_cons]
          rw [ih xs hk]

theorem bzGetD_eq_getElem (l : List Nat) (i : Nat) (h : i < l.length) :
    l.getD i 0 = l[i] := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
  simp

theorem bzMtfShift_eq (l : List Nat) (i : Nat) (h : i < l.length) :
    bzMtfShift l i = l.getD 0 0 :: (l.take i ++ l.drop (i + 1)) := by
  induction i generalizing l with
  | zero =>
      have hd := List.drop_eq_getElem_cons (i := 0) (l := l) h
      rw [bzGetD_eq_getElem l 0 h]
      simp only [bzMtfShift, List.take_zero, List.nil_append]
      rw [← hd]
      simp
  | succ k ih =>
      have hk : k < l.length := by omega
      let l1 := l.set (k + 1) (l.getD k 0)
      have hl1 : k < l1.length := by
        change k < (l.set (k + 1) (l.getD k 0)).length
        rw [List.length_set]
        omega
      have H := ih l1 hl1
      change bzMtfShift l1 k = _
      rw [H]
      have hget0 : l1.getD 0 0 = l.getD 0 0 := by
        dsimp only [l1]
        rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD]
        rw [List.getElem?_set]
        have hne : ¬ (k + 1 = 0) := by omega
        simp [hne]
      have htake : l1.take k = l.take k := by
        exact bzTake_set_le l k (k + 1) (l.getD k 0) (by omega)
      have hdrop : l1.drop (k + 1) = l.getD k 0 :: l.drop ((k + 1) + 1) := by
        exact bzDrop_set_self l (k + 1) (l.getD k 0) (by omega)
      rw [hget0, htake, hdrop]
      rw [bzGetD_eq_getElem l k hk]
      have htake_succ := List.take_succ_eq_append_getElem (l := l) (i := k) hk
      rw [htake_succ]
      rw [List.append_assoc]
      rfl

theorem bzMtfDecodeLoop_eq_list (l : List Nat) (index : Nat) (h : index < l.length) :
    bzMtfDecodeLoop l index = (bzMtfDecodeList l index, l.getD index 0) := by
  unfold bzMtfDecodeLoop bzMtfDecodeList
  dsimp only
  rw [bzMtfShift_eq l index h]
  simp [List.set_cons_zero]

theorem bzMtfDecodeList_length (l : List Nat) (index : Nat) (h : index < l.length) :
    (bzMtfDecodeList l index).length = l.length := by
  unfold bzMtfDecodeList
  dsimp only
  rw [List.length_cons, List.length_append, List.length_take, List.length_drop]
  have hmin : min index l.length = index := Nat.min_eq_left (by omega)
  rw [hmin]
  omega

theorem bzMtfDecodeList_getD_zero (l : List Nat) (index : Nat) (h : index < l.length) :
    (bzMtfDecodeList l index).getD 0 0 = l.getD index 0 := by
  unfold bzMtfDecodeList
  dsimp only
  rw [List.getD_cons_zero]

theorem bzMtfDecodeList_zero (l : List Nat) (h : 0 < l.length) :
    bzMtfDecodeList l 0 = l := by
  unfold bzMtfDecodeList
  dsimp only
  rw [bzGetD_eq_getElem l 0 h]
  have hd := List.drop_eq_getElem_cons (i := 0) (l := l) h
  simp only [List.take_zero, List.nil_append]
  rw [← hd]
  simp

theorem bzMtfDecodeList_mem (l : List Nat) (index : Nat) (h : index < l.length) (x : Nat) :
    x ∈ bzMtfDecodeList l index ↔ x ∈ l := by
  unfold bzMtfDecodeList
  dsimp only
  rw [bzGetD_eq_getElem l index h]
  have hd := List.drop_eq_getElem_cons (i := index) (l := l) h
  have htake_mem : ∀ y, y ∈ l.take index → y ∈ l := by
    intro y hy
    have hmem : y ∈ l.take index ++ l.drop index := List.mem_append_left _ hy
    rwa [List.take_append_drop] at hmem
  have hdrop_mem : ∀ y, y ∈ l.drop (index + 1) → y ∈ l := by
    intro y hy
    have hy' : y ∈ l.drop index := by
      rw [hd]
      exact List.mem_cons_of_mem _ hy
    have hmem : y ∈ l.take index ++ l.drop index := List.mem_append_right _ hy'
    rwa [List.take_append_drop] at hmem
  constructor
  · intro hx
    rw [List.mem_cons, List.mem_append] at hx
    rcases hx with hx | hx
    · subst hx
      exact List.getElem_mem h
    · rcases hx with hxt | hxd
      · exact htake_mem x hxt
      · exact hdrop_mem x hxd
  · intro hx
    have hl : l = l.take index ++ (l[index] :: l.drop (index + 1)) := by
      calc l = l.take index ++ l.drop index := (List.take_append_drop index l).symm
           _ = l.take index ++ (l[index] :: l.drop (index + 1)) := by rw [hd]
    rw [hl] at hx
    rw [List.mem_cons, List.mem_append]
    rcases (by simpa only [List.mem_append, List.mem_cons] using hx) with hxt | hrest
    · exact Or.inr (Or.inl hxt)
    · rcases hrest with hv | hxd
      · exact Or.inl hv
      · exact Or.inr (Or.inr hxd)

theorem bzMtfDecodeList_countP (l : List Nat) (index : Nat) (h : index < l.length)
    (p : Nat → Bool) :
    (bzMtfDecodeList l index).countP p = l.countP p := by
  unfold bzMtfDecodeList
  dsimp only
  rw [bzGetD_eq_getElem l index h]
  have hd := List.drop_eq_getElem_cons (i := index) (l := l) h
  have hl : l = l.take index ++ (l[index] :: l.drop (index + 1)) := by
    calc l = l.take index ++ l.drop index := (List.take_append_drop index l).symm
         _ = l.take index ++ (l[index] :: l.drop (index + 1)) := by rw [hd]
  have h1 : (l[index] :: (l.take index ++ l.drop (index + 1))).countP p =
      (l.take index ++ (l[index] :: l.drop (index + 1))).countP p := by
    simp only [List.countP_cons, List.countP_append]
    by_cases hp : p l[index] = true <;> simp [hp] <;> omega
  calc
    (l[index] :: (l.take index ++ l.drop (index + 1))).countP p
        = (l.take index ++ (l[index] :: l.drop (index + 1))).countP p := h1
    _ = l.countP p := (congrArg (fun xs => xs.countP p) hl).symm

theorem bzMtfDecode_examples :
    bzMtfDecodeList [10,20,30,40] 2 = [30,10,20,40] ∧
    bzMtfDecodeList [10,20,30,40] 0 = [10,20,30,40] ∧
    bzMtfDecodeList [10,20,30,40] 3 = [40,10,20,30] ∧
    bzMtfDecodeList [10,20,30,40] 1 = [20,10,30,40] ∧
    (bzMtfDecodeLoop [10,20,30,40] 2).1 = [30,10,20,40] ∧
    (bzMtfDecodeLoop [10,20,30,40] 2).2 = 30 := by decide

theorem bzMtfDecodeLoop_eq_list_example :
    bzMtfDecodeLoop [5,7,11] 2 = ([11,5,7], 11) := by decide


/-- Masking helper used throughout CRC-32 (`& 0xffffffff`). -/
def bzMask32 (x : Nat) : Nat := x &&& 0xffffffff

theorem bzMask32_lt (x : Nat) : bzMask32 x < 2 ^ 32 := by
  unfold bzMask32
  have h : (0xffffffff : Nat) = 2 ^ 32 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 32)

/-- One bit step of the bzip2 CRC-32 bit loop (`bzip2.x:303-309`). -/
def bzCrcBitStep (c : Nat) : Nat :=
  if (c &&& 0x80000000) ≠ 0 then
    ((c <<< 1) ^^^ 0x04c11db7) &&& 0xffffffff
  else
    (c <<< 1) &&& 0xffffffff

def bzCrcBitLoop : Nat → Nat → Nat
  | 0, c => c
  | n + 1, c => bzCrcBitLoop n (bzCrcBitStep c)

/-- One byte of `bzip2_crc_update` (`bzip2.x:299-312`): XOR byte into the top
    byte, then run 8 bit steps. -/
def bzCrcByte (c b : Nat) : Nat :=
  let b := b &&& 255
  let c0 := (c ^^^ (b <<< 24)) &&& 0xffffffff
  bzCrcBitLoop 8 c0

def bzCrcBytesLoop (c : Nat) : List Nat → Nat
  | [] => c
  | b :: bs => bzCrcBytesLoop (bzCrcByte c b) bs

/-- `bzip2_crc_update(crc, data, start, end)` (`bzip2.x:295-314`), with the
    byte loop represented by folding `bzCrcByte` over the `[start, end)` slice. -/
def bzCrcUpdate (crc : Nat) (data : List Nat) (start stop : Nat) : Nat :=
  let c0 := (crc ^^^ 0xffffffff) &&& 0xffffffff
  let c1 := bzCrcBytesLoop c0 (sliceRange data start stop)
  (c1 ^^^ 0xffffffff) &&& 0xffffffff

def bzCrcData (data : List Nat) : Nat :=
  bzCrcUpdate 0 data 0 data.length

theorem bzCrcBitStep_lt (c : Nat) : bzCrcBitStep c < 2 ^ 32 := by
  unfold bzCrcBitStep
  split
  · simpa [bzMask32] using bzMask32_lt (((c <<< 1) ^^^ 0x04c11db7))
  · simpa [bzMask32] using bzMask32_lt (c <<< 1)

theorem bzCrcBitLoop_bound (n c : Nat) (hc : c < 2 ^ 32) :
    bzCrcBitLoop n c < 2 ^ 32 := by
  induction n generalizing c with
  | zero => exact hc
  | succ n ih =>
      unfold bzCrcBitLoop
      exact ih (bzCrcBitStep c) (bzCrcBitStep_lt c)

theorem bzCrcByte_bound (c b : Nat) : bzCrcByte c b < 2 ^ 32 := by
  unfold bzCrcByte
  dsimp only
  apply bzCrcBitLoop_bound
  simpa [bzMask32] using bzMask32_lt ((c ^^^ ((b &&& 255) <<< 24)))

theorem bzCrcBytesLoop_bound (c : Nat) (hc : c < 2 ^ 32) (bs : List Nat) :
    bzCrcBytesLoop c bs < 2 ^ 32 := by
  induction bs generalizing c with
  | nil => simpa [bzCrcBytesLoop] using hc
  | cons b bs ih =>
      unfold bzCrcBytesLoop
      exact ih (bzCrcByte c b) (bzCrcByte_bound c b)

theorem bzCrcUpdate_bound (crc : Nat) (data : List Nat) (start stop : Nat) :
    bzCrcUpdate crc data start stop < 2 ^ 32 := by
  unfold bzCrcUpdate
  dsimp only
  simpa [bzMask32] using bzMask32_lt
    (bzCrcBytesLoop ((crc ^^^ 0xffffffff) &&& 0xffffffff)
      (sliceRange data start stop) ^^^ 0xffffffff)

theorem bzCrcUpdate_empty_range (crc : Nat) (data : List Nat) (k : Nat) :
    bzCrcUpdate crc data k k =
      ((((crc ^^^ 0xffffffff) &&& 0xffffffff) ^^^ 0xffffffff) &&& 0xffffffff) := by
  unfold bzCrcUpdate sliceRange bzCrcBytesLoop
  simp

theorem bzCrcUpdate_zero_empty (data : List Nat) (k : Nat) :
    bzCrcUpdate 0 data k k = 0 := by
  rw [bzCrcUpdate_empty_range]
  decide

theorem bzCrcData_empty : bzCrcData [] = 0 := by
  exact bzCrcUpdate_zero_empty [] 0

theorem bzCrc_examples :
    bzCrcData [0] = 0xB1F7404B ∧
    bzCrcData [1] = 0xB5365DFC ∧
    bzCrcData [49,50,51,52,53,54,55,56,57] = 0xFC891918 ∧
    bzCrcData [256] = bzCrcData [0] := by decide

/-- The per-block CRC acceptance test (`bzip2.x:577-580`). -/
def bzBlockCrcOK (want : Nat) (data : List Nat) : Bool :=
  decide (bzCrcData data = want)

theorem bzBlockCrcOK_true (want : Nat) (data : List Nat)
    (h : bzCrcData data = want) : bzBlockCrcOK want data = true := by
  unfold bzBlockCrcOK
  rw [decide_eq_true_eq]
  exact h

theorem bzBlockCrcOK_false (want : Nat) (data : List Nat)
    (h : bzCrcData data ≠ want) : bzBlockCrcOK want data = false := by
  unfold bzBlockCrcOK
  rw [decide_eq_false_iff_not]
  exact h

theorem bzCrcData_examples_accepted :
    bzBlockCrcOK 0 [] = true ∧
    bzBlockCrcOK 0xB1F7404B [0] = true ∧
    bzBlockCrcOK 0 [0] = false := by decide

/-- Stream-level CRC accumulation (`bzip2.x:625`): rotate left by one bit,
    XOR with the block CRC, mask to 32 bits. -/
def bzFileCrcCombine (fileCrc blockCrc : Nat) : Nat :=
  (((((fileCrc <<< 1) &&& 0xffffffff) ||| (fileCrc >>> 31)) ^^^ blockCrc) &&& 0xffffffff)

theorem bzFileCrcCombine_bound (fileCrc blockCrc : Nat) :
    bzFileCrcCombine fileCrc blockCrc < 2 ^ 32 := by
  unfold bzFileCrcCombine
  simpa [bzMask32] using bzMask32_lt
    ((((fileCrc <<< 1) &&& 0xffffffff) ||| (fileCrc >>> 31)) ^^^ blockCrc)

theorem bzAndMask32_eq_of_lt (b : Nat) (h : b < 2 ^ 32) :
    b &&& 0xffffffff = b := by
  have hm : (0xffffffff : Nat) = 2 ^ 32 - 1 := by decide
  rw [hm, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_eq_of_lt h

theorem bzFileCrcCombine_zero_block (b : Nat) (h : b < 2 ^ 32) :
    bzFileCrcCombine 0 b = b := by
  unfold bzFileCrcCombine
  have hleft : ((0 : Nat) <<< 1) = 0 := by decide
  have hright : ((0 : Nat) >>> 31) = 0 := by decide
  rw [hleft, hright]
  simp only [Nat.zero_and, Nat.or_zero, Nat.zero_xor]
  exact bzAndMask32_eq_of_lt b h

def bzFileCrcBlocks : Nat → List Nat → Nat
  | crc, [] => crc
  | crc, b :: bs => bzFileCrcBlocks (bzFileCrcCombine crc b) bs

theorem bzFileCrcBlocks_bound (crc : Nat) (hc : crc < 2 ^ 32) (bs : List Nat) :
    bzFileCrcBlocks crc bs < 2 ^ 32 := by
  induction bs generalizing crc with
  | nil => simpa [bzFileCrcBlocks] using hc
  | cons b bs ih =>
      unfold bzFileCrcBlocks
      exact ih (bzFileCrcCombine crc b) (bzFileCrcCombine_bound crc b)

theorem bzFileCrcBlocks_singleton (b : Nat) (h : b < 2 ^ 32) :
    bzFileCrcBlocks 0 [b] = b := by
  unfold bzFileCrcBlocks
  exact bzFileCrcCombine_zero_block b h

theorem bzFileCrcExamples :
    bzFileCrcCombine 0 0 = 0 ∧
    bzFileCrcCombine 0x80000000 0 = 1 ∧
    bzFileCrcCombine 0x40000000 0 = 0x80000000 ∧
    bzFileCrcBlocks 0 [1] = 1 ∧
    bzFileCrcBlocks 0 [1, 2] = bzFileCrcCombine 1 2 := by decide

/-! ## Follow-up compression/archive hardening models

These definitions mirror the pure state/validation helpers added while closing
compression/archive simplifications: ZIP writer offsets and state, TAR USTAR
splitting, PAX record sizing, signed checksum fallback, format detection and
writer format planning, streaming reader/output-limit laws, LZW output limits,
gzip writer flags, and writer/reader close/reset state transitions. -/

/-! ### ZIP writer offset and close state (`zip.x`) -/

/-- `zip_writer_set_offset` guard (`zip.x:510-520`): an offset is applied only
    for an open writer with no entries and a non-negative offset. -/
def zipSetOffsetAllowed (closed : Bool) (offset : Int) (entries : Nat) : Bool :=
  decide (closed = false ∧ 0 ≤ offset ∧ entries = 0)

theorem zipSetOffsetAllowed_iff (closed : Bool) (offset : Int) (entries : Nat) :
    zipSetOffsetAllowed closed offset entries = true ↔
      closed = false ∧ 0 ≤ offset ∧ entries = 0 := by
  simp [zipSetOffsetAllowed]

theorem zipSetOffsetAllowed_examples :
    zipSetOffsetAllowed false 100 0 = true ∧
    zipSetOffsetAllowed false (-1) 0 = false ∧
    zipSetOffsetAllowed false 0 1 = false ∧
    zipSetOffsetAllowed true 0 0 = false := by decide

def zipApplyOffset (base localOffset : Nat) : Nat := base + localOffset

def zipApplyOffsets (base : Nat) : List Nat → List Nat
  | [] => []
  | o :: os => zipApplyOffset base o :: zipApplyOffsets base os

theorem zipApplyOffset_zero_base (localOffset : Nat) :
    zipApplyOffset 0 localOffset = localOffset := by
  simp [zipApplyOffset]

theorem zipApplyOffset_left_zero (base : Nat) :
    zipApplyOffset base 0 = base := by
  simp [zipApplyOffset]

theorem zipApplyOffsets_zero_base (offsets : List Nat) :
    zipApplyOffsets 0 offsets = offsets := by
  induction offsets with
  | nil => rfl
  | cons o os ih => simp [zipApplyOffsets, zipApplyOffset, ih]

theorem zipApplyOffsets_length (base : Nat) (offsets : List Nat) :
    (zipApplyOffsets base offsets).length = offsets.length := by
  induction offsets with
  | nil => rfl
  | cons o os ih => simp [zipApplyOffsets, ih]

theorem zipApplyOffsets_mem (base x : Nat) (offsets : List Nat)
    (h : x ∈ offsets) : base + x ∈ zipApplyOffsets base offsets := by
  induction offsets with
  | nil => cases h
  | cons o os ih =>
      simp only [List.mem_cons] at h
      simp only [zipApplyOffsets, List.mem_cons]
      rcases h with hx | hrest
      · left
        subst hx
        rfl
      · right
        exact ih hrest

theorem zipApplyOffsets_example :
    zipApplyOffsets 100 [0, 50, 7] = [100, 150, 107] := by decide

/-- `zip_writer_close` rejects a second close (`zip.x:332-336`). -/
def zipWriterCloseOnce (closed : Bool) : Option Bool :=
  if closed then none else some true

theorem zipWriterCloseOnce_open : zipWriterCloseOnce false = some true := rfl
theorem zipWriterCloseOnce_closed : zipWriterCloseOnce true = none := rfl

theorem zipWriterCloseTwice_reject :
    ∃ c : Bool, zipWriterCloseOnce false = some c ∧ zipWriterCloseOnce c = none := by
  decide

/-! ### Compression writer/reader state transitions (`flate.x`, `zlib.x`, `gzip.x`, `zip.x`, `lzw.x`, `tar.x`) -/

/-- Flush before close succeeds with 0; after close reports an error. -/
def compressionWriterFlushModel (closed : Bool) : Option Nat :=
  if closed then none else some 0

theorem compressionWriterFlushModel_open :
    compressionWriterFlushModel false = some 0 := rfl

theorem compressionWriterFlushModel_closed :
    compressionWriterFlushModel true = none := rfl

/-- In-memory writers emit bytes on first close and the empty byte sequence on
    subsequent closes (`flate_writer_close`, `zlib_writer_close`,
    `gzip_writer_close`, `tar_writer_close`). -/
def compressionWriterCloseModel (closed : Bool) (payload : List Nat) :
    List Nat × Bool :=
  if closed then ([], true) else (payload, true)

theorem compressionWriterCloseModel_open (payload : List Nat) :
    compressionWriterCloseModel false payload = (payload, true) := rfl

theorem compressionWriterCloseModel_closed (payload : List Nat) :
    compressionWriterCloseModel true payload = ([], true) := rfl

theorem compressionWriterCloseModel_idempotent (payload : List Nat) :
    (compressionWriterCloseModel
      (compressionWriterCloseModel false payload).2 payload).1 = [] := by
  simp [compressionWriterCloseModel]

/-- Reset prepares a new buffer and reopens the writer. -/
def compressionWriterResetModel (newPayload : List Nat) : List Nat × Bool :=
  (newPayload, false)

theorem compressionWriterResetModel_reopens (data : List Nat) :
    (compressionWriterResetModel data).2 = false := rfl

theorem compressionWriterResetModel_data (data : List Nat) :
    (compressionWriterResetModel data).1 = data := rfl

/-- gzip reader open/closed guard and Reset reopening (`gzip.x:170-235`). -/
def gzipReaderOpenModel (closed : Bool) : Bool := !closed

theorem gzipReaderOpenModel_open : gzipReaderOpenModel false = true := rfl
theorem gzipReaderOpenModel_closed : gzipReaderOpenModel true = false := rfl

def gzipReaderResetClosedModel (_closed : Bool) : Bool := false

theorem gzipReaderResetClosedModel_reopens (closed : Bool) :
    gzipReaderResetClosedModel closed = false := rfl

/-- LZW reader lazy-load/done semantics (`lzw_reader_read`, `lzw.x:221-239`):
    closed -> error; done -> empty; first read returns all output and marks done. -/
def lzwReaderReadModel (closed done : Bool) (out : List Nat) :
    Option (List Nat) × Bool :=
  if closed then (none, done)
  else if done then (some [], done)
  else (some out, true)

theorem lzwReaderReadModel_closed (done : Bool) (out : List Nat) :
    lzwReaderReadModel true done out = (none, done) := rfl

theorem lzwReaderReadModel_done (out : List Nat) :
    lzwReaderReadModel false true out = (some [], true) := rfl

theorem lzwReaderReadModel_first (out : List Nat) :
    lzwReaderReadModel false false out = (some out, true) := rfl

theorem lzwReaderReadModel_twice (out : List Nat) :
    lzwReaderReadModel false
      (lzwReaderReadModel false false out).2 out = (some [], true) := rfl

/-- Generic remaining-output streaming model for flate/zlib/gzip readers:
    first read returns all output from the current position and moves to the
    end, later reads return empty. -/
def streamReadFrom (output : List Nat) (position : Nat) :
    List Nat × Nat :=
  if position ≥ output.length then ([], position)
  else (output.drop position, output.length)

theorem streamReadFrom_short (output : List Nat) (position : Nat)
    (h : position ≥ output.length) :
    streamReadFrom output position = ([], position) := by
  simp [streamReadFrom, h]

theorem streamReadFrom_content (output : List Nat) (position : Nat)
    (h : ¬ position ≥ output.length) :
    streamReadFrom output position = (output.drop position, output.length) := by
  simp [streamReadFrom, h]

theorem streamReadFrom_at_end (output : List Nat) :
    streamReadFrom output output.length = ([], output.length) := by
  simp [streamReadFrom]

theorem streamReadFrom_length (output : List Nat) (position : Nat) :
    (streamReadFrom output position).1.length = output.length - position := by
  unfold streamReadFrom
  by_cases h : position ≥ output.length
  · simp [h]
  · simp [h]

theorem streamReadFrom_twice (output : List Nat) (position : Nat) :
    streamReadFrom output (streamReadFrom output position).2 =
      ([], (streamReadFrom output position).2) := by
  unfold streamReadFrom
  by_cases h : position ≥ output.length <;> simp [h]

/-- `flate_reader_read_byte` state transition (`flate.x:90-103`). -/
def streamReadByte (output : List Nat) (position : Nat) :
    Option Nat × Nat :=
  if position < output.length then
    (some (getByte output position), position + 1)
  else
    (none, position)

theorem streamReadByte_eof (output : List Nat) (position : Nat)
    (h : ¬ position < output.length) :
    streamReadByte output position = (none, position) := by
  simp [streamReadByte, h]

theorem streamReadByte_ok (output : List Nat) (position : Nat)
    (h : position < output.length) :
    streamReadByte output position =
      (some (getByte output position), position + 1) := by
  simp [streamReadByte, h]

theorem streamReadByte_ok_length (output : List Nat) (position : Nat)
    (h : position < output.length) :
    (streamReadByte output position).2 = position + 1 ∧
      (streamReadByte output position).2 ≤ output.length := by
  simp [streamReadByte, h]
  omega

theorem streamReadByte_bound (output : List Nat) (position : Nat) :
    (streamReadByte output position).2 ≤ output.length →
      ∀ v, (streamReadByte output position).1 = some v → v < 256 := by
  intro _ v hv
  unfold streamReadByte at hv
  split at hv
  · simp at hv
    subst hv
    exact getByte_lt output position
  · simp at hv

theorem streamReadByte_examples :
    streamReadByte [65, 66] 0 = (some 65, 1) ∧
    streamReadByte [65, 66] 1 = (some 66, 2) ∧
    streamReadByte [65, 66] 2 = (none, 2) := by decide

/-! ### LZW decompression output limit (`lzw.x:123-175`) -/

def lzwCanAppendLiteral (outLen max : Nat) : Bool :=
  decide (outLen < max)

def lzwCanAppendExpansion (outLen add max : Nat) : Bool :=
  decide (outLen + add ≤ max)

theorem lzwCanAppendLiteral_iff (outLen max : Nat) :
    lzwCanAppendLiteral outLen max = true ↔ outLen < max := by
  simp [lzwCanAppendLiteral]

theorem lzwCanAppendExpansion_iff (outLen add max : Nat) :
    lzwCanAppendExpansion outLen add max = true ↔ outLen + add ≤ max := by
  simp [lzwCanAppendExpansion]

theorem lzwCanAppendLiteral_sound (outLen max : Nat)
    (h : lzwCanAppendLiteral outLen max = true) : outLen + 1 ≤ max := by
  rw [lzwCanAppendLiteral_iff] at h
  omega

theorem lzwCanAppendExpansion_sound (outLen add max : Nat)
    (h : lzwCanAppendExpansion outLen add max = true) :
    outLen + add ≤ max := by
  rw [lzwCanAppendExpansion_iff] at h
  exact h

theorem lzwCanAppendLiteral_reject (outLen max : Nat) (h : max ≤ outLen) :
    lzwCanAppendLiteral outLen max = false := by
  unfold lzwCanAppendLiteral
  rw [decide_eq_false_iff_not]
  omega

theorem lzwCanAppendExpansion_reject (outLen add max : Nat)
    (h : max < outLen + add) :
    lzwCanAppendExpansion outLen add max = false := by
  unfold lzwCanAppendExpansion
  rw [decide_eq_false_iff_not]
  omega

theorem lzwOutputLimit_examples :
    lzwCanAppendLiteral 3 4 = true ∧
    lzwCanAppendLiteral 4 4 = false ∧
    lzwCanAppendExpansion 2 2 4 = true ∧
    lzwCanAppendExpansion 2 3 4 = false := by decide

/-! ### TAR USTAR prefix splitting (`tar.x:662-679`) -/

/-- Backward scan from `i` down to 1 for a slash that leaves a 1..100-byte
    suffix and a prefix of at most 155 bytes. -/
def tarUstarScanFind (s : List Nat) (size : Nat) : Nat → Option Nat
  | 0 => none
  | i + 1 =>
      if s.getD (i + 1) 0 = 47 then
        let suffix := size - (i + 1) - 1
        if 0 < suffix ∧ suffix ≤ 100 ∧ i + 1 ≤ 155 then
          some (i + 1)
        else
          tarUstarScanFind s size i
      else
        tarUstarScanFind s size i

/-- Model of `tar_ustar_split_index`: -2 when no split is needed (<=100),
    -1 when no valid split exists (>256 or no qualifying slash), otherwise
    the prefix/suffix dividing slash index. -/
def tarUstarSplitModel (s : List Nat) : Int :=
  if s.length ≤ 100 then -2
  else if s.length > 256 then -1
  else
    let limit := Nat.min (s.length - 1) 155
    match tarUstarScanFind s s.length limit with
    | some k => Int.ofNat k
    | none => -1

theorem tarUstarSplitModel_short (s : List Nat) (h : s.length ≤ 100) :
    tarUstarSplitModel s = -2 := by
  simp [tarUstarSplitModel, h]

theorem tarUstarSplitModel_too_long (s : List Nat) (h : s.length > 256) :
    tarUstarSplitModel s = -1 := by
  have hnot : ¬ s.length ≤ 100 := by omega
  simp [tarUstarSplitModel, hnot, h]

theorem tarUstarScanFind_sound (s : List Nat) (size : Nat) :
    ∀ i k, tarUstarScanFind s size i = some k →
      k ≤ i ∧ k ≤ 155 ∧ s.getD k 0 = 47 ∧
        0 < size - k - 1 ∧ size - k - 1 ≤ 100 := by
  intro i
  induction i with
  | zero =>
      intro k h
      simp [tarUstarScanFind] at h
  | succ n ih =>
      intro k h
      unfold tarUstarScanFind at h
      by_cases hs : s.getD (n + 1) 0 = 47
      · rw [if_pos hs] at h
        by_cases hc : 0 < size - (n + 1) - 1 ∧
            size - (n + 1) - 1 ≤ 100 ∧ n + 1 ≤ 155
        · rw [if_pos hc] at h
          simp at h
          subst k
          exact ⟨by omega, hc.2.2, hs, hc.1, hc.2.1⟩
        · rw [if_neg hc] at h
          have rest := ih k h
          exact ⟨by omega, rest.2.1, rest.2.2.1, rest.2.2.2.1,
            rest.2.2.2.2⟩
      · rw [if_neg hs] at h
        have rest := ih k h
        exact ⟨by omega, rest.2.1, rest.2.2.1, rest.2.2.2.1,
          rest.2.2.2.2⟩

theorem tarUstarSplitModel_pos_valid (s : List Nat) (k : Nat)
    (h : tarUstarSplitModel s = Int.ofNat k) :
    k ≤ 155 ∧ s.getD k 0 = 47 ∧
      0 < s.length - k - 1 ∧ s.length - k - 1 ≤ 100 := by
  unfold tarUstarSplitModel at h
  by_cases hs : s.length ≤ 100
  · simp [hs] at h
  · rw [if_neg hs] at h
    by_cases hl : s.length > 256
    · simp [hl] at h
    · rw [if_neg hl] at h
      cases hscan : tarUstarScanFind s s.length
          (Nat.min (s.length - 1) 155) with
      | none => simp [hscan] at h
      | some j =>
          simp [hscan] at h
          have hjk : j = k := Int.ofNat.inj h
          subst j
          have hsnd := tarUstarScanFind_sound s s.length
            (Nat.min (s.length - 1) 155) k hscan
          obtain ⟨hle, h155, hslash, hsufpos, hsufle⟩ := hsnd
          exact ⟨Nat.le_trans hle (Nat.min_le_right _ _), hslash, hsufpos, hsufle⟩

theorem tarUstarSplitModel_examples :
    tarUstarSplitModel (List.replicate 5 112 ++ [47] ++
      List.replicate 95 115) = 5 ∧
    tarUstarSplitModel (List.replicate 155 101 ++ [47] ++
      List.replicate 100 102) = 155 ∧
    tarUstarSplitModel (List.replicate 5 112 ++ [47] ++
      List.replicate 101 115) = -1 ∧
    tarUstarSplitModel (List.replicate 101 115) = -1 ∧
    tarUstarSplitModel (List.replicate 100 115) = -2 ∧
    tarUstarSplitModel [] = -2 := by decide

/-! ### TAR PAX record sizing (`tar.x:681-692`) -/

def tarPaxRecordBase (key value : List Nat) : Nat :=
  key.length + value.length + 3

def tarPaxRecordInitialSize (key value : List Nat) : Nat :=
  let base := tarPaxRecordBase key value
  base + (zipDecDigits base).length

def tarPaxRecordFinalSize (key value : List Nat) : Nat :=
  let base := tarPaxRecordBase key value
  let s1 := base + (zipDecDigits base).length
  let len1 := base + (zipDecDigits s1).length
  if len1 = s1 then s1 else len1

def tarPaxRecordText (key value : List Nat) (size : Nat) : List Nat :=
  zipDecDigits size ++ [32] ++ key ++ [61] ++ value ++ [10]

theorem tarPaxRecordText_length (key value : List Nat) (size : Nat) :
    (tarPaxRecordText key value size).length =
      (zipDecDigits size).length + key.length + value.length + 3 := by
  simp [tarPaxRecordText]
  omega

theorem tarPaxRecordText_length_ge (key value : List Nat) (size : Nat) :
    key.length + value.length + 3 ≤
      (tarPaxRecordText key value size).length := by
  rw [tarPaxRecordText_length]
  omega

theorem tarPaxRecordBase_ge_three (key value : List Nat) :
    3 ≤ tarPaxRecordBase key value := by
  unfold tarPaxRecordBase
  omega

theorem tarPaxRecordFinalSize_examples :
    tarPaxRecordFinalSize [112,97,116,104]
      [102,111,111,47,98,97,114,46,116,120,116] = 20 ∧
    (tarPaxRecordText [112,97,116,104]
      [102,111,111,47,98,97,114,46,116,120,116]
      (tarPaxRecordFinalSize [112,97,116,104]
        [102,111,111,47,98,97,114,46,116,120,116])).length = 20 ∧
    tarPaxRecordFinalSize [] [] = 4 ∧
    (tarPaxRecordText [] [] (tarPaxRecordFinalSize [] [])).length = 4 := by decide

/-- Boundary where the initial digit count increases after adding the length
    prefix; the corrective second pass in `tar_pax_record` produces size 11. -/
theorem tarPaxRecordFinalSize_boundary :
    tarPaxRecordInitialSize [97,98,99,100,101] [102] = 10 ∧
    tarPaxRecordFinalSize [97,98,99,100,101] [102] = 11 ∧
    (tarPaxRecordText [97,98,99,100,101] [102]
      (tarPaxRecordFinalSize [97,98,99,100,101] [102])).length = 11 := by
  decide

/-! ### TAR format detection and header-name prefix handling (`tar.x:315-361`) -/

def tarDetectFormat (magic : List Nat) : Nat :=
  if magic = [117, 115, 116, 97, 114] then 4
  else if magic = [117, 115, 116, 97, 114, 32] then 3
  else 0

theorem tarDetectFormat_ustar :
    tarDetectFormat [117, 115, 116, 97, 114] = 4 := by decide

theorem tarDetectFormat_gnu :
    tarDetectFormat [117, 115, 116, 97, 114, 32] = 3 := by decide

theorem tarDetectFormat_examples :
    tarDetectFormat [] = 0 ∧
    tarDetectFormat [117, 115, 116, 97, 114, 0] = 0 ∧
    tarDetectFormat [117, 115, 116, 97, 114, 33] = 0 := by decide

def tarHeaderNameModel (format : Nat) (name prefixBytes : List Nat) : List Nat :=
  if format = 4 ∧ 0 < prefixBytes.length then
    prefixBytes ++ [47] ++ name
  else name

theorem tarHeaderNameModel_ustar (name prefixBytes : List Nat)
    (h : 0 < prefixBytes.length) :
    tarHeaderNameModel 4 name prefixBytes =
      prefixBytes ++ [47] ++ name := by
  simp [tarHeaderNameModel, h]

theorem tarHeaderNameModel_ustar_no_prefix (name : List Nat) :
    tarHeaderNameModel 4 name [] = name := by
  simp [tarHeaderNameModel]

theorem tarHeaderNameModel_gnu (name prefixBytes : List Nat) :
    tarHeaderNameModel 3 name prefixBytes = name := by
  simp [tarHeaderNameModel]

/-! ### TAR signed checksum fallback (`tar.x:264-275`) -/

def tarSignedChecksumByte (block : List Nat) (i : Nat) : Int :=
  let b := tarChecksumByte block i
  if 128 ≤ b then (b : Int) - 256 else (b : Int)

def tarSignedChecksumLoop (block : List Nat) (i : Nat) : Nat → Int
  | 0 => 0
  | n + 1 => tarSignedChecksumByte block i +
      tarSignedChecksumLoop block (i + 1) n

def tarHeaderSignedChecksum (block : List Nat) : Int :=
  tarSignedChecksumLoop block 0 512

theorem tarSignedChecksumByte_bounds (block : List Nat) (i : Nat) :
    -128 ≤ tarSignedChecksumByte block i ∧
      tarSignedChecksumByte block i ≤ 255 := by
  unfold tarSignedChecksumByte
  have hb := tarChecksumByte_le block i
  by_cases h : 128 ≤ tarChecksumByte block i
  · simp [h]
    omega
  · simp [h]
    omega

theorem tarSignedChecksumLoop_bounds (block : List Nat) (i n : Nat) :
    -128 * (n : Int) ≤ tarSignedChecksumLoop block i n ∧
      tarSignedChecksumLoop block i n ≤ 255 * (n : Int) := by
  induction n generalizing i with
  | zero => simp [tarSignedChecksumLoop]
  | succ n ih =>
      unfold tarSignedChecksumLoop
      obtain ⟨hb1, hb2⟩ := tarSignedChecksumByte_bounds block i
      obtain ⟨hr1, hr2⟩ := ih (i + 1)
      have hcast : ((n + 1 : Nat) : Int) = (n : Int) + 1 := by
        simp
      rw [hcast]
      constructor <;> omega

theorem tarHeaderSignedChecksum_bounds (block : List Nat) :
    -65536 ≤ tarHeaderSignedChecksum block ∧
      tarHeaderSignedChecksum block ≤ 130560 := by
  unfold tarHeaderSignedChecksum
  have h := tarSignedChecksumLoop_bounds block 0 512
  have h1 : (-128 : Int) * ((512 : Nat) : Int) = -65536 := by decide
  have h2 : (255 : Int) * ((512 : Nat) : Int) = 130560 := by decide
  rw [h1, h2] at h
  exact h

theorem tarSignedChecksumByte_le_unsigned (block : List Nat) (i : Nat) :
    tarSignedChecksumByte block i ≤ (tarChecksumByte block i : Int) := by
  unfold tarSignedChecksumByte
  by_cases h : 128 ≤ tarChecksumByte block i <;> simp [h] <;> omega

theorem tarSignedChecksumLoop_le_unsigned (block : List Nat) (i n : Nat) :
    tarSignedChecksumLoop block i n ≤ (tarChecksumLoop block i n : Int) := by
  induction n generalizing i with
  | zero => simp [tarSignedChecksumLoop, tarChecksumLoop]
  | succ n ih =>
      unfold tarSignedChecksumLoop tarChecksumLoop
      have hb := tarSignedChecksumByte_le_unsigned block i
      have hr := ih (i + 1)
      push_cast
      omega

theorem tarHeaderSignedChecksum_le_unsigned (block : List Nat) :
    tarHeaderSignedChecksum block ≤ (tarHeaderChecksum block : Int) := by
  unfold tarHeaderSignedChecksum tarHeaderChecksum
  exact tarSignedChecksumLoop_le_unsigned block 0 512

def tarChecksumAcceptedModel (block : List Nat) (stored : Int) : Bool :=
  decide (stored = (tarHeaderChecksum block : Int) ∨
    stored = tarHeaderSignedChecksum block)

theorem tarChecksumAcceptedModel_unsigned (block : List Nat) :
    tarChecksumAcceptedModel block (tarHeaderChecksum block : Int) = true := by
  unfold tarChecksumAcceptedModel
  rw [decide_eq_true_eq]
  exact Or.inl rfl

theorem tarChecksumAcceptedModel_signed (block : List Nat) :
    tarChecksumAcceptedModel block (tarHeaderSignedChecksum block) = true := by
  unfold tarChecksumAcceptedModel
  rw [decide_eq_true_eq]
  exact Or.inr rfl

theorem tarChecksumAcceptedModel_reject (block : List Nat) (stored : Int)
    (h1 : stored ≠ (tarHeaderChecksum block : Int))
    (h2 : stored ≠ tarHeaderSignedChecksum block) :
    tarChecksumAcceptedModel block stored = false := by
  unfold tarChecksumAcceptedModel
  rw [decide_eq_false_iff_not]
  intro h
  exact h.elim h1 h2

def tarHighChecksumBlock : List Nat := 233 :: List.replicate 511 0

theorem tarChecksum_high_byte_example :
    tarHeaderChecksum tarHighChecksumBlock = 489 ∧
    tarHeaderSignedChecksum tarHighChecksumBlock = 233 ∧
    tarChecksumAcceptedModel tarHighChecksumBlock 233 = true ∧
    tarChecksumAcceptedModel tarHighChecksumBlock 489 = true ∧
    tarChecksumAcceptedModel tarHighChecksumBlock 234 = false := by decide

/-! ### TAR writer format planning (`tar.x:855-893`) -/

def tarNormalizeFormat (format : Nat) : Nat :=
  if format = 1 then 4 else format

/-- Plan codes: 0 raw, 1 GNU, 2 PAX, 3 plain USTAR header, 5 error. -/
def tarWritePlanModel (isRaw : Bool) (format : Nat) (fits : Bool)
    (needsPax : Bool) (longUser : Bool) : Nat :=
  let f := tarNormalizeFormat format
  if isRaw then 0
  else if f = 3 then (if longUser then 5 else 1)
  else if f = 2 then (if needsPax then 2 else 3)
  else if f = 4 then (if fits then 3 else 5)
  else (if fits then 3 else 2)

theorem tarWritePlanModel_raw (format : Nat) (fits needsPax longUser : Bool) :
    tarWritePlanModel true format fits needsPax longUser = 0 := by
  simp [tarWritePlanModel]

theorem tarWritePlanModel_gnu (fits needsPax longUser : Bool) :
    tarWritePlanModel false 3 fits needsPax longUser =
      (if longUser then 5 else 1) := by
  simp [tarWritePlanModel, tarNormalizeFormat]

theorem tarWritePlanModel_gnu_long_user_reject :
    tarWritePlanModel false 3 true false true = 5 := by
  simp [tarWritePlanModel, tarNormalizeFormat]

theorem tarWritePlanModel_pax (fits needsPax longUser : Bool) :
    tarWritePlanModel false 2 fits needsPax longUser =
      (if needsPax then 2 else 3) := by
  simp [tarWritePlanModel, tarNormalizeFormat]

theorem tarWritePlanModel_ustar (fits needsPax longUser : Bool) :
    tarWritePlanModel false 4 fits needsPax longUser =
      (if fits then 3 else 5) := by
  simp [tarWritePlanModel, tarNormalizeFormat]

theorem tarWritePlanModel_alias_ustar (fits needsPax longUser : Bool) :
    tarWritePlanModel false 1 fits needsPax longUser =
      (if fits then 3 else 5) := by
  simp [tarWritePlanModel, tarNormalizeFormat]

theorem tarWritePlanModel_auto (fits needsPax longUser : Bool) :
    tarWritePlanModel false 0 fits needsPax longUser =
      (if fits then 3 else 2) := by
  simp [tarWritePlanModel, tarNormalizeFormat]

theorem tarWritePlanModel_examples :
    tarWritePlanModel false 4 true false false = 3 ∧
    tarWritePlanModel false 4 false false false = 5 ∧
    tarWritePlanModel false 0 false false false = 2 ∧
    tarWritePlanModel false 2 true false false = 3 ∧
    tarWritePlanModel false 2 true true false = 2 ∧
    tarWritePlanModel false 3 true false false = 1 := by decide

/-! ### gzip writer flags and multistream continuation (`gzip.x`, `compression.x`) -/

def gzipWriterFlagsModel (extraLen nameLen commentLen : Nat) : Nat :=
  (if 0 < extraLen then 4 else 0) |||
  (if 0 < nameLen then 8 else 0) |||
  (if 0 < commentLen then 16 else 0)

theorem gzipWriterFlagsModel_examples :
    gzipWriterFlagsModel 0 0 0 = 0 ∧
    gzipWriterFlagsModel 1 0 0 = 4 ∧
    gzipWriterFlagsModel 0 1 0 = 8 ∧
    gzipWriterFlagsModel 0 0 1 = 16 ∧
    gzipWriterFlagsModel 1 1 1 = 28 := by decide

theorem gzipWriterFlagsModel_lt32 (extraLen nameLen commentLen : Nat) :
    gzipWriterFlagsModel extraLen nameLen commentLen < 32 := by
  unfold gzipWriterFlagsModel
  by_cases he : 0 < extraLen <;> by_cases hn : 0 < nameLen <;>
    by_cases hc : 0 < commentLen <;> simp [he, hn, hc]

/-- `compression_gzip_decompress_mode` loop condition: continue when
    multistream is enabled and the next member offset is below total. -/
def gzipContinueModel (multistream : Bool) (nextOffset total : Nat) : Bool :=
  multistream && decide (nextOffset < total)

theorem gzipContinueModel_multistream_more (nextOffset total : Nat)
    (h : nextOffset < total) :
    gzipContinueModel true nextOffset total = true := by
  simp [gzipContinueModel, h]

theorem gzipContinueModel_multistream_end (nextOffset total : Nat)
    (h : ¬ nextOffset < total) :
    gzipContinueModel true nextOffset total = false := by
  simp [gzipContinueModel, h]

theorem gzipContinueModel_single (nextOffset total : Nat) :
    gzipContinueModel false nextOffset total = false := by
  simp [gzipContinueModel]

/-! ## DEFLATE payload loops (stored, fixed, dynamic), LZW loops, TAR/ZIP/GZIP byte assembly and zlib checksum framing

This follow-up section replaces several section-7 placeholders with concrete
pure models of the byte/bit loops represented in the compression modules:
stored-block payload copy and block chunking, fixed Huffman decode and the
`inflate_codes` literal/match loop, dynamic-header metadata and repeat-loop
bounds, LZW code reader and encoder table/width/output transitions, TAR PAX
parsing and 512-byte header/writer assembly, ZIP local/central/EOCD emission
and scan laws, gzip member header/trailer validation loop, and zlib checksum
framing. -/

/-! ### DEFLATE stored payload extraction and chunked emission (`compression.x:393-417`, `631-668`) -/

theorem readU16LE_eq_sum (bs : List Nat) (off : Nat) :
    readU16LE bs off = getByte bs off + 256 * getByte bs (off + 1) := by
  unfold readU16LE
  have hb : getByte bs off < 2 ^ 8 := by
    have h := getByte_lt bs off
    have h8 : (2 : Nat) ^ 8 = 256 := by decide
    omega
  rw [or_shift_eq_add (getByte bs (off + 1)) (getByte bs off) 8 hb, Nat.shiftLeft_eq]
  have h8 : (2 : Nat) ^ 8 = 256 := by decide
  rw [h8, Nat.mul_comm (getByte bs (off + 1)) 256]
  omega

theorem readU16LE_lt (bs : List Nat) (off : Nat) : readU16LE bs off < 65536 := by
  rw [readU16LE_eq_sum]
  have h0 := getByte_lt bs off
  have h1 := getByte_lt bs (off + 1)
  omega

def maskBytes : List Nat → List Nat
  | [] => []
  | b :: bs => (b &&& 255) :: maskBytes bs

theorem maskBytes_length (bs : List Nat) : (maskBytes bs).length = bs.length := by
  induction bs with
  | nil => rfl
  | cons b bs ih => simp [maskBytes, ih]

theorem maskBytes_idem (bs : List Nat) : maskBytes (maskBytes bs) = maskBytes bs := by
  induction bs with
  | nil => rfl
  | cons b bs ih =>
      simp only [maskBytes, and255_idem, ih]

theorem maskBytes_lt256 (bs : List Nat) (h : ∀ b ∈ bs, b < 256) :
    ∀ b ∈ maskBytes bs, b < 256 := by
  induction bs with
  | nil => intro b hb; simp [maskBytes] at hb
  | cons x xs ih =>
      intro b hb
      simp only [maskBytes, List.mem_cons] at hb
      rcases hb with hb | hb
      · subst hb; exact and255_lt x
      · exact ih (fun y hy => h y (by simp [hy])) b hb

theorem maskBytes_getByte (bs : List Nat) (i : Nat) :
    getByte (maskBytes bs) i = getByte bs i := by
  induction bs generalizing i with
  | nil => simp [maskBytes, getByte]
  | cons b bs ih =>
      cases i with
      | zero => simp [maskBytes, getByte, and255_idem]
      | succ j =>
          have h1 : getByte (maskBytes (b :: bs)) (j + 1) =
              getByte (maskBytes bs) j := by
            change getByte ((b &&& 255) :: maskBytes bs) (j + 1) = getByte (maskBytes bs) j
            exact getByte_cons_succ (b &&& 255) (maskBytes bs) j
          have h2 : getByte (b :: bs) (j + 1) = getByte bs j :=
            getByte_cons_succ b bs j
          rw [h1, h2, ih j]

theorem getByte_and255 (bs : List Nat) (i : Nat) :
    getByte bs i &&& 255 = getByte bs i := by
  unfold getByte
  exact and255_idem _

/-- Copy loop of `compression_inflate_stored` (`bytes.append(out, data[byte_pos + index])`). -/
def storedCopyFuel (data : List Nat) (src : Nat) (out : List Nat) : Nat → List Nat
  | 0 => out
  | n + 1 => storedCopyFuel data (src + 1) (out ++ [getByte data src]) n

theorem storedCopyFuel_length (data : List Nat) (src n : Nat) (out : List Nat) :
    (storedCopyFuel data src out n).length = out.length + n := by
  induction n generalizing src out with
  | zero => simp [storedCopyFuel]
  | succ n ih =>
      simp only [storedCopyFuel]
      rw [ih, List.length_append]
      simp
      omega

theorem storedCopyFuel_append (data : List Nat) (src n : Nat) (out : List Nat) :
    storedCopyFuel data src out n = out ++ storedCopyFuel data src [] n := by
  induction n generalizing src out with
  | zero => simp [storedCopyFuel]
  | succ n ih =>
      simp only [storedCopyFuel]
      rw [ih (src + 1) (out ++ [getByte data src])]
      simp only [List.nil_append]
      rw [ih (src + 1) [getByte data src]]
      simp only [List.append_assoc, List.cons_append, List.nil_append]

theorem take_append_self (xs ys : List Nat) : (xs ++ ys).take xs.length = xs := by
  induction xs with
  | nil => simp
  | cons x xs ih => simp [List.take_succ_cons, ih]

theorem maskBytes_sliceRange_succ (data : List Nat) (src n : Nat)
    (h : src + n + 1 ≤ data.length) :
    maskBytes (sliceRange data src (src + (n + 1))) =
      getByte data src :: maskBytes (sliceRange data (src + 1) (src + 1 + n)) := by
  have hsrc : src < data.length := by omega
  have hdrop := List.drop_eq_getElem_cons (i := src) (l := data) hsrc
  have hgd : data.getD src 0 = data[src] := by
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hsrc]; simp
  have hget : getByte data src = data[src] &&& 255 := by
    unfold getByte; rw [hgd]
  unfold sliceRange
  rw [show src + (n + 1) - src = n + 1 by omega]
  rw [show src + 1 + n - (src + 1) = n by omega]
  rw [hdrop]
  have htake : (data[src] :: data.drop (src + 1)).take (n + 1) =
      data[src] :: (data.drop (src + 1)).take n := by
    simp only [List.take_succ_cons]
  rw [htake]
  simp only [maskBytes, hget]

theorem storedCopyFuel_slice (data : List Nat) (src n : Nat)
    (h : src + n ≤ data.length) :
    storedCopyFuel data src [] n = maskBytes (sliceRange data src (src + n)) := by
  induction n generalizing src with
  | zero => simp [storedCopyFuel, sliceRange, maskBytes]
  | succ n ih =>
      have hsrc : src < data.length := by omega
      simp only [storedCopyFuel, List.nil_append]
      rw [storedCopyFuel_append data (src + 1) n [getByte data src]]
      rw [ih (src + 1) (by omega)]
      rw [maskBytes_sliceRange_succ data src n (by omega)]
      rfl

theorem storedCopyFuel_nil_lt256 (data : List Nat) (src n : Nat) :
    ∀ b ∈ storedCopyFuel data src [] n, b < 256 := by
  induction n generalizing src with
  | zero => simp [storedCopyFuel]
  | succ n ih =>
      intro b hb
      simp only [storedCopyFuel, List.nil_append] at hb
      rw [storedCopyFuel_append data (src + 1) n [getByte data src]] at hb
      rw [List.mem_append] at hb
      rcases hb with hb | hb
      · rw [List.mem_singleton] at hb; subst hb
        exact getByte_lt data src
      · exact ih (src + 1) b hb

theorem storedCopyFuel_lt256 (data : List Nat) (src n : Nat) (out : List Nat)
    (hout : ∀ b ∈ out, b < 256) :
    ∀ b ∈ storedCopyFuel data src out n, b < 256 := by
  rw [storedCopyFuel_append]
  intro b hb
  rw [List.mem_append] at hb
  rcases hb with hb | hb
  · exact hout b hb
  · exact storedCopyFuel_nil_lt256 data src n b hb

/-- Exact model of `compression_inflate_stored` after the 3-bit block header has
    been consumed and aligned: `pos` is the reader's `byte_pos` at LEN/NLEN. -/
def inflateStoredModel (data : List Nat) (pos : Nat) (out : List Nat) (maxOut : Nat) :
    Option (List Nat × Nat) :=
  if pos + 4 > data.length then none
  else
    let len := readU16LE data pos
    let nlen := readU16LE data (pos + 2)
    if storedCheck len nlen = false then none
    else if pos + 4 + len > data.length then none
    else if out.length + len > maxOut then none
    else some (out ++ maskBytes (sliceRange data (pos + 4) (pos + 4 + len)), pos + 4 + len)

theorem inflateStoredModel_some_spec (data : List Nat) (pos : Nat) (out : List Nat)
    (maxOut : Nat) (out' : List Nat) (pos' : Nat)
    (h : inflateStoredModel data pos out maxOut = some (out', pos')) :
    let len := readU16LE data pos
    pos + 4 ≤ data.length ∧
      storedCheck len (readU16LE data (pos + 2)) = true ∧
      pos + 4 + len ≤ data.length ∧
      out.length + len ≤ maxOut ∧
      out' = out ++ maskBytes (sliceRange data (pos + 4) (pos + 4 + len)) ∧
      pos' = pos + 4 + len ∧
      out'.length = out.length + len ∧
      out'.length ≤ maxOut ∧
      pos' ≤ data.length ∧
      out'.take out.length = out := by
  unfold inflateStoredModel at h
  by_cases hh : pos + 4 > data.length
  · simp [hh] at h
  · rw [if_neg hh] at h
    by_cases hc : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) = false
    · simp [hc] at h
    · rw [if_neg hc] at h
      by_cases htr : pos + 4 + readU16LE data pos > data.length
      · simp [htr] at h
      · rw [if_neg htr] at h
        by_cases hlim : out.length + readU16LE data pos > maxOut
        · simp [hlim] at h
        · rw [if_neg hlim] at h
          injection h with hp
          injection hp with hout hpos
          subst hout
          subst hpos
          have hcb : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) = true := by
            cases hval : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) with
            | false => exact absurd hval hc
            | true => rfl
          refine ⟨Nat.le_of_not_gt hh, hcb, Nat.le_of_not_gt htr,
            Nat.le_of_not_gt hlim, rfl, rfl, ?_, ?_, ?_, ?_⟩
          · have hs := sliceRange_length_of_le data (pos + 4)
                (pos + 4 + readU16LE data pos) (Nat.le_of_not_gt htr)
            rw [List.length_append, maskBytes_length]
            omega
          · have hs := sliceRange_length_of_le data (pos + 4)
                (pos + 4 + readU16LE data pos) (Nat.le_of_not_gt htr)
            rw [List.length_append, maskBytes_length]
            omega
          · exact Nat.le_of_not_gt htr
          · rw [take_append_self]

theorem inflateStoredModel_accept (data : List Nat) (pos : Nat) (out : List Nat)
    (maxOut : Nat)
    (h4 : pos + 4 ≤ data.length)
    (hchk : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) = true)
    (htr : pos + 4 + readU16LE data pos ≤ data.length)
    (hlim : out.length + readU16LE data pos ≤ maxOut) :
    inflateStoredModel data pos out maxOut =
      some (out ++ maskBytes (sliceRange data (pos + 4) (pos + 4 + readU16LE data pos)),
        pos + 4 + readU16LE data pos) := by
  unfold inflateStoredModel
  have hn4 : ¬ pos + 4 > data.length := by omega
  rw [if_neg hn4]
  have hcf : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) ≠ false := by
    rw [hchk]; decide
  rw [if_neg hcf]
  have hntr : ¬ pos + 4 + readU16LE data pos > data.length := by omega
  rw [if_neg hntr]
  have hnlim : ¬ out.length + readU16LE data pos > maxOut := by omega
  rw [if_neg hnlim]

theorem inflateStoredModel_none_header (data : List Nat) (pos : Nat) (out : List Nat)
    (maxOut : Nat) (h : pos + 4 > data.length) :
    inflateStoredModel data pos out maxOut = none := by
  unfold inflateStoredModel
  rw [if_pos h]

theorem inflateStoredModel_none_length (data : List Nat) (pos : Nat) (out : List Nat)
    (maxOut : Nat) (h : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) = false) :
    inflateStoredModel data pos out maxOut = none := by
  unfold inflateStoredModel
  by_cases hh : pos + 4 > data.length
  · rw [if_pos hh]
  · rw [if_neg hh, if_pos h]

theorem inflateStoredModel_none_truncated (data : List Nat) (pos : Nat) (out : List Nat)
    (maxOut : Nat)
    (h4 : pos + 4 ≤ data.length)
    (hchk : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) = true)
    (h : pos + 4 + readU16LE data pos > data.length) :
    inflateStoredModel data pos out maxOut = none := by
  unfold inflateStoredModel
  have hh2 : ¬ pos + 4 > data.length := by omega
  have hcf : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) ≠ false := by
    rw [hchk]; decide
  rw [if_neg hh2, if_neg hcf, if_pos h]

theorem inflateStoredModel_none_limit (data : List Nat) (pos : Nat) (out : List Nat)
    (maxOut : Nat)
    (hchk : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) = true)
    (htr : pos + 4 + readU16LE data pos ≤ data.length)
    (h : out.length + readU16LE data pos > maxOut) :
    inflateStoredModel data pos out maxOut = none := by
  unfold inflateStoredModel
  have hh : ¬ pos + 4 > data.length := by omega
  have hcf : storedCheck (readU16LE data pos) (readU16LE data (pos + 2)) ≠ false := by
    rw [hchk]; decide
  have hntr : ¬ pos + 4 + readU16LE data pos > data.length := by omega
  rw [if_neg hh, if_neg hcf, if_neg hntr, if_pos h]

/-- One byte-level stored block: header byte `final` (BFINAL low bit, BTYPE 00),
    LEN/NLEN little-endian, then masked payload bytes. -/
def storedBlockBytes (isFinal : Bool) (payload : List Nat) : List Nat :=
  storedBlockHeaderBytes isFinal payload.length ++ maskBytes payload

theorem storedBlockBytes_length (isFinal : Bool) (payload : List Nat) :
    (storedBlockBytes isFinal payload).length = 5 + payload.length := by
  unfold storedBlockBytes
  rw [List.length_append, storedBlockHeaderBytes_length, maskBytes_length]

theorem storedBlockBytes_header_eq (isFinal : Bool) (payload : List Nat) :
    storedBlockBytes isFinal payload =
      [(if isFinal then 1 else 0), payload.length &&& 255,
        (payload.length >>> 8) &&& 255,
        storedNlen payload.length &&& 255,
        (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload := by
  rfl

theorem inflateStoredModel_storedBlockBytes (isFinal : Bool) (payload : List Nat)
    (maxOut : Nat) (hlen : payload.length < 65536) (hmax : payload.length ≤ maxOut) :
    inflateStoredModel (storedBlockBytes isFinal payload) 1 [] maxOut =
      some (maskBytes payload, 5 + payload.length) := by
  rw [storedBlockBytes_header_eq]
  have hlen5 : (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload).length) =
      5 + payload.length := by
    rw [List.length_append, maskBytes_length]; rfl
  have hpos : 1 + 4 ≤ (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload).length) := by
    rw [hlen5]; omega
  have hget1 : getByte (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 1 =
      payload.length &&& 255 := by simp [getByte, and255_idem]
  have hget2 : getByte (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 2 =
      (payload.length >>> 8) &&& 255 := by simp [getByte, and255_idem]
  have hget3 : getByte (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 3 =
      storedNlen payload.length &&& 255 := by simp [getByte, and255_idem]
  have hget4 : getByte (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 4 =
      (storedNlen payload.length >>> 8) &&& 255 := by simp [getByte, and255_idem]
  have hread1 : readU16LE (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 1 =
      payload.length := by
    rw [readU16LE]
    simp only [show (1 + 1 : Nat) = 2 from rfl, hget1, hget2]
    exact byte_decomp16 payload.length hlen
  have hread2 : readU16LE (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 3 =
      storedNlen payload.length := by
    rw [readU16LE]
    simp only [show (3 + 1 : Nat) = 4 from rfl, hget3, hget4]
    exact byte_decomp16 (storedNlen payload.length) (storedNlen_lt payload.length hlen)
  have hchk : storedCheck (readU16LE (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 1)
      (readU16LE (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 3) = true := by
    rw [hread1, hread2]
    unfold storedCheck storedNlen
    simp
  have hslice : sliceRange (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 5 (5 + payload.length) =
      maskBytes payload := by
    unfold sliceRange
    rw [show 5 + payload.length - 5 = payload.length by omega]
    have hdrop : (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)).drop 5 =
      maskBytes payload := by
      rw [List.drop_append]; simp
    rw [hdrop]
    rw [List.take_of_length_le (by simp [maskBytes_length])]
  have hacc := inflateStoredModel_accept
    (data := (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)))
    (pos := 1) (out := []) (maxOut := maxOut)
    (by omega) hchk (by rw [hread1, hlen5]; omega) (by rw [hread1]; simp; exact hmax)
  rw [hacc]
  rw [hread1]
  change some ([] ++ maskBytes (sliceRange (([((if isFinal then 1 else 0)),
      payload.length &&& 255, (payload.length >>> 8) &&& 255,
      storedNlen payload.length &&& 255,
      (storedNlen payload.length >>> 8) &&& 255] ++ maskBytes payload)) 5 (5 + payload.length)),
      5 + payload.length) = some (maskBytes payload, 5 + payload.length)
  rw [hslice]
  simp [maskBytes_idem]

/-- Split a byte list into the stored-block chunks of
    `compression_deflate_stored`: 65535-byte chunks with `final` true only on
    the last chunk. -/
def storedChunkListFuel (fuel : Nat) (bs : List Nat) : List (Bool × List Nat) :=
  match fuel with
  | 0 => []
  | f + 1 =>
      match bs with
      | [] => []
      | _ =>
          let c := bs.take 65535
          let rest := bs.drop 65535
          (rest.isEmpty, c) :: storedChunkListFuel f rest

def storedChunkList (bs : List Nat) : List (Bool × List Nat) :=
  storedChunkListFuel bs.length bs

theorem sub65535_pred_le (n : Nat) : n + 1 - 65535 ≤ n := by
  by_cases h : 65535 ≤ n + 1
  · omega
  · have h' : n + 1 ≤ 65535 := by omega
    rw [Nat.sub_eq_zero_of_le h']
    exact Nat.zero_le n

theorem storedChunkListFuel_nil (fuel : Nat) :
    storedChunkListFuel fuel [] = [] := by
  cases fuel <;> rfl

theorem storedChunkListFuel_chunk_bounds (fuel : Nat) (bs : List Nat)
    (hb : bs.length ≤ fuel + 1) :
    ∀ p ∈ storedChunkListFuel fuel bs,
      0 < p.2.length ∧ p.2.length ≤ 65535 := by
  induction fuel generalizing bs with
  | zero =>
      intro p hp
      simp [storedChunkListFuel] at hp
  | succ fuel ih =>
      cases bs with
      | nil => simp [storedChunkListFuel]
      | cons b rest =>
          unfold storedChunkListFuel
          dsimp only
          intro p hp
          rw [List.mem_cons] at hp
          rcases hp with hp | hp
          · subst hp
            constructor
            · change 0 < ((b :: rest).take 65535).length
              rw [List.length_take]
              exact Nat.lt_min.mpr ⟨by decide, by simp⟩
            · change ((b :: rest).take 65535).length ≤ 65535
              rw [List.length_take]
              exact Nat.min_le_left _ _
          · apply ih ((b :: rest).drop 65535)
            · have hdlen : ((b :: rest).drop 65535).length = (b :: rest).length - 65535 := by
                rw [List.length_drop]
              simp only [List.length_cons] at hb
              rw [hdlen]
              simp only [List.length_cons]
              have hsub := sub65535_pred_le rest.length
              omega
            · exact hp

/-! ### Fixed Huffman decoding, fixed distance decoding and the literal/match payload loop -/

theorem storedChunkList_chunk_bounds (bs : List Nat) :
    ∀ p ∈ storedChunkList bs, 0 < p.2.length ∧ p.2.length ≤ 65535 :=
  storedChunkListFuel_chunk_bounds bs.length bs (by omega)

theorem storedChunkListFuel_flatten (fuel : Nat) (bs : List Nat)
    (hf : fuel ≥ bs.length) :
    ((storedChunkListFuel fuel bs).map (fun p => p.2)).flatten = bs := by
  induction fuel generalizing bs with
  | zero =>
      cases bs with
      | nil => rfl
      | cons b rest => simp at hf
  | succ fuel ih =>
      cases bs with
      | nil => rfl
      | cons b rest =>
          have hrest_le : rest.length ≤ fuel := by simp at hf; omega
          have hdrop_le : ((b :: rest).drop 65535).length ≤ fuel := by
            have hdlen : ((b :: rest).drop 65535).length = (b :: rest).length - 65535 := by
              rw [List.length_drop]
            simp only [List.length_cons] at hf
            rw [hdlen]
            simp only [List.length_cons]
            have hsub := sub65535_pred_le rest.length
            omega
          unfold storedChunkListFuel
          dsimp only
          rw [List.map_cons, List.flatten_cons]
          rw [ih ((b :: rest).drop 65535) hdrop_le]
          exact List.take_append_drop 65535 (b :: rest)

theorem storedChunkList_flatten (bs : List Nat) :
    ((storedChunkList bs).map (fun p => p.2)).flatten = bs :=
  storedChunkListFuel_flatten bs.length bs (Nat.le_refl _)

theorem storedChunkListFuel_assembled_length (fuel : Nat) (bs : List Nat)
    (hf : fuel ≥ bs.length) :
    ((storedChunkListFuel fuel bs).map (fun p => storedBlockBytes p.1 p.2)).flatten.length =
      bs.length + 5 * (storedChunkListFuel fuel bs).length := by
  induction fuel generalizing bs with
  | zero =>
      cases bs with
      | nil => simp [storedChunkListFuel]
      | cons b rest => simp at hf
  | succ fuel ih =>
      cases bs with
      | nil => simp [storedChunkListFuel]
      | cons b rest =>
          unfold storedChunkListFuel
          dsimp only
          by_cases hbig : 65535 ≤ (b :: rest).length
          · rw [List.map_cons, List.flatten_cons, List.length_append]
            rw [storedBlockBytes_length]
            have htake_len : ((b :: rest).take 65535).length = 65535 := by
              rw [List.length_take]
              have hbig' : 65535 ≤ rest.length + 1 := by simpa using hbig
              omega
            have hdrop_len : ((b :: rest).drop 65535).length = (b :: rest).length - 65535 := by
              rw [List.length_drop]
            have hf' : fuel ≥ ((b :: rest).drop 65535).length := by
              rw [hdrop_len]; simp only [List.length_cons] at hf ⊢; omega
            have hih := ih ((b :: rest).drop 65535) hf'
            simp only [List.map_cons, List.flatten_cons, List.length_append,
              List.length_cons, storedBlockBytes_length]
            rw [hih, htake_len, hdrop_len]
            simp only [List.length_cons] at hbig ⊢
            omega
          · have hbig' : rest.length + 1 < 65535 := by
              simp only [List.length_cons] at hbig
              omega
            have hnil : (b :: rest).drop 65535 = [] := by
              apply List.drop_eq_nil_of_le
              simp only [List.length_cons]
              omega
            have htake : (b :: rest).take 65535 = b :: rest := by
              apply List.take_of_length_le
              simp only [List.length_cons]
              omega
            rw [hnil, storedChunkListFuel_nil]
            rw [List.map_cons, List.flatten_cons]
            simp only [List.map_nil, List.flatten_nil, List.append_nil, List.length_cons,
              List.length_nil]
            rw [storedBlockBytes_length, htake]
            simp only [List.length_cons]
            omega

/-- Byte-level model of `compression_deflate_stored` including the empty input
    special case (`[1,0,0,255,255]`). -/
def deflateStoredModel (data : List Nat) : List Nat :=
  if data.length = 0 then [1, 0, 0, 255, 255]
  else
    ((storedChunkList data).map (fun p => storedBlockBytes p.1 p.2)).flatten

theorem deflateStoredModel_empty : deflateStoredModel [] = [1, 0, 0, 255, 255] := by
  decide

theorem storedChunkList_nil : storedChunkList [] = [] := rfl

theorem deflateStoredModel_length (data : List Nat) :
    (deflateStoredModel data).length =
      if data.length = 0 then 5
      else data.length + 5 * (storedChunkList data).length := by
  unfold deflateStoredModel
  by_cases h : data.length = 0
  · rw [if_pos h, if_pos h]
    decide
  · rw [if_neg h, if_neg h]
    exact storedChunkListFuel_assembled_length data.length data (Nat.le_refl _)

theorem deflateStoredModel_length_empty :
    (deflateStoredModel []).length = 5 := by
  have h := deflateStoredModel_length []
  simpa using h

theorem deflateStoredModel_nonempty_chunks (data : List Nat) (hne : data ≠ []) :
    1 ≤ (storedChunkList data).length := by
  have hnil : data.length ≠ 0 := by
    intro h; exact hne (List.length_eq_zero_iff.mp h)
  cases hcl : storedChunkList data with
  | nil =>
      have hf := storedChunkList_flatten data
      rw [hcl] at hf
      simp at hf
      exact False.elim (hne hf)
  | cons p ps => simp

/-! ### Fixed Huffman decoding, fixed distance decoding and the literal/match payload loop -/

/-- Bit-level decoder for the fixed literal/length Huffman tree
    (`compression_decode_symbol` specialised to RFC 1951 fixed codes). -/
def fixedDecodeSymbol (r : BRState) : Option (Nat × BRState) :=
  match brReadBitsCore r 7 with
  | none => none
  | some p =>
      if reverseBits p.1 7 < 24 then some (256 + reverseBits p.1 7, p.2)
      else
        match brReadBitsCore p.2 1 with
        | none => none
        | some q =>
            if ((reverseBits p.1 7 <<< 1) ||| q.1) < 192 then
              some (((reverseBits p.1 7 <<< 1) ||| q.1) - 48, q.2)
            else if ((reverseBits p.1 7 <<< 1) ||| q.1) < 200 then
              some (280 + (((reverseBits p.1 7 <<< 1) ||| q.1) - 192), q.2)
            else
              match brReadBitsCore q.2 1 with
              | none => none
              | some u =>
                  if 400 ≤ ((((reverseBits p.1 7 <<< 1) ||| q.1) <<< 1) ||| u.1) then
                    some (144 + (((((reverseBits p.1 7 <<< 1) ||| q.1) <<< 1) ||| u.1) - 400), u.2)
                  else none

/-- Fixed 5-bit distance decoding: the 5 stream bits are the bit reversal of
    the canonical distance code (`compression_write_distance` reverses before
    writing). -/
def fixedDistanceDecode (r : BRState) : Option (Nat × BRState) :=
  match brReadBitsCore r 5 with
  | none => none
  | some (v, r') => some (reverseBits v 5, r')

theorem brReadBitsCore_result_lt (r : BRState) (count res : Nat) (r' : BRState)
    (h : brReadBitsCore r count = some (res, r')) : res < 2 ^ count := by
  unfold brReadBitsCore at h
  by_cases hc : count = 0
  · subst hc
    rw [if_pos (rfl : (0 : Nat) = 0)] at h
    injection h with hp
    injection hp with hres _
    subst hres
    decide
  · rw [if_neg hc] at h
    cases hf : brFill r.buf r.bits r.rest count with
    | none => rw [hf] at h; simp at h
    | some t =>
        rcases t with ⟨v, bits, rest⟩
        rw [hf] at h
        injection h with hp
        injection hp with hres _
        rw [← hres]
        have hmask : (1 <<< count) - 1 = 2 ^ count - 1 := mask_eq_two_pow count
        rw [hmask, Nat.and_two_pow_sub_one_eq_mod]
        exact Nat.mod_lt _ (Nat.two_pow_pos count)

theorem fixedDecodeSymbol_bounds (r : BRState) (s : Nat) (r' : BRState)
    (h : fixedDecodeSymbol r = some (s, r')) : s ≤ 287 := by
  unfold fixedDecodeSymbol at h
  cases h7 : brReadBitsCore r 7 with
  | none => rw [h7] at h; simp at h
  | some p7 =>
      rcases p7 with ⟨v7, r7⟩
      rw [h7] at h
      dsimp only at h
      have hc7lt : reverseBits v7 7 < 128 := by
        have := reverseBits_lt v7 7
        have h128 : (2 : Nat) ^ 7 = 128 := by decide
        rwa [h128] at this
      by_cases hc7 : reverseBits v7 7 < 24
      · rw [if_pos hc7] at h
        injection h with hp
        injection hp with hs _
        subst hs
        omega
      · rw [if_neg hc7] at h
        cases h1 : brReadBitsCore r7 1 with
        | none => rw [h1] at h; simp at h
        | some p1 =>
            rcases p1 with ⟨v1, r8⟩
            rw [h1] at h
            dsimp only at h
            have hv1lt : v1 < 2 := by
              have := brReadBitsCore_result_lt r7 1 v1 r8 h1
              simpa using this
            have hc8lt : ((reverseBits v7 7 <<< 1) ||| v1) < 256 := by
              have h8 : (2 : Nat) ^ 8 = 256 := by decide
              have hshift : reverseBits v7 7 <<< 1 < 2 ^ 8 := by
                rw [Nat.shiftLeft_eq, h8]; omega
              have hv1' : v1 < 2 ^ 8 := by rw [h8]; omega
              have hlt := Nat.or_lt_two_pow hshift hv1'
              simpa [h8] using hlt
            by_cases hc8a : ((reverseBits v7 7 <<< 1) ||| v1) < 192
            · rw [if_pos hc8a] at h
              injection h with hp
              injection hp with hs _
              subst hs
              have hsub : ((reverseBits v7 7 <<< 1) ||| v1) - 48 ≤
                  ((reverseBits v7 7 <<< 1) ||| v1) := Nat.sub_le _ _
              omega
            · rw [if_neg hc8a] at h
              by_cases hc8b : ((reverseBits v7 7 <<< 1) ||| v1) < 200
              · rw [if_pos hc8b] at h
                injection h with hp
                injection hp with hs _
                subst hs
                omega
              · rw [if_neg hc8b] at h
                cases h2 : brReadBitsCore r8 1 with
                | none => rw [h2] at h; simp at h
                | some p2 =>
                    rcases p2 with ⟨v2, r9⟩
                    rw [h2] at h
                    dsimp only at h
                    have hv2lt : v2 < 2 := by
                      have := brReadBitsCore_result_lt r8 1 v2 r9 h2
                      simpa using this
                    have hc9lt :
                        ((((reverseBits v7 7 <<< 1) ||| v1) <<< 1) ||| v2) < 512 := by
                      have h9 : (2 : Nat) ^ 9 = 512 := by decide
                      have hshift : ((reverseBits v7 7 <<< 1) ||| v1) <<< 1 < 2 ^ 9 := by
                        rw [Nat.shiftLeft_eq, h9]; omega
                      have hv2' : v2 < 2 ^ 9 := by rw [h9]; omega
                      have hlt := Nat.or_lt_two_pow hshift hv2'
                      simpa [h9] using hlt
                    by_cases hc9 : 400 ≤ ((((reverseBits v7 7 <<< 1) ||| v1) <<< 1) ||| v2)
                    · rw [if_pos hc9] at h
                      injection h with hp
                      injection hp with hs _
                      subst hs
                      omega
                    · rw [if_neg hc9] at h
                      simp at h

theorem fixedDistanceDecode_bounds (r : BRState) (s : Nat) (r' : BRState)
    (h : fixedDistanceDecode r = some (s, r')) : s < 32 := by
  unfold fixedDistanceDecode at h
  cases h5 : brReadBitsCore r 5 with
  | none => rw [h5] at h; simp at h
  | some p5 =>
      rcases p5 with ⟨v, r5⟩
      rw [h5] at h
      injection h with hp
      injection hp with hs _
      subst hs
      have := reverseBits_lt v 5
      simpa using this

/-- Bytes of a written symbol stream including a trailing byte carrying any
    buffered partial bits. -/
def bwToBytes (w : BWState) : List Nat :=
  w.data ++ [w.buf &&& 255]

def fixedWriteBytes (s : Nat) : List Nat :=
  bwToBytes (fixedWriteSymbolModel bwEmpty s)

def fixedDistanceWriteBytes (s : Nat) : List Nat :=
  bwToBytes (bwWriteBitsCore bwEmpty (reverseBits s 5) 5)

/-- Bool check over all 288 fixed literal/length symbols: writing the symbol
    from an empty writer and decoding its bit stream recovers the symbol and
    consumes exactly `fixedSymbolLength` bits. -/
def fixedSymbolRoundtripCheck (s : Nat) : Bool :=
  match fixedDecodeSymbol (brEmpty (fixedWriteBytes s)) with
  | none => false
  | some (s', r') => decide (s' = s ∧
      brLen r' = brLen (brEmpty (fixedWriteBytes s)) - fixedSymbolLength s)

theorem fixedSymbolRoundtripCheck_all :
    (List.range 288).all fixedSymbolRoundtripCheck = true := by decide

theorem fixedDecodeSymbol_roundtrip (s : Nat) (h : s ≤ 287) :
    ∃ r', fixedDecodeSymbol (brEmpty (fixedWriteBytes s)) = some (s, r') ∧
      brLen r' = brLen (brEmpty (fixedWriteBytes s)) - fixedSymbolLength s := by
  have hmem : s ∈ List.range 288 := by rw [List.mem_range]; omega
  have hall := (List.all_eq_true.mp fixedSymbolRoundtripCheck_all) s hmem
  unfold fixedSymbolRoundtripCheck at hall
  cases hdec : fixedDecodeSymbol (brEmpty (fixedWriteBytes s)) with
  | none => simp [hdec] at hall
  | some p =>
      rcases p with ⟨s', r'⟩
      simp only [hdec] at hall
      have hp := of_decide_eq_true hall
      rw [hp.1]
      exact ⟨r', rfl, hp.2⟩

def fixedDistanceRoundtripCheck (s : Nat) : Bool :=
  match fixedDistanceDecode (brEmpty (fixedDistanceWriteBytes s)) with
  | none => false
  | some (s', r') => decide (s' = s ∧
      brLen r' = brLen (brEmpty (fixedDistanceWriteBytes s)) - 5)

theorem fixedDistanceRoundtripCheck_all :
    (List.range 32).all fixedDistanceRoundtripCheck = true := by decide

theorem fixedDistanceDecode_roundtrip (s : Nat) (h : s < 32) :
    ∃ r', fixedDistanceDecode (brEmpty (fixedDistanceWriteBytes s)) = some (s, r') ∧
      brLen r' = brLen (brEmpty (fixedDistanceWriteBytes s)) - 5 := by
  have hmem : s ∈ List.range 32 := by rw [List.mem_range]; omega
  have hall := (List.all_eq_true.mp fixedDistanceRoundtripCheck_all) s hmem
  unfold fixedDistanceRoundtripCheck at hall
  cases hdec : fixedDistanceDecode (brEmpty (fixedDistanceWriteBytes s)) with
  | none => simp [hdec] at hall
  | some p =>
      rcases p with ⟨s', r'⟩
      simp only [hdec] at hall
      have hp := of_decide_eq_true hall
      rw [hp.1]
      exact ⟨r', rfl, hp.2⟩

/-- LZ77 match copy loop of `compression_inflate_codes` (`compression.x:383-388`),
    recomputing the source index on the growing output so overlapping copies
    repeat the pattern. -/
def copyMatchFuel (out : List Nat) (distance : Nat) : Nat → List Nat
  | 0 => out
  | n + 1 =>
      let src := out.length - distance
      copyMatchFuel (out ++ [getByte out src]) distance n

theorem copyMatchFuel_length (out : List Nat) (distance n : Nat) :
    (copyMatchFuel out distance n).length = out.length + n := by
  induction n generalizing out with
  | zero => simp [copyMatchFuel]
  | succ n ih =>
      simp only [copyMatchFuel]
      rw [ih, List.length_append]
      simp
      omega

theorem take_take_le (l : List Nat) (a b : Nat) (h : b ≤ a) :
    (l.take a).take b = l.take b := by
  induction l generalizing a b with
  | nil => simp
  | cons x xs ih =>
      cases a with
      | zero =>
          have hb0 : b = 0 := by omega
          subst hb0; simp
      | succ a =>
          cases b with
          | zero => simp
          | succ b =>
              simp only [List.take_succ_cons]
              rw [ih a b (by omega)]

theorem copyMatchFuel_prefix (out : List Nat) (distance n : Nat) :
    (copyMatchFuel out distance n).take out.length = out := by
  induction n generalizing out with
  | zero => simp [copyMatchFuel]
  | succ n ih =>
      simp only [copyMatchFuel]
      let out' := out ++ [getByte out (out.length - distance)]
      have hlen' : out.length ≤ out'.length := by
        simp only [out', List.length_append]; omega
      have hih := ih out'
      rw [← take_take_le (copyMatchFuel out' distance n) out'.length out.length hlen']
      rw [hih]
      have htake : (out ++ [getByte out (out.length - distance)]).take out.length = out := by
        rw [List.take_append_of_le_length (Nat.le_refl out.length)]
        exact List.take_of_length_le (Nat.le_refl out.length)
      simpa [out'] using htake

theorem copyMatchFuel_eq_append (out : List Nat) (distance n : Nat) :
    ∃ tail, copyMatchFuel out distance n = out ++ tail := by
  refine ⟨(copyMatchFuel out distance n).drop out.length, ?_⟩
  have h := List.take_append_drop out.length (copyMatchFuel out distance n)
  rw [copyMatchFuel_prefix out distance n] at h
  exact h.symm

theorem copyMatchFuel_lt256 (out : List Nat) (distance n : Nat)
    (h : ∀ b ∈ out, b < 256) :
    ∀ b ∈ copyMatchFuel out distance n, b < 256 := by
  induction n generalizing out with
  | zero => simpa [copyMatchFuel] using h
  | succ n ih =>
      simp only [copyMatchFuel]
      apply ih
      intro b hb
      rw [List.mem_append] at hb
      rcases hb with hb | hb
      · exact h b hb
      · rw [List.mem_singleton] at hb
        subst hb
        exact getByte_lt out (out.length - distance)

theorem copyMatchFuel_distance_one (out : List Nat) (n : Nat) (h : 0 < out.length) :
    copyMatchFuel out 1 n = out ++ List.replicate n (getByte out (out.length - 1)) := by
  induction n generalizing out with
  | zero => simp [copyMatchFuel]
  | succ n ih =>
      let b := getByte out (out.length - 1)
      have hnewpos : 0 < (out ++ [b]).length := by simp
      have hget : getByte (out ++ [b]) out.length = b := by
        rw [getByte_append_right out [b] out.length (Nat.le_refl _), Nat.sub_self]
        unfold b getByte
        simp only [List.getD_cons_zero, Nat.add_zero, and255_idem]
      change copyMatchFuel (out ++ [b]) 1 n =
        out ++ List.replicate (n + 1) b
      have hlen' : (out ++ [b]).length - 1 = out.length := by simp
      rw [ih (out ++ [b]) hnewpos]
      rw [hlen']
      rw [hget]
      rw [List.replicate_succ]
      simp only [List.append_assoc, List.cons_append, List.nil_append, List.singleton_append]

theorem copyMatchFuel_zero (out : List Nat) (distance : Nat) :
    copyMatchFuel out distance 0 = out := rfl

theorem copyMatchFuel_one (out : List Nat) (distance : Nat) (h1 : 0 < distance)
    (h2 : distance ≤ out.length) :
    copyMatchFuel out distance 1 = out ++ [getByte out (out.length - distance)] := by
  simp [copyMatchFuel]

/-- One step of the `compression_inflate_codes` loop (`compression.x:326-391`),
    parameterized by literal/length and distance symbol decoders (fixed or
    dynamic Huffman tables). -/
inductive CodesOutcome where
  | failed
  | done (r : BRState)
  | cont (r : BRState) (out : List Nat)

def inflateCodesStep (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut : Nat) (r : BRState) (out : List Nat) : CodesOutcome :=
  match decLit r with
  | none => CodesOutcome.failed
  | some (sym, r1) =>
      if sym < 256 then
        if out.length ≥ maxOut then CodesOutcome.failed
        else CodesOutcome.cont r1 (out ++ [sym &&& 255])
      else if sym = 256 then CodesOutcome.done r1
      else if 285 < sym then CodesOutcome.failed
      else
        let idx := sym - 257
        let baseLen := lengthBases.getD idx 0
        let extraLen := lengthExtras.getD idx 0
        match brReadBitsCore r1 extraLen with
        | none => CodesOutcome.failed
        | some (lv, r2) =>
            let matchLen := baseLen + lv
            match decDist r2 with
            | none => CodesOutcome.failed
            | some (dsym, r3) =>
                if 29 < dsym then CodesOutcome.failed
                else
                  let dbase := distanceBases.getD dsym 0
                  let dextra := distanceExtras.getD dsym 0
                  match brReadBitsCore r3 dextra with
                  | none => CodesOutcome.failed
                  | some (dv, r4) =>
                      let dist := dbase + dv
                      if dist = 0 ∨ out.length < dist then CodesOutcome.failed
                      else if maxOut < out.length + matchLen then CodesOutcome.failed
                      else CodesOutcome.cont r4 (copyMatchFuel out dist matchLen)

/-- Fuel-bounded payload loop. Success returns the decoded output and reader
    state at the end-of-block symbol. -/
def inflateCodesFuel (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut : Nat) : Nat → BRState → List Nat → Option (List Nat × BRState)
  | 0, _, _ => none
  | fuel + 1, r, out =>
      match inflateCodesStep decLit decDist maxOut r out with
      | CodesOutcome.failed => none
      | CodesOutcome.done r' => some (out, r')
      | CodesOutcome.cont r' o => inflateCodesFuel decLit decDist maxOut fuel r' o

theorem inflateCodesFuel_succ (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut fuel : Nat) (r : BRState) (out : List Nat) :
    inflateCodesFuel decLit decDist maxOut (fuel + 1) r out =
      match inflateCodesStep decLit decDist maxOut r out with
      | CodesOutcome.failed => none
      | CodesOutcome.done r' => some (out, r')
      | CodesOutcome.cont r' o => inflateCodesFuel decLit decDist maxOut fuel r' o := rfl

def inflateCodesModel (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut : Nat) (r : BRState) (out : List Nat) : Option (List Nat × BRState) :=
  inflateCodesFuel decLit decDist maxOut (maxOut + 1) r out

theorem inflateCodesStep_sound (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut : Nat) (r : BRState) (out out' : List Nat) (r' : BRState)
    (hout : out.length ≤ maxOut)
    (hstep : inflateCodesStep decLit decDist maxOut r out =
      CodesOutcome.cont r' out') :
    out.length ≤ out'.length ∧ out'.length ≤ maxOut ∧
      (∃ tail, out' = out ++ tail) ∧
      ((∀ b ∈ out, b < 256) → (∀ b ∈ out', b < 256)) := by
  unfold inflateCodesStep at hstep
  cases hdec : decLit r with
  | none => rw [hdec] at hstep; simp at hstep
  | some p =>
      rcases p with ⟨sym, r1⟩
      rw [hdec] at hstep
      dsimp only at hstep
      by_cases hlit : sym < 256
      · rw [if_pos hlit] at hstep
        by_cases hlim : out.length ≥ maxOut
        · rw [if_pos hlim] at hstep; simp at hstep
        · rw [if_neg hlim] at hstep
          injection hstep with hr ho
          subst hr; subst ho
          refine ⟨?_, ?_, ?_, ?_⟩
          · rw [List.length_append]; simp
          · rw [List.length_append]; simp; omega
          · exact ⟨[sym &&& 255], by simp⟩
          · intro hb b hbm
            rw [List.mem_append] at hbm
            rcases hbm with hbm | hbm
            · exact hb b hbm
            · rw [List.mem_singleton] at hbm
              subst hbm
              exact and255_lt sym
      · rw [if_neg hlit] at hstep
        by_cases heob : sym = 256
        · rw [if_pos heob] at hstep; simp at hstep
        · rw [if_neg heob] at hstep
          by_cases hbad : 285 < sym
          · rw [if_pos hbad] at hstep; simp at hstep
          · rw [if_neg hbad] at hstep
            cases hlen : brReadBitsCore r1 (lengthExtras.getD (sym - 257) 0) with
            | none => rw [hlen] at hstep; simp at hstep
            | some lv =>
                rcases lv with ⟨lv, r2⟩
                rw [hlen] at hstep
                dsimp only at hstep
                cases hdist : decDist r2 with
                | none => rw [hdist] at hstep; simp at hstep
                | some dp =>
                    rcases dp with ⟨dsym, r3⟩
                    rw [hdist] at hstep
                    dsimp only at hstep
                    by_cases hdbad : 29 < dsym
                    · rw [if_pos hdbad] at hstep; simp at hstep
                    · rw [if_neg hdbad] at hstep
                      cases hdext : brReadBitsCore r3 (distanceExtras.getD dsym 0) with
                      | none => rw [hdext] at hstep; simp at hstep
                      | some dv =>
                          rcases dv with ⟨dv, r4⟩
                          rw [hdext] at hstep
                          dsimp only at hstep
                          by_cases hdzero : distanceBases.getD dsym 0 + dv = 0 ∨
                              out.length < distanceBases.getD dsym 0 + dv
                          · rw [if_pos hdzero] at hstep; simp at hstep
                          · rw [if_neg hdzero] at hstep
                            by_cases hmlim : maxOut < out.length +
                                (lengthBases.getD (sym - 257) 0 + lv)
                            · rw [if_pos hmlim] at hstep; simp at hstep
                            · rw [if_neg hmlim] at hstep
                              injection hstep with hr ho
                              subst hr; subst ho
                              have hlen' : (copyMatchFuel out
                                  (distanceBases.getD dsym 0 + dv)
                                  (lengthBases.getD (sym - 257) 0 + lv)).length =
                                  out.length + (lengthBases.getD (sym - 257) 0 + lv) :=
                                copyMatchFuel_length out _ _
                              have hle : out.length ≤ (copyMatchFuel out
                                  (distanceBases.getD dsym 0 + dv)
                                  (lengthBases.getD (sym - 257) 0 + lv)).length := by
                                omega
                              refine ⟨hle, by omega, ?_, ?_⟩
                              · rcases copyMatchFuel_eq_append out
                                  (distanceBases.getD dsym 0 + dv)
                                  (lengthBases.getD (sym - 257) 0 + lv) with ⟨tail, hp⟩
                                exact ⟨tail, hp⟩
                              · intro hb
                                exact copyMatchFuel_lt256 out _ _ hb

theorem inflateCodesFuel_sound (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut fuel : Nat) (r : BRState) (out out' : List Nat) (r' : BRState)
    (hout : out.length ≤ maxOut)
    (h : inflateCodesFuel decLit decDist maxOut fuel r out = some (out', r')) :
    out.length ≤ out'.length ∧ out'.length ≤ maxOut ∧
      (∃ tail, out' = out ++ tail) ∧
      ((∀ b ∈ out, b < 256) → (∀ b ∈ out', b < 256)) := by
  induction fuel generalizing r out with
  | zero =>
      have h0 : inflateCodesFuel decLit decDist maxOut 0 r out = none := rfl
      rw [h0] at h
      nomatch h
  | succ fuel ih =>
      rw [inflateCodesFuel_succ] at h
      cases hs : inflateCodesStep decLit decDist maxOut r out with
      | failed =>
          rw [hs] at h; simp at h
      | done r1 =>
          rw [hs] at h
          injection h with hp
          injection hp with ho hr
          subst ho; subst hr
          exact ⟨Nat.le_refl _, hout, ⟨[], by simp⟩, fun hb => hb⟩
      | cont r1 o1 =>
          rw [hs] at h
          have hstep := inflateCodesStep_sound decLit decDist maxOut r out o1 r1 hout hs
          have hih := ih r1 o1 hstep.2.1 h
          refine ⟨by omega, hih.2.1, ?_, ?_⟩
          · rcases hstep.2.2.1 with ⟨t1, ht1⟩
            rcases hih.2.2.1 with ⟨t2, ht2⟩
            exact ⟨t1 ++ t2, by rw [ht2, ht1, List.append_assoc]⟩
          · intro hb
            exact hih.2.2.2 (hstep.2.2.2 hb)

theorem inflateCodesModel_sound (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut : Nat) (r : BRState) (out out' : List Nat) (r' : BRState)
    (hout : out.length ≤ maxOut)
    (h : inflateCodesModel decLit decDist maxOut r out = some (out', r')) :
    out.length ≤ out'.length ∧ out'.length ≤ maxOut ∧
      (∃ tail, out' = out ++ tail) ∧
      ((∀ b ∈ out, b < 256) → (∀ b ∈ out', b < 256)) :=
  inflateCodesFuel_sound decLit decDist maxOut (maxOut + 1) r out out' r' hout h

/-- Concrete fixed-Huffman payload: literal `'A'`, length 5 / distance 1 match,
    then end-of-block, decoded through the full literal/match loop. -/
def fixedExampleStream : List Nat :=
  let w1 := fixedWriteSymbolModel bwEmpty 65
  let w2 := fixedWriteSymbolModel w1 259
  let w3 := bwWriteBitsCore w2 (reverseBits 0 5) 5
  let w4 := fixedWriteSymbolModel w3 256
  w4.data ++ [w4.buf &&& 255]

theorem fixedExampleStream_decodes :
    inflateCodesModel fixedDecodeSymbol fixedDistanceDecode 6
      (brEmpty fixedExampleStream) [] =
      some ([65, 65, 65, 65, 65, 65], { rest := [], buf := 0, bits := 5 }) := by
  decide

theorem fixedExampleStream_length :
    (inflateCodesModel fixedDecodeSymbol fixedDistanceDecode 6
      (brEmpty fixedExampleStream) []).isSome = true := by
  decide

theorem inflateCodesModel_empty_fuel_none (decLit decDist : BRState → Option (Nat × BRState))
    (maxOut : Nat) (r : BRState) (out : List Nat) :
    inflateCodesFuel decLit decDist maxOut 0 r out = none := rfl

/-- Length-symbol table bound: every base plus its maximal extra value stays
    within 3..258 and fits the next table entry. -/
theorem lengthBase_extra_bound_check :
    (List.range 29).all (fun i =>
      let base := lengthBases.getD i 0
      let extra := lengthExtras.getD i 0
      decide (3 ≤ base ∧ base + 2 ^ extra - 1 ≤ 258 ∧
        (i = 28 ∨ base + 2 ^ extra - 1 ≤ lengthBases.getD (i + 1) 0))) = true := by
  decide

theorem lengthBase_extra_bound (i : Nat) (hi : i < 29) :
    let base := lengthBases.getD i 0
    let extra := lengthExtras.getD i 0
    3 ≤ base ∧ base + 2 ^ extra - 1 ≤ 258 ∧
      (i = 28 ∨ base + 2 ^ extra - 1 ≤ lengthBases.getD (i + 1) 0) := by
  have hmem : i ∈ List.range 29 := by rw [List.mem_range]; exact hi
  have hall := (List.all_eq_true.mp lengthBase_extra_bound_check) i hmem
  exact of_decide_eq_true (by simpa using hall)

theorem distanceBase_extra_bound_check :
    (List.range 30).all (fun i =>
      let base := distanceBases.getD i 0
      let extra := distanceExtras.getD i 0
      decide (1 ≤ base ∧ base + 2 ^ extra - 1 ≤ 32768)) = true := by
  decide

theorem distanceBase_extra_bound (i : Nat) (hi : i < 30) :
    let base := distanceBases.getD i 0
    let extra := distanceExtras.getD i 0
    1 ≤ base ∧ base + 2 ^ extra - 1 ≤ 32768 := by
  have hmem : i ∈ List.range 30 := by rw [List.mem_range]; exact hi
  have hall := (List.all_eq_true.mp distanceBase_extra_bound_check) i hmem
  exact of_decide_eq_true (by simpa using hall)

/-! ### DEFLATE dynamic header counts and code-length expansion (`compression.x:419-547`) -/

def dynHuffOrder : List Nat :=
  [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

theorem dynHuffOrder_length : dynHuffOrder.length = 19 := by decide

theorem dynHuffOrder_getD_lt (i : Nat) (hi : i < 19) :
    dynHuffOrder.getD i 0 < 19 := by
  have hmem : i ∈ List.range 19 := by rw [List.mem_range]; exact hi
  have hall : (List.range 19).all
      (fun j => decide (dynHuffOrder.getD j 0 < 19)) = true := by decide
  exact of_decide_eq_true (by simpa using (List.all_eq_true.mp hall i hmem))

theorem brReadBitsCore_some_spec' (r : BRState) (count res : Nat) (r' : BRState)
    (hcanon : brCanon r)
    (h : brReadBitsCore r count = some (res, r')) :
    res < 2 ^ count ∧ count ≤ brLen r ∧ brCanon r' ∧
      brLen r' = brLen r - count := by
  have hsome : (brReadBitsCore r count).isSome := by rw [h]; rfl
  have hle : count ≤ brLen r := (brReadBitsCore_some_iff r count).mp hsome
  rcases brReadBitsCore_spec r count hcanon hle with
    ⟨res0, r0, h0, _, hcanon0, _, hlen0⟩
  rw [h] at h0
  injection h0 with hpair
  injection hpair with hresEq hrEq
  subst hresEq
  subst hrEq
  exact ⟨brReadBitsCore_result_lt r count res r' h, hle, hcanon0, hlen0⟩

/-- The three 5/5/4-bit reads at the start of a dynamic block, returning
    `(HLIT, HDIST, HCLEN)` after adding the source's `257/1/4` biases. -/
def dynHuffCountsModel (r : BRState) : Option (Nat × Nat × Nat × BRState) :=
  match brReadBitsCore r 5 with
  | none => none
  | some p =>
      match brReadBitsCore p.2 5 with
      | none => none
      | some q =>
          match brReadBitsCore q.2 4 with
          | none => none
          | some t => some (p.1 + 257, q.1 + 1, t.1 + 4, t.2)

theorem dynHuffCountsModel_spec (r : BRState) (hcanon : brCanon r)
    (hlit hdist hclen : Nat) (r' : BRState)
    (h : dynHuffCountsModel r = some (hlit, hdist, hclen, r')) :
    257 ≤ hlit ∧ hlit ≤ 288 ∧ 1 ≤ hdist ∧ hdist ≤ 32 ∧
      4 ≤ hclen ∧ hclen ≤ 19 ∧ brCanon r' ∧
      brLen r' = brLen r - 14 := by
  unfold dynHuffCountsModel at h
  cases h1 : brReadBitsCore r 5 with
  | none => rw [h1] at h; simp at h
  | some p =>
      rcases p with ⟨hv, r1⟩
      rw [h1] at h
      dsimp only at h
      have s1 := brReadBitsCore_some_spec' r 5 hv r1 hcanon h1
      cases h2 : brReadBitsCore r1 5 with
      | none => rw [h2] at h; simp at h
      | some q =>
          rcases q with ⟨hd, r2⟩
          rw [h2] at h
          dsimp only at h
          have s2 := brReadBitsCore_some_spec' r1 5 hd r2 s1.2.2.1 h2
          cases h3 : brReadBitsCore r2 4 with
          | none => rw [h3] at h; simp at h
          | some t =>
              rcases t with ⟨hc, r3⟩
              rw [h3] at h
              dsimp only at h
              have s3 := brReadBitsCore_some_spec' r2 4 hc r3 s2.2.2.1 h3
              simp only [Option.some.injEq, Prod.mk.injEq] at h
              rcases h with ⟨e1, e2, e3, e4⟩
              subst hlit; subst hdist; subst hclen; subst r'
              have hvlt := s1.1
              have hdlt := s2.1
              have hclt := s3.1
              have e5 : (2 : Nat) ^ 5 = 32 := by decide
              have e4 : (2 : Nat) ^ 4 = 16 := by decide
              have l1 := s1.2.2.2
              have l2 := s2.2.2.2
              have l3 := s3.2.2.2
              have hb1 := s1.2.1
              have hb2 := s2.2.1
              have hb3 := s3.2.1
              refine ⟨by omega, by omega, by omega, by omega, by omega, by omega,
                s3.2.2.1, ?_⟩
              omega

def dynZeroLengths : List Nat := List.replicate 19 0

theorem dynZeroLengths_lt8 : ∀ x ∈ dynZeroLengths, x < 8 := by
  intro x hx
  have hall : dynZeroLengths.all (fun y => decide (y < 8)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall x hx)

def dynSetAt : List Nat → Nat → Nat → List Nat
  | [], _, _ => []
  | x :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: dynSetAt xs i v

theorem dynSetAt_length (l : List Nat) (i v : Nat) :
    (dynSetAt l i v).length = l.length := by
  induction l generalizing i with
  | nil => rfl
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i => simp [dynSetAt, ih]

theorem dynSetAt_getD_self (l : List Nat) (i v : Nat) (hi : i < l.length) :
    (dynSetAt l i v).getD i 0 = v := by
  induction l generalizing i with
  | nil => simp at hi
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i =>
          have hmem : i < xs.length := by simp at hi; omega
          change (dynSetAt xs i v).getD i 0 = v
          exact ih i hmem

theorem dynSetAt_lt8 (l : List Nat) (i v : Nat)
    (hl : ∀ x ∈ l, x < 8) (hv : v < 8) :
    ∀ x ∈ dynSetAt l i v, x < 8 := by
  revert i hl
  induction l with
  | nil =>
      intro i hl x hx
      simp [dynSetAt] at hx
  | cons a as ih =>
      intro i hl y hy
      cases i with
      | zero =>
          simp only [dynSetAt, List.mem_cons] at hy
          rcases hy with hya | hy
          · rw [hya]; exact hv
          · exact hl y (by simp [hy])
      | succ i =>
          simp only [dynSetAt, List.mem_cons] at hy
          rcases hy with hya | hy
          · rw [hya]; exact hl a (by simp)
          · have htail : ∀ z ∈ as, z < 8 := by
              intro z hz
              exact hl z (by simp [hz])
            exact ih i htail y hy

def dynAssignLengthsFuel : List Nat → List Nat → List Nat → List Nat
  | lens, [], _ => lens
  | lens, _, [] => lens
  | lens, idx :: idxs, v :: vs =>
      dynAssignLengthsFuel (dynSetAt lens idx v) idxs vs

def dynCodeLengthsFrom (hclen : Nat) (vals : List Nat) : List Nat :=
  dynAssignLengthsFuel dynZeroLengths (dynHuffOrder.take hclen) vals

theorem dynAssignLengthsFuel_length (lens idxs vals : List Nat) :
    (dynAssignLengthsFuel lens idxs vals).length = lens.length := by
  induction idxs generalizing lens vals with
  | nil => rfl
  | cons idx idxs ih =>
      cases vals with
      | nil => rfl
      | cons v vs =>
          change (dynAssignLengthsFuel (dynSetAt lens idx v) idxs vs).length = lens.length
          rw [ih, dynSetAt_length]

theorem dynCodeLengthsFrom_length (hclen : Nat) (vals : List Nat) :
    (dynCodeLengthsFrom hclen vals).length = 19 := by
  unfold dynCodeLengthsFrom
  rw [dynAssignLengthsFuel_length]
  unfold dynZeroLengths
  simp

theorem dynAssignLengthsFuel_lt8 (lens idxs vals : List Nat)
    (hl : ∀ x ∈ lens, x < 8) (hv : ∀ x ∈ vals, x < 8) :
    ∀ x ∈ dynAssignLengthsFuel lens idxs vals, x < 8 := by
  induction idxs generalizing lens vals with
  | nil => intro x hx; exact hl x hx
  | cons idx idxs ih =>
      cases vals with
      | nil => intro x hx; exact hl x hx
      | cons v vs =>
          intro x hx
          change x ∈ dynAssignLengthsFuel (dynSetAt lens idx v) idxs vs at hx
          have hvhead : v < 8 := hv v (by simp)
          have hvtail : ∀ y ∈ vs, y < 8 := by
            intro y hy
            exact hv y (by simp [hy])
          have hl' : ∀ y ∈ dynSetAt lens idx v, y < 8 :=
            dynSetAt_lt8 lens idx v hl hvhead
          exact ih (dynSetAt lens idx v) vs hl' hvtail x hx

theorem dynCodeLengthsFrom_lt8 (hclen : Nat) (vals : List Nat)
    (hv : ∀ x ∈ vals, x < 8) :
    ∀ x ∈ dynCodeLengthsFrom hclen vals, x < 8 :=
  dynAssignLengthsFuel_lt8 dynZeroLengths _ vals dynZeroLengths_lt8 hv

/-- One expansion step in the dynamic code-length list. `sym ≤ 15` appends the
    literal length, `16` repeats the previous length `extra+3` times, `17`
    repeats zero `extra+3` times, `18` repeats zero `extra+11` times. -/
inductive DynLenOutcome where
  | failed
  | done (lengths : List Nat)
  deriving DecidableEq, Repr

def dynLengthStep (total : Nat) (lens : List Nat) (sym extra : Nat) : DynLenOutcome :=
  if sym ≤ 15 then
    if lens.length < total then DynLenOutcome.done (lens ++ [sym])
    else DynLenOutcome.failed
  else if sym = 16 then
    if lens.length = 0 then DynLenOutcome.failed
    else if lens.length + (extra + 3) > total then DynLenOutcome.failed
    else DynLenOutcome.done
      (lens ++ List.replicate (extra + 3) (lens.getD (lens.length - 1) 0))
  else if sym = 17 then
    if lens.length + (extra + 3) > total then DynLenOutcome.failed
    else DynLenOutcome.done (lens ++ List.replicate (extra + 3) 0)
  else if sym = 18 then
    if lens.length + (extra + 11) > total then DynLenOutcome.failed
    else DynLenOutcome.done (lens ++ List.replicate (extra + 11) 0)
  else DynLenOutcome.failed

theorem dynLengthStep_done_length (total : Nat) (lens : List Nat) (sym extra : Nat)
    (out : List Nat) (h : dynLengthStep total lens sym extra = .done out) :
    out.length ≤ total := by
  unfold dynLengthStep at h
  by_cases h15 : sym ≤ 15
  · rw [if_pos h15] at h
    by_cases hlt : lens.length < total
    · rw [if_pos hlt] at h
      injection h with ho
      subst ho
      simp only [List.length_append, List.length_singleton]
      omega
    · rw [if_neg hlt] at h
      simp at h
  · rw [if_neg h15] at h
    by_cases h16 : sym = 16
    · rw [if_pos h16] at h
      by_cases hz : lens.length = 0
      · rw [if_pos hz] at h; simp at h
      · rw [if_neg hz] at h
        by_cases hbound : lens.length + (extra + 3) > total
        · rw [if_pos hbound] at h; simp at h
        · rw [if_neg hbound] at h
          injection h with ho
          subst ho
          rw [List.length_append, List.length_replicate]
          omega
    · rw [if_neg h16] at h
      by_cases h17 : sym = 17
      · rw [if_pos h17] at h
        by_cases hbound : lens.length + (extra + 3) > total
        · rw [if_pos hbound] at h; simp at h
        · rw [if_neg hbound] at h
          injection h with ho
          subst ho
          rw [List.length_append, List.length_replicate]
          omega
      · rw [if_neg h17] at h
        by_cases h18 : sym = 18
        · rw [if_pos h18] at h
          by_cases hbound : lens.length + (extra + 11) > total
          · rw [if_pos hbound] at h; simp at h
          · rw [if_neg hbound] at h
            injection h with ho
            subst ho
            rw [List.length_append, List.length_replicate]
            omega
        · rw [if_neg h18] at h
          simp at h

theorem dynLengthStep_done_prefix (total : Nat) (lens : List Nat) (sym extra : Nat)
    (out : List Nat) (h : dynLengthStep total lens sym extra = .done out) :
    ∃ tail, out = lens ++ tail := by
  unfold dynLengthStep at h
  by_cases h15 : sym ≤ 15
  · rw [if_pos h15] at h
    by_cases hlt : lens.length < total
    · rw [if_pos hlt] at h
      injection h with ho; subst ho
      exact ⟨[sym], rfl⟩
    · rw [if_neg hlt] at h; simp at h
  · rw [if_neg h15] at h
    by_cases h16 : sym = 16
    · rw [if_pos h16] at h
      by_cases hz : lens.length = 0
      · rw [if_pos hz] at h; simp at h
      · rw [if_neg hz] at h
        by_cases hbound : lens.length + (extra + 3) > total
        · rw [if_pos hbound] at h; simp at h
        · rw [if_neg hbound] at h
          injection h with ho; subst ho
          exact ⟨List.replicate (extra + 3) (lens.getD (lens.length - 1) 0), rfl⟩
    · rw [if_neg h16] at h
      by_cases h17 : sym = 17
      · rw [if_pos h17] at h
        by_cases hbound : lens.length + (extra + 3) > total
        · rw [if_pos hbound] at h; simp at h
        · rw [if_neg hbound] at h
          injection h with ho; subst ho
          exact ⟨List.replicate (extra + 3) 0, rfl⟩
      · rw [if_neg h17] at h
        by_cases h18 : sym = 18
        · rw [if_pos h18] at h
          by_cases hbound : lens.length + (extra + 11) > total
          · rw [if_pos hbound] at h; simp at h
          · rw [if_neg hbound] at h
            injection h with ho; subst ho
            exact ⟨List.replicate (extra + 11) 0, rfl⟩
        · rw [if_neg h18] at h
          simp at h

theorem dynLengthStep_literal_accept (total : Nat) (lens : List Nat)
    (sym extra : Nat) (h15 : sym ≤ 15) (hlt : lens.length < total) :
    dynLengthStep total lens sym extra = .done (lens ++ [sym]) := by
  unfold dynLengthStep
  simp [h15, hlt]

theorem dynLengthStep_literal_limit (total : Nat) (lens : List Nat)
    (sym extra : Nat) (h15 : sym ≤ 15) (hge : total ≤ lens.length) :
    dynLengthStep total lens sym extra = .failed := by
  unfold dynLengthStep
  have hlt : ¬ lens.length < total := by omega
  simp [h15, hlt]

theorem dynLengthStep_repeat16_empty (total : Nat) (lens : List Nat)
    (extra : Nat) (hz : lens.length = 0) :
    dynLengthStep total lens 16 extra = .failed := by
  unfold dynLengthStep
  have h15 : ¬ (16 : Nat) ≤ 15 := by decide
  simp [h15, hz]

theorem dynLengthStep_repeat16_overflow (total : Nat) (lens : List Nat)
    (extra : Nat) (hne : lens.length ≠ 0)
    (hbound : total < lens.length + (extra + 3)) :
    dynLengthStep total lens 16 extra = .failed := by
  unfold dynLengthStep
  have h15 : ¬ (16 : Nat) ≤ 15 := by decide
  have hgt : lens.length + (extra + 3) > total := by omega
  have h0 : ¬ lens.length = 0 := hne
  simp [h15, h0, hgt]

theorem dynLengthStep_repeat17_overflow (total : Nat) (lens : List Nat)
    (extra : Nat) (hbound : total < lens.length + (extra + 3)) :
    dynLengthStep total lens 17 extra = .failed := by
  unfold dynLengthStep
  have h15 : ¬ (17 : Nat) ≤ 15 := by decide
  have h16 : (17 : Nat) ≠ 16 := by decide
  have hgt : lens.length + (extra + 3) > total := by omega
  simp [h15, h16, hgt]

theorem dynLengthStep_repeat18_overflow (total : Nat) (lens : List Nat)
    (extra : Nat) (hbound : total < lens.length + (extra + 11)) :
    dynLengthStep total lens 18 extra = .failed := by
  unfold dynLengthStep
  have h15 : ¬ (18 : Nat) ≤ 15 := by decide
  have h16 : (18 : Nat) ≠ 16 := by decide
  have h17 : (18 : Nat) ≠ 17 := by decide
  have hgt : lens.length + (extra + 11) > total := by omega
  simp [h15, h16, h17, hgt]

theorem dynLengthStep_invalid_symbol (total : Nat) (lens : List Nat)
    (sym extra : Nat) (h15 : ¬ sym ≤ 15) (h16 : sym ≠ 16) (h17 : sym ≠ 17)
    (h18 : sym ≠ 18) :
    dynLengthStep total lens sym extra = .failed := by
  unfold dynLengthStep
  simp [h15, h16, h17, h18]

/-- Fuel-bounded repeat-symbol loop over `(symbol, extra-bits)` tokens. -/
def dynLengthsLoopFuel (fuel total : Nat) (lens : List Nat)
    (tokens : List (Nat × Nat)) : DynLenOutcome :=
  match fuel with
  | 0 => .failed
  | f + 1 =>
      if total ≤ lens.length then .done lens
      else
        match tokens with
        | [] => .failed
        | tok :: rest =>
            match dynLengthStep total lens tok.1 tok.2 with
            | .failed => .failed
            | .done lens' => dynLengthsLoopFuel f total lens' rest

def dynLengthsLoop (total : Nat) (lens : List Nat)
    (tokens : List (Nat × Nat)) : DynLenOutcome :=
  dynLengthsLoopFuel (tokens.length + 1) total lens tokens

theorem dynLengthsLoopFuel_done_spec (fuel total : Nat) (lens : List Nat)
    (tokens : List (Nat × Nat)) (out : List Nat)
    (hstart : lens.length ≤ total) (hfuel : tokens.length < fuel)
    (h : dynLengthsLoopFuel fuel total lens tokens = .done out) :
    out.length = total ∧ ∃ tail, out = lens ++ tail := by
  induction fuel generalizing lens tokens with
  | zero => omega
  | succ f ih =>
      unfold dynLengthsLoopFuel at h
      by_cases hfull : total ≤ lens.length
      · rw [if_pos hfull] at h
        injection h with ho; subst ho
        exact ⟨by omega, ⟨[], by simp⟩⟩
      · rw [if_neg hfull] at h
        cases tokens with
        | nil => simp at h
        | cons tok rest =>
            dsimp only at h
            have hf : rest.length < f := by simp at hfuel; omega
            cases hstep : dynLengthStep total lens tok.1 tok.2 with
            | failed => rw [hstep] at h; simp at h
            | done lens' =>
                rw [hstep] at h
                dsimp only at h
                have hlen' := dynLengthStep_done_length total lens tok.1 tok.2 lens' hstep
                have hpre := dynLengthStep_done_prefix total lens tok.1 tok.2 lens' hstep
                have hrec := ih lens' rest (by omega) hf h
                rcases hrec with ⟨hlenOut, tail, htail⟩
                rcases hpre with ⟨t1, ht1⟩
                exact ⟨hlenOut, ⟨t1 ++ tail, by rw [htail, ht1, List.append_assoc]⟩⟩

theorem dynLengthsLoop_done_spec (total : Nat) (lens : List Nat)
    (tokens : List (Nat × Nat)) (out : List Nat)
    (hstart : lens.length ≤ total)
    (h : dynLengthsLoop total lens tokens = .done out) :
    out.length = total ∧ ∃ tail, out = lens ++ tail := by
  unfold dynLengthsLoop at h
  exact dynLengthsLoopFuel_done_spec (tokens.length + 1) total lens tokens out
    hstart (by omega) h

theorem dynLengthsLoop_empty_failed (total : Nat) (lens : List Nat)
    (h : lens.length < total) :
    dynLengthsLoop total lens [] = .failed := by
  unfold dynLengthsLoop dynLengthsLoopFuel
  simp [show ¬ total ≤ lens.length by omega]

/-- Split the decoded code-length list into literal/length lengths (`hlit`
    entries) and distance lengths. -/
def dynSplitLengths (lengths : List Nat) (hlit : Nat) : List Nat × List Nat :=
  (lengths.take hlit, lengths.drop hlit)

theorem dynSplitLengths_spec (lengths : List Nat) (hlit hdist : Nat)
    (hlen : lengths.length = hlit + hdist) :
    (dynSplitLengths lengths hlit).1.length = hlit ∧
      (dynSplitLengths lengths hlit).2.length = hdist ∧
      (dynSplitLengths lengths hlit).1 ++ (dynSplitLengths lengths hlit).2 = lengths := by
  unfold dynSplitLengths
  have hle : hlit ≤ lengths.length := by omega
  have htake : (lengths.take hlit).length = hlit := by
    rw [List.length_take, Nat.min_eq_left hle]
  have hdrop : (lengths.drop hlit).length = hdist := by
    rw [List.length_drop]
    omega
  exact ⟨htake, hdrop, List.take_append_drop hlit lengths⟩

/-- Source check that the literal/length table has a nonzero end-of-block
    code at index 256 (`compression.x:532-534`). -/
def dynEobCheck (literalLengths : List Nat) : Bool :=
  decide (literalLengths.getD 256 0 ≠ 0)

theorem dynEobCheck_iff (literalLengths : List Nat) :
    dynEobCheck literalLengths = true ↔ literalLengths.getD 256 0 ≠ 0 := by
  unfold dynEobCheck
  rw [decide_eq_true_eq]

theorem dynLengthsLoop_token_examples :
    dynLengthsLoop 4 [] [(3, 0), (16, 0)] = .done [3, 3, 3, 3] ∧
    dynLengthsLoop 4 [] [(3, 0), (17, 0)] = .done [3, 0, 0, 0] ∧
    dynLengthsLoop 2 [] [(3, 0), (16, 0)] = .failed ∧
    dynLengthsLoop 12 [] [(3, 0), (18, 0)] =
      .done [3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] := by
  decide

/-! ### LZW `lzw_read_code` fill/extract models (`lzw.x:56-83`, `277-297`, `413-469`) -/

theorem mem_replicate_eq {α : Type} (a x : α) (n : Nat)
    (h : x ∈ List.replicate n a) : x = a := by
  rw [List.mem_replicate] at h
  exact h.2

/-- LSB fill loop of `lzw_read_code` (`while bit_count < width`), operating on
    the remaining input suffix. Returns `(new_buf, new_bits, rest)`. -/
def lzwLSBFill (rest : List Nat) (buf bits width : Nat) :
    Nat → Option (Nat × Nat × List Nat)
  | 0 => if width ≤ bits then some (buf, bits, rest) else none
  | f + 1 =>
      if width ≤ bits then some (buf, bits, rest)
      else
        match rest with
        | [] => none
        | b :: bs =>
            lzwLSBFill bs (buf ||| ((b &&& 255) <<< bits)) (bits + 8) width f

theorem lzwLSBFill_some_spec (rest : List Nat) (buf bits width fuel : Nat)
    (buf' bits' : Nat) (rest' : List Nat) (hcanon : buf < 2 ^ bits)
    (h : lzwLSBFill rest buf bits width fuel = some (buf', bits', rest')) :
    bits' = bits + 8 * (rest.length - rest'.length) ∧
      rest'.length ≤ rest.length ∧ width ≤ bits' ∧ buf' < 2 ^ bits' := by
  revert rest buf bits
  induction fuel with
  | zero =>
      intro rest buf bits hcanon h
      unfold lzwLSBFill at h
      by_cases hw : width ≤ bits
      · rw [if_pos hw] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hb, hbits, hrest⟩
        subst buf'; subst bits'; subst rest'
        refine ⟨?_, ?_, hw, hcanon⟩ <;> simp
      · rw [if_neg hw] at h
        simp at h
  | succ f ih =>
      intro rest buf bits hcanon h
      unfold lzwLSBFill at h
      by_cases hw : width ≤ bits
      · rw [if_pos hw] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hb, hbits, hrest⟩
        subst buf'; subst bits'; subst rest'
        refine ⟨?_, ?_, hw, hcanon⟩ <;> simp
      · rw [if_neg hw] at h
        cases rest with
        | nil => simp at h
        | cons b bs =>
            dsimp only at h
            have hb256 : (b &&& 255) < 256 := by
              rw [and255_eq_mod]
              exact Nat.mod_lt _ (by decide)
            have hcanon' : (buf ||| ((b &&& 255) <<< bits)) < 2 ^ (bits + 8) :=
              brFill_step_bound buf bits b hb256 hcanon
            have hih := ih bs (buf ||| ((b &&& 255) <<< bits)) (bits + 8) hcanon' h
            rcases hih with ⟨hbitsEq, hrestLe, hwidthLe, hbufLt⟩
            refine ⟨?_, ?_, hwidthLe, hbufLt⟩
            · simp only [List.length_cons]
              omega
            · simp only [List.length_cons]
              omega

theorem lzwLSBFill_complete (rest : List Nat) (buf bits width fuel : Nat)
    (hcanon : buf < 2 ^ bits)
    (hbytes : width ≤ bits + 8 * rest.length)
    (hfuel : width ≤ bits + 8 * fuel) :
    ∃ buf' bits' rest',
      lzwLSBFill rest buf bits width fuel = some (buf', bits', rest') := by
  revert rest buf bits
  induction fuel with
  | zero =>
      intro rest buf bits hcanon hbytes hfuel
      unfold lzwLSBFill
      have hw : width ≤ bits := by omega
      exact ⟨buf, bits, rest, by simp [hw]⟩
  | succ f ih =>
      intro rest buf bits hcanon hbytes hfuel
      unfold lzwLSBFill
      by_cases hw : width ≤ bits
      · exact ⟨buf, bits, rest, by simp [hw]⟩
      · rw [if_neg hw]
        cases rest with
        | nil =>
            simp at hbytes
            omega
        | cons b bs =>
            dsimp only
            have hb256 : (b &&& 255) < 256 := by
              rw [and255_eq_mod]
              exact Nat.mod_lt _ (by decide)
            have hcanon' : (buf ||| ((b &&& 255) <<< bits)) < 2 ^ (bits + 8) :=
              brFill_step_bound buf bits b hb256 hcanon
            have hbytes' : width ≤ (bits + 8) + 8 * bs.length := by
              simp only [List.length_cons, Nat.mul_succ] at hbytes
              omega
            have hfuel' : width ≤ (bits + 8) + 8 * f := by
              rw [Nat.mul_succ] at hfuel
              omega
            exact ih bs (buf ||| ((b &&& 255) <<< bits)) (bits + 8)
              hcanon' hbytes' hfuel'

/-- LSB branch of `lzw_read_code`: fill to `width` bits, extract the low
    `width` bits, shift them out, and report `(code, pos', buf', bits')`. -/
def lzwLSBReadCode (data : List Nat) (pos buf bits width : Nat) :
    Option (Nat × Nat × Nat × Nat) :=
  match lzwLSBFill (data.drop pos) buf bits width width with
  | none => none
  | some t =>
      let consumed := (data.drop pos).length - t.2.2.length
      let mask := (1 <<< width) - 1
      some (t.1 &&& mask, pos + consumed, t.1 >>> width, t.2.1 - width)

theorem lzwLSBReadCode_some_spec (data : List Nat) (pos buf bits width : Nat)
    (code pos' buf' bits' : Nat)
    (hpos : pos ≤ data.length) (hcanon : buf < 2 ^ bits)
    (h : lzwLSBReadCode data pos buf bits width = some (code, pos', buf', bits')) :
    code < 2 ^ width ∧ pos ≤ pos' ∧ pos' ≤ data.length ∧
      buf' < 2 ^ bits' ∧ width ≤ bits + 8 * (pos' - pos) := by
  unfold lzwLSBReadCode at h
  cases hf : lzwLSBFill (data.drop pos) buf bits width width with
  | none => rw [hf] at h; simp at h
  | some t =>
      rcases t with ⟨bufF, bitsF, restF⟩
      rw [hf] at h
      have s := lzwLSBFill_some_spec (data.drop pos) buf bits width width
        bufF bitsF restF hcanon hf
      rcases s with ⟨hbitsEq, hrestLe, hwidthLe, hbufLt⟩
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hcode, hposEq, hbufEq, hbitsEq2⟩
      subst code; subst pos'; subst buf'; subst bits'
      have hmask : (1 <<< width) - 1 < 2 ^ width := by
        rw [Nat.shiftLeft_eq]
        simp
        have := Nat.two_pow_pos width
        omega
      have hdropLen : (data.drop pos).length = data.length - pos := by
        rw [List.length_drop]
      have hconsumedLe : (data.drop pos).length - restF.length ≤
          (data.drop pos).length := Nat.sub_le _ _
      refine ⟨Nat.and_lt_two_pow bufF hmask, ?_, ?_, ?_, ?_⟩
      · omega
      · omega
      · rw [Nat.shiftRight_eq_div_pow]
        exact div_two_pow_lt bufF bitsF width hbufLt hwidthLe
      · have hsub : pos + ((data.drop pos).length - restF.length) - pos =
            (data.drop pos).length - restF.length := by omega
        rw [hsub, ← hbitsEq]
        exact hwidthLe

theorem lzwLSBReadCode_some_of_enough (data : List Nat) (pos buf bits width : Nat)
    (hpos : pos ≤ data.length) (hcanon : buf < 2 ^ bits)
    (henough : width ≤ bits + 8 * (data.drop pos).length) :
    ∃ code pos' buf' bits', lzwLSBReadCode data pos buf bits width =
      some (code, pos', buf', bits') ∧ code < 2 ^ width ∧ pos' ≤ data.length := by
  have hfuel : width ≤ bits + 8 * width := by omega
  rcases lzwLSBFill_complete (data.drop pos) buf bits width width
      hcanon henough hfuel with ⟨bufF, bitsF, restF, hf⟩
  have hread : lzwLSBReadCode data pos buf bits width =
      some (bufF &&& ((1 <<< width) - 1),
        pos + ((data.drop pos).length - restF.length),
        bufF >>> width, bitsF - width) := by
    unfold lzwLSBReadCode
    rw [hf]
  have spec := lzwLSBReadCode_some_spec data pos buf bits width _ _ _ _
    hpos hcanon hread
  exact ⟨_, _, _, _, hread, spec.1, spec.2.2.1⟩

/-- MSB fill loop of `lzw_read_code`: bytes are shifted in big-endian. -/
def lzwMSBFill (rest : List Nat) (buf bits width : Nat) :
    Nat → Option (Nat × Nat × List Nat)
  | 0 => if width ≤ bits then some (buf, bits, rest) else none
  | f + 1 =>
      if width ≤ bits then some (buf, bits, rest)
      else
        match rest with
        | [] => none
        | b :: bs =>
            lzwMSBFill bs ((buf <<< 8) ||| (b &&& 255)) (bits + 8) width f

theorem lzwMSBFill_step_bound (buf bits b : Nat) (hcanon : buf < 2 ^ bits) :
    ((buf <<< 8) ||| (b &&& 255)) < 2 ^ (bits + 8) := by
  have hshift : buf <<< 8 < 2 ^ (bits + 8) := by
    rw [Nat.shiftLeft_eq, Nat.pow_add]
    exact Nat.mul_lt_mul_of_pos_right hcanon (Nat.two_pow_pos 8)
  have hb8 : (b &&& 255) < 2 ^ (bits + 8) := by
    have h1 : (b &&& 255) < 2 ^ 8 := by
      have e8 : (2 : Nat) ^ 8 = 256 := by decide
      rw [e8, and255_eq_mod]
      exact Nat.mod_lt _ (by decide)
    exact Nat.lt_of_lt_of_le h1
      (Nat.pow_le_pow_right (by decide : 0 < 2) (by omega : 8 ≤ bits + 8))
  exact Nat.or_lt_two_pow hshift hb8

theorem lzwMSBFill_some_spec (rest : List Nat) (buf bits width fuel : Nat)
    (buf' bits' : Nat) (rest' : List Nat) (hcanon : buf < 2 ^ bits)
    (h : lzwMSBFill rest buf bits width fuel = some (buf', bits', rest')) :
    bits' = bits + 8 * (rest.length - rest'.length) ∧
      rest'.length ≤ rest.length ∧ width ≤ bits' ∧ buf' < 2 ^ bits' := by
  revert rest buf bits
  induction fuel with
  | zero =>
      intro rest buf bits hcanon h
      unfold lzwMSBFill at h
      by_cases hw : width ≤ bits
      · rw [if_pos hw] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hb, hbits, hrest⟩
        subst buf'; subst bits'; subst rest'
        refine ⟨?_, ?_, hw, hcanon⟩ <;> simp
      · rw [if_neg hw] at h
        simp at h
  | succ f ih =>
      intro rest buf bits hcanon h
      unfold lzwMSBFill at h
      by_cases hw : width ≤ bits
      · rw [if_pos hw] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hb, hbits, hrest⟩
        subst buf'; subst bits'; subst rest'
        refine ⟨?_, ?_, hw, hcanon⟩ <;> simp
      · rw [if_neg hw] at h
        cases rest with
        | nil => simp at h
        | cons b bs =>
            dsimp only at h
            have hcanon' := lzwMSBFill_step_bound buf bits b hcanon
            have hih := ih bs ((buf <<< 8) ||| (b &&& 255)) (bits + 8) hcanon' h
            rcases hih with ⟨hbitsEq, hrestLe, hwidthLe, hbufLt⟩
            refine ⟨?_, ?_, hwidthLe, hbufLt⟩
            · simp only [List.length_cons]
              omega
            · simp only [List.length_cons]
              omega

theorem lzwMSBFill_complete (rest : List Nat) (buf bits width fuel : Nat)
    (hcanon : buf < 2 ^ bits)
    (hbytes : width ≤ bits + 8 * rest.length)
    (hfuel : width ≤ bits + 8 * fuel) :
    ∃ buf' bits' rest',
      lzwMSBFill rest buf bits width fuel = some (buf', bits', rest') := by
  revert rest buf bits
  induction fuel with
  | zero =>
      intro rest buf bits hcanon hbytes hfuel
      unfold lzwMSBFill
      have hw : width ≤ bits := by omega
      exact ⟨buf, bits, rest, by simp [hw]⟩
  | succ f ih =>
      intro rest buf bits hcanon hbytes hfuel
      unfold lzwMSBFill
      by_cases hw : width ≤ bits
      · exact ⟨buf, bits, rest, by simp [hw]⟩
      · rw [if_neg hw]
        cases rest with
        | nil =>
            simp at hbytes
            omega
        | cons b bs =>
            dsimp only
            have hcanon' := lzwMSBFill_step_bound buf bits b hcanon
            have hbytes' : width ≤ (bits + 8) + 8 * bs.length := by
              simp only [List.length_cons, Nat.mul_succ] at hbytes
              omega
            have hfuel' : width ≤ (bits + 8) + 8 * f := by
              rw [Nat.mul_succ] at hfuel
              omega
            exact ih bs ((buf <<< 8) ||| (b &&& 255)) (bits + 8)
              hcanon' hbytes' hfuel'

/-- MSB branch of `lzw_read_code`: fill, extract the top `width` bits, keep
    the `shift = bits'-width` low remainder bits. -/
def lzwMSBReadCode (data : List Nat) (pos buf bits width : Nat) :
    Option (Nat × Nat × Nat × Nat) :=
  match lzwMSBFill (data.drop pos) buf bits width width with
  | none => none
  | some t =>
      let consumed := (data.drop pos).length - t.2.2.length
      let shift := t.2.1 - width
      let mask := (1 <<< width) - 1
      let nextBuf := if shift = 0 then 0 else t.1 &&& ((1 <<< shift) - 1)
      some ((t.1 >>> shift) &&& mask, pos + consumed, nextBuf, shift)

theorem lzwMSBReadCode_some_spec (data : List Nat) (pos buf bits width : Nat)
    (code pos' buf' bits' : Nat)
    (hpos : pos ≤ data.length) (hcanon : buf < 2 ^ bits)
    (h : lzwMSBReadCode data pos buf bits width = some (code, pos', buf', bits')) :
    code < 2 ^ width ∧ pos ≤ pos' ∧ pos' ≤ data.length ∧
      buf' < 2 ^ bits' ∧ width ≤ bits + 8 * (pos' - pos) := by
  unfold lzwMSBReadCode at h
  cases hf : lzwMSBFill (data.drop pos) buf bits width width with
  | none => rw [hf] at h; simp at h
  | some t =>
      rcases t with ⟨bufF, bitsF, restF⟩
      rw [hf] at h
      have s := lzwMSBFill_some_spec (data.drop pos) buf bits width width
        bufF bitsF restF hcanon hf
      rcases s with ⟨hbitsEq, hrestLe, hwidthLe, hbufLt⟩
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hcode, hposEq, hbufEq, hbitsEq2⟩
      subst code; subst pos'; subst buf'; subst bits'
      have hmask : (1 <<< width) - 1 < 2 ^ width := by
        rw [Nat.shiftLeft_eq]
        simp
        have := Nat.two_pow_pos width
        omega
      have hdropLen : (data.drop pos).length = data.length - pos := by
        rw [List.length_drop]
      have hconsumedLe : (data.drop pos).length - restF.length ≤
          (data.drop pos).length := Nat.sub_le _ _
      have hcodeLt : ((bufF >>> (bitsF - width)) &&& ((1 <<< width) - 1)) <
          2 ^ width := Nat.and_lt_two_pow _ hmask
      refine ⟨hcodeLt, ?_, ?_, ?_, ?_⟩
      · omega
      · omega
      · by_cases hshift : bitsF - width = 0
        · simp [hshift]
        · rw [if_neg hshift]
          have hmask' : (1 <<< (bitsF - width)) - 1 < 2 ^ (bitsF - width) := by
            rw [Nat.shiftLeft_eq]
            simp
            have := Nat.two_pow_pos (bitsF - width)
            omega
          exact Nat.and_lt_two_pow bufF hmask'
      · have hsub : pos + ((data.drop pos).length - restF.length) - pos =
            (data.drop pos).length - restF.length := by omega
        rw [hsub, ← hbitsEq]
        exact hwidthLe

theorem lzwMSBReadCode_some_of_enough (data : List Nat) (pos buf bits width : Nat)
    (hpos : pos ≤ data.length) (hcanon : buf < 2 ^ bits)
    (henough : width ≤ bits + 8 * (data.drop pos).length) :
    ∃ code pos' buf' bits', lzwMSBReadCode data pos buf bits width =
      some (code, pos', buf', bits') ∧ code < 2 ^ width ∧ pos' ≤ data.length := by
  have hfuel : width ≤ bits + 8 * width := by omega
  rcases lzwMSBFill_complete (data.drop pos) buf bits width width
      hcanon henough hfuel with ⟨bufF, bitsF, restF, hf⟩
  let shift := bitsF - width
  let mask := (1 <<< width) - 1
  let nextBuf := if shift = 0 then 0 else bufF &&& ((1 <<< shift) - 1)
  have hread : lzwMSBReadCode data pos buf bits width =
      some ((bufF >>> shift) &&& mask,
        pos + ((data.drop pos).length - restF.length), nextBuf, shift) := by
    unfold lzwMSBReadCode
    rw [hf]
  have spec := lzwMSBReadCode_some_spec data pos buf bits width _ _ _ _
    hpos hcanon hread
  exact ⟨_, _, _, _, hread, spec.1, spec.2.2.1⟩

/-- Generic `lzw_emit_code` result on `(out, buf, count)`: LSB order uses the
    shared low-bit writer, MSB order uses the big-endian flush. -/
def lzwEmitModel (order : Nat) (out : List Nat) (buf count value width : Nat) :
    List Nat × Nat × Nat :=
  if order = 0 then
    let w := bwWriteBitsCore { data := out, buf := buf, bits := count } value width
    (w.data, w.buf, w.bits)
  else
    lzwEmitMSB out buf count value width

theorem bwWriteBitsCore_data_len (w : BWState) (value count : Nat)
    (hcanon : bwCanon w) :
    (bwWriteBitsCore w value count).data.length =
      w.data.length + (w.bits + count) / 8 := by
  have hspec := bwWriteBitsCore_spec w value count hcanon
  have hlen := hspec.2.2.1
  have hbits : (bwWriteBitsCore w value count).bits =
      (w.bits + count) % 8 := rfl
  unfold bwStreamLen at hlen
  rw [hbits] at hlen
  have hdm := Nat.div_add_mod (w.bits + count) 8
  omega

theorem lzwEmitModel_zero_spec (out : List Nat) (buf count value width : Nat)
    (hbuf : buf < 2 ^ count) :
    (lzwEmitModel 0 out buf count value width).1.length =
        out.length + (count + width) / 8 ∧
      (lzwEmitModel 0 out buf count value width).2.2 = (count + width) % 8 ∧
      (lzwEmitModel 0 out buf count value width).2.1 <
        2 ^ ((count + width) % 8) := by
  have hcanon : bwCanon { data := out, buf := buf, bits := count } := hbuf
  have hlen := bwWriteBitsCore_data_len { data := out, buf := buf, bits := count }
    value width hcanon
  have hspec := bwWriteBitsCore_spec { data := out, buf := buf, bits := count }
    value width hcanon
  refine ⟨?_, ?_, ?_⟩
  · change (bwWriteBitsCore { data := out, buf := buf, bits := count } value width).data.length =
      out.length + (count + width) / 8
    simpa using hlen
  · rfl
  · have hcanon' := hspec.1
    exact hcanon'

theorem lzwEmitModel_spec (order : Nat) (hord : order = 0 ∨ order = 1)
    (out : List Nat) (buf count value width : Nat) (hbuf : buf < 2 ^ count) :
    (lzwEmitModel order out buf count value width).1.length =
        out.length + (count + width) / 8 ∧
      (lzwEmitModel order out buf count value width).2.2 = (count + width) % 8 ∧
      (lzwEmitModel order out buf count value width).2.1 <
        2 ^ ((count + width) % 8) := by
  rcases hord with rfl | rfl
  · exact lzwEmitModel_zero_spec out buf count value width hbuf
  · unfold lzwEmitModel
    have hne : ¬ (1 : Nat) = 0 := by decide
    simp only [if_neg hne]
    exact lzwEmitMSB_spec out buf count value width hbuf

theorem lzwMSBFlush_prefix (out : List Nat) (buf count fuel : Nat) :
    ∃ tail, (lzwMSBFlush out buf count fuel).1 = out ++ tail := by
  induction fuel generalizing out buf count with
  | zero =>
      unfold lzwMSBFlush
      exact ⟨[], by simp⟩
  | succ fuel ih =>
      unfold lzwMSBFlush
      by_cases h8 : 8 ≤ count
      · rw [if_pos h8]
        have hrec := ih (out ++ [((buf >>> (count - 8)) &&& 255)])
          (if count - 8 = 0 then 0 else buf &&& ((1 <<< (count - 8)) - 1)) (count - 8)
        rcases hrec with ⟨t, ht⟩
        refine ⟨[((buf >>> (count - 8)) &&& 255)] ++ t, ?_⟩
        dsimp only
        rw [ht]
        simp only [List.append_assoc, List.singleton_append]
      · rw [if_neg h8]
        exact ⟨[], by simp⟩

theorem lzwEmitModel_prefix (order : Nat) (hord : order = 0 ∨ order = 1)
    (out : List Nat) (buf count value width : Nat) :
    ∃ tail, (lzwEmitModel order out buf count value width).1 = out ++ tail := by
  rcases hord with rfl | rfl
  · unfold lzwEmitModel
    simp only [if_pos (rfl : (0 : Nat) = 0)]
    exact ⟨flushBytesFuel ((count + width) / 8)
        (buf ||| (((value &&& ((1 <<< width) - 1)) <<< count))) (count + width), rfl⟩
  · unfold lzwEmitModel
    have hne : ¬ (1 : Nat) = 0 := by decide
    simp only [if_neg hne]
    unfold lzwEmitMSB
    exact lzwMSBFlush_prefix out _ _ _

/-- Final byte padding in `lzw_writer_close`. -/
def lzwPadModel (order : Nat) (out : List Nat) (buf count : Nat) :
    List Nat × Nat × Nat :=
  if 0 < count then
    if order = 0 then (out ++ [buf &&& 255], 0, 0)
    else (out ++ [((buf <<< (8 - count)) &&& 255)], 0, 0)
  else (out, buf, count)

theorem lzwPadModel_spec (order : Nat) (out : List Nat) (buf count : Nat)
    (hbuf : buf < 2 ^ count) :
    (lzwPadModel order out buf count).2.1 = 0 ∧
      (lzwPadModel order out buf count).2.2 = 0 ∧
      (∃ tail, (lzwPadModel order out buf count).1 = out ++ tail) ∧
      (lzwPadModel order out buf count).1.length =
        out.length + (if 0 < count then 1 else 0) := by
  unfold lzwPadModel
  by_cases hpos : 0 < count
  · rw [if_pos hpos]
    by_cases hord : order = 0
    · simp [hord, hpos, List.length_append]
    · simp [hord, hpos, List.length_append]
  · rw [if_neg hpos]
    have hz : count = 0 := by omega
    have hbuf0 : buf = 0 := by
      have : buf < 1 := by simpa [hz] using hbuf
      omega
    subst hz; subst hbuf0
    refine ⟨rfl, rfl, ?_, ?_⟩
    · exact ⟨[], by simp⟩
    · simp

/-- Emit two codes (second width fixed) and pad to a byte boundary. Used for
    `clear/eoi` and `saved/inc_hi/eoi` close paths. -/
def lzwEmitPair (order : Nat) (out : List Nat) (buf count : Nat)
    (c1 w1 c2 w2 : Nat) : List Nat × Nat × Nat :=
  let r1 := lzwEmitModel order out buf count c1 w1
  let r2 := lzwEmitModel order r1.1 r1.2.1 r1.2.2 c2 w2
  lzwPadModel order r2.1 r2.2.1 r2.2.2

theorem lzwEmitPair_spec (order : Nat) (hord : order = 0 ∨ order = 1)
    (out : List Nat) (buf count c1 w1 c2 w2 : Nat)
    (hbuf : buf < 2 ^ count) :
    (lzwEmitPair order out buf count c1 w1 c2 w2).2.1 = 0 ∧
      (lzwEmitPair order out buf count c1 w1 c2 w2).2.2 = 0 ∧
      (∃ tail, (lzwEmitPair order out buf count c1 w1 c2 w2).1 = out ++ tail) ∧
      (lzwEmitPair order out buf count c1 w1 c2 w2).1.length =
        out.length + (count + w1) / 8 +
          (((count + w1) % 8 + w2) / 8) +
          (if 0 < ((count + w1) % 8 + w2) % 8 then 1 else 0) := by
  unfold lzwEmitPair
  have s1 := lzwEmitModel_spec order hord out buf count c1 w1 hbuf
  rcases s1 with ⟨h1len, h1bits, h1buf⟩
  rw [← h1bits] at h1buf
  have s2 := lzwEmitModel_spec order hord
    (lzwEmitModel order out buf count c1 w1).1
    (lzwEmitModel order out buf count c1 w1).2.1
    (lzwEmitModel order out buf count c1 w1).2.2 c2 w2 h1buf
  rcases s2 with ⟨h2len, h2bits, h2buf⟩
  rw [← h2bits] at h2buf
  have ps := lzwPadModel_spec order
    (lzwEmitModel order
      (lzwEmitModel order out buf count c1 w1).1
      (lzwEmitModel order out buf count c1 w1).2.1
      (lzwEmitModel order out buf count c1 w1).2.2 c2 w2).1
    (lzwEmitModel order
      (lzwEmitModel order out buf count c1 w1).1
      (lzwEmitModel order out buf count c1 w1).2.1
      (lzwEmitModel order out buf count c1 w1).2.2 c2 w2).2.1
    (lzwEmitModel order
      (lzwEmitModel order out buf count c1 w1).1
      (lzwEmitModel order out buf count c1 w1).2.1
      (lzwEmitModel order out buf count c1 w1).2.2 c2 w2).2.2
    h2buf
  rcases ps with ⟨hp1, hp2, hpre, hplen⟩
  refine ⟨hp1, hp2, ?_, ?_⟩
  · rcases lzwEmitModel_prefix order hord
      (lzwEmitModel order out buf count c1 w1).1
      (lzwEmitModel order out buf count c1 w1).2.1
      (lzwEmitModel order out buf count c1 w1).2.2 c2 w2 with ⟨t2, ht2⟩
    rcases lzwEmitModel_prefix order hord out buf count c1 w1 with ⟨t1, ht1⟩
    rcases hpre with ⟨t3, ht3⟩
    refine ⟨t1 ++ t2 ++ t3, ?_⟩
    rw [ht3, ht2, ht1]
    simp only [List.append_assoc]
  · rw [hplen, h2len, h1len, h2bits, h1bits]

/-- Emit one code and pad to a byte boundary. -/
def lzwEmitPad (order : Nat) (out : List Nat) (buf count c w : Nat) :
    List Nat × Nat × Nat :=
  let r := lzwEmitModel order out buf count c w
  lzwPadModel order r.1 r.2.1 r.2.2

theorem lzwEmitPad_spec (order : Nat) (hord : order = 0 ∨ order = 1)
    (out : List Nat) (buf count c w : Nat) (hbuf : buf < 2 ^ count) :
    (lzwEmitPad order out buf count c w).2.1 = 0 ∧
      (lzwEmitPad order out buf count c w).2.2 = 0 ∧
      (∃ tail, (lzwEmitPad order out buf count c w).1 = out ++ tail) ∧
      (lzwEmitPad order out buf count c w).1.length =
        out.length + (count + w) / 8 +
          (if 0 < (count + w) % 8 then 1 else 0) := by
  unfold lzwEmitPad
  have s := lzwEmitModel_spec order hord out buf count c w hbuf
  rcases s with ⟨hlen, hbits, hbuf'⟩
  rw [← hbits] at hbuf'
  have ps := lzwPadModel_spec order
    (lzwEmitModel order out buf count c w).1
    (lzwEmitModel order out buf count c w).2.1
    (lzwEmitModel order out buf count c w).2.2 hbuf'
  rcases ps with ⟨hp1, hp2, hpre, hplen⟩
  refine ⟨hp1, hp2, ?_, ?_⟩
  · rcases hpre with ⟨t2, ht2⟩
    rcases lzwEmitModel_prefix order hord out buf count c w with ⟨t1, ht1⟩
    exact ⟨t1 ++ t2, by rw [ht2, ht1, List.append_assoc]⟩
  · rw [hplen, hlen, hbits]

/-- LZW writer close emission (`lzw.x:413-449`): with a saved code emit it,
    run `lzw_inc_hi`, then emit EOI; with no saved code emit clear then EOI at
    the same width; finally flush remaining bits. -/
def lzwWriterCloseModel (order : Nat) (st : LzwEncoderState) (saved : Option Nat)
    (out : List Nat) (buf count : Nat) : List Nat × Nat × Nat :=
  match saved with
  | some c =>
      let r1 := lzwEmitModel order out buf count c st.width
      let st1 := (lzwIncHiModel st).1
      lzwEmitPad order r1.1 r1.2.1 r1.2.2 (lzwEoiCode st.litWidth) st1.width
  | none =>
      lzwEmitPair order out buf count (lzwClearCode st.litWidth) st.width
        (lzwEoiCode st.litWidth) st.width

theorem lzwWriterCloseModel_none_spec (order : Nat) (hord : order = 0 ∨ order = 1)
    (st : LzwEncoderState) (out : List Nat) (buf count : Nat)
    (hbuf : buf < 2 ^ count) :
    (lzwWriterCloseModel order st none out buf count).2.1 = 0 ∧
      (lzwWriterCloseModel order st none out buf count).2.2 = 0 ∧
      (∃ tail, (lzwWriterCloseModel order st none out buf count).1 = out ++ tail) ∧
      (lzwWriterCloseModel order st none out buf count).1.length =
        out.length + (count + st.width) / 8 +
          (((count + st.width) % 8 + st.width) / 8) +
          (if 0 < ((count + st.width) % 8 + st.width) % 8 then 1 else 0) := by
  unfold lzwWriterCloseModel
  exact lzwEmitPair_spec order hord out buf count
    (lzwClearCode st.litWidth) st.width (lzwEoiCode st.litWidth) st.width hbuf

theorem lzwWriterCloseModel_some_spec (order : Nat) (hord : order = 0 ∨ order = 1)
    (st : LzwEncoderState) (c : Nat) (out : List Nat) (buf count : Nat)
    (hbuf : buf < 2 ^ count) :
    let r1 := lzwEmitModel order out buf count c st.width
    (lzwWriterCloseModel order st (some c) out buf count).2.1 = 0 ∧
      (lzwWriterCloseModel order st (some c) out buf count).2.2 = 0 ∧
      (∃ tail, (lzwWriterCloseModel order st (some c) out buf count).1 =
        out ++ tail) ∧
      (lzwWriterCloseModel order st (some c) out buf count).1.length =
        out.length + (count + st.width) / 8 +
          (((count + st.width) % 8 + (lzwIncHiModel st).1.width) / 8) +
          (if 0 < ((count + st.width) % 8 +
            (lzwIncHiModel st).1.width) % 8 then 1 else 0) := by
  intro r1
  unfold lzwWriterCloseModel
  dsimp only
  have s1 := lzwEmitModel_spec order hord out buf count c st.width hbuf
  rcases s1 with ⟨h1len, h1bits, h1buf⟩
  rw [← h1bits] at h1buf
  have s2 := lzwEmitPad_spec order hord
    (lzwEmitModel order out buf count c st.width).1
    (lzwEmitModel order out buf count c st.width).2.1
    (lzwEmitModel order out buf count c st.width).2.2
    (lzwEoiCode st.litWidth) (lzwIncHiModel st).1.width h1buf
  rcases s2 with ⟨hp1, hp2, hpre, hplen⟩
  refine ⟨hp1, hp2, ?_, ?_⟩
  · rcases lzwEmitModel_prefix order hord out buf count c st.width with ⟨t1, ht1⟩
    rcases hpre with ⟨t2, ht2⟩
    exact ⟨t1 ++ t2, by rw [ht2, ht1, List.append_assoc]⟩
  · rw [hplen, h1len, h1bits]

/-- Fields set by `lzw_writer_reset` (`lzw.x:452-469`). -/
structure LzwWriterResetResult where
  order : Nat
  litWidth : Nat
  width : Nat
  nextCode : Nat
  overflow : Nat
  bitBuffer : Nat
  bitCount : Nat
  savedCode : Option Nat
  started : Bool
  closed : Bool
  output : List Nat
  emitted : Nat
  tableKeys : List Int
  tableValues : List Int
  deriving DecidableEq, Repr

def lzwWriterResetModel (order litWidth : Nat) : LzwWriterResetResult :=
  let clear := lzwClearCode litWidth
  { order := order,
    litWidth := litWidth,
    width := litWidth + 1,
    nextCode := clear + 1,
    overflow := clear <<< 1,
    bitBuffer := 0,
    bitCount := 0,
    savedCode := none,
    started := false,
    closed := false,
    output := [],
    emitted := 0,
    tableKeys := List.replicate 16384 (-1),
    tableValues := List.replicate 16384 (-1) }

theorem lzwWriterResetModel_fields (order litWidth : Nat) :
    let r := lzwWriterResetModel order litWidth
    r.order = order ∧ r.litWidth = litWidth ∧ r.width = litWidth + 1 ∧
      r.nextCode = lzwClearCode litWidth + 1 ∧
      r.overflow = lzwClearCode litWidth <<< 1 ∧
      r.bitBuffer = 0 ∧ r.bitCount = 0 ∧ r.savedCode = none ∧
      r.started = false ∧ r.closed = false ∧ r.output = [] ∧ r.emitted = 0 ∧
      r.tableKeys.length = 16384 ∧ r.tableValues.length = 16384 ∧
      (∀ x ∈ r.tableKeys, x = -1) ∧ (∀ x ∈ r.tableValues, x = -1) := by
  dsimp only
  unfold lzwWriterResetModel
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_⟩
  · simp [List.length_replicate]
  · simp [List.length_replicate]
  · intro x hx
    exact mem_replicate_eq (-1) x 16384 hx
  · intro x hx
    exact mem_replicate_eq (-1) x 16384 hx

/-- `lzw_reader_reset` (`lzw.x:241-257`) reinitializes bit/dictionary state,
    keeps `order` and `litWidth`, and reopens the reader. -/
structure LzwReaderState where
  data : List Nat
  order : Nat
  litWidth : Nat
  position : Nat
  bitBuffer : Nat
  bitCount : Nat
  clearCode : Nat
  eoiCode : Nat
  nextCode : Nat
  width : Nat
  output : List Nat
  done : Bool
  closed : Bool
  deriving DecidableEq, Repr

def lzwReaderResetModel (r : LzwReaderState) (data : List Nat) : LzwReaderState :=
  { r with
    data := data,
    position := 0,
    bitBuffer := 0,
    bitCount := 0,
    clearCode := 2 ^ r.litWidth,
    eoiCode := 2 ^ r.litWidth + 1,
    nextCode := 2 ^ r.litWidth + 2,
    width := r.litWidth + 1,
    output := [],
    done := false,
    closed := false }

theorem lzwReaderResetModel_fields (r : LzwReaderState) (data : List Nat) :
    let r' := lzwReaderResetModel r data
    r'.data = data ∧ r'.order = r.order ∧ r'.litWidth = r.litWidth ∧
      r'.position = 0 ∧ r'.bitBuffer = 0 ∧ r'.bitCount = 0 ∧
      r'.clearCode = 2 ^ r.litWidth ∧ r'.eoiCode = 2 ^ r.litWidth + 1 ∧
      r'.nextCode = 2 ^ r.litWidth + 2 ∧ r'.width = r.litWidth + 1 ∧
      r'.output = [] ∧ r'.done = false ∧ r'.closed = false := by
  simp [lzwReaderResetModel]

def lzwReaderCloseModel (r : LzwReaderState) : LzwReaderState :=
  { r with closed := true, done := true }

theorem lzwReaderCloseModel_fields (r : LzwReaderState) :
    let r' := lzwReaderCloseModel r
    r'.closed = true ∧ r'.done = true ∧ r'.data = r.data ∧
      r'.position = r.position ∧ r'.clearCode = r.clearCode := by
  simp [lzwReaderCloseModel]

/-! ### LZW dictionary expansion and decode state machine (`lzw.x:98-199`) -/

/-- Reverse chain expansion of an LZW code: for `c < clear` stops at the
    literal root; otherwise prepends `suffix c` and follows `pref c`.
    `lzwExpandFuel` reverses this to source's `tail`-reversal order. -/
def lzwExpandRev (clear : Nat) (pref suffix : Nat → Nat) : Nat → Nat → List Nat
  | 0, c => if c < clear then [c] else []
  | f + 1, c =>
      if c < clear then [c]
      else suffix c :: lzwExpandRev clear pref suffix f (pref c)

def lzwExpandFuel (clear : Nat) (pref suffix : Nat → Nat) (fuel c : Nat) : List Nat :=
  (lzwExpandRev clear pref suffix fuel c).reverse

theorem lzwExpandRev_root (clear : Nat) (pref suffix : Nat → Nat)
    (fuel c : Nat) (h : c < clear) :
    lzwExpandRev clear pref suffix fuel c = [c] := by
  cases fuel <;> simp [lzwExpandRev, h]

theorem lzwExpandRev_step (clear : Nat) (pref suffix : Nat → Nat)
    (fuel c : Nat) (h : ¬ c < clear) :
    lzwExpandRev clear pref suffix (fuel + 1) c =
      suffix c :: lzwExpandRev clear pref suffix fuel (pref c) := by
  simp [lzwExpandRev, h]

/-- If the dictionary parent pointers strictly decrease above `clear`, an
    expansion with fuel greater than the starting code reaches a literal root;
    the final element of the reverse chain is that root. -/
theorem lzwExpandRev_ends_root (clear : Nat) (pref suffix : Nat → Nat)
    (hdesc : ∀ c, clear ≤ c → pref c < c) :
    ∀ fuel c, c < fuel →
      ∃ r pre, r < clear ∧
        lzwExpandRev clear pref suffix fuel c = pre ++ [r] := by
  intro fuel
  induction fuel with
  | zero =>
      intro c hc
      omega
  | succ f ih =>
      intro c hc
      by_cases hroot : c < clear
      · exact ⟨c, [], hroot, by simp [lzwExpandRev, hroot]⟩
      · have hge : clear ≤ c := by omega
        have hpc : pref c < f := by
          have := hdesc c hge
          omega
        rcases ih (pref c) hpc with ⟨r, pre, hr, hpre⟩
        refine ⟨r, suffix c :: pre, hr, ?_⟩
        rw [lzwExpandRev_step clear pref suffix f c hroot, hpre]
        simp only [List.cons_append]

theorem lzwExpandFuel_root (clear : Nat) (pref suffix : Nat → Nat)
    (hdesc : ∀ c, clear ≤ c → pref c < c) (fuel c : Nat) (hc : c < fuel) :
    ∃ r rest, r < clear ∧
      lzwExpandFuel clear pref suffix fuel c = r :: rest := by
  rcases lzwExpandRev_ends_root clear pref suffix hdesc fuel c hc with
    ⟨r, pre, hr, hpre⟩
  refine ⟨r, pre.reverse, hr, ?_⟩
  unfold lzwExpandFuel
  rw [hpre]
  simp only [List.reverse_append, List.reverse_singleton, List.singleton_append,
    List.reverse_reverse]

/-- Dictionary `pref`/`suffix` update performed by the decoder when a code
    is inserted at index `hi`. -/
structure LzwDictModel where
  pref : Nat → Nat
  suffix : Nat → Nat

def lzwDictInsert (d : LzwDictModel) (hi prev code : Nat) : LzwDictModel :=
  { pref := fun x => if x = hi then prev else d.pref x,
    suffix := fun x => if x = hi then code else d.suffix x }

theorem lzwDictInsert_pref_self (d : LzwDictModel) (hi prev code : Nat) :
    (lzwDictInsert d hi prev code).pref hi = prev := by
  simp [lzwDictInsert]

theorem lzwDictInsert_suffix_self (d : LzwDictModel) (hi prev code : Nat) :
    (lzwDictInsert d hi prev code).suffix hi = code := by
  simp [lzwDictInsert]

theorem lzwDictInsert_pref_ne (d : LzwDictModel) (hi prev code x : Nat)
    (hx : x ≠ hi) :
    (lzwDictInsert d hi prev code).pref x = d.pref x := by
  simp [lzwDictInsert, hx]

theorem lzwDictInsert_suffix_ne (d : LzwDictModel) (hi prev code x : Nat)
    (hx : x ≠ hi) :
    (lzwDictInsert d hi prev code).suffix x = d.suffix x := by
  simp [lzwDictInsert, hx]

theorem lzwDictInsert_desc (d : LzwDictModel) (clear hi prev : Nat)
    (hdesc : ∀ c, clear ≤ c → d.pref c < c) (hprev : prev < hi) :
    ∀ c, clear ≤ c → (lzwDictInsert d hi prev code).pref c < c := by
  intro c hc
  by_cases hx : c = hi
  · subst hx
    rw [lzwDictInsert_pref_self]
    exact hprev
  · rw [lzwDictInsert_pref_ne d hi prev code c hx]
    exact hdesc c hc

structure LzwDecodeState where
  clear : Nat
  eoi : Nat
  litWidth : Nat
  width : Nat
  hi : Nat
  overflow : Nat
  last : Option Nat
  outLen : Nat
  maxOut : Nat
  deriving DecidableEq, Repr

structure LzwDecodeInv (st : LzwDecodeState) : Prop where
  lit2 : 2 ≤ st.litWidth
  lit8 : st.litWidth ≤ 8
  clearEq : st.clear = 2 ^ st.litWidth
  eoiEq : st.eoi = st.clear + 1
  hiGe : st.eoi ≤ st.hi
  widthLe : st.width ≤ 12
  ovEq : st.overflow = 2 ^ st.width
  hiLt : st.hi < st.overflow
  eoiLt : st.eoi < st.overflow
  outLe : st.outLen ≤ st.maxOut

inductive LzwDecodeOutcome where
  | failed
  | done (outLen : Nat)
  | cont (state : LzwDecodeState)
  deriving DecidableEq, Repr

def lzwDecodeAdvance (st : LzwDecodeState) (outLen lastCode : Nat) :
    LzwDecodeOutcome :=
  let hi1 := st.hi + 1
  if hi1 ≥ st.overflow then
    if st.width = 12 then
      .cont { st with last := none, hi := hi1 - 1, outLen := outLen }
    else
      .cont { st with width := st.width + 1, overflow := st.overflow <<< 1, last := some lastCode, hi := hi1, outLen := outLen }
  else
    .cont { st with last := some lastCode, hi := hi1, outLen := outLen }

def lzwDecodeClearState (st : LzwDecodeState) : LzwDecodeState :=
  { st with width := st.litWidth + 1, hi := st.eoi, overflow := 2 ^ (st.litWidth + 1), last := none }

theorem lzwDecodeClearState_fields (st : LzwDecodeState) :
    (lzwDecodeClearState st).width = st.litWidth + 1 ∧
      (lzwDecodeClearState st).hi = st.eoi ∧
      (lzwDecodeClearState st).overflow = 2 ^ (st.litWidth + 1) ∧
      (lzwDecodeClearState st).last = none ∧
      (lzwDecodeClearState st).outLen = st.outLen := by
  simp [lzwDecodeClearState]

theorem lzwDecodeClearState_inv (st : LzwDecodeState) (hinv : LzwDecodeInv st) :
    LzwDecodeInv (lzwDecodeClearState st) := by
  have hpowlt : st.eoi < 2 ^ (st.litWidth + 1) := by
    rw [hinv.eoiEq, hinv.clearEq, Nat.pow_succ]
    have h4 : 4 ≤ 2 ^ st.litWidth := by
      have h := Nat.pow_le_pow_right (by decide : 0 < 2) hinv.lit2
      simpa using h
    omega
  have hlit8 := hinv.lit8
  refine { lit2 := hinv.lit2, lit8 := hinv.lit8, clearEq := by simpa [lzwDecodeClearState] using hinv.clearEq, eoiEq := by simpa [lzwDecodeClearState] using hinv.eoiEq, hiGe := by simp [lzwDecodeClearState], widthLe := by simp [lzwDecodeClearState]; omega, ovEq := by simp [lzwDecodeClearState], hiLt := by simpa [lzwDecodeClearState] using hpowlt, eoiLt := by simpa [lzwDecodeClearState] using hpowlt, outLe := by simpa [lzwDecodeClearState] using hinv.outLe }

def lzwInitialDecodeState (litWidth maxOut : Nat) : LzwDecodeState :=
  { clear := 2 ^ litWidth,
    eoi := 2 ^ litWidth + 1,
    litWidth := litWidth,
    width := litWidth + 1,
    hi := 2 ^ litWidth + 1,
    overflow := 2 ^ (litWidth + 1),
    last := none,
    outLen := 0,
    maxOut := maxOut }

theorem lzwInitialDecodeState_inv (litWidth maxOut : Nat)
    (h2 : 2 ≤ litWidth) (h8 : litWidth ≤ 8) :
    LzwDecodeInv (lzwInitialDecodeState litWidth maxOut) := by
  have hlt : 2 ^ litWidth + 1 < 2 ^ (litWidth + 1) := by
    rw [Nat.pow_succ]
    have h4 : 4 ≤ 2 ^ litWidth := by
      have h := Nat.pow_le_pow_right (by decide : 0 < 2) h2
      simpa using h
    omega
  refine { lit2 := h2, lit8 := h8, clearEq := by simp [lzwInitialDecodeState], eoiEq := by simp [lzwInitialDecodeState], hiGe := by simp [lzwInitialDecodeState], widthLe := by simp [lzwInitialDecodeState]; omega, ovEq := by simp [lzwInitialDecodeState], hiLt := by simpa [lzwInitialDecodeState] using hlt, eoiLt := by simpa [lzwInitialDecodeState] using hlt, outLe := by simp [lzwInitialDecodeState] }

theorem lzwDecodeAdvance_outLen (st : LzwDecodeState) (outLen lastCode : Nat)
    (st' : LzwDecodeState)
    (h : lzwDecodeAdvance st outLen lastCode = .cont st') :
    st'.outLen = outLen := by
  unfold lzwDecodeAdvance at h
  by_cases hov : st.hi + 1 ≥ st.overflow
  · rw [if_pos hov] at h
    by_cases h12 : st.width = 12
    · rw [if_pos h12] at h
      cases h
      rfl
    · rw [if_neg h12] at h
      cases h
      rfl
  · rw [if_neg hov] at h
    cases h
    rfl

theorem lzwDecodeAdvance_inv (st : LzwDecodeState) (outLen lastCode : Nat)
    (st' : LzwDecodeState) (hinv : LzwDecodeInv st) (houtle : outLen ≤ st.maxOut)
    (h : lzwDecodeAdvance st outLen lastCode = .cont st') :
    LzwDecodeInv st' := by
  unfold lzwDecodeAdvance at h
  by_cases hov : st.hi + 1 ≥ st.overflow
  · rw [if_pos hov] at h
    by_cases h12 : st.width = 12
    · rw [if_pos h12] at h
      cases h
      have hhiGe := hinv.hiGe
      have hhiLt := hinv.hiLt
      refine { lit2 := hinv.lit2, lit8 := hinv.lit8, clearEq := hinv.clearEq, eoiEq := hinv.eoiEq, hiGe := by dsimp only; omega, widthLe := hinv.widthLe, ovEq := hinv.ovEq, hiLt := by dsimp only; omega, eoiLt := hinv.eoiLt, outLe := houtle }
    · rw [if_neg h12] at h
      cases h
      have hwidthLe := hinv.widthLe
      have hhiGe := hinv.hiGe
      have hhiLt := hinv.hiLt
      have hwidth_lt : st.width < 12 := by omega
      have hoveq' : st.overflow <<< 1 = 2 ^ (st.width + 1) := by
        rw [Nat.shiftLeft_eq, hinv.ovEq]
        simpa using (Nat.pow_succ 2 st.width).symm
      have hov_eq : st.hi + 1 = st.overflow := by omega
      have hnewlt : st.hi + 1 < st.overflow <<< 1 := by
        rw [hov_eq, Nat.shiftLeft_eq]
        have hpos : 0 < st.overflow := by
          rw [hinv.ovEq]; exact Nat.two_pow_pos _
        simp only [Nat.pow_one]
        omega
      have heoi_new : st.eoi < st.overflow <<< 1 := by
        rw [Nat.shiftLeft_eq]
        have := hinv.eoiLt
        have hpos : 0 < st.overflow := by
          rw [hinv.ovEq]; exact Nat.two_pow_pos _
        simp only [Nat.pow_one]
        omega
      refine { lit2 := hinv.lit2, lit8 := hinv.lit8, clearEq := hinv.clearEq, eoiEq := hinv.eoiEq, hiGe := by dsimp only; omega, widthLe := by dsimp only; omega, ovEq := hoveq', hiLt := hnewlt, eoiLt := heoi_new, outLe := houtle }
  · rw [if_neg hov] at h
    cases h
    have hhiGe := hinv.hiGe
    have hhiLt := hinv.hiLt
    refine { lit2 := hinv.lit2, lit8 := hinv.lit8, clearEq := hinv.clearEq, eoiEq := hinv.eoiEq, hiGe := by dsimp only; omega, widthLe := hinv.widthLe, ovEq := hinv.ovEq, hiLt := by dsimp only; omega, eoiLt := hinv.eoiLt, outLe := houtle }

/-- One decoded code's control-flow step (`lzw.x:123-197`). `expLen` is the
    length of the dictionary expansion for codes in `(clear, hi]`. -/
def lzwDecodeStep (expLen : Nat) (st : LzwDecodeState) (code : Nat) :
    LzwDecodeOutcome :=
  if code < st.clear then
    if st.outLen ≥ st.maxOut then .failed
    else lzwDecodeAdvance st (st.outLen + 1) code
  else if code = st.clear then
    .cont (lzwDecodeClearState st)
  else if code = st.eoi then
    .done st.outLen
  else if code ≤ st.hi then
    if code = st.hi ∧ st.last = none then .failed
    else if st.outLen + expLen > st.maxOut then .failed
    else lzwDecodeAdvance st (st.outLen + expLen) code
  else .failed

theorem lzwDecodeStep_clear (expLen : Nat) (st : LzwDecodeState) (code : Nat)
    (hlt : ¬ code < st.clear) (hclear : code = st.clear) :
    lzwDecodeStep expLen st code = .cont (lzwDecodeClearState st) := by
  unfold lzwDecodeStep
  rw [if_neg hlt, if_pos hclear]

theorem lzwDecodeStep_eoi (expLen : Nat) (st : LzwDecodeState) (code : Nat)
    (hlt : ¬ code < st.clear) (hclear : code ≠ st.clear)
    (heoi : code = st.eoi) :
    lzwDecodeStep expLen st code = .done st.outLen := by
  unfold lzwDecodeStep
  rw [if_neg hlt, if_neg hclear, if_pos heoi]

theorem lzwDecodeStep_literal_limit (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : code < st.clear) (hlim : st.outLen ≥ st.maxOut) :
    lzwDecodeStep expLen st code = .failed := by
  unfold lzwDecodeStep
  rw [if_pos hlt, if_pos hlim]

theorem lzwDecodeStep_literal_cont (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : code < st.clear) (hlim : ¬ st.outLen ≥ st.maxOut) :
    lzwDecodeStep expLen st code =
      lzwDecodeAdvance st (st.outLen + 1) code := by
  unfold lzwDecodeStep
  rw [if_pos hlt, if_neg hlim]

theorem lzwDecodeStep_repeat_invalid (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : ¬ code < st.clear) (hclear : code ≠ st.clear)
    (heoi : code ≠ st.eoi) (hle : code ≤ st.hi)
    (hbad : code = st.hi ∧ st.last = none) :
    lzwDecodeStep expLen st code = .failed := by
  unfold lzwDecodeStep
  rw [if_neg hlt, if_neg hclear, if_neg heoi, if_pos hle, if_pos hbad]

theorem lzwDecodeStep_expansion_limit (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : ¬ code < st.clear) (hclear : code ≠ st.clear)
    (heoi : code ≠ st.eoi) (hle : code ≤ st.hi)
    (hnotbad : ¬ (code = st.hi ∧ st.last = none))
    (hlim : st.outLen + expLen > st.maxOut) :
    lzwDecodeStep expLen st code = .failed := by
  unfold lzwDecodeStep
  rw [if_neg hlt, if_neg hclear, if_neg heoi, if_pos hle, if_neg hnotbad, if_pos hlim]

theorem lzwDecodeStep_expansion_cont (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : ¬ code < st.clear) (hclear : code ≠ st.clear)
    (heoi : code ≠ st.eoi) (hle : code ≤ st.hi)
    (hnotbad : ¬ (code = st.hi ∧ st.last = none))
    (hlim : ¬ st.outLen + expLen > st.maxOut) :
    lzwDecodeStep expLen st code =
      lzwDecodeAdvance st (st.outLen + expLen) code := by
  unfold lzwDecodeStep
  rw [if_neg hlt, if_neg hclear, if_neg heoi, if_pos hle, if_neg hnotbad, if_neg hlim]

theorem lzwDecodeStep_invalid_code (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : ¬ code < st.clear) (hclear : code ≠ st.clear)
    (heoi : code ≠ st.eoi) (hgt : st.hi < code) :
    lzwDecodeStep expLen st code = .failed := by
  unfold lzwDecodeStep
  have hle : ¬ code ≤ st.hi := by omega
  rw [if_neg hlt, if_neg hclear, if_neg heoi, if_neg hle]

theorem lzwDecodeStep_cont_spec (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (st' : LzwDecodeState) (hinv : LzwDecodeInv st)
    (h : lzwDecodeStep expLen st code = .cont st') :
    LzwDecodeInv st' ∧ st.outLen ≤ st'.outLen ∧ st'.outLen ≤ st.maxOut := by
  unfold lzwDecodeStep at h
  by_cases hlt : code < st.clear
  · rw [if_pos hlt] at h
    by_cases hlim : st.outLen ≥ st.maxOut
    · rw [if_pos hlim] at h
      simp at h
    · rw [if_neg hlim] at h
      have houtle : st.outLen + 1 ≤ st.maxOut := by omega
      have hinv' := lzwDecodeAdvance_inv st (st.outLen + 1) code st' hinv houtle h
      have ho := lzwDecodeAdvance_outLen st (st.outLen + 1) code st' h
      refine ⟨hinv', by omega, ?_⟩
      rw [ho]
      exact houtle
  · rw [if_neg hlt] at h
    by_cases hclear : code = st.clear
    · rw [if_pos hclear] at h
      cases h
      refine ⟨lzwDecodeClearState_inv st hinv, ?_, hinv.outLe⟩
      simp [lzwDecodeClearState]
    · rw [if_neg hclear] at h
      by_cases heoi : code = st.eoi
      · rw [if_pos heoi] at h
        simp at h
      · rw [if_neg heoi] at h
        by_cases hle : code ≤ st.hi
        · rw [if_pos hle] at h
          by_cases hbad : code = st.hi ∧ st.last = none
          · rw [if_pos hbad] at h
            simp at h
          · rw [if_neg hbad] at h
            by_cases hlim : st.outLen + expLen > st.maxOut
            · rw [if_pos hlim] at h
              simp at h
            · rw [if_neg hlim] at h
              have houtle : st.outLen + expLen ≤ st.maxOut := by omega
              have hinv' := lzwDecodeAdvance_inv st (st.outLen + expLen) code st' hinv houtle h
              have ho := lzwDecodeAdvance_outLen st (st.outLen + expLen) code st' h
              refine ⟨hinv', by omega, ?_⟩
              rw [ho]
              exact houtle
        · rw [if_neg hle] at h
          simp at h

theorem lzwDecodeStep_literal_cont_length (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (st' : LzwDecodeState) (hlt : code < st.clear)
    (hlim : ¬ st.outLen ≥ st.maxOut)
    (h : lzwDecodeStep expLen st code = .cont st') :
    st'.outLen = st.outLen + 1 := by
  rw [lzwDecodeStep_literal_cont expLen st code hlt hlim] at h
  exact lzwDecodeAdvance_outLen st (st.outLen + 1) code st' h

theorem lzwDecodeStep_expansion_cont_length (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (st' : LzwDecodeState) (hlt : ¬ code < st.clear)
    (hclear : code ≠ st.clear) (heoi : code ≠ st.eoi) (hle : code ≤ st.hi)
    (hnotbad : ¬ (code = st.hi ∧ st.last = none))
    (hlim : ¬ st.outLen + expLen > st.maxOut)
    (h : lzwDecodeStep expLen st code = .cont st') :
    st'.outLen = st.outLen + expLen := by
  rw [lzwDecodeStep_expansion_cont expLen st code hlt hclear heoi hle hnotbad hlim] at h
  exact lzwDecodeAdvance_outLen st (st.outLen + expLen) code st' h

theorem lzwDecodeStep_clear_length (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (st' : LzwDecodeState) (hclear : code = st.clear)
    (h : lzwDecodeStep expLen st code = .cont st') :
    st'.outLen = st.outLen := by
  have hlt : ¬ code < st.clear := by omega
  rw [lzwDecodeStep_clear expLen st code hlt hclear] at h
  cases h
  rfl

/-- Writer open-addressing table update: storing `key -> next_code` at the
    selected empty slot (the probe search itself is covered by `lzwProbeN`). -/
def lzwTableInsert (keys vals : List Nat) (slot key value : Nat) :
    List Nat × List Nat :=
  (dynSetAt keys slot key, dynSetAt vals slot value)

theorem lzwTableInsert_lengths (keys vals : List Nat) (slot key value : Nat) :
    (lzwTableInsert keys vals slot key value).1.length = keys.length ∧
      (lzwTableInsert keys vals slot key value).2.length = vals.length := by
  simp [lzwTableInsert, dynSetAt_length]

theorem lzwTableInsert_getD_self (keys vals : List Nat) (slot key value : Nat)
    (hk : slot < keys.length) (hv : slot < vals.length) :
    (lzwTableInsert keys vals slot key value).1.getD slot 0 = key ∧
      (lzwTableInsert keys vals slot key value).2.getD slot 0 = value := by
  exact ⟨dynSetAt_getD_self keys slot key hk,
    dynSetAt_getD_self vals slot value hv⟩

theorem lzwTableInsert_hash_slot_lt (key : Nat) :
    lzwTableHash key < 16384 := lzwTableHash_lt key

/-- Writer table probe step preserves the slot bound. -/
theorem lzwTableProbe_step_lt (slot : Nat) (h : slot < 16384) :
    lzwProbeNext slot < 16384 := lzwProbeNext_lt slot

/-- Early-return guard of `lzw_writer_close`: a closed writer emits nothing. -/
def lzwWriterCloseGuard (closed : Bool) (chunk : List Nat) : List Nat :=
  if closed then [] else chunk

theorem lzwWriterCloseGuard_closed (chunk : List Nat) :
    lzwWriterCloseGuard true chunk = [] := rfl

theorem lzwWriterCloseGuard_open (chunk : List Nat) :
    lzwWriterCloseGuard false chunk = chunk := rfl


/-! ### TAR byte-level PAX parsing, header assembly, copy-out and zero-block termination (`tar.x`) -/

/-- Find the first byte equal to `target` in `data[pos..finish)`. -/
def tarPaxScanByte (data : List Nat) (pos finish target : Nat) : Nat → Option Nat
  | 0 => none
  | f + 1 =>
      if finish ≤ pos then none
      else if getByte data pos = target then some pos
      else tarPaxScanByte data (pos + 1) finish target f

theorem tarPaxScanByte_some_spec (data : List Nat) (pos finish target fuel res : Nat)
    (h : tarPaxScanByte data pos finish target fuel = some res) :
    pos ≤ res ∧ res < finish ∧ getByte data res = target ∧
      ∀ i, pos ≤ i → i < res → getByte data i ≠ target := by
  induction fuel generalizing pos with
  | zero => simp [tarPaxScanByte] at h
  | succ f ih =>
      unfold tarPaxScanByte at h
      by_cases hge : finish ≤ pos
      · rw [if_pos hge] at h; simp at h
      · rw [if_neg hge] at h
        by_cases ht : getByte data pos = target
        · rw [if_pos ht] at h
          injection h with hr; subst res
          refine ⟨Nat.le_refl pos, ?_, ht, ?_⟩
          · omega
          · intro i hipos hires; omega
        · rw [if_neg ht] at h
          have hrec := ih (pos + 1) h
          refine ⟨by omega, hrec.2.1, hrec.2.2.1, ?_⟩
          intro i hipos hires
          by_cases hieq : i = pos
          · subst hieq; exact ht
          · exact hrec.2.2.2 i (by omega) hires

theorem tarPaxScanByte_none_spec (data : List Nat) (pos finish target fuel : Nat)
    (hcover : finish ≤ pos + fuel)
    (h : tarPaxScanByte data pos finish target fuel = none) :
    ∀ i, pos ≤ i → i < finish → getByte data i ≠ target := by
  induction fuel generalizing pos with
  | zero =>
      intro i hipos hifin
      omega
  | succ f ih =>
      unfold tarPaxScanByte at h
      by_cases hge : finish ≤ pos
      · intro i hipos hifin; omega
      · rw [if_neg hge] at h
        by_cases ht : getByte data pos = target
        · rw [if_pos ht] at h; simp at h
        · rw [if_neg ht] at h
          intro i hipos hifin
          by_cases hieq : i = pos
          · subst hieq; exact ht
          · exact ih (pos + 1) (by omega) h i (by omega) hifin

/-- Decimal parser for the leading record-length field of a PAX record. -/
def tarParseDecFuel (fuel acc : Nat) (ds : List Nat) : Option Nat :=
  match fuel with
  | 0 => if ds = [] then some acc else none
  | f + 1 =>
      match ds with
      | [] => some acc
      | d :: rest =>
          if 48 ≤ d ∧ d ≤ 57 then
            tarParseDecFuel f (acc * 10 + (d - 48)) rest
          else none

def tarParseDec (ds : List Nat) : Option Nat :=
  if ds = [] then none else tarParseDecFuel ds.length 0 ds

theorem tarParseDecFuel_some_digits (fuel acc : Nat) (ds : List Nat) (n : Nat)
    (h : tarParseDecFuel fuel acc ds = some n) :
    ∀ d ∈ ds, 48 ≤ d ∧ d ≤ 57 := by
  induction fuel generalizing acc ds with
  | zero =>
      unfold tarParseDecFuel at h
      by_cases hnil : ds = []
      · subst hnil
        intro d hd
        simp at hd
      · rw [if_neg hnil] at h
        simp at h
  | succ f ih =>
      unfold tarParseDecFuel at h
      cases ds with
      | nil => intro d hd; simp at hd
      | cons d rest =>
          dsimp only at h
          by_cases hd : 48 ≤ d ∧ d ≤ 57
          · rw [if_pos hd] at h
            intro x hx
            rw [List.mem_cons] at hx
            rcases hx with rfl | hx
            · exact hd
            · exact ih (acc * 10 + (d - 48)) rest h x hx
          · rw [if_neg hd] at h; simp at h

theorem tarParseDec_some_digits (ds : List Nat) (n : Nat)
    (h : tarParseDec ds = some n) :
    ds ≠ [] ∧ ∀ d ∈ ds, 48 ≤ d ∧ d ≤ 57 := by
  unfold tarParseDec at h
  by_cases hnil : ds = []
  · rw [if_pos hnil] at h; simp at h
  · rw [if_neg hnil] at h
    refine ⟨hnil, ?_⟩
    cases ds with
    | nil => contradiction
    | cons d rest =>
        have hdig := tarParseDecFuel_some_digits (d :: rest).length 0 (d :: rest) n h
        exact hdig

theorem tarParseDec_examples :
    tarParseDec [49, 50, 51] = some 123 ∧
      tarParseDec [48] = some 0 ∧
      tarParseDec [] = none ∧
      tarParseDec [49, 48] = some 10 := by decide

/-- Parse one PAX record at `pos` inside `data[pos..finish)`, returning
    `(key, value, rec_end)` per `tar_parse_pax_records` (`tar.x:166-230`). -/
def tarPaxRecordParseAt (data : List Nat) (pos finish : Nat) :
    Option ((List Nat × List Nat) × Nat) :=
  match tarPaxScanByte data pos finish 32 (finish - pos) with
  | none => none
  | some sp =>
      match tarParseDec (sliceRange data pos sp) with
      | none => none
      | some recLen =>
          if recLen < 5 then none
          else
            let recEnd := pos + recLen
            if recEnd > finish then none
            else if getByte data (recEnd - 1) ≠ 10 then none
            else
              let bodyStart := sp + 1
              let bodyEnd := recEnd - 1
              match tarPaxScanByte data bodyStart bodyEnd 61 (bodyEnd - bodyStart) with
              | none => none
              | some eq =>
                  if eq = bodyStart then none
                  else some ((sliceRange data bodyStart eq,
                    sliceRange data (eq + 1) bodyEnd), recEnd)

theorem tarPaxRecordParseAt_some_spec (data : List Nat) (pos finish : Nat)
    (kv : List Nat × List Nat) (pos' : Nat)
    (hfin : finish ≤ data.length)
    (h : tarPaxRecordParseAt data pos finish = some (kv, pos')) :
    pos < pos' ∧ pos' ≤ finish ∧ (kv.1).length > 0 ∧
      5 ≤ pos' - pos := by
  rcases kv with ⟨k, v⟩
  unfold tarPaxRecordParseAt at h
  cases hscan : tarPaxScanByte data pos finish 32 (finish - pos) with
  | none => rw [hscan] at h; simp at h
  | some sp =>
      rw [hscan] at h
      dsimp only at h
      have hsp := tarPaxScanByte_some_spec data pos finish 32 (finish - pos) sp hscan
      cases hdec : tarParseDec (sliceRange data pos sp) with
      | none => rw [hdec] at h; simp at h
      | some recLen =>
          rw [hdec] at h
          dsimp only at h
          have hdig := tarParseDec_some_digits (sliceRange data pos sp) recLen hdec
          by_cases hlt : recLen < 5
          · rw [if_pos hlt] at h; simp at h
          · rw [if_neg hlt] at h
            by_cases hrecEnd : pos + recLen > finish
            · rw [if_pos hrecEnd] at h
              simp at h
            · rw [if_neg hrecEnd] at h
              by_cases hnl : getByte data (pos + recLen - 1) ≠ 10
              · rw [if_pos hnl] at h; simp at h
              · rw [if_neg hnl] at h
                cases heq : tarPaxScanByte data (sp + 1) (pos + recLen - 1) 61
                    (pos + recLen - 1 - (sp + 1)) with
                | none => rw [heq] at h; simp at h
                | some eq =>
                    rw [heq] at h
                    dsimp only at h
                    have hspec := tarPaxScanByte_some_spec data (sp + 1)
                      (pos + recLen - 1) 61 (pos + recLen - 1 - (sp + 1)) eq heq
                    by_cases heq0 : eq = sp + 1
                    · rw [if_pos heq0] at h; simp at h
                    · rw [if_neg heq0] at h
                      injection h with hp
                      injection hp with hpair hposEq
                      injection hpair with hk hv
                      rw [← hposEq]
                      have hkeylen : (sliceRange data (sp + 1) eq).length > 0 := by
                        rw [sliceRange_length_of_le data (sp + 1) eq (by omega)]
                        omega
                      refine ⟨by omega, ?_, ?_, by omega⟩
                      · omega
                      · rw [← hk]
                        exact hkeylen

/-- Fuel-bounded loop over a PAX payload, returning records and final offset. -/
def tarPaxRecordsFuel (fuel : Nat) (data : List Nat) (pos finish : Nat) :
    Option (List (List Nat × List Nat) × Nat) :=
  match fuel with
  | 0 => if pos = finish then some ([], pos) else none
  | f + 1 =>
      if pos = finish then some ([], pos)
      else if finish < pos then none
      else
        match tarPaxRecordParseAt data pos finish with
        | none => none
        | some t =>
            match tarPaxRecordsFuel f data t.2 finish with
            | none => none
            | some rest => some ((t.1.1, t.1.2) :: rest.1, rest.2)

theorem tarPaxRecordsFuel_some_spec (fuel : Nat) (data : List Nat)
    (pos finish : Nat) (recs : List (List Nat × List Nat)) (fin : Nat)
    (hpos : pos ≤ finish) (hfin : finish ≤ data.length)
    (h : tarPaxRecordsFuel fuel data pos finish = some (recs, fin)) :
    fin = finish ∧ ∀ kv ∈ recs, (kv.1).length > 0 := by
  revert pos recs fin hpos h
  induction fuel with
  | zero =>
      intro pos recs fin hpos h
      unfold tarPaxRecordsFuel at h
      by_cases hpeq : pos = finish
      · rw [if_pos hpeq] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hrecs, hfinEq⟩
        subst hrecs; subst fin
        exact ⟨hpeq, by simp⟩
      · rw [if_neg hpeq] at h; simp at h
  | succ f ih =>
      intro pos recs fin hpos h
      unfold tarPaxRecordsFuel at h
      by_cases hpeq : pos = finish
      · rw [if_pos hpeq] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hrecs, hfinEq⟩
        subst hrecs; subst fin
        exact ⟨hpeq, by simp⟩
      · rw [if_neg hpeq] at h
        by_cases hlt : finish < pos
        · rw [if_pos hlt] at h; simp at h
        · rw [if_neg hlt] at h
          cases hp : tarPaxRecordParseAt data pos finish with
          | none => rw [hp] at h; simp at h
          | some t =>
              rw [hp] at h
              dsimp only at h
              have hps := tarPaxRecordParseAt_some_spec data pos finish t.1 t.2
                hfin hp
              rcases t with ⟨kv, pos1⟩
              cases hr : tarPaxRecordsFuel f data pos1 finish with
              | none => rw [hr] at h; simp at h
              | some rest =>
                  rw [hr] at h
                  simp only [Option.some.injEq, Prod.mk.injEq] at h
                  rcases h with ⟨hrecs, hfinEq⟩
                  subst recs; subst fin
                  have hps2 := hps
                  rcases hps2 with ⟨hlt1, hle1, hkeylen, _⟩
                  have hrec := ih pos1 rest.1 rest.2 (by omega) hr
                  refine ⟨hrec.1, ?_⟩
                  intro kv' hmem
                  rw [List.mem_cons] at hmem
                  rcases hmem with hhead | htail
                  · rw [hhead]
                    exact hkeylen
                  · exact hrec.2 kv' htail

theorem tarPaxParse_example :
    tarPaxRecordsFuel 2
      [54, 32, 97, 61, 98, 10, 54, 32, 99, 61, 100, 10] 0 12 =
      some ([([97], [98]), ([99], [100])], 12) := by decide

theorem tarPaxParse_reject_missing_newline :
    tarPaxRecordsFuel 2 [54, 32, 97, 61, 98, 0] 0 6 = none := by decide

theorem tarPaxRecordText_parse_single :
    tarPaxRecordsFuel 1 (tarPaxRecordText [97] [98] 6) 0 6 =
      some ([([97], [98])], 6) := by decide

/-- Eight-byte checksum field: at most six octal digits left-padded with `0`,
    followed by NUL and space (`tar.x:818-835`). -/
def tarChecksumField (sum : Nat) : List Nat :=
  tarPadLeft (tarAsciiDigits (tarOctalDigits sum)) 6 48 ++ [0, 32]

theorem tarOctalDigitsGo_length_le (fuel n : Nat) (acc : List Nat) (k : Nat)
    (hn : n < 8 ^ k) :
    (tarOctalDigitsGo fuel n acc).length ≤ acc.length + k := by
  induction fuel generalizing n acc k with
  | zero =>
      simp [tarOctalDigitsGo]
  | succ f ih =>
      rw [tarOctalDigitsGo_succ]
      by_cases hn0 : n = 0
      · rw [if_pos hn0]
        simp
      · rw [if_neg hn0]
        have hk1 : 1 ≤ k := by
          by_cases hk : 1 ≤ k
          · exact hk
          · have hk0 : k = 0 := by omega
            subst hk0
            simp at hn
            omega
        have hdiv : n / 8 < 8 ^ (k - 1) := by
          have hk : k = (k - 1) + 1 := by omega
          rw [hk, Nat.pow_succ] at hn
          rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 8)]
          exact hn
        have hrec := ih (n / 8) ((n % 8) :: acc) (k - 1) hdiv
        rw [List.length_cons] at hrec
        omega

theorem tarOctalDigits_length_le (n k : Nat) (hn : n < 8 ^ k) (hk : 1 ≤ k) :
    (tarOctalDigits n).length ≤ k := by
  unfold tarOctalDigits
  by_cases h0 : n = 0
  · simp [h0]; omega
  · rw [if_neg h0]
    have h := tarOctalDigitsGo_length_le n n [] k hn
    simpa using h

theorem tarChecksumField_length (sum : Nat)
    (h : (tarOctalDigits sum).length ≤ 6) :
    (tarChecksumField sum).length = 8 := by
  unfold tarChecksumField
  rw [List.length_append, tarPadLeft_length, tarAsciiDigits_length]
  have hmax : Nat.max 6 (tarOctalDigits sum).length = 6 := Nat.max_eq_left h
  rw [hmax]
  rfl

/-- Header name field (100 bytes) and USTAR prefix field (155 bytes) selected
    by format/split, matching `tar_build_header_block`'s name branches. -/
def tarHeaderNameField (format : Nat) (name : List Nat) : List Nat :=
  if format = 3 then tarPutStringModel 100 name
  else if tarUstarSplitModel name ≥ 0 then
    let k := (tarUstarSplitModel name).toNat
    tarPutStringModel 100 (sliceRange name (k + 1) name.length)
  else tarPutStringModel 100 name

def tarHeaderPrefixField (format : Nat) (name : List Nat) : List Nat :=
  if format = 3 then List.replicate 155 0
  else if tarUstarSplitModel name ≥ 0 then
    let k := (tarUstarSplitModel name).toNat
    tarPutStringModel 155 (sliceRange name 0 k)
  else List.replicate 155 0

theorem tarHeaderNameField_length (format : Nat) (name : List Nat) :
    (tarHeaderNameField format name).length = 100 := by
  unfold tarHeaderNameField
  by_cases h3 : format = 3
  · simp [h3, tarPutStringModel_length]
  · simp only [h3, if_false]
    split <;> simp [tarPutStringModel_length]

theorem tarHeaderPrefixField_length (format : Nat) (name : List Nat) :
    (tarHeaderPrefixField format name).length = 155 := by
  unfold tarHeaderPrefixField
  by_cases h3 : format = 3
  · simp [h3]
  · simp only [h3, if_false]
    split <;> simp [tarPutStringModel_length]

def tarHeaderTail (format atime ctime : Nat) : List Nat :=
  if format = 3 then
    tarPutOctalModel 12 atime ++ tarPutOctalModel 12 ctime ++ List.replicate 143 0
  else
    List.replicate 167 0

theorem tarHeaderTail_length (format atime ctime : Nat) :
    (tarHeaderTail format atime ctime).length = 167 := by
  unfold tarHeaderTail
  by_cases h3 : format = 3
  · simp [h3, tarPutOctalModel_length]
  · simp [h3]

/-- Raw 512-byte TAR header before checksum substitution, with eight spaces in
    the checksum field so `tarHeaderChecksum` counts them as spaces. -/
def tarHeaderRawBlock (format : Nat) (typeflag : Nat) (name link : List Nat)
    (mode uid gid size mtime atime ctime : Nat) (uname gname : List Nat)
    (devMajor devMinor : Nat) : List Nat :=
  tarHeaderNameField format name ++
  tarPutOctalModel 8 mode ++ tarPutOctalModel 8 uid ++ tarPutOctalModel 8 gid ++
  tarPutOctalModel 12 size ++ tarPutOctalModel 12 mtime ++
  List.replicate 8 32 ++ [tarPromoteTypeflag typeflag name] ++
  tarPutStringModel 100 link ++
  (if format = 3 then
    tarPutStringModel 6 [117, 115, 116, 97, 114, 32] ++
      tarPutStringModel 2 [32, 0]
   else
    tarPutStringModel 6 [117, 115, 116, 97, 114, 0] ++
      tarPutStringModel 2 [48, 48]) ++
  tarPutStringModel 32 uname ++ tarPutStringModel 32 gname ++
  tarPutOctalModel 8 devMajor ++ tarPutOctalModel 8 devMinor ++
  tarHeaderTail format atime ctime

theorem tarHeaderRawBlock_length (format : Nat) (typeflag : Nat)
    (name link : List Nat) (mode uid gid size mtime atime ctime : Nat)
    (uname gname : List Nat) (devMajor devMinor : Nat) :
    (tarHeaderRawBlock format typeflag name link mode uid gid size mtime
      atime ctime uname gname devMajor devMinor).length = 512 := by
  unfold tarHeaderRawBlock
  simp only [List.length_append, tarHeaderNameField_length,
    tarPutOctalModel_length, tarPutStringModel_length, tarHeaderTail_length,
    List.length_replicate, List.length_cons, List.length_nil]
  by_cases h3 : format = 3
  · simp [h3, tarPutStringModel_length]
  · simp [h3, tarPutStringModel_length]

/-- Full header block: checksum field replaced by six octal digits + `0x00 0x20`. -/
def tarHeaderBlockModel (format : Nat) (typeflag : Nat) (name link : List Nat)
    (mode uid gid size mtime atime ctime : Nat) (uname gname : List Nat)
    (devMajor devMinor : Nat) : List Nat :=
  let raw := tarHeaderRawBlock format typeflag name link mode uid gid size mtime
    atime ctime uname gname devMajor devMinor
  sliceRange raw 0 148 ++ tarChecksumField (tarHeaderChecksum raw) ++
    sliceRange raw 156 512

theorem tarHeaderBlockModel_length (format : Nat) (typeflag : Nat)
    (name link : List Nat) (mode uid gid size mtime atime ctime : Nat)
    (uname gname : List Nat) (devMajor devMinor : Nat) :
    (tarHeaderBlockModel format typeflag name link mode uid gid size mtime
      atime ctime uname gname devMajor devMinor).length = 512 := by
  unfold tarHeaderBlockModel
  let raw := tarHeaderRawBlock format typeflag name link mode uid gid size mtime
    atime ctime uname gname devMajor devMinor
  have hraw : raw.length = 512 := tarHeaderRawBlock_length format typeflag
    name link mode uid gid size mtime atime ctime uname gname devMajor devMinor
  have hsum : tarHeaderChecksum raw ≤ 130560 := tarHeaderChecksum_le_numeric raw
  have hpow : 130560 < 8 ^ 6 := by decide
  have hdig : (tarOctalDigits (tarHeaderChecksum raw)).length ≤ 6 :=
    tarOctalDigits_length_le (tarHeaderChecksum raw) 6 (by omega) (by decide)
  have hcs := tarChecksumField_length (tarHeaderChecksum raw) hdig
  simp only [List.length_append]
  rw [sliceRange_length_of_le raw 0 148 (by omega),
      sliceRange_length_of_le raw 156 512 (by omega), hcs]

theorem tarChecksumField_examples :
    tarChecksumField 0 = [48, 48, 48, 48, 48, 48, 0, 32] ∧
      tarChecksumField 321 = [48, 48, 48, 53, 48, 49, 0, 32] := by decide

/-- Writer copy-out of one entry: 512-byte header, payload and zero padding to
    the next 512-byte boundary. -/
def tarPadEntryData (data : List Nat) : List Nat :=
  data ++ List.replicate (tarRoundBlock data.length - data.length) 0

theorem tarPadEntryData_length (data : List Nat) :
    (tarPadEntryData data).length = tarRoundBlock data.length := by
  unfold tarPadEntryData
  rw [List.length_append, List.length_replicate]
  have hge := tarRoundBlock_ge data.length
  omega

theorem tarPadEntryData_mod (data : List Nat) :
    (tarPadEntryData data).length % 512 = 0 := by
  rw [tarPadEntryData_length]
  exact tarRoundBlock_mod data.length

def tarEntryBytes (headerBlock data : List Nat) : List Nat :=
  headerBlock ++ tarPadEntryData data

theorem tarEntryBytes_length (headerBlock data : List Nat)
    (hh : headerBlock.length = 512) :
    (tarEntryBytes headerBlock data).length = 512 + tarRoundBlock data.length := by
  unfold tarEntryBytes
  rw [List.length_append, hh, tarPadEntryData_length]

def tarCloseEntriesFuel : Nat → List (List Nat × List Nat) → List Nat
  | 0, _ => []
  | f + 1, [] => []
  | f + 1, e :: es => tarEntryBytes e.1 e.2 ++ tarCloseEntriesFuel f es

def tarWriterCloseModel (entries : List (List Nat × List Nat)) : List Nat :=
  tarCloseEntriesFuel entries.length entries ++ List.replicate 1024 0

theorem tarCloseEntriesFuel_mod (fuel : Nat) (entries : List (List Nat × List Nat))
    (hdr : ∀ e ∈ entries, e.1.length = 512) :
    (tarCloseEntriesFuel fuel entries).length % 512 = 0 := by
  induction fuel generalizing entries with
  | zero => simp [tarCloseEntriesFuel]
  | succ f ih =>
      cases entries with
      | nil => simp [tarCloseEntriesFuel]
      | cons e es =>
          have he : e.1.length = 512 := hdr e (by simp)
          have htail : ∀ x ∈ es, x.1.length = 512 := by
            intro x hx; exact hdr x (by simp [hx])
          have hlen := tarEntryBytes_length e.1 e.2 he
          have hmod : (tarEntryBytes e.1 e.2).length % 512 = 0 := by
            rw [hlen]
            have h512 : (512 + tarRoundBlock e.2.length) % 512 = 0 := by
              rw [Nat.add_mod, Nat.mod_self]
              have hr := tarRoundBlock_mod e.2.length
              simp [hr]
            exact h512
          have hrec := ih es htail
          unfold tarCloseEntriesFuel
          rw [List.length_append, Nat.add_mod, hmod, hrec]

theorem tarWriterCloseModel_length_mod (entries : List (List Nat × List Nat))
    (hdr : ∀ e ∈ entries, e.1.length = 512) :
    (tarWriterCloseModel entries).length % 512 = 0 := by
  unfold tarWriterCloseModel
  rw [List.length_append, Nat.add_mod, tarCloseEntriesFuel_mod entries.length entries hdr]
  simp

theorem tarWriterCloseModel_empty :
    tarWriterCloseModel [] = List.replicate 1024 0 := by
  simp [tarWriterCloseModel, tarCloseEntriesFuel]

theorem tarWriterCloseModel_ge_1024 (entries : List (List Nat × List Nat)) :
    1024 ≤ (tarWriterCloseModel entries).length := by
  unfold tarWriterCloseModel
  rw [List.length_append, List.length_replicate]
  omega

theorem tarWriterCloseModel_prefix (entries : List (List Nat × List Nat)) :
    ∃ tail, tarWriterCloseModel entries =
      tarCloseEntriesFuel entries.length entries ++ tail := by
  exact ⟨List.replicate 1024 0, rfl⟩

/-- Reader zero-block check (`tar_reader_next` zero scan, `tar.x:486-495`). -/
def tarBlockZeroCheck (data : List Nat) (pos : Nat) : Bool :=
  (List.range 512).all (fun i => decide (getByte data (pos + i) = 0))

theorem tarBlockZeroCheck_true (data : List Nat) (pos i : Nat)
    (h : tarBlockZeroCheck data pos = true) (hi : i < 512) :
    getByte data (pos + i) = 0 := by
  have hmem : i ∈ List.range 512 := by rw [List.mem_range]; exact hi
  have hall := (List.all_eq_true.mp h) i hmem
  exact of_decide_eq_true hall

theorem tarBlockZeroCheck_zero_block (pos : Nat) :
    tarBlockZeroCheck (List.replicate (pos + 512) 0) pos = true := by
  unfold tarBlockZeroCheck
  apply List.all_eq_true.mpr
  intro i hi
  have hi512 := List.mem_range.mp hi
  have hidx : pos + i < (List.replicate (pos + 512) (0 : Nat)).length := by
    simp [List.length_replicate]
    omega
  have hget : getByte (List.replicate (pos + 512) (0 : Nat)) (pos + i) = 0 := by
    unfold getByte
    rw [List.getD_eq_getElem?_getD]
    rw [List.getElem?_eq_getElem hidx]
    simp [List.getElem_replicate]
  simp [hget]

def tarReaderZeroStep (data : List Nat) (pos : Nat) : Nat × Bool :=
  if pos + 512 ≤ data.length ∧ tarBlockZeroCheck data pos then
    (data.length, true)
  else (pos, false)

theorem tarReaderZeroStep_zero (data : List Nat) (pos : Nat)
    (hlen : pos + 512 ≤ data.length)
    (hz : tarBlockZeroCheck data pos = true) :
    tarReaderZeroStep data pos = (data.length, true) := by
  unfold tarReaderZeroStep
  simp [hlen, hz]

theorem tarReaderZeroStep_nonzero (data : List Nat) (pos : Nat)
    (h : ¬ (pos + 512 ≤ data.length ∧ tarBlockZeroCheck data pos = true)) :
    tarReaderZeroStep data pos = (pos, false) := by
  unfold tarReaderZeroStep
  simp [h]

def tarReaderNextOffset (dataStart size : Nat) : Nat :=
  dataStart + tarRoundBlock size

theorem tarReaderNextOffset_ge (dataStart size : Nat) :
    dataStart ≤ tarReaderNextOffset dataStart size := by
  unfold tarReaderNextOffset
  have := tarRoundBlock_ge size
  omega

theorem tarReaderNextOffset_aligned_mod (dataStart size : Nat)
    (halign : dataStart % 512 = 0) :
    (tarReaderNextOffset dataStart size) % 512 = 0 := by
  unfold tarReaderNextOffset
  rw [Nat.add_mod, halign, Nat.zero_add]
  rw [Nat.mod_mod]
  exact tarRoundBlock_mod size


/-! ### ZIP local/central/EOCD framing, central-directory scan, closed reader and add_fs (`zip.x`) -/

theorem u16LEBytes_length (v : Nat) : (u16LEBytes v).length = 2 := by
  simp [u16LEBytes]

theorem readU32LEAt_u32LEBytes_prefix (v : Nat) (rest : List Nat)
    (hv : v < 4294967296) :
    readU32LEAt (u32LEBytes v ++ rest) 0 = v := by
  unfold readU32LEAt
  have hlen : (u32LEBytes v).length = 4 := u32LEBytes_length v
  have h0 : getByte (u32LEBytes v ++ rest) 0 = getByte (u32LEBytes v) 0 :=
    getByte_append_left _ rest 0 (by omega)
  have h1 : getByte (u32LEBytes v ++ rest) 1 = getByte (u32LEBytes v) 1 :=
    getByte_append_left _ rest 1 (by omega)
  have h2 : getByte (u32LEBytes v ++ rest) 2 = getByte (u32LEBytes v) 2 :=
    getByte_append_left _ rest 2 (by omega)
  have h3 : getByte (u32LEBytes v ++ rest) 3 = getByte (u32LEBytes v) 3 :=
    getByte_append_left _ rest 3 (by omega)
  rw [h0, h1, h2, h3]
  have hz := readU32LEAt_u32LEBytes_zero v
  unfold readU32LEAt at hz
  rw [hz, Nat.mod_eq_of_lt hv]

theorem readU16LE_append_left_eq (xs ys : List Nat) (off : Nat)
    (h : off + 2 ≤ xs.length) :
    readU16LE (xs ++ ys) off = readU16LE xs off := by
  unfold readU16LE
  have h0 : getByte (xs ++ ys) off = getByte xs off :=
    getByte_append_left xs ys off (by omega)
  have h1 : getByte (xs ++ ys) (off + 1) = getByte xs (off + 1) :=
    getByte_append_left xs ys (off + 1) (by omega)
  rw [h0, h1]

theorem readU32LEAt_append_right (xs ys : List Nat) (off : Nat) :
    readU32LEAt (xs ++ ys) (xs.length + off) = readU32LEAt ys off := by
  unfold readU32LEAt
  rw [getByte_append_right xs ys (xs.length + off) (by omega),
      getByte_append_right xs ys (xs.length + off + 1) (by omega),
      getByte_append_right xs ys (xs.length + off + 2) (by omega),
      getByte_append_right xs ys (xs.length + off + 3) (by omega)]
  have h0 : xs.length + off - xs.length = off := by omega
  have h1 : xs.length + off + 1 - xs.length = off + 1 := by omega
  have h2 : xs.length + off + 2 - xs.length = off + 2 := by omega
  have h3 : xs.length + off + 3 - xs.length = off + 3 := by omega
  rw [h0, h1, h2, h3]

/-- 30-byte local file header + name (`zip.x:362-373`). -/
def zipLocalHeaderModel (method modTime modDate crc compSize uncompSize : Nat)
    (name : List Nat) : List Nat :=
  u32LEBytes 0x04034b50 ++ u16LEBytes 20 ++ u16LEBytes 2048 ++
  u16LEBytes method ++ u16LEBytes modTime ++ u16LEBytes modDate ++
  u32LEBytes crc ++ u32LEBytes compSize ++ u32LEBytes uncompSize ++
  u16LEBytes name.length ++ u16LEBytes 0 ++ name

theorem zipLocalHeaderModel_length (method modTime modDate crc compSize
    uncompSize : Nat) (name : List Nat) :
    (zipLocalHeaderModel method modTime modDate crc compSize uncompSize name).length =
      30 + name.length := by
  unfold zipLocalHeaderModel
  simp only [List.length_append, u32LEBytes_length, u16LEBytes_length]

theorem zipLocalHeaderModel_signature (method modTime modDate crc compSize
    uncompSize : Nat) (name : List Nat) :
    readU32LEAt (zipLocalHeaderModel method modTime modDate crc compSize
      uncompSize name) 0 = 0x04034b50 := by
  unfold zipLocalHeaderModel
  rw [List.append_assoc]
  exact readU32LEAt_u32LEBytes_prefix 0x04034b50 _
    (by decide : 0x04034b50 < 4294967296)

/-- 46-byte central-directory file header + name + comment (`zip.x:383-401`). -/
def zipCentralHeaderModel (method modTime modDate crc compSize uncompSize
    localOffset : Nat) (name comment : List Nat) : List Nat :=
  u32LEBytes 0x02014b50 ++ u16LEBytes 20 ++ u16LEBytes 20 ++
  u16LEBytes 2048 ++ u16LEBytes method ++ u16LEBytes modTime ++
  u16LEBytes modDate ++ u32LEBytes crc ++ u32LEBytes compSize ++
  u32LEBytes uncompSize ++ u16LEBytes name.length ++ u16LEBytes 0 ++
  u16LEBytes comment.length ++ u16LEBytes 0 ++ u16LEBytes 0 ++
  u32LEBytes 0 ++ u32LEBytes localOffset ++ name ++ comment

theorem zipCentralHeaderModel_length (method modTime modDate crc compSize
    uncompSize localOffset : Nat) (name comment : List Nat) :
    (zipCentralHeaderModel method modTime modDate crc compSize uncompSize
      localOffset name comment).length = 46 + name.length + comment.length := by
  unfold zipCentralHeaderModel
  simp only [List.length_append, u32LEBytes_length, u16LEBytes_length]

theorem zipCentralHeaderModel_signature (method modTime modDate crc compSize
    uncompSize localOffset : Nat) (name comment : List Nat) :
    readU32LEAt (zipCentralHeaderModel method modTime modDate crc compSize
      uncompSize localOffset name comment) 0 = 0x02014b50 := by
  unfold zipCentralHeaderModel
  rw [List.append_assoc]
  exact readU32LEAt_u32LEBytes_prefix 0x02014b50 _
    (by decide : 0x02014b50 < 4294967296)

/-- 20-byte fixed EOCD body (signature + 16-byte fields), followed by the
    2-byte comment length and comment (`zip.x:406-414`). -/
def zipEocdFixed (entries cdOffset cdSize baseOffset : Nat) : List Nat :=
  u32LEBytes 0x06054b50 ++
    (u16LEBytes 0 ++ u16LEBytes 0 ++ u16LEBytes entries ++
      u16LEBytes entries ++ u32LEBytes cdSize ++
      u32LEBytes (baseOffset + cdOffset))

theorem zipEocdFixed_length (entries cdOffset cdSize baseOffset : Nat) :
    (zipEocdFixed entries cdOffset cdSize baseOffset).length = 20 := by
  unfold zipEocdFixed
  simp only [List.length_append, u32LEBytes_length, u16LEBytes_length]

def zipEocdBytesModel (entries cdOffset cdSize baseOffset : Nat)
    (comment : List Nat) : List Nat :=
  (zipEocdFixed entries cdOffset cdSize baseOffset ++
    u16LEBytes comment.length) ++ comment

theorem zipEocdBytesModel_length (entries cdOffset cdSize baseOffset : Nat)
    (comment : List Nat) :
    (zipEocdBytesModel entries cdOffset cdSize baseOffset comment).length =
      22 + comment.length := by
  unfold zipEocdBytesModel
  rw [List.length_append, List.length_append, zipEocdFixed_length,
    u16LEBytes_length]

theorem zipEocdBytesModel_signature (entries cdOffset cdSize baseOffset : Nat)
    (comment : List Nat) :
    readU32LEAt (zipEocdBytesModel entries cdOffset cdSize baseOffset comment) 0 =
      0x06054b50 := by
  unfold zipEocdBytesModel zipEocdFixed
  have heq : ((u32LEBytes 0x06054b50 ++
      (u16LEBytes 0 ++ u16LEBytes 0 ++ u16LEBytes entries ++
        u16LEBytes entries ++ u32LEBytes cdSize ++
        u32LEBytes (baseOffset + cdOffset))) ++
      u16LEBytes comment.length) ++ comment =
    u32LEBytes 0x06054b50 ++
      (((u16LEBytes 0 ++ u16LEBytes 0 ++ u16LEBytes entries ++
        u16LEBytes entries ++ u32LEBytes cdSize ++
        u32LEBytes (baseOffset + cdOffset)) ++
        u16LEBytes comment.length) ++ comment) := by
    simp only [List.append_assoc]
  rw [heq]
  exact readU32LEAt_u32LEBytes_prefix 0x06054b50 _
    (by decide : 0x06054b50 < 4294967296)

theorem zipEocdBytesModel_comment_field (entries cdOffset cdSize baseOffset : Nat)
    (comment : List Nat) (h : comment.length < 65536) :
    zipU16 (zipEocdBytesModel entries cdOffset cdSize baseOffset comment) 20 =
      comment.length := by
  unfold zipEocdBytesModel zipU16
  have hfix := zipEocdFixed_length entries cdOffset cdSize baseOffset
  have hinner : (zipEocdFixed entries cdOffset cdSize baseOffset ++
      u16LEBytes comment.length).length = 22 := by
    rw [List.length_append, hfix, u16LEBytes_length]
  rw [show (20 : Nat) = (zipEocdFixed entries cdOffset cdSize baseOffset).length by omega]
  have hleft := readU16LE_append_left_eq
    (zipEocdFixed entries cdOffset cdSize baseOffset ++ u16LEBytes comment.length)
    comment (zipEocdFixed entries cdOffset cdSize baseOffset).length
    (by rw [hinner, hfix]; omega)
  rw [hleft]
  rw [show zipEocdFixed entries cdOffset cdSize baseOffset ++
      u16LEBytes comment.length =
      zipAppendU16 (zipEocdFixed entries cdOffset cdSize baseOffset) comment.length from rfl]
  exact zipU16_append_roundtrip (zipEocdFixed entries cdOffset cdSize baseOffset)
    comment.length h

/-- EOCD scan returns immediately when the top candidate starts with the
    signature and its comment fits (`zip.x:127-131`). -/
theorem zipFindEocdFrom_head (data : List Nat) (start lowest fuel : Nat)
    (hlow : lowest ≤ start) (hfuel : 0 < fuel)
    (hsig : readU32LEAt data start = 0x06054b50)
    (hfit : start + 22 + readU16LE data (start + 20) ≤ data.length) :
    zipFindEocdFrom data start lowest fuel = Int.ofNat start := by
  cases fuel with
  | zero => omega
  | succ f =>
      unfold zipFindEocdFrom
      rw [if_pos hlow, if_pos hsig, if_pos hfit]

theorem zipParseFileAccepted_range (data : List Nat) (pos : Nat)
    (h : zipParseFileAccepted data pos = true) : pos + 46 ≤ data.length := by
  unfold zipParseFileAccepted at h
  dsimp only at h
  cases hA : decide (pos + 46 ≤ data.length) with
  | true => exact of_decide_eq_true hA
  | false =>
      rw [hA] at h
      simp at h

/-- Next central-directory offset after parsing an entry at `pos`
    (`zip.x:225-228`): `pos + 46 + name_len + extra_len + comment_len`. -/
def zipCdNextOffset (data : List Nat) (pos : Nat) : Nat :=
  pos + 46 + readU16LE data (pos + 28) + readU16LE data (pos + 30) +
    readU16LE data (pos + 32)

def zipCdEntryAdvance (data : List Nat) (pos : Nat) : Option Nat :=
  if zipParseFileAccepted data pos then
    let next := zipCdNextOffset data pos
    if next ≤ data.length then some next else none
  else none

theorem zipCdEntryAdvance_some_spec (data : List Nat) (pos next : Nat)
    (h : zipCdEntryAdvance data pos = some next) :
    zipParseFileAccepted data pos = true ∧
      next = zipCdNextOffset data pos ∧ pos < next ∧ next ≤ data.length := by
  unfold zipCdEntryAdvance at h
  by_cases hacc : zipParseFileAccepted data pos = true
  · rw [if_pos hacc] at h
    dsimp only at h
    by_cases hle : zipCdNextOffset data pos ≤ data.length
    · rw [if_pos hle] at h
      injection h with hn; subst next
      refine ⟨hacc, rfl, ?_, hle⟩
      unfold zipCdNextOffset
      omega
    · rw [if_neg hle] at h; simp at h
  · have hfalse : zipParseFileAccepted data pos = false := by
      cases hb : zipParseFileAccepted data pos with
      | false => rfl
      | true => exact absurd hb hacc
    rw [if_neg (by simp [hfalse])] at h
    simp at h

/-- Fuel-bounded central-directory scan returning entry offsets and end offset. -/
def zipCdScanFuel : Nat → List Nat → Nat → Nat →
    Option (List Nat × Nat)
  | 0, data, pos, count =>
      if count = 0 then some ([], pos) else none
  | f + 1, data, pos, count =>
      if count = 0 then some ([], pos)
      else
        match zipCdEntryAdvance data pos with
        | none => none
        | some pos' =>
            match zipCdScanFuel f data pos' (count - 1) with
            | none => none
            | some res => some (pos :: res.1, res.2)

theorem zipCdScanFuel_spec (fuel : Nat) (data : List Nat) (pos count : Nat)
    (offs : List Nat) (endPos : Nat)
    (hpos : pos ≤ data.length)
    (h : zipCdScanFuel fuel data pos count = some (offs, endPos)) :
    offs.length = count ∧ pos ≤ endPos ∧ endPos ≤ data.length ∧
      (∀ p ∈ offs, pos ≤ p ∧ zipParseFileAccepted data p = true) ∧
      (count > 0 → pos < endPos) := by
  induction fuel generalizing pos count offs endPos with
  | zero =>
      unfold zipCdScanFuel at h
      by_cases hc : count = 0
      · rw [if_pos hc] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hoffs, hend⟩
        subst offs; subst endPos
        refine ⟨by simp [hc], Nat.le_refl pos, hpos, by simp, ?_⟩
        omega
      · rw [if_neg hc] at h; simp at h
  | succ f ih =>
      unfold zipCdScanFuel at h
      by_cases hc : count = 0
      · rw [if_pos hc] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hoffs, hend⟩
        subst offs; subst endPos
        refine ⟨by simp [hc], Nat.le_refl pos, hpos, by simp, ?_⟩
        omega
      · rw [if_neg hc] at h
        cases hp : zipCdEntryAdvance data pos with
        | none => rw [hp] at h; simp at h
        | some pos' =>
            rw [hp] at h
            dsimp only at h
            have hstep := zipCdEntryAdvance_some_spec data pos pos' hp
            rcases hstep with ⟨hacc, _, hlt, hle⟩
            cases hr : zipCdScanFuel f data pos' (count - 1) with
            | none => rw [hr] at h; simp at h
            | some res =>
                rw [hr] at h
                dsimp only at h
                rcases res with ⟨rest, endPos'⟩
                simp only [Option.some.injEq, Prod.mk.injEq] at h
                rcases h with ⟨hoffs, hend⟩
                subst offs; subst endPos
                have hrec := ih pos' (count - 1) rest endPos' hle hr
                rcases hrec with ⟨hrlen, hrle, hrbound, hraccept, hrpos⟩
                have hcpos : count - 1 > 0 ↔ count > 1 := by omega
                refine ⟨by simp [hrlen]; omega, by omega, hrbound, ?_, ?_⟩
                · intro p hp
                  rw [List.mem_cons] at hp
                  rcases hp with hphead | hp
                  · rw [hphead]
                    exact ⟨Nat.le_refl pos, hacc⟩
                  · have := hraccept p hp
                    exact ⟨by omega, this.2⟩
                · intro hcgt
                  omega

/-- `zip_new_reader` header validation (`zip.x:201-216`): EOCD found,
    single-disk entry count, and central directory within EOCD and data. -/
def zipReaderHeaderModel (data : List Nat) :
    Option (Nat × Nat × Nat × Nat × Nat) :=
  match zipFindEocdModel data with
  | Int.ofNat eocd =>
      let entriesDisk := readU16LE data (eocd + 8)
      let entriesTotal := readU16LE data (eocd + 10)
      let cdSize := readU32LEAt data (eocd + 12)
      let cdOffset := readU32LEAt data (eocd + 16)
      let commentLen := readU16LE data (eocd + 20)
      if entriesDisk = entriesTotal ∧ cdOffset + cdSize ≤ eocd ∧
          cdOffset + cdSize ≤ data.length then
        some (eocd, entriesTotal, cdOffset, cdSize, commentLen)
      else none
  | Int.negSucc _ => none

theorem zipReaderHeaderModel_some_spec (data : List Nat) (eocd entries cdOffset
    cdSize commentLen : Nat)
    (h : zipReaderHeaderModel data = some (eocd, entries, cdOffset, cdSize, commentLen)) :
    readU32LEAt data eocd = 0x06054b50 ∧
      eocd + 22 + readU16LE data (eocd + 20) ≤ data.length ∧
      readU16LE data (eocd + 8) = readU16LE data (eocd + 10) ∧
      cdOffset + cdSize ≤ eocd ∧ cdOffset + cdSize ≤ data.length ∧
      commentLen = readU16LE data (eocd + 20) := by
  unfold zipReaderHeaderModel at h
  cases hf : zipFindEocdModel data with
  | ofNat e =>
      rw [hf] at h
      dsimp only at h
      by_cases hval : readU16LE data (e + 8) = readU16LE data (e + 10) ∧
          readU32LEAt data (e + 16) + readU32LEAt data (e + 12) ≤ e ∧
          readU32LEAt data (e + 16) + readU32LEAt data (e + 12) ≤ data.length
      · rw [if_pos hval] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨he, hdent, hcdoff, hcdsz, hcom⟩
        subst eocd; subst entries; subst cdOffset; subst cdSize; subst commentLen
        have hsnd := zipFindEocdModel_sound data e hf
        rcases hsnd with ⟨hsig, hfit⟩
        refine ⟨hsig, hfit, hval.1, hval.2.1, hval.2.2, rfl⟩
      · rw [if_neg hval] at h; simp at h
  | negSucc n =>
      rw [hf] at h; simp at h

/-- Wave-4 closed-reader marker and `zip_reader_close`/`is_closed`/`reader`
    behavior (`zip.x:710-732`). Metadata and parsed file blocks stay intact. -/
def zipReaderClosedMarker : List Nat :=
  [122, 105, 112, 58, 99, 108, 111, 115, 101, 100]

theorem zipReaderClosedMarker_length : zipReaderClosedMarker.length = 10 := by decide

structure ZipReaderModel where
  files : List (List Nat)
  comment : List Nat
  archive : List Nat
  deriving DecidableEq, Repr

def zipReaderCloseModel (r : ZipReaderModel) : ZipReaderModel :=
  { r with archive := zipReaderClosedMarker }

def zipReaderIsClosedModel (r : ZipReaderModel) : Bool :=
  decide (r.archive.length = zipReaderClosedMarker.length) &&
    decide (r.archive = zipReaderClosedMarker)

def zipReaderReaderModel (r : ZipReaderModel) : List Nat :=
  if zipReaderIsClosedModel r then [] else r.archive

theorem zipReader_isClosed_closed (r : ZipReaderModel) :
    zipReaderIsClosedModel (zipReaderCloseModel r) = true := by
  unfold zipReaderIsClosedModel zipReaderCloseModel
  simp [zipReaderClosedMarker_length]

theorem zipReader_isClosed_open (r : ZipReaderModel)
    (h : r.archive ≠ zipReaderClosedMarker) :
    zipReaderIsClosedModel r = false := by
  unfold zipReaderIsClosedModel
  have hdec : decide (r.archive = zipReaderClosedMarker) = false := by
    rw [decide_eq_false_iff_not]
    exact h
  simp [hdec]

theorem zipReader_close_fields (r : ZipReaderModel) :
    (zipReaderCloseModel r).files = r.files ∧
      (zipReaderCloseModel r).comment = r.comment ∧
      (zipReaderCloseModel r).archive = zipReaderClosedMarker := by
  simp [zipReaderCloseModel]

theorem zipReader_close_idempotent (r : ZipReaderModel) :
    zipReaderCloseModel (zipReaderCloseModel r) = zipReaderCloseModel r := by
  simp [zipReaderCloseModel]

theorem zipReader_reader_closed (r : ZipReaderModel) :
    zipReaderReaderModel (zipReaderCloseModel r) = [] := by
  unfold zipReaderReaderModel
  rw [zipReader_isClosed_closed]
  rfl

theorem zipReader_reader_open (r : ZipReaderModel)
    (h : r.archive ≠ zipReaderClosedMarker) :
    zipReaderReaderModel r = r.archive := by
  unfold zipReaderReaderModel
  rw [zipReader_isClosed_open r h]
  rfl

theorem zipReader_closed_metadata_usable (r : ZipReaderModel) :
    (zipReaderCloseModel r).files = r.files ∧
      (zipReaderReaderModel (zipReaderCloseModel r)).length = 0 := by
  exact ⟨(zipReader_close_fields r).1, by simp [zipReader_reader_closed]⟩

/-- Directory name normalization of `zip_add_fs_entry` (`zip.x:531-538`). -/
def zipDirNameModel (name : List Nat) : List Nat :=
  match tarLastChar name with
  | none => name ++ [47]
  | some c => if c = 47 then name else name ++ [47]

theorem zipDirNameModel_last_is_dir (name : List Nat) :
    tarLastChar (zipDirNameModel name) = some 47 := by
  unfold zipDirNameModel
  cases hlast : tarLastChar name with
  | none => exact tarLastChar_append name 47
  | some c =>
      by_cases hc : c = 47
      · simp [hlast, hc]
      · simp [hlast, hc, tarLastChar_append]

theorem zipDirNameModel_idempotent (name : List Nat) :
    zipDirNameModel (zipDirNameModel name) = zipDirNameModel name := by
  have hlast := zipDirNameModel_last_is_dir name
  generalize hz : zipDirNameModel name = z at hlast ⊢
  unfold zipDirNameModel
  rw [hlast]
  simp

theorem zipDirNameModel_nonempty (name : List Nat) :
    (zipDirNameModel name).length > 0 := by
  have hlast := zipDirNameModel_last_is_dir name
  cases h : zipDirNameModel name with
  | nil => rw [h] at hlast; simp [tarLastChar] at hlast
  | cons x xs => simp

/-- Writer local-section accumulation, tracking absolute local-header offsets. -/
structure ZipEntryModel where
  name : List Nat
  payload : List Nat
  method : Nat
  crc : Nat
  modTime : Nat
  modDate : Nat
  uncompSize : Nat
  comment : List Nat
  deriving DecidableEq, Repr

def zipSectionBytes (e : ZipEntryModel) : List Nat :=
  zipLocalHeaderModel e.method e.modTime e.modDate e.crc e.payload.length
    e.uncompSize e.name ++ e.payload

theorem zipSectionBytes_length (e : ZipEntryModel) :
    (zipSectionBytes e).length =
      30 + e.name.length + e.payload.length := by
  unfold zipSectionBytes
  rw [List.length_append, zipLocalHeaderModel_length]

def zipWriterLocal : List ZipEntryModel → Nat → List Nat × List Nat
  | [], _ => ([], [])
  | e :: es, cur =>
      let sec := zipSectionBytes e
      let rest := zipWriterLocal es (cur + sec.length)
      (sec ++ rest.1, cur :: rest.2)

theorem zipWriterLocal_nil (base : Nat) :
    zipWriterLocal [] base = ([], []) := rfl

theorem zipWriterLocal_cons (e : ZipEntryModel) (es : List ZipEntryModel)
    (base : Nat) :
    zipWriterLocal (e :: es) base =
      (zipSectionBytes e ++
          (zipWriterLocal es (base + (zipSectionBytes e).length)).1,
        base :: (zipWriterLocal es (base + (zipSectionBytes e).length)).2) := rfl

theorem zipWriterLocal_offsets_length (entries : List ZipEntryModel)
    (base : Nat) :
    (zipWriterLocal entries base).2.length = entries.length := by
  induction entries generalizing base with
  | nil => rfl
  | cons e es ih =>
      rw [zipWriterLocal_cons]
      simp only [List.length_cons]
      rw [ih (base + (zipSectionBytes e).length)]

theorem zipWriterLocal_first_offset (e : ZipEntryModel) (es : List ZipEntryModel)
    (base : Nat) :
    (zipWriterLocal (e :: es) base).2 =
      base :: (zipWriterLocal es (base + (zipSectionBytes e).length)).2 := by
  rw [zipWriterLocal_cons]

theorem zipWriterLocal_base_le_offsets (entries : List ZipEntryModel)
    (base : Nat) :
    ∀ o ∈ (zipWriterLocal entries base).2, base ≤ o := by
  induction entries generalizing base with
  | nil => intro o ho; simp [zipWriterLocal_nil] at ho
  | cons e es ih =>
      intro o ho
      rw [zipWriterLocal_first_offset] at ho
      rw [List.mem_cons] at ho
      rcases ho with rfl | ho
      · exact Nat.le_refl _
      · have hbase : base ≤ base + (zipSectionBytes e).length := by omega
        exact Nat.le_trans hbase (ih (base + (zipSectionBytes e).length) o ho)

/-- Central-directory emission of entries paired with local-header offsets. -/
def zipCentralBytes : List ZipEntryModel → List Nat → List Nat
  | [], _ => []
  | e :: es, off :: offs =>
      zipCentralHeaderModel e.method e.modTime e.modDate e.crc e.payload.length
        e.uncompSize off e.name e.comment ++ zipCentralBytes es offs
  | _ :: _, [] => []

theorem zipCentralBytes_cons (e : ZipEntryModel) (es : List ZipEntryModel)
    (off : Nat) (offs : List Nat) :
    zipCentralBytes (e :: es) (off :: offs) =
      zipCentralHeaderModel e.method e.modTime e.modDate e.crc e.payload.length
        e.uncompSize off e.name e.comment ++ zipCentralBytes es offs := rfl

/-- Complete `zip_writer_close` archive assembly (`zip.x:332-417`): local
    sections at absolute offsets `base + ...`, central directory, and EOCD with
    central-directory offset `base + localBytes.length`. -/
def zipWriterCloseBytesModel (base : Nat) (entries : List ZipEntryModel)
    (comment : List Nat) : List Nat :=
  let locals := zipWriterLocal entries base
  let central := zipCentralBytes entries locals.2
  locals.1 ++ central ++
    zipEocdBytesModel entries.length locals.1.length central.length base comment

theorem zipWriterCloseBytesModel_length (base : Nat)
    (entries : List ZipEntryModel) (comment : List Nat) :
    (zipWriterCloseBytesModel base entries comment).length =
      (zipWriterLocal entries base).1.length +
        (zipCentralBytes entries (zipWriterLocal entries base).2).length +
        22 + comment.length := by
  unfold zipWriterCloseBytesModel
  dsimp only
  rw [List.length_append, List.length_append, zipEocdBytesModel_length]
  omega

theorem zipWriterCloseBytesModel_eq_parts (base : Nat)
    (entries : List ZipEntryModel) (comment : List Nat) :
    zipWriterCloseBytesModel base entries comment =
      (zipWriterLocal entries base).1 ++
        (zipCentralBytes entries (zipWriterLocal entries base).2 ++
          zipEocdBytesModel entries.length (zipWriterLocal entries base).1.length
            (zipCentralBytes entries (zipWriterLocal entries base).2).length
            base comment) := by
  unfold zipWriterCloseBytesModel
  simp only [List.append_assoc]

theorem zipWriterCloseBytesModel_eocd_signature (base : Nat)
    (entries : List ZipEntryModel) (comment : List Nat) :
    let locals := zipWriterLocal entries base
    let central := zipCentralBytes entries locals.2
    readU32LEAt (zipWriterCloseBytesModel base entries comment)
      (locals.1.length + central.length) = 0x06054b50 := by
  intro locals central
  rw [zipWriterCloseBytesModel_eq_parts]
  let eocd := zipEocdBytesModel entries.length locals.1.length central.length
    base comment
  change readU32LEAt (locals.1 ++ (central ++ eocd))
    (locals.1.length + central.length) = 0x06054b50
  rw [readU32LEAt_append_right locals.1 (central ++ eocd) central.length]
  change readU32LEAt (central ++ eocd) (central.length + 0) = 0x06054b50
  rw [readU32LEAt_append_right central eocd 0]
  exact zipEocdBytesModel_signature entries.length locals.1.length central.length
    base comment


/-! ## GZIP streaming member validation and trailer framing (`gzip.x`, `compression.x`) -/

/-- Generalization of `gzipHeaderCrcFieldEnd` for a member starting at `start`. -/
def gzipHeaderCrcFieldEndFrom (crc32 : List Nat → Nat) (data : List Nat)
    (start flags pos trailerStart : Nat) : Option Nat :=
  if (flags &&& 2) ≠ 0 then
    if pos + 2 > trailerStart then none
    else
      let expected := readU16LE data pos
      let actual := (crc32 (sliceRange data start pos)) &&& 65535
      if actual = expected then some (pos + 2) else none
  else some pos

theorem gzipHeaderCrcFieldEndFrom_bounds (crc32 : List Nat → Nat)
    (data : List Nat) (start flags pos trailerStart : Nat)
    (hpos : pos ≤ trailerStart) (p : Nat)
    (h : gzipHeaderCrcFieldEndFrom crc32 data start flags pos trailerStart = some p) :
    pos ≤ p ∧ p ≤ trailerStart := by
  unfold gzipHeaderCrcFieldEndFrom at h
  by_cases hf : (flags &&& 2) ≠ 0
  · rw [if_pos hf] at h
    by_cases htr : pos + 2 > trailerStart
    · simp [htr] at h
    · rw [if_neg htr] at h
      dsimp only at h
      by_cases heq : ((crc32 (sliceRange data start pos)) &&& 65535) =
          readU16LE data pos
      · rw [if_pos heq] at h
        injection h with hp
        omega
      · rw [if_neg heq] at h
        simp at h
  · rw [if_neg hf] at h
    injection h with hp
    omega

/-- Byte offset just past the member header beginning at `start`, matching
    `compression_gzip_header_end` (`compression.x:889-945`). -/
def gzipHeaderEndAt (crc32 : List Nat → Nat) (data : List Nat)
    (start total : Nat) : Option Nat :=
  if total - start < 18 then none
  else if getByte data start ≠ 31 ∨ getByte data (start + 1) ≠ 139 then none
  else if getByte data (start + 2) ≠ 8 then none
  else
    let flags := getByte data (start + 3)
    if (flags &&& 224) ≠ 0 then none
    else
      let trailerStart := total - 8
      match gzipExtraFieldEnd data flags (start + 10) trailerStart with
      | none => none
      | some p1 =>
        match gzipStringFieldEnd data flags 8 p1 trailerStart with
        | none => none
        | some p2 =>
          match gzipStringFieldEnd data flags 16 p2 trailerStart with
          | none => none
          | some p3 =>
            match gzipHeaderCrcFieldEndFrom crc32 data start flags p3 trailerStart with
            | none => none
            | some p4 => if p4 > trailerStart then none else some p4

theorem gzipHeaderEndAt_some_bounds (crc32 : List Nat → Nat)
    (data : List Nat) (start total p : Nat)
    (h : gzipHeaderEndAt crc32 data start total = some p) :
    start + 10 ≤ p ∧ p ≤ total - 8 := by
  unfold gzipHeaderEndAt at h
  by_cases hlen : total - start < 18
  · rw [if_pos hlen] at h; simp at h
  · rw [if_neg hlen] at h
    by_cases hm : getByte data start ≠ 31 ∨ getByte data (start + 1) ≠ 139
    · rw [if_pos hm] at h; simp at h
    · rw [if_neg hm] at h
      by_cases h2 : getByte data (start + 2) ≠ 8
      · rw [if_pos h2] at h; simp at h
      · rw [if_neg h2] at h
        by_cases hfl : (getByte data (start + 3) &&& 224) ≠ 0
        · rw [if_pos hfl] at h; simp at h
        · rw [if_neg hfl] at h
          have hts : start + 10 ≤ total - 8 := by omega
          cases h1 : gzipExtraFieldEnd data (getByte data (start + 3))
              (start + 10) (total - 8) with
          | none => simp [h1] at h
          | some p1 =>
              simp only [h1] at h
              have hb1 := gzipExtraFieldEnd_bounds data (getByte data (start + 3))
                (start + 10) (total - 8) hts p1 h1
              cases h2' : gzipStringFieldEnd data (getByte data (start + 3)) 8 p1
                  (total - 8) with
              | none => simp [h2'] at h
              | some p2 =>
                  simp only [h2'] at h
                  have hb2 := gzipStringFieldEnd_bounds data (getByte data (start + 3))
                    8 p1 (total - 8) hb1.2 p2 h2'
                  cases h3 : gzipStringFieldEnd data (getByte data (start + 3)) 16 p2
                      (total - 8) with
                  | none => simp [h3] at h
                  | some p3 =>
                      simp only [h3] at h
                      have hb3 := gzipStringFieldEnd_bounds data (getByte data (start + 3))
                        16 p2 (total - 8) hb2.2 p3 h3
                      cases h4 : gzipHeaderCrcFieldEndFrom crc32 data start
                          (getByte data (start + 3)) p3 (total - 8) with
                      | none => simp [h4] at h
                      | some p4 =>
                          simp only [h4] at h
                          have hb4 := gzipHeaderCrcFieldEndFrom_bounds crc32 data start
                            (getByte data (start + 3)) p3 (total - 8) hb3.2 p4 h4
                          by_cases hgt : p4 > total - 8
                          · rw [if_pos hgt] at h; simp at h
                          · rw [if_neg hgt] at h
                            injection h with hp
                            omega

/-- A member trailer is accepted when 8 bytes remain and the little-endian CRC32
    and ISIZE fields both equal the decoded member's CRC and size. -/
def gzipTrailerOK (crc32 : List Nat → Nat) (data memberOut : List Nat)
    (memberEnd : Nat) : Bool :=
  decide (memberEnd + 8 ≤ data.length) &&
    (crc32 memberOut == readU32LEAt data memberEnd) &&
    ((memberOut.length &&& 0xffffffff) == readU32LEAt data (memberEnd + 4))

theorem gzipTrailerOK_iff (crc32 : List Nat → Nat) (data memberOut : List Nat)
    (memberEnd : Nat) :
    gzipTrailerOK crc32 data memberOut memberEnd = true ↔
      memberEnd + 8 ≤ data.length ∧
      crc32 memberOut = readU32LEAt data memberEnd ∧
      (memberOut.length &&& 0xffffffff) = readU32LEAt data (memberEnd + 4) := by
  unfold gzipTrailerOK
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq]
  constructor
  · intro h
    exact ⟨h.1.1, h.1.2, h.2⟩
  · intro h
    exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩

theorem gzipTrailerOK_reject_crc (crc32 : List Nat → Nat) (data memberOut : List Nat)
    (memberEnd : Nat)
    (hne : crc32 memberOut ≠ readU32LEAt data memberEnd) :
    gzipTrailerOK crc32 data memberOut memberEnd = false := by
  have hiff := gzipTrailerOK_iff crc32 data memberOut memberEnd
  cases hb : gzipTrailerOK crc32 data memberOut memberEnd with
  | false => rfl
  | true => exact absurd (hiff.mp hb).2.1 hne

theorem gzipTrailerOK_reject_size (crc32 : List Nat → Nat) (data memberOut : List Nat)
    (memberEnd : Nat)
    (hne : (memberOut.length &&& 0xffffffff) ≠ readU32LEAt data (memberEnd + 4)) :
    gzipTrailerOK crc32 data memberOut memberEnd = false := by
  have hiff := gzipTrailerOK_iff crc32 data memberOut memberEnd
  cases hb : gzipTrailerOK crc32 data memberOut memberEnd with
  | false => rfl
  | true => exact absurd (hiff.mp hb).2.2 hne

theorem gzipTrailerOK_reject_truncated (crc32 : List Nat → Nat) (data memberOut : List Nat)
    (memberEnd : Nat) (hshort : data.length < memberEnd + 8) :
    gzipTrailerOK crc32 data memberOut memberEnd = false := by
  have hiff := gzipTrailerOK_iff crc32 data memberOut memberEnd
  cases hb : gzipTrailerOK crc32 data memberOut memberEnd with
  | false => rfl
  | true => exact absurd (hiff.mp hb).1 (by omega)

/-- One validated gzip member step.  The `inflate` callback is the already
    formalized raw DEFLATE decoder, returning `(decoded, consumed)`. -/
def gzipStreamStep (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (max_output : Nat) (data : List Nat) (offset : Nat) (out : List Nat) :
    Option (List Nat × Nat × Bool) :=
  match gzipHeaderEndAt crc32 data offset data.length with
  | none => none
  | some pos =>
      if max_output < out.length then none
      else
        let remaining := max_output - out.length
        match inflate (sliceRange data pos data.length) remaining with
        | none => none
        | some decoded =>
            let memberEnd := pos + decoded.2
            if gzipTrailerOK crc32 data decoded.1 memberEnd then
              some (out ++ decoded.1, memberEnd + 8,
                decide (data.length ≤ memberEnd + 8))
            else none

theorem gzipStreamStep_some_spec (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (max_output : Nat) (data : List Nat) (offset : Nat) (out : List Nat)
    (res : List Nat × Nat × Bool)
    (h : gzipStreamStep crc32 inflate max_output data offset out = some res) :
    ∃ (pos : Nat) (decoded : List Nat × Nat),
      gzipHeaderEndAt crc32 data offset data.length = some pos ∧
      inflate (sliceRange data pos data.length) (max_output - out.length) =
        some decoded ∧
      gzipTrailerOK crc32 data decoded.1 (pos + decoded.2) = true ∧
      res = (out ++ decoded.1, pos + decoded.2 + 8,
        decide (data.length ≤ pos + decoded.2 + 8)) := by
  unfold gzipStreamStep at h
  cases hh : gzipHeaderEndAt crc32 data offset data.length with
  | none => rw [hh] at h; simp at h
  | some pos =>
      rw [hh] at h
      dsimp only at h
      by_cases hlim : max_output < out.length
      · rw [if_pos hlim] at h; simp at h
      · rw [if_neg hlim] at h
        cases hi : inflate (sliceRange data pos data.length)
            (max_output - out.length) with
        | none => rw [hi] at h; simp at h
        | some decoded =>
            rw [hi] at h
            dsimp only at h
            cases ht : gzipTrailerOK crc32 data decoded.1 (pos + decoded.2) with
            | false => rw [ht] at h; simp at h
            | true =>
                rw [ht] at h
                simp only [if_true, Option.some.injEq] at h
                exact ⟨pos, decoded, rfl, hi, ht, h.symm⟩

theorem gzipStreamStep_some_length (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (max_output : Nat) (data : List Nat) (offset : Nat) (out : List Nat)
    (res : List Nat × Nat × Bool)
    (hinflate : ∀ raw cap o u, inflate raw cap = some (o, u) → o.length ≤ cap)
    (hout : out.length ≤ max_output)
    (h : gzipStreamStep crc32 inflate max_output data offset out = some res) :
    res.1.length ≤ max_output := by
  have hspec := gzipStreamStep_some_spec crc32 inflate max_output data offset out res h
  rcases hspec with ⟨pos, decoded, hh, hi, ht, hres⟩
  have hlen := hinflate _ _ _ _ hi
  rw [hres]
  dsimp only
  simp only [List.length_append]
  omega

theorem gzipStreamStep_some_offset_advances (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (max_output : Nat) (data : List Nat) (offset : Nat) (out : List Nat)
    (res : List Nat × Nat × Bool)
    (h : gzipStreamStep crc32 inflate max_output data offset out = some res) :
    offset + 18 ≤ res.2.1 := by
  have hspec := gzipStreamStep_some_spec crc32 inflate max_output data offset out res h
  rcases hspec with ⟨pos, decoded, hh, hi, ht, hres⟩
  have hb := gzipHeaderEndAt_some_bounds crc32 data offset data.length pos hh
  rw [hres]
  dsimp only
  omega

theorem gzipStreamStep_over_limit (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (max_output : Nat) (data : List Nat) (offset : Nat) (out : List Nat)
    (pos : Nat) (hh : gzipHeaderEndAt crc32 data offset data.length = some pos)
    (hlim : max_output < out.length) :
    gzipStreamStep crc32 inflate max_output data offset out = none := by
  unfold gzipStreamStep
  rw [hh]
  dsimp only
  rw [if_pos hlim]

theorem gzipStreamStep_reject_trailer (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (max_output : Nat) (data : List Nat) (offset : Nat) (out : List Nat)
    (pos : Nat) (memberOut : List Nat) (used : Nat)
    (hh : gzipHeaderEndAt crc32 data offset data.length = some pos)
    (hlim : ¬ max_output < out.length)
    (hi : inflate (sliceRange data pos data.length) (max_output - out.length) =
      some (memberOut, used))
    (ht : gzipTrailerOK crc32 data memberOut (pos + used) = false) :
    gzipStreamStep crc32 inflate max_output data offset out = none := by
  unfold gzipStreamStep
  rw [hh]
  dsimp only
  rw [if_neg hlim]
  rw [hi]
  dsimp only
  rw [ht]
  simp

/-- Fuel-bounded multistream member loop matching
    `compression_gzip_decompress_mode` (`compression.x:947-1000`).  Each
    iteration accepts at most one validated member; when `multistream` is true
    and the next offset has not reached EOF the loop continues with one less
    fuel unit. -/
def gzipStreamLoop (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (multistream : Bool) (max_output : Nat) (data : List Nat) :
    Nat → Nat → List Nat → Option (List Nat)
  | 0, _, _ => none
  | fuel + 1, offset, out =>
      match gzipStreamStep crc32 inflate max_output data offset out with
      | none => none
      | some res =>
          let out' := res.1
          let next := res.2.1
          let atEnd := res.2.2
          if multistream && !atEnd then
            gzipStreamLoop crc32 inflate multistream max_output data fuel next out'
          else
            some out'

theorem gzipStreamLoop_single (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (max_output : Nat) (data : List Nat) (fuel offset : Nat) (out : List Nat)
    (res : List Nat × Nat × Bool)
    (h : gzipStreamStep crc32 inflate max_output data offset out = some res) :
    gzipStreamLoop crc32 inflate false max_output data (fuel + 1) offset out =
      some res.1 := by
  simp [gzipStreamLoop, h]

theorem gzipStreamLoop_some_length_le (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (multistream : Bool) (max_output : Nat) (data : List Nat)
    (hinflate : ∀ raw cap o u, inflate raw cap = some (o, u) → o.length ≤ cap) :
    ∀ (fuel offset : Nat) (out res : List Nat),
      out.length ≤ max_output →
      gzipStreamLoop crc32 inflate multistream max_output data fuel offset out =
        some res →
      res.length ≤ max_output := by
  intro fuel
  induction fuel with
  | zero =>
      intro offset out res hout h
      simp [gzipStreamLoop] at h
  | succ f ih =>
      intro offset out res hout h
      simp only [gzipStreamLoop] at h
      cases hs : gzipStreamStep crc32 inflate max_output data offset out with
      | none => simp [hs] at h
      | some step =>
          rw [hs] at h
          dsimp only at h
          have hstep := gzipStreamStep_some_length crc32 inflate max_output
            data offset out step hinflate hout hs
          have hspec := gzipStreamStep_some_spec crc32 inflate max_output
            data offset out step hs
          rcases hspec with ⟨pos, dec, hh, hi, ht, hstepEq⟩
          have hfirst : step.1 = out ++ dec.1 := by
            rw [hstepEq]
          have hstep' : (out ++ dec.1).length ≤ max_output := by
            rw [← hfirst]
            exact hstep
          rw [hstepEq] at h
          dsimp only at h
          split at h
          · exact ih (pos + dec.2 + 8) (out ++ dec.1) res hstep' h
          · simp only [Option.some.injEq] at h
            rw [← h]
            exact hstep' 

theorem gzipStreamLoop_some_prefix (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (multistream : Bool) (max_output : Nat) (data : List Nat) :
    ∀ (fuel offset : Nat) (out res : List Nat),
      gzipStreamLoop crc32 inflate multistream max_output data fuel offset out =
        some res →
      ∃ suffix : List Nat, res = out ++ suffix := by
  intro fuel
  induction fuel with
  | zero =>
      intro offset out res h
      simp [gzipStreamLoop] at h
  | succ f ih =>
      intro offset out res h
      simp only [gzipStreamLoop] at h
      cases hs : gzipStreamStep crc32 inflate max_output data offset out with
      | none => simp [hs] at h
      | some step =>
          rw [hs] at h
          dsimp only at h
          have hspec := gzipStreamStep_some_spec crc32 inflate max_output
            data offset out step hs
          rcases hspec with ⟨pos, dec, hh, hi, ht, hstepEq⟩
          rw [hstepEq] at h
          dsimp only at h
          split at h
          · have hrec := ih (pos + dec.2 + 8) (out ++ dec.1) res h
            rcases hrec with ⟨suf, hsuf⟩
            refine ⟨dec.1 ++ suf, ?_⟩
            rw [hsuf, List.append_assoc]
          · simp only [Option.some.injEq] at h
            exact ⟨dec.1, h.symm⟩

theorem gzipStreamLoop_some_has_accepted_step (crc32 : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat × Nat))
    (multistream : Bool) (max_output : Nat) (data : List Nat) :
    ∀ (fuel offset : Nat) (out res : List Nat),
      gzipStreamLoop crc32 inflate multistream max_output data fuel offset out =
        some res →
      ∃ (offset0 : Nat) (out0 : List Nat) (pos : Nat) (decoded : List Nat × Nat),
        gzipHeaderEndAt crc32 data offset0 data.length = some pos ∧
        inflate (sliceRange data pos data.length) (max_output - out0.length) =
          some decoded ∧
        gzipTrailerOK crc32 data decoded.1 (pos + decoded.2) = true := by
  intro fuel
  induction fuel with
  | zero =>
      intro offset out res h
      simp [gzipStreamLoop] at h
  | succ f ih =>
      intro offset out res h
      simp only [gzipStreamLoop] at h
      cases hs : gzipStreamStep crc32 inflate max_output data offset out with
      | none => simp [hs] at h
      | some step =>
          rw [hs] at h
          dsimp only at h
          have hspec := gzipStreamStep_some_spec crc32 inflate max_output
            data offset out step hs
          rcases hspec with ⟨pos, dec, hh, hi, ht, hstepEq⟩
          rw [hstepEq] at h
          dsimp only at h
          split at h
          · exact ih (pos + dec.2 + 8) (out ++ dec.1) res h
          · exact ⟨offset, out, pos, dec, hh, hi, ht⟩

/-- Trailer emitted by `gzip_writer_close`: CRC32 then ISIZE, both little-endian
    (`gzip.x:311-312`). -/
def gzipWriterTrailer (crc32 : List Nat → Nat) (buf : List Nat) : List Nat :=
  u32LEBytes (crc32 buf) ++ u32LEBytes (buf.length &&& 0xffffffff)

theorem gzipWriterTrailer_length (crc32 : List Nat → Nat) (buf : List Nat) :
    (gzipWriterTrailer crc32 buf).length = 8 := by
  unfold gzipWriterTrailer
  rw [List.length_append, u32LEBytes_length, u32LEBytes_length]

theorem gzipWriterTrailer_crc (crc32 : List Nat → Nat) (buf : List Nat)
    (hlt : crc32 buf < 4294967296) :
    readU32LEAt (gzipWriterTrailer crc32 buf) 0 = crc32 buf := by
  unfold gzipWriterTrailer
  exact readU32LEAt_u32LEBytes_prefix (crc32 buf)
    (u32LEBytes (buf.length &&& 0xffffffff)) hlt

theorem gzipWriterTrailer_isize (crc32 : List Nat → Nat) (buf : List Nat) :
    readU32LEAt (gzipWriterTrailer crc32 buf) 4 = buf.length &&& 0xffffffff := by
  unfold gzipWriterTrailer
  have hlen : (u32LEBytes (crc32 buf)).length = 4 := u32LEBytes_length _
  have hlt : (buf.length &&& 0xffffffff) < 4294967296 := by
    have hm : (0xffffffff : Nat) = 2 ^ 32 - 1 := by decide
    rw [hm, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (by decide)
  rw [show (4 : Nat) = (u32LEBytes (crc32 buf)).length + 0 by
    rw [hlen]]
  rw [readU32LEAt_append_right]
  rw [readU32LEAt_u32LEBytes_zero, Nat.mod_eq_of_lt hlt]

/-! ## zlib Adler-32 checksum and stream framing (`compression.x:784-849`) -/

def adlerStep (st : Nat × Nat) (b : Nat) : Nat × Nat :=
  let a := (st.1 + (b &&& 255)) % 65521
  let bsum := (st.2 + a) % 65521
  (a, bsum)

def adlerState (bs : List Nat) : Nat × Nat :=
  bs.foldl adlerStep (1, 0)

def adler32 (bs : List Nat) : Nat :=
  let st := adlerState bs
  (st.2 <<< 16) + st.1

theorem adlerFold_bounds (bs : List Nat) (st : Nat × Nat)
    (h1 : st.1 < 65521) (h2 : st.2 < 65521) :
    (bs.foldl adlerStep st).1 < 65521 ∧
      (bs.foldl adlerStep st).2 < 65521 := by
  induction bs generalizing st with
  | nil => exact ⟨h1, h2⟩
  | cons x xs ih =>
      rw [List.foldl_cons]
      unfold adlerStep
      exact ih _ (Nat.mod_lt _ (by decide)) (Nat.mod_lt _ (by decide))

theorem adlerState_bounds (bs : List Nat) :
    (adlerState bs).1 < 65521 ∧ (adlerState bs).2 < 65521 :=
  adlerFold_bounds bs (1, 0) (by decide) (by decide)

theorem adlerState_append (xs ys : List Nat) :
    adlerState (xs ++ ys) = ys.foldl adlerStep (adlerState xs) := by
  simp [adlerState, List.foldl_append]

theorem adler32_lt_2_32 (bs : List Nat) : adler32 bs < 4294967296 := by
  have hb := adlerState_bounds bs
  have hshift : ((adlerState bs).2 <<< 16) = (adlerState bs).2 * 65536 := by
    rw [Nat.shiftLeft_eq]
  unfold adler32
  dsimp only
  rw [hshift]
  omega

theorem adler32_nil : adler32 [] = 1 := by
  simp [adler32, adlerState]

theorem adler32_byte (x : Nat) :
    adler32 [x] = (((1 + (x &&& 255)) % 65521) <<< 16) +
      ((1 + (x &&& 255)) % 65521) := by
  unfold adler32 adlerState
  simp only [List.foldl_cons, List.foldl_nil]
  unfold adlerStep
  simp

/-- Little-endian/big-endian zlib stream emitted by
    `compression_zlib_compress`: CMF, FLG, raw DEFLATE, Adler-32 big-endian. -/
def zlibStreamModel (level : Nat) (raw data : List Nat) : List Nat :=
  ([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 data)

theorem zlibStreamModel_length (level : Nat) (raw data : List Nat) :
    (zlibStreamModel level raw data).length = raw.length + 6 := by
  unfold zlibStreamModel
  rw [List.length_append, List.length_append, u32BEBytes_length]
  simp only [List.length_cons, List.length_nil]
  omega

theorem zlibFlg_lt_256_of_le_nine (level : Nat) (h : level ≤ 9) :
    zlibFlg level < 256 := by
  have hmem : level ∈ List.range 10 := by
    rw [List.mem_range]; omega
  have hall : (List.range 10).all (fun l => decide (zlibFlg l < 256)) = true := by
    decide
  exact of_decide_eq_true ((List.all_eq_true.mp hall) level hmem)

theorem getByte_zlib_cmf (flg : Nat) (rest : List Nat) :
    getByte ([120, flg] ++ rest) 0 = 120 := by
  simp [getByte]

theorem getByte_zlib_flg (flg : Nat) (rest : List Nat) (hflg : flg < 256) :
    getByte ([120, flg] ++ rest) 1 = flg := by
  have h : flg &&& 255 = flg := by
    rw [and255_eq_mod, Nat.mod_eq_of_lt hflg]
  simp [getByte, h]

theorem zlibBodySlice (flg : Nat) (raw : List Nat) (v : Nat) :
    sliceRange (([120, flg] ++ raw) ++ u32BEBytes v) 2
      ((([120, flg] ++ raw) ++ u32BEBytes v).length - 4) = raw := by
  have he : ((([120, flg] ++ raw) ++ u32BEBytes v).length - 4) =
      ([120, flg] ++ raw).length := by
    rw [List.length_append, u32BEBytes_length]
    omega
  rw [he]
  rw [sliceRange_append_left ([120, flg] ++ raw) (u32BEBytes v) 2
    (([120, flg] ++ raw).length) (Nat.le_refl _)]
  unfold sliceRange
  have hlen : ([120, flg] ++ raw).length = raw.length + 2 := by
    rw [List.length_append]
    simp only [List.length_cons, List.length_nil]
    omega
  rw [hlen]
  rw [show raw.length + 2 - 2 = raw.length by omega]
  have hdrop : ([120, flg] ++ raw).drop 2 = raw := by
    simp
  rw [hdrop]
  rw [List.take_of_length_le (Nat.le_refl raw.length)]

/-- zlib decompression validator mirroring `compression_zlib_decompress`
    (`compression.x:816-849`): length ≥ 6, header check, raw inflate slice,
    and Adler-32 trailer equality. -/
def zlibDecompressModel (adler : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat))
    (data : List Nat) (max_output : Nat) : Option (List Nat) :=
  if data.length < 6 then none
  else if zlibHeaderOK (getByte data 0) (getByte data 1) = false then none
  else
    let raw := sliceRange data 2 (data.length - 4)
    match inflate raw max_output with
    | none => none
    | some out =>
        if adler out = readU32BEAt data (data.length - 4) then some out else none

theorem zlibDecompressModel_some_spec (adler : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat))
    (data : List Nat) (max_output : Nat) (out : List Nat)
    (h : zlibDecompressModel adler inflate data max_output = some out) :
    6 ≤ data.length ∧
      zlibHeaderOK (getByte data 0) (getByte data 1) = true ∧
      ∃ decoded : List Nat,
        inflate (sliceRange data 2 (data.length - 4)) max_output = some decoded ∧
        adler decoded = readU32BEAt data (data.length - 4) ∧ decoded = out := by
  unfold zlibDecompressModel at h
  by_cases hshort : data.length < 6
  · rw [if_pos hshort] at h; simp at h
  · have hge : 6 ≤ data.length := by omega
    rw [if_neg hshort] at h
    dsimp only at h
    by_cases hbad : zlibHeaderOK (getByte data 0) (getByte data 1) = false
    · rw [if_pos hbad] at h; simp at h
    · have hok : zlibHeaderOK (getByte data 0) (getByte data 1) = true := by
        cases hb : zlibHeaderOK (getByte data 0) (getByte data 1) with
        | false => exact absurd hb hbad
        | true => rfl
      rw [if_neg hbad] at h
      cases hi : inflate (sliceRange data 2 (data.length - 4)) max_output with
      | none => rw [hi] at h; simp at h
      | some decoded =>
          rw [hi] at h
          dsimp only at h
          by_cases heq : adler decoded = readU32BEAt data (data.length - 4)
          · rw [if_pos heq] at h
            simp only [Option.some.injEq] at h
            refine ⟨hge, hok, ?_⟩
            refine ⟨decoded, ?_⟩
            exact ⟨rfl, heq, h⟩
          · rw [if_neg heq] at h; simp at h

theorem zlibDecompressModel_reject_checksum (adler : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat))
    (data : List Nat) (max_output : Nat) (out : List Nat)
    (hge : 6 ≤ data.length)
    (hok : zlibHeaderOK (getByte data 0) (getByte data 1) = true)
    (hi : inflate (sliceRange data 2 (data.length - 4)) max_output = some out)
    (hne : adler out ≠ readU32BEAt data (data.length - 4)) :
    zlibDecompressModel adler inflate data max_output = none := by
  unfold zlibDecompressModel
  have hshort : ¬ data.length < 6 := by omega
  have hbad : ¬ (zlibHeaderOK (getByte data 0) (getByte data 1) = false) := by
    simp [hok]
  rw [if_neg hshort, if_neg hbad]
  dsimp only
  rw [hi]
  dsimp only
  rw [if_neg hne]

theorem zlibDecompressModel_accepts_framed (adler : List Nat → Nat)
    (inflate : List Nat → Nat → Option (List Nat))
    (hadler : ∀ bs, adler bs = adler32 bs)
    (level : Nat) (hlevel : level ≤ 9) (raw orig : List Nat)
    (max_output : Nat) (hinflate : inflate raw max_output = some orig) :
    zlibDecompressModel adler inflate
      (zlibStreamModel level raw orig) max_output = some orig := by
  unfold zlibDecompressModel zlibStreamModel
  have hflg : zlibFlg level < 256 := zlibFlg_lt_256_of_le_nine level hlevel
  have hlen : (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)).length =
      raw.length + 6 := by
    rw [List.length_append, List.length_append, u32BEBytes_length]
    simp only [List.length_cons, List.length_nil]
    omega
  have hshort : ¬ (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)).length < 6 := by
    omega
  rw [if_neg hshort]
  have hprelen : 2 ≤ ([120, zlibFlg level] ++ raw).length := by
    rw [List.length_append]
    simp only [List.length_cons, List.length_nil]
    omega
  have h0 := getByte_append_left ([120, zlibFlg level] ++ raw)
    (u32BEBytes (adler32 orig)) 0 (by omega)
  have h1 := getByte_append_left ([120, zlibFlg level] ++ raw)
    (u32BEBytes (adler32 orig)) 1 (by omega)
  have hcmf : getByte (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)) 0 = 120 := by
    rw [h0]
    exact getByte_zlib_cmf (zlibFlg level) raw
  have hflgByte : getByte (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)) 1 =
      zlibFlg level := by
    rw [h1]
    exact getByte_zlib_flg (zlibFlg level) raw hflg
  have hok : zlibHeaderOK
      (getByte (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)) 0)
      (getByte (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)) 1) = true := by
    rw [hcmf, hflgByte]
    exact zlibHeaderOK_generated level hlevel
  have hbad : ¬ (zlibHeaderOK
      (getByte (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)) 0)
      (getByte (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)) 1) = false) := by
    intro hf
    rw [hok] at hf
    cases hf
  rw [if_neg hbad]
  dsimp only
  have hbody : sliceRange (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)) 2
      ((([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)).length - 4) = raw :=
    zlibBodySlice (zlibFlg level) raw (adler32 orig)
  have hprelen2 : ([120, zlibFlg level] ++ raw).length =
      (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)).length - 4 := by
    have hp : ([120, zlibFlg level] ++ raw).length = raw.length + 2 := by
      rw [List.length_append]
      simp only [List.length_cons, List.length_nil]
      omega
    omega
  have htrail : readU32BEAt
      (([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig))
      (((([120, zlibFlg level] ++ raw) ++ u32BEBytes (adler32 orig)).length - 4)) =
      adler32 orig := by
    rw [← hprelen2]
    rw [readU32BEAt_append_u32BE]
    exact Nat.mod_eq_of_lt (adler32_lt_2_32 orig)
  rw [hbody, hinflate]
  dsimp only
  rw [htrail, hadler orig]
  simp


/-! ## Wave-5 models: concrete Huffman construction/decode, encoder loops, LZW table loop,
       TAR field/PAX models, ZIP field-level decoding, GZIP optional header emission, bzip2 pipeline -/

/-! ### Concrete Huffman counts, symbol placement, and bit-level decoding (`compression.x:135-229`) -/

def huffCountAt (lengths : List Nat) (l : Nat) : Nat :=
  if l = 0 then 0 else lengths.countP (fun x => decide (x = l))

def huffCountsModel (lengths : List Nat) (maxB : Nat) : List Nat :=
  (List.range (maxB + 1)).map (fun l => huffCountAt lengths l)

theorem huffCountsModel_length (lengths : List Nat) (maxB : Nat) :
    (huffCountsModel lengths maxB).length = maxB + 1 := by
  simp [huffCountsModel]

theorem listGetD_map_range (f : Nat → Nat) (n i d : Nat) :
    ((List.range n).map f).getD i d = if i < n then f i else d := by
  rw [List.getD_eq_getElem?_getD]
  by_cases h : i < n
  · rw [if_pos h]
    rw [List.getElem?_eq_getElem (by simp [h])]
    simp
  · rw [if_neg h]
    have hlen : ((List.range n).map f).length = n := by simp
    rw [List.getElem?_eq_none (by omega)]
    simp

theorem huffCountsModel_getD (lengths : List Nat) (maxB l : Nat) (hl : l ≤ maxB) :
    (huffCountsModel lengths maxB).getD l 0 = huffCountAt lengths l := by
  unfold huffCountsModel
  rw [listGetD_map_range]
  rw [if_pos (by omega)]

theorem huffCountsModel_zero (lengths : List Nat) (maxB : Nat) :
    (huffCountsModel lengths maxB).getD 0 0 = 0 := by
  rw [huffCountsModel_getD lengths maxB 0 (by omega)]
  simp [huffCountAt]

theorem huffCountAt_zero (lengths : List Nat) : huffCountAt lengths 0 = 0 := rfl

def huffSymbolsForLen (lengths : List Nat) (l : Nat) : List Nat :=
  (List.range lengths.length).filter (fun i => decide (lengths.getD i 0 = l))

def huffSymbolsModel (lengths : List Nat) (maxB : Nat) : List Nat :=
  (List.range maxB).flatMap (fun k => huffSymbolsForLen lengths (k + 1))

theorem huffSymbolsForLen_mem_iff (lengths : List Nat) (l i : Nat) :
    i ∈ huffSymbolsForLen lengths l ↔ i < lengths.length ∧ lengths.getD i 0 = l := by
  unfold huffSymbolsForLen
  rw [List.mem_filter, List.mem_range]
  constructor
  · intro h; exact ⟨h.1, of_decide_eq_true h.2⟩
  · intro h; exact ⟨h.1, decide_eq_true_eq.mpr h.2⟩

theorem huffSymbolsForLen_length (lengths : List Nat) (l : Nat) :
    (huffSymbolsForLen lengths l).length =
      (List.range lengths.length).countP (fun i => decide (lengths.getD i 0 = l)) := by
  unfold huffSymbolsForLen
  rw [List.countP_eq_length_filter]

theorem huffSymbolsModel_mem_iff (lengths : List Nat) (maxB i : Nat) :
    i ∈ huffSymbolsModel lengths maxB ↔
      i < lengths.length ∧ 1 ≤ lengths.getD i 0 ∧ lengths.getD i 0 ≤ maxB := by
  unfold huffSymbolsModel
  rw [List.mem_flatMap]
  constructor
  · intro h
    rcases h with ⟨k, hk, hi⟩
    rw [List.mem_range] at hk
    have hmem := (huffSymbolsForLen_mem_iff lengths (k + 1) i).mp hi
    refine ⟨hmem.1, ?_, ?_⟩
    · omega
    · omega
  · intro h
    refine ⟨lengths.getD i 0 - 1, ?_, ?_⟩
    · rw [List.mem_range]; omega
    · rw [huffSymbolsForLen_mem_iff]
      refine ⟨h.1, ?_⟩
      have hpos : lengths.getD i 0 - 1 + 1 = lengths.getD i 0 := by omega
      rw [hpos]

theorem maxLengthList_le (xs : List Nat) (m : Nat) (h : ∀ x ∈ xs, x ≤ m) :
    maxLengthList xs ≤ m := by
  induction xs with
  | nil => simp [maxLengthList]
  | cons x xt ih =>
      have hx : x ≤ m := h x (by simp)
      have ht : ∀ y ∈ xt, y ≤ m := by intro y hy; exact h y (by simp [hy])
      have := ih ht
      simp only [maxLengthList]
      exact Nat.max_le.mpr ⟨hx, this⟩

theorem huffmanLengthsValid_le (lengths : List Nat) (maxAllowed : Nat)
    (h : huffmanLengthsValid lengths maxAllowed = true) :
    maxLengthList lengths ≤ maxAllowed := by
  apply maxLengthList_le
  intro x hx
  unfold huffmanLengthsValid at h
  have all := List.all_eq_true.mp h
  exact of_decide_eq_true (all x hx)

/-- Concrete table construction (`compression_build_huffman`): validate lengths,
    count by length, Kraft check, then place symbol indices by ascending length. -/
def huffBuildModel (lengths : List Nat) (maxAllowed : Nat) :
    Option (List Nat × List Nat × Nat) :=
  if huffmanLengthsValid lengths maxAllowed then
    let maxB := maxLengthList lengths
    if huffmanKraftOK lengths then
      some (huffCountsModel lengths maxB, huffSymbolsModel lengths maxB, maxB)
    else none
  else none

theorem huffBuildModel_none_invalid (lengths : List Nat) (maxAllowed : Nat)
    (h : huffmanLengthsValid lengths maxAllowed = false) :
    huffBuildModel lengths maxAllowed = none := by
  unfold huffBuildModel; simp [h]

theorem huffBuildModel_none_kraft (lengths : List Nat) (maxAllowed : Nat)
    (hvalid : huffmanLengthsValid lengths maxAllowed = true)
    (hkraft : huffmanKraftOK lengths = false) :
    huffBuildModel lengths maxAllowed = none := by
  unfold huffBuildModel; simp [hvalid, hkraft]

theorem huffBuildModel_some_spec (lengths : List Nat) (maxAllowed : Nat)
    (counts symbols : List Nat) (maxB : Nat)
    (h : huffBuildModel lengths maxAllowed = some (counts, symbols, maxB)) :
    huffmanLengthsValid lengths maxAllowed = true ∧
      huffmanKraftOK lengths = true ∧
      counts = huffCountsModel lengths maxB ∧
      symbols = huffSymbolsModel lengths maxB ∧
      maxB = maxLengthList lengths ∧
      maxB ≤ maxAllowed := by
  unfold huffBuildModel at h
  by_cases hv : huffmanLengthsValid lengths maxAllowed = true
  · rw [if_pos hv] at h
    by_cases hk : huffmanKraftOK lengths = true
    · rw [if_pos hk] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hc, hs, hb⟩
      subst hc; subst hs; subst hb
      exact ⟨hv, hk, rfl, rfl, rfl,
        huffmanLengthsValid_le lengths maxAllowed hv⟩
    · have hf : huffmanKraftOK lengths = false := by
        cases hb : huffmanKraftOK lengths with
        | false => rfl
        | true => exact absurd hb hk
      rw [if_neg (by simp [hf])] at h
      simp at h
  · have hf : huffmanLengthsValid lengths maxAllowed = false := by
      cases hb : huffmanLengthsValid lengths maxAllowed with
      | false => rfl
      | true => exact absurd hb hv
    rw [if_neg (by simp [hf])] at h
    simp at h

theorem huffBuildModel_some_maxBits_le (lengths : List Nat) (maxAllowed : Nat)
    (counts symbols : List Nat) (maxB : Nat)
    (h : huffBuildModel lengths maxAllowed = some (counts, symbols, maxB)) :
    maxB ≤ maxAllowed :=
  (huffBuildModel_some_spec lengths maxAllowed counts symbols maxB h).2.2.2.2.2

theorem huffBuildModel_some_counts_length (lengths : List Nat) (maxAllowed : Nat)
    (counts symbols : List Nat) (maxB : Nat)
    (h : huffBuildModel lengths maxAllowed = some (counts, symbols, maxB)) :
    counts.length = maxB + 1 ∧ counts.getD 0 0 = 0 := by
  rcases huffBuildModel_some_spec lengths maxAllowed counts symbols maxB h with
    ⟨_, _, hc, _, _, _⟩
  subst hc
  exact ⟨huffCountsModel_length lengths maxB, huffCountsModel_zero lengths maxB⟩

theorem huffBuildModel_some_symbols_mem (lengths : List Nat) (maxAllowed : Nat)
    (counts symbols : List Nat) (maxB : Nat)
    (h : huffBuildModel lengths maxAllowed = some (counts, symbols, maxB))
    (i : Nat) :
    i ∈ symbols ↔ i < lengths.length ∧ 1 ≤ lengths.getD i 0 ∧ lengths.getD i 0 ≤ maxB := by
  rcases huffBuildModel_some_spec lengths maxAllowed counts symbols maxB h with
    ⟨_, _, _, hs, _, _⟩
  subst hs
  exact huffSymbolsModel_mem_iff lengths maxB i

/-- Bit-level decoder following `compression_decode_symbol`: read one LSB-first
    stream bit at a time, maintain canonical `first` and `symbol_index`, and
    return the symbol at `symbol_index + (code - first)`. -/
def huffDecodeFrom (counts symbols : List Nat) (maxBits : Nat) (r : BRState)
    (first symbolIndex length code : Nat) : Nat → Option (Nat × BRState)
  | 0 => none
  | fuel + 1 =>
      if maxBits < length then none
      else
        match brReadBitsCore r 1 with
        | none => none
        | some p =>
            let code1 := (code <<< 1) ||| p.1
            let cnt := counts.getD length 0
            if first ≤ code1 ∧ code1 - first < cnt then
              some (symbols.getD (symbolIndex + (code1 - first)) 0, p.2)
            else
              huffDecodeFrom counts symbols maxBits p.2 ((first + cnt) <<< 1)
                (symbolIndex + cnt) (length + 1) code1 fuel

def huffDecodeModel (counts symbols : List Nat) (maxBits : Nat) (r : BRState) :
    Option (Nat × BRState) :=
  if maxBits ≤ 0 then none
  else huffDecodeFrom counts symbols maxBits r 0 0 1 0 maxBits

theorem huffDecodeFrom_zero_fuel (counts symbols : List Nat) (maxBits : Nat)
    (r : BRState) (first symbolIndex length code : Nat) :
    huffDecodeFrom counts symbols maxBits r first symbolIndex length code 0 = none := rfl

theorem huffDecodeModel_empty (counts symbols : List Nat) (r : BRState) :
    huffDecodeModel counts symbols 0 r = none := by
  simp [huffDecodeModel]

theorem listGetD_lt_of_all_lt (l : List Nat) (i d n : Nat)
    (hd : d < n) (hall : ∀ x ∈ l, x < n) : l.getD i d < n := by
  rw [List.getD_eq_getElem?_getD]
  by_cases hi : i < l.length
  · rw [List.getElem?_eq_getElem hi]
    simp only [Option.getD_some]
    exact hall l[i] (List.getElem_mem hi)
  · rw [List.getElem?_eq_none (by omega)]
    simp [hd]

theorem huffDecodeFrom_result_lt (counts symbols : List Nat) (maxBits : Nat)
    (r : BRState) (first symbolIndex length code fuel n : Nat)
    (hn : 0 < n) (hsym : ∀ x ∈ symbols, x < n)
    (s : Nat) (r' : BRState)
    (h : huffDecodeFrom counts symbols maxBits r first symbolIndex length code fuel
      = some (s, r')) :
    s < n := by
  induction fuel generalizing r first symbolIndex length code with
  | zero => simp [huffDecodeFrom] at h
  | succ fuel ih =>
      unfold huffDecodeFrom at h
      by_cases hlt : maxBits < length
      · rw [if_pos hlt] at h; simp at h
      · rw [if_neg hlt] at h
        cases hb : brReadBitsCore r 1 with
        | none => rw [hb] at h; simp at h
        | some p =>
            rcases p with ⟨bit, r1⟩
            rw [hb] at h
            dsimp only at h
            by_cases hhit : first ≤ ((code <<< 1) ||| bit) ∧
                ((code <<< 1) ||| bit) - first < counts.getD length 0
            · rw [if_pos hhit] at h
              simp only [Option.some.injEq, Prod.mk.injEq] at h
              rw [← h.1]
              exact listGetD_lt_of_all_lt symbols _ 0 n hn hsym
            · rw [if_neg hhit] at h
              exact ih r1 ((first + counts.getD length 0) <<< 1)
                (symbolIndex + counts.getD length 0) (length + 1)
                ((code <<< 1) ||| bit) h

theorem huffDecodeModel_result_lt (counts symbols : List Nat) (maxBits : Nat)
    (r : BRState) (n s : Nat) (r' : BRState)
    (hn : 0 < n) (hsym : ∀ x ∈ symbols, x < n)
    (h : huffDecodeModel counts symbols maxBits r = some (s, r')) :
    s < n := by
  unfold huffDecodeModel at h
  by_cases hz : maxBits ≤ 0
  · rw [if_pos hz] at h; simp at h
  · rw [if_neg hz] at h
    exact huffDecodeFrom_result_lt counts symbols maxBits r 0 0 1 0 maxBits n
      hn hsym s r' h

theorem huffDecodeFrom_success_len_lt (counts symbols : List Nat) (maxBits : Nat)
    (r : BRState) (first symbolIndex length code fuel : Nat)
    (hcanon : brCanon r) (s : Nat) (r' : BRState)
    (h : huffDecodeFrom counts symbols maxBits r first symbolIndex length code fuel
      = some (s, r')) :
    brCanon r' ∧ brLen r' < brLen r := by
  induction fuel generalizing r first symbolIndex length code with
  | zero => simp [huffDecodeFrom] at h
  | succ fuel ih =>
      unfold huffDecodeFrom at h
      by_cases hlt : maxBits < length
      · rw [if_pos hlt] at h; simp at h
      · rw [if_neg hlt] at h
        cases hb : brReadBitsCore r 1 with
        | none => rw [hb] at h; simp at h
        | some p =>
            rcases p with ⟨bit, r1⟩
            rw [hb] at h
            dsimp only at h
            have hs := brReadBitsCore_some_spec' r 1 bit r1 hcanon hb
            have hlen1 : brLen r1 = brLen r - 1 := hs.2.2.2
            have hle1 : 1 ≤ brLen r := hs.2.1
            by_cases hhit : first ≤ ((code <<< 1) ||| bit) ∧
                ((code <<< 1) ||| bit) - first < counts.getD length 0
            · rw [if_pos hhit] at h
              simp only [Option.some.injEq, Prod.mk.injEq] at h
              rw [← h.2]
              exact ⟨hs.2.2.1, by omega⟩
            · rw [if_neg hhit] at h
              have hr := ih r1 ((first + counts.getD length 0) <<< 1)
                (symbolIndex + counts.getD length 0) (length + 1)
                ((code <<< 1) ||| bit) hs.2.2.1 h
              exact ⟨hr.1, by omega⟩

theorem huffDecodeModel_success_len_lt (counts symbols : List Nat) (maxBits : Nat)
    (r : BRState) (hcanon : brCanon r) (s : Nat) (r' : BRState)
    (h : huffDecodeModel counts symbols maxBits r = some (s, r')) :
    brCanon r' ∧ brLen r' < brLen r := by
  unfold huffDecodeModel at h
  by_cases hz : maxBits ≤ 0
  · rw [if_pos hz] at h; simp at h
  · rw [if_neg hz] at h
    exact huffDecodeFrom_success_len_lt counts symbols maxBits r 0 0 1 0 maxBits
      hcanon s r' h

/-- Two-bit canonical table (all four symbols length 2): the bit-level decoder
    returns the symbol selected by the first two MSB-first stream bits. -/
theorem huffDecodeModel_two_bit_table (c : Nat) (hc : c < 4) :
    huffDecodeModel [0, 0, 4] [0, 1, 2, 3] 2 ⟨[], reverseBits c 2, 2⟩ =
      some (c, ⟨[], 0, 0⟩) := by
  have hcases : c = 0 ∨ c = 1 ∨ c = 2 ∨ c = 3 := by omega
  rcases hcases with rfl | rfl | rfl | rfl <;> decide

theorem huffDecodeModel_symbol_lookup_example :
    huffDecodeModel [0, 0, 4] [7, 5, 9, 2] 2 ⟨[], 2, 2⟩ = some (5, ⟨[], 0, 0⟩) := by
  decide

theorem huffBuildModel_example :
    huffBuildModel [2, 0, 2, 0] 15 = some ([0, 0, 2], [0, 2], 2) := by decide

theorem huffBuildModel_reject_overfull :
    huffBuildModel [1, 1, 1, 0] 15 = none := by decide

/-! ### DEFLATE fixed-block encoder hash chain, match search, and tokenization loop (`compression.x:552-629`) -/

def deflateHash3 (data : List Nat) (pos : Nat) : Nat :=
  (((getByte data pos * 251) + getByte data (pos + 1)) * 251 +
    getByte data (pos + 2)) &&& 32767

theorem deflateHash3_lt (data : List Nat) (pos : Nat) :
    deflateHash3 data pos < 32768 := by
  unfold deflateHash3
  have h := zipAndMask_lt
    ((((getByte data pos * 251) + getByte data (pos + 1)) * 251 +
      getByte data (pos + 2))) 15
  have e1 : (2 : Nat) ^ 15 = 32768 := by decide
  have e2 : (2 : Nat) ^ 15 - 1 = 32767 := by decide
  rw [e2, e1] at h
  exact h

theorem deflateHash3_example :
    deflateHash3 [97, 98, 99] 0 = 8178 ∧
      deflateHash3 [97, 98, 99] 0 = deflateHash3 [97, 98, 99, 97, 98, 99] 3 := by
  decide

def optSetAt : List (Option Nat) → Nat → Option Nat → List (Option Nat)
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: optSetAt xs i v

theorem optSetAt_length (l : List (Option Nat)) (i : Nat) (v : Option Nat) :
    (optSetAt l i v).length = l.length := by
  induction l generalizing i with
  | nil => rfl
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i => simp [optSetAt, ih]

theorem optSetAt_getD_self (l : List (Option Nat)) (i : Nat) (v : Option Nat)
    (h : i < l.length) :
    (optSetAt l i v).getD i none = v := by
  induction l generalizing i with
  | nil => simp at h
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i =>
          have hmem : i < xs.length := by simp at h; omega
          change (optSetAt xs i v).getD i none = v
          exact ih i hmem

theorem optSetAt_getD_ne (l : List (Option Nat)) (j i : Nat) (v : Option Nat)
    (hne : i ≠ j) :
    (optSetAt l j v).getD i none = l.getD i none := by
  induction l generalizing i j with
  | nil => rfl
  | cons x xs ih =>
      cases j with
      | zero =>
          cases i with
          | zero => exact absurd rfl hne
          | succ i => rfl
      | succ j =>
          cases i with
          | zero => rfl
          | succ i =>
              simp only [optSetAt, List.getD_cons_succ]
              exact ih j i (by omega)

def deflateEmptyTable : List (Option Nat) := List.replicate 32768 none

theorem deflateEmptyTable_length : deflateEmptyTable.length = 32768 := by
  simp [deflateEmptyTable]

/-- Insert `position` into the head/previous hash chain (`compression_insert_hash`). -/
def deflateInsertHash (data : List Nat) (pos : Nat)
    (head prev : List (Option Nat)) : List (Option Nat) × List (Option Nat) :=
  if pos + 2 < data.length then
    let h := deflateHash3 data pos
    let slot := pos &&& 32767
    (optSetAt head h (some pos), optSetAt prev slot (head.getD h none))
  else (head, prev)

theorem deflateInsertHash_lengths (data : List Nat) (pos : Nat)
    (head prev : List (Option Nat)) :
    (deflateInsertHash data pos head prev).1.length = head.length ∧
      (deflateInsertHash data pos head prev).2.length = prev.length := by
  unfold deflateInsertHash
  by_cases h : pos + 2 < data.length
  · rw [if_pos h]
    simp [optSetAt_length]
  · rw [if_neg h]; exact ⟨rfl, rfl⟩

theorem deflateInsertHash_head (data : List Nat) (pos : Nat)
    (head prev : List (Option Nat)) (hpos : pos + 2 < data.length)
    (hhead : deflateHash3 data pos < head.length) :
    (deflateInsertHash data pos head prev).1.getD (deflateHash3 data pos) none =
      some pos := by
  unfold deflateInsertHash
  rw [if_pos hpos]
  exact optSetAt_getD_self head (deflateHash3 data pos) (some pos) hhead

theorem deflateInsertHash_prev (data : List Nat) (pos : Nat)
    (head prev : List (Option Nat)) (hpos : pos + 2 < data.length)
    (hslot : (pos &&& 32767) < prev.length) :
    (deflateInsertHash data pos head prev).2.getD (pos &&& 32767) none =
      head.getD (deflateHash3 data pos) none := by
  unfold deflateInsertHash
  rw [if_pos hpos]
  exact optSetAt_getD_self prev (pos &&& 32767) _ hslot

/-- Length of the common byte prefix of `candidate..` and `position..`, stopping
    at `fuel` comparisons. -/
def matchLengthFuel (data : List Nat) (candidate pos : Nat) : Nat → Nat → Nat
  | 0, m => m
  | fuel + 1, m =>
      if getByte data (candidate + m) = getByte data (pos + m) then
        matchLengthFuel data candidate pos fuel (m + 1)
      else m

def matchLength (data : List Nat) (candidate pos limit : Nat) : Nat :=
  matchLengthFuel data candidate pos limit 0

theorem matchLengthFuel_le (data : List Nat) (candidate pos fuel m : Nat) :
    matchLengthFuel data candidate pos fuel m ≤ m + fuel := by
  induction fuel generalizing m with
  | zero => simp [matchLengthFuel]
  | succ fuel ih =>
      unfold matchLengthFuel
      split
      · have := ih (m + 1); omega
      · omega

theorem matchLength_le_limit (data : List Nat) (candidate pos limit : Nat) :
    matchLength data candidate pos limit ≤ limit := by
  unfold matchLength
  have := matchLengthFuel_le data candidate pos limit 0
  omega

theorem matchLengthFuel_ge_m (data : List Nat) (candidate pos fuel m : Nat) :
    m ≤ matchLengthFuel data candidate pos fuel m := by
  induction fuel generalizing m with
  | zero => simp [matchLengthFuel]
  | succ fuel ih =>
      unfold matchLengthFuel
      split
      · have := ih (m + 1); omega
      · omega

theorem matchLengthFuel_mismatch_at (data : List Nat) (candidate pos fuel m : Nat)
    (h : matchLengthFuel data candidate pos fuel m < m + fuel) :
    getByte data (candidate + matchLengthFuel data candidate pos fuel m) ≠
      getByte data (pos + matchLengthFuel data candidate pos fuel m) := by
  induction fuel generalizing m with
  | zero =>
      simp [matchLengthFuel] at h
  | succ fuel ih =>
      unfold matchLengthFuel at h ⊢
      by_cases heq : getByte data (candidate + m) = getByte data (pos + m)
      · rw [if_pos heq] at h ⊢
        have h' : matchLengthFuel data candidate pos fuel (m + 1) < m + 1 + fuel := by
          omega
        exact ih (m + 1) h'
      · rw [if_neg heq]
        exact heq

theorem matchLengthFuel_prefix (data : List Nat) (candidate pos fuel k m : Nat)
    (hk : k ≤ fuel)
    (heq : ∀ j, j < k →
      getByte data (candidate + (m + j)) = getByte data (pos + (m + j))) :
    m + k ≤ matchLengthFuel data candidate pos fuel m := by
  by_cases hok : m + k ≤ matchLengthFuel data candidate pos fuel m
  · exact hok
  · exfalso
    have hlt : matchLengthFuel data candidate pos fuel m < m + k := by omega
    have hltf : matchLengthFuel data candidate pos fuel m < m + fuel := by omega
    have hmis := matchLengthFuel_mismatch_at data candidate pos fuel m hltf
    have hge := matchLengthFuel_ge_m data candidate pos fuel m
    have hjlt : matchLengthFuel data candidate pos fuel m - m < k := by omega
    have hj := heq (matchLengthFuel data candidate pos fuel m - m) hjlt
    have e : m + (matchLengthFuel data candidate pos fuel m - m) =
        matchLengthFuel data candidate pos fuel m := by omega
    rw [e] at hj
    exact hmis hj

structure DeflateMatch where
  len : Nat
  dist : Nat
  deriving DecidableEq, Repr

/-- Bounded hash-chain search (`chain < 64`): scan candidate positions, compute
    match length, keep the longest match of at least 3 bytes, stop at length 258. -/
def deflateSearchFuel (data : List Nat) (prev : List (Option Nat))
    (position longest : Nat) (best : DeflateMatch) (candidate : Option Nat) :
    Nat → DeflateMatch
  | 0 => best
  | fuel + 1 =>
      match candidate with
      | none => best
      | some cand =>
          if position < cand ∨ 32768 < position - cand then best
          else
            let ml := matchLengthFuel data cand position longest 0
            let best' := if 3 ≤ ml ∧ best.len < ml then
                { len := ml, dist := position - cand } else best
            if best'.len = 258 then best'
            else deflateSearchFuel data prev position longest best'
              (prev.getD (cand &&& 32767) none) fuel

def deflateSearch (data : List Nat) (head prev : List (Option Nat))
    (position : Nat) : DeflateMatch :=
  let longest := Nat.min 258 (data.length - position)
  deflateSearchFuel data prev position longest ⟨0, 0⟩
    (head.getD (deflateHash3 data position) none) 64

def deflateBestAt (data : List Nat) (head prev : List (Option Nat))
    (position : Nat) : DeflateMatch :=
  if position + 2 < data.length then deflateSearch data head prev position
  else ⟨0, 0⟩

theorem deflateSearchFuel_len_le (data : List Nat) (prev : List (Option Nat))
    (position longest : Nat) (best : DeflateMatch) (candidate : Option Nat)
    (fuel : Nat) (hbest : best.len ≤ longest) :
    (deflateSearchFuel data prev position longest best candidate fuel).len ≤ longest := by
  induction fuel generalizing best candidate with
  | zero => exact hbest
  | succ fuel ih =>
      cases candidate with
      | none => simp [deflateSearchFuel]; exact hbest
      | some cand =>
          simp only [deflateSearchFuel]
          by_cases hbad : position < cand ∨ 32768 < position - cand
          · rw [if_pos hbad]; exact hbest
          · rw [if_neg hbad]
            have hml : matchLengthFuel data cand position longest 0 ≤ longest := by
              have := matchLengthFuel_le data cand position longest 0
              omega
            have hbest' : (if 3 ≤ matchLengthFuel data cand position longest 0 ∧
                best.len < matchLengthFuel data cand position longest 0 then
                  { len := matchLengthFuel data cand position longest 0,
                    dist := position - cand } else best).len ≤ longest := by
              by_cases hupd : 3 ≤ matchLengthFuel data cand position longest 0 ∧
                  best.len < matchLengthFuel data cand position longest 0
              · rw [if_pos hupd]; exact hml
              · rw [if_neg hupd]; exact hbest
            by_cases hstop : (if 3 ≤ matchLengthFuel data cand position longest 0 ∧
                best.len < matchLengthFuel data cand position longest 0 then
                  { len := matchLengthFuel data cand position longest 0,
                    dist := position - cand } else best).len = 258
            · rw [if_pos hstop]
              rw [hstop] at hbest'; omega
            · rw [if_neg hstop]
              exact ih _ _ hbest'

theorem deflateSearch_len_le (data : List Nat) (head prev : List (Option Nat))
    (position : Nat) :
    (deflateSearch data head prev position).len ≤
      Nat.min 258 (data.length - position) := by
  unfold deflateSearch
  exact deflateSearchFuel_len_le data prev position _ ⟨0, 0⟩ _ _ (Nat.zero_le _)

theorem deflateBestAt_len_le (data : List Nat) (head prev : List (Option Nat))
    (position : Nat) :
    (deflateBestAt data head prev position).len ≤ data.length - position := by
  unfold deflateBestAt
  by_cases h : position + 2 < data.length
  · rw [if_pos h]
    have h1 := deflateSearch_len_le data head prev position
    exact Nat.le_trans h1 (Nat.min_le_right _ _)
  · rw [if_neg h]; simp

theorem deflateSearchFuel_len_mono (data : List Nat) (prev : List (Option Nat))
    (position longest : Nat) (best : DeflateMatch) (candidate : Option Nat)
    (fuel : Nat) :
    best.len ≤ (deflateSearchFuel data prev position longest best candidate fuel).len := by
  induction fuel generalizing best candidate with
  | zero => exact Nat.le_refl _
  | succ fuel ih =>
      cases candidate with
      | none => simp [deflateSearchFuel]
      | some cand =>
          simp only [deflateSearchFuel]
          by_cases hbad : position < cand ∨ 32768 < position - cand
          · rw [if_pos hbad]; exact Nat.le_refl _
          · rw [if_neg hbad]
            have hbest' : best.len ≤ (if 3 ≤ matchLengthFuel data cand position longest 0 ∧
                best.len < matchLengthFuel data cand position longest 0 then
                  { len := matchLengthFuel data cand position longest 0,
                    dist := position - cand } else best).len := by
              by_cases hupd : 3 ≤ matchLengthFuel data cand position longest 0 ∧
                  best.len < matchLengthFuel data cand position longest 0
              · rw [if_pos hupd]; dsimp only; omega
              · rw [if_neg hupd]; exact Nat.le_refl _
            by_cases hstop : (if 3 ≤ matchLengthFuel data cand position longest 0 ∧
                best.len < matchLengthFuel data cand position longest 0 then
                  { len := matchLengthFuel data cand position longest 0,
                    dist := position - cand } else best).len = 258
            · rw [if_pos hstop]; exact hbest'
            · rw [if_neg hstop]
              refine Nat.le_trans hbest' ?_
              exact ih _ _

def DeflateMatchInv (position longest : Nat) (m : DeflateMatch) : Prop :=
  m.len ≤ longest ∧ (3 ≤ m.len → m.dist ≤ 32768 ∧ m.dist ≤ position)

theorem deflateSearchFuel_inv (data : List Nat) (prev : List (Option Nat))
    (position longest : Nat) (best : DeflateMatch) (candidate : Option Nat)
    (fuel : Nat) (hinv : DeflateMatchInv position longest best) :
    DeflateMatchInv position longest
      (deflateSearchFuel data prev position longest best candidate fuel) := by
  induction fuel generalizing best candidate with
  | zero => exact hinv
  | succ fuel ih =>
      cases candidate with
      | none => simp [deflateSearchFuel, hinv]
      | some cand =>
          simp only [deflateSearchFuel]
          by_cases hbad : position < cand ∨ 32768 < position - cand
          · rw [if_pos hbad]; exact hinv
          · rw [if_neg hbad]
            have hcand : cand ≤ position ∧ position - cand ≤ 32768 := by
              constructor <;> omega
            have hml : matchLengthFuel data cand position longest 0 ≤ longest := by
              have := matchLengthFuel_le data cand position longest 0
              omega
            have hbest' : DeflateMatchInv position longest
                (if 3 ≤ matchLengthFuel data cand position longest 0 ∧
                    best.len < matchLengthFuel data cand position longest 0 then
                  { len := matchLengthFuel data cand position longest 0,
                    dist := position - cand } else best) := by
              by_cases hupd : 3 ≤ matchLengthFuel data cand position longest 0 ∧
                  best.len < matchLengthFuel data cand position longest 0
              · rw [if_pos hupd]
                refine ⟨hml, ?_⟩
                intro _
                dsimp only
                exact ⟨hcand.2, by omega⟩
              · rw [if_neg hupd]; exact hinv
            by_cases hstop : (if 3 ≤ matchLengthFuel data cand position longest 0 ∧
                best.len < matchLengthFuel data cand position longest 0 then
                  { len := matchLengthFuel data cand position longest 0,
                    dist := position - cand } else best).len = 258
            · rw [if_pos hstop]; exact hbest'
            · rw [if_neg hstop]
              exact ih _ _ hbest'

theorem deflateSearch_inv (data : List Nat) (head prev : List (Option Nat))
    (position : Nat) :
    DeflateMatchInv position (Nat.min 258 (data.length - position))
      (deflateSearch data head prev position) := by
  unfold deflateSearch
  apply deflateSearchFuel_inv
  refine ⟨by simp, ?_⟩
  intro h; simp at h

theorem deflateSearchFuel_match_example :
    deflateSearchFuel [97, 98, 99, 97, 98, 99] [] 3 3 ⟨0, 0⟩ (some 0) 64 =
      ⟨3, 3⟩ := by decide

theorem deflateSearchFuel_nomatch_example :
    deflateSearchFuel [97, 98, 99, 97, 98, 100] [] 3 3 ⟨0, 0⟩ (some 0) 64 =
      ⟨0, 0⟩ := by decide

inductive DeflateToken where
  | literal (b : Nat)
  | matchTok (len dist : Nat)
  deriving DecidableEq, Repr

def DeflateToken.size : DeflateToken → Nat
  | literal _ => 1
  | matchTok len _ => len

def deflateInsertRange (data : List Nat) :
    Nat → Nat → List (Option Nat) → List (Option Nat) →
      List (Option Nat) × List (Option Nat)
  | _, 0, head, prev => (head, prev)
  | pos, count + 1, head, prev =>
      let p := deflateInsertHash data pos head prev
      deflateInsertRange data (pos + 1) count p.1 p.2

theorem deflateInsertRange_lengths (data : List Nat) (start count : Nat)
    (head prev : List (Option Nat)) :
    (deflateInsertRange data start count head prev).1.length = head.length ∧
      (deflateInsertRange data start count head prev).2.length = prev.length := by
  induction count generalizing start head prev with
  | zero => exact ⟨rfl, rfl⟩
  | succ count ih =>
      unfold deflateInsertRange
      have hlen := deflateInsertHash_lengths data start head prev
      have hrec := ih (start + 1)
        (deflateInsertHash data start head prev).1
        (deflateInsertHash data start head prev).2
      rw [hrec.1, hrec.2, hlen.1, hlen.2]
      exact ⟨rfl, rfl⟩

structure DeflateLoopState where
  position : Nat
  head : List (Option Nat)
  prev : List (Option Nat)
  tokens : List DeflateToken
  deriving Repr

def deflateFixedStep (data : List Nat) (st : DeflateLoopState) : DeflateLoopState :=
  if st.position < data.length then
    if st.position + 2 < data.length then
      let best := deflateBestAt data st.head st.prev st.position
      let ins := deflateInsertHash data st.position st.head st.prev
      if 3 ≤ best.len then
        let ins2 := deflateInsertRange data (st.position + 1) (best.len - 1) ins.1 ins.2
        { position := st.position + best.len, head := ins2.1, prev := ins2.2,
          tokens := st.tokens ++ [DeflateToken.matchTok best.len best.dist] }
      else
        { position := st.position + 1, head := ins.1, prev := ins.2,
          tokens := st.tokens ++ [DeflateToken.literal (getByte data st.position)] }
    else
      { position := st.position + 1, head := st.head, prev := st.prev,
        tokens := st.tokens ++ [DeflateToken.literal (getByte data st.position)] }
  else st

def deflateFixedLoopFuel (data : List Nat) :
    Nat → DeflateLoopState → DeflateLoopState
  | 0, st => st
  | fuel + 1, st => deflateFixedLoopFuel data fuel (deflateFixedStep data st)

theorem deflateFixedStep_pos_mono (data : List Nat) (st : DeflateLoopState) :
    st.position ≤ (deflateFixedStep data st).position := by
  unfold deflateFixedStep
  by_cases hpos : st.position < data.length
  · rw [if_pos hpos]
    by_cases h2 : st.position + 2 < data.length
    · rw [if_pos h2]
      dsimp only
      by_cases hm : 3 ≤ (deflateBestAt data st.head st.prev st.position).len
      · rw [if_pos hm]; simp
      · rw [if_neg hm]; simp
    · rw [if_neg h2]; simp
  · rw [if_neg hpos]; exact Nat.le_refl _

theorem deflateFixedStep_pos_le (data : List Nat) (st : DeflateLoopState)
    (h : st.position ≤ data.length) :
    (deflateFixedStep data st).position ≤ data.length := by
  unfold deflateFixedStep
  by_cases hpos : st.position < data.length
  · rw [if_pos hpos]
    by_cases h2 : st.position + 2 < data.length
    · rw [if_pos h2]
      dsimp only
      by_cases hm : 3 ≤ (deflateBestAt data st.head st.prev st.position).len
      · rw [if_pos hm]
        simp only
        have hb := deflateBestAt_len_le data st.head st.prev st.position
        omega
      · rw [if_neg hm]; simp; omega
    · rw [if_neg h2]; simp; omega
  · rw [if_neg hpos]; exact h

theorem deflateFixedStep_pos_lt (data : List Nat) (st : DeflateLoopState)
    (h : st.position < data.length) :
    st.position < (deflateFixedStep data st).position := by
  unfold deflateFixedStep
  rw [if_pos h]
  by_cases h2 : st.position + 2 < data.length
  · rw [if_pos h2]
    dsimp only
    by_cases hm : 3 ≤ (deflateBestAt data st.head st.prev st.position).len
    · rw [if_pos hm]; simp; omega
    · rw [if_neg hm]; simp
  · rw [if_neg h2]; simp

theorem deflateFixedStep_tokens_prefix (data : List Nat) (st : DeflateLoopState) :
    ∃ tail, (deflateFixedStep data st).tokens = st.tokens ++ tail := by
  unfold deflateFixedStep
  by_cases hpos : st.position < data.length
  · rw [if_pos hpos]
    by_cases h2 : st.position + 2 < data.length
    · rw [if_pos h2]
      dsimp only
      by_cases hm : 3 ≤ (deflateBestAt data st.head st.prev st.position).len
      · rw [if_pos hm]
        refine ⟨[DeflateToken.matchTok (deflateBestAt data st.head st.prev st.position).len
          (deflateBestAt data st.head st.prev st.position).dist], ?_⟩
        simp
      · rw [if_neg hm]
        refine ⟨[DeflateToken.literal (getByte data st.position)], ?_⟩
        simp
    · rw [if_neg h2]
      refine ⟨[DeflateToken.literal (getByte data st.position)], ?_⟩
      simp
  · rw [if_neg hpos]; exact ⟨[], by simp⟩

theorem deflateFixedStep_token_size (data : List Nat) (st : DeflateLoopState) :
    ((deflateFixedStep data st).tokens.map DeflateToken.size).sum =
      (st.tokens.map DeflateToken.size).sum +
        ((deflateFixedStep data st).position - st.position) := by
  unfold deflateFixedStep
  by_cases hpos : st.position < data.length
  · rw [if_pos hpos]
    by_cases h2 : st.position + 2 < data.length
    · rw [if_pos h2]
      dsimp only
      by_cases hm : 3 ≤ (deflateBestAt data st.head st.prev st.position).len
      · rw [if_pos hm]
        dsimp only
        rw [List.map_append, List.sum_append]
        simp only [List.map_cons, List.map_nil, List.sum_cons, List.sum_nil,
          DeflateToken.size, Nat.add_zero]
        omega
      · rw [if_neg hm]
        dsimp only
        rw [List.map_append, List.sum_append]
        simp only [List.map_cons, List.map_nil, List.sum_cons, List.sum_nil,
          DeflateToken.size, Nat.add_zero]
        omega
    · rw [if_neg h2]
      dsimp only
      rw [List.map_append, List.sum_append]
      simp only [List.map_cons, List.map_nil, List.sum_cons, List.sum_nil,
        DeflateToken.size, Nat.add_zero]
      omega
  · rw [if_neg hpos]
    rw [Nat.sub_self, Nat.add_zero]

theorem deflateFixedLoopFuel_idle (data : List Nat) (fuel : Nat)
    (st : DeflateLoopState) (h : st.position = data.length) :
    deflateFixedLoopFuel data fuel st = st := by
  induction fuel generalizing st with
  | zero => rfl
  | succ fuel ih =>
      unfold deflateFixedLoopFuel
      have hstep : deflateFixedStep data st = st := by
        unfold deflateFixedStep
        have hnot : ¬ st.position < data.length := by omega
        rw [if_neg hnot]
      rw [hstep]
      exact ih st h

theorem deflateFixedLoopFuel_pos_le (data : List Nat) (fuel : Nat)
    (st : DeflateLoopState) (h : st.position ≤ data.length) :
    (deflateFixedLoopFuel data fuel st).position ≤ data.length := by
  induction fuel generalizing st with
  | zero => exact h
  | succ fuel ih =>
      unfold deflateFixedLoopFuel
      exact ih _ (deflateFixedStep_pos_le data st h)

theorem deflateFixedLoopFuel_pos_ge (data : List Nat) (fuel : Nat)
    (st : DeflateLoopState) :
    st.position ≤ (deflateFixedLoopFuel data fuel st).position := by
  induction fuel generalizing st with
  | zero => exact Nat.le_refl _
  | succ fuel ih =>
      unfold deflateFixedLoopFuel
      have h1 := deflateFixedStep_pos_mono data st
      have h2 := ih (deflateFixedStep data st)
      exact Nat.le_trans h1 h2

theorem deflateFixedLoopFuel_tokens_prefix (data : List Nat) (fuel : Nat)
    (st : DeflateLoopState) :
    ∃ tail, (deflateFixedLoopFuel data fuel st).tokens = st.tokens ++ tail := by
  induction fuel generalizing st with
  | zero => exact ⟨[], by simp [deflateFixedLoopFuel]⟩
  | succ fuel ih =>
      unfold deflateFixedLoopFuel
      obtain ⟨t1, ht1⟩ := deflateFixedStep_tokens_prefix data st
      obtain ⟨t2, ht2⟩ := ih (deflateFixedStep data st)
      refine ⟨t1 ++ t2, ?_⟩
      rw [ht2, ht1, List.append_assoc]

theorem deflateFixedLoopFuel_token_size (data : List Nat) (fuel : Nat)
    (st : DeflateLoopState) :
    ((deflateFixedLoopFuel data fuel st).tokens.map DeflateToken.size).sum =
      (st.tokens.map DeflateToken.size).sum +
        ((deflateFixedLoopFuel data fuel st).position - st.position) := by
  induction fuel generalizing st with
  | zero => simp [deflateFixedLoopFuel]
  | succ fuel ih =>
      let st1 := deflateFixedStep data st
      have hstep := deflateFixedStep_token_size data st
      have hmono := deflateFixedStep_pos_mono data st
      have hrec := ih st1
      have hge1 : st1.position ≤ (deflateFixedLoopFuel data fuel st1).position :=
        deflateFixedLoopFuel_pos_ge data fuel st1
      change ((deflateFixedLoopFuel data fuel st1).tokens.map DeflateToken.size).sum =
        (st.tokens.map DeflateToken.size).sum +
          ((deflateFixedLoopFuel data fuel st1).position - st.position)
      change ((st1.tokens.map DeflateToken.size).sum =
        (st.tokens.map DeflateToken.size).sum + (st1.position - st.position)) at hstep
      calc
        ((deflateFixedLoopFuel data fuel st1).tokens.map DeflateToken.size).sum
            = (st1.tokens.map DeflateToken.size).sum +
                ((deflateFixedLoopFuel data fuel st1).position - st1.position) := hrec
        _ = ((st.tokens.map DeflateToken.size).sum + (st1.position - st.position)) +
                ((deflateFixedLoopFuel data fuel st1).position - st1.position) := by rw [hstep]
        _ = (st.tokens.map DeflateToken.size).sum +
                ((deflateFixedLoopFuel data fuel st1).position - st.position) := by
          have hmono' : st.position ≤ st1.position := hmono
          have hge' : st1.position ≤ (deflateFixedLoopFuel data fuel st1).position := hge1
          omega

theorem deflateFixedLoopFuel_complete (data : List Nat) (fuel : Nat)
    (st : DeflateLoopState) (hle : st.position ≤ data.length)
    (hfuel : data.length - st.position ≤ fuel) :
    (deflateFixedLoopFuel data fuel st).position = data.length := by
  induction fuel generalizing st with
  | zero =>
      have heq : st.position = data.length := by omega
      rw [deflateFixedLoopFuel_idle data 0 st heq]
      exact heq
  | succ fuel ih =>
      by_cases hdone : st.position = data.length
      · rw [deflateFixedLoopFuel_idle data (fuel + 1) st hdone]
        exact hdone
      · have hlt : st.position < data.length := by omega
        let st1 := deflateFixedStep data st
        have hstrict : st.position < st1.position := deflateFixedStep_pos_lt data st hlt
        have hle1 : st1.position ≤ data.length := deflateFixedStep_pos_le data st hle
        have hfuel1 : data.length - st1.position ≤ fuel := by omega
        change (deflateFixedLoopFuel data fuel st1).position = data.length
        exact ih st1 hle1 hfuel1

def deflateFixedModel (data : List Nat) : List DeflateToken :=
  (deflateFixedLoopFuel data data.length
    ⟨0, deflateEmptyTable, deflateEmptyTable, []⟩).tokens

theorem deflateFixedModel_complete (data : List Nat) :
    (deflateFixedLoopFuel data data.length
      ⟨0, deflateEmptyTable, deflateEmptyTable, []⟩).position = data.length := by
  apply deflateFixedLoopFuel_complete
  · simp
  · simp

theorem deflateFixedModel_covers (data : List Nat) :
    ((deflateFixedModel data).map DeflateToken.size).sum = data.length := by
  unfold deflateFixedModel
  have h := deflateFixedLoopFuel_token_size data data.length
    ⟨0, deflateEmptyTable, deflateEmptyTable, []⟩
  have hpos := deflateFixedModel_complete data
  have hpos' : (deflateFixedLoopFuel data data.length
      ⟨0, deflateEmptyTable, deflateEmptyTable, []⟩).position = data.length := hpos
  simp only [List.map_nil, List.sum_nil, Nat.zero_add, Nat.sub_zero] at h
  rw [h, hpos']

theorem deflateFixedModel_append_prefix (data : List Nat) :
    ∃ tail, deflateFixedModel data = [] ++ tail := by
  exact ⟨deflateFixedModel data, by simp⟩

/-! ### LZW encoder linear-probe lookup/insertion and writer main loop (`lzw.x:322-410`) -/

def lzwFindCodeFuel (keys : List Nat) (vals : List (Option Nat))
    (key slot : Nat) : Nat → Option Nat
  | 0 => none
  | fuel + 1 =>
      match vals.getD slot none with
      | none => none
      | some v =>
          if keys.getD slot 0 = key then some v
          else lzwFindCodeFuel keys vals key (lzwProbeNext slot) fuel

theorem lzwFindCodeFuel_empty (keys : List Nat) (vals : List (Option Nat))
    (key slot fuel : Nat) (h : vals.getD slot none = none) :
    lzwFindCodeFuel keys vals key slot (fuel + 1) = none := by
  unfold lzwFindCodeFuel
  rw [h]

theorem lzwFindCodeFuel_found (keys : List Nat) (vals : List (Option Nat))
    (key slot fuel v : Nat) (hv : vals.getD slot none = some v)
    (hk : keys.getD slot 0 = key) :
    lzwFindCodeFuel keys vals key slot (fuel + 1) = some v := by
  unfold lzwFindCodeFuel
  rw [hv]
  simp only [hk]
  simp

theorem lzwFindCodeFuel_step (keys : List Nat) (vals : List (Option Nat))
    (key slot fuel v : Nat) (hv : vals.getD slot none = some v)
    (hk : keys.getD slot 0 ≠ key) :
    lzwFindCodeFuel keys vals key slot (fuel + 1) =
      lzwFindCodeFuel keys vals key (lzwProbeNext slot) fuel := by
  unfold lzwFindCodeFuel
  rw [hv]
  simp only [if_neg hk]
  cases fuel <;> rfl

theorem lzwFindCodeFuel_sound (keys : List Nat) (vals : List (Option Nat))
    (key slot fuel v : Nat) (hs : slot < 16384)
    (h : lzwFindCodeFuel keys vals key slot fuel = some v) :
    ∃ s, s < 16384 ∧ vals.getD s none = some v ∧ keys.getD s 0 = key := by
  induction fuel generalizing slot with
  | zero => simp [lzwFindCodeFuel] at h
  | succ fuel ih =>
      simp only [lzwFindCodeFuel] at h
      cases hv : vals.getD slot none with
      | none => rw [hv] at h; simp at h
      | some w =>
          rw [hv] at h
          dsimp only at h
          by_cases hk : keys.getD slot 0 = key
          · simp only [if_pos hk, Option.some.injEq] at h
            subst v
            exact ⟨slot, hs, hv, hk⟩
          · simp only [if_neg hk] at h
            exact ih (lzwProbeNext slot) (lzwProbeNext_lt slot) h

theorem lzwFindCodeFuel_sound_slot (keys : List Nat) (vals : List (Option Nat))
    (key slot fuel v : Nat) (hs : slot < 16384)
    (h : lzwFindCodeFuel keys vals key slot fuel = some v) :
    ∃ s, vals.getD s none = some v ∧ keys.getD s 0 = key := by
  obtain ⟨s, _, h1, h2⟩ := lzwFindCodeFuel_sound keys vals key slot fuel v hs h
  exact ⟨s, h1, h2⟩

theorem lzwFindCodeFuel_examples :
    lzwFindCodeFuel [1, 5] [some 3, some 7] 5 0 16384 = some 7 ∧
      lzwFindCodeFuel [1, 5] [some 3, none] 5 0 16384 = none ∧
      lzwFindCodeFuel [1, 5] [some 3, some 7] 5 1 16384 = some 7 := by decide

def lzwInsertCodeFuel (keys : List Nat) (vals : List (Option Nat))
    (key value slot : Nat) : Nat → List Nat × List (Option Nat)
  | 0 => (keys, vals)
  | fuel + 1 =>
      match vals.getD slot none with
      | none => (dynSetAt keys slot key, optSetAt vals slot (some value))
      | some _ => lzwInsertCodeFuel keys vals key value (lzwProbeNext slot) fuel

theorem lzwInsertCodeFuel_lengths (keys : List Nat) (vals : List (Option Nat))
    (key value slot fuel : Nat) :
    (lzwInsertCodeFuel keys vals key value slot fuel).1.length = keys.length ∧
      (lzwInsertCodeFuel keys vals key value slot fuel).2.length = vals.length := by
  induction fuel generalizing slot with
  | zero => exact ⟨rfl, rfl⟩
  | succ fuel ih =>
      simp only [lzwInsertCodeFuel]
      cases hv : vals.getD slot none with
      | none =>
          simp only [hv]
          exact ⟨dynSetAt_length keys slot key, optSetAt_length vals slot (some value)⟩
      | some w =>
          simp only [hv]
          exact ih (lzwProbeNext slot)

theorem lzwInsertCodeFuel_empty (keys : List Nat) (vals : List (Option Nat))
    (key value slot fuel : Nat) (hv : vals.getD slot none = none)
    (hk : slot < keys.length) (hvlen : slot < vals.length) :
    (lzwInsertCodeFuel keys vals key value slot (fuel + 1)).1.getD slot 0 = key ∧
      (lzwInsertCodeFuel keys vals key value slot (fuel + 1)).2.getD slot none =
        some value := by
  simp only [lzwInsertCodeFuel, hv]
  exact ⟨dynSetAt_getD_self keys slot key hk,
    optSetAt_getD_self vals slot (some value) hvlen⟩

theorem lzwInsertCodeFuel_some_or_unchanged (keys : List Nat) (vals : List (Option Nat))
    (key value slot fuel : Nat)
    (hk : keys.length = 16384) (hv : vals.length = 16384) (hs : slot < 16384) :
    lzwInsertCodeFuel keys vals key value slot fuel = (keys, vals) ∨
      ∃ s, (lzwInsertCodeFuel keys vals key value slot fuel).1.getD s 0 = key ∧
        (lzwInsertCodeFuel keys vals key value slot fuel).2.getD s none = some value := by
  induction fuel generalizing slot with
  | zero => exact Or.inl rfl
  | succ fuel ih =>
      simp only [lzwInsertCodeFuel]
      cases hg : vals.getD slot none with
      | none =>
          simp only [hg]
          refine Or.inr ⟨slot, ?_, ?_⟩
          · exact dynSetAt_getD_self keys slot key (by omega)
          · exact optSetAt_getD_self vals slot (some value) (by omega)
      | some w =>
          simp only [hg]
          have hnext : lzwProbeNext slot < 16384 := lzwProbeNext_lt slot
          rcases ih (lzwProbeNext slot) hnext with heq | hfound
          · exact Or.inl heq
          · exact Or.inr hfound

theorem lzwFindCodeFuel_inserted (keys : List Nat) (vals : List (Option Nat))
    (key value slot n : Nat) (hk : slot < keys.length) (hv : slot < vals.length)
    (hempty : vals.getD slot none = none) :
    lzwFindCodeFuel (dynSetAt keys slot key) (optSetAt vals slot (some value))
      key slot (n + 1) = some value := by
  apply lzwFindCodeFuel_found
  · exact optSetAt_getD_self vals slot (some value) hv
  · exact dynSetAt_getD_self keys slot key hk

structure LzwEncoderLoopState where
  keys : List Nat
  vals : List (Option Nat)
  nextCode : Nat
  width : Nat
  overflow : Nat
  code : Nat
  p : Nat
  out : List Nat
  buf : Nat
  bits : Nat
  deriving Repr

def lzwLoopEmit (order : Nat) (st : LzwEncoderLoopState)
    (value width : Nat) : LzwEncoderLoopState :=
  { st with
      out := (lzwEmitModel order st.out st.buf st.bits value width).1
      buf := (lzwEmitModel order st.out st.buf st.bits value width).2.1
      bits := (lzwEmitModel order st.out st.buf st.bits value width).2.2 }

theorem lzwLoopEmit_spec (order : Nat) (st : LzwEncoderLoopState)
    (value width : Nat) (hord : order = 0 ∨ order = 1)
    (hbuf : st.buf < 2 ^ st.bits) :
    (∃ tail, (lzwLoopEmit order st value width).out = st.out ++ tail) ∧
      (lzwLoopEmit order st value width).out.length =
        st.out.length + (st.bits + width) / 8 ∧
      (lzwLoopEmit order st value width).bits = (st.bits + width) % 8 ∧
      (lzwLoopEmit order st value width).buf <
        2 ^ (lzwLoopEmit order st value width).bits ∧
      (lzwLoopEmit order st value width).p = st.p ∧
      (lzwLoopEmit order st value width).code = st.code := by
  unfold lzwLoopEmit
  dsimp only
  have hspec := lzwEmitModel_spec order hord st.out st.buf st.bits value width hbuf
  have hpre := lzwEmitModel_prefix order hord st.out st.buf st.bits value width
  refine ⟨hpre, hspec.1, hspec.2.1, ?_, rfl, rfl⟩
  rw [hspec.2.1]
  exact hspec.2.2

def lzwLoopResetTable (litWidth : Nat) (order : Nat)
    (st : LzwEncoderLoopState) : LzwEncoderLoopState :=
  let clear := 1 <<< litWidth
  let e := lzwLoopEmit order st clear st.width
  { e with
      keys := List.replicate 16384 0
      vals := List.replicate 16384 none
      nextCode := clear + 1
      width := litWidth + 1
      overflow := clear <<< 1 }

theorem lzwLoopResetTable_spec (litWidth : Nat) (order : Nat)
    (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1)
    (hbuf : st.buf < 2 ^ st.bits) :
    (∃ tail, (lzwLoopResetTable litWidth order st).out = st.out ++ tail) ∧
      (lzwLoopResetTable litWidth order st).keys = List.replicate 16384 0 ∧
      (lzwLoopResetTable litWidth order st).vals = List.replicate 16384 none ∧
      (lzwLoopResetTable litWidth order st).nextCode = (1 <<< litWidth) + 1 ∧
      (lzwLoopResetTable litWidth order st).width = litWidth + 1 ∧
      (lzwLoopResetTable litWidth order st).overflow = (1 <<< litWidth) <<< 1 ∧
      (lzwLoopResetTable litWidth order st).buf <
        2 ^ (lzwLoopResetTable litWidth order st).bits ∧
      (lzwLoopResetTable litWidth order st).p = st.p ∧
      (lzwLoopResetTable litWidth order st).code = st.code := by
  unfold lzwLoopResetTable
  obtain ⟨⟨tail, hout⟩, _, hbits, hcanon, hp, hcode⟩ :=
    lzwLoopEmit_spec order st (1 <<< litWidth) st.width hord hbuf
  refine ⟨⟨tail, ?_⟩, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_⟩
  · simpa [lzwLoopEmit] using hout
  · simpa [lzwLoopEmit] using hcanon
  · simpa [lzwLoopEmit] using hp
  · simpa [lzwLoopEmit] using hcode

def lzwLoopIncHi (order litWidth : Nat)
    (st : LzwEncoderLoopState) : Bool × LzwEncoderLoopState :=
  let nc := st.nextCode + 1
  let st1 :=
    if nc = st.overflow then
      { st with nextCode := nc, width := st.width + 1, overflow := st.overflow <<< 1 }
    else { st with nextCode := nc }
  if nc = 4095 then
    (true, lzwLoopResetTable litWidth order st1)
  else (false, st1)

theorem lzwLoopIncHi_p (order litWidth : Nat) (st : LzwEncoderLoopState) :
    (lzwLoopIncHi order litWidth st).2.p = st.p := by
  unfold lzwLoopIncHi
  by_cases h : st.nextCode + 1 = 4095
  · rw [if_pos h]
    simp only [lzwLoopResetTable, lzwLoopEmit, lzwEmitModel]
    split <;> rfl
  · rw [if_neg h]
    split <;> rfl

theorem lzwLoopIncHi_nonreset (order litWidth : Nat) (st : LzwEncoderLoopState)
    (h : st.nextCode + 1 ≠ 4095) :
    (lzwLoopIncHi order litWidth st).1 = false ∧
      (lzwLoopIncHi order litWidth st).2.keys = st.keys ∧
      (lzwLoopIncHi order litWidth st).2.vals = st.vals ∧
      (lzwLoopIncHi order litWidth st).2.nextCode = st.nextCode + 1 ∧
      (lzwLoopIncHi order litWidth st).2.out = st.out ∧
      (lzwLoopIncHi order litWidth st).2.buf = st.buf ∧
      (lzwLoopIncHi order litWidth st).2.bits = st.bits ∧
      (lzwLoopIncHi order litWidth st).2.code = st.code ∧
      (lzwLoopIncHi order litWidth st).2.p = st.p := by
  unfold lzwLoopIncHi
  rw [if_neg h]
  dsimp only
  by_cases hover : st.nextCode + 1 = st.overflow
  · simp [hover]
  · simp [hover]

theorem lzwLoopIncHi_reset_iff (order litWidth : Nat) (st : LzwEncoderLoopState) :
    (lzwLoopIncHi order litWidth st).1 = true ↔ st.nextCode + 1 = 4095 := by
  unfold lzwLoopIncHi
  by_cases h : st.nextCode + 1 = 4095
  · simp [h]
  · simp [h]

theorem lzwLoopIncHi_reset (order litWidth : Nat) (st : LzwEncoderLoopState)
    (h : st.nextCode + 1 = 4095) :
    (lzwLoopIncHi order litWidth st).1 = true ∧
      (lzwLoopIncHi order litWidth st).2.keys = List.replicate 16384 0 ∧
      (lzwLoopIncHi order litWidth st).2.vals = List.replicate 16384 none ∧
      (lzwLoopIncHi order litWidth st).2.nextCode = (1 <<< litWidth) + 1 ∧
      (lzwLoopIncHi order litWidth st).2.width = litWidth + 1 ∧
      (lzwLoopIncHi order litWidth st).2.overflow = (1 <<< litWidth) <<< 1 := by
  unfold lzwLoopIncHi
  rw [if_pos h]
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem lzwLoopIncHi_reset_canon (order litWidth : Nat) (st : LzwEncoderLoopState)
    (h : st.nextCode + 1 = 4095) (hord : order = 0 ∨ order = 1)
    (hbuf : st.buf < 2 ^ st.bits) :
    (lzwLoopIncHi order litWidth st).2.buf <
      2 ^ (lzwLoopIncHi order litWidth st).2.bits := by
  unfold lzwLoopIncHi
  rw [if_pos h]
  dsimp only
  have hbuf' : (if st.nextCode + 1 = st.overflow then
      { st with nextCode := st.nextCode + 1, width := st.width + 1, overflow := st.overflow <<< 1 }
    else { st with nextCode := st.nextCode + 1 }).buf <
      2 ^ (if st.nextCode + 1 = st.overflow then
      { st with nextCode := st.nextCode + 1, width := st.width + 1, overflow := st.overflow <<< 1 }
    else { st with nextCode := st.nextCode + 1 }).bits := by
    split <;> exact hbuf
  exact (lzwLoopResetTable_spec litWidth order _ hord hbuf').2.2.2.2.2.2.1

theorem lzwLoopEmit_out_prefix (order : Nat) (st : LzwEncoderLoopState)
    (value width : Nat) (hord : order = 0 ∨ order = 1) :
    ∃ tail, (lzwLoopEmit order st value width).out = st.out ++ tail := by
  unfold lzwLoopEmit
  exact lzwEmitModel_prefix order hord st.out st.buf st.bits value width

theorem lzwLoopResetTable_out_prefix (litWidth order : Nat)
    (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1) :
    ∃ tail, (lzwLoopResetTable litWidth order st).out = st.out ++ tail := by
  unfold lzwLoopResetTable
  dsimp only
  exact lzwLoopEmit_out_prefix order st (1 <<< litWidth) st.width hord

theorem lzwLoopIncHi_out_prefix (order litWidth : Nat) (st : LzwEncoderLoopState)
    (hord : order = 0 ∨ order = 1) :
    ∃ tail, (lzwLoopIncHi order litWidth st).2.out = st.out ++ tail := by
  unfold lzwLoopIncHi
  by_cases h : st.nextCode + 1 = 4095
  · rw [if_pos h]
    dsimp only
    obtain ⟨tail, ht⟩ := lzwLoopResetTable_out_prefix litWidth order _ hord
    refine ⟨tail, ?_⟩
    rw [ht]
    split <;> rfl
  · rw [if_neg h]
    dsimp only
    split <;> exact ⟨[], by simp⟩

theorem lzwLoopIncHi_code (order litWidth : Nat) (st : LzwEncoderLoopState) :
    (lzwLoopIncHi order litWidth st).2.code = st.code := by
  unfold lzwLoopIncHi
  by_cases h : st.nextCode + 1 = 4095
  · rw [if_pos h]
    dsimp only
    unfold lzwLoopResetTable
    dsimp only
    split <;> rfl
  · rw [if_neg h]
    dsimp only
    split <;> rfl

def lzwLoopPreInc (order : Nat) (data : List Nat) (st : LzwEncoderLoopState) :
    LzwEncoderLoopState :=
  { lzwLoopEmit order st st.code st.width with
      code := getByte data st.p, p := st.p + 1 }

theorem lzwLoopPreInc_p (order : Nat) (data : List Nat) (st : LzwEncoderLoopState) :
    (lzwLoopPreInc order data st).p = st.p + 1 := rfl

theorem lzwLoopPreInc_code (order : Nat) (data : List Nat) (st : LzwEncoderLoopState) :
    (lzwLoopPreInc order data st).code = getByte data st.p := rfl

theorem lzwLoopPreInc_out_prefix (order : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1) :
    ∃ tail, (lzwLoopPreInc order data st).out = st.out ++ tail := by
  unfold lzwLoopPreInc
  exact lzwLoopEmit_out_prefix order st st.code st.width hord

theorem lzwLoopPreInc_canon (order : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1)
    (hbuf : st.buf < 2 ^ st.bits) :
    (lzwLoopPreInc order data st).buf < 2 ^ (lzwLoopPreInc order data st).bits := by
  unfold lzwLoopPreInc lzwLoopEmit
  dsimp only
  rw [(lzwEmitModel_spec order hord st.out st.buf st.bits st.code st.width hbuf).2.1]
  exact (lzwEmitModel_spec order hord st.out st.buf st.bits st.code st.width hbuf).2.2

theorem lzwLoopPreInc_table_lengths (order : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) (hk : st.keys.length = 16384)
    (hv : st.vals.length = 16384) :
    (lzwLoopPreInc order data st).keys.length = 16384 ∧
      (lzwLoopPreInc order data st).vals.length = 16384 := by
  unfold lzwLoopPreInc lzwLoopEmit
  dsimp only
  exact ⟨hk, hv⟩

def lzwLoopInsertAfter (key : Nat)
    (inc : Bool × LzwEncoderLoopState) : LzwEncoderLoopState :=
  if inc.1 then inc.2 else
    let ins := lzwInsertCodeFuel inc.2.keys inc.2.vals key inc.2.nextCode
      (lzwTableHash key) 16384
    { inc.2 with keys := ins.1, vals := ins.2 }

theorem lzwLoopInsertAfter_p (key : Nat) (inc : Bool × LzwEncoderLoopState) :
    (lzwLoopInsertAfter key inc).p = inc.2.p := by
  unfold lzwLoopInsertAfter
  cases inc.1 <;> simp

theorem lzwLoopInsertAfter_code (key : Nat) (inc : Bool × LzwEncoderLoopState) :
    (lzwLoopInsertAfter key inc).code = inc.2.code := by
  unfold lzwLoopInsertAfter
  cases inc.1 <;> simp

theorem lzwLoopInsertAfter_out_prefix (key : Nat) (inc : Bool × LzwEncoderLoopState) :
    ∃ tail, (lzwLoopInsertAfter key inc).out = inc.2.out ++ tail := by
  unfold lzwLoopInsertAfter
  cases inc.1 <;> simp

theorem lzwLoopInsertAfter_canon (key : Nat) (inc : Bool × LzwEncoderLoopState)
    (hbuf : inc.2.buf < 2 ^ inc.2.bits) :
    (lzwLoopInsertAfter key inc).buf < 2 ^ (lzwLoopInsertAfter key inc).bits := by
  unfold lzwLoopInsertAfter
  cases inc.1 <;> simp [hbuf]

theorem lzwLoopInsertAfter_table_lengths (key : Nat)
    (inc : Bool × LzwEncoderLoopState)
    (hk : inc.2.keys.length = 16384) (hv : inc.2.vals.length = 16384) :
    (lzwLoopInsertAfter key inc).keys.length = 16384 ∧
      (lzwLoopInsertAfter key inc).vals.length = 16384 := by
  unfold lzwLoopInsertAfter
  cases inc.1
  · simp only [Bool.false_eq_true, if_false]
    have hins := lzwInsertCodeFuel_lengths inc.2.keys inc.2.vals key
      inc.2.nextCode (lzwTableHash key) 16384
    rw [hins.1, hins.2]
    exact ⟨hk, hv⟩
  · simp [hk, hv]

def lzwLoopNotFoundStep (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) : LzwEncoderLoopState :=
  lzwLoopInsertAfter ((st.code <<< 8) ||| getByte data st.p)
    (lzwLoopIncHi order litWidth (lzwLoopPreInc order data st))

def lzwLoopStep (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) : LzwEncoderLoopState :=
  match lzwFindCodeFuel st.keys st.vals
      ((st.code <<< 8) ||| getByte data st.p)
      (lzwTableHash ((st.code <<< 8) ||| getByte data st.p)) 16384 with
  | some v => { st with code := v, p := st.p + 1 }
  | none => lzwLoopNotFoundStep order litWidth data st

theorem lzwLoopIncHi_canon (order litWidth : Nat) (st : LzwEncoderLoopState)
    (hord : order = 0 ∨ order = 1) (hbuf : st.buf < 2 ^ st.bits) :
    (lzwLoopIncHi order litWidth st).2.buf <
      2 ^ (lzwLoopIncHi order litWidth st).2.bits := by
  by_cases h : st.nextCode + 1 = 4095
  · exact lzwLoopIncHi_reset_canon order litWidth st h hord hbuf
  · rcases lzwLoopIncHi_nonreset order litWidth st h with
      ⟨_, _, _, _, _, hbufEq, hbitsEq, _, _⟩
    rw [hbufEq, hbitsEq]
    exact hbuf

theorem lzwLoopIncHi_table_lengths (order litWidth : Nat)
    (st : LzwEncoderLoopState) (hk : st.keys.length = 16384)
    (hv : st.vals.length = 16384) :
    (lzwLoopIncHi order litWidth st).2.keys.length = 16384 ∧
      (lzwLoopIncHi order litWidth st).2.vals.length = 16384 := by
  by_cases h : st.nextCode + 1 = 4095
  · rcases lzwLoopIncHi_reset order litWidth st h with
      ⟨_, hk', hv', _, _, _⟩
    rw [hk', hv']
    exact ⟨by simp, by simp⟩
  · rcases lzwLoopIncHi_nonreset order litWidth st h with
      ⟨_, hk', hv', _, _, _, _, _, _⟩
    rw [hk', hv']
    exact ⟨hk, hv⟩

theorem lzwLoopStep_p (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) :
    (lzwLoopStep order litWidth data st).p = st.p + 1 := by
  unfold lzwLoopStep
  cases hf : lzwFindCodeFuel st.keys st.vals
      ((st.code <<< 8) ||| getByte data st.p)
      (lzwTableHash ((st.code <<< 8) ||| getByte data st.p)) 16384 with
  | some v => simp [hf]
  | none =>
      simp only [hf]
      unfold lzwLoopNotFoundStep
      rw [lzwLoopInsertAfter_p, lzwLoopIncHi_p]
      exact lzwLoopPreInc_p order data st

theorem lzwLoopStep_found (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) (v : Nat)
    (hf : lzwFindCodeFuel st.keys st.vals
      ((st.code <<< 8) ||| getByte data st.p)
      (lzwTableHash ((st.code <<< 8) ||| getByte data st.p)) 16384 = some v) :
    (lzwLoopStep order litWidth data st).code = v ∧
      (lzwLoopStep order litWidth data st).p = st.p + 1 := by
  unfold lzwLoopStep
  simp [hf]

theorem lzwLoopStep_out_prefix (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1) :
    ∃ tail, (lzwLoopStep order litWidth data st).out = st.out ++ tail := by
  unfold lzwLoopStep
  cases hf : lzwFindCodeFuel st.keys st.vals
      ((st.code <<< 8) ||| getByte data st.p)
      (lzwTableHash ((st.code <<< 8) ||| getByte data st.p)) 16384 with
  | some v => exact ⟨[], by simp [hf]⟩
  | none =>
      simp only [hf]
      unfold lzwLoopNotFoundStep
      obtain ⟨t0, h0⟩ := lzwLoopPreInc_out_prefix order data st hord
      obtain ⟨t1, h1⟩ := lzwLoopIncHi_out_prefix order litWidth
        (lzwLoopPreInc order data st) hord
      obtain ⟨t2, h2⟩ := lzwLoopInsertAfter_out_prefix _ _
      refine ⟨t0 ++ t1 ++ t2, ?_⟩
      rw [h2, h1, h0]
      simp only [List.append_assoc]

theorem lzwLoopStep_canon (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1)
    (hbuf : st.buf < 2 ^ st.bits) :
    (lzwLoopStep order litWidth data st).buf <
      2 ^ (lzwLoopStep order litWidth data st).bits := by
  unfold lzwLoopStep
  cases hf : lzwFindCodeFuel st.keys st.vals
      ((st.code <<< 8) ||| getByte data st.p)
      (lzwTableHash ((st.code <<< 8) ||| getByte data st.p)) 16384 with
  | some v => simp [hf, hbuf]
  | none =>
      simp only [hf]
      unfold lzwLoopNotFoundStep
      have hpre := lzwLoopPreInc_canon order data st hord hbuf
      have hinc := lzwLoopIncHi_canon order litWidth (lzwLoopPreInc order data st)
        hord hpre
      exact lzwLoopInsertAfter_canon _ _ hinc

theorem lzwLoopStep_table_lengths (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState) (hk : st.keys.length = 16384)
    (hv : st.vals.length = 16384) :
    (lzwLoopStep order litWidth data st).keys.length = 16384 ∧
      (lzwLoopStep order litWidth data st).vals.length = 16384 := by
  unfold lzwLoopStep
  cases hf : lzwFindCodeFuel st.keys st.vals
      ((st.code <<< 8) ||| getByte data st.p)
      (lzwTableHash ((st.code <<< 8) ||| getByte data st.p)) 16384 with
  | some v => simpa [hf, hk, hv]
  | none =>
      simp only [hf]
      unfold lzwLoopNotFoundStep
      have hpre := lzwLoopPreInc_table_lengths order data st hk hv
      have hinc := lzwLoopIncHi_table_lengths order litWidth
        (lzwLoopPreInc order data st) hpre.1 hpre.2
      exact lzwLoopInsertAfter_table_lengths _ _ hinc.1 hinc.2

theorem lzwLoopStep_notfound_code (order litWidth : Nat) (data : List Nat)
    (st : LzwEncoderLoopState)
    (hf : lzwFindCodeFuel st.keys st.vals
      ((st.code <<< 8) ||| getByte data st.p)
      (lzwTableHash ((st.code <<< 8) ||| getByte data st.p)) 16384 = none) :
    (lzwLoopStep order litWidth data st).code = getByte data st.p := by
  unfold lzwLoopStep
  simp only [hf]
  unfold lzwLoopNotFoundStep
  rw [lzwLoopInsertAfter_code, lzwLoopIncHi_code]
  exact lzwLoopPreInc_code order data st

def lzwLoopFuel (order litWidth : Nat) (data : List Nat) :
    Nat → LzwEncoderLoopState → LzwEncoderLoopState
  | 0, st => st
  | fuel + 1, st =>
      if st.p < data.length then
        lzwLoopFuel order litWidth data fuel (lzwLoopStep order litWidth data st)
      else st

theorem lzwLoopFuel_p (order litWidth : Nat) (data : List Nat) (fuel : Nat)
    (st : LzwEncoderLoopState) (h : st.p ≤ data.length) :
    (lzwLoopFuel order litWidth data fuel st).p =
      Nat.min (st.p + fuel) data.length := by
  induction fuel generalizing st with
  | zero =>
      simp only [lzwLoopFuel]
      rw [show st.p + 0 = st.p by omega]
      exact (Nat.min_eq_left h).symm
  | succ fuel ih =>
      unfold lzwLoopFuel
      by_cases hlt : st.p < data.length
      · rw [if_pos hlt]
        have hp1 : (lzwLoopStep order litWidth data st).p = st.p + 1 :=
          lzwLoopStep_p order litWidth data st
        have hle1 : (lzwLoopStep order litWidth data st).p ≤ data.length := by omega
        have hrec := ih (lzwLoopStep order litWidth data st) hle1
        rw [hrec]
        have hs : (lzwLoopStep order litWidth data st).p + fuel =
            st.p + (fuel + 1) := by omega
        rw [hs]
      · rw [if_neg hlt]
        have heq : st.p = data.length := by omega
        rw [heq]
        have hmin : Nat.min (data.length + (fuel + 1)) data.length = data.length :=
          Nat.min_eq_right (by omega)
        rw [hmin]

theorem lzwLoopFuel_out_prefix (order litWidth : Nat) (data : List Nat)
    (fuel : Nat) (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1) :
    ∃ tail, (lzwLoopFuel order litWidth data fuel st).out = st.out ++ tail := by
  induction fuel generalizing st with
  | zero => exact ⟨[], by simp [lzwLoopFuel]⟩
  | succ fuel ih =>
      unfold lzwLoopFuel
      by_cases hlt : st.p < data.length
      · rw [if_pos hlt]
        obtain ⟨t1, h1⟩ := lzwLoopStep_out_prefix order litWidth data st hord
        obtain ⟨t2, h2⟩ := ih (lzwLoopStep order litWidth data st)
        refine ⟨t1 ++ t2, ?_⟩
        rw [h2, h1, List.append_assoc]
      · rw [if_neg hlt]
        exact ⟨[], by simp⟩

theorem lzwLoopFuel_canon (order litWidth : Nat) (data : List Nat)
    (fuel : Nat) (st : LzwEncoderLoopState) (hord : order = 0 ∨ order = 1)
    (hbuf : st.buf < 2 ^ st.bits) :
    (lzwLoopFuel order litWidth data fuel st).buf <
      2 ^ (lzwLoopFuel order litWidth data fuel st).bits := by
  induction fuel generalizing st with
  | zero => exact hbuf
  | succ fuel ih =>
      unfold lzwLoopFuel
      by_cases hlt : st.p < data.length
      · rw [if_pos hlt]
        exact ih (lzwLoopStep order litWidth data st)
          (lzwLoopStep_canon order litWidth data st hord hbuf)
      · rw [if_neg hlt]
        exact hbuf

theorem lzwLoopFuel_table_lengths (order litWidth : Nat) (data : List Nat)
    (fuel : Nat) (st : LzwEncoderLoopState)
    (hk : st.keys.length = 16384) (hv : st.vals.length = 16384) :
    (lzwLoopFuel order litWidth data fuel st).keys.length = 16384 ∧
      (lzwLoopFuel order litWidth data fuel st).vals.length = 16384 := by
  induction fuel generalizing st with
  | zero => exact ⟨hk, hv⟩
  | succ fuel ih =>
      unfold lzwLoopFuel
      by_cases hlt : st.p < data.length
      · rw [if_pos hlt]
        obtain ⟨hk1, hv1⟩ := lzwLoopStep_table_lengths order litWidth data st hk hv
        exact ih (lzwLoopStep order litWidth data st) hk1 hv1
      · rw [if_neg hlt]
        exact ⟨hk, hv⟩

theorem oneShiftLeft_le_256 (litWidth : Nat) (h : litWidth ≤ 8) :
    (1 <<< litWidth) ≤ 256 := by
  rw [Nat.shiftLeft_eq, Nat.one_mul]
  have hp := Nat.pow_le_pow_right (by decide : 0 < 2) h
  have e : (2 : Nat) ^ 8 = 256 := by decide
  rwa [e] at hp

def lzwEncoderStartState (order litWidth : Nat) (firstByte : Nat) :
    LzwEncoderLoopState :=
  let clear := 1 <<< litWidth
  let base : LzwEncoderLoopState :=
    { keys := List.replicate 16384 0
      vals := List.replicate 16384 none
      nextCode := clear + 1
      width := litWidth + 1
      overflow := clear <<< 1
      code := 0
      p := 1
      out := []
      buf := 0
      bits := 0 }
  let e := lzwLoopEmit order base clear (litWidth + 1)
  { e with code := firstByte &&& 255 }

theorem lzwEncoderStartState_p (order litWidth firstByte : Nat) :
    (lzwEncoderStartState order litWidth firstByte).p = 1 := by
  unfold lzwEncoderStartState lzwLoopEmit
  rfl

theorem lzwEncoderStartState_code (order litWidth firstByte : Nat) :
    (lzwEncoderStartState order litWidth firstByte).code = firstByte &&& 255 := by
  unfold lzwEncoderStartState
  rfl

theorem lzwEncoderStartState_table_lengths (order litWidth firstByte : Nat) :
    (lzwEncoderStartState order litWidth firstByte).keys.length = 16384 ∧
      (lzwEncoderStartState order litWidth firstByte).vals.length = 16384 := by
  unfold lzwEncoderStartState lzwLoopEmit
  exact ⟨by simp, by simp⟩

theorem lzwEncoderStartState_nextCode_lt (order litWidth firstByte : Nat)
    (h : litWidth ≤ 8) :
    (lzwEncoderStartState order litWidth firstByte).nextCode < 4095 := by
  unfold lzwEncoderStartState lzwLoopEmit
  dsimp only
  have hle := oneShiftLeft_le_256 litWidth h
  omega

theorem lzwEncoderStartState_canon (order litWidth firstByte : Nat)
    (hord : order = 0 ∨ order = 1) :
    (lzwEncoderStartState order litWidth firstByte).buf <
      2 ^ (lzwEncoderStartState order litWidth firstByte).bits := by
  unfold lzwEncoderStartState lzwLoopEmit
  dsimp only
  have hbase : (0 : Nat) < 2 ^ 0 := by decide
  have hspec := lzwEmitModel_spec order hord [] 0 0 (1 <<< litWidth)
    (litWidth + 1) hbase
  rw [hspec.2.1]
  exact hspec.2.2

def lzwWriterMainModel (order litWidth : Nat) (data : List Nat) :
    LzwEncoderLoopState :=
  lzwLoopFuel order litWidth data (data.length - 1)
    (lzwEncoderStartState order litWidth (getByte data 0))

theorem lzwWriterMainModel_p (order litWidth : Nat) (data : List Nat)
    (hpos : 1 ≤ data.length) :
    (lzwWriterMainModel order litWidth data).p = data.length := by
  unfold lzwWriterMainModel
  have hp := lzwEncoderStartState_p order litWidth (getByte data 0)
  rw [lzwLoopFuel_p order litWidth data (data.length - 1) _
    (by rw [hp]; omega)]
  rw [hp]
  have hsum : 1 + (data.length - 1) = data.length := by omega
  rw [hsum]
  exact Nat.min_self _

theorem lzwWriterMainModel_canon (order litWidth : Nat) (data : List Nat)
    (hord : order = 0 ∨ order = 1) :
    (lzwWriterMainModel order litWidth data).buf <
      2 ^ (lzwWriterMainModel order litWidth data).bits := by
  unfold lzwWriterMainModel
  exact lzwLoopFuel_canon order litWidth data (data.length - 1) _ hord
    (lzwEncoderStartState_canon order litWidth _ hord)

theorem lzwWriterMainModel_table_lengths (order litWidth : Nat) (data : List Nat) :
    (lzwWriterMainModel order litWidth data).keys.length = 16384 ∧
      (lzwWriterMainModel order litWidth data).vals.length = 16384 := by
  unfold lzwWriterMainModel
  have h := lzwEncoderStartState_table_lengths order litWidth (getByte data 0)
  exact lzwLoopFuel_table_lengths order litWidth data (data.length - 1) _ h.1 h.2

theorem lzwWriterMainModel_out_prefix (order litWidth : Nat) (data : List Nat)
    (hord : order = 0 ∨ order = 1) :
    ∃ tail, (lzwWriterMainModel order litWidth data).out =
      (lzwEncoderStartState order litWidth (getByte data 0)).out ++ tail := by
  unfold lzwWriterMainModel
  exact lzwLoopFuel_out_prefix order litWidth data (data.length - 1) _ hord

/-! ### TAR field-level header readback/roundtrip and PAX merge (`tar.x:243-470`) -/

def tarHeaderTailFull (format : Nat) (name : List Nat) (atime ctime : Nat) :
    List Nat :=
  if format = 3 then
    tarPutOctalModel 12 atime ++ tarPutOctalModel 12 ctime ++ List.replicate 143 0
  else if format = 4 ∧ tarUstarSplitModel name ≥ 0 then
    tarHeaderPrefixField format name ++ List.replicate 12 0
  else List.replicate 167 0

theorem tarHeaderTailFull_length (format : Nat) (name : List Nat)
    (atime ctime : Nat) :
    (tarHeaderTailFull format name atime ctime).length = 167 := by
  unfold tarHeaderTailFull
  by_cases h3 : format = 3
  · simp [h3, tarPutOctalModel_length]
  · simp only [h3, if_false]
    split
    · simp [tarHeaderPrefixField_length]
    · simp

def tarHeaderRawBlockFull (format : Nat) (typeflag : Nat) (name link : List Nat)
    (mode uid gid size mtime atime ctime : Nat) (uname gname : List Nat)
    (devMajor devMinor : Nat) : List Nat :=
  tarHeaderNameField format name ++
  tarPutOctalModel 8 mode ++ tarPutOctalModel 8 uid ++ tarPutOctalModel 8 gid ++
  tarPutOctalModel 12 size ++ tarPutOctalModel 12 mtime ++
  List.replicate 8 32 ++ [tarPromoteTypeflag typeflag name] ++
  tarPutStringModel 100 link ++
  (if format = 3 then
    tarPutStringModel 6 [117, 115, 116, 97, 114, 32] ++
      tarPutStringModel 2 [32, 0]
   else
    tarPutStringModel 6 [117, 115, 116, 97, 114, 0] ++
      tarPutStringModel 2 [48, 48]) ++
  tarPutStringModel 32 uname ++ tarPutStringModel 32 gname ++
  tarPutOctalModel 8 devMajor ++ tarPutOctalModel 8 devMinor ++
  tarHeaderTailFull format name atime ctime

theorem tarHeaderRawBlockFull_length (format : Nat) (typeflag : Nat)
    (name link : List Nat) (mode uid gid size mtime atime ctime : Nat)
    (uname gname : List Nat) (devMajor devMinor : Nat) :
    (tarHeaderRawBlockFull format typeflag name link mode uid gid size mtime
      atime ctime uname gname devMajor devMinor).length = 512 := by
  unfold tarHeaderRawBlockFull
  simp only [List.length_append, tarHeaderNameField_length,
    tarPutOctalModel_length, tarPutStringModel_length, tarHeaderTailFull_length,
    List.length_replicate, List.length_cons, List.length_nil]
  by_cases h3 : format = 3
  · simp [h3, tarPutStringModel_length]
  · simp [h3, tarPutStringModel_length]

def tarHeaderBlockFull (format : Nat) (typeflag : Nat) (name link : List Nat)
    (mode uid gid size mtime atime ctime : Nat) (uname gname : List Nat)
    (devMajor devMinor : Nat) : List Nat :=
  let raw := tarHeaderRawBlockFull format typeflag name link mode uid gid size mtime
    atime ctime uname gname devMajor devMinor
  sliceRange raw 0 148 ++ tarChecksumField (tarHeaderChecksum raw) ++
    sliceRange raw 156 512

theorem tarHeaderBlockFull_length (format : Nat) (typeflag : Nat)
    (name link : List Nat) (mode uid gid size mtime atime ctime : Nat)
    (uname gname : List Nat) (devMajor devMinor : Nat) :
    (tarHeaderBlockFull format typeflag name link mode uid gid size mtime
      atime ctime uname gname devMajor devMinor).length = 512 := by
  unfold tarHeaderBlockFull
  let raw := tarHeaderRawBlockFull format typeflag name link mode uid gid size mtime
    atime ctime uname gname devMajor devMinor
  have hraw : raw.length = 512 := tarHeaderRawBlockFull_length format typeflag
    name link mode uid gid size mtime atime ctime uname gname devMajor devMinor
  have hsum : tarHeaderChecksum raw ≤ 130560 := tarHeaderChecksum_le_numeric raw
  have hpow : 130560 < 8 ^ 6 := by decide
  have hdig : (tarOctalDigits (tarHeaderChecksum raw)).length ≤ 6 :=
    tarOctalDigits_length_le (tarHeaderChecksum raw) 6 (by omega) (by decide)
  have hcs := tarChecksumField_length (tarHeaderChecksum raw) hdig
  simp only [List.length_append]
  rw [sliceRange_length_of_le raw 0 148 (by omega),
      sliceRange_length_of_le raw 156 512 (by omega), hcs]

theorem listDrop_length_append (xs ys : List Nat) :
    (xs ++ ys).drop xs.length = ys := by
  induction xs with
  | nil => rfl
  | cons a as ih => simp [ih]

theorem tarFieldChars_concat_left (pre rest : List Nat) (width : Nat) :
    tarFieldChars (pre ++ rest) pre.length width = tarFieldChars rest 0 width := by
  unfold tarFieldChars
  rw [listDrop_length_append]
  simp

theorem tarFieldChars_putString_concat (pre post text : List Nat) (width : Nat)
    (hnozero : ∀ b ∈ text, b ≠ 0) :
    tarFieldChars (pre ++ tarPutStringModel width text ++ post) pre.length width =
      text.take width := by
  rw [List.append_assoc, tarFieldChars_concat_left]
  unfold tarFieldChars
  rw [List.drop_zero]
  have hlen : (tarPutStringModel width text).length = width :=
    tarPutStringModel_length width text
  have htake : (tarPutStringModel width text ++ post).take width =
      tarPutStringModel width text := by
    rw [List.take_append_of_le_length (by omega)]
    exact List.take_of_length_le (by omega)
  rw [htake]
  have h := tarFieldChars_putString width text hnozero
  unfold tarFieldChars at h
  rw [List.drop_zero] at h
  rw [List.take_of_length_le (by omega : (tarPutStringModel width text).length ≤ width)] at h
  exact h

theorem tarFieldChars_putString_concat_example :
    tarFieldChars ([1, 2] ++ tarPutStringModel 4 [65, 66] ++ [9]) 2 4 =
      [65, 66] := by decide

def tarFieldExampleName : List Nat := [100, 105, 114, 47, 102, 105, 108, 101]
def tarFieldExampleBlock : List Nat :=
  tarHeaderBlockFull 4 48 tarFieldExampleName [] 420 1000 1000 123
    1700000000 0 0 [117] [103] 1 2

theorem tarFieldExampleBlock_fields :
    tarFieldExampleBlock.length = 512 ∧
      tarFieldChars tarFieldExampleBlock 0 100 = tarFieldExampleName ∧
      tarFieldChars tarFieldExampleBlock 157 100 = [] ∧
      tarFieldChars tarFieldExampleBlock 257 6 = [117, 115, 116, 97, 114] ∧
      tarFieldChars tarFieldExampleBlock 265 32 = [117] ∧
      tarFieldChars tarFieldExampleBlock 297 32 = [103] ∧
      tarParseNumberModel tarFieldExampleBlock 100 8 = some 420 ∧
      tarParseNumberModel tarFieldExampleBlock 108 8 = some 1000 ∧
      tarParseNumberModel tarFieldExampleBlock 116 8 = some 1000 ∧
      tarParseNumberModel tarFieldExampleBlock 124 12 = some 123 ∧
      tarParseNumberModel tarFieldExampleBlock 136 12 = some 1700000000 ∧
      tarParseNumberModel tarFieldExampleBlock 329 8 = some 1 ∧
      tarParseNumberModel tarFieldExampleBlock 337 8 = some 2 ∧
      tarDetectFormat (tarFieldChars tarFieldExampleBlock 257 6) = 4 ∧
      tarPromoteTypeflag 48 tarFieldExampleName = 48 := by decide

def tarPaxKeyPath : List Nat := [112, 97, 116, 104]
def tarPaxKeyLinkpath : List Nat := [108, 105, 110, 107, 112, 97, 116, 104]
def tarPaxKeyUname : List Nat := [117, 110, 97, 109, 101]
def tarPaxKeyGname : List Nat := [103, 110, 97, 109, 101]
def tarPaxKeySize : List Nat := [115, 105, 122, 101]
def tarPaxKeyUid : List Nat := [117, 105, 100]
def tarPaxKeyGid : List Nat := [103, 105, 100]
def tarPaxKeyMtime : List Nat := [109, 116, 105, 109, 101]
def tarPaxKeyAtime : List Nat := [97, 116, 105, 109, 101]
def tarPaxKeyCtime : List Nat := [99, 116, 105, 109, 101]
def tarPaxXattrPrefix : List Nat :=
  [83, 67, 72, 73, 76, 89, 46, 120, 97, 116, 116, 114, 46]

def tarPaxStartsWith (pre key : List Nat) : Bool :=
  decide (key.take pre.length = pre)

theorem tarPaxXattrPrefix_length : tarPaxXattrPrefix.length = 13 := by decide

structure TarPaxHeaderModel where
  name : List Nat
  linkname : List Nat
  uname : List Nat
  gname : List Nat
  size : Nat
  uid : Nat
  gid : Nat
  modTime : List Nat
  accessTime : List Nat
  changeTime : List Nat
  xattrs : List (List Nat × List Nat)
  deriving DecidableEq, Repr

def TarPaxHeaderModel.empty : TarPaxHeaderModel :=
  { name := [], linkname := [], uname := [], gname := [],
    size := 0, uid := 0, gid := 0,
    modTime := [], accessTime := [], changeTime := [], xattrs := [] }

def tarPaxApply (st : TarPaxHeaderModel) (key value : List Nat) :
    Option TarPaxHeaderModel :=
  if value = [] then some st
  else if key = tarPaxKeyPath then some { st with name := value }
  else if key = tarPaxKeyLinkpath then some { st with linkname := value }
  else if key = tarPaxKeyUname then some { st with uname := value }
  else if key = tarPaxKeyGname then some { st with gname := value }
  else if key = tarPaxKeySize then
    match tarParseDec value with
    | some n => some { st with size := n }
    | none => none
  else if key = tarPaxKeyUid then
    match tarParseDec value with
    | some n => some { st with uid := n }
    | none => none
  else if key = tarPaxKeyGid then
    match tarParseDec value with
    | some n => some { st with gid := n }
    | none => none
  else if key = tarPaxKeyMtime then some { st with modTime := value }
  else if key = tarPaxKeyAtime then some { st with accessTime := value }
  else if key = tarPaxKeyCtime then some { st with changeTime := value }
  else if tarPaxStartsWith tarPaxXattrPrefix key then
    some { st with xattrs := st.xattrs ++ [(key.drop 13, value)] }
  else some st

def tarPaxMergeList (st : TarPaxHeaderModel) :
    List (List Nat × List Nat) → Option TarPaxHeaderModel
  | [] => some st
  | (key, value) :: rest =>
      match tarPaxApply st key value with
      | none => none
      | some st' => tarPaxMergeList st' rest

theorem tarPaxApply_empty_value (st : TarPaxHeaderModel) (key : List Nat) :
    tarPaxApply st key [] = some st := by
  simp [tarPaxApply]

theorem tarPaxApply_path (st : TarPaxHeaderModel) (value : List Nat)
    (hv : value ≠ []) :
    tarPaxApply st tarPaxKeyPath value = some { st with name := value } := by
  simp [tarPaxApply, tarPaxKeyPath, hv]

theorem tarPaxApply_linkpath (st : TarPaxHeaderModel) (value : List Nat)
    (hv : value ≠ []) :
    tarPaxApply st tarPaxKeyLinkpath value =
      some { st with linkname := value } := by
  simp [tarPaxApply, tarPaxKeyPath, tarPaxKeyLinkpath, hv]

theorem tarPaxApply_size_example :
    tarPaxApply TarPaxHeaderModel.empty tarPaxKeySize [49, 50, 51] =
      some { TarPaxHeaderModel.empty with size := 123 } ∧
    tarPaxApply TarPaxHeaderModel.empty tarPaxKeySize [45, 49] = none ∧
    tarPaxApply TarPaxHeaderModel.empty tarPaxKeySize [65] = none := by decide

theorem tarPaxApply_xattr_example :
    let key := tarPaxXattrPrefix ++ [97]
    tarPaxApply TarPaxHeaderModel.empty key [118] =
      some { TarPaxHeaderModel.empty with xattrs := [([97], [118])] } := by decide

theorem tarPaxMergeList_nil (st : TarPaxHeaderModel) :
    tarPaxMergeList st [] = some st := rfl

theorem tarPaxMergeList_empty_values (st : TarPaxHeaderModel)
    (rs : List (List Nat × List Nat))
    (h : ∀ r ∈ rs, r.2 = []) :
    tarPaxMergeList st rs = some st := by
  induction rs generalizing st with
  | nil => rfl
  | cons r rest ih =>
      rcases r with ⟨k, v⟩
      have hv : v = [] := h (k, v) (by simp)
      have hrest : ∀ r' ∈ rest, r'.2 = [] := by
        intro r' hr'; exact h r' (by simp [hr'])
      simp [tarPaxMergeList, hv, tarPaxApply_empty_value, ih st hrest]

theorem tarPaxMergeList_last_wins (st : TarPaxHeaderModel)
    (a b : List Nat) (ha : a ≠ []) (hb : b ≠ []) :
    tarPaxMergeList st [(tarPaxKeyPath, a), (tarPaxKeyPath, b)] =
      some { st with name := b } := by
  unfold tarPaxMergeList
  rw [tarPaxApply_path st a ha]
  dsimp only
  unfold tarPaxMergeList
  rw [tarPaxApply_path { st with name := a } b hb]
  dsimp only
  rfl

theorem tarPaxMergeList_append (st : TarPaxHeaderModel)
    (rs1 rs2 : List (List Nat × List Nat)) :
    tarPaxMergeList st (rs1 ++ rs2) =
      match tarPaxMergeList st rs1 with
      | none => none
      | some st' => tarPaxMergeList st' rs2 := by
  induction rs1 generalizing st with
  | nil => simp [tarPaxMergeList]
  | cons r rest ih =>
      rcases r with ⟨key, value⟩
      simp only [List.cons_append, tarPaxMergeList]
      cases h : tarPaxApply st key value with
      | none => simp
      | some st' => simp [ih st']

theorem tarPaxReaderCombine_append (global pending : List (List Nat × List Nat))
    (st : TarPaxHeaderModel) :
    tarPaxMergeList st (global ++ pending) =
      match tarPaxMergeList st global with
      | none => none
      | some st' => tarPaxMergeList st' pending :=
  tarPaxMergeList_append st global pending

/-! ## Wave-5 ZIP field-level parsing and archive reader assembly (`zip.x`) -/

theorem zipTextModel_eq_slice (data : List Nat) (offset length : Nat)
    (h : offset + length ≤ data.length) :
    zipTextModel data offset length = sliceRange data offset (offset + length) := by
  unfold zipTextModel
  rw [if_pos h]

theorem zipTextModel_length_of_le (data : List Nat) (offset length : Nat)
    (h : offset + length ≤ data.length) :
    (zipTextModel data offset length).length = length := by
  rw [zipTextModel_eq_slice data offset length h]
  rw [sliceRange_length_of_le data offset (offset + length) h]
  omega

/-- Field-level values decoded by `zip_parse_file` (`zip.x:137-189`). -/
structure ZipCentralEntryModel where
  creatorVersion : Nat
  readerVersion : Nat
  flags : Nat
  method : Nat
  modTime : Nat
  modDate : Nat
  crc : Nat
  compSize : Nat
  uncompSize : Nat
  nameLen : Nat
  extraLen : Nat
  commentLen : Nat
  diskStart : Nat
  externalAttrs : Nat
  localOffset : Nat
  localNameLen : Nat
  localExtraLen : Nat
  dataOffset : Nat
  name : List Nat
  extra : List Nat
  comment : List Nat
  block : List Nat
  nonUtf8 : Bool
  deriving DecidableEq, Repr

def zipParseCentralModel (data : List Nat) (entryOffset : Nat) :
    Option ZipCentralEntryModel :=
  if zipParseFileAccepted data entryOffset then
    let creatorVersion := zipU16 data (entryOffset + 4)
    let readerVersion := zipU16 data (entryOffset + 6)
    let flags := zipU16 data (entryOffset + 8)
    let method := zipU16 data (entryOffset + 10)
    let modTime := zipU16 data (entryOffset + 12)
    let modDate := zipU16 data (entryOffset + 14)
    let crc := zipU32 data (entryOffset + 16)
    let compSize := zipU32 data (entryOffset + 20)
    let uncompSize := zipU32 data (entryOffset + 24)
    let nameLen := zipU16 data (entryOffset + 28)
    let extraLen := zipU16 data (entryOffset + 30)
    let commentLen := zipU16 data (entryOffset + 32)
    let diskStart := zipU16 data (entryOffset + 34)
    let externalAttrs := zipU32 data (entryOffset + 38)
    let localOffset := zipU32 data (entryOffset + 42)
    let nameOffset := entryOffset + 46
    let extraOffset := nameOffset + nameLen
    let commentOffset := extraOffset + extraLen
    let name := zipTextModel data nameOffset nameLen
    let extra :=
      if extraLen > 0 then sliceRange data extraOffset (extraOffset + extraLen) else []
    let comment := zipTextModel data commentOffset commentLen
    let localNameLen := zipU16 data (localOffset + 26)
    let localExtraLen := zipU16 data (localOffset + 28)
    let dataOffset := localOffset + 30 + localNameLen + localExtraLen
    let block := sliceRange data dataOffset (dataOffset + compSize)
    some {
      creatorVersion := creatorVersion, readerVersion := readerVersion,
      flags := flags, method := method, modTime := modTime, modDate := modDate,
      crc := crc, compSize := compSize, uncompSize := uncompSize,
      nameLen := nameLen, extraLen := extraLen, commentLen := commentLen,
      diskStart := diskStart, externalAttrs := externalAttrs,
      localOffset := localOffset, localNameLen := localNameLen,
      localExtraLen := localExtraLen, dataOffset := dataOffset,
      name := name, extra := extra, comment := comment, block := block,
      nonUtf8 := decide ((flags &&& 2048) = 0) }
  else none

theorem zipParseFileAccepted_spec (data : List Nat) (off : Nat)
    (h : zipParseFileAccepted data off = true) :
    off + 46 ≤ data.length ∧
      zipU32 data off = 0x02014b50 ∧
      off + 46 + zipU16 data (off + 28) + zipU16 data (off + 30) +
          zipU16 data (off + 32) ≤ data.length ∧
      zipU32 data (off + 42) + 30 ≤ data.length ∧
      zipU32 data (zipU32 data (off + 42)) = 0x04034b50 ∧
      zipU32 data (off + 42) + 30 +
          zipU16 data (zipU32 data (off + 42) + 26) +
          zipU16 data (zipU32 data (off + 42) + 28) +
          zipU32 data (off + 20) ≤ data.length := by
  unfold zipParseFileAccepted at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  rcases h with ⟨⟨h1, h2⟩, ⟨⟨h3, h4⟩, h5⟩, h6⟩
  exact ⟨h1, h2, h3, h4, h5, h6⟩

theorem zipParseCentralModel_some_of_accepted (data : List Nat) (off : Nat)
    (h : zipParseFileAccepted data off = true) :
    ∃ e, zipParseCentralModel data off = some e := by
  unfold zipParseCentralModel
  rw [if_pos h]
  exact ⟨_, rfl⟩

theorem zipParseCentralModel_eq_none_of_false (data : List Nat) (off : Nat)
    (h : zipParseFileAccepted data off = false) :
    zipParseCentralModel data off = none := by
  unfold zipParseCentralModel
  rw [if_neg (by simp [h])]

theorem zipParseCentralModel_some_accept (data : List Nat) (off : Nat)
    (e : ZipCentralEntryModel)
    (h : zipParseCentralModel data off = some e) :
    zipParseFileAccepted data off = true := by
  unfold zipParseCentralModel at h
  cases hb : zipParseFileAccepted data off with
  | true => rfl
  | false => simp [hb] at h

theorem zipParseCentralModel_spec (data : List Nat) (off : Nat)
    (e : ZipCentralEntryModel)
    (h : zipParseCentralModel data off = some e) :
    e.creatorVersion = zipU16 data (off + 4) ∧
    e.readerVersion = zipU16 data (off + 6) ∧
    e.flags = zipU16 data (off + 8) ∧
    e.method = zipU16 data (off + 10) ∧
    e.modTime = zipU16 data (off + 12) ∧
    e.modDate = zipU16 data (off + 14) ∧
    e.crc = zipU32 data (off + 16) ∧
    e.compSize = zipU32 data (off + 20) ∧
    e.uncompSize = zipU32 data (off + 24) ∧
    e.nameLen = zipU16 data (off + 28) ∧
    e.extraLen = zipU16 data (off + 30) ∧
    e.commentLen = zipU16 data (off + 32) ∧
    e.diskStart = zipU16 data (off + 34) ∧
    e.externalAttrs = zipU32 data (off + 38) ∧
    e.localOffset = zipU32 data (off + 42) ∧
    e.localNameLen = zipU16 data (e.localOffset + 26) ∧
    e.localExtraLen = zipU16 data (e.localOffset + 28) ∧
    e.dataOffset = e.localOffset + 30 + e.localNameLen + e.localExtraLen ∧
    e.name = zipTextModel data (off + 46) e.nameLen ∧
    e.extra = (if e.extraLen > 0 then
      sliceRange data (off + 46 + e.nameLen) (off + 46 + e.nameLen + e.extraLen)
      else []) ∧
    e.comment = zipTextModel data (off + 46 + e.nameLen + e.extraLen) e.commentLen ∧
    e.block = sliceRange data e.dataOffset (e.dataOffset + e.compSize) ∧
    e.nonUtf8 = decide ((e.flags &&& 2048) = 0) := by
  have hacc := zipParseCentralModel_some_accept data off e h
  unfold zipParseCentralModel at h
  rw [if_pos hacc] at h
  injection h with he
  subst e
  dsimp only
  simp

theorem zipParseCentralModel_props (data : List Nat) (off : Nat)
    (e : ZipCentralEntryModel)
    (h : zipParseCentralModel data off = some e) :
    e.name.length = e.nameLen ∧
      e.extra.length = e.extraLen ∧
      e.comment.length = e.commentLen ∧
      e.block.length = e.compSize ∧
      e.dataOffset + e.compSize ≤ data.length := by
  have hacc := zipParseCentralModel_some_accept data off e h
  have ha := zipParseFileAccepted_spec data off hacc
  rcases ha with ⟨hrange, hmagic, hcomment, hlocal, hlmagic, hdata⟩
  have hs := zipParseCentralModel_spec data off e h
  rcases hs with ⟨_, _, _, _, _, _, _, hcs, _, hnl, hel, hcl, _, _, hlo, hlnl, hlexl, hdoff, hname, hextra, hcomm, hblock, _⟩
  have hcomment' := hcomment
  rw [← hnl, ← hel, ← hcl] at hcomment'
  have hnameBound : off + 46 + e.nameLen ≤ data.length := by omega
  have hextraBound : off + 46 + e.nameLen + e.extraLen ≤ data.length := by omega
  have hdataBound : e.dataOffset + e.compSize ≤ data.length := by
    rw [← hlo] at hdata
    rw [← hlnl] at hdata
    rw [← hlexl] at hdata
    rw [← hcs] at hdata
    rw [← hdoff] at hdata
    exact hdata
  refine ⟨?_, ?_, ?_, ?_, hdataBound⟩
  · rw [hname, zipTextModel_eq_slice data (off + 46) e.nameLen hnameBound]
    rw [sliceRange_length_of_le data (off + 46) (off + 46 + e.nameLen) hnameBound]
    omega
  · rw [hextra]
    by_cases hpos : e.extraLen > 0
    · rw [if_pos hpos]
      rw [sliceRange_length_of_le data (off + 46 + e.nameLen)
        (off + 46 + e.nameLen + e.extraLen) hextraBound]
      omega
    · rw [if_neg hpos]
      have hz : e.extraLen = 0 := by omega
      simp [hz]
  · rw [hcomm]
    have hcommBound : off + 46 + e.nameLen + e.extraLen + e.commentLen ≤ data.length :=
      hcomment'
    rw [zipTextModel_eq_slice data (off + 46 + e.nameLen + e.extraLen) e.commentLen hcommBound]
    rw [sliceRange_length_of_le data (off + 46 + e.nameLen + e.extraLen)
      (off + 46 + e.nameLen + e.extraLen + e.commentLen) hcommBound]
    omega
  · rw [hblock]
    rw [sliceRange_length_of_le data e.dataOffset (e.dataOffset + e.compSize) hdataBound]
    omega

/-- Field-level parse of a central-directory entry list. -/
def zipParseCentralList (data : List Nat) :
    List Nat → Option (List (Nat × ZipCentralEntryModel))
  | [] => some []
  | off :: offs =>
      match zipParseCentralModel data off with
      | none => none
      | some e =>
          match zipParseCentralList data offs with
          | none => none
          | some rest => some ((off, e) :: rest)

theorem zipParseCentralList_some_of_accepted (data : List Nat)
    (offs : List Nat)
    (h : ∀ p ∈ offs, zipParseFileAccepted data p = true) :
    ∃ es, zipParseCentralList data offs = some es ∧
      es.length = offs.length ∧
      (∀ q ∈ es, q.1 ∈ offs ∧
        zipParseCentralModel data q.1 = some q.2 ∧
        zipParseFileAccepted data q.1 = true) := by
  induction offs with
  | nil => exact ⟨[], rfl, rfl, by simp⟩
  | cons off rest ih =>
      have hoff : zipParseFileAccepted data off = true := h off (by simp)
      obtain ⟨e, he⟩ := zipParseCentralModel_some_of_accepted data off hoff
      have hrest : ∀ p ∈ rest, zipParseFileAccepted data p = true := by
        intro p hp
        exact h p (by simp [hp])
      obtain ⟨es, hes, hlen, hmem⟩ := ih hrest
      refine ⟨(off, e) :: es, ?_, by simp [hlen], ?_⟩
      · simp [zipParseCentralList, he, hes]
      · intro q hq
        rcases q with ⟨qoff, qe⟩
        simp only [List.mem_cons, Prod.mk.injEq] at hq
        rcases hq with ⟨hqoff, hqe⟩ | hq
        · subst hqoff
          subst hqe
          exact ⟨by simp, he, hoff⟩
        · have hm := hmem (qoff, qe) hq
          exact ⟨by simp [hm.1], hm.2.1, hm.2.2⟩

/-- Whole-archive field parse: header/EOCD validation, central scan and
    field-level decoding plus comment slice (`zip.x:201-236`). -/
structure ZipArchiveModel where
  eocd : Nat
  entriesTotal : Nat
  cdOffset : Nat
  cdSize : Nat
  commentLen : Nat
  entries : List (Nat × ZipCentralEntryModel)
  cdEnd : Nat
  comment : List Nat
  data : List Nat
  deriving DecidableEq, Repr

def zipReaderArchiveModel (data : List Nat) : Option ZipArchiveModel :=
  match zipReaderHeaderModel data with
  | none => none
  | some (eocd, entries, cdOffset, cdSize, commentLen) =>
      match zipCdScanFuel entries data cdOffset entries with
      | none => none
      | some (offs, endPos) =>
          match zipParseCentralList data offs with
          | none => none
          | some parsed =>
              some {
                eocd := eocd, entriesTotal := entries, cdOffset := cdOffset,
                cdSize := cdSize, commentLen := commentLen, entries := parsed,
                cdEnd := endPos,
                comment := zipTextModel data (eocd + 22) commentLen,
                data := data }

theorem zipReaderArchiveModel_none_of_header_none (data : List Nat)
    (h : zipReaderHeaderModel data = none) :
    zipReaderArchiveModel data = none := by
  unfold zipReaderArchiveModel
  rw [h]

theorem zipReaderArchiveModel_some_spec (data : List Nat)
    (arch : ZipArchiveModel)
    (h : zipReaderArchiveModel data = some arch) :
    zipReaderHeaderModel data =
        some (arch.eocd, arch.entriesTotal, arch.cdOffset, arch.cdSize,
          arch.commentLen) ∧
      arch.data = data ∧
      arch.entries.length = arch.entriesTotal ∧
      arch.cdOffset ≤ arch.cdEnd ∧ arch.cdEnd ≤ data.length ∧
      (∀ q ∈ arch.entries,
        arch.cdOffset ≤ q.1 ∧
          zipParseFileAccepted data q.1 = true ∧
          zipParseCentralModel data q.1 = some q.2) ∧
      arch.comment = zipTextModel data (arch.eocd + 22) arch.commentLen ∧
      arch.comment.length = arch.commentLen := by
  unfold zipReaderArchiveModel at h
  cases hh : zipReaderHeaderModel data with
  | none => rw [hh] at h; simp at h
  | some hdr =>
      rw [hh] at h
      dsimp only at h
      rcases hdr with ⟨eocd, entries, cdOffset, cdSize, commentLen⟩
      cases hs : zipCdScanFuel entries data cdOffset entries with
      | none => rw [hs] at h; simp at h
      | some scan =>
          rw [hs] at h
          dsimp only at h
          rcases scan with ⟨offs, endPos⟩
          cases hp : zipParseCentralList data offs with
          | none => rw [hp] at h; simp at h
          | some parsed =>
              rw [hp] at h
              simp only [Option.some.injEq] at h
              subst arch
              have hdrSpec := zipReaderHeaderModel_some_spec data eocd entries
                cdOffset cdSize commentLen hh
              rcases hdrSpec with ⟨hsig, hfit, hdisk, hcdle, hcdlen, hclEq⟩
              have hscan := zipCdScanFuel_spec entries data cdOffset entries
                offs endPos (by omega) hs
              rcases hscan with ⟨hlen, hposle, hendle, hacc, _⟩
              obtain ⟨es, hes, heslen, hespec⟩ :=
                zipParseCentralList_some_of_accepted data offs
                  (fun p hp => (hacc p hp).2)
              rw [hp] at hes
              injection hes with hparsed
              subst es
              refine ⟨rfl, rfl, ?_, hposle, hendle, ?_, rfl, ?_⟩
              · rw [heslen, hlen]
              · intro q hq
                obtain ⟨hqoff, hparse, haccq⟩ := hespec q hq
                have hbound := (hacc q.1 hqoff).1
                exact ⟨hbound, haccq, hparse⟩
              · have hbound : eocd + 22 + commentLen ≤ data.length := by
                  rw [hclEq]
                  exact hfit
                exact zipTextModel_length_of_le data (eocd + 22) commentLen hbound

def zipEmptyArchiveBytes : List Nat :=
  zipEocdBytesModel 0 0 0 0 []

def zipEmptyArchiveModel : ZipArchiveModel := {
  eocd := 0, entriesTotal := 0, cdOffset := 0, cdSize := 0, commentLen := 0,
  entries := [], cdEnd := 0, comment := [], data := zipEmptyArchiveBytes }

theorem zipEmptyArchiveBytes_length : zipEmptyArchiveBytes.length = 22 := by
  unfold zipEmptyArchiveBytes
  rw [zipEocdBytesModel_length]
  simp

theorem zipReaderArchiveModel_empty :
    zipReaderArchiveModel zipEmptyArchiveBytes = some zipEmptyArchiveModel := by decide

/-- The minimal 76-byte ZIP used in wave-4 also exercises all field offsets of
    the central-entry parser: entry at 0, local header at 46, data at 76. -/
def zipMinimalCentralEntry : ZipCentralEntryModel := {
  creatorVersion := 0, readerVersion := 0, flags := 0, method := 0,
  modTime := 0, modDate := 0, crc := 0, compSize := 0, uncompSize := 0,
  nameLen := 0, extraLen := 0, commentLen := 0, diskStart := 0,
  externalAttrs := 0, localOffset := 46, localNameLen := 0,
  localExtraLen := 0, dataOffset := 76, name := [], extra := [],
  comment := [], block := [], nonUtf8 := true }

theorem zipParseCentralModel_minimal :
    zipParseCentralModel zipMinimalEntryBytes 0 =
      some zipMinimalCentralEntry := by decide

theorem zipParseCentralModel_minimal_props :
    zipMinimalCentralEntry.localOffset = 46 ∧
      zipMinimalCentralEntry.dataOffset = 76 ∧
      zipMinimalCentralEntry.block.length = 0 ∧
      zipMinimalCentralEntry.name.length = 0 ∧
      zipMinimalCentralEntry.extra.length = 0 ∧
      zipMinimalCentralEntry.comment.length = 0 ∧
      zipParseFileAccepted zipMinimalEntryBytes 0 = true := by
  have hparse := zipParseCentralModel_minimal
  have hacc := zipParseCentralModel_some_accept zipMinimalEntryBytes 0
    zipMinimalCentralEntry hparse
  exact ⟨by decide, by decide, by decide, by decide, by decide, by decide, hacc⟩

/-! ## Wave-5 GZIP optional-field emission and parser completeness (`gzip.x`) -/

theorem and255_eq_of_lt (x : Nat) (h : x < 256) : x &&& 255 = x := by
  have h255 : (255 : Nat) = 2 ^ 8 - 1 := by decide
  rw [h255, Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt h]

theorem gzipWriterFlagsModel_bits (e n c : Nat) :
  ((gzipWriterFlagsModel e n c &&& 4) ≠ 0 ↔ 0 < e) ∧
  ((gzipWriterFlagsModel e n c &&& 8) ≠ 0 ↔ 0 < n) ∧
  ((gzipWriterFlagsModel e n c &&& 16) ≠ 0 ↔ 0 < c) ∧
  (gzipWriterFlagsModel e n c &&& 2) = 0 ∧
  (gzipWriterFlagsModel e n c &&& 224) = 0 := by
  unfold gzipWriterFlagsModel
  by_cases he : 0 < e <;> by_cases hn : 0 < n <;> by_cases hc : 0 < c <;> simp [he, hn, hc]
def gzipWriterPrefix (flags mtime os : Nat) : List Nat :=
  [31, 139, 8, flags,
   mtime &&& 255, (mtime >>> 8) &&& 255,
   (mtime >>> 16) &&& 255, (mtime >>> 24) &&& 255,
   0, os &&& 255]
def gzipEmitOptional (extra name comment : List Nat) : List Nat :=
  (if extra.length > 0 then u16LEBytes extra.length ++ extra else []) ++
  (if name.length > 0 then name ++ [0] else []) ++
  (if comment.length > 0 then comment ++ [0] else [])
def gzipEmitHeader (mtime os : Nat) (extra name comment : List Nat) : List Nat :=
  gzipWriterPrefix (gzipWriterFlagsModel extra.length name.length comment.length) mtime os ++
    gzipEmitOptional extra name comment
theorem gzipWriterPrefix_length (flags mtime os : Nat) :
    (gzipWriterPrefix flags mtime os).length = 10 := by simp [gzipWriterPrefix]
theorem gzipEmitOptional_length (extra name comment : List Nat) :
    (gzipEmitOptional extra name comment).length =
      (if 0 < extra.length then 2 + extra.length else 0) +
      (if 0 < name.length then name.length + 1 else 0) +
      (if 0 < comment.length then comment.length + 1 else 0) := by
  unfold gzipEmitOptional
  rw [List.length_append, List.length_append]
  by_cases he : 0 < extra.length <;> by_cases hn : 0 < name.length <;> by_cases hc : 0 < comment.length <;>
    simp [he, hn, hc, u16LEBytes_length]
theorem gzipEmitHeader_length (mtime os : Nat) (extra name comment : List Nat) :
    (gzipEmitHeader mtime os extra name comment).length =
      10 + (if 0 < extra.length then 2 + extra.length else 0) +
        (if 0 < name.length then name.length + 1 else 0) +
        (if 0 < comment.length then comment.length + 1 else 0) := by
  unfold gzipEmitHeader
  rw [List.length_append, gzipWriterPrefix_length, gzipEmitOptional_length]
  omega
theorem gzipEmitHeader_getByte_prefix (mtime os : Nat) (extra name comment : List Nat)
    (i : Nat) (hi : i < 10) :
    getByte (gzipEmitHeader mtime os extra name comment) i =
      getByte (gzipWriterPrefix (gzipWriterFlagsModel extra.length name.length comment.length)
        mtime os) i := by
  unfold gzipEmitHeader
  exact getByte_append_left _ _ i (by rw [gzipWriterPrefix_length]; exact hi)
theorem gzipWriterPrefix_getByte0 (flags mtime os : Nat) :
    getByte (gzipWriterPrefix flags mtime os) 0 = 31 := by
  simp [getByte, gzipWriterPrefix]
theorem gzipWriterPrefix_getByte1 (flags mtime os : Nat) :
    getByte (gzipWriterPrefix flags mtime os) 1 = 139 := by
  simp [getByte, gzipWriterPrefix]
theorem gzipWriterPrefix_getByte2 (flags mtime os : Nat) :
    getByte (gzipWriterPrefix flags mtime os) 2 = 8 := by
  simp [getByte, gzipWriterPrefix]
theorem gzipWriterPrefix_getByte3 (flags mtime os : Nat) (hf : flags < 256) :
    getByte (gzipWriterPrefix flags mtime os) 3 = flags := by
  simp [getByte, gzipWriterPrefix, and255_eq_of_lt flags hf]
theorem gzipWriterPrefix_getByte9 (flags mtime os : Nat) :
    getByte (gzipWriterPrefix flags mtime os) 9 = os &&& 255 := by
  simp [getByte, gzipWriterPrefix, and255_idem]

theorem gzipWriterPrefix_readU32 (flags mtime os : Nat) :
    readU32LEAt (gzipWriterPrefix flags mtime os) 4 = mtime % 4294967296 := by
  rw [readU32LEAt_eq_sum]
  have h0 : getByte (gzipWriterPrefix flags mtime os) 4 = mtime &&& 255 := by
    simp [getByte, gzipWriterPrefix, and255_idem]
  have h1 : getByte (gzipWriterPrefix flags mtime os) 5 = (mtime >>> 8) &&& 255 := by
    simp [getByte, gzipWriterPrefix, and255_idem]
  have h2 : getByte (gzipWriterPrefix flags mtime os) 6 = (mtime >>> 16) &&& 255 := by
    simp [getByte, gzipWriterPrefix, and255_idem]
  have h3 : getByte (gzipWriterPrefix flags mtime os) 7 = (mtime >>> 24) &&& 255 := by
    simp [getByte, gzipWriterPrefix, and255_idem]
  rw [h0, h1, h2, h3]
  exact u32LEBytes_sum mtime
theorem readU16LE_append_at (pre post : List Nat) (off : Nat) :
    readU16LE (pre ++ post) (pre.length + off) = readU16LE post off := by
  unfold readU16LE
  rw [getByte_append_at pre post off]
  have hidx : pre.length + off + 1 = pre.length + (off + 1) := by omega
  rw [hidx, getByte_append_at pre post (off + 1)]
theorem readU32LEAt_append_prefix (pre post : List Nat) (off : Nat)
    (h : off + 4 ≤ pre.length) :
    readU32LEAt (pre ++ post) off = readU32LEAt pre off := by
  rw [readU32LEAt_eq_sum, readU32LEAt_eq_sum]
  rw [getByte_append_left _ _ off (by omega),
      getByte_append_left _ _ (off + 1) (by omega),
      getByte_append_left _ _ (off + 2) (by omega),
      getByte_append_left _ _ (off + 3) (by omega)]
theorem gzipEmitOptional_getByte0 (extra name comment : List Nat) (he : 0 < extra.length) :
    getByte (gzipEmitOptional extra name comment) 0 = extra.length &&& 255 := by
  simp [gzipEmitOptional, he, getByte, u16LEBytes, and255_idem]
theorem gzipEmitOptional_getByte1 (extra name comment : List Nat) (he : 0 < extra.length) :
    getByte (gzipEmitOptional extra name comment) 1 = (extra.length >>> 8) &&& 255 := by
  simp [gzipEmitOptional, he, getByte, u16LEBytes, and255_idem]
theorem readU16LE_gzipEmitOptional_extra (extra name comment : List Nat)
    (he : 0 < extra.length) (hle : extra.length < 65536) :
    readU16LE (gzipEmitOptional extra name comment) 0 = extra.length := by
  unfold readU16LE
  rw [gzipEmitOptional_getByte0 extra name comment he,
      gzipEmitOptional_getByte1 extra name comment he]
  exact byte_decomp16 extra.length hle

theorem gzipCStringScan_append_zero (pre name post : List Nat) (limit : Nat)
    (hlen : pre.length + name.length + 1 ≤ limit)
    (hnz : ∀ b ∈ name, b ≠ 0 ∧ b < 256) :
    gzipCStringScan (pre ++ (name ++ (0 :: post))) limit pre.length
      (limit - pre.length) = pre.length + name.length := by
  induction name generalizing pre with
  | nil =>
      have hp : pre.length < limit := by simp at hlen; omega
      have hz : getByte (pre ++ ([] ++ (0 :: post))) pre.length = 0 := by
        have h1 : pre ++ ([] ++ (0 :: post)) = pre ++ (0 :: post) := by simp
        rw [h1]
        have h := getByte_append_at pre (0 :: post) 0
        simp only [Nat.add_zero] at h
        rw [h]
        simp [getByte]
      have hfuel : limit - pre.length = (limit - pre.length - 1) + 1 := by omega
      rw [hfuel, gzipCStringScan_zero_at _ _ _ _ hp hz]
      simp
  | cons b rest ih =>
      have hb : b ≠ 0 ∧ b < 256 := hnz b (by simp)
      have hrestnz : ∀ x ∈ rest, x ≠ 0 ∧ x < 256 := by
        intro x hx; exact hnz x (by simp [hx])
      have hp : pre.length < limit := by simp at hlen; omega
      have hget : getByte (pre ++ ((b :: rest) ++ (0 :: post))) pre.length = b := by
        have h := getByte_append_at pre ((b :: rest) ++ (0 :: post)) 0
        simp only [Nat.add_zero] at h
        rw [h]
        have hbm : b &&& 255 = b := and255_eq_of_lt b hb.2
        simp [getByte, hbm]
      have hcond : pre.length < limit ∧
          getByte (pre ++ ((b :: rest) ++ (0 :: post))) pre.length ≠ 0 := by
        refine ⟨hp, ?_⟩; rw [hget]; exact hb.1
      have hfuel : limit - pre.length = (limit - pre.length - 1) + 1 := by omega
      rw [hfuel]
      unfold gzipCStringScan
      rw [if_pos hcond]
      have hfuel' : limit - pre.length - 1 = limit - (pre ++ [b]).length := by simp; omega
      rw [hfuel']
      have hdata : pre ++ ((b :: rest) ++ (0 :: post)) =
          (pre ++ [b]) ++ (rest ++ (0 :: post)) := by simp [List.append_assoc]
      rw [hdata]
      have hlen' : (pre ++ [b]).length + rest.length + 1 ≤ limit := by
        simp at hlen ⊢; omega
      have hstep := ih (pre ++ [b]) hlen' hrestnz
      have hpos : pre.length + 1 = (pre ++ [b]).length := by simp
      rw [hpos, hstep]
      simp [List.length_append]; omega
theorem gzipCStringNext_append_zero (pre name post : List Nat) (limit : Nat)
    (hlen : pre.length + name.length + 1 ≤ limit)
    (hnz : ∀ b ∈ name, b ≠ 0 ∧ b < 256) :
    gzipCStringNext (pre ++ (name ++ (0 :: post))) pre.length limit =
      pre.length + name.length + 1 := by
  unfold gzipCStringNext gzipCStringEnd
  rw [gzipCStringScan_append_zero pre name post limit hlen hnz]
  have hlt : pre.length + name.length < limit := by omega
  simp [hlt]

def gzipExtraPart (extra : List Nat) : List Nat :=
  if 0 < extra.length then u16LEBytes extra.length ++ extra else []
def gzipNamePart (name : List Nat) : List Nat :=
  if 0 < name.length then name ++ [0] else []
def gzipCommentPart (comment : List Nat) : List Nat :=
  if 0 < comment.length then comment ++ [0] else []
def gzipHeaderExtraEndPos (extraLen : Nat) : Nat :=
  10 + (if 0 < extraLen then 2 + extraLen else 0)
def gzipHeaderNameEndPos (extraLen nameLen : Nat) : Nat :=
  gzipHeaderExtraEndPos extraLen + (if 0 < nameLen then nameLen + 1 else 0)
def gzipHeaderCommentEndPos (extraLen nameLen commentLen : Nat) : Nat :=
  gzipHeaderNameEndPos extraLen nameLen + (if 0 < commentLen then commentLen + 1 else 0)

theorem gzipExtraPart_length (extra : List Nat) :
    (gzipExtraPart extra).length =
      (if 0 < extra.length then 2 + extra.length else 0) := by
  unfold gzipExtraPart
  by_cases he : 0 < extra.length <;> simp [he, u16LEBytes_length]
theorem gzipNamePart_length (name : List Nat) :
    (gzipNamePart name).length =
      (if 0 < name.length then name.length + 1 else 0) := by
  unfold gzipNamePart
  by_cases hn : 0 < name.length <;> simp [hn]
theorem gzipCommentPart_length (comment : List Nat) :
    (gzipCommentPart comment).length =
      (if 0 < comment.length then comment.length + 1 else 0) := by
  unfold gzipCommentPart
  by_cases hc : 0 < comment.length <;> simp [hc]
theorem gzipEmitOptional_parts (extra name comment : List Nat) :
    gzipEmitOptional extra name comment =
      gzipExtraPart extra ++ gzipNamePart name ++ gzipCommentPart comment := rfl
theorem gzipEmitHeader_length_endPos (mtime os : Nat) (extra name comment : List Nat) :
    (gzipEmitHeader mtime os extra name comment).length =
      gzipHeaderCommentEndPos extra.length name.length comment.length := by
  rw [gzipEmitHeader_length]
  unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
  omega
theorem gzipEmitHeader_getByte3 (mtime os : Nat) (extra name comment : List Nat) :
    getByte (gzipEmitHeader mtime os extra name comment) 3 =
      gzipWriterFlagsModel extra.length name.length comment.length := by
  rw [gzipEmitHeader_getByte_prefix mtime os extra name comment 3 (by omega)]
  exact gzipWriterPrefix_getByte3 _ mtime os (by
    have h := gzipWriterFlagsModel_lt32 extra.length name.length comment.length
    omega)
theorem gzipEmitHeader_getByte0 (mtime os : Nat) (extra name comment : List Nat) :
    getByte (gzipEmitHeader mtime os extra name comment) 0 = 31 := by
  rw [gzipEmitHeader_getByte_prefix mtime os extra name comment 0 (by omega)]
  exact gzipWriterPrefix_getByte0 _ mtime os
theorem gzipEmitHeader_getByte1 (mtime os : Nat) (extra name comment : List Nat) :
    getByte (gzipEmitHeader mtime os extra name comment) 1 = 139 := by
  rw [gzipEmitHeader_getByte_prefix mtime os extra name comment 1 (by omega)]
  exact gzipWriterPrefix_getByte1 _ mtime os
theorem gzipEmitHeader_getByte2 (mtime os : Nat) (extra name comment : List Nat) :
    getByte (gzipEmitHeader mtime os extra name comment) 2 = 8 := by
  rw [gzipEmitHeader_getByte_prefix mtime os extra name comment 2 (by omega)]
  exact gzipWriterPrefix_getByte2 _ mtime os
theorem gzipHeaderEndAt_data_getByte (mtime os : Nat) (extra name comment rest : List Nat)
    (i : Nat) (hi : i < 10) :
    getByte (gzipEmitHeader mtime os extra name comment ++ rest) i =
      getByte (gzipWriterPrefix (gzipWriterFlagsModel extra.length name.length comment.length)
        mtime os) i := by
  rw [getByte_append_left _ _ i (by
    rw [gzipEmitHeader_length]
    omega)]
  exact gzipEmitHeader_getByte_prefix mtime os extra name comment i hi
theorem readU16LE_append_prefix (xs ys : List Nat) (off : Nat)
    (h : off + 2 ≤ xs.length) :
    readU16LE (xs ++ ys) off = readU16LE xs off := by
  unfold readU16LE
  rw [getByte_append_left _ _ off (by omega),
      getByte_append_left _ _ (off + 1) (by omega)]
theorem readU16LE_u16LEBytes_zero (v : Nat) (h : v < 65536) :
    readU16LE (u16LEBytes v) 0 = v := by
  unfold readU16LE
  have h0 : getByte (u16LEBytes v) 0 = v &&& 255 := by
    simp [getByte, u16LEBytes, and255_idem]
  have h1 : getByte (u16LEBytes v) 1 = (v >>> 8) &&& 255 := by
    simp [getByte, u16LEBytes, and255_idem]
  rw [h0, h1]
  exact byte_decomp16 v h
theorem gzipEmitHeader_extraFieldEnd (mtime os : Nat) (extra name comment rest : List Nat)
    (hextra : extra.length ≤ 65535) (hrest : 8 ≤ rest.length) :
    gzipExtraFieldEnd
        (gzipEmitHeader mtime os extra name comment ++ rest)
        (getByte (gzipEmitHeader mtime os extra name comment ++ rest) 3)
        10 ((gzipEmitHeader mtime os extra name comment ++ rest).length - 8) =
      some (gzipHeaderExtraEndPos extra.length) := by
  let data := gzipEmitHeader mtime os extra name comment ++ rest
  change gzipExtraFieldEnd data (getByte data 3) 10 (data.length - 8) =
    some (gzipHeaderExtraEndPos extra.length)
  let header := gzipEmitHeader mtime os extra name comment
  let flags := gzipWriterFlagsModel extra.length name.length comment.length
  let pref := gzipWriterPrefix flags mtime os
  let optional := gzipEmitOptional extra name comment
  have hheader : header = pref ++ optional := rfl
  have hdataHeader : data = header ++ rest := rfl
  have hprefixLen : pref.length = 10 := gzipWriterPrefix_length flags mtime os
  have hheaderLen : header.length =
      gzipHeaderCommentEndPos extra.length name.length comment.length :=
    gzipEmitHeader_length_endPos mtime os extra name comment
  have hdataLen : data.length = header.length + rest.length := by
    rw [hdataHeader, List.length_append]
  have hflags3 : getByte data 3 = flags := by
    rw [hdataHeader]
    have hlenH : 3 < header.length := by
      rw [hheaderLen]
      unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
      omega
    rw [getByte_append_left _ _ 3 hlenH]
    exact gzipEmitHeader_getByte3 mtime os extra name comment
  unfold gzipExtraFieldEnd
  rw [hflags3]
  have hbits := (gzipWriterFlagsModel_bits extra.length name.length comment.length).1
  by_cases he : 0 < extra.length
  · have hbit : (flags &&& 4) ≠ 0 := hbits.mpr he
    rw [if_pos hbit]
    have hHdrLeTs : header.length ≤ data.length - 8 := by
      rw [hdataLen]
      omega
    have hextraPos : 10 + (2 + extra.length) ≤ header.length := by
      rw [hheaderLen]
      unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
      simp [he]
      omega
    have hnot : ¬ 10 + 2 > data.length - 8 := by omega
    have hnot2 : ¬ 10 + 2 + extra.length > data.length - 8 := by omega
    rw [if_neg hnot]
    dsimp only
    have hread : readU16LE data 10 = extra.length := by
      have hdataPrefix : data = pref ++ (optional ++ rest) := by
        rw [hdataHeader, hheader, List.append_assoc]
      have hparts := gzipEmitOptional_parts extra name comment
      have hreadOpt : readU16LE (optional ++ rest) 0 = readU16LE optional 0 := by
        have hoptLen : 0 + 2 ≤ optional.length := by
          change 0 + 2 ≤ (gzipEmitOptional extra name comment).length
          rw [hparts]
          simp only [List.length_append]
          have hep := gzipExtraPart_length extra
          rw [if_pos he] at hep
          omega
        exact readU16LE_append_prefix optional rest 0 hoptLen
      have hread0 : readU16LE optional 0 = extra.length := by
        change readU16LE (gzipEmitOptional extra name comment) 0 = extra.length
        rw [hparts]
        unfold gzipExtraPart
        rw [if_pos he]
        have hassoc : (u16LEBytes extra.length ++ extra) ++ gzipNamePart name ++
            gzipCommentPart comment =
            u16LEBytes extra.length ++ (extra ++ (gzipNamePart name ++ gzipCommentPart comment)) := by
          simp [List.append_assoc]
        rw [hassoc]
        rw [readU16LE_append_prefix (u16LEBytes extra.length)
          (extra ++ (gzipNamePart name ++ gzipCommentPart comment)) 0 (by
            rw [u16LEBytes_length]; omega)]
        exact readU16LE_u16LEBytes_zero extra.length (by omega)
      rw [hdataPrefix]
      rw [← hprefixLen]
      have hra : readU16LE (pref ++ (optional ++ rest)) pref.length =
          readU16LE (optional ++ rest) 0 := by
        simpa only [Nat.add_zero] using readU16LE_append_at pref (optional ++ rest) 0
      rw [hra, hreadOpt, hread0]
    rw [hread]
    rw [if_neg hnot2]
    unfold gzipHeaderExtraEndPos
    rw [if_pos he]
    simp only [Option.some.injEq]
    omega
  · have hbit : ¬ (flags &&& 4) ≠ 0 := by
      intro h; exact he (hbits.mp h)
    rw [if_neg hbit]
    unfold gzipHeaderExtraEndPos
    rw [if_neg he]
theorem gzipEmitHeader_nameFieldEnd (mtime os : Nat) (extra name comment rest : List Nat)
    (hextra : extra.length ≤ 65535) (hname : ∀ b ∈ name, b ≠ 0 ∧ b < 256)
    (hrest : 8 ≤ rest.length) :
    gzipStringFieldEnd
        (gzipEmitHeader mtime os extra name comment ++ rest)
        (getByte (gzipEmitHeader mtime os extra name comment ++ rest) 3)
        8 (gzipHeaderExtraEndPos extra.length)
        ((gzipEmitHeader mtime os extra name comment ++ rest).length - 8) =
      some (gzipHeaderNameEndPos extra.length name.length) := by
  let data := gzipEmitHeader mtime os extra name comment ++ rest
  let header := gzipEmitHeader mtime os extra name comment
  let flags := gzipWriterFlagsModel extra.length name.length comment.length
  let pref := gzipWriterPrefix flags mtime os
  let preName := pref ++ gzipExtraPart extra
  let postName := gzipCommentPart comment ++ rest
  change gzipStringFieldEnd data (getByte data 3) 8
    (gzipHeaderExtraEndPos extra.length) (data.length - 8) =
    some (gzipHeaderNameEndPos extra.length name.length)
  have hheader : header = pref ++ gzipExtraPart extra ++ gzipNamePart name ++
      gzipCommentPart comment := by
    change gzipEmitHeader mtime os extra name comment =
      pref ++ gzipExtraPart extra ++ gzipNamePart name ++ gzipCommentPart comment
    unfold gzipEmitHeader gzipEmitOptional
    rfl
  have hdataHeader : data = header ++ rest := rfl
  have hheaderLen : header.length =
      gzipHeaderCommentEndPos extra.length name.length comment.length :=
    gzipEmitHeader_length_endPos mtime os extra name comment
  have hdataLen : data.length = header.length + rest.length := by
    rw [hdataHeader, List.length_append]
  have hflags3 : getByte data 3 = flags := by
    rw [hdataHeader]
    have hlenH : 3 < header.length := by
      rw [hheaderLen]
      unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
      omega
    rw [getByte_append_left _ _ 3 hlenH]
    exact gzipEmitHeader_getByte3 mtime os extra name comment
  have hpreLen : preName.length = gzipHeaderExtraEndPos extra.length := by
    unfold preName gzipHeaderExtraEndPos
    rw [List.length_append, gzipWriterPrefix_length, gzipExtraPart_length]
  have hbits := (gzipWriterFlagsModel_bits extra.length name.length comment.length).2.1
  unfold gzipStringFieldEnd
  rw [hflags3]
  by_cases hn : 0 < name.length
  · have hbit : (flags &&& 8) ≠ 0 := hbits.mpr hn
    rw [if_pos hbit]
    have hHdrLeTs : header.length ≤ data.length - 8 := by
      rw [hdataLen]; omega
    have hnamePos : gzipHeaderExtraEndPos extra.length + name.length + 1 ≤ header.length := by
      rw [hheaderLen]
      unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
      simp [hn]
      omega
    have hnot : ¬ data.length - 8 ≤ gzipHeaderExtraEndPos extra.length := by omega
    rw [if_neg hnot]
    have hdataEq : data = preName ++ (name ++ (0 :: postName)) := by
      rw [hdataHeader, hheader]
      unfold preName postName gzipNamePart
      rw [if_pos hn]
      simp [List.append_assoc]
    have hlenC : preName.length + name.length + 1 ≤ data.length - 8 := by
      rw [hpreLen]; omega
    rw [hdataEq]
    have hdataLenEq : (preName ++ (name ++ (0 :: postName))).length = data.length :=
      (congrArg List.length hdataEq).symm
    have hposEq : gzipHeaderExtraEndPos extra.length = preName.length := hpreLen.symm
    rw [hposEq, hdataLenEq]
    rw [gzipCStringNext_append_zero preName name postName (data.length - 8) hlenC hname]
    rw [hpreLen]
    unfold gzipHeaderNameEndPos
    rw [if_pos hn]
    simp only [Option.some.injEq]
    omega
  · have hbit : ¬ (flags &&& 8) ≠ 0 := by
      intro h; exact hn (hbits.mp h)
    rw [if_neg hbit]
    unfold gzipHeaderNameEndPos
    rw [if_neg hn]
    simp
theorem gzipEmitHeader_commentFieldEnd (mtime os : Nat) (extra name comment rest : List Nat)
    (hcomment : ∀ b ∈ comment, b ≠ 0 ∧ b < 256)
    (hrest : 8 ≤ rest.length) :
    gzipStringFieldEnd
        (gzipEmitHeader mtime os extra name comment ++ rest)
        (getByte (gzipEmitHeader mtime os extra name comment ++ rest) 3)
        16 (gzipHeaderNameEndPos extra.length name.length)
        ((gzipEmitHeader mtime os extra name comment ++ rest).length - 8) =
      some (gzipHeaderCommentEndPos extra.length name.length comment.length) := by
  let data := gzipEmitHeader mtime os extra name comment ++ rest
  let header := gzipEmitHeader mtime os extra name comment
  let flags := gzipWriterFlagsModel extra.length name.length comment.length
  let pref := gzipWriterPrefix flags mtime os
  let preComment := pref ++ gzipExtraPart extra ++ gzipNamePart name
  change gzipStringFieldEnd data (getByte data 3) 16
    (gzipHeaderNameEndPos extra.length name.length) (data.length - 8) =
    some (gzipHeaderCommentEndPos extra.length name.length comment.length)
  have hheader : header = pref ++ gzipExtraPart extra ++ gzipNamePart name ++
      gzipCommentPart comment := by
    change gzipEmitHeader mtime os extra name comment =
      pref ++ gzipExtraPart extra ++ gzipNamePart name ++ gzipCommentPart comment
    unfold gzipEmitHeader gzipEmitOptional
    rfl
  have hdataHeader : data = header ++ rest := rfl
  have hheaderLen : header.length =
      gzipHeaderCommentEndPos extra.length name.length comment.length :=
    gzipEmitHeader_length_endPos mtime os extra name comment
  have hdataLen : data.length = header.length + rest.length := by
    rw [hdataHeader, List.length_append]
  have hflags3 : getByte data 3 = flags := by
    rw [hdataHeader]
    have hlenH : 3 < header.length := by
      rw [hheaderLen]
      unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
      omega
    rw [getByte_append_left _ _ 3 hlenH]
    exact gzipEmitHeader_getByte3 mtime os extra name comment
  have hpreLen : preComment.length =
      gzipHeaderNameEndPos extra.length name.length := by
    have hprefLen : pref.length = 10 := gzipWriterPrefix_length flags mtime os
    unfold preComment gzipHeaderNameEndPos gzipHeaderExtraEndPos
    rw [List.length_append, List.length_append, hprefLen, gzipExtraPart_length,
      gzipNamePart_length]
  have hbits := (gzipWriterFlagsModel_bits extra.length name.length comment.length).2.2.1
  unfold gzipStringFieldEnd
  rw [hflags3]
  by_cases hc : 0 < comment.length
  · have hbit : (flags &&& 16) ≠ 0 := hbits.mpr hc
    rw [if_pos hbit]
    have hHdrLeTs : header.length ≤ data.length - 8 := by
      rw [hdataLen]; omega
    have hcommentPos : gzipHeaderNameEndPos extra.length name.length + comment.length + 1 ≤
        header.length := by
      rw [hheaderLen]
      unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
      simp [hc]
      omega
    have hnot : ¬ data.length - 8 ≤ gzipHeaderNameEndPos extra.length name.length := by omega
    rw [if_neg hnot]
    have hdataEq : data = preComment ++ (comment ++ (0 :: rest)) := by
      rw [hdataHeader, hheader]
      unfold preComment gzipCommentPart
      rw [if_pos hc]
      simp [List.append_assoc]
    have hlenC : preComment.length + comment.length + 1 ≤ data.length - 8 := by
      rw [hpreLen]; omega
    rw [hdataEq]
    have hdataLenEq : (preComment ++ (comment ++ (0 :: rest))).length = data.length :=
      (congrArg List.length hdataEq).symm
    have hposEq : gzipHeaderNameEndPos extra.length name.length = preComment.length :=
      hpreLen.symm
    rw [hposEq, hdataLenEq]
    rw [gzipCStringNext_append_zero preComment comment rest (data.length - 8) hlenC hcomment]
    rw [hpreLen]
    unfold gzipHeaderCommentEndPos
    rw [if_pos hc]
    simp only [Option.some.injEq]
    omega
  · have hbit : ¬ (flags &&& 16) ≠ 0 := by
      intro h; exact hc (hbits.mp h)
    rw [if_neg hbit]
    unfold gzipHeaderCommentEndPos
    rw [if_neg hc]
    simp
theorem gzipEmitHeader_endAt (crc32 : List Nat → Nat) (mtime os : Nat)
    (extra name comment rest : List Nat)
    (hextra : extra.length ≤ 65535)
    (hname : ∀ b ∈ name, b ≠ 0 ∧ b < 256)
    (hcomment : ∀ b ∈ comment, b ≠ 0 ∧ b < 256)
    (hrest : 8 ≤ rest.length) :
    gzipHeaderEndAt crc32
      (gzipEmitHeader mtime os extra name comment ++ rest) 0
      ((gzipEmitHeader mtime os extra name comment ++ rest).length) =
      some (gzipEmitHeader mtime os extra name comment).length := by
  let data := gzipEmitHeader mtime os extra name comment ++ rest
  let header := gzipEmitHeader mtime os extra name comment
  let flags := gzipWriterFlagsModel extra.length name.length comment.length
  change gzipHeaderEndAt crc32 data 0 data.length = some header.length
  have hdataHeader : data = header ++ rest := rfl
  have hheaderLen : header.length =
      gzipHeaderCommentEndPos extra.length name.length comment.length :=
    gzipEmitHeader_length_endPos mtime os extra name comment
  have hdataLen : data.length = header.length + rest.length := by
    rw [hdataHeader, List.length_append]
  have hlen10 : 10 ≤ header.length := by
    rw [hheaderLen]
    unfold gzipHeaderCommentEndPos gzipHeaderNameEndPos gzipHeaderExtraEndPos
    omega
  have hHdrLeTs : header.length ≤ data.length - 8 := by
    rw [hdataLen]; omega
  have hget0 : getByte data 0 = 31 := by
    rw [hdataHeader, getByte_append_left _ _ 0 (by omega)]
    exact gzipEmitHeader_getByte0 mtime os extra name comment
  have hget1 : getByte data 1 = 139 := by
    rw [hdataHeader, getByte_append_left _ _ 1 (by omega)]
    exact gzipEmitHeader_getByte1 mtime os extra name comment
  have hget2 : getByte data 2 = 8 := by
    rw [hdataHeader, getByte_append_left _ _ 2 (by omega)]
    exact gzipEmitHeader_getByte2 mtime os extra name comment
  have hget3 : getByte data 3 = flags := by
    rw [hdataHeader, getByte_append_left _ _ 3 (by omega)]
    exact gzipEmitHeader_getByte3 mtime os extra name comment
  have hExtra : gzipExtraFieldEnd data (getByte data 3) 10 (data.length - 8) =
      some (gzipHeaderExtraEndPos extra.length) := by
    have h := gzipEmitHeader_extraFieldEnd mtime os extra name comment rest hextra hrest
    exact h
  have hName : gzipStringFieldEnd data (getByte data 3) 8
      (gzipHeaderExtraEndPos extra.length) (data.length - 8) =
      some (gzipHeaderNameEndPos extra.length name.length) := by
    have h := gzipEmitHeader_nameFieldEnd mtime os extra name comment rest hextra hname hrest
    exact h
  have hComment : gzipStringFieldEnd data (getByte data 3) 16
      (gzipHeaderNameEndPos extra.length name.length) (data.length - 8) =
      some (gzipHeaderCommentEndPos extra.length name.length comment.length) := by
    have h := gzipEmitHeader_commentFieldEnd mtime os extra name comment rest hcomment hrest
    exact h
  have hCrc : gzipHeaderCrcFieldEndFrom crc32 data 0 (getByte data 3)
      (gzipHeaderCommentEndPos extra.length name.length comment.length)
      (data.length - 8) =
      some (gzipHeaderCommentEndPos extra.length name.length comment.length) := by
    unfold gzipHeaderCrcFieldEndFrom
    rw [hget3]
    have hb2 : (flags &&& 2) = 0 :=
      (gzipWriterFlagsModel_bits extra.length name.length comment.length).2.2.2.1
    have hfb : ¬ (flags &&& 2) ≠ 0 := by rw [hb2]; simp
    rw [if_neg hfb]
  unfold gzipHeaderEndAt
  have hshort : ¬ data.length - 0 < 18 := by
    rw [hdataLen]
    omega
  rw [if_neg hshort]
  have hmagic : ¬ (getByte data 0 ≠ 31 ∨ getByte data (0 + 1) ≠ 139) := by
    intro h
    rcases h with h | h
    · exact h hget0
    · exact h (by simpa using hget1)
  rw [if_neg hmagic]
  have hmethod : ¬ getByte data (0 + 2) ≠ 8 := by
    intro h
    exact h (by simpa using hget2)
  rw [if_neg hmethod]
  dsimp only
  have hflagsBit : ¬ (getByte data 3 &&& 224) ≠ 0 := by
    rw [hget3]
    have hb224 : (flags &&& 224) = 0 :=
      (gzipWriterFlagsModel_bits extra.length name.length comment.length).2.2.2.2
    rw [hb224]
    simp
  rw [if_neg hflagsBit]
  rw [hExtra]
  dsimp only
  rw [hName]
  dsimp only
  rw [hComment]
  dsimp only
  rw [hCrc]
  dsimp only
  have hnotgt : ¬ gzipHeaderCommentEndPos extra.length name.length comment.length >
      data.length - 8 := by
    have : gzipHeaderCommentEndPos extra.length name.length comment.length = header.length :=
      hheaderLen.symm
    omega
  rw [if_neg hnotgt]
  exact congrArg some hheaderLen.symm

def gzipWriterCloseModel (crc32 : List Nat → Nat)
    (compress : List Nat → Option (List Nat))
    (mtime os : Nat) (extra name comment buf : List Nat) : Option (List Nat) :=
  if extra.length > 65535 then none
  else
    match compress buf with
    | none => none
    | some raw =>
        some (gzipEmitHeader mtime os extra name comment ++ raw ++
          gzipWriterTrailer crc32 buf)
theorem gzipWriterCloseModel_reject_extra (crc32 : List Nat → Nat)
    (compress : List Nat → Option (List Nat)) (mtime os : Nat)
    (extra name comment buf : List Nat) (h : 65535 < extra.length) :
    gzipWriterCloseModel crc32 compress mtime os extra name comment buf = none := by
  unfold gzipWriterCloseModel
  rw [if_pos h]
theorem gzipWriterCloseModel_reject_compress (crc32 : List Nat → Nat)
    (compress : List Nat → Option (List Nat)) (mtime os : Nat)
    (extra name comment buf : List Nat)
    (hextra : ¬ 65535 < extra.length) (hcomp : compress buf = none) :
    gzipWriterCloseModel crc32 compress mtime os extra name comment buf = none := by
  unfold gzipWriterCloseModel
  rw [if_neg hextra]
  simp [hcomp]
theorem gzipWriterCloseModel_accept (crc32 : List Nat → Nat)
    (compress : List Nat → Option (List Nat)) (mtime os : Nat)
    (extra name comment buf raw : List Nat)
    (hextra : ¬ 65535 < extra.length) (hcomp : compress buf = some raw) :
    gzipWriterCloseModel crc32 compress mtime os extra name comment buf =
      some (gzipEmitHeader mtime os extra name comment ++ raw ++
        gzipWriterTrailer crc32 buf) := by
  unfold gzipWriterCloseModel
  rw [if_neg hextra]
  simp [hcomp]
theorem gzipWriterCloseModel_output_headerEndAt (crc32 : List Nat → Nat)
    (compress : List Nat → Option (List Nat)) (mtime os : Nat)
    (extra name comment buf raw : List Nat)
    (hextra : extra.length ≤ 65535)
    (hname : ∀ b ∈ name, b ≠ 0 ∧ b < 256)
    (hcomment : ∀ b ∈ comment, b ≠ 0 ∧ b < 256)
    (hcomp : compress buf = some raw) :
    gzipHeaderEndAt crc32
      (gzipEmitHeader mtime os extra name comment ++ raw ++
        gzipWriterTrailer crc32 buf) 0
      ((gzipEmitHeader mtime os extra name comment ++ raw ++
        gzipWriterTrailer crc32 buf).length) =
      some (gzipEmitHeader mtime os extra name comment).length := by
  have hassoc : (gzipEmitHeader mtime os extra name comment ++ raw) ++
      gzipWriterTrailer crc32 buf =
      gzipEmitHeader mtime os extra name comment ++
        (raw ++ gzipWriterTrailer crc32 buf) := List.append_assoc _ _ _
  rw [hassoc]
  apply gzipEmitHeader_endAt crc32 mtime os extra name comment
    (raw ++ gzipWriterTrailer crc32 buf) hextra hname hcomment
  rw [List.length_append, gzipWriterTrailer_length]
  omega

/-! ## Wave-5 bzip2 Huffman tree construction, bit decoding, and block pipeline (`bzip2.x`) -/

inductive BzTree where
  | leaf (value : Nat)
  | node (left right : BzTree)
  deriving Repr, DecidableEq

def bzTreeLeaves : BzTree → List Nat
  | BzTree.leaf v => [v]
  | BzTree.node l r => bzTreeLeaves l ++ bzTreeLeaves r


def BzTree.leafCount : BzTree → Nat
  | leaf _ => 1
  | node l r => BzTree.leafCount l + BzTree.leafCount r

theorem bzTreeLeaves_length_eq (t : BzTree) :
    (bzTreeLeaves t).length = BzTree.leafCount t := by
  induction t with
  | leaf v => rfl
  | node l r ihl ihr =>
      simp [bzTreeLeaves, BzTree.leafCount, List.length_append, ihl, ihr]

def bzSplitCodes (test : Nat) :
    List (Nat × Nat × Nat) → List (Nat × Nat × Nat) × List (Nat × Nat × Nat)
  | [] => ([], [])
  | c :: rest =>
      let (l, r) := bzSplitCodes test rest
      if (c.1 &&& test) = 0 then (c :: l, r) else (l, c :: r)

theorem bzSplitCodes_length (test : Nat) (codes : List (Nat × Nat × Nat)) :
    (bzSplitCodes test codes).1.length + (bzSplitCodes test codes).2.length =
      codes.length := by
  induction codes with
  | nil => simp [bzSplitCodes]
  | cons c rest ih =>
      unfold bzSplitCodes
      dsimp only
      by_cases hb : (c.1 &&& test) = 0 <;> simp [hb, ih] <;> omega

def bzBuildNodeFuel (fuel level : Nat)
    (codes : List (Nat × Nat × Nat)) : Option BzTree :=
  match fuel with
  | 0 => none
  | f + 1 =>
      if 32 ≤ level then none
      else
        let test := 1 <<< (31 - level)
        let parts := bzSplitCodes test codes
        if parts.1.isEmpty ∨ parts.2.isEmpty then
          if codes.length < 2 then none
          else if level = 31 then none
          else bzBuildNodeFuel f (level + 1) codes
        else
          let buildSide := fun (side : List (Nat × Nat × Nat)) =>
            if side.length = 1 then
              match side with
              | [c] => some (BzTree.leaf c.2.2)
              | _ => none
            else bzBuildNodeFuel f (level + 1) side
          match buildSide parts.1 with
          | none => none
          | some lt =>
              match buildSide parts.2 with
              | none => none
              | some rt => some (BzTree.node lt rt)

theorem bzBuildNodeFuel_leaves_length (fuel level : Nat)
    (codes : List (Nat × Nat × Nat)) (t : BzTree)
    (h : bzBuildNodeFuel fuel level codes = some t) :
    (bzTreeLeaves t).length = codes.length := by
  induction fuel generalizing level codes t with
  | zero => simp [bzBuildNodeFuel] at h
  | succ f ih =>
      unfold bzBuildNodeFuel at h
      by_cases hlevel : 32 ≤ level
      · rw [if_pos hlevel] at h; simp at h
      · rw [if_neg hlevel] at h
        dsimp only at h
        by_cases hempty : (bzSplitCodes (1 <<< (31 - level)) codes).1.isEmpty ∨
            (bzSplitCodes (1 <<< (31 - level)) codes).2.isEmpty
        · rw [if_pos hempty] at h
          by_cases hsmall : codes.length < 2
          · rw [if_pos hsmall] at h; simp at h
          · rw [if_neg hsmall] at h
            by_cases hl31 : level = 31
            · rw [if_pos hl31] at h; simp at h
            · rw [if_neg hl31] at h
              exact ih (level + 1) codes t h
        · rw [if_neg hempty] at h
          have hsplitLen := bzSplitCodes_length (1 <<< (31 - level)) codes
          cases hparts : bzSplitCodes (1 <<< (31 - level)) codes with
          | mk l r =>
            rw [hparts] at h
            rw [hparts] at hempty
            dsimp only at h
            dsimp only at hempty
            have hsplitLen' : l.length + r.length = codes.length := by
              simpa [hparts] using hsplitLen
            have hSide : ∀ (side : List (Nat × Nat × Nat)) (t0 : BzTree),
                (if side.length = 1 then
                  match side with
                  | [c] => some (BzTree.leaf c.2.2)
                  | _ => none
                else bzBuildNodeFuel f (level + 1) side) = some t0 →
                (bzTreeLeaves t0).length = side.length := by
              intro side t0 hs
              by_cases h1 : side.length = 1
              · rw [if_pos h1] at hs
                cases side with
                | nil => simp at h1
                | cons c rest =>
                    cases rest with
                    | nil =>
                        simp only [Option.some.injEq] at hs
                        subst t0
                        simp [bzTreeLeaves, h1]
                    | cons d rest2 => simp at h1
              · rw [if_neg h1] at hs
                exact ih (level + 1) side t0 hs
            split at h
            · simp at h
            · rename_i lt heqLeft
              have hleftLen : (bzTreeLeaves lt).length = l.length :=
                hSide l lt heqLeft
              split at h
              · simp at h
              · rename_i rt heqRight
                have hrightLen : (bzTreeLeaves rt).length = r.length :=
                  hSide r rt heqRight
                simp only [Option.some.injEq] at h
                subst t
                simp [bzTreeLeaves, List.length_append, hleftLen, hrightLen,
                  hsplitLen']

theorem bzBrReadBits_one_spec (r : BzBr)
    (hok : r.ok = true) (hbits : r.bits < 8) (hpos : r.pos ≤ r.data.length) :
    let o := bzBrReadBits r 1
    (o.2.ok = true → o.1 < 2 ∧ o.2.bits < 8 ∧
      o.2.data = r.data ∧ r.pos ≤ o.2.pos ∧ o.2.pos ≤ r.data.length) ∧
    (o.2.ok = false → o.1 = 0 ∧ o.2.err = bzErrUnexpectedEnd ∧
      o.2.pos = r.data.length ∧ o.2.data = r.data) := by
  unfold bzBrReadBits
  have hok' : ¬ r.ok = false := by simp [hok]
  have hc0 : ¬ (1 : Nat) = 0 := by decide
  have hc56 : ¬ 56 < 1 := by decide
  simp only [hok', hc0, hc56, if_false]
  have hspec := bzReadBitsLoop_spec r 1 (r.data.length - r.pos + 1)
    hok (by decide) (by decide) (Nat.le_refl _) hpos (by omega)
  dsimp only at hspec ⊢
  constructor
  · intro hres
    rcases hspec.1 hres with ⟨hlt, hb, hd, hp1, hp2⟩
    exact ⟨hlt, hb, hd, hp1, hp2⟩
  · intro hfail
    exact hspec.2 hfail
-- Decode tree
def bzDecodeTree (r : BzBr) : BzTree → Option Nat × BzBr
  | BzTree.leaf v => (some v, r)
  | BzTree.node l rr =>
      let o := bzBrReadBits r 1
      if o.2.ok = false then (none, o.2)
      else if o.1 = 1 then bzDecodeTree o.2 l
      else bzDecodeTree o.2 rr
theorem bzDecodeTree_leaf_eq (r : BzBr) (v : Nat) :
    bzDecodeTree r (BzTree.leaf v) = (some v, r) := rfl
theorem bzDecodeTree_node_eq (r : BzBr) (l rr : BzTree) :
    bzDecodeTree r (BzTree.node l rr) =
      let o := bzBrReadBits r 1
      if o.2.ok = false then (none, o.2)
      else if o.1 = 1 then bzDecodeTree o.2 l
      else bzDecodeTree o.2 rr := rfl
theorem bzDecodeTree_node_failed (r : BzBr) (l rr : BzTree) (h : r.ok = false) :
    bzDecodeTree r (BzTree.node l rr) = (none, r) := by
  rw [bzDecodeTree_node_eq]
  rw [bzBrReadBits_failed r 1 h]
  simp [h]
-- decode bounds
theorem bzDecodeTree_spec (r : BzBr) (t : BzTree)
    (hok : r.ok = true) (hbits : r.bits < 8) (hpos : r.pos ≤ r.data.length) :
    let o := bzDecodeTree r t
    (o.1.isSome = true →
      o.2.ok = true ∧ o.2.bits < 8 ∧
        r.pos ≤ o.2.pos ∧ o.2.pos ≤ r.data.length) ∧
    (o.1.isNone = true → o.2.ok = false) := by
  induction t generalizing r with
  | leaf v =>
      rw [bzDecodeTree_leaf_eq]
      constructor
      · intro _
        exact ⟨hok, hbits, Nat.le_refl r.pos, hpos⟩
      · intro hnone
        simp at hnone
  | node l rr ihl ihr =>
      rw [bzDecodeTree_node_eq]
      dsimp only
      have hread := bzBrReadBits_one_spec r hok hbits hpos
      cases hrb : bzBrReadBits r 1 with
      | mk bit r1 =>
          rw [hrb] at hread
          dsimp only at hread
          by_cases h1ok : r1.ok = true
          · have hs := hread.1 h1ok
            rcases hs with ⟨hbitlt, h1bits, h1data, hposle, h1pos⟩
            have hnotfail : ¬ r1.ok = false := by simp [h1ok]
            rw [if_neg hnotfail]
            dsimp only
            have h1pos' : r1.pos ≤ r1.data.length := by
              rw [h1data]
              exact h1pos
            by_cases hbit1 : bit = 1
            · rw [if_pos hbit1]
              have hrec := ihl r1 h1ok h1bits h1pos'
              dsimp only at hrec
              constructor
              · intro hone
                rcases hrec.1 hone with ⟨hok2, hb2, hp1, hp2⟩
                have hp2' : (bzDecodeTree r1 l).2.pos ≤ r.data.length := by
                  rw [h1data] at hp2
                  exact hp2
                exact ⟨hok2, hb2, by omega, hp2'⟩
              · intro hnone
                exact hrec.2 hnone
            · rw [if_neg hbit1]
              have hrec := ihr r1 h1ok h1bits h1pos'
              dsimp only at hrec
              constructor
              · intro hone
                rcases hrec.1 hone with ⟨hok2, hb2, hp1, hp2⟩
                have hp2' : (bzDecodeTree r1 rr).2.pos ≤ r.data.length := by
                  rw [h1data] at hp2
                  exact hp2
                exact ⟨hok2, hb2, by omega, hp2'⟩
              · intro hnone
                exact hrec.2 hnone
          · have hfalse : r1.ok = false := by
              cases h1ok' : r1.ok with
              | false => rfl
              | true => exact absurd h1ok' h1ok
            have hf := hread.2 hfalse
            rcases hf with ⟨hbit0, herr, hposeq, hdataeq⟩
            rw [if_pos hfalse]
            simp [hfalse]
-- build tree theorem repeated? already earlier; block header model
structure BzBlockHeaderModel where
  wantCrc : Nat
  origPtr : Nat
  deriving DecidableEq, Repr
def bzBlockHeaderModel (r : BzBr) : Option BzBlockHeaderModel × BzBr :=
  let p1 := bzBrReadBits r 32
  if p1.2.ok = false then (none, p1.2)
  else
    let p2 := bzBrReadBits p1.2 1
    if p2.2.ok = false then (none, p2.2)
    else if p2.1 ≠ 0 then (none, p2.2)
    else
      let p3 := bzBrReadBits p2.2 24
      if p3.2.ok = false then (none, p3.2)
      else (some { wantCrc := p1.1, origPtr := p3.1 }, p3.2)
theorem bzBlockHeaderModel_failed (r : BzBr) (h : r.ok = false) :
    bzBlockHeaderModel r = (none, r) := by
  unfold bzBlockHeaderModel
  rw [bzBrReadBits_failed r 32 h]
  simp [h]
theorem bzBlockHeaderModel_accept_example :
    let r0 := bzBrNew [0, 0, 0, 5, 0, 0, 0, 128]
    let o := bzBlockHeaderModel r0
    o.1 = some { wantCrc := 5, origPtr := 1 } ∧
      o.2.ok = true ∧ o.2.pos = 8 ∧ o.2.bits = 7 ∧ o.2.buf = 0 := by
  decide
theorem bzBlockHeaderModel_randomized_example :
    let r0 := bzBrNew [0, 0, 0, 5, 128]
    let o := bzBlockHeaderModel r0
    o.1 = none ∧ o.2.ok = true ∧ o.2.pos = 5 ∧ o.2.bits = 7 := by
  decide
theorem bzDecodeTree_example :
    let r0 := bzBrNew [128]
    let tr := BzTree.node (BzTree.leaf 65) (BzTree.leaf 66)
    let o1 := bzDecodeTree r0 tr
    let o2 := bzDecodeTree o1.2 tr
    o1.1 = some 65 ∧ o1.2.ok = true ∧ o1.2.pos = 1 ∧
      o2.1 = some 66 ∧ o2.2.ok = true ∧ o2.2.bits = 6 := by
  decide
theorem bzBuildTree_example :
    bzBuildNodeFuel 32 0 [(0, 1, 65), (0x80000000, 1, 66)] =
      some (BzTree.node (BzTree.leaf 65) (BzTree.leaf 66)) := by
  decide

def bzRowSymbols (range mask : Nat) : List Nat :=
  ((List.range 16).filter (fun i => ((mask >>> (15 - i)) &&& 1) = 1)).map
    (fun i => 16 * range + i)
def bzBitmapFuel (inUse16 : Nat) : Nat → Nat → List Nat → List Nat
  | 0, _, _ => []
  | fuel + 1, range, rows =>
      if 15 < range then []
      else if ((inUse16 >>> (15 - range)) &&& 1) = 1 then
        match rows with
        | [] => []
        | mask :: rest =>
            bzRowSymbols range mask ++ bzBitmapFuel inUse16 fuel (range + 1) rest
      else bzBitmapFuel inUse16 fuel (range + 1) rows
def bzBitmapSymbols (inUse16 : Nat) (rows : List Nat) : List Nat :=
  bzBitmapFuel inUse16 16 0 rows
theorem bzRowSymbols_lt (range mask x : Nat)
    (hr : range < 16) (hx : x ∈ bzRowSymbols range mask) : x < 256 := by
  unfold bzRowSymbols at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  have hif := List.mem_filter.mp hi
  have hir : i < 16 := List.mem_range.mp hif.1
  omega
theorem bzBitmapFuel_lt (inUse16 fuel range : Nat) (rows : List Nat) (x : Nat)
    (hr : range ≤ 16) (hx : x ∈ bzBitmapFuel inUse16 fuel range rows) : x < 256 := by
  induction fuel generalizing range rows with
  | zero => simp [bzBitmapFuel] at hx
  | succ f ih =>
      unfold bzBitmapFuel at hx
      by_cases h15 : 15 < range
      · rw [if_pos h15] at hx
        simp at hx
      · rw [if_neg h15] at hx
        by_cases hbit : ((inUse16 >>> (15 - range)) &&& 1) = 1
        · rw [if_pos hbit] at hx
          cases rows with
          | nil => simp at hx
          | cons mask rest =>
              simp only [List.mem_append] at hx
              rcases hx with hx | hx
              · exact bzRowSymbols_lt range mask x (by omega) hx
              · exact ih (range + 1) rest (by omega) hx
        · rw [if_neg hbit] at hx
          exact ih (range + 1) rows (by omega) hx
theorem bzBitmapSymbols_lt (inUse16 : Nat) (rows : List Nat) (x : Nat)
    (hx : x ∈ bzBitmapSymbols inUse16 rows) : x < 256 :=
  bzBitmapFuel_lt inUse16 16 0 rows x (by omega) hx
-- Groups and unary selectors
def bzGroupsValid (n : Nat) : Bool := decide (2 ≤ n ∧ n ≤ 6)
theorem bzGroupsValid_iff (n : Nat) :
    bzGroupsValid n = true ↔ 2 ≤ n ∧ n ≤ 6 := by
  unfold bzGroupsValid
  simp
def bzSelectorCountValid (n : Nat) : Bool := decide (n ≠ 0)
theorem bzSelectorCountValid_iff (n : Nat) :
    bzSelectorCountValid n = true ↔ n ≠ 0 := by
  unfold bzSelectorCountValid
  simp
def bzUnarySelectorFuel (nGroups : Nat) : Nat → List Nat → Option (Nat × List Nat)
  | 0, _ => none
  | fuel + 1, [] => none
  | fuel + 1, bit :: rest =>
      if bit = 0 then some (0, rest)
      else
        match bzUnarySelectorFuel nGroups fuel rest with
        | none => none
        | some (k, rest') =>
            if k + 1 ≥ nGroups then none else some (k + 1, rest')
theorem bzUnarySelectorFuel_some_lt (nGroups fuel : Nat) (bits : List Nat)
    (k : Nat) (rest : List Nat)
    (hn : 0 < nGroups)
    (h : bzUnarySelectorFuel nGroups fuel bits = some (k, rest)) :
    k < nGroups := by
  induction fuel generalizing bits with
  | zero => simp [bzUnarySelectorFuel] at h
  | succ f ih =>
      cases bits with
      | nil => simp [bzUnarySelectorFuel] at h
      | cons bit rst =>
          unfold bzUnarySelectorFuel at h
          by_cases hb : bit = 0
          · rw [if_pos hb] at h
            simp only [Option.some.injEq, Prod.mk.injEq] at h
            rcases h with ⟨hk, _⟩
            subst hk
            omega
          · rw [if_neg hb] at h
            cases hrec : bzUnarySelectorFuel nGroups f rst with
            | none => rw [hrec] at h; simp at h
            | some res =>
                rw [hrec] at h
                dsimp only at h
                rcases res with ⟨k0, rest0⟩
                by_cases hge : k0 + 1 ≥ nGroups
                · rw [if_pos hge] at h; simp at h
                · rw [if_neg hge] at h
                  simp only [Option.some.injEq, Prod.mk.injEq] at h
                  rcases h with ⟨hk, _⟩
                  subst hk
                  omega
-- MTF literal step
def bzMtfLiteralStep (mtf : List Nat) (alphaSize v : Nat) :
    Option (Nat × List Nat) :=
  if v < 2 then none
  else if v = alphaSize - 1 then none
  else
    let index := v - 1
    if index < 1 ∨ mtf.length ≤ index then none
    else some (mtf.getD index 0, bzMtfDecodeList mtf index)
theorem bzMtfLiteralStep_result_mem (mtf : List Nat) (alphaSize v b : Nat)
    (mtf' : List Nat)
    (h : bzMtfLiteralStep mtf alphaSize v = some (b, mtf')) :
    b ∈ mtf ∧ mtf'.length = mtf.length := by
  unfold bzMtfLiteralStep at h
  by_cases hv2 : v < 2
  · rw [if_pos hv2] at h; simp at h
  · rw [if_neg hv2] at h
    by_cases hve : v = alphaSize - 1
    · rw [if_pos hve] at h; simp at h
    · rw [if_neg hve] at h
      dsimp only at h
      by_cases hbad : v - 1 < 1 ∨ mtf.length ≤ v - 1
      · rw [if_pos hbad] at h; simp at h
      · rw [if_neg hbad] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hb, hmtf'⟩
        subst hb
        subst hmtf'
        have hlt : v - 1 < mtf.length := by omega
        constructor
        · rw [bzGetD_eq_getElem mtf (v - 1) hlt]
          exact List.getElem_mem hlt
        · exact bzMtfDecodeList_length mtf (v - 1) hlt
theorem bzMtfLiteralStep_reject_low (mtf : List Nat) (alphaSize v : Nat)
    (h : v < 2) : bzMtfLiteralStep mtf alphaSize v = none := by
  unfold bzMtfLiteralStep
  rw [if_pos h]

-- RLE2 repCount state
def bzRepeatBound : Nat := 2 * 1024 * 1024
def bzRepeatStep (repCount power v : Nat) : Option (Nat × Nat) :=
  if v ≤ 1 then
    let p := if repCount = 0 then 1 else power
    let r := repCount + (p <<< v)
    if bzRepeatBound < r then none else some (r, p <<< 1)
  else none
theorem bzShiftLeft_pos (x v : Nat) (hx : 0 < x) : 0 < x <<< v := by
  rw [Nat.shiftLeft_eq]
  exact Nat.mul_pos hx (Nat.two_pow_pos v)
theorem bzRepeatStep_reject_v (repCount power v : Nat) (h : 1 < v) :
    bzRepeatStep repCount power v = none := by
  unfold bzRepeatStep
  rw [if_neg (by omega)]
theorem bzRepeatStep_bound (repCount power v r p : Nat)
    (h : bzRepeatStep repCount power v = some (r, p)) :
    r ≤ bzRepeatBound := by
  unfold bzRepeatStep at h
  by_cases hv : v ≤ 1
  · rw [if_pos hv] at h
    dsimp only at h
    by_cases hbig : bzRepeatBound <
        repCount + ((if repCount = 0 then 1 else power) <<< v)
    · rw [if_pos hbig] at h; simp at h
    · rw [if_neg hbig] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hr, _⟩
      subst r
      omega
  · rw [if_neg hv] at h; simp at h
theorem bzRepeatStep_growth_pending (repCount power v r p : Nat)
    (hr : 0 < repCount) (hp : 0 < power)
    (h : bzRepeatStep repCount power v = some (r, p)) :
    repCount < r := by
  unfold bzRepeatStep at h
  by_cases hv : v ≤ 1
  · rw [if_pos hv] at h
    dsimp only at h
    by_cases hbig : bzRepeatBound <
        repCount + ((if repCount = 0 then 1 else power) <<< v)
    · rw [if_pos hbig] at h; simp at h
    · rw [if_neg hbig] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hr', _⟩
      subst r
      have hne : (if repCount = 0 then 1 else power) = power := by
        rw [if_neg (by omega)]
      rw [hne]
      have hpos := bzShiftLeft_pos power v hp
      omega
  · rw [if_neg hv] at h; simp at h
theorem bzRepeatStep_examples :
    bzRepeatStep 0 0 0 = some (1, 2) ∧
    bzRepeatStep 0 0 1 = some (2, 2) ∧
    bzRepeatStep 1 2 1 = some (5, 4) ∧
    bzRepeatStep 1 2 2 = none ∧
    bzRepeatStep (bzRepeatBound + 1) 0 0 = none := by decide
-- counts and emission
def bzListSum : List Nat → Nat
  | [] => 0
  | x :: xs => x + bzListSum xs
def bzAddAt : List Nat → Nat → Nat → List Nat
  | [], _, _ => []
  | x :: xs, 0, amt => (x + amt) :: xs
  | x :: xs, j + 1, amt => x :: bzAddAt xs j amt
theorem bzAddAt_length (l : List Nat) (i amt : Nat) :
    (bzAddAt l i amt).length = l.length := by
  induction l generalizing i with
  | nil => rfl
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ j => simp [bzAddAt, ih]
theorem bzListSum_bzAddAt (l : List Nat) (i amt : Nat) (h : i < l.length) :
    bzListSum (bzAddAt l i amt) = bzListSum l + amt := by
  induction l generalizing i with
  | nil => simp at h
  | cons x xs ih =>
      cases i with
      | zero => simp [bzAddAt, bzListSum]; omega
      | succ j =>
          have hj : j < xs.length := by simpa using h
          simp [bzAddAt, bzListSum, ih j hj]
          omega
def bzEmitLiteralModel (tt counts : List Nat) (blockSize b : Nat) :
    Option (List Nat × List Nat) :=
  if tt.length ≥ blockSize then none
  else if counts.length ≤ b then none
  else some (tt ++ [b], bzAddAt counts b 1)
theorem bzEmitLiteralModel_accept (tt counts : List Nat) (blockSize b : Nat)
    (hlen : tt.length < blockSize) (hb : b < counts.length) :
    bzEmitLiteralModel tt counts blockSize b =
      some (tt ++ [b], bzAddAt counts b 1) := by
  unfold bzEmitLiteralModel
  rw [if_neg (by omega), if_neg (by omega)]
theorem bzEmitLiteralModel_accept_props (tt counts : List Nat) (blockSize b : Nat)
    (hlen : tt.length < blockSize) (hb : b < counts.length) :
    (tt ++ [b]).length = tt.length + 1 ∧
      (tt ++ [b]).length ≤ blockSize ∧
      bzListSum (bzAddAt counts b 1) = bzListSum counts + 1 ∧
      (bzAddAt counts b 1).length = counts.length ∧
      b ∈ tt ++ [b] := by
  refine ⟨?_, ?_, bzListSum_bzAddAt counts b 1 hb,
    bzAddAt_length counts b 1, ?_⟩
  · simp
  · simp; omega
  · simp
def bzEmitRepeatModel (tt counts : List Nat) (blockSize b repCount : Nat) :
    Option (List Nat × List Nat) :=
  if repCount > blockSize - tt.length then none
  else if counts.length ≤ b then none
  else some (tt ++ List.replicate repCount b, bzAddAt counts b repCount)
theorem bzEmitRepeatModel_accept (tt counts : List Nat) (blockSize b repCount : Nat)
    (hfit : repCount ≤ blockSize - tt.length) (hb : b < counts.length) :
    bzEmitRepeatModel tt counts blockSize b repCount =
      some (tt ++ List.replicate repCount b, bzAddAt counts b repCount) := by
  unfold bzEmitRepeatModel
  rw [if_neg (by omega), if_neg (by omega)]
theorem bzEmitRepeatModel_accept_props (tt counts : List Nat) (blockSize b repCount : Nat)
    (hlen : tt.length ≤ blockSize) (hfit : repCount ≤ blockSize - tt.length)
    (hb : b < counts.length) :
    (tt ++ List.replicate repCount b).length = tt.length + repCount ∧
      (tt ++ List.replicate repCount b).length ≤ blockSize ∧
      bzListSum (bzAddAt counts b repCount) = bzListSum counts + repCount ∧
      (bzAddAt counts b repCount).length = counts.length := by
  refine ⟨?_, ?_, bzListSum_bzAddAt counts b repCount hb,
    bzAddAt_length counts b repCount⟩
  · simp
  · simp; omega
-- cumulative BWT counts
def bzCumSumAux (acc : Nat) : List Nat → List Nat
  | [] => []
  | x :: xs => acc :: bzCumSumAux (acc + x) xs
def bzCumSum (xs : List Nat) : List Nat := bzCumSumAux 0 xs
theorem bzCumSumAux_length (acc : Nat) (xs : List Nat) :
    (bzCumSumAux acc xs).length = xs.length := by
  induction xs generalizing acc with
  | nil => rfl
  | cons x xs ih => simp [bzCumSumAux, ih]
theorem bzCumSum_length (xs : List Nat) : (bzCumSum xs).length = xs.length :=
  bzCumSumAux_length 0 xs
theorem bzCumSumAux_le_sum (acc : Nat) (xs : List Nat) (x : Nat)
    (hx : x ∈ bzCumSumAux acc xs) : x ≤ acc + bzListSum xs := by
  induction xs generalizing acc with
  | nil => simp [bzCumSumAux] at hx
  | cons y ys ih =>
      simp only [bzCumSumAux, List.mem_cons] at hx
      rcases hx with hx | hx
      · subst hx
        simp [bzListSum]
      · have hrec := ih (acc + y) hx
        simp [bzListSum] at hrec ⊢
        omega
theorem bzCumSum_le_sum (xs : List Nat) (x : Nat)
    (hx : x ∈ bzCumSum xs) : x ≤ bzListSum xs := by
  simpa using bzCumSumAux_le_sum 0 xs x hx
-- RLE1 state
structure BzRle1State where
  lastByte : Nat
  hasLast : Bool
  byteRepeats : Nat
  repeats : Nat
  deriving DecidableEq, Repr
def bzRle1FeedByte (st : BzRle1State) (b : Nat) : BzRle1State × List Nat :=
  if st.byteRepeats = 3 then
    ({ st with byteRepeats := 0, repeats := b }, [])
  else
    let br := if st.hasLast && st.lastByte = b then st.byteRepeats + 1 else 0
    ({ st with lastByte := b, hasLast := true, byteRepeats := br }, [b])
def bzRle1Step (st : BzRle1State) (b : Nat) : BzRle1State × List Nat :=
  if 0 < st.repeats then
    let reset : BzRle1State :=
      { lastByte := 0, hasLast := false, byteRepeats := 0, repeats := 0 }
    let fed := bzRle1FeedByte reset b
    (fed.1, List.replicate st.repeats st.lastByte ++ fed.2)
  else bzRle1FeedByte st b
def bzRle1Drain (st : BzRle1State) : List Nat :=
  if 0 < st.repeats then List.replicate st.repeats st.lastByte else []
def bzRle1StepList (st : BzRle1State) : List Nat → BzRle1State × List Nat
  | [] => (st, [])
  | b :: bs =>
      let p := bzRle1Step st b
      let q := bzRle1StepList p.1 bs
      (q.1, p.2 ++ q.2)
theorem bzRle1FeedByte_three (st : BzRle1State) (b : Nat)
    (h : st.byteRepeats = 3) :
    (bzRle1FeedByte st b).1.repeats = b ∧
      (bzRle1FeedByte st b).1.byteRepeats = 0 ∧
      (bzRle1FeedByte st b).2 = [] := by
  unfold bzRle1FeedByte
  rw [if_pos h]
  simp
theorem bzRle1FeedByte_append (st : BzRle1State) (b : Nat)
    (h : st.byteRepeats ≠ 3) :
    (bzRle1FeedByte st b).1.lastByte = b ∧
      (bzRle1FeedByte st b).1.hasLast = true ∧
      (bzRle1FeedByte st b).1.repeats = st.repeats ∧
      (bzRle1FeedByte st b).2 = [b] := by
  unfold bzRle1FeedByte
  rw [if_neg h]
  simp
theorem bzRle1EncodedRun (b c : Nat) :
    let st0 : BzRle1State :=
      { lastByte := 0, hasLast := false, byteRepeats := 0, repeats := 0 }
    let res := bzRle1StepList st0 [b, b, b, b, c]
    res.1.repeats = c ∧
      res.1.lastByte = b ∧
      res.1.hasLast = true ∧
      res.2 = [b, b, b, b] ∧
      bzRle1Drain res.1 = List.replicate c b := by
  simp [bzRle1StepList, bzRle1Step, bzRle1FeedByte, bzRle1Drain]

-- canonical code construction model
def bzCodeValid (lengths : List Nat) : Bool :=
  decide (2 ≤ lengths.length) &&
    lengths.all (fun l => decide (1 ≤ l ∧ l ≤ 20))
theorem bzCodeValid_iff (lengths : List Nat) :
    bzCodeValid lengths = true ↔
      2 ≤ lengths.length ∧ ∀ l ∈ lengths, 1 ≤ l ∧ l ≤ 20 := by
  unfold bzCodeValid
  simp only [Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true]
def bzCollectLen (xs : List Nat) (len idx : Nat) : List (Nat × Nat) :=
  match xs with
  | [] => []
  | x :: rest =>
      (if x = len then [(len, idx)] else []) ++ bzCollectLen rest len (idx + 1)
theorem bzCollectLen_mem (xs : List Nat) (len idx : Nat) (p : Nat × Nat)
    (h : p ∈ bzCollectLen xs len idx) :
    p.1 = len ∧ idx ≤ p.2 ∧ p.2 < idx + xs.length := by
  induction xs generalizing idx with
  | nil => simp [bzCollectLen] at h
  | cons x rest ih =>
      unfold bzCollectLen at h
      by_cases hx : x = len
      · rw [if_pos hx] at h
        rw [List.mem_append] at h
        rcases h with hhead | hrest
        · simp only [List.mem_singleton] at hhead
          subst p
          simp
        · have hr := ih (idx + 1) hrest
          rcases hr with ⟨hp1, hle, hlt⟩
          refine ⟨hp1, by omega, ?_⟩
          simp only [List.length_cons]
          omega
      · rw [if_neg hx] at h
        simp only [List.nil_append] at h
        have hr := ih (idx + 1) h
        rcases hr with ⟨hp1, hle, hlt⟩
        refine ⟨hp1, by omega, ?_⟩
        simp only [List.length_cons]
        omega
def bzSortedSymbolsFuel (lengths : List Nat) : Nat → Nat → List (Nat × Nat)
  | 0, _ => []
  | fuel + 1, len =>
      if len > 20 then []
      else bzCollectLen lengths len 0 ++ bzSortedSymbolsFuel lengths fuel (len + 1)
def bzSortedSymbols (lengths : List Nat) : List (Nat × Nat) :=
  bzSortedSymbolsFuel lengths 20 1
theorem bzSortedSymbolsFuel_mem (lengths : List Nat) (fuel len : Nat)
    (hlenpos : 1 ≤ len) (p : Nat × Nat)
    (h : p ∈ bzSortedSymbolsFuel lengths fuel len) :
    1 ≤ p.1 ∧ p.1 ≤ 20 ∧ p.2 < lengths.length := by
  induction fuel generalizing len with
  | zero => simp [bzSortedSymbolsFuel] at h
  | succ f ih =>
      unfold bzSortedSymbolsFuel at h
      by_cases h20 : len > 20
      · rw [if_pos h20] at h; simp at h
      · rw [if_neg h20] at h
        rw [List.mem_append] at h
        rcases h with hc | hr
        · have hc' := bzCollectLen_mem lengths len 0 p hc
          rcases hc' with ⟨hp1, _, hbound⟩
          refine ⟨?_, ?_, ?_⟩
          · rw [hp1]; exact hlenpos
          · rw [hp1]; omega
          · omega
        · have hrec := ih (len + 1) (by omega) hr
          rcases hrec with ⟨h1, h2, h3⟩
          exact ⟨h1, h2, h3⟩
theorem bzSortedSymbols_mem (lengths : List Nat) (p : Nat × Nat)
    (h : p ∈ bzSortedSymbols lengths) :
    1 ≤ p.1 ∧ p.1 ≤ 20 ∧ p.2 < lengths.length :=
  bzSortedSymbolsFuel_mem lengths 20 1 (by omega) p h
def bzListReverse : List (Nat × Nat) → List (Nat × Nat)
  | [] => []
  | x :: xs => bzListReverse xs ++ [x]
def bzAssignCodesFuel (curLen curCode : Nat) :
    List (Nat × Nat) → List (Nat × Nat × Nat) × Nat
  | [] => ([], curCode)
  | p :: rest =>
      let cl := if p.1 < curLen then p.1 else curLen
      let (tail, next) :=
        bzAssignCodesFuel cl (curCode + (1 <<< (32 - cl))) rest
      ((curCode, cl, p.2) :: tail, next)
def bzInsertCode (c : Nat × Nat × Nat) : List (Nat × Nat × Nat) →
    List (Nat × Nat × Nat)
  | [] => [c]
  | d :: rest =>
      if c.1 < d.1 then c :: d :: rest else d :: bzInsertCode c rest
def bzSortCodes : List (Nat × Nat × Nat) → List (Nat × Nat × Nat)
  | [] => []
  | c :: rest => bzInsertCode c (bzSortCodes rest)
def bzCanonicalCodes (lengths : List Nat) : List (Nat × Nat × Nat) :=
  let sorted := bzSortedSymbols lengths
  bzSortCodes (bzAssignCodesFuel 32 0 (bzListReverse sorted)).1
def bzBuildHuffmanModel (lengths : List Nat) : Option BzTree :=
  if bzCodeValid lengths then
    bzBuildNodeFuel 32 0 (bzCanonicalCodes lengths)
  else none
theorem bzBuildHuffmanModel_invalid (lengths : List Nat)
    (h : bzCodeValid lengths = false) :
    bzBuildHuffmanModel lengths = none := by
  unfold bzBuildHuffmanModel
  rw [if_neg (by simp [h])]
theorem bzBuildHuffmanModel_leaves_length (lengths : List Nat) (t : BzTree)
    (h : bzBuildHuffmanModel lengths = some t) :
    (bzTreeLeaves t).length = (bzCanonicalCodes lengths).length := by
  unfold bzBuildHuffmanModel at h
  by_cases hv : bzCodeValid lengths = true
  · rw [if_pos hv] at h
    exact bzBuildNodeFuel_leaves_length 32 0 (bzCanonicalCodes lengths) t h
  · have hfalse : bzCodeValid lengths = false := by
      cases hb : bzCodeValid lengths with
      | false => rfl
      | true => exact absurd hb hv
    rw [if_neg (by simp [hfalse])] at h
    simp at h
-- stream magic dispatch and final CRC check
def bzMagicKind (magic : Nat) : Nat :=
  if magic = 0x314159265359 then 1
  else if magic = 0x177245385090 then 2 else 0
theorem bzMagicKind_block : bzMagicKind 0x314159265359 = 1 := by decide
theorem bzMagicKind_final : bzMagicKind 0x177245385090 = 2 := by decide
theorem bzMagicKind_bad (m : Nat)
    (h1 : m ≠ 0x314159265359) (h2 : m ≠ 0x177245385090) :
    bzMagicKind m = 0 := by
  unfold bzMagicKind
  simp [h1, h2]
theorem bzMagic_block_ne_final : 0x314159265359 ≠ 0x177245385090 := by decide
def bzStreamFinalCrcOK (fileCrc wantCrc : Nat) : Bool := decide (fileCrc = wantCrc)
theorem bzStreamFinalCrcOK_true (fileCrc wantCrc : Nat) (h : fileCrc = wantCrc) :
    bzStreamFinalCrcOK fileCrc wantCrc = true := by
  unfold bzStreamFinalCrcOK
  simp [h]
theorem bzStreamFinalCrcOK_false (fileCrc wantCrc : Nat) (h : fileCrc ≠ wantCrc) :
    bzStreamFinalCrcOK fileCrc wantCrc = false := by
  unfold bzStreamFinalCrcOK
  simp [h]





/-! ## W6: distance table selection spec and fixed-bit encoding lengths -/

theorem pickTableIndex_go_spec (bases : List Nat) (value : Nat) :
    ∀ (i f : Nat), i < bases.length → i + f = bases.length →
      (∀ k, i ≤ k → k + 1 < bases.length →
        bases.getD k 0 ≤ bases.getD (k + 1) 0) →
      bases.getD i 0 ≤ value →
      let j := pickTableIndex.go bases value f i
      j < bases.length ∧ bases.getD j 0 ≤ value ∧
        (j + 1 = bases.length ∨
          (j + 1 < bases.length ∧ value < bases.getD (j + 1) 0)) := by
  intro i f
  induction f generalizing i with
  | zero =>
      intro hi hlen _ _
      omega
  | succ f ih =>
      intro hi hlen hmono hlo
      rw [pickTableIndex.go.eq_2]
      by_cases hc : i + 1 < bases.length ∧ value ≥ bases.getD (i + 1) 0
      · rw [if_pos hc]
        exact ih (i + 1) (by omega) (by omega)
          (fun k hk hklt => hmono k (by omega) hklt) hc.2
      · rw [if_neg hc]
        refine ⟨hi, hlo, ?_⟩
        by_cases hnext : i + 1 < bases.length
        · right
          refine ⟨hnext, ?_⟩
          have hnotge : ¬ value ≥ bases.getD (i + 1) 0 := by
            intro hge
            exact hc ⟨hnext, hge⟩
          omega
        · left
          omega

theorem lengthBasesAdjacent (k : Nat) (hk : k + 1 < lengthBases.length) :
    lengthBases.getD k 0 ≤ lengthBases.getD (k + 1) 0 := by
  have hk28 : k < 28 := by have := hk; rw [lengthBases_length] at this; omega
  have hmem : k ∈ List.range 28 := List.mem_range.mpr hk28
  have hall : (List.range 28).all (fun k =>
      decide (lengthBases.getD k 0 ≤ lengthBases.getD (k + 1) 0)) = true := by decide
  exact of_decide_eq_true ((List.all_eq_true.mp hall) k hmem)

theorem distanceBasesAdjacent (k : Nat) (hk : k + 1 < distanceBases.length) :
    distanceBases.getD k 0 ≤ distanceBases.getD (k + 1) 0 := by
  have hk29 : k < 29 := by have := hk; rw [distanceBases_length] at this; omega
  have hmem : k ∈ List.range 29 := List.mem_range.mpr hk29
  have hall : (List.range 29).all (fun k =>
      decide (distanceBases.getD k 0 ≤ distanceBases.getD (k + 1) 0)) = true := by decide
  exact of_decide_eq_true ((List.all_eq_true.mp hall) k hmem)

theorem distanceBaseNext_exact (i : Nat) (hi : i < 30) :
    distanceBases.getD i 0 + 2 ^ distanceExtras.getD i 0 =
      (if i + 1 < 30 then distanceBases.getD (i + 1) 0 else 32769) := by
  have hmem : i ∈ List.range 30 := List.mem_range.mpr hi
  have hall : (List.range 30).all (fun i =>
      decide (distanceBases.getD i 0 + 2 ^ distanceExtras.getD i 0 ==
        (if i + 1 < 30 then distanceBases.getD (i + 1) 0 else 32769))) = true := by decide
  exact of_decide_eq_true ((List.all_eq_true.mp hall) i hmem)

theorem distanceBases_getD_zero : distanceBases.getD 0 0 = 1 := by decide

theorem distanceIndex_spec (d : Nat) (h1 : 1 ≤ d) (h32768 : d ≤ 32768) :
    let i := pickTableIndex distanceBases d
    i < 30 ∧ distanceBases.getD i 0 ≤ d ∧
      (i = 29 ∨ d < distanceBases.getD (i + 1) 0) ∧
      d - distanceBases.getD i 0 < 2 ^ distanceExtras.getD i 0 := by
  have hgo := pickTableIndex_go_spec distanceBases d 0 distanceBases.length
    (by rw [distanceBases_length]; decide)
    (by simp)
    (fun k _ hklt => distanceBasesAdjacent k (by simpa [distanceBases_length] using hklt))
    (by rw [distanceBases_getD_zero]; exact h1)
  unfold pickTableIndex
  dsimp only
  have hgo' := hgo
  dsimp only at hgo'
  generalize hjg : pickTableIndex.go distanceBases d distanceBases.length 0 = j at hgo' ⊢
  have hlen : distanceBases.length = 30 := distanceBases_length
  rcases hgo' with ⟨hlt, hbase, hnext⟩
  have hj30 : j < 30 := by omega
  refine ⟨hj30, hbase, ?_, ?_⟩
  · rcases hnext with h | h
    · left; omega
    · right
      have h1' : j + 1 < distanceBases.length := h.1
      have h2' : d < distanceBases.getD (j + 1) 0 := h.2
      rw [hlen] at h1'
      exact h2'
  · have hbound := distanceBaseNext_exact j hj30
    rcases hnext with h | h
    · have hj29 : j = 29 := by omega
      rw [hj29] at hbound hbase ⊢
      have hb : distanceBases.getD 29 0 = 24577 := distanceBases_last
      have he : distanceExtras.getD 29 0 = 13 := distanceExtras_last
      rw [hb, he] at hbound ⊢
      rw [hb] at hbase
      have h2 : (2 : Nat) ^ 13 = 8192 := by decide
      rw [h2] at hbound ⊢
      omega
    · have h1' : j + 1 < 30 := by rw [← hlen]; exact h.1
      have hif : (if j + 1 < 30 then distanceBases.getD (j + 1) 0 else 32769)
          = distanceBases.getD (j + 1) 0 := if_pos h1'
      rw [hif] at hbound
      omega

/-- `compression_write_distance` bit emission (`compression.x:310-322`):
    five reversed index bits then the distance extra bits. -/
def writeFixedDistanceModel (w : BWState) (d : Nat) : BWState :=
  let i := pickTableIndex distanceBases d
  let w1 := bwWriteBitsCore w (reverseBits i 5) 5
  let extra := distanceExtras.getD i 0
  if extra > 0 then bwWriteBitsCore w1 (d - distanceBases.getD i 0) extra else w1

theorem writeFixedDistanceModel_bitlen (w : BWState) (d : Nat)
    (hcanon : bwCanon w) (h1 : 1 ≤ d) (h32768 : d ≤ 32768) :
    bwCanon (writeFixedDistanceModel w d) ∧
      bwStreamLen (writeFixedDistanceModel w d) =
        bwStreamLen w + 5 + distanceExtras.getD (pickTableIndex distanceBases d) 0 := by
  unfold writeFixedDistanceModel
  dsimp only
  have h5 := bwWriteBitsCore_spec w (reverseBits (pickTableIndex distanceBases d) 5) 5 hcanon
  by_cases hx : distanceExtras.getD (pickTableIndex distanceBases d) 0 > 0
  · rw [if_pos hx]
    have h2 := bwWriteBitsCore_spec
      (bwWriteBitsCore w (reverseBits (pickTableIndex distanceBases d) 5) 5)
      (d - distanceBases.getD (pickTableIndex distanceBases d) 0)
      (distanceExtras.getD (pickTableIndex distanceBases d) 0) h5.1
    refine ⟨h2.1, ?_⟩
    have hl := h2.2.2.1
    have hl5 := h5.2.2.1
    omega
  · rw [if_neg hx]
    refine ⟨h5.1, ?_⟩
    have hl5 := h5.2.2.1
    have hz : distanceExtras.getD (pickTableIndex distanceBases d) 0 = 0 := by omega
    rw [hz]
    omega

/-- `compression_write_length` (`compression.x:296-308`): fixed symbol code for
    `257 + index` then the length extra bits. -/
def writeFixedLengthModel (w : BWState) (len : Nat) : BWState :=
  let i := pickTableIndex lengthBases len
  let w1 := fixedWriteSymbolModel w (257 + i)
  let extra := lengthExtras.getD i 0
  if extra > 0 then bwWriteBitsCore w1 (len - lengthBases.getD i 0) extra else w1

theorem writeFixedLengthModel_bitlen (w : BWState) (len : Nat)
    (hcanon : bwCanon w) (h3 : 3 ≤ len) (h258 : len ≤ 258) :
    bwCanon (writeFixedLengthModel w len) ∧
      bwStreamLen (writeFixedLengthModel w len) =
        bwStreamLen w + fixedSymbolLength (257 + pickTableIndex lengthBases len) +
          lengthExtras.getD (pickTableIndex lengthBases len) 0 := by
  unfold writeFixedLengthModel
  dsimp only
  have hidx := lengthIndex_spec len h3 h258
  have hfix : fixedWriteSymbolModel w (257 + pickTableIndex lengthBases len) =
      bwWriteBitsCore w (reverseBits (fixedSymbolCode (257 + pickTableIndex lengthBases len))
        (fixedSymbolLength (257 + pickTableIndex lengthBases len)))
        (fixedSymbolLength (257 + pickTableIndex lengthBases len)) := rfl
  have h1 := bwWriteBitsCore_spec w
    (reverseBits (fixedSymbolCode (257 + pickTableIndex lengthBases len))
      (fixedSymbolLength (257 + pickTableIndex lengthBases len)))
    (fixedSymbolLength (257 + pickTableIndex lengthBases len)) hcanon
  rw [← hfix] at h1
  by_cases hx : lengthExtras.getD (pickTableIndex lengthBases len) 0 > 0
  · rw [if_pos hx]
    have h2 := bwWriteBitsCore_spec
      (fixedWriteSymbolModel w (257 + pickTableIndex lengthBases len))
      (len - lengthBases.getD (pickTableIndex lengthBases len) 0)
      (lengthExtras.getD (pickTableIndex lengthBases len) 0) h1.1
    refine ⟨h2.1, ?_⟩
    have hl := h2.2.2.1
    have hl1 := h1.2.2.1
    omega
  · rw [if_neg hx]
    refine ⟨h1.1, ?_⟩
    have hz : lengthExtras.getD (pickTableIndex lengthBases len) 0 = 0 := by omega
    rw [hz]
    have hl1 := h1.2.2.1
    omega

/-- Decoder companion for length symbols (`compression_inflate_codes`). -/
def decodeLengthBitsModel (r : BRState) (sym : Nat) : Option (Nat × BRState) :=
  if 257 ≤ sym ∧ sym ≤ 285 then
    let i := sym - 257
    let base := lengthBases.getD i 0
    let extra := lengthExtras.getD i 0
    match brReadBitsCore r extra with
    | none => none
    | some p => some (base + p.1, p.2)
  else none

theorem decodeLengthBitsModel_none_of_bad_symbol (r : BRState) (sym : Nat)
    (h : ¬ (257 ≤ sym ∧ sym ≤ 285)) :
    decodeLengthBitsModel r sym = none := by
  unfold decodeLengthBitsModel
  rw [if_neg h]

theorem decodeLengthBitsModel_some_spec (r : BRState) (sym : Nat) (len : Nat) (r' : BRState)
    (hcanon : brCanon r) (h : decodeLengthBitsModel r sym = some (len, r')) :
    257 ≤ sym ∧ sym ≤ 285 ∧
      lengthBases.getD (sym - 257) 0 ≤ len ∧
      len < lengthBases.getD (sym - 257) 0 + 2 ^ lengthExtras.getD (sym - 257) 0 ∧
      brCanon r' ∧ brLen r' = brLen r - lengthExtras.getD (sym - 257) 0 := by
  unfold decodeLengthBitsModel at h
  by_cases hsym : 257 ≤ sym ∧ sym ≤ 285
  · rw [if_pos hsym] at h
    dsimp only at h
    cases hb : brReadBitsCore r (lengthExtras.getD (sym - 257) 0) with
    | none => rw [hb] at h; simp at h
    | some p =>
        rw [hb] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hlen, hr⟩
        subst len; subst r'
        have hs := brReadBitsCore_some_spec' r (lengthExtras.getD (sym - 257) 0) p.1 p.2
          hcanon hb
        exact ⟨hsym.1, hsym.2, by omega, by omega, hs.2.2.1, hs.2.2.2⟩
  · rw [if_neg hsym] at h; simp at h

/-- Concrete fixed length-symbol example: write `258` (symbol 285) and read
    the first symbol back after aligning. -/
def fixedDecodeFirstSymbol (bytes : List Nat) : Option (Nat × BRState) :=
  fixedDecodeSymbol (brEmpty bytes)

theorem writeFixedLengthModel_258_symbol :
    let w := writeFixedLengthModel bwEmpty 258
    (match fixedDecodeFirstSymbol (bwToBytes w) with
      | some (s, _) => s
      | none => 0) = 285 ∧
    bwStreamLen w = 8 := by decide

/-- Writing a length then decoding its symbol and extra bits recovers the
    length, for every length in 3..258 (exhaustive finite check). -/
def lengthRoundtripCheck (len : Nat) : Bool :=
  match fixedDecodeSymbol (brEmpty (bwToBytes (writeFixedLengthModel bwEmpty len))) with
  | none => false
  | some (sym, r1) =>
      match decodeLengthBitsModel r1 sym with
      | none => false
      | some (l, _) => decide (l = len)

theorem lengthRoundtripCheck_all :
    (List.range 256).all (fun k => lengthRoundtripCheck (k + 3)) = true := by
  decide

theorem writeFixedLengthModel_decode_roundtrip (len : Nat)
    (h3 : 3 ≤ len) (h258 : len ≤ 258) :
    ∃ sym r1 l r2,
      fixedDecodeSymbol (brEmpty (bwToBytes (writeFixedLengthModel bwEmpty len))) =
        some (sym, r1) ∧
      decodeLengthBitsModel r1 sym = some (l, r2) ∧ l = len := by
  have hmem : len - 3 ∈ List.range 256 := List.mem_range.mpr (by omega)
  have hall := (List.all_eq_true.mp lengthRoundtripCheck_all) (len - 3) hmem
  have heq : len - 3 + 3 = len := by omega
  unfold lengthRoundtripCheck at hall
  cases hs : fixedDecodeSymbol (brEmpty (bwToBytes (writeFixedLengthModel bwEmpty (len - 3 + 3)))) with
  | none => rw [hs] at hall; simp at hall
  | some p =>
      rw [hs] at hall
      dsimp only at hall
      cases hd : decodeLengthBitsModel p.2 p.1 with
      | none => rw [hd] at hall; simp at hall
      | some q =>
          rw [hd] at hall
          have hq := of_decide_eq_true hall
          refine ⟨p.1, p.2, q.1, q.2, ?_, ?_, ?_⟩
          · rw [← heq]; exact hs
          · exact hd
          · rw [← heq]; exact hq


/-! ## W6: DEFLATE block framing, stored multi-block roundtrip, and Huffman symbol-count bounds -/

def deflateBlockHeaderBits (isFinal : Bool) (btype : Nat) : Nat :=
  (if isFinal then 1 else 0) ||| ((btype &&& 3) <<< 1)

theorem deflateBlockHeaderBits_lt8 (isFinal : Bool) (btype : Nat) :
    deflateBlockHeaderBits isFinal btype < 8 := by
  have hsh : (btype &&& 3) <<< 1 ≤ 6 := by
    have h0 : btype &&& 3 ≤ 3 := Nat.and_le_right
    rw [Nat.shiftLeft_eq]; omega
  have hlt6 : (btype &&& 3) <<< 1 < 8 := by omega
  unfold deflateBlockHeaderBits
  have hor := Nat.or_lt_two_pow (x := (if isFinal then (1 : Nat) else 0))
    (y := (btype &&& 3) <<< 1) (n := 3) (by cases isFinal <;> decide) (by simpa using hlt6)
  simpa using hor

theorem deflateBlockHeaderBits_examples :
    deflateBlockHeaderBits true 1 = 3 ∧ deflateBlockHeaderBits false 0 = 0 ∧
      deflateBlockHeaderBits true 2 = 5 ∧ deflateBlockHeaderBits false 1 = 2 := by decide

/-- Fixed-block header write then align: the first two low bits encode
    BFINAL/BTYPE 01 as the source emits `1, 1, 2` (`compression.x:572-573`). -/
def fixedBlockStartWriter : BWState :=
  bwAlign (bwWriteBitsCore (bwWriteBitsCore bwEmpty 1 1) 1 2)

theorem fixedBlockStartWriter_data : fixedBlockStartWriter.data = [3] := by decide

/-- Stored-block writer model: header bits, align, 4-byte LEN/NLEN, payload. -/
def deflateStoredChunkWriter (isFinal : Bool) (payload : List Nat) : List Nat :=
  storedBlockBytes isFinal payload

theorem storedBlockHeaderBit0 (isFinal : Bool) (len : Nat) :
    (deflateBlockHeaderBits isFinal 0) = (if isFinal then 1 else 0) := by
  unfold deflateBlockHeaderBits
  cases isFinal <;> decide

/-- A stored block emitted by `deflateStoredModel` decodes back to the same
    payload via `inflateStoredModel` (the concrete per-chunk roundtrip). -/
theorem storedChunk_decode_roundtrip (isFinal : Bool) (payload : List Nat)
    (maxOut : Nat) (hlen : payload.length < 65536) (hmax : payload.length ≤ maxOut) :
    ∃ out pos, inflateStoredModel (storedBlockBytes isFinal payload) 1 [] maxOut =
      some (out, pos) ∧ out = maskBytes payload ∧ pos = 5 + payload.length := by
  have h := inflateStoredModel_storedBlockBytes isFinal payload maxOut hlen hmax
  exact ⟨maskBytes payload, 5 + payload.length, h, rfl, rfl⟩

/-- Huffman symbol count table sums to the number of nonzero-length entries
    for the concrete fixed table. -/
theorem huffCountsModel_fixed_sum :
    (huffCountsModel fixedLiteralLengths 9).getD 7 0 +
      (huffCountsModel fixedLiteralLengths 9).getD 8 0 +
      (huffCountsModel fixedLiteralLengths 9).getD 9 0 = 288 := by decide

theorem huffCountsModel_fixed_vals :
    (huffCountsModel fixedLiteralLengths 9).getD 7 0 = 24 ∧
      (huffCountsModel fixedLiteralLengths 9).getD 8 0 = 152 ∧
      (huffCountsModel fixedLiteralLengths 9).getD 9 0 = 112 := by decide

/-- Symbols of a length-2 complete table are exactly 0..3 in index order. -/
theorem huffSymbolsModel_two_bit_example :
    huffSymbolsModel [2, 2, 2, 2] 2 = [0, 1, 2, 3] := by decide

/-- Kraft-valid build for the 2-bit table: counts `[0,0,4]` / max 2. -/
theorem huffBuildModel_two_bit :
    huffBuildModel [2, 2, 2, 2] 2 = some ([0, 0, 4], [0, 1, 2, 3], 2) := by decide

/-- Huffman decoder on an empty reader fails: the first `brReadBitsCore 1`
    returns `none`. -/
theorem huffDecodeFrom_empty_reader (counts symbols : List Nat) (maxBits : Nat)
    (first symbolIndex length code fuel : Nat) :
    huffDecodeFrom counts symbols maxBits (brEmpty []) first symbolIndex length code fuel = none := by
  cases fuel with
  | zero => rfl
  | succ fuel =>
      unfold huffDecodeFrom
      by_cases hlt : maxBits < length
      · rw [if_pos hlt]
      · rw [if_neg hlt]
        have hbr : brReadBitsCore (brEmpty []) 1 = none := by decide
        simp only [hbr]

theorem huffDecodeModel_empty_reader (counts symbols : List Nat) (maxBits : Nat) :
    huffDecodeModel counts symbols maxBits (brEmpty []) = none := by
  unfold huffDecodeModel
  by_cases hz : maxBits ≤ 0
  · rw [if_pos hz]
  · rw [if_neg hz]
    exact huffDecodeFrom_empty_reader counts symbols maxBits 0 0 1 0 maxBits

theorem huffDecodeModel_no_symbols (counts : List Nat) (maxBits : Nat)
    (r : BRState) (hcanon : brCanon r) (hne : maxBits ≠ 0)
    (hzero : ∀ l, 1 ≤ l → l ≤ maxBits → counts.getD l 0 = 0) :
    huffDecodeModel counts [] maxBits r = none := by
  unfold huffDecodeModel
  by_cases hz : maxBits ≤ 0
  · omega
  · rw [if_neg hz]
    suffices h : ∀ (fuel : Nat) (r : BRState) (first symbolIndex length code : Nat),
        1 ≤ length → maxBits + 1 - length ≤ fuel →
        huffDecodeFrom counts [] maxBits r first symbolIndex length code fuel = none by
      exact h maxBits r 0 0 1 0 (by decide) (by omega)
    intro fuel
    induction fuel with
    | zero =>
        intro r first symbolIndex length code hlen1 hle
        rfl
    | succ fuel ih =>
        intro r first symbolIndex length code hlen1 hle
        unfold huffDecodeFrom
        by_cases hlt : maxBits < length
        · rw [if_pos hlt]
        · rw [if_neg hlt]
          cases hb : brReadBitsCore r 1 with
          | none => simp
          | some p =>
              dsimp only
              by_cases hhit : first ≤ ((code <<< 1) ||| p.1) ∧
                  ((code <<< 1) ||| p.1) - first < counts.getD length 0
              · have hcl : counts.getD length 0 = 0 := hzero length hlen1 (by omega)
                omega
              · rw [if_neg hhit]
                exact ih p.2 _ _ (length + 1) _ (by omega) (by omega)




/-! ## W6B: CRC-32 table-free model -/

def w6CrcBit (c : Nat) : Nat :=
  if (c &&& 1) = 1 then (c >>> 1) ^^^ 0xEDB88320 else c >>> 1

def w6CrcStep8 : Nat → Nat → Nat
  | 0, c => c
  | n + 1, c => w6CrcStep8 n (w6CrcBit c)

def w6CrcByte (c b : Nat) : Nat := w6CrcStep8 8 (c ^^^ (b &&& 255))

def w6CrcRaw (c : Nat) (data : List Nat) : Nat := data.foldl w6CrcByte c

def w6CrcUpdate (crc : Nat) (data : List Nat) : Nat :=
  w6CrcRaw (crc ^^^ 0xFFFFFFFF) data ^^^ 0xFFFFFFFF

theorem w6CrcBit_lt (c : Nat) (hc : c < 2 ^ 32) : w6CrcBit c < 2 ^ 32 := by
  unfold w6CrcBit
  by_cases hpar : (c &&& 1) = 1
  · rw [if_pos hpar]
    apply Nat.xor_lt_two_pow
    · exact Nat.lt_of_le_of_lt (Nat.shiftRight_le c 1) hc
    · decide
  · rw [if_neg hpar]
    exact Nat.lt_of_le_of_lt (Nat.shiftRight_le c 1) hc

theorem w6CrcStep8_lt (n c : Nat) (hc : c < 2 ^ 32) :
    w6CrcStep8 n c < 2 ^ 32 := by
  induction n generalizing c with
  | zero => exact hc
  | succ n ih => exact ih (w6CrcBit c) (w6CrcBit_lt c hc)

theorem w6CrcByte_lt (c b : Nat) (hc : c < 2 ^ 32) :
    w6CrcByte c b < 2 ^ 32 := by
  unfold w6CrcByte
  apply w6CrcStep8_lt
  apply Nat.xor_lt_two_pow
  · exact hc
  · exact Nat.and_lt_two_pow b (by decide : 255 < 2 ^ 32)

theorem w6CrcRaw_lt (data : List Nat) (c : Nat) (hc : c < 2 ^ 32) :
    w6CrcRaw c data < 2 ^ 32 := by
  unfold w6CrcRaw
  induction data generalizing c with
  | nil => exact hc
  | cons b rest ih =>
      simp only [List.foldl_cons]
      exact ih (w6CrcByte c b) (w6CrcByte_lt c b hc)

theorem w6CrcUpdate_lt (crc : Nat) (hcrc : crc < 2 ^ 32) (data : List Nat) :
    w6CrcUpdate crc data < 2 ^ 32 := by
  unfold w6CrcUpdate
  apply Nat.xor_lt_two_pow
  · apply w6CrcRaw_lt
    exact Nat.xor_lt_two_pow hcrc (by decide)
  · decide

theorem w6CrcRaw_append (c : Nat) (a b : List Nat) :
    w6CrcRaw c (a ++ b) = w6CrcRaw (w6CrcRaw c a) b := by
  unfold w6CrcRaw
  rw [List.foldl_append]

theorem w6CrcXorMask (x : Nat) : (x ^^^ 0xFFFFFFFF) ^^^ 0xFFFFFFFF = x := by
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem w6CrcUpdate_nil (crc : Nat) : w6CrcUpdate crc [] = crc := by
  unfold w6CrcUpdate w6CrcRaw
  simp [w6CrcXorMask]

theorem w6CrcUpdate_append (crc : Nat) (a b : List Nat) :
    w6CrcUpdate crc (a ++ b) = w6CrcUpdate (w6CrcUpdate crc a) b := by
  unfold w6CrcUpdate
  rw [w6CrcRaw_append]
  rw [w6CrcXorMask (w6CrcRaw (crc ^^^ 0xFFFFFFFF) a)]

theorem w6CrcUpdate_zero_bytes_nil : w6CrcUpdate 0 [] = 0 := w6CrcUpdate_nil 0

theorem w6CrcUpdate_check_123456789 :
    w6CrcUpdate 0 [49, 50, 51, 52, 53, 54, 55, 56, 57] = 0xCBF43926 := by
  decide

theorem w6CrcUpdate_check_empty_string : w6CrcUpdate 0 [] = 0 := by decide

theorem w6CrcUpdate_check_a :
    w6CrcUpdate 0 [97] = 0xE8B7BE43 := by decide


/-! ## W6B: zlib reader streaming state machine -/

structure W6ZlibReaderState where
  data : List Nat
  maxOut : Nat
  output : List Nat
  position : Nat
  loaded : Bool
  deriving DecidableEq, Repr

def w6ZlibReaderLoad (decompress : List Nat → Nat → Option (List Nat))
    (s : W6ZlibReaderState) : Option W6ZlibReaderState :=
  if s.loaded then some s
  else
    match decompress s.data s.maxOut with
    | none => none
    | some out => some { s with output := out, position := 0, loaded := true }

def w6ZlibReaderRead (decompress : List Nat → Nat → Option (List Nat))
    (s : W6ZlibReaderState) : Option (List Nat × W6ZlibReaderState) :=
  match w6ZlibReaderLoad decompress s with
  | none => none
  | some s1 =>
      some (s1.output.drop s1.position, { s1 with position := s1.output.length })

def w6ZlibReaderReset (s : W6ZlibReaderState) : W6ZlibReaderState :=
  { s with output := [], position := 0, loaded := false }

theorem w6ZlibReaderLoad_loaded
    (decompress : List Nat → Nat → Option (List Nat)) (s : W6ZlibReaderState)
    (h : s.loaded = true) :
    w6ZlibReaderLoad decompress s = some s := by
  unfold w6ZlibReaderLoad
  simp [h]

theorem w6ZlibReaderLoad_some_of_decompress
    (decompress : List Nat → Nat → Option (List Nat)) (s : W6ZlibReaderState)
    (out : List Nat) (h : s.loaded = false) (hd : decompress s.data s.maxOut = some out) :
    w6ZlibReaderLoad decompress s =
      some { s with output := out, position := 0, loaded := true } := by
  unfold w6ZlibReaderLoad
  simp [h, hd]

theorem w6ZlibReaderLoad_none_of_decompress
    (decompress : List Nat → Nat → Option (List Nat)) (s : W6ZlibReaderState)
    (h : s.loaded = false) (hd : decompress s.data s.maxOut = none) :
    w6ZlibReaderLoad decompress s = none := by
  unfold w6ZlibReaderLoad
  simp [h, hd]

theorem w6ZlibReaderLoad_some_loaded
    (decompress : List Nat → Nat → Option (List Nat)) (s s' : W6ZlibReaderState)
    (h : w6ZlibReaderLoad decompress s = some s') :
    s'.loaded = true ∧ s'.data = s.data ∧ s'.maxOut = s.maxOut := by
  unfold w6ZlibReaderLoad at h
  by_cases hl : s.loaded = true
  · rw [if_pos hl] at h
    injection h with heq
    subst heq
    exact ⟨hl, rfl, rfl⟩
  · have hf : s.loaded = false := by
      cases hb : s.loaded with
      | false => rfl
      | true => exact absurd hb hl
    rw [if_neg (by simp [hf])] at h
    cases hd : decompress s.data s.maxOut with
    | none => rw [hd] at h; simp at h
    | some out =>
        rw [hd] at h
        injection h with heq
        subst heq
        exact ⟨rfl, rfl, rfl⟩

theorem w6ZlibReaderRead_loaded
    (decompress : List Nat → Nat → Option (List Nat)) (s : W6ZlibReaderState)
    (h : s.loaded = true) :
    w6ZlibReaderRead decompress s =
      some (s.output.drop s.position, { s with position := s.output.length }) := by
  unfold w6ZlibReaderRead
  rw [w6ZlibReaderLoad_loaded decompress s h]

theorem w6ZlibReaderRead_none_of_decompress
    (decompress : List Nat → Nat → Option (List Nat)) (s : W6ZlibReaderState)
    (h : s.loaded = false) (hd : decompress s.data s.maxOut = none) :
    w6ZlibReaderRead decompress s = none := by
  unfold w6ZlibReaderRead
  rw [w6ZlibReaderLoad_none_of_decompress decompress s h hd]

theorem w6ZlibReaderRead_second_empty
    (decompress : List Nat → Nat → Option (List Nat)) (s : W6ZlibReaderState)
    (h : s.loaded = true) :
    let s1 := { s with position := s.output.length }
    w6ZlibReaderRead decompress s1 = some ([], s1) := by
  intro s1
  have hs1 : s1.loaded = true := h
  rw [w6ZlibReaderRead_loaded decompress s1 hs1]
  simp [s1]

theorem w6ZlibReaderReset_fields (s : W6ZlibReaderState) :
    (w6ZlibReaderReset s).output = [] ∧
      (w6ZlibReaderReset s).position = 0 ∧
      (w6ZlibReaderReset s).loaded = false ∧
      (w6ZlibReaderReset s).data = s.data ∧
      (w6ZlibReaderReset s).maxOut = s.maxOut := by
  simp [w6ZlibReaderReset]

theorem w6ZlibReaderReset_idem (s : W6ZlibReaderState) :
    w6ZlibReaderReset (w6ZlibReaderReset s) = w6ZlibReaderReset s := by
  simp [w6ZlibReaderReset]

theorem w6ZlibReaderReset_read_none
    (decompress : List Nat → Nat → Option (List Nat)) (s : W6ZlibReaderState)
    (hd : decompress s.data s.maxOut = none) :
    w6ZlibReaderRead decompress (w6ZlibReaderReset s) = none := by
  apply w6ZlibReaderRead_none_of_decompress
  · simp [w6ZlibReaderReset]
  · simpa [w6ZlibReaderReset] using hd

/-! ## W6B: gzip reader multistream state machine -/

structure W6GzipReaderState where
  data : List Nat
  maxOut : Nat
  multistream : Bool
  closed : Bool
  output : List Nat
  position : Nat
  loaded : Bool
  deriving DecidableEq, Repr

def w6GzipReaderLoad
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) : Option W6GzipReaderState :=
  if s.loaded then some s
  else
    match decompress s.data s.maxOut s.multistream with
    | none => none
    | some out => some { s with output := out, position := 0, loaded := true }

def w6GzipReaderRead
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) : Option (List Nat × W6GzipReaderState) :=
  if s.closed then none
  else
    match w6GzipReaderLoad decompress s with
    | none => none
    | some s1 =>
        some (s1.output.drop s1.position, { s1 with position := s1.output.length })

def w6GzipReaderSetMultistream (s : W6GzipReaderState) (b : Bool) :
    W6GzipReaderState :=
  if s.closed then s
  else if b = s.multistream then s
  else { s with multistream := b, output := [], position := 0, loaded := false }

def w6GzipReaderClose (s : W6GzipReaderState) : W6GzipReaderState :=
  { s with closed := true, output := [], position := 0, loaded := false }

def w6GzipReaderReset (s : W6GzipReaderState) (data : List Nat) :
    W6GzipReaderState :=
  { s with data := data, multistream := true, closed := false, output := [], position := 0, loaded := false }

theorem w6GzipReaderRead_closed
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) (h : s.closed = true) :
    w6GzipReaderRead decompress s = none := by
  unfold w6GzipReaderRead
  simp [h]

theorem w6GzipReaderRead_loaded
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) (hclosed : s.closed = false) (h : s.loaded = true) :
    w6GzipReaderRead decompress s =
      some (s.output.drop s.position, { s with position := s.output.length }) := by
  unfold w6GzipReaderRead w6GzipReaderLoad
  simp [hclosed, h]

theorem w6GzipReaderRead_none_of_load_none
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) (hclosed : s.closed = false)
    (h : w6GzipReaderLoad decompress s = none) :
    w6GzipReaderRead decompress s = none := by
  unfold w6GzipReaderRead
  rw [if_neg (by simp [hclosed]), h]

theorem w6GzipReaderRead_second_empty
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) (hclosed : s.closed = false) (h : s.loaded = true) :
    let s1 := { s with position := s.output.length }
    w6GzipReaderRead decompress s1 = some ([], s1) := by
  intro s1
  have hc : s1.closed = false := hclosed
  rw [w6GzipReaderRead_loaded decompress s1 hc h]
  simp [s1]

theorem w6GzipReaderSetMultistream_closed
    (s : W6GzipReaderState) (b : Bool) (h : s.closed = true) :
    w6GzipReaderSetMultistream s b = s := by
  unfold w6GzipReaderSetMultistream
  simp [h]

theorem w6GzipReaderSetMultistream_same
    (s : W6GzipReaderState) (b : Bool) (hclosed : s.closed = false)
    (hb : b = s.multistream) :
    w6GzipReaderSetMultistream s b = s := by
  unfold w6GzipReaderSetMultistream
  simp [hclosed, hb]

theorem w6GzipReaderSetMultistream_changed
    (s : W6GzipReaderState) (b : Bool) (hclosed : s.closed = false)
    (hb : b ≠ s.multistream) :
    w6GzipReaderSetMultistream s b =
      { s with multistream := b, output := [], position := 0, loaded := false } := by
  unfold w6GzipReaderSetMultistream
  simp [hclosed, hb]

theorem w6GzipReaderSetMultistream_changed_loaded
    (s : W6GzipReaderState) (b : Bool) (hclosed : s.closed = false)
    (hb : b ≠ s.multistream) :
    (w6GzipReaderSetMultistream s b).loaded = false ∧
      (w6GzipReaderSetMultistream s b).output = [] ∧
      (w6GzipReaderSetMultistream s b).position = 0 ∧
      (w6GzipReaderSetMultistream s b).multistream = b := by
  rw [w6GzipReaderSetMultistream_changed s b hclosed hb]
  simp

theorem w6GzipReaderClose_fields (s : W6GzipReaderState) :
    (w6GzipReaderClose s).closed = true ∧
      (w6GzipReaderClose s).loaded = false ∧
      (w6GzipReaderClose s).output = [] ∧
      (w6GzipReaderClose s).position = 0 := by
  simp [w6GzipReaderClose]

theorem w6GzipReaderClose_idem (s : W6GzipReaderState) :
    w6GzipReaderClose (w6GzipReaderClose s) = w6GzipReaderClose s := by
  simp [w6GzipReaderClose]

theorem w6GzipReaderRead_after_close
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) :
    w6GzipReaderRead decompress (w6GzipReaderClose s) = none := by
  apply w6GzipReaderRead_closed
  simp [w6GzipReaderClose]

theorem w6GzipReaderReset_fields (s : W6GzipReaderState) (data : List Nat) :
    (w6GzipReaderReset s data).closed = false ∧
      (w6GzipReaderReset s data).multistream = true ∧
      (w6GzipReaderReset s data).loaded = false ∧
      (w6GzipReaderReset s data).output = [] ∧
      (w6GzipReaderReset s data).position = 0 ∧
      (w6GzipReaderReset s data).data = data := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> simp [w6GzipReaderReset]

theorem w6GzipReaderLoad_some_of_decompress
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) (out : List Nat) (h : s.loaded = false)
    (hd : decompress s.data s.maxOut s.multistream = some out) :
    w6GzipReaderLoad decompress s =
      some { s with output := out, position := 0, loaded := true } := by
  unfold w6GzipReaderLoad
  simp [h, hd]

theorem w6GzipReaderReset_read_some
    (decompress : List Nat → Nat → Bool → Option (List Nat))
    (s : W6GzipReaderState) (data out : List Nat)
    (hd : decompress data s.maxOut true = some out) :
    w6GzipReaderRead decompress (w6GzipReaderReset s data) =
      some (out, { (w6GzipReaderReset s data) with output := out, position := out.length, loaded := true }) := by
  have hc : (w6GzipReaderReset s data).closed = false := by simp [w6GzipReaderReset]
  have hl : (w6GzipReaderReset s data).loaded = false := by simp [w6GzipReaderReset]
  have hload := w6GzipReaderLoad_some_of_decompress decompress
    (w6GzipReaderReset s data) out hl (by simpa [w6GzipReaderReset] using hd)
  unfold w6GzipReaderRead
  rw [if_neg (by simp [hc]), hload]
  simp [List.drop_zero]

theorem w6GzipReaderReset_setMultistream
    (s : W6GzipReaderState) (data : List Nat) (b : Bool) :
    w6GzipReaderSetMultistream (w6GzipReaderReset s data) b =
      { w6GzipReaderReset s data with multistream := b } := by
  unfold w6GzipReaderSetMultistream
  have hc : (w6GzipReaderReset s data).closed = false := by simp [w6GzipReaderReset]
  have hm : (w6GzipReaderReset s data).multistream = true := by simp [w6GzipReaderReset]
  cases b <;> simp [w6GzipReaderReset]

/-! ## W6B: zlib writer guards and concatenation -/

structure W6ZlibWriterState where
  buffer : List Nat
  level : Nat
  closed : Bool
  deriving DecidableEq, Repr

def w6ZlibWriterWrite (s : W6ZlibWriterState) (data : List Nat) :
    Option (Nat × W6ZlibWriterState) :=
  if s.closed then none
  else some (data.length, { s with buffer := s.buffer ++ data })

def w6ZlibWriterFlush (s : W6ZlibWriterState) : Option Nat :=
  if s.closed then none else some 0

def w6ZlibWriterClose (compress : Nat → List Nat → List Nat)
    (s : W6ZlibWriterState) : Option (List Nat × W6ZlibWriterState) :=
  if s.closed then none
  else some (compress s.level s.buffer, { s with buffer := [], closed := true })

theorem w6ZlibWriterWrite_closed (s : W6ZlibWriterState) (data : List Nat)
    (h : s.closed = true) : w6ZlibWriterWrite s data = none := by
  unfold w6ZlibWriterWrite
  simp [h]

theorem w6ZlibWriterWrite_open (s : W6ZlibWriterState) (data : List Nat)
    (h : s.closed = false) :
    w6ZlibWriterWrite s data =
      some (data.length, { s with buffer := s.buffer ++ data }) := by
  unfold w6ZlibWriterWrite
  simp [h]

theorem w6ZlibWriterWrite_nil (s : W6ZlibWriterState) (h : s.closed = false) :
    w6ZlibWriterWrite s [] = some (0, s) := by
  rw [w6ZlibWriterWrite_open s [] h]
  simp

theorem w6ZlibWriterWrite_closed_state (s : W6ZlibWriterState) (data : List Nat)
    (n : Nat) (s' : W6ZlibWriterState)
    (h : w6ZlibWriterWrite s data = some (n, s')) :
    s'.closed = s.closed ∧ s'.level = s.level ∧ s'.buffer = s.buffer ++ data ∧
      n = data.length := by
  unfold w6ZlibWriterWrite at h
  by_cases hc : s.closed = true
  · rw [if_pos hc] at h; simp at h
  · have hf : s.closed = false := by
      cases hb : s.closed with
      | false => rfl
      | true => exact absurd hb hc
    rw [if_neg (by simp [hf])] at h
    injection h with hpair
    injection hpair with hn hs'
    subst hn; subst hs'
    exact ⟨rfl, rfl, rfl, rfl⟩

theorem w6ZlibWriterWrite_two_open (s : W6ZlibWriterState) (a b : List Nat)
    (h : s.closed = false) :
    ∃ s2, w6ZlibWriterWrite s a =
        some (a.length, { s with buffer := s.buffer ++ a }) ∧
      w6ZlibWriterWrite { s with buffer := s.buffer ++ a } b =
        some (b.length, s2) ∧
      s2.closed = false ∧ s2.buffer = s.buffer ++ a ++ b := by
  rw [w6ZlibWriterWrite_open s a h]
  refine ⟨{ s with buffer := s.buffer ++ a ++ b }, rfl, ?_, ?_, ?_⟩
  · rw [w6ZlibWriterWrite_open _ _ (by simpa using h)]
  · simpa using h
  · simp [List.append_assoc]

theorem w6ZlibWriterFlush_closed (s : W6ZlibWriterState)
    (h : s.closed = true) : w6ZlibWriterFlush s = none := by
  unfold w6ZlibWriterFlush
  simp [h]

theorem w6ZlibWriterFlush_open (s : W6ZlibWriterState)
    (h : s.closed = false) : w6ZlibWriterFlush s = some 0 := by
  unfold w6ZlibWriterFlush
  simp [h]

theorem w6ZlibWriterClose_closed (compress : Nat → List Nat → List Nat)
    (s : W6ZlibWriterState) (h : s.closed = true) :
    w6ZlibWriterClose compress s = none := by
  unfold w6ZlibWriterClose
  simp [h]

theorem w6ZlibWriterClose_open (compress : Nat → List Nat → List Nat)
    (s : W6ZlibWriterState) (h : s.closed = false) :
    w6ZlibWriterClose compress s =
      some (compress s.level s.buffer, { s with buffer := [], closed := true }) := by
  unfold w6ZlibWriterClose
  simp [h]

theorem w6ZlibWriterClose_open_state (compress : Nat → List Nat → List Nat)
    (s : W6ZlibWriterState) (out : List Nat) (s' : W6ZlibWriterState)
    (h : w6ZlibWriterClose compress s = some (out, s')) :
    s'.closed = true ∧ s'.buffer = [] ∧ out = compress s.level s.buffer := by
  unfold w6ZlibWriterClose at h
  by_cases hc : s.closed = true
  · rw [if_pos hc] at h; simp at h
  · have hf : s.closed = false := by
      cases hb : s.closed with
      | false => rfl
      | true => exact absurd hb hc
    rw [if_neg (by simp [hf])] at h
    injection h with hpair
    injection hpair with hout hs'
    subst hout; subst hs'
    exact ⟨rfl, rfl, rfl⟩

theorem w6ZlibWriterWrite_after_close (s : W6ZlibWriterState) (data : List Nat)
    (h : s.closed = true) : w6ZlibWriterWrite s data = none :=
  w6ZlibWriterWrite_closed s data h

theorem w6ZlibWriterClose_twice (compress : Nat → List Nat → List Nat)
    (s : W6ZlibWriterState) (h : s.closed = false) :
    w6ZlibWriterClose compress
      { s with buffer := [], closed := true } = none := by
  apply w6ZlibWriterClose_closed
  rfl

/-! ## W6B: gzip writer metadata guards -/

structure W6GzipWriterState where
  buffer : List Nat
  level : Nat
  extra : List Nat
  name : List Nat
  comment : List Nat
  closed : Bool
  deriving DecidableEq, Repr

def w6GzipWriterWrite (s : W6GzipWriterState) (data : List Nat) :
    Option (Nat × W6GzipWriterState) :=
  if s.closed then none
  else some (data.length, { s with buffer := s.buffer ++ data })

def w6GzipWriterSetName (s : W6GzipWriterState) (name : List Nat) :
    W6GzipWriterState :=
  if s.closed then s else { s with name := name }

def w6GzipWriterSetComment (s : W6GzipWriterState) (comment : List Nat) :
    W6GzipWriterState :=
  if s.closed then s else { s with comment := comment }

def w6GzipWriterSetExtra (s : W6GzipWriterState) (extra : List Nat) :
    W6GzipWriterState :=
  if s.closed then s else { s with extra := extra }

def w6GzipWriterClose (s : W6GzipWriterState) :
    Option (List Nat × W6GzipWriterState) :=
  if s.closed then none else some (s.buffer, { s with buffer := [], closed := true })

def w6GzipWriterReset (s : W6GzipWriterState) (level : Nat) :
    W6GzipWriterState :=
  { s with buffer := [], level := level, closed := false }

theorem w6GzipWriterWrite_closed (s : W6GzipWriterState) (data : List Nat)
    (h : s.closed = true) : w6GzipWriterWrite s data = none := by
  unfold w6GzipWriterWrite
  simp [h]

theorem w6GzipWriterWrite_open (s : W6GzipWriterState) (data : List Nat)
    (h : s.closed = false) :
    w6GzipWriterWrite s data =
      some (data.length, { s with buffer := s.buffer ++ data }) := by
  unfold w6GzipWriterWrite
  simp [h]

theorem w6GzipWriterSetName_closed (s : W6GzipWriterState) (name : List Nat)
    (h : s.closed = true) : w6GzipWriterSetName s name = s := by
  unfold w6GzipWriterSetName
  simp [h]

theorem w6GzipWriterSetName_open (s : W6GzipWriterState) (name : List Nat)
    (h : s.closed = false) :
    w6GzipWriterSetName s name = { s with name := name } := by
  unfold w6GzipWriterSetName
  simp [h]

theorem w6GzipWriterSetComment_open (s : W6GzipWriterState) (comment : List Nat)
    (h : s.closed = false) :
    w6GzipWriterSetComment s comment = { s with comment := comment } := by
  unfold w6GzipWriterSetComment
  simp [h]

theorem w6GzipWriterSetExtra_open (s : W6GzipWriterState) (extra : List Nat)
    (h : s.closed = false) :
    w6GzipWriterSetExtra s extra = { s with extra := extra } := by
  unfold w6GzipWriterSetExtra
  simp [h]

theorem w6GzipWriterSetExtra_closed (s : W6GzipWriterState) (extra : List Nat)
    (h : s.closed = true) : w6GzipWriterSetExtra s extra = s := by
  unfold w6GzipWriterSetExtra
  simp [h]

theorem w6GzipWriterClose_closed (s : W6GzipWriterState)
    (h : s.closed = true) : w6GzipWriterClose s = none := by
  unfold w6GzipWriterClose
  simp [h]

theorem w6GzipWriterClose_open (s : W6GzipWriterState)
    (h : s.closed = false) :
    w6GzipWriterClose s = some (s.buffer, { s with buffer := [], closed := true }) := by
  unfold w6GzipWriterClose
  simp [h]

theorem w6GzipWriterClose_state (s : W6GzipWriterState) (out : List Nat)
    (s' : W6GzipWriterState) (h : w6GzipWriterClose s = some (out, s')) :
    s'.closed = true ∧ s'.buffer = [] ∧ out = s.buffer ∧
      s'.name = s.name ∧ s'.comment = s.comment ∧ s'.extra = s.extra := by
  unfold w6GzipWriterClose at h
  by_cases hc : s.closed = true
  · rw [if_pos hc] at h; simp at h
  · have hf : s.closed = false := by
      cases hb : s.closed with
      | false => rfl
      | true => exact absurd hb hc
    rw [if_neg (by simp [hf])] at h
    injection h with hpair
    injection hpair with hout hs'
    subst hout; subst hs'
    exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem w6GzipWriterReset_fields (s : W6GzipWriterState) (level : Nat) :
    (w6GzipWriterReset s level).closed = false ∧
      (w6GzipWriterReset s level).buffer = [] ∧
      (w6GzipWriterReset s level).level = level ∧
      (w6GzipWriterReset s level).name = s.name := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> simp [w6GzipWriterReset]

theorem w6GzipWriterReset_write_open (s : W6GzipWriterState) (level : Nat)
    (data : List Nat) :
    w6GzipWriterWrite (w6GzipWriterReset s level) data =
      some (data.length, { w6GzipWriterReset s level with buffer := data }) := by
  rw [w6GzipWriterWrite_open]
  · simp [w6GzipWriterReset]
  · simp [w6GzipWriterReset]

/-! ## W6B: Huffman decoder consumed-bit bound -/

theorem huffDecodeFrom_some_consumed (counts symbols : List Nat) (maxBits : Nat)
    (r : BRState) (first symbolIndex length code fuel s : Nat) (r' : BRState)
    (hcanon : brCanon r)
    (h : huffDecodeFrom counts symbols maxBits r first symbolIndex length code fuel =
      some (s, r')) :
    brLen r' ≤ brLen r ∧ brLen r - brLen r' ≤ fuel := by
  revert r first symbolIndex length code
  induction fuel with
  | zero =>
      intro r first symbolIndex length code hcanon h
      simp [huffDecodeFrom] at h
  | succ f ih =>
      intro r first symbolIndex length code hcanon h
      unfold huffDecodeFrom at h
      by_cases hlt : maxBits < length
      · rw [if_pos hlt] at h; simp at h
      · rw [if_neg hlt] at h
        cases hb : brReadBitsCore r 1 with
        | none => rw [hb] at h; simp at h
        | some p =>
            rcases p with ⟨bit, r1⟩
            rw [hb] at h
            dsimp only at h
            have hspec := brReadBitsCore_some_spec' r 1 bit r1 hcanon hb
            rcases hspec with ⟨_, _, hcanon1, hlen1⟩
            by_cases hhit : first ≤ ((code <<< 1) ||| bit) ∧
                ((code <<< 1) ||| bit) - first < counts.getD length 0
            · rw [if_pos hhit] at h
              injection h with hpair
              injection hpair with hs hr
              subst hs; subst hr
              omega
            · rw [if_neg hhit] at h
              have hrec := ih r1 ((first + counts.getD length 0) <<< 1)
                (symbolIndex + counts.getD length 0) (length + 1)
                ((code <<< 1) ||| bit) hcanon1 h
              omega

theorem huffDecodeModel_some_consumed (counts symbols : List Nat) (maxBits : Nat)
    (r : BRState) (s : Nat) (r' : BRState) (hcanon : brCanon r)
    (h : huffDecodeModel counts symbols maxBits r = some (s, r')) :
    brLen r' ≤ brLen r ∧ brLen r - brLen r' ≤ maxBits := by
  unfold huffDecodeModel at h
  by_cases hz : maxBits ≤ 0
  · rw [if_pos hz] at h; simp at h
  · rw [if_neg hz] at h
    exact huffDecodeFrom_some_consumed counts symbols maxBits r 0 0 1 0
      maxBits s r' hcanon h

/-! ## W6B: LZW width/clear boundaries -/

theorem lzwDecodeAdvance_cont (st : LzwDecodeState) (outLen lastCode : Nat) :
    ∃ st', lzwDecodeAdvance st outLen lastCode = .cont st' := by
  unfold lzwDecodeAdvance
  by_cases hov : st.hi + 1 ≥ st.overflow
  · rw [if_pos hov]
    by_cases h12 : st.width = 12
    · rw [if_pos h12]
      exact ⟨_, rfl⟩
    · rw [if_neg h12]
      exact ⟨_, rfl⟩
  · rw [if_neg hov]
    exact ⟨_, rfl⟩

theorem lzwDecodeAdvance_no_overflow_fields (st : LzwDecodeState)
    (outLen lastCode : Nat) (hov : ¬ st.hi + 1 ≥ st.overflow) :
    lzwDecodeAdvance st outLen lastCode =
      .cont { st with last := some lastCode, hi := st.hi + 1, outLen := outLen } := by
  unfold lzwDecodeAdvance
  rw [if_neg hov]

theorem lzwDecodeAdvance_grow_fields (st : LzwDecodeState)
    (outLen lastCode : Nat) (hov : st.hi + 1 ≥ st.overflow)
    (h12 : st.width ≠ 12) :
    lzwDecodeAdvance st outLen lastCode =
      .cont { st with width := st.width + 1, overflow := st.overflow <<< 1, last := some lastCode, hi := st.hi + 1, outLen := outLen } := by
  unfold lzwDecodeAdvance
  rw [if_pos hov, if_neg h12]

theorem lzwDecodeAdvance_width12_fields (st : LzwDecodeState)
    (outLen lastCode : Nat) (hov : st.hi + 1 ≥ st.overflow)
    (h12 : st.width = 12) :
    lzwDecodeAdvance st outLen lastCode =
      .cont { st with last := none, hi := st.hi + 1 - 1, outLen := outLen } := by
  unfold lzwDecodeAdvance
  rw [if_pos hov, if_pos h12]

theorem lzwDecodeClearState_idem (st : LzwDecodeState) :
    lzwDecodeClearState (lzwDecodeClearState st) = lzwDecodeClearState st := by
  simp [lzwDecodeClearState]

theorem lzwDecodeStep_clear_fields (expLen : Nat) (st st' : LzwDecodeState)
    (code : Nat) (hclear : code = st.clear)
    (h : lzwDecodeStep expLen st code = .cont st') :
    st'.width = st.litWidth + 1 ∧ st'.hi = st.eoi ∧
      st'.overflow = 2 ^ (st.litWidth + 1) ∧ st'.last = none ∧
      st'.outLen = st.outLen := by
  have hlt : ¬ code < st.clear := by omega
  rw [lzwDecodeStep_clear expLen st code hlt hclear] at h
  cases h
  exact lzwDecodeClearState_fields st

theorem lzwDecodeStep_literal_fills (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : code < st.clear)
    (hfill : st.outLen + 1 = st.maxOut) :
    ∃ st', lzwDecodeStep expLen st code = .cont st' ∧
      st'.outLen = st.maxOut := by
  have hlim : ¬ st.outLen ≥ st.maxOut := by omega
  rcases lzwDecodeAdvance_cont st (st.outLen + 1) code with ⟨st', hst'⟩
  refine ⟨st', ?_, ?_⟩
  · rw [lzwDecodeStep_literal_cont expLen st code hlt hlim]
    exact hst'
  · rw [lzwDecodeAdvance_outLen st (st.outLen + 1) code st' hst']
    omega

theorem lzwDecodeStep_expansion_exact_limit (expLen : Nat) (st : LzwDecodeState)
    (code : Nat) (hlt : ¬ code < st.clear) (hclear : code ≠ st.clear)
    (heoi : code ≠ st.eoi) (hle : code ≤ st.hi)
    (hnotbad : ¬ (code = st.hi ∧ st.last = none))
    (hexact : st.outLen + expLen = st.maxOut) :
    ∃ st', lzwDecodeStep expLen st code = .cont st' ∧
      st'.outLen = st.maxOut := by
  have hlim : ¬ st.outLen + expLen > st.maxOut := by omega
  rcases lzwDecodeAdvance_cont st (st.outLen + expLen) code with ⟨st', hst'⟩
  refine ⟨st', ?_, ?_⟩
  · rw [lzwDecodeStep_expansion_cont expLen st code hlt hclear heoi hle hnotbad hlim]
    exact hst'
  · rw [lzwDecodeAdvance_outLen st (st.outLen + expLen) code st' hst']
    omega

theorem lzwDecodeStep_expansion_zero (st : LzwDecodeState)
    (code : Nat) (hlt : ¬ code < st.clear) (hclear : code ≠ st.clear)
    (heoi : code ≠ st.eoi) (hle : code ≤ st.hi)
    (hnotbad : ¬ (code = st.hi ∧ st.last = none))
    (hout : st.outLen ≤ st.maxOut) :
    ∃ st', lzwDecodeStep 0 st code = .cont st' ∧ st'.outLen = st.outLen := by
  have hlim : ¬ st.outLen + 0 > st.maxOut := by omega
  rcases lzwDecodeAdvance_cont st (st.outLen + 0) code with ⟨st', hst'⟩
  refine ⟨st', ?_, ?_⟩
  · rw [lzwDecodeStep_expansion_cont 0 st code hlt hclear heoi hle hnotbad hlim]
    exact hst'
  · rw [lzwDecodeAdvance_outLen st (st.outLen + 0) code st' hst']
    omega

theorem lzwIncHiModel_overflow_fields (s : LzwEncoderState)
    (h4095 : s.nextCode + 1 = 4095) :
    (lzwIncHiModel s).1.width = s.litWidth + 1 ∧
      (lzwIncHiModel s).1.nextCode = lzwClearCode s.litWidth + 1 ∧
      (lzwIncHiModel s).1.overflow = lzwClearCode s.litWidth <<< 1 ∧
      (lzwIncHiModel s).2 = false := by
  rw [lzwIncHiModel_overflow s h4095]
  exact ⟨rfl, rfl, rfl, rfl⟩

theorem lzwIncHiModel_width_le_twelve (s : LzwEncoderState)
    (hinv : lzwEncoderInv s) (h11 : s.width ≤ 11)
    (hne : s.nextCode + 1 ≠ 4095) :
    (lzwIncHiModel s).1.width ≤ 12 := by
  by_cases heq : s.nextCode + 1 = s.overflow
  · rw [lzwIncHiModel_grow s hne heq]
    simp
    omega
  · rw [lzwIncHiModel_plain s hne heq]
    simp
    omega

theorem lzwIncHiModel_overflow_width_le_nine (s : LzwEncoderState)
    (h4095 : s.nextCode + 1 = 4095) (h2 : 2 ≤ s.litWidth)
    (h8 : s.litWidth ≤ 8) :
    (lzwIncHiModel s).1.width ≤ 9 := by
  rw [lzwIncHiModel_overflow s h4095]
  simp
  omega

/-! ## W6B: TAR USTAR reconstruction, trailing-pad trimming, PAX fuel -/

theorem w6List_eq_take_getD_drop (s : List Nat) (k : Nat)
    (hk : k < s.length) :
    s = s.take k ++ [s.getD k 0] ++ s.drop (k + 1) := by
  have htake := List.take_append_getElem (l := s) hk
  have hdrop := List.take_append_drop (k + 1) s
  have hget : s.getD k 0 = s[k] := by
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hk]
    rfl
  calc s = s.take (k + 1) ++ s.drop (k + 1) := hdrop.symm
    _ = (s.take k ++ [s[k]]) ++ s.drop (k + 1) := by rw [← htake]
    _ = s.take k ++ [s.getD k 0] ++ s.drop (k + 1) := by
        rw [hget, List.append_assoc]

theorem tarUstarSplitModel_some_reconstruct (s : List Nat) (k : Nat)
    (h : tarUstarSplitModel s = Int.ofNat k) :
    k < s.length ∧
      (s.take k).length = k ∧
      (s.drop (k + 1)).length = s.length - k - 1 ∧
      (s.take k).length ≤ 155 ∧
      0 < (s.drop (k + 1)).length ∧
      (s.drop (k + 1)).length ≤ 100 ∧
      s = s.take k ++ [47] ++ s.drop (k + 1) := by
  unfold tarUstarSplitModel at h
  dsimp only at h
  by_cases hshort : s.length ≤ 100
  · rw [if_pos hshort] at h
    exact absurd h (Int.noConfusion ·)
  · rw [if_neg hshort] at h
    by_cases hlong : s.length > 256
    · rw [if_pos hlong] at h
      exact absurd h (Int.noConfusion ·)
    · rw [if_neg hlong] at h
      cases hs : tarUstarScanFind s s.length (Nat.min (s.length - 1) 155) with
      | none =>
          rw [hs] at h
          exact absurd h (Int.noConfusion ·)
      | some j =>
          rw [hs] at h
          have hjk : j = k := Int.ofNat.inj h
          subst hjk
          have hsound := tarUstarScanFind_sound s s.length
            (Nat.min (s.length - 1) 155) j hs
          rcases hsound with ⟨_, hj155, hj47, hjpos, hj100⟩
          have hjlt : j < s.length := by omega
          have htake : (s.take j).length = j := by
            rw [List.length_take]
            omega
          have hdrop : (s.drop (j + 1)).length = s.length - j - 1 := by
            rw [List.length_drop]
            omega
          refine ⟨hjlt, htake, hdrop, ?_, ?_, ?_, ?_⟩
          · omega
          · omega
          · omega
          · calc s = s.take j ++ [s.getD j 0] ++ s.drop (j + 1) :=
                w6List_eq_take_getD_drop s j hjlt
              _ = s.take j ++ [47] ++ s.drop (j + 1) := by rw [hj47]

def w6TarTrimRev : List Nat → List Nat
  | [] => []
  | b :: rest => if b = 0 ∨ b = 10 then w6TarTrimRev rest else b :: rest

def w6TarTrimTrail (xs : List Nat) : List Nat :=
  (w6TarTrimRev xs.reverse).reverse

theorem w6TarTrimRev_length_le (xs : List Nat) :
    (w6TarTrimRev xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [w6TarTrimRev]
  | cons b rest ih =>
      unfold w6TarTrimRev
      by_cases hb : b = 0 ∨ b = 10
      · rw [if_pos hb]
        simp
        omega
      · rw [if_neg hb]
        simp

theorem w6TarTrimTrail_length_le (xs : List Nat) :
    (w6TarTrimTrail xs).length ≤ xs.length := by
  unfold w6TarTrimTrail
  rw [List.length_reverse]
  have h := w6TarTrimRev_length_le xs.reverse
  simpa using h

theorem w6TarTrimRev_head_not_pad (xs : List Nat) (b : Nat) (rest : List Nat)
    (h : w6TarTrimRev xs = b :: rest) : b ≠ 0 ∧ b ≠ 10 := by
  induction xs with
  | nil => simp [w6TarTrimRev] at h
  | cons a as ih =>
      unfold w6TarTrimRev at h
      by_cases ha : a = 0 ∨ a = 10
      · rw [if_pos ha] at h
        exact ih h
      · rw [if_neg ha] at h
        injection h with hab hrest
        subst hab
        exact ⟨fun h0 => ha (Or.inl h0), fun h10 => ha (Or.inr h10)⟩

theorem w6TarTrimTrail_snoc_zero (xs : List Nat) :
    w6TarTrimTrail (xs ++ [0]) = w6TarTrimTrail xs := by
  unfold w6TarTrimTrail
  have hrev : (xs ++ [0]).reverse = 0 :: xs.reverse := by simp
  rw [hrev]
  rfl

theorem w6TarTrimTrail_snoc_newline (xs : List Nat) :
    w6TarTrimTrail (xs ++ [10]) = w6TarTrimTrail xs := by
  unfold w6TarTrimTrail
  have hrev : (xs ++ [10]).reverse = 10 :: xs.reverse := by simp
  rw [hrev]
  rfl

theorem w6TarTrimTrail_example :
    w6TarTrimTrail [97, 98, 0, 0, 10] = [97, 98] := by decide

theorem w6TarTrimTrail_example_all_pad :
    w6TarTrimTrail [0, 10, 0] = [] := by decide

theorem tarPaxRecordsFuel_some_length_le_fuel (fuel : Nat) (data : List Nat)
    (pos finish : Nat) (recs : List (List Nat × List Nat)) (fin : Nat)
    (h : tarPaxRecordsFuel fuel data pos finish = some (recs, fin)) :
    recs.length ≤ fuel := by
  revert pos recs fin
  induction fuel with
  | zero =>
      intro pos recs fin h
      unfold tarPaxRecordsFuel at h
      by_cases hpeq : pos = finish
      · rw [if_pos hpeq] at h
        injection h with hpair
        injection hpair with hrecs _
        subst hrecs
        simp
      · rw [if_neg hpeq] at h; simp at h
  | succ f ih =>
      intro pos recs fin h
      unfold tarPaxRecordsFuel at h
      by_cases hpeq : pos = finish
      · rw [if_pos hpeq] at h
        injection h with hpair
        injection hpair with hrecs _
        subst hrecs
        simp
      · rw [if_neg hpeq] at h
        by_cases hlt : finish < pos
        · rw [if_pos hlt] at h; simp at h
        · rw [if_neg hlt] at h
          cases hp : tarPaxRecordParseAt data pos finish with
          | none => rw [hp] at h; simp at h
          | some t =>
              rw [hp] at h
              dsimp only at h
              cases hr : tarPaxRecordsFuel f data t.2 finish with
              | none => rw [hr] at h; simp at h
              | some rest =>
                  rw [hr] at h
                  injection h with hpair
                  injection hpair with hrecs hfin
                  subst hrecs; subst hfin
                  simp only [List.length_cons]
                  have hrec := ih t.2 rest.1 rest.2 hr
                  omega

/-! ## W6B: ZIP writer state guards and CRC coupling -/

structure W6ZipWriterState where
  entries : Nat
  offset : Nat
  comment : List Nat
  closed : Bool
  deriving DecidableEq, Repr

def w6ZipWriterAddEntry (s : W6ZipWriterState) (len : Nat) :
    Option W6ZipWriterState :=
  if s.closed then none
  else some { s with entries := s.entries + 1, offset := s.offset + len }

def w6ZipWriterSetComment (s : W6ZipWriterState) (comment : List Nat) :
    Option W6ZipWriterState :=
  if s.closed then none else some { s with comment := comment }

def w6ZipWriterClose (s : W6ZipWriterState) :
    Option (Nat × Nat × W6ZipWriterState) :=
  if s.closed then none else some (s.entries, s.offset, { s with closed := true })

theorem w6ZipWriterAddEntry_closed (s : W6ZipWriterState) (len : Nat)
    (h : s.closed = true) : w6ZipWriterAddEntry s len = none := by
  unfold w6ZipWriterAddEntry
  simp [h]

theorem w6ZipWriterAddEntry_open (s : W6ZipWriterState) (len : Nat)
    (h : s.closed = false) :
    w6ZipWriterAddEntry s len =
      some { s with entries := s.entries + 1, offset := s.offset + len } := by
  unfold w6ZipWriterAddEntry
  simp [h]

theorem w6ZipWriterAddEntry_offset (s s' : W6ZipWriterState) (len : Nat)
    (h : w6ZipWriterAddEntry s len = some s') :
    s'.offset = s.offset + len ∧ s'.entries = s.entries + 1 ∧
      s'.closed = s.closed := by
  unfold w6ZipWriterAddEntry at h
  by_cases hc : s.closed = true
  · rw [if_pos hc] at h; simp at h
  · have hf : s.closed = false := by
      cases hb : s.closed with
      | false => rfl
      | true => exact absurd hb hc
    rw [if_neg (by simp [hf])] at h
    injection h with hs'
    subst hs'
    exact ⟨rfl, rfl, rfl⟩

theorem w6ZipWriterAddEntry_two (s : W6ZipWriterState) (a b : Nat)
    (h : s.closed = false) :
    ∃ s2, w6ZipWriterAddEntry s a = some
        { s with entries := s.entries + 1, offset := s.offset + a } ∧
      w6ZipWriterAddEntry
        { s with entries := s.entries + 1, offset := s.offset + a } b =
        some s2 ∧
      s2.entries = s.entries + 2 ∧ s2.offset = s.offset + a + b := by
  refine ⟨{ s with entries := s.entries + 1 + 1, offset := s.offset + a + b }, ?_, ?_, ?_, ?_⟩
  · rw [w6ZipWriterAddEntry_open s a h]
  · rw [w6ZipWriterAddEntry_open _ b (by simpa using h)]
  · simp
  · simp

theorem w6ZipWriterSetComment_closed (s : W6ZipWriterState) (comment : List Nat)
    (h : s.closed = true) : w6ZipWriterSetComment s comment = none := by
  unfold w6ZipWriterSetComment
  simp [h]

theorem w6ZipWriterSetComment_open (s : W6ZipWriterState) (comment : List Nat)
    (h : s.closed = false) :
    w6ZipWriterSetComment s comment = some { s with comment := comment } := by
  unfold w6ZipWriterSetComment
  simp [h]

theorem w6ZipWriterClose_closed (s : W6ZipWriterState)
    (h : s.closed = true) : w6ZipWriterClose s = none := by
  unfold w6ZipWriterClose
  simp [h]

theorem w6ZipWriterClose_open (s : W6ZipWriterState)
    (h : s.closed = false) :
    w6ZipWriterClose s =
      some (s.entries, s.offset, { s with closed := true }) := by
  unfold w6ZipWriterClose
  simp [h]

theorem w6ZipWriterClose_state (s : W6ZipWriterState) (entries offset : Nat)
    (s' : W6ZipWriterState) (h : w6ZipWriterClose s = some (entries, offset, s')) :
    entries = s.entries ∧ offset = s.offset ∧ s'.closed = true ∧
      s'.entries = s.entries ∧ s'.offset = s.offset ∧
      s'.comment = s.comment := by
  unfold w6ZipWriterClose at h
  by_cases hc : s.closed = true
  · rw [if_pos hc] at h; simp at h
  · have hf : s.closed = false := by
      cases hb : s.closed with
      | false => rfl
      | true => exact absurd hb hc
    rw [if_neg (by simp [hf])] at h
    injection h with htriple
    injection htriple with hentries hoffrest
    injection hoffrest with hoff hs'
    subst hentries; subst hoff; subst hs'
    exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem w6ZipWriterAdd_after_close (s : W6ZipWriterState) (len : Nat) :
    w6ZipWriterAddEntry { s with closed := true } len = none := by
  apply w6ZipWriterAddEntry_closed
  rfl

theorem w6ZipWriterClose_twice (s : W6ZipWriterState) (h : s.closed = false) :
    w6ZipWriterClose { s with closed := true } = none := by
  apply w6ZipWriterClose_closed
  rfl

theorem w6ZipDecodeStore_crc_ok (compressed : List Nat) (crc size : Nat)
    (hsize : compressed.length = size)
    (hcrc : w6CrcUpdate 0 compressed = crc) :
    zipDecodeEntryModel (fun _ => none) (fun b => w6CrcUpdate 0 b)
      compressed 0 0 crc size = some compressed := by
  unfold zipDecodeEntryModel
  simp [hsize, hcrc]

theorem w6ZipDecodeStore_crc_bad (compressed : List Nat) (crc size : Nat)
    (hsize : compressed.length = size)
    (hcrc : w6CrcUpdate 0 compressed ≠ crc) :
    zipDecodeEntryModel (fun _ => none) (fun b => w6CrcUpdate 0 b)
      compressed 0 0 crc size = none := by
  unfold zipDecodeEntryModel
  simp [hsize, hcrc]

/-! ## W6B: concrete gzip trailer and zlib framing coupling -/

def w6GzipTrailer (crc size : Nat) : List Nat :=
  u32LEBytes crc ++ u32LEBytes size

theorem w6GzipTrailer_length (crc size : Nat) :
    (w6GzipTrailer crc size).length = 8 := by
  unfold w6GzipTrailer
  simp [u32LEBytes_length]

theorem w6GzipTrailerOK_match_example :
    gzipTrailerOK (fun b => w6CrcUpdate 0 b)
      (w6GzipTrailer (w6CrcUpdate 0 [97, 98]) 2) [97, 98] 0 = true := by
  decide

theorem w6GzipTrailerOK_mismatch_example :
    gzipTrailerOK (fun b => w6CrcUpdate 0 b)
      (w6GzipTrailer (w6CrcUpdate 0 [97, 99]) 2) [97, 98] 0 = false := by
  decide

def w6ZlibFrameBytes (cmf flg : Nat) (payload : List Nat) : List Nat :=
  [cmf, flg] ++ payload ++ u32BEBytes (adler32 payload)

theorem w6ZlibFrameBytes_length (cmf flg : Nat) (payload : List Nat) :
    (w6ZlibFrameBytes cmf flg payload).length = 6 + payload.length := by
  unfold w6ZlibFrameBytes
  simp [u32BEBytes_length]
  omega

theorem w6ZlibDecompress_example :
    zlibDecompressModel adler32 (fun _ _ => some [97, 98])
      (w6ZlibFrameBytes 120 (zlibFlg 6) [97, 98]) 8 = some [97, 98] := by
  decide

theorem w6ZlibDecompress_bad_checksum :
    zlibDecompressModel adler32 (fun _ _ => some [97, 98])
      (w6ZlibFrameBytes 120 (zlibFlg 6) [97, 99]) 8 = none := by
  decide

end XDesign.Stdlib.Compression
