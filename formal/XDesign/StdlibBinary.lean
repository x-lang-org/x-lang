/-
  XDesign.Stdlib.Binary
  ---------------------
  Lean model and proofs for X's `binary` module (`stdlib/core/encoding/binary.x`).

  Model conventions
  * X `integer` is signed 64-bit. The byte-level encoders
    (`binary_put_bytes`) write the low `8*w` bits as little-endian or
    big-endian bytes; the Lean model represents those bits as `Nat v` with
    `v < 256^w` (and states that bound where needed).
  * `putLE`/`putBE`/`readLE`/`readBE` model the byte loops.
  * `toSigned` models two's-complement sign extension in
    `binary_decode_i8/i16/i32`.
  * Error message strings are not modelled; range/bounds checks appear as
    propositional hypotheses in the contracts.
-/
namespace XDesign.Stdlib.Binary

inductive ByteOrder | little | big deriving DecidableEq

/-- Little-endian bytes of `v`, `w` bytes (`binary_put_bytes` little loop). -/
def putLE : Nat → Nat → List Nat
  | _, 0 => []
  | v, w + 1 => (v % 256) :: putLE (v / 256) w

/-- `binary_read_unsigned` little branch. -/
def readLE : List Nat → Nat
  | [] => 0
  | b :: rest => b + 256 * readLE rest

/-- Big-endian bytes (`binary_put_bytes` big branch). -/
def putBE (v w : Nat) : List Nat := (putLE v w).reverse

/-- `binary_read_unsigned` big branch. -/
def readBE (bs : List Nat) : Nat := readLE bs.reverse

def putBytes (v w : Nat) (big : Bool) : List Nat :=
  if big then putBE v w else putLE v w

def readBytes (bs : List Nat) (big : Bool) : Nat :=
  if big then readBE bs else readLE bs

/-- Sign extension for `binary_decode_i8/i16/i32`. -/
def toSigned (w raw : Nat) : Int :=
  if raw ≥ 2 ^ (w - 1) then (raw : Int) - (2 ^ w : Int) else (raw : Int)

theorem putLE_length (v w : Nat) : (putLE v w).length = w := by
  induction w generalizing v with
  | zero => rfl
  | succ w ih => simp [putLE, ih]

theorem putBE_length (v w : Nat) : (putBE v w).length = w := by
  unfold putBE
  rw [List.length_reverse, putLE_length]

theorem putBytes_length (v w : Nat) (big : Bool) : (putBytes v w big).length = w := by
  unfold putBytes
  cases big
  · simpa using putLE_length v w
  · simpa using putBE_length v w

theorem putLE_lt_256 (v w : Nat) : ∀ b ∈ putLE v w, b < 256 := by
  intro b hb
  induction w generalizing v with
  | zero => simp [putLE] at hb
  | succ w ih =>
    simp only [putLE, List.mem_cons] at hb
    rcases hb with rfl | hb
    · exact Nat.mod_lt v (by decide : 0 < 256)
    · exact ih (v / 256) hb

theorem putBE_lt_256 (v w : Nat) : ∀ b ∈ putBE v w, b < 256 := by
  intro b hb
  unfold putBE at hb
  rw [List.mem_reverse] at hb
  exact putLE_lt_256 v w b hb

theorem putBytes_lt_256 (v w : Nat) (big : Bool) :
    ∀ b ∈ putBytes v w big, b < 256 := by
  unfold putBytes
  cases big
  · exact putLE_lt_256 v w
  · exact putBE_lt_256 v w

theorem mod_add_mul_self_right (A K N : Nat) (hlt : A < N) :
    (A + N * K) % N = A := by
  rw [Nat.mul_comm N K, Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt hlt]

