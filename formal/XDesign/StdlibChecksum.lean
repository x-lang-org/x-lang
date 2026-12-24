/-
  XDesign.Stdlib.Checksum
  -----------------------
  Lean model and proofs for pure checksum loops in X's `hash` module
  (`stdlib/core/data/hash.x`) that back `core/data/crc32.x` (`crc32_checksum`) and
  `core/data/adler32.x` (`adler32_checksum`).

  Model conventions
  * X integers are signed 64-bit. Regular Python/lean `Nat` arithmetic below
    models the non-negative operands/results of these checksums (`0..2^32-1`);
    logical right shift of an unsigned 32-bit register equals Nat division
    by 2. The xor/mask on `Nat` below (`^^^`, `&&&`) agree with the 64-bit
    X operations on values `< 2^32`.
  * CRC-32: reflected polynomial `0xEDB88320` (decimal 3988292384), initial
    `0xFFFFFFFF`, final XOR `0xFFFFFFFF`, 8 bit steps per byte
    (`hash.x:21`).
  * Adler-32: `a = 1`, `b = 0`, per byte `a = (a+b) % 65521`,
    `b = (b+a) % 65521`, result `(b << 16) | a` (`hash.x:42`).
-/
namespace XDesign.Stdlib.Checksum

def POLY32 : Nat := 3988292384  -- 0xEDB88320

def MOD_ADLER : Nat := 65521

/-- One CRC-32 bit step (reflected). -/
def crcBit (crc : Nat) : Nat :=
  if crc &&& 1 = 1 then (crc / 2) ^^^ POLY32 else crc / 2

/-- `n` bit steps, matching the inner `while bit < 8` loop. -/
def crcBits : Nat → Nat → Nat
  | 0, crc => crc
  | n + 1, crc => crcBits n (crcBit crc)

/-- One byte step: xor byte then 8 bit steps. -/
def crcByte (crc b : Nat) : Nat := crcBits 8 (crc ^^^ b)

/-- `hash_crc32` byte loop. -/
def crcLoop (crc : Nat) : List Nat → Nat
  | [] => crc
  | b :: rest => crcLoop (crcByte crc b) rest

/-- `hash.crc32` (`hash.x:21`). -/
def crc32 (bs : List Nat) : Nat := crcLoop 4294967295 bs ^^^ 4294967295

/-- Adler state loop, returning `(a, b)`. -/
def adlerLoop (a b : Nat) : List Nat → Nat × Nat
  | [] => (a, b)
  | x :: rest => adlerLoop ((a + x) % MOD_ADLER) ((b + (a + x) % MOD_ADLER) % MOD_ADLER) rest

/-- `hash.adler32` (`hash.x:42`). -/
def adler32 (bs : List Nat) : Nat :=
  let p := adlerLoop 1 0 bs
  (p.2 % 65536) * 65536 + (p.1 % 65536)

theorem crc32_empty : crc32 [] = 0 := by
  unfold crc32 crcLoop
  decide

theorem adler32_empty : adler32 [] = 1 := by
  unfold adler32 adlerLoop
  decide

/-! ### Range bounds -/

theorem crcBit_lt (crc : Nat) (h : crc < 4294967296) : crcBit crc < 4294967296 := by
  unfold crcBit POLY32
  split
  · have h1 : crc / 2 < 2 ^ 32 := by omega
    have h2 : 3988292384 < 2 ^ 32 := by decide
    exact Nat.xor_lt_two_pow h1 h2
  · omega

theorem crcBits_lt (n : Nat) (crc : Nat) (h : crc < 4294967296) :
    crcBits n crc < 4294967296 := by
  induction n generalizing crc with
  | zero => simpa [crcBits] using h
  | succ n ih => exact ih _ (crcBit_lt crc h)

theorem crcByte_lt (crc b : Nat) (hc : crc < 4294967296) (hb : b < 256) :
    crcByte crc b < 4294967296 := by
  unfold crcByte
  apply crcBits_lt
  have h1 : crc < 2 ^ 32 := by omega
  have h2 : b < 2 ^ 32 := by omega
  exact Nat.xor_lt_two_pow h1 h2

theorem crcLoop_lt (crc : Nat) (h : crc < 4294967296) (bs : List Nat)
    (hb : ∀ b ∈ bs, b < 256) : crcLoop crc bs < 4294967296 := by
  induction bs generalizing crc with
  | nil => exact h
  | cons b rest ih =>
    apply ih
    · exact crcByte_lt crc b h (hb b (by simp))
    · intro x hx; exact hb x (by simp [hx])

theorem crc32_lt (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) :
    crc32 bs < 4294967296 := by
  unfold crc32
  have h1 : crcLoop 4294967295 bs < 4294967296 :=
    crcLoop_lt 4294967295 (by decide) bs hb
  have h2 : 4294967295 < 2 ^ 32 := by decide
  have h3 : crcLoop 4294967295 bs < 2 ^ 32 := by omega
  exact Nat.xor_lt_two_pow h3 h2

theorem crc32_cons (b : Nat) (rest : List Nat) :
    crc32 (b :: rest) = (crcLoop (crcByte 4294967295 b) rest ^^^ 4294967295) := by
  rfl

theorem crcLoop_append_one (pre : List Nat) (b : Nat) (c : Nat) :
    crcLoop c (pre ++ [b]) = crcByte (crcLoop c pre) b := by
  induction pre generalizing c with
  | nil => simp [crcLoop]
  | cons x xt ih =>
    simp only [List.cons_append, crcLoop]
    exact ih (crcByte c x)