/-- Little-endian byte loop recovers `v` modulo `256^w`. -/
theorem readLE_putLE (v w : Nat) : readLE (putLE v w) = v % 256 ^ w := by
  induction w generalizing v with
  | zero =>
    rw [show (256 : Nat) ^ 0 = 1 by decide, Nat.mod_one]
    rfl
  | succ w ih =>
    have hpow : 256 ^ (w + 1) = 256 * 256 ^ w := by
      rw [Nat.pow_succ, Nat.mul_comm]
    rw [hpow]
    simp only [putLE, readLE, ih (v / 256)]
    let M := 256 ^ w
    let q := v / 256
    let r := v % 256
    have hMpos : 0 < M := Nat.pow_pos (by decide : 0 < 256)
    have hlt : r + 256 * (q % M) < 256 * M := by
      have h1 : r < 256 := Nat.mod_lt v (by decide : 0 < 256)
      have h2 : q % M < M := Nat.mod_lt q hMpos
      have hm : 256 * (q % M) ≤ 256 * (M - 1) := by
        apply Nat.mul_le_mul_left; omega
      have hsub : 256 * (M - 1) + 256 = 256 * M := by
        rw [Nat.mul_sub_left_distrib, Nat.mul_one]; omega
      omega
    have hv : v = r + 256 * q := by
      have h := Nat.div_add_mod v 256
      rw [Nat.add_comm] at h
      exact h.symm
    have hq : q = q % M + M * (q / M) := by
      have h := Nat.div_add_mod q M
      rw [Nat.add_comm] at h
      exact h.symm
    have hdecomp : v = (r + 256 * (q % M)) + (256 * M) * (q / M) := by
      calc
        v = r + 256 * q := hv
        _ = r + 256 * (q % M + M * (q / M)) := congrArg (fun x => r + 256 * x) hq
        _ = (r + 256 * (q % M)) + (256 * M) * (q / M) := by
          rw [Nat.mul_add]
          simp only [Nat.mul_assoc]
          ac_rfl
    have hmod : v % (256 * M) = r + 256 * (q % M) := by
      rw [hdecomp]
      exact mod_add_mul_self_right (r + 256 * (q % M)) (q / M) (256 * M) hlt
    exact hmod.symm

/-- Round-trip on the low `w` bytes. -/
theorem readLE_putLE_of_lt (v w : Nat) (hv : v < 256 ^ w) :
    readLE (putLE v w) = v := by
  rw [readLE_putLE, Nat.mod_eq_of_lt hv]

/-- Big-endian byte loop recovers `v` modulo `256^w`. -/
theorem readBE_putBE (v w : Nat) : readBE (putBE v w) = v % 256 ^ w := by
  unfold readBE putBE
  rw [List.reverse_reverse]
  exact readLE_putLE v w

theorem readBE_putBE_of_lt (v w : Nat) (hv : v < 256 ^ w) :
    readBE (putBE v w) = v := by
  rw [readBE_putBE, Nat.mod_eq_of_lt hv]

theorem readBytes_putBytes_of_lt (v w : Nat) (big : Bool) (hv : v < 256 ^ w) :
    readBytes (putBytes v w big) big = v := by
  unfold readBytes putBytes
  cases big
  · simp; exact readLE_putLE_of_lt v w hv
  · simp; exact readBE_putBE_of_lt v w hv

/-! ### Fixed-width range contracts -/

/-- `binary_decode_i8` sign extension agrees with `Int` bounded range. -/
theorem toSigned_i8_range (raw : Nat) (h : raw < 256) :
    -128 ≤ toSigned 8 raw ∧ toSigned 8 raw ≤ 127 := by
  unfold toSigned
  by_cases hb : raw ≥ 2 ^ (8 - 1)
  · rw [if_pos hb]; omega
  · rw [if_neg hb]; omega

theorem toSigned_i16_range (raw : Nat) (h : raw < 65536) :
    -32768 ≤ toSigned 16 raw ∧ toSigned 16 raw ≤ 32767 := by
  unfold toSigned
  by_cases hb : raw ≥ 2 ^ (16 - 1)
  · rw [if_pos hb]; omega
  · rw [if_neg hb]; omega

theorem toSigned_i32_range (raw : Nat) (h : raw < 4294967296) :
    -2147483648 ≤ toSigned 32 raw ∧ toSigned 32 raw ≤ 2147483647 := by
  unfold toSigned
  by_cases hb : raw ≥ 2 ^ (32 - 1)
  · rw [if_pos hb]; omega
  · rw [if_neg hb]; omega

/-- Every byte of an encoding is in `0..255` (needed by `binary_read_unsigned`'s
    `& 255` masking unbeing vacuous on encoded output). -/
theorem putBytes_valid_byte (v w : Nat) (big : Bool) :
    ∀ b ∈ putBytes v w big, b < 256 := putBytes_lt_256 v w big

/-! ### Read bounds and framing laws -/

/-- Length-aware bounds predicate matching `binary_bounds_ok` for nonnegative
    offsets and widths. -/
def boundsOk (len offset width : Nat) : Bool :=
  decide (offset + width ≤ len)

theorem boundsOk_true_iff (len offset width : Nat) :
    boundsOk len offset width = true ↔ offset + width ≤ len := by
  simp [boundsOk]

/-- Bounds-checked read of a fixed-width byte field from `data`. -/
def readAt (data : List Nat) (offset width : Nat) (big : Bool) : Option Nat :=
  if offset + width ≤ data.length then
    some (readBytes ((data.drop offset).take width) big)
  else
    none

theorem readAt_short (data : List Nat) (offset width : Nat) (big : Bool)
    (h : data.length < offset + width) : readAt data offset width big = none := by
  unfold readAt
  rw [if_neg (by omega)]

theorem readAt_append_putBytes (pre post : List Nat) (v width : Nat) (big : Bool)
    (hv : v < 256 ^ width) :
    readAt (pre ++ putBytes v width big ++ post) pre.length width big = some v := by
  unfold readAt
  have hlen : pre.length + width ≤
      (pre ++ putBytes v width big ++ post).length := by
    simp [List.length_append, putBytes_length]
  rw [if_pos hlen]
  have hdrop : (pre ++ putBytes v width big ++ post).drop pre.length =
      putBytes v width big ++ post := by
    simp
  rw [hdrop]
  have htake : (putBytes v width big ++ post).take width = putBytes v width big := by
    rw [List.take_append_of_le_length (by simp [putBytes_length])]
    simpa only [putBytes_length] using
      (List.take_length (l := putBytes v width big))
  rw [htake]
  congr 1
  unfold readBytes putBytes
  cases big
  · simp only [Bool.false_eq_true, ↓reduceIte]
    exact readLE_putLE_of_lt v width hv
  · simp only [↓reduceIte]
    exact readBE_putBE_of_lt v width hv

/-! ### Unsigned byte-loop range -/

theorem readLE_lt (bs : List Nat) (h : ∀ b ∈ bs, b < 256) :
    readLE bs < 256 ^ bs.length := by
  induction bs with
  | nil => simp [readLE]
  | cons b rest ih =>
    have hb : b < 256 := h b (by simp)
    have hrest : ∀ x ∈ rest, x < 256 := by
      intro x hx; exact h x (by simp [hx])
    have hr : readLE rest < 256 ^ rest.length := ih hrest
    have hmul : 256 * readLE rest < 256 * 256 ^ rest.length :=
      Nat.mul_lt_mul_of_pos_left hr (by decide : 0 < 256)
    have hpow : 256 ^ (b :: rest).length = 256 * 256 ^ rest.length := by
      simp only [List.length_cons]
      rw [Nat.pow_succ, Nat.mul_comm]
    show b + 256 * readLE rest < 256 ^ (b :: rest).length
    rw [hpow]
    omega

theorem readBE_lt (bs : List Nat) (h : ∀ b ∈ bs, b < 256) :
    readBE bs < 256 ^ bs.length := by
  unfold readBE
  have hrev : ∀ b ∈ bs.reverse, b < 256 := by
    intro b hb
    rw [List.mem_reverse] at hb
    exact h b hb
  have := readLE_lt bs.reverse hrev
  rwa [List.length_reverse] at this