theorem crc32_incremental (pre : List Nat) (b : Nat) :
    crc32 (pre ++ [b]) = crcByte (crcLoop 4294967295 pre) b ^^^ 4294967295 := by
  unfold crc32
  rw [crcLoop_append_one]

/-! ### Adler-32 bounds and step laws -/

theorem adlerLoop_range (a b : Nat) (bs : List Nat)
    (ha : a < MOD_ADLER) (hb : b < MOD_ADLER) :
    (adlerLoop a b bs).1 < MOD_ADLER ∧ (adlerLoop a b bs).2 < MOD_ADLER := by
  induction bs generalizing a b with
  | nil => exact ⟨ha, hb⟩
  | cons x rest ih =>
    simp only [adlerLoop]
    apply ih
    · exact Nat.mod_lt _ (by decide : 0 < MOD_ADLER)
    · exact Nat.mod_lt _ (by decide : 0 < MOD_ADLER)

theorem adler32_lt (bs : List Nat) : adler32 bs < 4294967296 := by
  unfold adler32
  have h := adlerLoop_range 1 0 bs (by decide) (by decide)
  rcases h with ⟨ha, hb⟩
  have hb2 : (adlerLoop 1 0 bs).2 % 65536 < 65536 := Nat.mod_lt _ (by decide : 0 < 65536)
  have ha2 : (adlerLoop 1 0 bs).1 % 65536 < 65536 := Nat.mod_lt _ (by decide : 0 < 65536)
  generalize hp : adlerLoop 1 0 bs = p at ha hb hb2 ha2 ⊢
  rcases p with ⟨pa, pb⟩
  simp only at ha hb hb2 ha2 ⊢
  have h1 : pb % 65536 ≤ 65535 := by omega
  have h2 : pa % 65536 ≤ 65535 := by omega
  have h3 : (pb % 65536) * 65536 ≤ 65535 * 65536 := Nat.mul_le_mul_right 65536 h1
  omega

theorem adler32_cons (x : Nat) (rest : List Nat) :
    adler32 (x :: rest) =
      (let p := adlerLoop ((1 + x) % MOD_ADLER) ((1 + x) % MOD_ADLER) rest
       (p.2 % 65536) * 65536 + (p.1 % 65536)) := by
  unfold adler32
  have hstep : adlerLoop 1 0 (x :: rest) =
      adlerLoop ((1 + x) % MOD_ADLER) ((0 + (1 + x) % MOD_ADLER) % MOD_ADLER) rest := by
    rw [adlerLoop]
  rw [hstep]
  have hb0 : (0 + (1 + x) % MOD_ADLER) % MOD_ADLER = (1 + x) % MOD_ADLER := by
    rw [Nat.zero_add]
    have hlt := Nat.mod_lt (1 + x) (by decide : 0 < MOD_ADLER)
    exact Nat.mod_eq_of_lt hlt
  simp only [hb0]

/-- The Adler `a` accumulator equals the running byte sum mod 65521. -/
def adlerAFold (a : Nat) : List Nat → Nat
  | [] => a
  | x :: rest => adlerAFold ((a + x) % MOD_ADLER) rest

theorem adlerLoop_a_eq (a b : Nat) (bs : List Nat) :
    (adlerLoop a b bs).1 = adlerAFold a bs := by
  induction bs generalizing a b with
  | nil => rfl
  | cons x rest ih =>
    simp only [adlerLoop, adlerAFold]
    exact ih _ _

theorem adlerAFold_append (a : Nat) (xs ys : List Nat) :
    adlerAFold a (xs ++ ys) = adlerAFold (adlerAFold a xs) ys := by
  induction xs generalizing a with
  | nil => rfl
  | cons x xt ih =>
    simp only [List.cons_append, adlerAFold]
    exact ih _

/-! ### Generic reflected CRC model and algebraic laws -/

def crcBitPoly (poly crc : Nat) : Nat :=
  if crc &&& 1 = 1 then (crc / 2) ^^^ poly else crc / 2

def crcBitsPoly : Nat → Nat → Nat → Nat
  | 0, _, crc => crc
  | n + 1, poly, crc => crcBitsPoly n poly (crcBitPoly poly crc)

def crcBytePoly (poly crc b : Nat) : Nat := crcBitsPoly 8 poly (crc ^^^ b)

def crcLoopPoly (poly crc : Nat) : List Nat → Nat
  | [] => crc
  | b :: rest => crcLoopPoly poly (crcBytePoly poly crc b) rest

def crcParam (poly init fin : Nat) (bs : List Nat) : Nat :=
  crcLoopPoly poly init bs ^^^ fin

theorem and_one_eq_mod_two (x : Nat) : x &&& 1 = x % 2 := by
  have h := Nat.and_two_pow_sub_one_eq_mod x 1
  simpa using h

theorem crcBitPoly_lt_two_pow (poly crc w : Nat) (hp : poly < 2 ^ w) (hc : crc < 2 ^ w) :
    crcBitPoly poly crc < 2 ^ w := by
  unfold crcBitPoly
  split
  · have h1 : crc / 2 < 2 ^ w := by omega
    exact Nat.xor_lt_two_pow h1 hp
  · omega

theorem crcBitsPoly_lt_two_pow (n poly crc w : Nat) (hp : poly < 2 ^ w) (hc : crc < 2 ^ w) :
    crcBitsPoly n poly crc < 2 ^ w := by
  induction n generalizing crc with
  | zero => simpa [crcBitsPoly] using hc
  | succ n ih => exact ih (crcBitPoly poly crc) (crcBitPoly_lt_two_pow poly crc w hp hc)