theorem readBytes_lt (bs : List Nat) (big : Bool)
    (h : ∀ b ∈ bs, b < 256) : readBytes bs big < 256 ^ bs.length := by
  unfold readBytes
  cases big
  · exact readLE_lt bs h
  · exact readBE_lt bs h

/-! ### Unsigned LEB128 varints (`binary_encode_varint` / `decode_varint`) -/

/-- Unsigned LEB128 encoding of a nonnegative bit pattern. -/
def varintEncode (v : Nat) : List Nat :=
  if v < 128 then [v]
  else (v % 128 + 128) :: varintEncode (v / 128)
termination_by v

theorem varintEncode_of_lt (v : Nat) (h : v < 128) : varintEncode v = [v] := by
  rw [varintEncode.eq_1 v]
  rw [if_pos h]

theorem varintEncode_of_ge (v : Nat) (h : 128 ≤ v) :
    varintEncode v = (v % 128 + 128) :: varintEncode (v / 128) := by
  rw [varintEncode.eq_1 v]
  rw [if_neg (by omega)]

theorem varintEncode_lt_256 (v : Nat) :
    ∀ b ∈ varintEncode v, b < 256 := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
    intro b hb
    by_cases hv : v < 128
    · rw [varintEncode_of_lt v hv] at hb
      simp only [List.mem_singleton] at hb
      subst hb
      omega
    · have he := varintEncode_of_ge v (by omega)
      rw [he] at hb
      simp only [List.mem_cons] at hb
      rcases hb with rfl | hb
      · have hm := Nat.mod_lt v (by decide : 0 < 128)
        omega
      · exact ih (v / 128) (Nat.div_lt_self (by omega) (by decide : 1 < 128)) b hb

theorem varintEncode_length_le_pow_succ (q k : Nat) (h : q < 128 ^ (k + 1)) :
    (varintEncode q).length ≤ k + 1 := by
  induction k generalizing q with
  | zero =>
    have hq : q < 128 := by simpa using h
    rw [varintEncode_of_lt q hq]
    simp
  | succ k ih =>
    by_cases hq : q < 128
    · rw [varintEncode_of_lt q hq]
      simp
    · have hge : 128 ≤ q := by omega
      rw [varintEncode_of_ge q hge]
      have hpow : 128 ^ (k + 1 + 1) = 128 * 128 ^ (k + 1) := by
        rw [Nat.pow_succ, Nat.mul_comm]
      rw [hpow] at h
      have hdiv : q / 128 < 128 ^ (k + 1) :=
        (Nat.div_lt_iff_lt_mul (by decide : 0 < 128)).mpr (by
          rw [Nat.mul_comm]
          exact h)
      have hle := ih (q / 128) hdiv
      simp only [List.length_cons]
      omega

theorem varintEncode_length_le_10 (v : Nat) (hv : v < 2 ^ 64) :
    (varintEncode v).length ≤ 10 := by
  have hbig : (2 : Nat) ^ 64 < 128 ^ 10 := by decide
  have hlt : v < 128 ^ (9 + 1) := by
    exact Nat.lt_of_lt_of_le hv (Nat.le_of_lt hbig)
  exact varintEncode_length_le_pow_succ v 9 hlt

/-- Decoder accumulator model of `binary_decode_varint`. -/
def varintDecodeAux (acc shift : Nat) : List Nat → Option Nat
  | [] => none
  | b :: rest =>
      if shift = 63 then
        if b < 2 then some (acc + b * 2 ^ 63) else none
      else if b < 128 then
        some (acc + b * 2 ^ shift)
      else
        varintDecodeAux (acc + (b % 128) * 2 ^ shift) (shift + 7) rest

def varintDecode (bs : List Nat) : Option Nat :=
  varintDecodeAux 0 0 bs

theorem varint_step_pow (shift : Nat) :
    2 ^ (shift + 7) = 128 * 2 ^ shift := by
  rw [Nat.pow_add]
  have h128 : (2 : Nat) ^ 7 = 128 := by decide
  rw [h128, Nat.mul_comm]

theorem varint_step_arith (q shift : Nat) :
    (q / 128) * 2 ^ (shift + 7) + (q % 128) * 2 ^ shift = q * 2 ^ shift := by
  have hq : q = 128 * (q / 128) + q % 128 := (Nat.div_add_mod q 128).symm
  rw [varint_step_pow]
  calc
    (q / 128) * (128 * 2 ^ shift) + (q % 128) * 2 ^ shift
        = ((q / 128) * 128) * 2 ^ shift + (q % 128) * 2 ^ shift := by
          rw [Nat.mul_assoc]
    _ = (128 * (q / 128) + q % 128) * 2 ^ shift := by
          rw [Nat.mul_comm (q / 128) 128, Nat.add_mul]
    _ = q * 2 ^ shift := by rw [← hq]

theorem varintDecodeAux_encode_63 (acc q : Nat) (hq : q < 2) :
    varintDecodeAux acc 63 (varintEncode q) = some (acc + q * 2 ^ 63) := by
  have hq128 : q < 128 := by omega
  rw [varintEncode_of_lt q hq128]
  simp only [varintDecodeAux]
  simp only [↓reduceIte]
  rw [if_pos hq]