theorem crcBytePoly_lt_two_pow (poly crc b w : Nat) (hp : poly < 2 ^ w)
    (hc : crc < 2 ^ w) (hb : b < 2 ^ w) :
    crcBytePoly poly crc b < 2 ^ w := by
  unfold crcBytePoly
  apply crcBitsPoly_lt_two_pow
  · exact hp
  · exact Nat.xor_lt_two_pow hc hb

theorem crcLoopPoly_lt_two_pow (poly crc w : Nat) (hp : poly < 2 ^ w) (hc : crc < 2 ^ w)
    (bs : List Nat) (hb : ∀ b ∈ bs, b < 2 ^ w) :
    crcLoopPoly poly crc bs < 2 ^ w := by
  induction bs generalizing crc with
  | nil => exact hc
  | cons b rest ih =>
      apply ih
      · exact crcBytePoly_lt_two_pow poly crc b w hp hc (hb b (by simp))
      · intro x hx; exact hb x (by simp [hx])

theorem crcParam_lt_two_pow (poly init fin w : Nat) (hp : poly < 2 ^ w)
    (hi : init < 2 ^ w) (hf : fin < 2 ^ w) (bs : List Nat)
    (hb : ∀ b ∈ bs, b < 2 ^ w) :
    crcParam poly init fin bs < 2 ^ w := by
  unfold crcParam
  exact Nat.xor_lt_two_pow (crcLoopPoly_lt_two_pow poly init w hp hi bs hb) hf

theorem crcLoopPoly_append (poly crc : Nat) (xs ys : List Nat) :
    crcLoopPoly poly crc (xs ++ ys) = crcLoopPoly poly (crcLoopPoly poly crc xs) ys := by
  induction xs generalizing crc with
  | nil => rfl
  | cons b rest ih =>
      simp only [List.cons_append, crcLoopPoly]
      exact ih _

theorem crcLoopPoly_append_one (poly crc : Nat) (pre : List Nat) (b : Nat) :
    crcLoopPoly poly crc (pre ++ [b]) = crcBytePoly poly (crcLoopPoly poly crc pre) b := by
  rw [crcLoopPoly_append]
  rfl

theorem crcParam_incremental (poly init fin : Nat) (pre : List Nat) (b : Nat) :
    crcParam poly init fin (pre ++ [b]) =
      crcBytePoly poly (crcLoopPoly poly init pre) b ^^^ fin := by
  unfold crcParam
  rw [crcLoopPoly_append_one]

theorem crcParam_append (poly init fin : Nat) (xs ys : List Nat) :
    crcParam poly init fin (xs ++ ys) =
      crcParam poly (crcLoopPoly poly init xs) fin ys := by
  unfold crcParam
  rw [crcLoopPoly_append]

theorem crcParam_self_empty (poly c : Nat) : crcParam poly c c [] = 0 := by
  unfold crcParam crcLoopPoly
  exact Nat.xor_self c

theorem crc32_eq_param (bs : List Nat) :
    crc32 bs = crcParam POLY32 4294967295 4294967295 bs := by
  have hbit : ∀ crc, crcBitPoly POLY32 crc = crcBit crc := fun _ => rfl
  have hbits : ∀ n crc, crcBitsPoly n POLY32 crc = crcBits n crc := by
    intro n
    induction n with
    | zero => intro crc; rfl
    | succ n ih =>
        intro crc
        simp only [crcBitsPoly, crcBits]
        rw [hbit]
        exact ih _
  have hbyte : ∀ crc b, crcBytePoly POLY32 crc b = crcByte crc b := by
    intro crc b
    unfold crcBytePoly crcByte
    exact hbits 8 (crc ^^^ b)
  have hloop : ∀ crc bs, crcLoopPoly POLY32 crc bs = crcLoop crc bs := by
    intro crc bs
    induction bs generalizing crc with
    | nil => rfl
    | cons b rest ih =>
        simp only [crcLoopPoly, crcLoop]
        rw [hbyte]
        exact ih _
  unfold crc32 crcParam
  rw [hloop]

/-! ### CRC-32C, CRC-32K and CRC-64/XZ -/

def POLY32C : Nat := 2197175160
def POLY32K : Nat := 3945912366
def POLY64XZ : Nat := 14514072000185962306
def U32MAX : Nat := 4294967295
def U32MOD : Nat := 4294967296
def U64MAX : Nat := 18446744073709551615
def U64MOD : Nat := 18446744073709551616

def crc32c (bs : List Nat) : Nat := crcParam POLY32C U32MAX U32MAX bs
def crc32Koopman (bs : List Nat) : Nat := crcParam POLY32K U32MAX U32MAX bs
def crc64 (bs : List Nat) : Nat := crcParam POLY64XZ U64MAX U64MAX bs

theorem crc32c_lt (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) : crc32c bs < U32MOD := by
  unfold crc32c
  have hp : POLY32C < 2 ^ 32 := by decide
  have hi : U32MAX < 2 ^ 32 := by decide
  have hb' : ∀ b ∈ bs, b < 2 ^ 32 := by
    intro b h; have := hb b h; omega
  have := crcParam_lt_two_pow POLY32C U32MAX U32MAX 32 hp hi hi bs hb'
  simpa [U32MOD] using this

theorem crc32Koopman_lt (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) :
    crc32Koopman bs < U32MOD := by
  unfold crc32Koopman
  have hp : POLY32K < 2 ^ 32 := by decide
  have hi : U32MAX < 2 ^ 32 := by decide
  have hb' : ∀ b ∈ bs, b < 2 ^ 32 := by
    intro b h; have := hb b h; omega
  have := crcParam_lt_two_pow POLY32K U32MAX U32MAX 32 hp hi hi bs hb'
  simpa [U32MOD] using this

theorem crc64_lt (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) : crc64 bs < U64MOD := by
  unfold crc64
  have hp : POLY64XZ < 2 ^ 64 := by decide
  have hi : U64MAX < 2 ^ 64 := by decide
  have hb' : ∀ b ∈ bs, b < 2 ^ 64 := by
    intro b h; have := hb b h; omega
  have := crcParam_lt_two_pow POLY64XZ U64MAX U64MAX 64 hp hi hi bs hb'
  simpa [U64MOD] using this

theorem crc32c_empty : crc32c [] = 0 := crcParam_self_empty POLY32C U32MAX
theorem crc32Koopman_empty : crc32Koopman [] = 0 := crcParam_self_empty POLY32K U32MAX
theorem crc64_empty : crc64 [] = 0 := crcParam_self_empty POLY64XZ U64MAX

theorem crc32c_incremental (pre : List Nat) (b : Nat) :
    crc32c (pre ++ [b]) = crcBytePoly POLY32C (crcLoopPoly POLY32C U32MAX pre) b ^^^ U32MAX :=
  crcParam_incremental POLY32C U32MAX U32MAX pre b

theorem crc32Koopman_incremental (pre : List Nat) (b : Nat) :
    crc32Koopman (pre ++ [b]) =
      crcBytePoly POLY32K (crcLoopPoly POLY32K U32MAX pre) b ^^^ U32MAX :=
  crcParam_incremental POLY32K U32MAX U32MAX pre b

theorem crc64_incremental (pre : List Nat) (b : Nat) :
    crc64 (pre ++ [b]) = crcBytePoly POLY64XZ (crcLoopPoly POLY64XZ U64MAX pre) b ^^^ U64MAX :=
  crcParam_incremental POLY64XZ U64MAX U64MAX pre b

def crcUpdate (poly fin prev : Nat) (data : List Nat) : Nat :=
  crcLoopPoly poly (prev ^^^ fin) data ^^^ fin

theorem crcUpdate_concat (poly init fin prev : Nat) (pre data : List Nat) :
    crcUpdate poly fin (crcParam poly init fin pre) data =
      crcParam poly init fin (pre ++ data) := by
  unfold crcUpdate crcParam
  have hcancel : (crcLoopPoly poly init pre ^^^ fin) ^^^ fin = crcLoopPoly poly init pre := by
    calc (crcLoopPoly poly init pre ^^^ fin) ^^^ fin
        = crcLoopPoly poly init pre ^^^ (fin ^^^ fin) := by ac_rfl
      _ = crcLoopPoly poly init pre := by rw [Nat.xor_self, Nat.xor_zero]
  rw [hcancel]
  exact congrArg (fun x => x ^^^ fin) (crcLoopPoly_append poly init pre data).symm

theorem crc32Update_lt (prev : Nat) (data : List Nat) (hp : prev < U32MOD)
    (hb : ∀ b ∈ data, b < 256) : crcUpdate POLY32 U32MAX prev data < U32MOD := by
  unfold crcUpdate
  unfold U32MOD at hp
  have hp' : prev < 2 ^ 32 := hp
  have hfin : U32MAX < 2 ^ 32 := by decide
  have hpoly : POLY32 < 2 ^ 32 := by decide
  have hprev : prev ^^^ U32MAX < 2 ^ 32 := Nat.xor_lt_two_pow hp' hfin
  have hb' : ∀ b ∈ data, b < 2 ^ 32 := by
    intro b h; have := hb b h; omega
  have hloop := crcLoopPoly_lt_two_pow POLY32 _ 32 hpoly hprev data hb'
  have hx := Nat.xor_lt_two_pow hloop hfin
  simpa [U32MOD] using hx

theorem crc32_update_concat (pre data : List Nat) :
    crcUpdate POLY32 U32MAX (crc32 pre) data = crc32 (pre ++ data) := by
  rw [crc32_eq_param pre, crc32_eq_param (pre ++ data)]
  exact crcUpdate_concat POLY32 4294967295 4294967295 0 pre data

theorem crc32c_update_concat (pre data : List Nat) :
    crcUpdate POLY32C U32MAX (crc32c pre) data = crc32c (pre ++ data) := by
  unfold crc32c
  exact crcUpdate_concat POLY32C U32MAX U32MAX 0 pre data

/-! ### CRC linearity over GF(2) -/

theorem xor_div_two (x y : Nat) : (x ^^^ y) / 2 = (x / 2) ^^^ (y / 2) := by
  apply Nat.eq_of_testBit_eq
  intro i
  rw [Nat.testBit_div_two, Nat.testBit_xor]
  rw [Nat.testBit_xor, Nat.testBit_div_two x i, Nat.testBit_div_two y i]

theorem xor_parity (x y : Nat) : (x ^^^ y) % 2 = (x % 2) ^^^ (y % 2) := by
  have h : (x ^^^ y) % 2 = x % 2 ^^^ y % 2 := by
    simpa using (Nat.xor_mod_two_pow (a := x) (b := y) (n := 1))
  exact h