theorem varintDecodeAux_encode (q : Nat) :
    ∀ acc shift : Nat, shift < 63 → acc < 2 ^ shift →
      q * 2 ^ shift + acc < 2 ^ 64 →
      varintDecodeAux acc shift (varintEncode q) = some (q * 2 ^ shift + acc) := by
  induction q using Nat.strongRecOn with
  | ind q ih =>
    intro acc shift hshift hacc hbound
    by_cases hq : q < 128
    · rw [varintEncode_of_lt q hq]
      simp only [varintDecodeAux]
      have hne : ¬ shift = 63 := by omega
      rw [if_neg hne, if_pos hq]
      congr 1
      rw [Nat.add_comm]
    · have hge : 128 ≤ q := by omega
      have he := varintEncode_of_ge q hge
      rw [he]
      simp only [varintDecodeAux]
      have hne : ¬ shift = 63 := by omega
      rw [if_neg hne]
      have hm := Nat.mod_lt q (by decide : 0 < 128)
      have hbnot : ¬ (q % 128 + 128 < 128) := by omega
      rw [if_neg hbnot]
      have hmod : (q % 128 + 128) % 128 = q % 128 := by
        have := mod_add_mul_self_right (q % 128) 1 128 hm
        simpa [Nat.mul_one] using this
      rw [hmod]
      have hpow : 2 ^ (shift + 7) = 128 * 2 ^ shift := varint_step_pow shift
      have hacc' : acc + (q % 128) * 2 ^ shift < 2 ^ (shift + 7) := by
        rw [hpow]
        -- acc < 2^shift and q%128 <= 127
        have hpowpos : 0 < 2 ^ shift := Nat.pow_pos (by decide : 0 < 2)
        have h1 : acc + 1 ≤ 2 ^ shift := by omega
        have h2 : q % 128 ≤ 127 := by omega
        have hmul : (q % 128) * 2 ^ shift ≤ 127 * 2 ^ shift :=
          Nat.mul_le_mul_right (2 ^ shift) h2
        have hsplit : 128 * 2 ^ shift = 2 ^ shift + 127 * 2 ^ shift := by
          rw [show (128 : Nat) = 1 + 127 by decide, Nat.add_mul, Nat.one_mul]
        omega
      have hlepow : 128 * 2 ^ shift ≤ q * 2 ^ shift :=
        Nat.mul_le_mul_right (2 ^ shift) hge
      have hpow_lt : 2 ^ (shift + 7) < 2 ^ 64 := by
        rw [hpow]
        omega
      have hexp_le : shift + 7 ≤ 63 := by
        have hlt_exp : shift + 7 < 64 :=
          (Nat.pow_lt_pow_iff_right (by decide : 1 < 2)).mp hpow_lt
        omega
      have hbound' : (q / 128) * 2 ^ (shift + 7) + (acc + (q % 128) * 2 ^ shift)
          < 2 ^ 64 := by
        have heq : (q / 128) * 2 ^ (shift + 7) + (acc + (q % 128) * 2 ^ shift) =
            q * 2 ^ shift + acc := by
          calc
            (q / 128) * 2 ^ (shift + 7) + (acc + (q % 128) * 2 ^ shift)
                = ((q / 128) * 2 ^ (shift + 7) + (q % 128) * 2 ^ shift) + acc := by ac_rfl
            _ = q * 2 ^ shift + acc := by rw [varint_step_arith]
        rw [heq]
        exact hbound
      have hdivlt : q / 128 < q :=
        Nat.div_lt_self (by omega) (by decide : 1 < 128)
      by_cases hlt63 : shift + 7 < 63
      · rw [ih (q / 128) hdivlt (acc + (q % 128) * 2 ^ shift) (shift + 7)
          hlt63 hacc' hbound']
        congr 1
        calc
          (q / 128) * 2 ^ (shift + 7) + (acc + (q % 128) * 2 ^ shift)
              = ((q / 128) * 2 ^ (shift + 7) + (q % 128) * 2 ^ shift) + acc := by ac_rfl
          _ = q * 2 ^ shift + acc := by rw [varint_step_arith]
      · have hseq : shift + 7 = 63 := by omega
        rw [hseq]
        have hqsmall : q / 128 < 2 := by
          have hle : (q / 128) * 2 ^ 63 ≤ q * 2 ^ shift := by
            have hqle : 128 * (q / 128) ≤ q := by
              have hqdecomp : q = 128 * (q / 128) + q % 128 := (Nat.div_add_mod q 128).symm
              omega
            have hmul := Nat.mul_le_mul_right (2 ^ shift) hqle
            have heq : (q / 128) * 2 ^ 63 = (128 * (q / 128)) * 2 ^ shift := by
              have hp : 2 ^ 63 = 128 * 2 ^ shift := by
                rw [← hseq]
                exact hpow
              calc
                (q / 128) * 2 ^ 63
                    = (q / 128) * (128 * 2 ^ shift) := by rw [hp]
                _ = ((q / 128) * 128) * 2 ^ shift := by rw [Nat.mul_assoc]
                _ = (128 * (q / 128)) * 2 ^ shift := by rw [Nat.mul_comm (q / 128) 128]
            rw [heq]
            exact hmul
          have hlt64 : (q / 128) * 2 ^ 63 < 2 ^ 64 := by omega
          have h64 : (2 : Nat) ^ 64 = 2 * 2 ^ 63 := by decide
          rw [h64] at hlt64
          rw [Nat.mul_comm (q / 128) (2 ^ 63), Nat.mul_comm 2 (2 ^ 63)] at hlt64
          exact Nat.lt_of_mul_lt_mul_left hlt64
        rw [varintDecodeAux_encode_63 (acc + (q % 128) * 2 ^ shift) (q / 128) hqsmall]
        congr 1
        have harith := varint_step_arith q shift
        rw [hseq] at harith
        calc
          acc + (q % 128) * 2 ^ shift + (q / 128) * 2 ^ 63
              = (q / 128) * 2 ^ 63 + (q % 128) * 2 ^ shift + acc := by ac_rfl
          _ = q * 2 ^ shift + acc := by rw [harith]

theorem varintDecode_encode (v : Nat) (hv : v < 2 ^ 64) :
    varintDecode (varintEncode v) = some v := by
  unfold varintDecode
  have h := varintDecodeAux_encode v 0 0 (by decide : 0 < 63)
    (by decide : 0 < 2 ^ 0) (by simpa using hv)
  simpa using h

theorem varintDecode_nil : varintDecode [] = none := rfl

theorem varintDecode_concrete_128 : varintDecode [128, 1] = some 128 := by decide

theorem varintDecode_truncated : varintDecode [128] = none := by decide

theorem varintDecode_rejects_overflow_byte : varintDecode [255, 255, 255, 255, 255, 255, 255, 255, 255, 2] = none := by
  decide

/-! ### Signed 64-bit bit patterns and float bit payloads -/

/-- Two's-complement 64-bit pattern of a signed 64-bit integer, as the low
    `64` bits of the infinite two's-complement representation. -/
def int64Pattern (x : Int) : Nat :=
  (x % (2 ^ 64 : Int)).toNat

theorem int64Pattern_lt (x : Int) : int64Pattern x < 2 ^ 64 := by
  unfold int64Pattern
  let M : Int := 2 ^ 64
  have hMpos : 0 < M := by decide
  have hr0 : 0 ≤ x % M := Int.emod_nonneg x (by decide : M ≠ 0)
  have hrM : x % M < M := Int.emod_lt_of_pos x hMpos
  have hcast : (((x % M).toNat : Nat) : Int) = x % M := Int.toNat_of_nonneg hr0
  have hlt_int : (((x % M).toNat : Nat) : Int) < ((2 ^ 64 : Nat) : Int) := by
    rw [hcast]
    exact hrM
  exact (Int.ofNat_lt).mp hlt_int

theorem toSigned_i64_range (raw : Nat) (h : raw < 2 ^ 64) :
    -(2 ^ 63 : Int) ≤ toSigned 64 raw ∧ toSigned 64 raw ≤ (2 ^ 63 : Int) - 1 := by
  unfold toSigned
  have hhalf : (2 : Nat) ^ (64 - 1) = 2 ^ 63 := by decide
  rw [hhalf]
  by_cases hb : raw ≥ 2 ^ 63
  · rw [if_pos hb]; omega
  · rw [if_neg hb]; omega

theorem toSigned_64_pattern (x : Int) (hlo : -(2 ^ 63 : Int) ≤ x)
    (hhi : x ≤ (2 ^ 63 : Int) - 1) :
    toSigned 64 (int64Pattern x) = x := by
  unfold int64Pattern toSigned
  let M : Int := 2 ^ 64
  let r : Int := x % M
  have hMpos : 0 < M := by decide
  have hr0 : 0 ≤ r := Int.emod_nonneg x (by decide : M ≠ 0)
  have hrM : r < M := Int.emod_lt_of_pos x hMpos
  have hcast : ((r.toNat : Nat) : Int) = r := Int.toNat_of_nonneg hr0
  have hraw : (x % M).toNat = r.toNat := rfl
  rw [hraw]
  have hhalf : (2 : Nat) ^ (64 - 1) = 2 ^ 63 := by decide
  by_cases hx : 0 ≤ x
  · have hxM : x < M := by omega
    have hxm : x % M = x := Int.emod_eq_of_lt hx hxM
    have hreq : r = x := hxm
    have hlt : r.toNat < 2 ^ 63 := by
      rw [hreq]
      exact (Int.ofNat_lt).mp (by
        show (x.toNat : Int) < ((2 ^ 63 : Nat) : Int)
        rw [Int.toNat_of_nonneg hx]
        omega)
    rw [hhalf]
    have hnot : ¬ r.toNat ≥ 2 ^ 63 := by omega
    rw [if_neg hnot]
    exact hcast.trans hreq
  · have hxneg : x < 0 := by omega
    have hxge : -(2 ^ 64 : Int) < x := by omega
    have hxM0 : 0 ≤ x + M := by omega
    have hxMlt : x + M < M := by omega
    have hmodeq : (x + M) % M = x % M := by
      rw [Int.add_emod]
      have hMmod : M % M = 0 := by
        have := Int.emod_eq_of_lt (a := 0) (b := M) (by omega) hMpos
        simpa using this
      rw [hMmod, Int.add_zero]
      exact Int.emod_eq_of_lt hr0 hrM
    have hxmod : x % M = x + M := by
      rw [Int.emod_eq_of_lt hxM0 hxMlt] at hmodeq
      exact hmodeq.symm
    have hreq : r = x + M := hxmod
    have hcast2 : ((r.toNat : Nat) : Int) = x + M := hcast.trans hreq
    have hge : r.toNat ≥ 2 ^ 63 := by
      have hge_int : ((2 ^ 63 : Nat) : Int) ≤ (r.toNat : Int) := by
        rw [hcast2]
        omega
      exact (Int.ofNat_le).mp hge_int
    rw [hhalf]
    rw [if_pos hge]
    have hsub : ((r.toNat : Int) - (2 ^ 64 : Int)) = x := by
      rw [hcast2]
      omega
    exact hsub