theorem crcBitPoly_xor (poly x y : Nat) :
    crcBitPoly poly (x ^^^ y) = crcBitPoly poly x ^^^ crcBitPoly poly y := by
  have hx := Nat.mod_two_eq_zero_or_one x
  have hy := Nat.mod_two_eq_zero_or_one y
  unfold crcBitPoly
  rw [and_one_eq_mod_two, and_one_eq_mod_two, and_one_eq_mod_two, xor_parity, xor_div_two]
  rcases hx with hx | hx <;> rcases hy with hy | hy
  · simp [hx, hy]
  · simp [hx, hy]; ac_rfl
  · simp [hx, hy]; ac_rfl
  · have hp : (x % 2 ^^^ y % 2) = 0 := by rw [hx, hy]; decide
    simp [hx, hy, hp]
    calc x / 2 ^^^ y / 2
        = (x / 2 ^^^ y / 2) ^^^ 0 := by rw [Nat.xor_zero]
      _ = (x / 2 ^^^ y / 2) ^^^ (poly ^^^ poly) := by rw [Nat.xor_self]
      _ = x / 2 ^^^ poly ^^^ (y / 2 ^^^ poly) := by ac_rfl

theorem crcBitsPoly_xor (n poly x y : Nat) :
    crcBitsPoly n poly (x ^^^ y) =
      crcBitsPoly n poly x ^^^ crcBitsPoly n poly y := by
  induction n generalizing x y with
  | zero => rfl
  | succ n ih =>
      simp only [crcBitsPoly]
      rw [crcBitPoly_xor, ih]

theorem crcBytePoly_decomp (poly s b : Nat) :
    crcBytePoly poly s b =
      crcBytePoly poly s 0 ^^^ crcBytePoly poly 0 b := by
  unfold crcBytePoly
  simp only [Nat.xor_zero, Nat.zero_xor]
  rw [← crcBitsPoly_xor 8 poly s b]

theorem crcBytePoly_xor_zero (poly a c : Nat) :
    crcBytePoly poly (a ^^^ c) 0 =
      crcBytePoly poly a 0 ^^^ crcBytePoly poly c 0 := by
  unfold crcBytePoly
  simp only [Nat.xor_zero]
  rw [← crcBitsPoly_xor 8 poly a c]

theorem crcBytePoly_xor (poly a c x y : Nat) :
    crcBytePoly poly (a ^^^ c) (x ^^^ y) =
      crcBytePoly poly a x ^^^ crcBytePoly poly c y := by
  unfold crcBytePoly
  rw [← crcBitsPoly_xor 8 poly (a ^^^ x) (c ^^^ y)]
  congr 1
  ac_rfl

theorem crcLoopPoly_zero_xor_state (poly : Nat) (n a c : Nat) :
    crcLoopPoly poly (a ^^^ c) (List.replicate n 0) =
      crcLoopPoly poly a (List.replicate n 0) ^^^
        crcLoopPoly poly c (List.replicate n 0) := by
  induction n generalizing a c with
  | zero => simp [crcLoopPoly]
  | succ n ih =>
      simp only [List.replicate_succ, crcLoopPoly]
      rw [crcBytePoly_xor_zero]
      exact ih _ _

theorem crcLoopPoly_state_decomp (poly s : Nat) (msg : List Nat) :
    crcLoopPoly poly s msg =
      crcLoopPoly poly 0 msg ^^^
        crcLoopPoly poly s (List.replicate msg.length 0) := by
  induction msg generalizing s with
  | nil => simp [crcLoopPoly]
  | cons b rest ih =>
      simp only [List.length_cons, List.replicate_succ, crcLoopPoly]
      rw [crcBytePoly_decomp poly s b]
      rw [ih (crcBytePoly poly s 0 ^^^ crcBytePoly poly 0 b)]
      rw [crcLoopPoly_zero_xor_state poly rest.length]
      rw [ih (crcBytePoly poly 0 b)]
      ac_rfl

def xorLists : List Nat → List Nat → List Nat
  | [], _ => []
  | _, [] => []
  | x :: xs, y :: ys => (x ^^^ y) :: xorLists xs ys

theorem crcLoopPoly_xor (poly : Nat) (xs ys : List Nat) (hlen : xs.length = ys.length)
    (a c : Nat) :
    crcLoopPoly poly (a ^^^ c) (xorLists xs ys) =
      crcLoopPoly poly a xs ^^^ crcLoopPoly poly c ys := by
  induction xs generalizing ys a c with
  | nil =>
      cases ys with
      | nil => simp [xorLists, crcLoopPoly]
      | cons y ys => simp at hlen
  | cons x xs ih =>
      cases ys with
      | nil => simp at hlen
      | cons y ys =>
          have hlen' : xs.length = ys.length := by simp at hlen; omega
          simp only [xorLists, crcLoopPoly]
          rw [crcBytePoly_xor poly a c x y]
          exact ih ys hlen' _ _

theorem xorLists_length (xs ys : List Nat) (hlen : xs.length = ys.length) :
    (xorLists xs ys).length = xs.length := by
  induction xs generalizing ys with
  | nil => simp [xorLists]
  | cons x xs ih =>
      cases ys with
      | nil => simp at hlen
      | cons y ys =>
          have hlen' : xs.length = ys.length := by simp at hlen; omega
          simp [xorLists, ih ys hlen']

theorem xor_triple_self (x : Nat) : x ^^^ x ^^^ x = x := by
  calc x ^^^ x ^^^ x = (x ^^^ x) ^^^ x := by ac_rfl
    _ = x := by rw [Nat.xor_self, Nat.zero_xor]

theorem xor_linear_form (a b z i : Nat) :
    a ^^^ z ^^^ (b ^^^ z) ^^^ z ^^^ i =
      a ^^^ i ^^^ (b ^^^ i) ^^^ (z ^^^ i) := by
  have hl : a ^^^ z ^^^ (b ^^^ z) ^^^ z ^^^ i =
      a ^^^ b ^^^ (z ^^^ z ^^^ z) ^^^ i := by ac_rfl
  have hr : a ^^^ i ^^^ (b ^^^ i) ^^^ (z ^^^ i) =
      a ^^^ b ^^^ z ^^^ (i ^^^ i ^^^ i) := by ac_rfl
  rw [hl, hr, xor_triple_self z, xor_triple_self i]

theorem crcLoopPoly_zero_state_translation (poly init : Nat) (msg : List Nat) :
    crcLoopPoly poly 0 msg =
      crcLoopPoly poly init msg ^^^
        crcLoopPoly poly init (List.replicate msg.length 0) := by
  have h := crcLoopPoly_state_decomp poly init msg
  calc crcLoopPoly poly 0 msg
      = (crcLoopPoly poly 0 msg ^^^
          crcLoopPoly poly init (List.replicate msg.length 0)) ^^^
          crcLoopPoly poly init (List.replicate msg.length 0) := by
        rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
    _ = crcLoopPoly poly init msg ^^^
          crcLoopPoly poly init (List.replicate msg.length 0) := by
        rw [← h]

theorem crcParam_xor_lists (poly init : Nat) (xs ys : List Nat)
    (hlen : xs.length = ys.length) :
    crcParam poly init init (xorLists xs ys) =
      crcParam poly init init xs ^^^ crcParam poly init init ys ^^^
        crcParam poly init init (List.replicate xs.length 0) := by
  unfold crcParam
  rw [crcLoopPoly_state_decomp poly init (xorLists xs ys)]
  rw [xorLists_length xs ys hlen]
  have h0 := crcLoopPoly_xor poly xs ys hlen 0 0
  simp only [Nat.xor_self] at h0
  rw [h0]
  rw [crcLoopPoly_zero_state_translation poly init xs]
  rw [crcLoopPoly_zero_state_translation poly init ys]
  rw [← hlen]
  exact xor_linear_form _ _ _ init

theorem crc32_xor_lists (xs ys : List Nat) (hlen : xs.length = ys.length) :
    crc32 (xorLists xs ys) =
      crc32 xs ^^^ crc32 ys ^^^ crc32 (List.replicate xs.length 0) := by
  rw [crc32_eq_param (xorLists xs ys), crc32_eq_param xs, crc32_eq_param ys,
    crc32_eq_param (List.replicate xs.length 0)]
  exact crcParam_xor_lists POLY32 4294967295 xs ys hlen

/-! ### Adler-32 closed form -/

def adlerWeighted : List Nat → Nat
  | [] => 0
  | x :: xs => (xs.length + 1) * x + adlerWeighted xs

theorem mod_mul_right_congr (x y m : Nat) : (x * (y % m)) % m = (x * y) % m := by
  rw [Nat.mul_mod x (y % m) m, Nat.mul_mod x y m, Nat.mod_mod y m]

theorem mod_add_right_congr (z x m : Nat) : (z + x) % m = (z + x % m) % m := by
  rw [Nat.add_mod z x m, Nat.add_mod z (x % m) m, Nat.mod_mod x m]

theorem add_preserve_mod (X Y Y' M : Nat) (h : Y % M = Y' % M) :
    (X + Y) % M = (X + Y') % M := by
  rw [Nat.add_mod X Y M, Nat.add_mod X Y' M, h]

theorem add3_preserve_mod (X Y Y' W M : Nat) (h : Y % M = Y' % M) :
    (X + Y + W) % M = (X + Y' + W) % M := by
  rw [Nat.add_assoc X Y W, Nat.add_assoc X Y' W]
  rw [Nat.add_mod X (Y + W) M, Nat.add_mod X (Y' + W) M]
  have hYW : (Y + W) % M = (Y' + W) % M := by
    rw [Nat.add_mod Y W M, Nat.add_mod Y' W M, h]
  rw [hYW]

theorem add_nested_preserve_mod (X Y Y' W M : Nat) (h : Y % M = Y' % M) :
    (X + (Y + W)) % M = (X + (Y' + W)) % M := by
  rw [← Nat.add_assoc, ← Nat.add_assoc]
  exact add3_preserve_mod X Y Y' W M h

theorem adlerLoop_b_eq (a b : Nat) (ha : a < MOD_ADLER) (hb : b < MOD_ADLER)
    (bs : List Nat) :
    (adlerLoop a b bs).2 = (b + bs.length * a + adlerWeighted bs) % MOD_ADLER := by
  induction bs generalizing a b with
  | nil =>
      simp [adlerLoop, adlerWeighted, Nat.mod_eq_of_lt hb]
  | cons x xs ih =>
      simp only [adlerLoop, adlerWeighted, List.length_cons]
      have ha' : (a + x) % MOD_ADLER < MOD_ADLER := Nat.mod_lt _ (by decide : 0 < MOD_ADLER)
      have hb' : (b + (a + x) % MOD_ADLER) % MOD_ADLER < MOD_ADLER :=
        Nat.mod_lt _ (by decide : 0 < MOD_ADLER)
      rw [ih ((a + x) % MOD_ADLER) ((b + (a + x) % MOD_ADLER) % MOD_ADLER) ha' hb']
      have hb1 : (b + (a + x) % MOD_ADLER) % MOD_ADLER =
          (b + (a + x)) % MOD_ADLER := by
        calc (b + (a + x) % MOD_ADLER) % MOD_ADLER
            = (b % MOD_ADLER + ((a + x) % MOD_ADLER) % MOD_ADLER) % MOD_ADLER :=
              Nat.add_mod b ((a + x) % MOD_ADLER) MOD_ADLER
          _ = (b % MOD_ADLER + (a + x) % MOD_ADLER) % MOD_ADLER := by
              rw [Nat.mod_mod (a + x) MOD_ADLER]
          _ = (b + (a + x)) % MOD_ADLER := by
              rw [← Nat.add_mod b (a + x) MOD_ADLER]
      have hprod : (xs.length * ((a + x) % MOD_ADLER)) % MOD_ADLER =
          (xs.length * (a + x)) % MOD_ADLER :=
        mod_mul_right_congr xs.length (a + x) MOD_ADLER
      have htake : ((b + (a + x) % MOD_ADLER) % MOD_ADLER +
          xs.length * ((a + x) % MOD_ADLER) + adlerWeighted xs) % MOD_ADLER =
          (b + a + x + xs.length * (a + x) + adlerWeighted xs) % MOD_ADLER := by
        rw [hb1]
        rw [Nat.add_assoc ((b + (a + x)) % MOD_ADLER)
            (xs.length * ((a + x) % MOD_ADLER)) (adlerWeighted xs)]
        rw [Nat.mod_add_mod (b + (a + x)) MOD_ADLER
            (xs.length * ((a + x) % MOD_ADLER) + adlerWeighted xs)]
        rw [Nat.add_assoc (b + a + x) (xs.length * (a + x)) (adlerWeighted xs)]
        rw [← Nat.add_assoc b a x]
        exact add_nested_preserve_mod (b + a + x)
          (xs.length * ((a + x) % MOD_ADLER))
          (xs.length * (a + x)) (adlerWeighted xs) MOD_ADLER hprod
      rw [htake]
      have halg : b + a + x + xs.length * (a + x) + adlerWeighted xs =
          b + (xs.length + 1) * a + ((xs.length + 1) * x + adlerWeighted xs) := by
        rw [Nat.mul_add xs.length a x,
            Nat.add_mul xs.length 1 a, Nat.one_mul,
            Nat.add_mul xs.length 1 x, Nat.one_mul]
        ac_rfl
      rw [halg]

theorem adler32_closed (bs : List Nat) :
    adler32 bs =
      ((bs.length + adlerWeighted bs) % MOD_ADLER % 65536) * 65536 +
        (adlerAFold 1 bs % 65536) := by
  unfold adler32
  have hb := adlerLoop_b_eq 1 0 (by decide) (by decide) bs
  have ha := adlerLoop_a_eq 1 0 bs
  have hpair : adlerLoop 1 0 bs = ((adlerAFold 1 bs), ((bs.length + adlerWeighted bs) % MOD_ADLER)) := by
    have h := adlerLoop_a_eq 1 0 bs
    have h2 := adlerLoop_b_eq 1 0 (by decide) (by decide) bs
    -- use cases on pair
    have hfst : (adlerLoop 1 0 bs).1 = adlerAFold 1 bs := h
    have hsnd : (adlerLoop 1 0 bs).2 = (bs.length + adlerWeighted bs) % MOD_ADLER := by
      rw [hb]; simp
    rcases hp : adlerLoop 1 0 bs with ⟨x, y⟩
    simp only [hp] at hfst hsnd
    subst hfst; subst hsnd
    rfl
  rw [hpair]

theorem adlerLoop_append (a b : Nat) (xs ys : List Nat) :
    adlerLoop a b (xs ++ ys) =
      adlerLoop (adlerLoop a b xs).1 (adlerLoop a b xs).2 ys := by
  induction xs generalizing a b with
  | nil => rfl
  | cons x rest ih =>
      simp only [List.cons_append, adlerLoop]
      exact ih _ _

/-! ### FNV-1a and Murmur finalizer -/

def FNV_OFFSET_32 : Nat := 2166136261
def FNV_PRIME_32 : Nat := 16777619
def FNV_OFFSET_64 : Nat := 14695981039346656037
def FNV_PRIME_64 : Nat := 1099511628211
def FNV32_MOD : Nat := 4294967296
def FNV64_MOD : Nat := 18446744073709551616

def fnv32Loop (h : Nat) : List Nat → Nat
  | [] => h
  | b :: rest => fnv32Loop (((h ^^^ b) * FNV_PRIME_32) % FNV32_MOD) rest

def fnv64Loop (h : Nat) : List Nat → Nat
  | [] => h
  | b :: rest => fnv64Loop (((h ^^^ b) * FNV_PRIME_64) % FNV64_MOD) rest

def fnv1a32 (bs : List Nat) : Nat := fnv32Loop FNV_OFFSET_32 bs
def fnv1a64 (bs : List Nat) : Nat := fnv64Loop FNV_OFFSET_64 bs

theorem fnv32Loop_lt (h : Nat) (bs : List Nat) (hh : h < FNV32_MOD) :
    fnv32Loop h bs < FNV32_MOD := by
  induction bs generalizing h with
  | nil => exact hh
  | cons b rest ih =>
      simp only [fnv32Loop]
      apply ih
      unfold FNV32_MOD
      exact Nat.mod_lt _ (by decide : 0 < 4294967296)

theorem fnv64Loop_lt (h : Nat) (bs : List Nat) (hh : h < FNV64_MOD) :
    fnv64Loop h bs < FNV64_MOD := by
  induction bs generalizing h with
  | nil => exact hh
  | cons b rest ih =>
      simp only [fnv64Loop]
      apply ih
      unfold FNV64_MOD
      exact Nat.mod_lt _ (by decide : 0 < 18446744073709551616)

theorem fnv32Loop_append (h : Nat) (xs ys : List Nat) :
    fnv32Loop h (xs ++ ys) = fnv32Loop (fnv32Loop h xs) ys := by
  induction xs generalizing h with
  | nil => rfl
  | cons b rest ih =>
      simp only [List.cons_append, fnv32Loop]
      exact ih _

theorem fnv64Loop_append (h : Nat) (xs ys : List Nat) :
    fnv64Loop h (xs ++ ys) = fnv64Loop (fnv64Loop h xs) ys := by
  induction xs generalizing h with
  | nil => rfl
  | cons b rest ih =>
      simp only [List.cons_append, fnv64Loop]
      exact ih _

theorem fnv1a32_empty : fnv1a32 [] = FNV_OFFSET_32 := rfl
theorem fnv1a64_empty : fnv1a64 [] = FNV_OFFSET_64 := rfl

theorem fnv1a32_lt (bs : List Nat) : fnv1a32 bs < FNV32_MOD :=
  fnv32Loop_lt _ _ (by decide)

theorem fnv1a64_lt (bs : List Nat) : fnv1a64 bs < FNV64_MOD :=
  fnv64Loop_lt _ _ (by decide)

theorem fnv1a32_append (xs ys : List Nat) :
    fnv1a32 (xs ++ ys) = fnv32Loop (fnv1a32 xs) ys :=
  fnv32Loop_append _ xs ys

theorem fnv1a64_append (xs ys : List Nat) :
    fnv1a64 (xs ++ ys) = fnv64Loop (fnv1a64 xs) ys :=
  fnv64Loop_append _ xs ys

def MURMUR_M1 : Nat := 18397679294719823053
def MURMUR_M2 : Nat := 14181476777654086739

def murmurFinalize (h : Nat) : Nat :=
  let a := h ^^^ (h / 2 ^ 33)
  let b := (a * MURMUR_M1) % FNV64_MOD
  let c := b ^^^ (b / 2 ^ 33)
  let d := (c * MURMUR_M2) % FNV64_MOD
  d ^^^ (d / 2 ^ 33)

def hashBytes (bs : List Nat) : Nat := murmurFinalize (fnv1a64 bs)

theorem murmurFinalize_lt (h : Nat) (hh : h < FNV64_MOD) :
    murmurFinalize h < FNV64_MOD := by
  have hmod : FNV64_MOD = 2 ^ 64 := by decide
  have hh2 : h < 2 ^ 64 := by rw [hmod] at hh; exact hh
  have h1div : h / 2 ^ 33 < 2 ^ 64 := by
    have hle : h / 2 ^ 33 ≤ h := Nat.div_le_self h _
    omega
  have ha : h ^^^ (h / 2 ^ 33) < 2 ^ 64 := Nat.xor_lt_two_pow hh2 h1div
  have hb : ((h ^^^ (h / 2 ^ 33)) * MURMUR_M1) % 2 ^ 64 < 2 ^ 64 :=
    Nat.mod_lt _ (by decide : 0 < 2 ^ 64)
  have hbdiv : (((h ^^^ (h / 2 ^ 33)) * MURMUR_M1) % 2 ^ 64) / 2 ^ 33 < 2 ^ 64 := by
    have hle : (((h ^^^ (h / 2 ^ 33)) * MURMUR_M1) % 2 ^ 64) / 2 ^ 33 ≤
        ((h ^^^ (h / 2 ^ 33)) * MURMUR_M1) % 2 ^ 64 := Nat.div_le_self _ _
    omega
  have hc : (((h ^^^ (h / 2 ^ 33)) * MURMUR_M1) % 2 ^ 64) ^^^
      ((((h ^^^ (h / 2 ^ 33)) * MURMUR_M1) % 2 ^ 64) / 2 ^ 33) < 2 ^ 64 :=
    Nat.xor_lt_two_pow hb hbdiv
  let a := h ^^^ (h / 2 ^ 33)
  let b := (a * MURMUR_M1) % 2 ^ 64
  let c := b ^^^ (b / 2 ^ 33)
  have hd : (c * MURMUR_M2) % 2 ^ 64 < 2 ^ 64 :=
    Nat.mod_lt _ (by decide : 0 < 2 ^ 64)
  let d := (c * MURMUR_M2) % 2 ^ 64
  have hddiv : d / 2 ^ 33 < 2 ^ 64 := by
    have hle : d / 2 ^ 33 ≤ d := Nat.div_le_self d _
    omega
  have hfin : d ^^^ (d / 2 ^ 33) < 2 ^ 64 := Nat.xor_lt_two_pow hd hddiv
  unfold murmurFinalize
  dsimp only
  rw [hmod]
  exact hfin

theorem hashBytes_lt (bs : List Nat) : hashBytes bs < FNV64_MOD :=
  murmurFinalize_lt _ (fnv1a64_lt bs)

end XDesign.Stdlib.Checksum