/-- `binary_encode_i64` two's-complement byte payload. -/
def putSigned64 (x : Int) (big : Bool) : List Nat :=
  putBytes (int64Pattern x) 8 big

theorem putSigned64_length (x : Int) (big : Bool) :
    (putSigned64 x big).length = 8 := by
  unfold putSigned64
  rw [putBytes_length]

theorem putSigned64_lt_256 (x : Int) (big : Bool) :
    ∀ b ∈ putSigned64 x big, b < 256 := by
  unfold putSigned64
  exact putBytes_lt_256 (int64Pattern x) 8 big

theorem decode_i64_encode_i64 (x : Int) (big : Bool)
    (hlo : -(2 ^ 63 : Int) ≤ x) (hhi : x ≤ (2 ^ 63 : Int) - 1) :
    toSigned 64 (readBytes (putSigned64 x big) big) = x := by
  unfold putSigned64
  rw [readBytes_putBytes_of_lt (int64Pattern x) 8 big (int64Pattern_lt x)]
  exact toSigned_64_pattern x hlo hhi

/-- Bit payload transmitted by `binary_encode_f32` after the runtime conversion
    to its 32-bit representation. -/
def f32BitsBytes (bits : Nat) (big : Bool) : List Nat :=
  putBytes bits 4 big

/-- Bit payload transmitted by `binary_encode_f64` after the runtime conversion
    to its 64-bit representation. -/
def f64BitsBytes (bits : Nat) (big : Bool) : List Nat :=
  putBytes bits 8 big

theorem f32BitsBytes_length (bits : Nat) (big : Bool) :
    (f32BitsBytes bits big).length = 4 := by
  unfold f32BitsBytes
  rw [putBytes_length]

theorem f64BitsBytes_length (bits : Nat) (big : Bool) :
    (f64BitsBytes bits big).length = 8 := by
  unfold f64BitsBytes
  rw [putBytes_length]

theorem f32BitsBytes_lt_256 (bits : Nat) (big : Bool) :
    ∀ b ∈ f32BitsBytes bits big, b < 256 := by
  unfold f32BitsBytes
  exact putBytes_lt_256 bits 4 big

theorem f64BitsBytes_lt_256 (bits : Nat) (big : Bool) :
    ∀ b ∈ f64BitsBytes bits big, b < 256 := by
  unfold f64BitsBytes
  exact putBytes_lt_256 bits 8 big

theorem read_f32BitsBytes (bits : Nat) (big : Bool) (h : bits < 2 ^ 32) :
    readBytes (f32BitsBytes bits big) big = bits := by
  unfold f32BitsBytes
  exact readBytes_putBytes_of_lt bits 4 big (by simpa using h)

theorem read_f64BitsBytes (bits : Nat) (big : Bool) (h : bits < 2 ^ 64) :
    readBytes (f64BitsBytes bits big) big = bits := by
  unfold f64BitsBytes
  exact readBytes_putBytes_of_lt bits 8 big (by simpa using h)


end XDesign.Stdlib.Binary
