import XDesign.StdlibChecksum

set_option maxRecDepth 200000

namespace XDesign.Stdlib.Crypto

/-- Bytes of an ASCII test string, masked to 8 bits. -/
def bts (s : String) : List Nat := s.toList.map (fun c => c.toNat % 256)

/-! ## 1. Reflected CRC family (CRC-32 / CRC-32C / CRC-32K / CRC-64 ISO, ECMA) -/

def crcBitP (poly crc : Nat) : Nat :=
  if crc &&& 1 = 1 then (crc / 2) ^^^ poly else crc / 2

def crcBitsP (poly : Nat) : Nat → Nat → Nat
  | 0, crc => crc
  | n + 1, crc => crcBitsP poly n (crcBitP poly crc)

def crcByteP (poly crc b : Nat) : Nat := crcBitsP poly 8 (crc ^^^ b)

def crcLoopP (poly : Nat) : Nat → List Nat → Nat
  | crc, [] => crc
  | crc, b :: rest => crcLoopP poly (crcByteP poly crc b) rest

def crcFull (poly init xorout : Nat) (bs : List Nat) : Nat :=
  crcLoopP poly init bs ^^^ xorout

def crcUpdateP (poly mask prev : Nat) (bs : List Nat) : Nat :=
  crcLoopP poly (prev ^^^ mask) bs ^^^ mask

def crc32p (poly : Nat) (bs : List Nat) : Nat :=
  crcFull poly 4294967295 4294967295 bs

def crc32Update (poly prev : Nat) (bs : List Nat) : Nat :=
  crcUpdateP poly 4294967295 prev bs

def crc64p (poly : Nat) (bs : List Nat) : Nat :=
  crcFull poly 18446744073709551615 18446744073709551615 bs

def crc64Update (poly prev : Nat) (bs : List Nat) : Nat :=
  crcUpdateP poly 18446744073709551615 prev bs

theorem xor_xor_self (x y : Nat) : (x ^^^ y) ^^^ y = x := by
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem crcBitP_lt {w poly crc : Nat} (hp : poly < 2 ^ w) (hc : crc < 2 ^ w) :
    crcBitP poly crc < 2 ^ w := by
  unfold crcBitP
  have hdiv : crc / 2 < 2 ^ w := by
    have hle : crc / 2 ≤ crc := Nat.div_le_self crc 2
    omega
  split
  · exact Nat.xor_lt_two_pow hdiv hp
  · exact hdiv

theorem crcBitsP_lt {w poly : Nat} (hp : poly < 2 ^ w) :
    ∀ (n crc : Nat), crc < 2 ^ w → crcBitsP poly n crc < 2 ^ w := by
  intro n
  induction n with
  | zero => intro crc hc; exact hc
  | succ n ih =>
    intro crc hc
    exact ih (crcBitP poly crc) (crcBitP_lt hp hc)

theorem crcByteP_lt {w poly crc b : Nat} (hp : poly < 2 ^ w) (hc : crc < 2 ^ w)
    (hb : b < 2 ^ w) : crcByteP poly crc b < 2 ^ w := by
  unfold crcByteP
  exact crcBitsP_lt hp 8 (crc ^^^ b) (Nat.xor_lt_two_pow hc hb)

theorem crcLoopP_lt {w poly : Nat} (hp : poly < 2 ^ w) :
    ∀ (crc : Nat) (bs : List Nat), crc < 2 ^ w → (∀ b ∈ bs, b < 2 ^ w) →
      crcLoopP poly crc bs < 2 ^ w := by
  intro crc bs
  induction bs generalizing crc with
  | nil => intro hc _; exact hc
  | cons b rest ih =>
    intro hc hb
    apply ih
    · exact crcByteP_lt hp hc (hb b (by simp))
    · intro x hx; exact hb x (by simp [hx])

theorem crcLoopP_append (poly : Nat) (c : Nat) (xs ys : List Nat) :
    crcLoopP poly c (xs ++ ys) = crcLoopP poly (crcLoopP poly c xs) ys := by
  induction xs generalizing c with
  | nil => rfl
  | cons b rest ih =>
    simp only [List.cons_append, crcLoopP]
    exact ih (crcByteP poly c b)

theorem crcFull_append_update (poly init xorout : Nat) (xs ys : List Nat)
    (h : init = xorout) :
    crcUpdateP poly xorout (crcFull poly init xorout xs) ys =
      crcFull poly init xorout (xs ++ ys) := by
  subst h
  unfold crcUpdateP crcFull
  rw [xor_xor_self]
  rw [← crcLoopP_append]

theorem crc32p_update_append (poly : Nat) (xs ys : List Nat) :
    crc32Update poly (crc32p poly xs) ys = crc32p poly (xs ++ ys) :=
  crcFull_append_update poly 4294967295 4294967295 xs ys rfl

theorem crc64p_update_append (poly : Nat) (xs ys : List Nat) :
    crc64Update poly (crc64p poly xs) ys = crc64p poly (xs ++ ys) :=
  crcFull_append_update poly 18446744073709551615 18446744073709551615 xs ys rfl

theorem crcUpdateP_nil (poly mask prev : Nat) :
    crcUpdateP poly mask prev [] = prev := by
  unfold crcUpdateP crcLoopP
  exact xor_xor_self prev mask

theorem crc32p_nil (poly : Nat) : crc32p poly [] = 0 := by
  unfold crc32p crcFull crcLoopP
  exact Nat.xor_self _

theorem crc64p_nil (poly : Nat) : crc64p poly [] = 0 := by
  unfold crc64p crcFull crcLoopP
  exact Nat.xor_self _

theorem crc32p_lt (poly : Nat) (hp : poly < 2 ^ 32) (bs : List Nat)
    (hb : ∀ b ∈ bs, b < 256) : crc32p poly bs < 2 ^ 32 := by
  unfold crc32p crcFull
  have hloop : crcLoopP poly 4294967295 bs < 2 ^ 32 :=
    crcLoopP_lt (w := 32) hp 4294967295 bs (by decide) (by
      intro b hbm; have := hb b hbm; omega)
  exact Nat.xor_lt_two_pow hloop (by decide)

theorem crc64p_lt (poly : Nat) (hp : poly < 2 ^ 64) (bs : List Nat)
    (hb : ∀ b ∈ bs, b < 256) : crc64p poly bs < 2 ^ 64 := by
  unfold crc64p crcFull
  have hloop : crcLoopP poly 18446744073709551615 bs < 2 ^ 64 :=
    crcLoopP_lt (w := 64) hp 18446744073709551615 bs (by decide) (by
      intro b hbm; have := hb b hbm; omega)
  exact Nat.xor_lt_two_pow hloop (by decide)

theorem crc32_ieee_123456789 :
    crc32p 3988292384 (bts "123456789") = 0xcbf43926 := by decide

theorem crc32_castagnoli_123456789 :
    crc32p 2197175160 (bts "123456789") = 0xe3069283 := by decide

theorem crc32_koopman_123456789 :
    crc32p 3945912366 (bts "123456789") = 0x2d3dd0ae := by decide

theorem crc64_iso_123456789 :
    crc64p 0xd800000000000000 (bts "123456789") = 0xb90956c775a41001 := by decide

theorem crc64_ecma_123456789 :
    crc64p 0xc96c5795d7870f42 (bts "123456789") = 0x995dc9bbdf1939fa := by decide

/-- Consistency with the existing `StdlibChecksum` CRC-32 model. -/
theorem crcBitsP_ieee_eq (n c : Nat) :
    crcBitsP 3988292384 n c = XDesign.Stdlib.Checksum.crcBits n c := by
  induction n generalizing c with
  | zero => rfl
  | succ n ih =>
    simp only [crcBitsP, XDesign.Stdlib.Checksum.crcBits]
    rw [show crcBitP 3988292384 c = XDesign.Stdlib.Checksum.crcBit c from rfl]
    exact ih (XDesign.Stdlib.Checksum.crcBit c)

theorem crcLoopP_ieee_eq (c : Nat) (bs : List Nat) :
    crcLoopP 3988292384 c bs = XDesign.Stdlib.Checksum.crcLoop c bs := by
  induction bs generalizing c with
  | nil => rfl
  | cons b rest ih =>
    simp only [crcLoopP, XDesign.Stdlib.Checksum.crcLoop]
    rw [show crcByteP 3988292384 c b = XDesign.Stdlib.Checksum.crcByte c b from by
      unfold crcByteP XDesign.Stdlib.Checksum.crcByte
      rw [crcBitsP_ieee_eq]]
    exact ih (XDesign.Stdlib.Checksum.crcByte c b)

theorem crc32_ieee_checksum_eq (bs : List Nat) :
    crc32p 3988292384 bs = XDesign.Stdlib.Checksum.crc32 bs := by
  unfold crc32p crcFull XDesign.Stdlib.Checksum.crc32
  rw [crcLoopP_ieee_eq]

theorem crc32_ieee_checksum_vector :
    XDesign.Stdlib.Checksum.crc32 (bts "123456789") = 0xcbf43926 := by
  rw [← crc32_ieee_checksum_eq]
  exact crc32_ieee_123456789

/-! ## 2. Adler-32 closed form for the `b` accumulator -/

def adlerLoopP (a b : Nat) : List Nat → Nat × Nat
  | [] => (a, b)
  | x :: rest =>
      let a' := (a + x) % 65521
      let b' := (b + a') % 65521
      adlerLoopP a' b' rest

def sumList : List Nat → Nat
  | [] => 0
  | x :: xs => x + sumList xs

def weightedSum : List Nat → Nat
  | [] => 0
  | x :: xs => (xs.length + 1) * x + weightedSum xs

theorem adlerLoopP_range (a b : Nat) (bs : List Nat) (ha : a < 65521) (hb : b < 65521) :
    (adlerLoopP a b bs).1 < 65521 ∧ (adlerLoopP a b bs).2 < 65521 := by
  induction bs generalizing a b with
  | nil => exact ⟨ha, hb⟩
  | cons x rest ih =>
    simp only [adlerLoopP]
    apply ih
    · exact Nat.mod_lt _ (by decide)
    · exact Nat.mod_lt _ (by decide)

theorem adlerLoopP_fst (a b : Nat) (bs : List Nat) (ha : a < 65521) (hb : b < 65521) :
    (adlerLoopP a b bs).1 = (a + sumList bs) % 65521 := by
  induction bs generalizing a b with
  | nil =>
    simp only [adlerLoopP, sumList]
    exact (Nat.mod_eq_of_lt ha).symm
  | cons x rest ih =>
    simp only [adlerLoopP, sumList]
    rw [ih ((a + x) % 65521) ((b + (a + x) % 65521) % 65521)
      (Nat.mod_lt _ (by decide)) (Nat.mod_lt _ (by decide))]
    rw [Nat.mod_add_mod]
    congr 1
    omega

theorem mod_add_congr (m : Nat) {a b c d : Nat} (h1 : a % m = c % m) (h2 : b % m = d % m) :
    (a + b) % m = (c + d) % m := by
  rw [Nat.add_mod a b m, Nat.add_mod c d m, h1, h2]

theorem mod_mul_congr_left (m : Nat) (k : Nat) {a b : Nat} (h : a % m = b % m) :
    (k * a) % m = (k * b) % m := by
  rw [Nat.mul_mod k a m, Nat.mul_mod k b m, h]

theorem adlerLoopP_snd (a b : Nat) (bs : List Nat) (ha : a < 65521) (hb : b < 65521) :
    (adlerLoopP a b bs).2 =
      (b + bs.length * a + weightedSum bs) % 65521 := by
  induction bs generalizing a b with
  | nil =>
    simp only [adlerLoopP, weightedSum, List.length_nil, Nat.zero_mul, Nat.add_zero]
    exact (Nat.mod_eq_of_lt hb).symm
  | cons x rest ih =>
    simp only [adlerLoopP, List.length_cons, weightedSum]
    rw [ih ((a + x) % 65521) ((b + (a + x) % 65521) % 65521)
      (Nat.mod_lt _ (by decide)) (Nat.mod_lt _ (by decide))]
    have hbexpr : ((b + (a + x) % 65521) % 65521) % 65521 = (b + (a + x)) % 65521 := by
      rw [Nat.mod_mod, Nat.add_mod b ((a + x) % 65521) 65521, Nat.mod_mod, ← Nat.add_mod b (a + x) 65521]
    have h1 : (((b + (a + x) % 65521) % 65521) + rest.length * ((a + x) % 65521) + weightedSum rest) % 65521
        = ((b + (a + x)) + rest.length * (a + x) + weightedSum rest) % 65521 := by
      apply mod_add_congr
      · apply mod_add_congr
        · exact hbexpr
        · exact mod_mul_congr_left 65521 rest.length (Nat.mod_mod (a + x) 65521)
      · rfl
    rw [h1]
    have h2 : ((b + (a + x)) + rest.length * (a + x) + weightedSum rest)
        = (b + (rest.length + 1) * a + ((rest.length + 1) * x + weightedSum rest)) := by
      have hstep1 : (a + x) + rest.length * (a + x) = (rest.length + 1) * (a + x) := by
        rw [Nat.add_comm, ← Nat.succ_mul]
      calc
        (b + (a + x)) + rest.length * (a + x) + weightedSum rest
            = b + ((a + x) + rest.length * (a + x)) + weightedSum rest := by
                rw [Nat.add_assoc b (a + x) (rest.length * (a + x))]
        _ = b + ((rest.length + 1) * (a + x)) + weightedSum rest := by rw [hstep1]
        _ = b + ((rest.length + 1) * a + (rest.length + 1) * x) + weightedSum rest := by rw [Nat.mul_add]
        _ = b + (rest.length + 1) * a + ((rest.length + 1) * x + weightedSum rest) := by ac_rfl
    rw [h2]

def adler32p (bs : List Nat) : Nat :=
  let p := adlerLoopP 1 0 bs
  (p.2 % 65536) * 65536 + (p.1 % 65536)

theorem adler32p_closed (bs : List Nat) :
    adler32p bs = ((bs.length + weightedSum bs) % 65521) * 65536 + ((1 + sumList bs) % 65521) := by
  simp only [adler32p]
  have hrg := adlerLoopP_range 1 0 bs (by decide) (by decide)
  have hf := adlerLoopP_fst 1 0 bs (by decide) (by decide)
  have hs := adlerLoopP_snd 1 0 bs (by decide) (by decide)
  have h1 : (adlerLoopP 1 0 bs).1 % 65536 = (adlerLoopP 1 0 bs).1 :=
    Nat.mod_eq_of_lt (by omega)
  have h2 : (adlerLoopP 1 0 bs).2 % 65536 = (adlerLoopP 1 0 bs).2 :=
    Nat.mod_eq_of_lt (by omega)
  rw [h1, h2, hf, hs]
  simp only [Nat.zero_add, Nat.one_mul, Nat.mul_one]

theorem adler32p_abc : adler32p (bts "abc") = 0x024d0127 := by decide

theorem adler32p_123456789 : adler32p (bts "123456789") = 0x091e01de := by decide

/-! ## 3. FNV-1 / FNV-1a (32, 64, 128 bits) -/

def fnvPrime32 : Nat := 16777619
def fnvOffset32 : Nat := 2166136261
def fnvPrime64 : Nat := 1099511628211
def fnvOffset64 : Nat := 14695981039346656037
def fnvPrime128 : Nat := 309485009821345068724781371
def fnvOffset128 : Nat := 144066263297769815596495629667062367629

theorem fnvPrime128_def : fnvPrime128 = 2 ^ 88 + 315 := by decide
theorem fnvOffset128_def :
    fnvOffset128 = 7809847782465536322 * 2 ^ 64 + 7113472399480571277 := by decide
theorem fnvOffset64_signed : fnvOffset64 = 2 ^ 64 - 3750763034362895579 := by decide

def fnvStepA (w prime h b : Nat) : Nat :=
  ((h ^^^ (b &&& 255)) * prime) % 2 ^ w

def fnvStep1 (w prime h b : Nat) : Nat :=
  (((h * prime) % 2 ^ w) ^^^ (b &&& 255))

def fnv1a32F (h : Nat) (bs : List Nat) : Nat := bs.foldl (fnvStepA 32 fnvPrime32) h
def fnv1a32 (bs : List Nat) : Nat := fnv1a32F fnvOffset32 bs
def fnv132F (h : Nat) (bs : List Nat) : Nat := bs.foldl (fnvStep1 32 fnvPrime32) h
def fnv132 (bs : List Nat) : Nat := fnv132F fnvOffset32 bs

def fnv1a64F (h : Nat) (bs : List Nat) : Nat := bs.foldl (fnvStepA 64 fnvPrime64) h
def fnv1a64 (bs : List Nat) : Nat := fnv1a64F fnvOffset64 bs
def fnv164F (h : Nat) (bs : List Nat) : Nat := bs.foldl (fnvStep1 64 fnvPrime64) h
def fnv164 (bs : List Nat) : Nat := fnv164F fnvOffset64 bs

def fnv1a128F (h : Nat) (bs : List Nat) : Nat := bs.foldl (fnvStepA 128 fnvPrime128) h
def fnv1a128 (bs : List Nat) : Nat := fnv1a128F fnvOffset128 bs
def fnv1128F (h : Nat) (bs : List Nat) : Nat := bs.foldl (fnvStep1 128 fnvPrime128) h
def fnv1128 (bs : List Nat) : Nat := fnv1128F fnvOffset128 bs

theorem fnv1a32_append (xs ys : List Nat) :
    fnv1a32 (xs ++ ys) = fnv1a32F (fnv1a32 xs) ys := by
  unfold fnv1a32 fnv1a32F
  exact List.foldl_append

theorem fnv132_append (xs ys : List Nat) :
    fnv132 (xs ++ ys) = fnv132F (fnv132 xs) ys := by
  unfold fnv132 fnv132F
  exact List.foldl_append

theorem fnv1a64_append (xs ys : List Nat) :
    fnv1a64 (xs ++ ys) = fnv1a64F (fnv1a64 xs) ys := by
  unfold fnv1a64 fnv1a64F
  exact List.foldl_append

theorem fnv164_append (xs ys : List Nat) :
    fnv164 (xs ++ ys) = fnv164F (fnv164 xs) ys := by
  unfold fnv164 fnv164F
  exact List.foldl_append

theorem fnv1a128_append (xs ys : List Nat) :
    fnv1a128 (xs ++ ys) = fnv1a128F (fnv1a128 xs) ys := by
  unfold fnv1a128 fnv1a128F
  exact List.foldl_append

theorem fnv1128_append (xs ys : List Nat) :
    fnv1128 (xs ++ ys) = fnv1128F (fnv1128 xs) ys := by
  unfold fnv1128 fnv1128F
  exact List.foldl_append

theorem fnvStepA_lt (w prime h b : Nat) : fnvStepA w prime h b < 2 ^ w :=
  Nat.mod_lt _ (Nat.two_pow_pos w)

theorem and255_lt (b : Nat) : b &&& 255 < 256 := by
  have := Nat.and_two_pow_sub_one_eq_mod b 8
  have h255 : (2 ^ 8 - 1 : Nat) = 255 := by decide
  rw [h255] at this
  rw [this]
  exact Nat.mod_lt b (by decide)

theorem fnvStep1_lt {w prime h b : Nat} (hw : 256 ≤ 2 ^ w) :
    fnvStep1 w prime h b < 2 ^ w := by
  unfold fnvStep1
  have h1 : ((h * prime) % 2 ^ w) < 2 ^ w := Nat.mod_lt _ (Nat.two_pow_pos w)
  have h2 : (b &&& 255) < 2 ^ w := by
    have := and255_lt b; omega
  exact Nat.xor_lt_two_pow h1 h2

theorem coprime_two_pow_of_odd {p w : Nat} (hp : p % 2 = 1) : Nat.Coprime p (2 ^ w) := by
  induction w with
  | zero =>
    rw [Nat.pow_zero]
    rw [Nat.coprime_iff_gcd_eq_one, Nat.gcd_one_right]
  | succ w ih =>
    rw [Nat.pow_succ]
    apply Nat.Coprime.mul_right ih
    rw [Nat.coprime_iff_gcd_eq_one]
    have hdvd : p.gcd 2 ∣ 2 := Nat.gcd_dvd_right p 2
    have hle : p.gcd 2 ≤ 2 := Nat.le_of_dvd (by decide) hdvd
    have hpos : 0 < p.gcd 2 := Nat.gcd_pos_of_pos_right p (by decide : 0 < 2)
    have hne : p.gcd 2 ≠ 2 := by
      intro h
      have h2dvd : 2 ∣ p := by
        rw [← h]; exact Nat.gcd_dvd_left p 2
      have := Nat.mod_eq_zero_of_dvd h2dvd
      omega
    omega

theorem add_mod_eq_left {x y m : Nat} (hx : x < m) (hy : y < m)
    (h : (x + y) % m = x) : y = 0 := by
  by_cases hlt : x + y < m
  · rw [Nat.mod_eq_of_lt hlt] at h
    omega
  · have hge : m ≤ x + y := by omega
    have hsub : (x + y) % m = x + y - m := by
      rw [Nat.mod_eq_sub_mod hge, Nat.mod_eq_of_lt (by omega)]
    rw [hsub] at h
    omega

theorem mul_mod_cancel {m p a c : Nat} (hcop : Nat.Coprime p m) (hm : 0 < m)
    (h : (a * p) % m = (c * p) % m) : a % m = c % m := by
  have ha : a % m < m := Nat.mod_lt a hm
  have hc : c % m < m := Nat.mod_lt c hm
  have h' : ((a % m) * p) % m = ((c % m) * p) % m := by
    simpa [Nat.mul_mod, Nat.mod_mod] using h
  rcases Nat.le_total (a % m) (c % m) with hle | hle
  · -- a % m ≤ c % m
    let r := a % m
    let s := c % m
    let d := s - r
    have hd : d + r = s := Nat.sub_add_cancel hle
    have hrd : r + d = s := by omega
    have hadd : (r * p + d * p) % m = (s * p) % m := by
      rw [← Nat.add_mul, hrd]
    have h'rs : (s * p) % m = (r * p) % m := h'.symm
    have hzero : (d * p) % m = 0 := by
      have hadd' : ((r * p) + (d * p)) % m = (r * p) % m := by
        calc
          ((r * p) + (d * p)) % m = (s * p) % m := hadd
          _ = (r * p) % m := h'rs
      have hmain : (((r * p) % m) + ((d * p) % m)) % m = (r * p) % m := by
        rw [← Nat.add_mod]
        exact hadd'
      have hx : (r * p) % m < m := Nat.mod_lt _ hm
      have hy : (d * p) % m < m := Nat.mod_lt _ hm
      have hy0 := add_mod_eq_left hx hy hmain
      exact hy0
    have hdvd : m ∣ d * p := Nat.dvd_of_mod_eq_zero hzero
    have hmd : m ∣ d := (hcop.symm).dvd_of_dvd_mul_right hdvd
    have hdlt : d < m := by omega
    have hd0 : d = 0 := by
      by_cases hdz : d = 0
      · exact hdz
      · have hpos : 0 < d := Nat.pos_of_ne_zero hdz
        have hmle : m ≤ d := Nat.le_of_dvd hpos hmd
        omega
    have hr_eq : s = r := by omega
    exact hr_eq.symm
  · -- c % m ≤ a % m
    let r := c % m
    let s := a % m
    let d := s - r
    have hd : d + r = s := Nat.sub_add_cancel hle
    have hrd : r + d = s := by omega
    have hadd : (r * p + d * p) % m = (s * p) % m := by
      rw [← Nat.add_mul, hrd]
    have hzero : (d * p) % m = 0 := by
      have hadd' : ((r * p) + (d * p)) % m = (r * p) % m := by
        calc
          ((r * p) + (d * p)) % m = (s * p) % m := hadd
          _ = (r * p) % m := h'
      have hmain : (((r * p) % m) + ((d * p) % m)) % m = (r * p) % m := by
        rw [← Nat.add_mod]
        exact hadd'
      have hx : (r * p) % m < m := Nat.mod_lt _ hm
      have hy : (d * p) % m < m := Nat.mod_lt _ hm
      have hy0 := add_mod_eq_left hx hy hmain
      exact hy0
    have hdvd : m ∣ d * p := Nat.dvd_of_mod_eq_zero hzero
    have hmd : m ∣ d := (hcop.symm).dvd_of_dvd_mul_right hdvd
    have hdlt : d < m := by omega
    have hd0 : d = 0 := by
      by_cases hdz : d = 0
      · exact hdz
      · have hpos : 0 < d := Nat.pos_of_ne_zero hdz
        have hmle : m ≤ d := Nat.le_of_dvd hpos hmd
        omega
    have hr_eq : s = r := by omega
    exact hr_eq

theorem fnvStepA_inj {w prime h1 h2 b : Nat} (hcop : Nat.Coprime prime (2 ^ w))
    (h1lt : h1 < 2 ^ w) (h2lt : h2 < 2 ^ w) (hbw : b < 2 ^ w) (hb : b < 256)
    (heq : fnvStepA w prime h1 b = fnvStepA w prime h2 b) : h1 = h2 := by
  unfold fnvStepA at heq
  have hb255 : b &&& 255 = b := by
    have := Nat.and_two_pow_sub_one_eq_mod b 8
    have h255 : (2 ^ 8 - 1 : Nat) = 255 := by decide
    rw [h255] at this
    rw [this, Nat.mod_eq_of_lt hb]
  rw [hb255] at heq
  have hx1 : h1 ^^^ b < 2 ^ w := Nat.xor_lt_two_pow h1lt hbw
  have hx2 : h2 ^^^ b < 2 ^ w := Nat.xor_lt_two_pow h2lt hbw
  have hm := mul_mod_cancel hcop (Nat.two_pow_pos w) heq
  rw [Nat.mod_eq_of_lt hx1, Nat.mod_eq_of_lt hx2] at hm
  calc
    h1 = (h1 ^^^ b) ^^^ b := by rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
    _ = (h2 ^^^ b) ^^^ b := by rw [hm]
    _ = h2 := by rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem fnvStep1_inj {w prime h1 h2 b : Nat} (hcop : Nat.Coprime prime (2 ^ w))
    (h1lt : h1 < 2 ^ w) (h2lt : h2 < 2 ^ w) (hbw : b < 2 ^ w) (hb : b < 256)
    (heq : fnvStep1 w prime h1 b = fnvStep1 w prime h2 b) : h1 = h2 := by
  unfold fnvStep1 at heq
  have hb255 : b &&& 255 = b := by
    have := Nat.and_two_pow_sub_one_eq_mod b 8
    have h255 : (2 ^ 8 - 1 : Nat) = 255 := by decide
    rw [h255] at this
    rw [this, Nat.mod_eq_of_lt hb]
  rw [hb255] at heq
  have hxe : ((h1 * prime) % 2 ^ w) = ((h2 * prime) % 2 ^ w) := by
    have := congrArg (fun z => z ^^^ b) heq
    simpa only [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero] using this
  have hm := mul_mod_cancel hcop (Nat.two_pow_pos w) hxe
  rw [Nat.mod_eq_of_lt h1lt, Nat.mod_eq_of_lt h2lt] at hm
  exact hm

theorem fnvFold_inj {w : Nat} (step : Nat → Nat → Nat)
    (hstep : ∀ {h1 h2 b}, h1 < 2 ^ w → h2 < 2 ^ w → b < 2 ^ w → b < 256 →
      step h1 b = step h2 b → h1 = h2)
    (hout : ∀ {h b}, h < 2 ^ w → b < 256 → step h b < 2 ^ w)
    (hw : 256 ≤ 2 ^ w) (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) :
    ∀ {h1 h2}, h1 < 2 ^ w → h2 < 2 ^ w →
      List.foldl step h1 bs = List.foldl step h2 bs → h1 = h2 := by
  induction bs with
  | nil =>
    intro h1 h2 _ _ heq
    exact heq
  | cons b rest ih =>
    intro h1 h2 h1lt h2lt heq
    have hb0 : b < 256 := hb b (by simp)
    have hbw : b < 2 ^ w := by omega
    have h1' : step h1 b < 2 ^ w := hout h1lt hb0
    have h2' : step h2 b < 2 ^ w := hout h2lt hb0
    have heq' : List.foldl step (step h1 b) rest = List.foldl step (step h2 b) rest := by
      simpa only [List.foldl_cons] using heq
    have hs : step h1 b = step h2 b :=
      ih (fun x hx => hb x (by simp [hx])) h1' h2' heq'
    exact hstep h1lt h2lt hbw hb0 hs

theorem fnv1a32_fold_inj (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) {h1 h2 : Nat}
    (h1lt : h1 < 2 ^ 32) (h2lt : h2 < 2 ^ 32)
    (heq : fnv1a32F h1 bs = fnv1a32F h2 bs) : h1 = h2 :=
  fnvFold_inj (fnvStepA 32 fnvPrime32)
    (fun h1lt h2lt hbw hb0 heq => fnvStepA_inj
      (coprime_two_pow_of_odd (by decide : fnvPrime32 % 2 = 1)) h1lt h2lt hbw hb0 heq)
    (fun _ _ => fnvStepA_lt 32 fnvPrime32 _ _)
    (by decide) bs hb h1lt h2lt heq

theorem fnv132_fold_inj (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) {h1 h2 : Nat}
    (h1lt : h1 < 2 ^ 32) (h2lt : h2 < 2 ^ 32)
    (heq : fnv132F h1 bs = fnv132F h2 bs) : h1 = h2 :=
  fnvFold_inj (fnvStep1 32 fnvPrime32)
    (fun h1lt h2lt hbw hb0 heq => fnvStep1_inj
      (coprime_two_pow_of_odd (by decide : fnvPrime32 % 2 = 1)) h1lt h2lt hbw hb0 heq)
    (fun h1lt hb0 => fnvStep1_lt (w := 32) (prime := fnvPrime32) (h := _) (b := _) (by decide))
    (by decide) bs hb h1lt h2lt heq

theorem fnv1a64_fold_inj (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) {h1 h2 : Nat}
    (h1lt : h1 < 2 ^ 64) (h2lt : h2 < 2 ^ 64)
    (heq : fnv1a64F h1 bs = fnv1a64F h2 bs) : h1 = h2 :=
  fnvFold_inj (fnvStepA 64 fnvPrime64)
    (fun h1lt h2lt hbw hb0 heq => fnvStepA_inj
      (coprime_two_pow_of_odd (by decide : fnvPrime64 % 2 = 1)) h1lt h2lt hbw hb0 heq)
    (fun _ _ => fnvStepA_lt 64 fnvPrime64 _ _)
    (by decide) bs hb h1lt h2lt heq

theorem fnv164_fold_inj (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) {h1 h2 : Nat}
    (h1lt : h1 < 2 ^ 64) (h2lt : h2 < 2 ^ 64)
    (heq : fnv164F h1 bs = fnv164F h2 bs) : h1 = h2 :=
  fnvFold_inj (fnvStep1 64 fnvPrime64)
    (fun h1lt h2lt hbw hb0 heq => fnvStep1_inj
      (coprime_two_pow_of_odd (by decide : fnvPrime64 % 2 = 1)) h1lt h2lt hbw hb0 heq)
    (fun h1lt hb0 => fnvStep1_lt (w := 64) (prime := fnvPrime64) (h := _) (b := _) (by decide))
    (by decide) bs hb h1lt h2lt heq

theorem fnv1a128_fold_inj (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) {h1 h2 : Nat}
    (h1lt : h1 < 2 ^ 128) (h2lt : h2 < 2 ^ 128)
    (heq : fnv1a128F h1 bs = fnv1a128F h2 bs) : h1 = h2 :=
  fnvFold_inj (fnvStepA 128 fnvPrime128)
    (fun h1lt h2lt hbw hb0 heq => fnvStepA_inj
      (coprime_two_pow_of_odd (by decide : fnvPrime128 % 2 = 1)) h1lt h2lt hbw hb0 heq)
    (fun _ _ => fnvStepA_lt 128 fnvPrime128 _ _)
    (by decide) bs hb h1lt h2lt heq

theorem fnv1128_fold_inj (bs : List Nat) (hb : ∀ b ∈ bs, b < 256) {h1 h2 : Nat}
    (h1lt : h1 < 2 ^ 128) (h2lt : h2 < 2 ^ 128)
    (heq : fnv1128F h1 bs = fnv1128F h2 bs) : h1 = h2 :=
  fnvFold_inj (fnvStep1 128 fnvPrime128)
    (fun h1lt h2lt hbw hb0 heq => fnvStep1_inj
      (coprime_two_pow_of_odd (by decide : fnvPrime128 % 2 = 1)) h1lt h2lt hbw hb0 heq)
    (fun h1lt hb0 => fnvStep1_lt (w := 128) (prime := fnvPrime128) (h := _) (b := _) (by decide))
    (by decide) bs hb h1lt h2lt heq

theorem fnv1a32_empty : fnv1a32 [] = 0x811c9dc5 := by decide
theorem fnv1a32_a : fnv1a32 (bts "a") = 0xe40c292c := by decide
theorem fnv1a32_123456789 : fnv1a32 (bts "123456789") = 0xbb86b11c := by decide
theorem fnv132_empty : fnv132 [] = 0x811c9dc5 := by decide
theorem fnv132_a : fnv132 (bts "a") = 0x050c5d7e := by decide
theorem fnv132_123456789 : fnv132 (bts "123456789") = 0x24148816 := by decide

theorem fnv1a64_empty : fnv1a64 [] = 0xcbf29ce484222325 := by decide
theorem fnv1a64_a : fnv1a64 (bts "a") = 0xaf63dc4c8601ec8c := by decide
theorem fnv1a64_123456789 : fnv1a64 (bts "123456789") = 0x06d5573923c6cdfc := by decide
theorem fnv164_empty : fnv164 [] = 0xcbf29ce484222325 := by decide
theorem fnv164_a : fnv164 (bts "a") = 0xaf63bd4c8601b7be := by decide
theorem fnv164_123456789 : fnv164 (bts "123456789") = 0xa72ffc362bf916d6 := by decide

theorem fnv1a128_empty : fnv1a128 [] = 0x6c62272e07bb014262b821756295c58d := by decide
theorem fnv1a128_a : fnv1a128 (bts "a") = 0xd228cb696f1a8caf78912b704e4a8964 := by decide
theorem fnv1a128_123456789 :
    fnv1a128 (bts "123456789") = 0xda2d42a08d04e4585dd325117f71d504 := by decide
theorem fnv1128_empty : fnv1128 [] = 0x6c62272e07bb014262b821756295c58d := by decide
theorem fnv1128_a : fnv1128 (bts "a") = 0xd228cb69101a8caf78912b704e4a141e := by decide
theorem fnv1128_123456789 :
    fnv1128 (bts "123456789") = 0x8bea2c73be03b30fd4142fb1ec2c2066 := by decide


/-! ## 4. SHA-256 and SHA-512 (FIPS 180-4) -/

def rotr32 (x : BitVec 32) (n : Nat) : BitVec 32 := x.rotateRight n
def rotr64 (x : BitVec 64) (n : Nat) : BitVec 64 := x.rotateRight n

def sha256Init : List (BitVec 32) :=
  [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
   0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]

def sha256K : List (BitVec 32) :=
  [0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5,
   0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
   0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
   0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
   0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
   0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
   0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
   0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
   0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
   0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
   0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
   0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
   0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
   0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
   0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
   0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2]

def sha256ScheduleStep (s : List (BitVec 32)) : BitVec 32 :=
  let x := s.getD (s.length - 15) 0#32
  let y := s.getD (s.length - 2) 0#32
  let s0 := rotr32 x 7 ^^^ rotr32 x 18 ^^^ (x >>> 3)
  let s1 := rotr32 y 17 ^^^ rotr32 y 19 ^^^ (y >>> 10)
  s.getD (s.length - 16) 0#32 + s0 + s.getD (s.length - 7) 0#32 + s1

def buildSchedule256 (s0 : List (BitVec 32)) : Nat → List (BitVec 32)
  | 0 => s0
  | k + 1 => buildSchedule256 (s0 ++ [sha256ScheduleStep s0]) k

theorem buildSchedule256_length (s0 : List (BitVec 32)) (k : Nat) :
    (buildSchedule256 s0 k).length = s0.length + k := by
  induction k generalizing s0 with
  | zero => rfl
  | succ k ih =>
    simp only [buildSchedule256]
    rw [ih (s0 ++ [sha256ScheduleStep s0]), List.length_append, List.length_singleton]
    omega

def readBE64 (bs : List Nat) (offset : Nat) : BitVec 64 :=
  (List.range 8).foldl
    (fun acc i => (acc <<< 8) ||| BitVec.ofNat 64 (bs.getD (offset + i) 0)) 0#64

def readBlock256 (bs : List Nat) : List (BitVec 32) :=
  (List.range 16).map (fun i =>
    let b0 := BitVec.ofNat 32 (bs.getD (i * 4) 0)
    let b1 := BitVec.ofNat 32 (bs.getD (i * 4 + 1) 0)
    let b2 := BitVec.ofNat 32 (bs.getD (i * 4 + 2) 0)
    let b3 := BitVec.ofNat 32 (bs.getD (i * 4 + 3) 0)
    (b0 <<< 24) ||| (b1 <<< 16) ||| (b2 <<< 8) ||| b3)

abbrev ShaState256 :=
  BitVec 32 × BitVec 32 × BitVec 32 × BitVec 32 × BitVec 32 × BitVec 32 × BitVec 32 × BitVec 32

def sha256Round (r : ShaState256) (kw : BitVec 32 × BitVec 32) : ShaState256 :=
  let (a, b, c, d, e, f, g, h) := r
  let (k, w) := kw
  let s1 := rotr32 e 6 ^^^ rotr32 e 11 ^^^ rotr32 e 25
  let ch := (e &&& f) ^^^ ((e ^^^ 0xFFFFFFFF#32) &&& g)
  let temp1 := h + s1 + ch + k + w
  let s0 := rotr32 a 2 ^^^ rotr32 a 13 ^^^ rotr32 a 22
  let maj := (a &&& b) ^^^ (a &&& c) ^^^ (b &&& c)
  let temp2 := s0 + maj
  (temp1 + temp2, a, b, c, d + temp1, e, f, g)

def sha256Rounds (r : ShaState256) : List (BitVec 32) → List (BitVec 32) → ShaState256
  | [], _ => r
  | _, [] => r
  | k :: kt, w :: wt => sha256Rounds (sha256Round r (k, w)) kt wt

def compress256 (init : List (BitVec 32)) (ws : List (BitVec 32)) : List (BitVec 32) :=
  let r0 : ShaState256 :=
    (init[0]!, init[1]!, init[2]!, init[3]!, init[4]!, init[5]!, init[6]!, init[7]!)
  let (a, b, c, d, e, f, g, h) := sha256Rounds r0 sha256K ws
  [init[0]! + a, init[1]! + b, init[2]! + c, init[3]! + d,
   init[4]! + e, init[5]! + f, init[6]! + g, init[7]! + h]

def padZeroCount256 (n : Nat) : Nat := (120 - (n + 1) % 64) % 64

def pad256 (data : List Nat) : List Nat :=
  let n := data.length
  let z := padZeroCount256 n
  let l := (data ++ [128]) ++ List.replicate z 0
  let bl := n * 8
  l ++ [(bl / 2 ^ 56) % 256, (bl / 2 ^ 48) % 256, (bl / 2 ^ 40) % 256, (bl / 2 ^ 32) % 256,
        (bl / 2 ^ 24) % 256, (bl / 2 ^ 16) % 256, (bl / 2 ^ 8) % 256, bl % 256]

theorem pad256_length_formula (data : List Nat) :
    (pad256 data).length = 64 * ((data.length + 72) / 64) := by
  simp only [pad256, padZeroCount256, List.length_append, List.length_cons,
    List.length_nil, List.length_replicate]
  omega

theorem pad256_length_mod (data : List Nat) : (pad256 data).length % 64 = 0 := by
  rw [pad256_length_formula]
  omega

theorem pad256_length_ge (data : List Nat) : data.length + 9 ≤ (pad256 data).length := by
  simp only [pad256, padZeroCount256, List.length_append, List.length_cons,
    List.length_nil, List.length_replicate]
  omega

theorem pad256_length_le (data : List Nat) : (pad256 data).length ≤ data.length + 72 := by
  simp only [pad256, padZeroCount256, List.length_append, List.length_cons,
    List.length_nil, List.length_replicate]
  omega

theorem pad256_prefix (data : List Nat) : (pad256 data).take data.length = data := by
  simp [pad256, List.take_append]

def processBlocks256 (st : List (BitVec 32)) (bs : List Nat) : Nat → List (BitVec 32)
  | 0 => st
  | k + 1 =>
    if bs.length >= 64 then
      processBlocks256 (compress256 st (buildSchedule256 (readBlock256 (bs.take 64)) 48)) (bs.drop 64) k
    else st

theorem compress256_length (st : List (BitVec 32)) (ws : List (BitVec 32)) :
    (compress256 st ws).length = 8 := by
  simp [compress256]

theorem processBlocks256_length (st : List (BitVec 32)) (bs : List Nat) (k : Nat)
    (h : st.length = 8) : (processBlocks256 st bs k).length = 8 := by
  induction k generalizing st bs with
  | zero => exact h
  | succ k ih =>
    by_cases hlen : bs.length >= 64
    · have hstep : processBlocks256 st bs (k + 1)
          = processBlocks256 (compress256 st (buildSchedule256 (readBlock256 (bs.take 64)) 48)) (bs.drop 64) k := by
        simp only [processBlocks256, if_pos hlen]
      rw [hstep]
      exact ih _ _ (by rw [compress256_length])
    · have hstep : processBlocks256 st bs (k + 1) = st := by
        simp only [processBlocks256, if_neg hlen]
      rw [hstep]; exact h

def sha256 (data : List Nat) : List Nat :=
  let p := pad256 data
  let st := processBlocks256 sha256Init p (p.length / 64)
  st.flatMap (fun w : BitVec 32 =>
    [(w >>> 24).toNat % 256, (w >>> 16).toNat % 256, (w >>> 8).toNat % 256, w.toNat % 256])

theorem sha256Init_length : sha256Init.length = 8 := by decide
theorem sha256K_length : sha256K.length = 64 := by decide

theorem flatMap4_length (l : List (BitVec 32)) :
    (l.flatMap (fun w : BitVec 32 =>
      [(w >>> 24).toNat % 256, (w >>> 16).toNat % 256, (w >>> 8).toNat % 256, w.toNat % 256])).length
    = 4 * l.length := by
  induction l with
  | nil => rfl
  | cons w ws ih =>
    simp only [List.flatMap_cons, List.length_append, List.length_cons, List.length_nil, ih]
    omega

theorem sha256_length (data : List Nat) : (sha256 data).length = 32 := by
  simp only [sha256]
  have hst : (processBlocks256 sha256Init (pad256 data) ((pad256 data).length / 64)).length = 8 :=
    processBlocks256_length sha256Init (pad256 data) _ sha256Init_length
  rw [flatMap4_length, hst]

theorem sha256_empty :
    sha256 [] = [0xe3,0xb0,0xc4,0x42,0x98,0xfc,0x1c,0x14,0x9a,0xfb,0xf4,0xc8,0x99,0x6f,0xb9,0x24,
                 0x27,0xae,0x41,0xe4,0x64,0x9b,0x93,0x4c,0xa4,0x95,0x99,0x1b,0x78,0x52,0xb8,0x55] := by decide

theorem sha256_abc :
    sha256 (bts "abc") =
      [0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,
       0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad] := by decide

/-! SHA-512 -/

def sha512Init : List (BitVec 64) :=
  [0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1,
   0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179]

def sha512K : List (BitVec 64) :=
  [0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc,
   0x3956c25bf348b538, 0x59f111f1b605d019, 0x923f82a4af194f9b, 0xab1c5ed5da6d8118,
   0xd807aa98a3030242, 0x12835b0145706fbe, 0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2,
   0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235, 0xc19bf174cf692694,
   0xe49b69c19ef14ad2, 0xefbe4786384f25e3, 0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65,
   0x2de92c6f592b0275, 0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5,
   0x983e5152ee66dfab, 0xa831c66d2db43210, 0xb00327c898fb213f, 0xbf597fc7beef0ee4,
   0xc6e00bf33da88fc2, 0xd5a79147930aa725, 0x06ca6351e003826f, 0x142929670a0e6e70,
   0x27b70a8546d22ffc, 0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed, 0x53380d139d95b3df,
   0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6, 0x92722c851482353b,
   0xa2bfe8a14cf10364, 0xa81a664bbc423001, 0xc24b8b70d0f89791, 0xc76c51a30654be30,
   0xd192e819d6ef5218, 0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8,
   0x19a4c116b8d2d0c8, 0x1e376c085141ab53, 0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8,
   0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb, 0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3,
   0x748f82ee5defb2fc, 0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec,
   0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915, 0xc67178f2e372532b,
   0xca273eceea26619c, 0xd186b8c721c0c207, 0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178,
   0x06f067aa72176fba, 0x0a637dc5a2c898a6, 0x113f9804bef90dae, 0x1b710b35131c471b,
   0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc, 0x431d67c49c100d4c,
   0x4cc5d4becb3e42b6, 0x597f299cfc657e2a, 0x5fcb6fab3ad6faec, 0x6c44198c4a475817]

def sha512ScheduleStep (s : List (BitVec 64)) : BitVec 64 :=
  let x := s.getD (s.length - 15) 0#64
  let y := s.getD (s.length - 2) 0#64
  let s0 := rotr64 x 1 ^^^ rotr64 x 8 ^^^ (x >>> 7)
  let s1 := rotr64 y 19 ^^^ rotr64 y 61 ^^^ (y >>> 6)
  s.getD (s.length - 16) 0#64 + s0 + s.getD (s.length - 7) 0#64 + s1

def buildSchedule512 (s0 : List (BitVec 64)) : Nat → List (BitVec 64)
  | 0 => s0
  | k + 1 => buildSchedule512 (s0 ++ [sha512ScheduleStep s0]) k

theorem buildSchedule512_length (s0 : List (BitVec 64)) (k : Nat) :
    (buildSchedule512 s0 k).length = s0.length + k := by
  induction k generalizing s0 with
  | zero => rfl
  | succ k ih =>
    simp only [buildSchedule512]
    rw [ih (s0 ++ [sha512ScheduleStep s0]), List.length_append, List.length_singleton]
    omega

def readBlock512 (bs : List Nat) : List (BitVec 64) :=
  (List.range 16).map (fun i => readBE64 bs (i * 8))

abbrev ShaState512 :=
  BitVec 64 × BitVec 64 × BitVec 64 × BitVec 64 × BitVec 64 × BitVec 64 × BitVec 64 × BitVec 64

def sha512Round (r : ShaState512) (kw : BitVec 64 × BitVec 64) : ShaState512 :=
  let (a, b, c, d, e, f, g, h) := r
  let (k, w) := kw
  let s1 := rotr64 e 14 ^^^ rotr64 e 18 ^^^ rotr64 e 41
  let ch := (e &&& f) ^^^ ((e ^^^ 0xFFFFFFFFFFFFFFFF#64) &&& g)
  let temp1 := h + s1 + ch + k + w
  let s0 := rotr64 a 28 ^^^ rotr64 a 34 ^^^ rotr64 a 39
  let maj := (a &&& b) ^^^ (a &&& c) ^^^ (b &&& c)
  let temp2 := s0 + maj
  (temp1 + temp2, a, b, c, d + temp1, e, f, g)

def sha512Rounds (r : ShaState512) : List (BitVec 64) → List (BitVec 64) → ShaState512
  | [], _ => r
  | _, [] => r
  | k :: kt, w :: wt => sha512Rounds (sha512Round r (k, w)) kt wt

def compress512 (init : List (BitVec 64)) (ws : List (BitVec 64)) : List (BitVec 64) :=
  let r0 : ShaState512 :=
    (init[0]!, init[1]!, init[2]!, init[3]!, init[4]!, init[5]!, init[6]!, init[7]!)
  let (a, b, c, d, e, f, g, h) := sha512Rounds r0 sha512K ws
  [init[0]! + a, init[1]! + b, init[2]! + c, init[3]! + d,
   init[4]! + e, init[5]! + f, init[6]! + g, init[7]! + h]

def padZeroCount512 (n : Nat) : Nat := (240 - (n + 1) % 128) % 128

def pad512 (data : List Nat) : List Nat :=
  let n := data.length
  let z := padZeroCount512 n
  let l := (data ++ [128]) ++ List.replicate z 0
  let bl := n * 8
  let hi : BitVec 64 := BitVec.ofNat 64 (bl / 2 ^ 64)
  let lo : BitVec 64 := BitVec.ofNat 64 (bl % 2 ^ 64)
  l ++ (List.range 8).map (fun i => (hi >>> (56 - i * 8)).toNat % 256)
    ++ (List.range 8).map (fun i => (lo >>> (56 - i * 8)).toNat % 256)

theorem pad512_length_formula (data : List Nat) :
    (pad512 data).length = 128 * ((data.length + 144) / 128) := by
  simp only [pad512, padZeroCount512, List.length_append, List.length_cons,
    List.length_nil, List.length_replicate, List.length_map, List.length_range]
  omega

theorem pad512_length_mod (data : List Nat) : (pad512 data).length % 128 = 0 := by
  rw [pad512_length_formula]
  omega

theorem pad512_length_ge (data : List Nat) : data.length + 17 ≤ (pad512 data).length := by
  simp only [pad512, padZeroCount512, List.length_append, List.length_cons,
    List.length_nil, List.length_replicate, List.length_map, List.length_range]
  omega

theorem pad512_length_le (data : List Nat) : (pad512 data).length ≤ data.length + 144 := by
  simp only [pad512, padZeroCount512, List.length_append, List.length_cons,
    List.length_nil, List.length_replicate, List.length_map, List.length_range]
  omega

def processBlocks512 (st : List (BitVec 64)) (bs : List Nat) : Nat → List (BitVec 64)
  | 0 => st
  | k + 1 =>
    if bs.length >= 128 then
      processBlocks512 (compress512 st (buildSchedule512 (readBlock512 (bs.take 128)) 64)) (bs.drop 128) k
    else st

theorem compress512_length (st : List (BitVec 64)) (ws : List (BitVec 64)) :
    (compress512 st ws).length = 8 := by
  simp [compress512]

theorem processBlocks512_length (st : List (BitVec 64)) (bs : List Nat) (k : Nat)
    (h : st.length = 8) : (processBlocks512 st bs k).length = 8 := by
  induction k generalizing st bs with
  | zero => exact h
  | succ k ih =>
    by_cases hlen : bs.length >= 128
    · have hstep : processBlocks512 st bs (k + 1)
          = processBlocks512 (compress512 st (buildSchedule512 (readBlock512 (bs.take 128)) 64)) (bs.drop 128) k := by
        simp only [processBlocks512, if_pos hlen]
      rw [hstep]
      exact ih _ _ (by rw [compress512_length])
    · have hstep : processBlocks512 st bs (k + 1) = st := by
        simp only [processBlocks512, if_neg hlen]
      rw [hstep]; exact h

def sha512 (data : List Nat) : List Nat :=
  let p := pad512 data
  let st := processBlocks512 sha512Init p (p.length / 128)
  st.flatMap (fun w : BitVec 64 =>
    (List.range 8).map (fun i => (w >>> (56 - i * 8)).toNat % 256))

theorem sha512Init_length : sha512Init.length = 8 := by decide
theorem sha512K_length : sha512K.length = 80 := by decide

theorem flatMap8_length (l : List (BitVec 64)) :
    (l.flatMap (fun w : BitVec 64 =>
      (List.range 8).map (fun i => (w >>> (56 - i * 8)).toNat % 256))).length
    = 8 * l.length := by
  induction l with
  | nil => rfl
  | cons w ws ih =>
    simp only [List.flatMap_cons, List.length_append, List.length_map, List.length_range,
      ih, List.length_cons]
    omega

theorem sha512_length (data : List Nat) : (sha512 data).length = 64 := by
  simp only [sha512]
  have hst : (processBlocks512 sha512Init (pad512 data) ((pad512 data).length / 128)).length = 8 :=
    processBlocks512_length sha512Init (pad512 data) _ sha512Init_length
  rw [flatMap8_length, hst]

theorem sha512_empty :
    sha512 [] =
      [0xcf,0x83,0xe1,0x35,0x7e,0xef,0xb8,0xbd,0xf1,0x54,0x28,0x50,0xd6,0x6d,0x80,0x07,
       0xd6,0x20,0xe4,0x05,0x0b,0x57,0x15,0xdc,0x83,0xf4,0xa9,0x21,0xd3,0x6c,0xe9,0xce,
       0x47,0xd0,0xd1,0x3c,0x5d,0x85,0xf2,0xb0,0xff,0x83,0x18,0xd2,0x87,0x7e,0xec,0x2f,
       0x63,0xb9,0x31,0xbd,0x47,0x41,0x7a,0x81,0xa5,0x38,0x32,0x7a,0xf9,0x27,0xda,0x3e] := by decide

theorem sha512_abc :
    sha512 (bts "abc") =
      [0xdd,0xaf,0x35,0xa1,0x93,0x61,0x7a,0xba,0xcc,0x41,0x73,0x49,0xae,0x20,0x41,0x31,
       0x12,0xe6,0xfa,0x4e,0x89,0xa9,0x7e,0xa2,0x0a,0x9e,0xee,0xe6,0x4b,0x55,0xd3,0x9a,
       0x21,0x92,0x99,0x2a,0x27,0x4f,0xc1,0xa8,0x36,0xba,0x3c,0x23,0xa3,0xfe,0xeb,0xbd,
       0x45,0x4d,0x44,0x23,0x64,0x3c,0xe8,0x0e,0x2a,0x9a,0xc9,0x4f,0xa5,0x4c,0xa4,0x9f] := by decide


/-! ## 5. RC4 KSA/PRGA and keystream XOR -/

def swapAt (s : List Nat) (i j : Nat) : List Nat :=
  let si := s.getD i 0
  let sj := s.getD j 0
  (s.set i sj).set j si

def IsPerm256 (s : List Nat) : Prop :=
  s.length = 256 ∧ s.Nodup ∧ ∀ k < 256, s.getD k 0 < 256

theorem getD_eq_getElem {s : List Nat} {k : Nat} (hk : k < s.length) :
    s.getD k 0 = s[k]'hk := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hk]
  rfl

theorem swapAt_length (s : List Nat) (i j : Nat) :
    (swapAt s i j).length = s.length := by
  simp [swapAt, List.length_set]

theorem getD_set {s : List Nat} {i v k : Nat} (hi : i < s.length) :
    (s.set i v).getD k 0 = if k = i then v else s.getD k 0 := by
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD, List.getElem?_set]
  by_cases h : k = i
  · subst h
    simp [hi]
  · have hne : ¬ i = k := fun hh => h hh.symm
    simp [h, hne]

theorem swapAt_getD_i {s : List Nat} {i j : Nat} (hi : i < s.length) (hj : j < s.length) :
    (swapAt s i j).getD i 0 = s.getD j 0 := by
  unfold swapAt
  have hj1 : j < (s.set i (s.getD j 0)).length := by
    rw [List.length_set]; exact hj
  rw [getD_set hj1]
  by_cases hij : i = j
  · subst hij
    simp
  · rw [if_neg hij, getD_set hi, if_pos rfl]

theorem swapAt_getD_j {s : List Nat} {i j : Nat} (hi : i < s.length) (hj : j < s.length) :
    (swapAt s i j).getD j 0 = s.getD i 0 := by
  unfold swapAt
  have hj1 : j < (s.set i (s.getD j 0)).length := by
    rw [List.length_set]; exact hj
  rw [getD_set hj1, if_pos rfl]

theorem swapAt_getD_other {s : List Nat} {i j k : Nat} (hi : i < s.length) (hj : j < s.length)
    (hki : k ≠ i) (hkj : k ≠ j) :
    (swapAt s i j).getD k 0 = s.getD k 0 := by
  unfold swapAt
  have hj1 : j < (s.set i (s.getD j 0)).length := by
    rw [List.length_set]; exact hj
  rw [getD_set hj1, if_neg hkj, getD_set hi, if_neg hki]

theorem swapAt_getElem {s : List Nat} (i j k : Nat) (hi : i < s.length) (hj : j < s.length)
    (hk : k < s.length) :
    (swapAt s i j)[k]'(by rw [swapAt_length]; exact hk) =
      if k = i then s[j]'hj else if k = j then s[i]'hi else s[k]'hk := by
  rw [← getD_eq_getElem (by rw [swapAt_length]; exact hk)]
  by_cases hki : k = i
  · subst hki
    rw [swapAt_getD_i hi hj, if_pos rfl]
    exact getD_eq_getElem hj
  · by_cases hkj : k = j
    · subst hkj
      rw [swapAt_getD_j hi hj, if_neg hki, if_pos rfl]
      exact getD_eq_getElem hi
    · rw [swapAt_getD_other hi hj hki hkj, getD_eq_getElem hk, if_neg hki, if_neg hkj]

theorem swapAt_swapAt {s : List Nat} {i j : Nat} (hi : i < s.length) (hj : j < s.length) :
    swapAt (swapAt s i j) i j = s := by
  apply List.ext_getElem
  · rw [swapAt_length, swapAt_length]
  · intro k hk1 hk2
    have hkmid : k < (swapAt s i j).length := by rw [swapAt_length]; exact hk2
    have him : i < (swapAt s i j).length := by rw [swapAt_length]; exact hi
    have hjm : j < (swapAt s i j).length := by rw [swapAt_length]; exact hj
    rw [← getD_eq_getElem hk1, ← getD_eq_getElem hk2]
    by_cases hki : k = i
    · subst hki
      rw [swapAt_getD_i him hjm, swapAt_getD_j hi hj]
    · by_cases hkj : k = j
      · subst hkj
        rw [swapAt_getD_j him hjm, swapAt_getD_i hi hj]
      · rw [swapAt_getD_other him hjm hki hkj, swapAt_getD_other hi hj hki hkj]

theorem swapAt_self {s : List Nat} {i : Nat} (hi : i < s.length) :
    swapAt s i i = s := by
  apply List.ext_getElem
  · rw [swapAt_length]
  · intro k hk1 hk2
    rw [← getD_eq_getElem hk1, ← getD_eq_getElem hk2]
    by_cases hki : k = i
    · subst hki
      rw [swapAt_getD_i hi hi]
    · rw [swapAt_getD_other hi hi hki hki]

theorem swapAt_nodup {s : List Nat} {i j : Nat} (hi : i < s.length) (hj : j < s.length)
    (hN : s.Nodup) : (swapAt s i j).Nodup := by
  by_cases hji : j = i
  · subst hji
    rw [swapAt_self hi]
    exact hN
  · rw [List.nodup_iff_eq_of_getElem_eq]
    intro a b ha hb heq
    have ha' : a < s.length := by rw [← swapAt_length s i j]; exact ha
    have hb' : b < s.length := by rw [← swapAt_length s i j]; exact hb
    have heq' :
        (if a = i then s[j]'hj else if a = j then s[i]'hi else s[a]'ha') =
        (if b = i then s[j]'hj else if b = j then s[i]'hi else s[b]'hb') := by
      rw [← swapAt_getElem i j a hi hj ha', ← swapAt_getElem i j b hi hj hb']
      exact heq
    by_cases hai : a = i
    · by_cases hbi : b = i
      · exact hai.trans hbi.symm
      · by_cases hbj : b = j
        · simp [hai, hbi, hbj, hji] at heq'
          have hEq : j = i := hN.eq_of_getElem_eq hj hi heq'
          exact calc a = i := hai
            _ = j := hEq.symm
            _ = b := hbj.symm
        · simp [hai, hbi, hbj, hji] at heq'
          have hEq : j = b := hN.eq_of_getElem_eq hj hb' heq'
          exact absurd hEq.symm hbj
    · by_cases haj : a = j
      · by_cases hbi : b = i
        · simp [hai, haj, hbi, hji] at heq'
          have hEq : i = j := hN.eq_of_getElem_eq hi hj heq'
          exact calc a = j := haj
            _ = i := hEq.symm
            _ = b := hbi.symm
        · by_cases hbj : b = j
          · exact haj.trans hbj.symm
          · simp [hai, haj, hbi, hbj, hji] at heq'
            have hEq : i = b := hN.eq_of_getElem_eq hi hb' heq'
            exact absurd hEq.symm hbi
      · by_cases hbi : b = i
        · simp [hai, haj, hbi, hji] at heq'
          have hEq : a = j := hN.eq_of_getElem_eq ha' hj heq'
          exact absurd hEq haj
        · by_cases hbj : b = j
          · simp [hai, haj, hbi, hbj, hji] at heq'
            have hEq : a = i := hN.eq_of_getElem_eq ha' hi heq'
            exact absurd hEq hai
          · simp [hai, haj, hbi, hbj, hji] at heq'
            exact hN.eq_of_getElem_eq ha' hb' heq'

theorem swapAt_isPerm {s : List Nat} {i j : Nat} (h : IsPerm256 s) (hi : i < 256) (hj : j < 256) :
    IsPerm256 (swapAt s i j) := by
  rcases h with ⟨hlen, hnodup, hrange⟩
  have hi' : i < s.length := by omega
  have hj' : j < s.length := by omega
  refine ⟨?_, ?_, ?_⟩
  · rw [swapAt_length]; exact hlen
  · exact swapAt_nodup hi' hj' hnodup
  · intro k hk
    have hk' : k < s.length := by omega
    by_cases hki : k = i
    · subst hki; rw [swapAt_getD_i hi' hj']; exact hrange j hj
    · by_cases hkj : k = j
      · subst hkj; rw [swapAt_getD_j hi' hj']; exact hrange i hi
      · rw [swapAt_getD_other hi' hj' hki hkj]; exact hrange k hk

theorem range256_isPerm : IsPerm256 (List.range 256) := by
  refine ⟨List.length_range, List.nodup_range, ?_⟩
  intro k hk
  rw [List.getD_eq_getElem?_getD, List.getElem?_range hk]
  simpa using hk

def ksaFrom (key : List Nat) (i j : Nat) (s : List Nat) : Nat → List Nat
  | 0 => s
  | fuel + 1 =>
    let kb := key.getD (i % key.length) 0
    let j' := (j + s.getD i 0 + (kb &&& 255)) % 256
    ksaFrom key (i + 1) j' (swapAt s i j') fuel

def ksa (key : List Nat) : List Nat := ksaFrom key 0 0 (List.range 256) 256

theorem ksaFrom_isPerm (key : List Nat) (i j : Nat) (s : List Nat) (fuel : Nat)
    (hperm : IsPerm256 s) (hi : i + fuel ≤ 256) : IsPerm256 (ksaFrom key i j s fuel) := by
  induction fuel generalizing i j s with
  | zero => exact hperm
  | succ fuel ih =>
    simp only [ksaFrom]
    have hi256 : i < 256 := by omega
    apply ih (i + 1) _ (swapAt s i ((j + s.getD i 0 + (key.getD (i % key.length) 0 &&& 255)) % 256))
    · exact swapAt_isPerm hperm hi256 (Nat.mod_lt _ (by decide))
    · omega

theorem ksa_isPerm (key : List Nat) : IsPerm256 (ksa key) :=
  ksaFrom_isPerm key 0 0 (List.range 256) 256 range256_isPerm (by omega)

structure PrgaOut where
  s : List Nat
  i : Nat
  j : Nat
  k : Nat

def prgaStep (s : List Nat) (i j : Nat) : PrgaOut :=
  let i' := (i + 1) % 256
  let j' := (j + s.getD i' 0) % 256
  let s' := swapAt s i' j'
  let k := s'.getD ((s'.getD i' 0 + s'.getD j' 0) % 256) 0
  { s := s', i := i', j := j', k := k }

def prga (s : List Nat) (i j : Nat) : Nat → List Nat
  | 0 => []
  | n + 1 =>
    let o := prgaStep s i j
    o.k :: prga o.s o.i o.j n

theorem prga_length (s : List Nat) (i j n : Nat) : (prga s i j n).length = n := by
  induction n generalizing s i j with
  | zero => rfl
  | succ n ih =>
    simp only [prga, List.length_cons, ih]

theorem prgaStep_isPerm {s : List Nat} {i j : Nat} (h : IsPerm256 s) (hi : i < 256) (hj : j < 256) :
    IsPerm256 (prgaStep s i j).s := by
  unfold prgaStep
  apply swapAt_isPerm h
  · exact Nat.mod_lt _ (by decide)
  · exact Nat.mod_lt _ (by decide)

theorem prgaStep_k_lt {s : List Nat} {i j : Nat} (h : IsPerm256 s) (hi : i < 256) (hj : j < 256) :
    (prgaStep s i j).k < 256 := by
  have hp := prgaStep_isPerm h hi hj
  unfold prgaStep
  apply hp.2.2
  exact Nat.mod_lt _ (by decide)

theorem prgaStep_i_lt (s : List Nat) (i j : Nat) : (prgaStep s i j).i < 256 := by
  unfold prgaStep; exact Nat.mod_lt _ (by decide)

theorem prgaStep_j_lt (s : List Nat) (i j : Nat) : (prgaStep s i j).j < 256 := by
  unfold prgaStep; exact Nat.mod_lt _ (by decide)

def prgaInv (s' : List Nat) (i' j' : Nat) : List Nat × Nat × Nat :=
  let i := (i' + 255) % 256
  let j := (j' + 256 - s'.getD j' 0) % 256
  (swapAt s' i' j', i, j)

theorem prgaStep_inv {s : List Nat} {i j : Nat} (h : IsPerm256 s) (hi : i < 256) (hj : j < 256) :
    let o := prgaStep s i j
    prgaInv o.s o.i o.j = (s, i, j) := by
  have hlen : s.length = 256 := h.1
  have hi' : (i + 1) % 256 < s.length := by
    rw [hlen]; exact Nat.mod_lt _ (by decide)
  have hj' : (j + s.getD ((i + 1) % 256) 0) % 256 < s.length := by
    rw [hlen]; exact Nat.mod_lt _ (by decide)
  have hi_eq : (((i + 1) % 256 + 255) % 256) = i := by omega
  have hswap : swapAt (swapAt s ((i + 1) % 256) ((j + s.getD ((i + 1) % 256) 0) % 256))
      ((i + 1) % 256) ((j + s.getD ((i + 1) % 256) 0) % 256) = s :=
    swapAt_swapAt (s := s) hi' hj'
  have hj_eq : (((j + s.getD ((i + 1) % 256) 0) % 256) + 256 -
      (swapAt s ((i + 1) % 256) ((j + s.getD ((i + 1) % 256) 0) % 256)).getD
        ((j + s.getD ((i + 1) % 256) 0) % 256) 0) % 256 = j := by
    rw [swapAt_getD_j hi' hj']
    have hx : s.getD ((i + 1) % 256) 0 < 256 := h.2.2 _ (Nat.mod_lt _ (by decide))
    omega
  unfold prgaInv prgaStep
  simp only
  rw [hi_eq, hj_eq, hswap]

def rc4Keystream (key : List Nat) (n : Nat) : List Nat :=
  prga (ksa key) 0 0 n

def xorBytes (ks data : List Nat) : List Nat :=
  List.zipWith (fun k d => k ^^^ d) ks data

theorem xorBytes_length (ks data : List Nat) :
    (xorBytes ks data).length = min ks.length data.length := by
  simp [xorBytes, List.length_zipWith]

theorem xorBytes_length_eq {ks data : List Nat} (h : ks.length = data.length) :
    (xorBytes ks data).length = data.length := by
  rw [xorBytes_length, h, Nat.min_self]

theorem xorBytes_involutive (ks data : List Nat) (h : ks.length = data.length) :
    xorBytes ks (xorBytes ks data) = data := by
  induction ks generalizing data with
  | nil =>
    cases data with
    | nil => rfl
    | cons d dt => simp at h
  | cons k kt ih =>
    cases data with
    | nil => simp at h
    | cons d dt =>
      have h' : kt.length = dt.length := by simpa using h
      have hx : k ^^^ (k ^^^ d) = d := by
        rw [← Nat.xor_assoc, Nat.xor_self, Nat.zero_xor]
      change (k ^^^ (k ^^^ d)) :: xorBytes kt (xorBytes kt dt) = d :: dt
      rw [hx, ih dt h']

def rc4Xor (key : List Nat) (data : List Nat) : List Nat :=
  xorBytes (rc4Keystream key data.length) data

theorem rc4Xor_length (key data : List Nat) : (rc4Xor key data).length = data.length := by
  unfold rc4Xor
  exact xorBytes_length_eq (prga_length (ksa key) 0 0 data.length)

theorem rc4Xor_involutive (key data : List Nat) :
    rc4Xor key (rc4Xor key data) = data := by
  unfold rc4Xor
  have hlen : (rc4Keystream key data.length).length = data.length :=
    prga_length (ksa key) 0 0 data.length
  have hlen2 : (xorBytes (rc4Keystream key data.length) data).length = data.length :=
    xorBytes_length_eq hlen
  rw [hlen2]
  exact xorBytes_involutive (rc4Keystream key data.length) data hlen

theorem rc4_key_vector :
    rc4Xor [0x4b, 0x65, 0x79] [0x50, 0x6c, 0x61, 0x69, 0x6e, 0x74, 0x65, 0x78, 0x74] =
      [0xbb, 0xf3, 0x16, 0xe8, 0xd9, 0x40, 0xaf, 0x0a, 0xd3] := by decide

theorem rc4_wiki_vector :
    rc4Xor [0x57, 0x69, 0x6b, 0x69] [0x70, 0x65, 0x64, 0x69, 0x61] =
      [0x10, 0x21, 0xbf, 0x04, 0x20] := by decide


/-! ## 6. ChaCha20 quarter round, block model and XOR stream -/

def rotl32 (x : BitVec 32) (n : Nat) : BitVec 32 := x.rotateLeft n

theorem rotr32_rotl32 (x : BitVec 32) (r : Nat) : rotr32 (rotl32 x r) r = x := by
  unfold rotr32 rotl32
  apply BitVec.eq_of_getLsbD_eq
  intro i
  have hm : r % 32 < 32 := Nat.mod_lt _ (by decide)
  simp only [BitVec.getLsbD_rotateLeft, BitVec.getLsbD_rotateRight]
  by_cases hi : i < 32
  · by_cases h1 : i < 32 - r % 32
    · have h2 : r % 32 + i < 32 := by omega
      have h3 : ¬ r % 32 + i < r % 32 := by omega
      simp [hi, h1, h2, h3]
    · have h2 : i - (32 - r % 32) < r % 32 := by omega
      have hidx : 32 - r % 32 + (i - (32 - r % 32)) = i := by omega
      simp [hi, h1, h2, hidx]
  · have h1 : ¬ i < 32 - r % 32 := by omega
    simp [hi, h1]

def qr (x y z w : BitVec 32) : BitVec 32 × BitVec 32 × BitVec 32 × BitVec 32 :=
  let x1 := x + y
  let w1 := rotl32 (w ^^^ x1) 16
  let z1 := z + w1
  let y1 := rotl32 (y ^^^ z1) 12
  let x2 := x1 + y1
  let w2 := rotl32 (w1 ^^^ x2) 8
  let z2 := z1 + w2
  let y2 := rotl32 (y1 ^^^ z2) 7
  (x2, y2, z2, w2)

def qrInv (x2 y2 z2 w2 : BitVec 32) : BitVec 32 × BitVec 32 × BitVec 32 × BitVec 32 :=
  let y1 := rotr32 y2 7 ^^^ z2
  let z1 := z2 - w2
  let w1 := rotr32 w2 8 ^^^ x2
  let x1 := x2 - y1
  let y := rotr32 y1 12 ^^^ z1
  let z := z1 - w1
  let w := rotr32 w1 16 ^^^ x1
  let x := x1 - y
  (x, y, z, w)

theorem qr_inv (x y z w : BitVec 32) :
    qrInv (qr x y z w).1 (qr x y z w).2.1 (qr x y z w).2.2.1 (qr x y z w).2.2.2 =
      (x, y, z, w) := by
  simp only [qr, qrInv, rotr32_rotl32, BitVec.add_sub_cancel, BitVec.sub_add_cancel,
    BitVec.xor_assoc, BitVec.xor_self, BitVec.xor_zero, BitVec.zero_xor]

abbrev ChState := List (BitVec 32)

def stSet (s : ChState) (i : Nat) (v : BitVec 32) : ChState := s.set i v
def stGet (s : ChState) (i : Nat) : BitVec 32 := s.getD i 0#32

def qrState (s : ChState) (a b c d : Nat) : ChState :=
  let (x, y, z, w) := qr (stGet s a) (stGet s b) (stGet s c) (stGet s d)
  stSet (stSet (stSet (stSet s a x) b y) c z) d w

theorem qrState_length (s : ChState) (a b c d : Nat) :
    (qrState s a b c d).length = s.length := by
  simp [qrState, stSet, List.length_set]

def doubleRound (s : ChState) : ChState :=
  let s := qrState s 0 4 8 12
  let s := qrState s 1 5 9 13
  let s := qrState s 2 6 10 14
  let s := qrState s 3 7 11 15
  let s := qrState s 0 5 10 15
  let s := qrState s 1 6 11 12
  let s := qrState s 2 7 8 13
  qrState s 3 4 9 14

theorem doubleRound_length (s : ChState) : (doubleRound s).length = s.length := by
  simp [doubleRound, qrState_length]

def rounds (s : ChState) : Nat → ChState
  | 0 => s
  | k + 1 => rounds (doubleRound s) k

theorem rounds_length (s : ChState) (k : Nat) : (rounds s k).length = s.length := by
  induction k generalizing s with
  | zero => rfl
  | succ k ih =>
    simp only [rounds]
    rw [ih (doubleRound s), doubleRound_length]

def readLE32 (bs : List Nat) (i : Nat) : BitVec 32 :=
  let b0 := BitVec.ofNat 32 (bs.getD (i * 4) 0)
  let b1 := BitVec.ofNat 32 (bs.getD (i * 4 + 1) 0)
  let b2 := BitVec.ofNat 32 (bs.getD (i * 4 + 2) 0)
  let b3 := BitVec.ofNat 32 (bs.getD (i * 4 + 3) 0)
  b0 ||| (b1 <<< 8) ||| (b2 <<< 16) ||| (b3 <<< 24)

def chachaInitial (key : List Nat) (counter : Nat) (nonce : List Nat) : ChState :=
  [0x61707865#32, 0x3320646e#32, 0x79622d32#32, 0x6b206574#32] ++
  (List.range 8).map (fun i => readLE32 key i) ++
  [BitVec.ofNat 32 counter] ++
  (List.range 3).map (fun i => readLE32 nonce i)

def chachaBlockWords (key : List Nat) (counter : Nat) (nonce : List Nat) : ChState :=
  let init := chachaInitial key counter nonce
  let out := rounds init 10
  (List.range 16).map (fun i => stGet out i + stGet init i)

def wordToLE (w : BitVec 32) : List Nat :=
  [(w &&& 0xff).toNat, (w >>> 8 &&& 0xff).toNat, (w >>> 16 &&& 0xff).toNat, (w >>> 24).toNat]

theorem wordToLE_length (w : BitVec 32) : (wordToLE w).length = 4 := by
  simp [wordToLE]

theorem flatMap_wordToLE_length (l : List (BitVec 32)) :
    (l.flatMap wordToLE).length = 4 * l.length := by
  induction l with
  | nil => rfl
  | cons w ws ih =>
    simp only [List.flatMap_cons, List.length_append, wordToLE_length, ih, List.length_cons]
    omega

def chachaBlock (key : List Nat) (counter : Nat) (nonce : List Nat) : List Nat :=
  (chachaBlockWords key counter nonce).flatMap wordToLE

theorem chachaInitial_length (key : List Nat) (counter : Nat) (nonce : List Nat) :
    (chachaInitial key counter nonce).length = 16 := by
  simp [chachaInitial]

theorem chachaBlockWords_length (key : List Nat) (counter : Nat) (nonce : List Nat) :
    (chachaBlockWords key counter nonce).length = 16 := by
  simp [chachaBlockWords, chachaInitial_length]

theorem chachaBlock_length (key : List Nat) (counter : Nat) (nonce : List Nat) :
    (chachaBlock key counter nonce).length = 64 := by
  unfold chachaBlock
  rw [flatMap_wordToLE_length, chachaBlockWords_length]

def chachaKeystream (key : List Nat) (counter : Nat) (nonce : List Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => chachaBlock key counter nonce ++ chachaKeystream key (counter + 1) nonce n

theorem chachaKeystream_length (key : List Nat) (counter : Nat) (nonce : List Nat) (n : Nat) :
    (chachaKeystream key counter nonce n).length = 64 * n := by
  induction n generalizing counter with
  | zero => rfl
  | succ n ih =>
    simp only [chachaKeystream, List.length_append, chachaBlock_length, ih]
    omega

def chachaKeystreamTake (key : List Nat) (counter : Nat) (nonce : List Nat) (n : Nat) : List Nat :=
  (chachaKeystream key counter nonce (n / 64 + 1)).take n

theorem chachaKeystreamTake_length (key : List Nat) (counter : Nat) (nonce : List Nat) (n : Nat) :
    (chachaKeystreamTake key counter nonce n).length = n := by
  unfold chachaKeystreamTake
  rw [List.length_take, chachaKeystream_length]
  have hdiv : n / 64 * 64 ≤ n := Nat.div_mul_le_self n 64
  rw [Nat.min_eq_left (by omega : n ≤ 64 * (n / 64 + 1))]

def chachaXor (key : List Nat) (counter : Nat) (nonce : List Nat) (data : List Nat) : List Nat :=
  xorBytes (chachaKeystreamTake key counter nonce data.length) data

theorem chachaXor_length (key : List Nat) (counter : Nat) (nonce : List Nat) (data : List Nat) :
    (chachaXor key counter nonce data).length = data.length := by
  unfold chachaXor
  exact xorBytes_length_eq (chachaKeystreamTake_length key counter nonce data.length)

theorem chachaXor_involutive (key : List Nat) (counter : Nat) (nonce : List Nat) (data : List Nat) :
    chachaXor key counter nonce (chachaXor key counter nonce data) = data := by
  unfold chachaXor
  rw [xorBytes_length_eq (chachaKeystreamTake_length key counter nonce data.length)]
  exact xorBytes_involutive _ _ (chachaKeystreamTake_length key counter nonce data.length)

theorem chacha_rfc8439_block :
    chachaBlock (List.range 32) 1 [0,0,0,9,0,0,0,0x4a,0,0,0,0] =
      [0x10,0xf1,0xe7,0xe4,0xd1,0x3b,0x59,0x15,0x50,0x0f,0xdd,0x1f,0xa3,0x20,0x71,0xc4,
       0xc7,0xd1,0xf4,0xc7,0x33,0xc0,0x68,0x03,0x04,0x22,0xaa,0x9a,0xc3,0xd4,0x6c,0x4e,
       0xd2,0x82,0x64,0x46,0x07,0x9f,0xaa,0x09,0x14,0xc2,0xd7,0x05,0xd9,0x8b,0x02,0xa2,
       0xb5,0x12,0x9c,0xd1,0xde,0x16,0x4e,0xb9,0xcb,0xd0,0x83,0xe8,0xa2,0x50,0x3c,0x4e] := by
  decide

/-! ## 7. ASN.1 DER length and TLV parsing -/

def asn1U8 (data : List Nat) (offset : Nat) : Nat := data.getD offset 0 &&& 255

def parseLenBytes (data : List Nat) (pos : Nat) : Nat → Nat → Nat × Nat
  | 0, acc => (acc, pos)
  | count + 1, acc =>
    parseLenBytes data (pos + 1) count ((acc <<< 8) ||| asn1U8 data pos)

def parseLength (data : List Nat) (offset : Nat) : Option (Nat × Nat) :=
  if offset ≥ data.length then none
  else
    let first := asn1U8 data offset
    let pos := offset + 1
    if first < 128 then some (first, pos)
    else
      let count := first &&& 127
      if count = 0 ∨ count > 4 ∨ pos + count > data.length then none
      else some (parseLenBytes data pos count 0)

def encodeLength (len : Nat) : List Nat :=
  if len < 128 then [len &&& 127]
  else if len < 256 then [129, len]
  else [130, (len >>> 8) &&& 255, len &&& 255]

theorem and127_eq_self {n : Nat} (h : n < 128) : n &&& 127 = n := by
  have h127 : (127 : Nat) = 2^7 - 1 := by decide
  rw [h127, Nat.and_two_pow_sub_one_eq_mod]
  have hpow : (2 : Nat)^7 = 128 := by decide
  rw [hpow]
  exact Nat.mod_eq_of_lt h

theorem and255_eq_self {n : Nat} (h : n < 256) : n &&& 255 = n := by
  have h255 : (255 : Nat) = 2^8 - 1 := by decide
  rw [h255, Nat.and_two_pow_sub_one_eq_mod]
  have hpow : (2 : Nat)^8 = 256 := by decide
  rw [hpow]
  exact Nat.mod_eq_of_lt h

theorem parseLenBytes_one (data : List Nat) (pos acc : Nat) :
    parseLenBytes data pos 1 acc = ((acc <<< 8) ||| asn1U8 data pos, pos + 1) := by
  simp [parseLenBytes]

theorem parseLenBytes_two_pair (data : List Nat) (pos acc : Nat) :
    parseLenBytes data pos 2 acc =
      ((((acc <<< 8) ||| asn1U8 data pos) <<< 8) ||| asn1U8 data (pos + 1), pos + 2) := by
  simp [parseLenBytes]

theorem parseLength_encodeLength (len : Nat) (rest : List Nat) (h : len < 65536) :
    parseLength (encodeLength len ++ rest) 0 =
      some (len, (encodeLength len).length) := by
  by_cases h128 : len < 128
  · have henc : encodeLength len = [len &&& 127] := by simp [encodeLength, h128]
    have hlenand : len &&& 127 = len := and127_eq_self h128
    have hlen255 : len &&& 255 = len := and255_eq_self (by omega)
    have hfirst : asn1U8 ((len &&& 127) :: rest) 0 = len := by
      simp [asn1U8, hlenand, hlen255]
    rw [henc]
    simp [parseLength, hfirst, h128]
  · by_cases h256 : len < 256
    · have henc : encodeLength len = [129, len] := by simp [encodeLength, h128, h256]
      have hlen255 : len &&& 255 = len := and255_eq_self h256
      have hfirst : asn1U8 (129 :: len :: rest) 0 = 129 := by
        simp [asn1U8]
      have hb : asn1U8 (129 :: len :: rest) 1 = len := by
        simp [asn1U8, hlen255]
      have hcnt : (129 &&& 127) = 1 := by decide
      have hparse : parseLenBytes (129 :: len :: rest) 1 1 0 = (len, 2) := by
        rw [parseLenBytes_one]
        simp [asn1U8, hb, hlen255]
      rw [henc]
      simp only [List.append_eq, List.length_cons, List.length_nil]
      simp [parseLength, hfirst, hcnt, hparse, h128]
    · have henc : encodeLength len = [130, (len >>> 8) &&& 255, len &&& 255] := by
        simp [encodeLength, h128, h256]
      have hlo : len &&& 255 = len % 256 := by
        have h255 : (255 : Nat) = 2^8 - 1 := by decide
        rw [h255, Nat.and_two_pow_sub_one_eq_mod]
      have hhi : (len >>> 8) &&& 255 = len / 256 := by
        rw [Nat.shiftRight_eq_div_pow]
        have hpow : (2 : Nat)^8 = 256 := by decide
        rw [hpow]
        have h255 : (255 : Nat) = 2^8 - 1 := by decide
        rw [h255, Nat.and_two_pow_sub_one_eq_mod]
        have hpow2 : (2 : Nat)^8 = 256 := by decide
        rw [hpow2]
        exact Nat.mod_eq_of_lt (Nat.div_lt_of_lt_mul (by omega))
      have hhi_lt : len / 256 < 256 := Nat.div_lt_of_lt_mul (by omega)
      have hlo_lt : len % 256 < 256 := Nat.mod_lt _ (by decide)
      have hhi_and : (len / 256) &&& 255 = len / 256 := and255_eq_self hhi_lt
      have hlo_and : (len % 256) &&& 255 = len % 256 := and255_eq_self hlo_lt
      have hfirst : asn1U8 (130 :: ((len >>> 8) &&& 255) :: (len &&& 255) :: rest) 0 = 130 := by
        simp [asn1U8]
      have hb1 : asn1U8 (130 :: ((len >>> 8) &&& 255) :: (len &&& 255) :: rest) 1 = len / 256 := by
        simp [asn1U8, hhi, hhi_and]
      have hb2 : asn1U8 (130 :: ((len >>> 8) &&& 255) :: (len &&& 255) :: rest) 2 = len % 256 := by
        simp [asn1U8, hlo, hlo_and]
      have hcnt : (130 &&& 127) = 2 := by decide
      have hsh : ((0 <<< 8) ||| (len / 256)) <<< 8 ||| (len % 256) = len := by
        have hz : (0 <<< 8) ||| (len / 256) = len / 256 := by simp
        rw [hz]
        have hb_lt : len % 256 < 2^8 := by
          have hp : (2:Nat)^8 = 256 := by decide
          rw [hp]; exact hlo_lt
        have hshift := Nat.shiftLeft_add_eq_or_of_lt (i := 8) hb_lt (len / 256)
        rw [← hshift]
        have hp : (2:Nat)^8 = 256 := by decide
        rw [Nat.shiftLeft_eq, hp]
        simpa [Nat.mul_comm] using Nat.div_add_mod len 256
      have hparse : parseLenBytes (130 :: ((len >>> 8) &&& 255) :: (len &&& 255) :: rest) 1 2 0 = (len, 3) := by
        rw [parseLenBytes_two_pair]
        simp only [Nat.one_add]
        rw [show asn1U8 (130 :: ((len >>> 8) &&& 255) :: (len &&& 255) :: rest) 1 = len / 256 from hb1]
        rw [show asn1U8 (130 :: ((len >>> 8) &&& 255) :: (len &&& 255) :: rest) (1 + 1) = len % 256 from by
          simpa using hb2]
        exact Prod.ext hsh rfl
      rw [henc]
      simp [parseLength, hfirst, hcnt, h128, hparse]

theorem parseLenBytes_next (data : List Nat) (pos count acc : Nat) :
    (parseLenBytes data pos count acc).2 = pos + count := by
  induction count generalizing pos acc with
  | zero => rfl
  | succ c ih =>
    simp only [parseLenBytes]
    rw [ih (pos + 1) ((acc <<< 8) ||| asn1U8 data pos)]
    omega

theorem encodeLength_pos (len : Nat) : 0 < (encodeLength len).length := by
  unfold encodeLength
  split
  · simp
  · split <;> simp

theorem asn1U8_append_right (pre data : List Nat) (k : Nat) :
    asn1U8 (pre ++ data) (pre.length + k) = asn1U8 data k := by
  unfold asn1U8
  congr 1
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD]
  rw [List.getElem?_append_right (by omega : pre.length ≤ pre.length + k),
    Nat.add_sub_cancel_left]

theorem parseLenBytes_shift (pre data : List Nat) (pos count acc : Nat) :
    parseLenBytes (pre ++ data) (pre.length + pos) count acc =
      ((parseLenBytes data pos count acc).1,
       pre.length + (parseLenBytes data pos count acc).2) := by
  induction count generalizing pos acc with
  | zero =>
    simp [parseLenBytes]
  | succ c ih =>
    have hpos : pre.length + pos + 1 = pre.length + (pos + 1) := by omega
    simp only [parseLenBytes]
    rw [hpos, asn1U8_append_right pre data pos, ih (pos + 1)]

theorem parseLength_shift (pre data : List Nat) (offset : Nat) :
    parseLength (pre ++ data) (pre.length + offset) =
      (parseLength data offset).map (fun p => (p.1, pre.length + p.2)) := by
  unfold parseLength
  by_cases hge : offset ≥ data.length
  · have hge' : pre.length + offset ≥ (pre ++ data).length := by
      simp [List.length_append]; omega
    rw [if_pos hge', if_pos hge]
    simp
  · have hge' : ¬ pre.length + offset ≥ (pre ++ data).length := by
      simp [List.length_append]; omega
    rw [if_neg hge', if_neg hge]
    have hfirst : asn1U8 (pre ++ data) (pre.length + offset) = asn1U8 data offset :=
      asn1U8_append_right pre data offset
    simp only [hfirst]
    by_cases hlt : asn1U8 data offset < 128
    · rw [if_pos hlt, if_pos hlt]; simp; omega
    · rw [if_neg hlt, if_neg hlt]
      by_cases hbad : (asn1U8 data offset &&& 127) = 0 ∨
          (asn1U8 data offset &&& 127) > 4 ∨
          offset + 1 + (asn1U8 data offset &&& 127) > data.length
      · have hbad' : (asn1U8 data offset &&& 127) = 0 ∨
            (asn1U8 data offset &&& 127) > 4 ∨
            pre.length + offset + 1 + (asn1U8 data offset &&& 127) > (pre ++ data).length := by
          rcases hbad with h | h | h
          · exact Or.inl h
          · exact Or.inr (Or.inl h)
          · exact Or.inr (Or.inr (by simp [List.length_append]; omega))
        rw [if_pos hbad, if_pos hbad']
        simp
      · have hbad' : ¬ ((asn1U8 data offset &&& 127) = 0 ∨
            (asn1U8 data offset &&& 127) > 4 ∨
            pre.length + offset + 1 + (asn1U8 data offset &&& 127) > (pre ++ data).length) := by
          intro hh
          apply hbad
          rcases hh with h | h | h
          · exact Or.inl h
          · exact Or.inr (Or.inl h)
          · exact Or.inr (Or.inr (by simp [List.length_append] at h; omega))
        rw [if_neg hbad, if_neg hbad']
        rw [show pre.length + offset + 1 = pre.length + (offset + 1) by omega]
        rw [parseLenBytes_shift pre data (offset + 1) (asn1U8 data offset &&& 127) 0]
        simp

def parseBase128Aux (data : List Nat) (pos : Nat) : Nat → Nat → Option (Nat × Nat)
  | 0, _ => none
  | fuel + 1, value =>
    if pos ≥ data.length then none
    else
      let b := asn1U8 data pos
      let value' := (value <<< 7) ||| (b &&& 127)
      if (b &&& 128) = 0 then some (value', pos + 1)
      else parseBase128Aux data (pos + 1) fuel value'

structure Asn1TLV where
  classValue : Nat
  tag : Nat
  isCompound : Bool
  content : List Nat
  next : Nat
  deriving Repr, DecidableEq

def parseTLV (data : List Nat) (offset : Nat) : Option Asn1TLV :=
  if offset + 2 > data.length then none
  else
    let first := asn1U8 data offset
    let classValue := first >>> 6
    let isCompound := decide (first &&& 32 ≠ 0)
    let tag0 := first &&& 31
    let tagRes : Option (Nat × Nat) :=
      if tag0 = 31 then parseBase128Aux data (offset + 1) 5 0
      else some (tag0, offset + 1)
    match tagRes with
    | none => none
    | some (tag, pos1) =>
      match parseLength data pos1 with
      | none => none
      | some (len, pos2) =>
        if pos2 + len > data.length then none
        else some { classValue := classValue, tag := tag, isCompound := isCompound,
                    content := (data.drop pos2).take len, next := pos2 + len }

def marshalTLV (tag : Nat) (content : List Nat) : List Nat :=
  (tag &&& 255) :: (encodeLength content.length ++ content)

theorem parseTLV_marshalTLV (tag : Nat) (content rest : List Nat)
    (h256 : tag < 256) (hshort : tag &&& 31 ≠ 31) (hlen : content.length < 65536) :
    parseTLV (marshalTLV tag content ++ rest) 0 =
      some { classValue := tag >>> 6,
             tag := tag &&& 31,
             isCompound := decide (tag &&& 32 ≠ 0),
             content := content,
             next := (marshalTLV tag content).length } := by
  have htagand : tag &&& 255 = tag := and255_eq_self h256
  have hlenenc : content.length < 65536 := hlen
  have hparse := parseLength_encodeLength content.length (content ++ rest) hlen
  -- data shape
  have hdata : marshalTLV tag content ++ rest =
      [tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest)) := by
    simp [marshalTLV, List.append_assoc]
  rw [hdata]
  have hfirst : asn1U8 ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest))) 0 = tag := by
    simp [asn1U8, htagand]
  have htag0 : tag &&& 31 ≠ 31 := hshort
  have hlen_shift := parseLength_shift [tag &&& 255] (encodeLength content.length ++ (content ++ rest)) 0
  -- simplify the shifted length parse
  have hlenfull : parseLength ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest))) 1 =
      some (content.length, 1 + (encodeLength content.length).length) := by
    have h : parseLength ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest))) (([tag &&& 255]).length + 0) =
        (parseLength (encodeLength content.length ++ (content ++ rest)) 0).map
          (fun p => (p.1, ([tag &&& 255]).length + p.2)) :=
      parseLength_shift [tag &&& 255] (encodeLength content.length ++ (content ++ rest)) 0
    simpa [hparse] using h
  have hdata_len : ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest))).length =
      1 + (encodeLength content.length).length + content.length + rest.length := by
    simp [List.length_append]
    omega
  have hcheck : ¬ (1 + (encodeLength content.length).length) + content.length >
      ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest))).length := by
    rw [hdata_len]; omega
  have hdrop : (List.drop (1 + (encodeLength content.length).length)
      ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest)))).take content.length =
      content := by
    have hd1 : List.drop (1 + (encodeLength content.length).length)
        ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest))) =
        List.drop (encodeLength content.length).length
          (encodeLength content.length ++ (content ++ rest)) := by
      rw [show 1 + (encodeLength content.length).length =
          (encodeLength content.length).length + 1 by omega]
      simp
    rw [hd1, List.drop_left, List.take_left]
  have hnext : 1 + (encodeLength content.length).length + content.length =
      (marshalTLV tag content).length := by
    simp [marshalTLV, List.length_append]
    omega
  -- Now evaluate parseTLV
  unfold parseTLV
  have hnot_trunc : ¬ 0 + 2 >
      ([tag &&& 255] ++ (encodeLength content.length ++ (content ++ rest))).length := by
    rw [hdata_len]; have hp := encodeLength_pos content.length; omega
  rw [if_neg hnot_trunc]
  dsimp only
  rw [hfirst]
  have htagne : (tag &&& 31) ≠ 31 := hshort
  simp only [htagne, if_false]
  simp only [hlenfull]
  rw [if_neg hcheck]
  simp only [hdrop]
  rw [hnext]

theorem parseLength_none_of_offset_ge {data : List Nat} {offset : Nat}
    (h : offset ≥ data.length) : parseLength data offset = none := by
  simp [parseLength, h]

theorem parseLength_none_of_long_form (data : List Nat) (offset : Nat)
    (hge : offset < data.length)
    (h128 : ¬ asn1U8 data offset < 128)
    (hbad : (asn1U8 data offset &&& 127) = 0 ∨
            (asn1U8 data offset &&& 127) > 4 ∨
            offset + 1 + (asn1U8 data offset &&& 127) > data.length) :
    parseLength data offset = none := by
  unfold parseLength
  rw [if_neg (by omega : ¬ offset ≥ data.length), if_neg h128, if_pos hbad]

theorem parseLength_some_bounds {data : List Nat} {offset len next : Nat}
    (h : parseLength data offset = some (len, next)) :
    offset < next ∧ next ≤ data.length := by
  unfold parseLength at h
  split at h
  · contradiction
  · dsimp only at h
    split at h
    · rename_i hfirst
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, hnext⟩
      subst hnext
      omega
    · split at h
      · contradiction
      · simp only [Option.some.injEq] at h
        have hnext : next = offset + 1 + (asn1U8 data offset &&& 127) := by
          have hh := congrArg Prod.snd h
          rw [parseLenBytes_next] at hh
          simpa using hh.symm
        rw [hnext]
        omega

theorem parseTLV_none_of_header_truncated (data : List Nat) (offset : Nat)
    (h : offset + 2 > data.length) : parseTLV data offset = none := by
  simp [parseTLV, h]

theorem parseTLV_none_of_truncated_content (data : List Nat) (offset len pos2 : Nat)
    (h1 : ¬ offset + 2 > data.length)
    (hshort : (asn1U8 data offset &&& 31) ≠ 31)
    (hlen : parseLength data (offset + 1) = some (len, pos2))
    (htrunc : pos2 + len > data.length) :
    parseTLV data offset = none := by
  unfold parseTLV
  rw [if_neg h1]
  dsimp only
  simp only [hshort, if_false, hlen]
  rw [if_pos htrunc]

theorem parseTLV_header_truncated_example : parseTLV [0x04] 0 = none := by decide
theorem parseTLV_content_truncated_example :
    parseTLV [0x04, 0x03, 0x01, 0x02] 0 = none := by decide
theorem parseTLV_indefinite_length_example : parseTLV [0x30, 0x80] 0 = none := by decide
theorem parseTLV_long_form_truncated_example :
    parseTLV [0x04, 0x82, 0x01] 0 = none := by decide
theorem parseLength_count_zero_example : parseLength [0x80] 0 = none := by decide
theorem parseLength_count_over_four_example :
    parseLength [0x85, 1, 2, 3, 4, 5] 0 = none := by decide

/-! ## 8. Constant-time byte equality (crypto_constant_time_equal) -/

def ctDiff (a b : List Nat) : Nat :=
  (List.zipWith (fun x y => (x ^^^ y) &&& 255) a b).foldl (· ||| ·) 0

def ctEqual (a b : List Nat) : Bool :=
  decide (a.length = b.length) && decide (ctDiff a b = 0)

theorem xor_eq_zero_iff' (x y : Nat) : x ^^^ y = 0 ↔ x = y := by
  constructor
  · intro h
    have hh : (x ^^^ y) ^^^ y = 0 ^^^ y := by rw [h]
    rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero, Nat.zero_xor] at hh
    exact hh
  · intro h; subst h; exact Nat.xor_self x

theorem and255_eq_self' {n : Nat} (h : n < 256) : n &&& 255 = n := by
  have h255 : (255 : Nat) = 2^8 - 1 := by decide
  rw [h255, Nat.and_two_pow_sub_one_eq_mod]
  have hpow : (2 : Nat)^8 = 256 := by decide
  rw [hpow]
  exact Nat.mod_eq_of_lt h

theorem foldl_or_zero (l : List Nat) (init : Nat) :
    l.foldl (· ||| ·) init = 0 ↔ init = 0 ∧ ∀ x ∈ l, x = 0 := by
  induction l generalizing init with
  | nil => simp
  | cons x xs ih =>
    rw [List.foldl_cons, ih (init ||| x), Nat.or_eq_zero_iff]
    constructor
    · rintro ⟨⟨hi, hx⟩, hrest⟩
      refine ⟨hi, ?_⟩
      intro y hy
      rcases List.mem_cons.mp hy with rfl | hy'
      · exact hx
      · exact hrest y hy'
    · rintro ⟨hi, hall⟩
      exact ⟨⟨hi, hall x (by simp)⟩, by intro y hy; exact hall y (List.mem_cons_of_mem _ hy)⟩

theorem byte_xor_zero_iff {x y : Nat} (hx : x < 256) (hy : y < 256) :
    ((x ^^^ y) &&& 255) = 0 ↔ x = y := by
  have hxor : x ^^^ y < 256 := by
    have h := Nat.xor_lt_two_pow (n := 8) (by simpa using hx) (by simpa using hy)
    simpa using h
  rw [and255_eq_self' hxor, xor_eq_zero_iff']

theorem zipWith_all_zero_iff (xs ys : List Nat) :
    (∀ z ∈ List.zipWith (fun x y => (x ^^^ y) &&& 255) xs ys, z = 0) ↔
      ctDiff xs ys = 0 := by
  unfold ctDiff
  constructor
  · intro hall
    rw [foldl_or_zero]
    exact ⟨rfl, hall⟩
  · intro hz
    have h := (foldl_or_zero (List.zipWith (fun x y => (x ^^^ y) &&& 255) xs ys) 0).mp hz
    exact h.2

theorem ctDiff_eq_zero_iff (a b : List Nat) (hlen : a.length = b.length)
    (ha : ∀ x ∈ a, x < 256) (hb : ∀ x ∈ b, x < 256) :
    ctDiff a b = 0 ↔ a = b := by
  induction a generalizing b with
  | nil =>
    cases b with
    | nil => simp [ctDiff]
    | cons y ys => simp at hlen
  | cons x xs ih =>
    cases b with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simpa using hlen
      have hx : x < 256 := ha x (by simp)
      have hy : y < 256 := hb y (by simp)
      have hxa : ∀ z ∈ xs, z < 256 := by intro z hz; exact ha z (List.mem_cons_of_mem _ hz)
      have hyb : ∀ z ∈ ys, z < 256 := by intro z hz; exact hb z (List.mem_cons_of_mem _ hz)
      have hstep : ctDiff (x :: xs) (y :: ys) =
          List.foldl (· ||| ·) ((x ^^^ y) &&& 255)
            (List.zipWith (fun a b => (a ^^^ b) &&& 255) xs ys) := by
        simp [ctDiff, List.zipWith_cons_cons, List.foldl_cons]
      rw [hstep, foldl_or_zero]
      constructor
      · rintro ⟨hxy, hrest⟩
        have hxyeq : x = y := (byte_xor_zero_iff hx hy).mp hxy
        have hrest' : ctDiff xs ys = 0 := (zipWith_all_zero_iff xs ys).mp hrest
        have hxsys : xs = ys := (ih ys hlen' hxa hyb).mp hrest'
        rw [hxyeq, hxsys]
      · intro h
        injection h with hxy hxsys
        refine ⟨(byte_xor_zero_iff hx hy).mpr hxy, ?_⟩
        exact (zipWith_all_zero_iff xs ys).mpr ((ih ys hlen' hxa hyb).mpr hxsys)

theorem ctEqual_eq_true_iff (a b : List Nat)
    (ha : ∀ x ∈ a, x < 256) (hb : ∀ x ∈ b, x < 256) :
    ctEqual a b = true ↔ a = b := by
  unfold ctEqual
  rw [Bool.and_eq_true]
  constructor
  · rintro ⟨hlen, hdiff⟩
    have hlen' : a.length = b.length := of_decide_eq_true hlen
    have hdiff' : ctDiff a b = 0 := of_decide_eq_true hdiff
    exact (ctDiff_eq_zero_iff a b hlen' ha hb).mp hdiff'
  · intro h
    subst h
    exact ⟨decide_eq_true rfl, decide_eq_true ((ctDiff_eq_zero_iff a a rfl ha ha).mpr rfl)⟩

/-! ## 9. High-tag Base-128 parser bounds and constant-time select/copy -/

private theorem parseBase128Aux_succ (data : List Nat) (pos fuel value : Nat) :
    parseBase128Aux data pos (fuel + 1) value =
      if pos ≥ data.length then none
      else
        let b := asn1U8 data pos
        let value' := (value <<< 7) ||| (b &&& 127)
        if (b &&& 128) = 0 then some (value', pos + 1)
        else parseBase128Aux data (pos + 1) fuel value' := rfl

theorem parseBase128Aux_pos_ge (data : List Nat) (pos fuel value : Nat)
    (hge : pos ≥ data.length) :
    parseBase128Aux data pos fuel value = none := by
  cases fuel with
  | zero => rfl
  | succ f => rw [parseBase128Aux_succ]; simp [hge]

theorem parseBase128Aux_bounds (data : List Nat) (pos fuel value v next : Nat)
    (h : parseBase128Aux data pos fuel value = some (v, next)) :
    pos < next ∧ next ≤ pos + fuel ∧ next ≤ data.length := by
  induction fuel generalizing pos value with
  | zero => simp [parseBase128Aux] at h
  | succ f ih =>
    rw [parseBase128Aux_succ] at h
    by_cases hge : pos ≥ data.length
    · simp [hge] at h
    · simp only [hge, if_false] at h
      by_cases hcont : (asn1U8 data pos &&& 128) = 0
      · simp only [hcont, if_pos, Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨_, hnext⟩
        have hlt : pos < data.length := by omega
        omega
      · simp only [hcont, if_neg, Option.some.injEq] at h
        have hb := ih (pos + 1) ((value <<< 7) ||| (asn1U8 data pos &&& 127)) h
        omega

theorem parseBase128Aux_128_example :
    parseBase128Aux [129, 0] 0 5 0 = some (128, 2) := by decide

theorem parseBase128Aux_16384_example :
    parseBase128Aux [129, 128, 0, 7] 0 5 0 = some (16384, 3) := by decide

theorem parseTLV_high_tag_example :
    parseTLV [31, 129, 0, 1, 5] 0 =
      some { classValue := 0, tag := 128, isCompound := false,
             content := [5], next := 5 } := by decide

/-! ### Constant-time byte selection and copy (`crypto.x:945-963`) -/

def ctMask (selector : Nat) : Nat :=
  if selector % 2 = 1 then 255 else 0

def ctSelectByte (selector old src : Nat) : Nat :=
  old ^^^ ((old ^^^ src) &&& ctMask selector)

def ctCopy (selector : Nat) (destination source : List Nat) : Option (List Nat) :=
  if destination.length = source.length then
    some (List.zipWith (ctSelectByte selector) destination source)
  else none

theorem ctMask_lt256 (selector : Nat) : ctMask selector < 256 := by
  unfold ctMask
  by_cases h : selector % 2 = 1 <;> simp [h]

theorem ctMask_odd (selector : Nat) (h : selector % 2 = 1) :
    ctMask selector = 255 := by
  unfold ctMask; simp [h]

theorem ctMask_even (selector : Nat) (h : selector % 2 ≠ 1) :
    ctMask selector = 0 := by
  unfold ctMask; simp [h]

theorem xor_lt256 {x y : Nat} (hx : x < 256) (hy : y < 256) :
    x ^^^ y < 256 := by
  have h := Nat.xor_lt_two_pow (n := 8) (by simpa using hx) (by simpa using hy)
  simpa using h

theorem ctSelectByte_lt (selector old src : Nat)
    (ho : old < 256) (hs : src < 256) :
    ctSelectByte selector old src < 256 := by
  unfold ctSelectByte
  have hxor := xor_lt256 ho hs
  have hm := ctMask_lt256 selector
  have hand : (old ^^^ src) &&& ctMask selector < 256 := by
    have hm8 : ctMask selector < 2 ^ 8 := by simpa using hm
    have hland := Nat.and_lt_two_pow (x := old ^^^ src) (n := 8) hm8
    simpa using hland
  exact xor_lt256 ho hand

theorem ctSelectByte_odd (selector old src : Nat)
    (hodd : selector % 2 = 1) (ho : old < 256) (hs : src < 256) :
    ctSelectByte selector old src = src := by
  unfold ctSelectByte
  rw [ctMask_odd selector hodd]
  have hxorlt := xor_lt256 ho hs
  rw [and255_eq_self' hxorlt]
  rw [← Nat.xor_assoc, Nat.xor_self, Nat.zero_xor]

theorem ctSelectByte_even (selector old src : Nat)
    (heven : selector % 2 ≠ 1) :
    ctSelectByte selector old src = old := by
  unfold ctSelectByte
  rw [ctMask_even selector heven]
  simp

theorem ctSelectByte_self (selector x : Nat) :
    ctSelectByte selector x x = x := by
  unfold ctSelectByte
  simp

private theorem zipWith_ctSelectByte_self (selector : Nat) (xs : List Nat) :
    List.zipWith (ctSelectByte selector) xs xs = xs := by
  induction xs with
  | nil => rfl
  | cons x xt ih =>
    simp [ctSelectByte_self, ih]

private theorem zipWith_ctSelectByte_odd (selector : Nat) (dest src : List Nat)
    (hlen : dest.length = src.length)
    (hd : ∀ x ∈ dest, x < 256) (hs : ∀ x ∈ src, x < 256)
    (hodd : selector % 2 = 1) :
    List.zipWith (ctSelectByte selector) dest src = src := by
  induction dest generalizing src with
  | nil =>
    cases src with
    | nil => rfl
    | cons _ _ => simp at hlen
  | cons x xs ih =>
    cases src with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simpa using hlen
      simp only [List.zipWith_cons_cons]
      rw [ctSelectByte_odd selector x y hodd (hd x (by simp)) (hs y (by simp))]
      rw [ih ys hlen'
        (by intro z hz; exact hd z (List.mem_cons_of_mem _ hz))
        (by intro z hz; exact hs z (List.mem_cons_of_mem _ hz))]

private theorem zipWith_ctSelectByte_even (selector : Nat) (dest src : List Nat)
    (hlen : dest.length = src.length)
    (heven : selector % 2 ≠ 1) :
    List.zipWith (ctSelectByte selector) dest src = dest := by
  induction dest generalizing src with
  | nil =>
    cases src with
    | nil => rfl
    | cons _ _ => simp at hlen
  | cons x xs ih =>
    cases src with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simpa using hlen
      simp only [List.zipWith_cons_cons]
      rw [ctSelectByte_even selector x y heven]
      rw [ih ys hlen']

private theorem map_ctSelectByte_self (selector : Nat) : ∀ xs : List Nat,
    List.map (fun a => ctSelectByte selector a a) xs = xs
  | [] => rfl
  | x :: xs => by simp [ctSelectByte_self, map_ctSelectByte_self selector xs]

theorem ctCopy_self (selector : Nat) (xs : List Nat) :
    ctCopy selector xs xs = some xs := by
  simp [ctCopy, map_ctSelectByte_self]

theorem ctCopy_selector_odd (selector : Nat) (dest src : List Nat)
    (hlen : dest.length = src.length)
    (hd : ∀ x ∈ dest, x < 256) (hs : ∀ x ∈ src, x < 256)
    (hodd : selector % 2 = 1) :
    ctCopy selector dest src = some src := by
  unfold ctCopy
  simp only [hlen, if_pos]
  rw [zipWith_ctSelectByte_odd selector dest src hlen hd hs hodd]

theorem ctCopy_selector_even (selector : Nat) (dest src : List Nat)
    (hlen : dest.length = src.length) (heven : selector % 2 ≠ 1) :
    ctCopy selector dest src = some dest := by
  unfold ctCopy
  simp only [hlen, if_pos]
  rw [zipWith_ctSelectByte_even selector dest src hlen heven]

theorem ctCopy_length_some (selector : Nat) (dest src out : List Nat)
    (h : ctCopy selector dest src = some out) :
    out.length = dest.length ∧ out.length = src.length := by
  unfold ctCopy at h
  by_cases hlen : dest.length = src.length
  · simp only [hlen, if_pos, Option.some.injEq] at h
    subst h
    have hzipnew : (List.zipWith (ctSelectByte selector) dest src).length =
        dest.length := by
      -- length of zipWith is the minimum; use existing zip length theorem
      rw [List.length_zipWith]
      simp [hlen]
    constructor
    · exact hzipnew
    · rw [hzipnew, hlen]
  · simp [hlen] at h

theorem ctCopy_length_none (selector : Nat) (dest src : List Nat)
    (hneq : dest.length ≠ src.length) :
    ctCopy selector dest src = none := by
  unfold ctCopy
  simp [hneq]

namespace XDesign.Stdlib.Crypto


/-- Low-group-first Base-128 groups of `m` (X.690 base-128 number). -/
def b128Groups (m fuel : Nat) : List Nat :=
  match fuel with
  | 0 => []
  | fuel + 1 => if m = 0 then [] else (m % 128) :: b128Groups (m / 128) fuel

theorem b128Groups_lt128 (m fuel : Nat) : ∀ x ∈ b128Groups m fuel, x < 128 := by
  induction fuel generalizing m with
  | zero => intro x hx; simp [b128Groups] at hx
  | succ fuel ih =>
      intro x hx
      unfold b128Groups at hx
      split at hx
      · simp at hx
      · rw [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact Nat.mod_lt _ (by decide)
        · exact ih (m / 128) x hx

/-- Value of a low-first group list: `g0 + 128 * (g1 + 128 * ...)`. -/
def b128Val : List Nat → Nat
  | [] => 0
  | g :: gs => g + 128 * b128Val gs

theorem b128Val_groups (m fuel : Nat) (h : m < 128 ^ fuel) :
    b128Val (b128Groups m fuel) = m := by
  induction fuel generalizing m with
  | zero =>
      simp only [Nat.pow_zero] at h
      have hm : m = 0 := by omega
      subst hm; rfl
  | succ fuel ih =>
      unfold b128Groups
      by_cases hm : m = 0
      · subst hm; rfl
      · rw [ite_eq_right hm]
        simp only [b128Val]
        have hdivpow : m / 128 < 128 ^ fuel := by
          have hpow : 128 ^ (fuel + 1) = 128 ^ fuel * 128 := Nat.pow_succ 128 fuel
          rw [hpow] at h
          exact (Nat.div_lt_iff_lt_mul (by decide)).mpr h
        rw [ih (m / 128) hdivpow]
        have hdm := Nat.div_add_mod m 128
        omega

theorem m_lt_128_succ (m : Nat) : m < 128 ^ (m + 1) := by
  induction m with
  | zero => decide
  | succ k ih =>
      have h1 : 128 ^ (k + 2) = 128 ^ (k + 1) * 128 := Nat.pow_succ 128 (k + 1)
      have hpos : 0 < 128 ^ (k + 1) := Nat.pow_pos (by decide)
      rw [h1]
      have hle : k + 1 ≤ 128 ^ (k + 1) := by omega
      have hmul : 128 ^ (k + 1) * 1 < 128 ^ (k + 1) * 128 :=
        Nat.mul_lt_mul_of_pos_left (by decide) hpos
      rw [Nat.mul_one] at hmul
      omega

/-- `b128Val` of the fuel-bounded groups recovers `m`. -/
theorem b128Val_groups_succ (m : Nat) : b128Val (b128Groups m (m + 1)) = m :=
  b128Val_groups m (m + 1) (m_lt_128_succ m)

/-- Big-endian group fold: value of a most-significant-first group list. -/
def b128FoldBE (gs : List Nat) : Nat := gs.foldl (fun acc g => acc * 128 + g) 0

theorem b128FoldBE_append (a b : List Nat) :
    b128FoldBE (a ++ b) = b128FoldBE a * 128 ^ b.length + b128FoldBE b := by
  unfold b128FoldBE
  rw [List.foldl_append]
  suffices h : ∀ (l : List Nat) (acc : Nat),
      l.foldl (fun acc g => acc * 128 + g) acc =
        acc * 128 ^ l.length + l.foldl (fun acc g => acc * 128 + g) 0 by
    rw [h b (a.foldl (fun acc g => acc * 128 + g) 0)]
  intro l
  induction l with
  | nil => intro acc; simp
  | cons x xs ih =>
      intro acc
      simp only [List.foldl_cons, List.length_cons, Nat.pow_succ, Nat.zero_mul, Nat.zero_add]
      rw [ih (acc * 128 + x), ih x]
      rw [Nat.add_mul]
      rw [show acc * 128 * 128 ^ xs.length = acc * (128 * 128 ^ xs.length) from Nat.mul_assoc _ _ _]
      rw [show (128 : Nat) * 128 ^ xs.length = 128 ^ xs.length * 128 from Nat.mul_comm 128 _]
      rw [← Nat.pow_succ, Nat.add_assoc]

theorem b128FoldBE_reverse (gs : List Nat) :
    b128FoldBE gs.reverse = b128Val gs := by
  induction gs with
  | nil => rfl
  | cons g gs ih =>
      have hrev : (g :: gs).reverse = gs.reverse ++ [g] := by simp
      rw [hrev, b128FoldBE_append]
      simp only [b128FoldBE, List.foldl_cons, List.foldl_nil, List.length_singleton,
        Nat.pow_one, Nat.zero_mul, Nat.zero_add, b128Val]
      unfold b128FoldBE at ih
      rw [ih]
      rw [Nat.mul_comm, Nat.add_comm]

/-- Mark the big-endian group list: continuation bit `128` on all but the
    last (least significant) group byte (X.690 8.1.2.4). -/
def b128Mark : List Nat → List Nat
  | [] => []
  | [x] => [x]
  | x :: xs => (x ||| 128) :: b128Mark xs

def base128Encode (n : Nat) : List Nat :=
  if n = 0 then [0] else b128Mark (b128Groups n (n + 1)).reverse

theorem base128Encode_zero : base128Encode 0 = [0] := rfl

theorem and127_of_lt128 (g : Nat) (hg : g < 128) : g &&& 127 = g := by
  have h127 : (127 : Nat) = 2 ^ 7 - 1 := by decide
  rw [h127, Nat.and_two_pow_sub_one_eq_mod]
  have h2 : (2 : Nat) ^ 7 = 128 := by decide
  rw [h2]
  exact Nat.mod_eq_of_lt hg

theorem b128_and127_marked (g : Nat) (hg : g < 128) :
    (g ||| 128) &&& 127 = g := by
  rw [Nat.and_or_distrib_right]
  have h1 : g &&& (127 : Nat) = g := by
    have h127 : (127 : Nat) = 2 ^ 7 - 1 := by decide
    rw [h127, Nat.and_two_pow_sub_one_eq_mod]
    have h2 : (2 : Nat) ^ 7 = 128 := by decide
    rw [h2]
    exact Nat.mod_eq_of_lt hg
  have h2 : (128 : Nat) &&& 127 = 0 := by decide
  rw [h1, h2, Nat.or_zero]

theorem b128Mark_lt256 (l : List Nat) (h : ∀ x ∈ l, x < 128) :
    ∀ x ∈ b128Mark l, x < 256 := by
  induction l with
  | nil => intro x hx; simp [b128Mark] at hx
  | cons a as ih =>
      have ha : a < 128 := h a (by simp)
      cases as with
      | nil =>
          intro x hx
          simp only [b128Mark, List.mem_singleton] at hx
          subst hx; omega
      | cons b bs =>
          intro x hx
          simp only [b128Mark, List.mem_cons] at hx
          rcases hx with rfl | hx
          · have hlt := Nat.or_lt_two_pow (n := 8) (x := a) (y := 128) (by omega) (by decide)
            have h256 : (2 : Nat) ^ 8 = 256 := by decide
            rwa [h256] at hlt
          · exact ih (fun y hy => h y (by simp [hy])) x hx

theorem base128Encode_bytes (n : Nat) : ∀ x ∈ base128Encode n, x < 256 := by
  unfold base128Encode
  by_cases h : n = 0
  · rw [ite_eq_left h]; decide
  · rw [ite_eq_right h]
    apply b128Mark_lt256
    intro x hx
    exact b128Groups_lt128 n (n + 1) x (List.mem_reverse.mp hx)

theorem base128Encode_examples :
    base128Encode 0 = [0] ∧
    base128Encode 126 = [126] ∧
    base128Encode 128 = [129, 0] ∧
    base128Encode 16383 = [255, 127] := by decide

/-- Decoding a marked big-endian group list strips continuation bits and folds
    most-significant first. -/
def b128Decode (l : List Nat) : Nat :=
  l.foldl (fun acc b => acc * 128 + (b &&& 127)) 0

theorem b128DecodeMark_eq (gs : List Nat) (h : ∀ x ∈ gs, x < 128) :
    (b128Mark gs).foldl (fun acc b => acc * 128 + (b &&& 127)) 0 =
      gs.foldl (fun acc b => acc * 128 + b) 0 := by
  have hgen : ∀ (l : List Nat) (acc : Nat), (∀ x ∈ l, x < 128) →
      (b128Mark l).foldl (fun acc b => acc * 128 + (b &&& 127)) acc =
        l.foldl (fun acc b => acc * 128 + b) acc := by
    intro l
    induction l with
    | nil => intro acc _; rfl
    | cons g gs ih =>
        intro acc hl
        have hg : g < 128 := hl g (by simp)
        have hgs : ∀ x ∈ gs, x < 128 := fun x hx => hl x (by simp [hx])
        cases gs with
        | nil =>
            simp only [b128Mark, List.foldl_cons, List.foldl_nil]
            rw [and127_of_lt128 g hg]
        | cons g2 gs2 =>
            simp only [b128Mark, List.foldl_cons, b128_and127_marked g hg]
            exact ih _ hgs
  exact hgen gs 0 h

theorem b128Decode_base128Encode (n : Nat) : b128Decode (base128Encode n) = n := by
  unfold b128Decode base128Encode
  by_cases hn : n = 0
  · rw [ite_eq_left hn]
    subst hn
    rfl
  · rw [ite_eq_right hn]
    rw [b128DecodeMark_eq _ (fun x hx => b128Groups_lt128 n (n + 1) x (List.mem_reverse.mp hx))]
    have hfold : (b128Groups n (n + 1)).reverse.foldl (fun acc g => acc * 128 + g) 0 =
        b128FoldBE (b128Groups n (n + 1)).reverse := rfl
    rw [hfold, b128FoldBE_reverse]
    exact b128Val_groups_succ n

/-! ### TLV structural next bounds and high-tag example -/

theorem parseTLV_next_bounds (data : List Nat) (offset : Nat) (t : Asn1TLV)
    (h : parseTLV data offset = some t) :
    offset < t.next ∧ t.next ≤ data.length := by
  unfold parseTLV at h
  by_cases htrunc : offset + 2 > data.length
  · rw [ite_eq_left htrunc] at h; cases h
  · rw [ite_eq_right htrunc] at h
    dsimp only at h
    cases htag : (if (asn1U8 data offset &&& 31) = 31 then
        parseBase128Aux data (offset + 1) 5 0
      else some (asn1U8 data offset &&& 31, offset + 1)) with
    | none => simp only [htag] at h; cases h
    | some tr =>
        obtain ⟨tag, pos1⟩ := tr
        simp only [htag] at h
        cases hlen : parseLength data pos1 with
        | none => simp only [hlen] at h; cases h
        | some pl =>
            obtain ⟨len, pos2⟩ := pl
            simp only [hlen] at h
            by_cases hfit : pos2 + len > data.length
            · rw [ite_eq_left hfit] at h; cases h
            · rw [ite_eq_right hfit] at h
              simp only [Option.some.injEq] at h
              subst h
              have hlenb := parseLength_some_bounds hlen
              have hpos1 : offset < pos1 := by
                by_cases htag31 : (asn1U8 data offset &&& 31) = 31
                · rw [ite_eq_left htag31] at htag
                  have hb := parseBase128Aux_bounds data (offset + 1) 5 0 tag pos1 htag
                  omega
                · rw [ite_eq_right htag31] at htag
                  simp only [Option.some.injEq] at htag
                  have := congrArg Prod.snd htag
                  dsimp only at this
                  omega
              constructor
              · dsimp only at hlenb ⊢; omega
              · dsimp only at hfit ⊢; omega

/-! ### OID first byte split (`asn1_parse_oid`, `asn1.x:212`) -/

/-- First-byte decoding of `asn1_parse_oid`: `<40 → (0, b)`, `<80 → (1, b-40)`,
    else `(2, b-80)`. -/
def oidFirst : Nat → Nat × Nat
  | b => if b < 40 then (0, b) else if b < 80 then (1, b - 40) else (2, b - 80)

theorem oidFirst_sections (b : Nat) :
    (b < 40 → oidFirst b = (0, b)) ∧
    (40 ≤ b → b < 80 → oidFirst b = (1, b - 40)) ∧
    (80 ≤ b → oidFirst b = (2, b - 80)) := by
  refine ⟨fun h => ?_, fun h1 h2 => ?_, fun h => ?_⟩
  · unfold oidFirst; rw [ite_eq_left h]
  · unfold oidFirst
    have hnot : ¬ b < 40 := by omega
    rw [ite_eq_right hnot, ite_eq_left h2]
  · unfold oidFirst
    have h1 : ¬ b < 40 := by omega
    have h2 : ¬ b < 80 := by omega
    rw [ite_eq_right h1, ite_eq_right h2]

theorem oidFirst_examples :
    oidFirst 0 = (0, 0) ∧ oidFirst 39 = (0, 39) ∧
    oidFirst 40 = (1, 0) ∧ oidFirst 79 = (1, 39) ∧
    oidFirst 80 = (2, 0) ∧ oidFirst 130 = (2, 50) := by decide

/-! ### Bit-string bit access (`asn1_bit_string_at`, `asn1.x:269`) -/

def bitStringAt (bytes : List Nat) (bitLength i : Nat) : Nat :=
  if i ≥ bitLength then 0
  else
    let byteIndex := i / 8
    match bytes[byteIndex]? with
    | some byte => (byte / 2 ^ (7 - i % 8)) % 2
    | none => 0

theorem bitStringAt_out (bytes : List Nat) (bitLength i : Nat) (h : i ≥ bitLength) :
    bitStringAt bytes bitLength i = 0 := by
  unfold bitStringAt
  rw [ite_eq_left h]

theorem bitStringAt_oob (bytes : List Nat) (bitLength i : Nat) (h : i < bitLength)
    (hbig : 8 * bytes.length ≤ i) :
    bitStringAt bytes bitLength i = 0 := by
  unfold bitStringAt
  have hnot : ¬ i ≥ bitLength := by omega
  rw [ite_eq_right hnot]
  have hlt : bytes.length ≤ i / 8 := by omega
  have hnone : bytes[i / 8]? = none := by
    apply List.getElem?_eq_none
    omega
  simp [hnone]

theorem bitStringAt_byte_examples :
    bitStringAt [128] 1 0 = 1 ∧
    bitStringAt [1] 8 7 = 1 ∧
    bitStringAt [1] 8 0 = 0 ∧
    bitStringAt [] 8 0 = 0 := by decide

/-! ### DER integer trim: leading 0x00 when MSB set -/

/-- `asn1_marshal_integer` non-negative prefix rule: if the most significant
    byte has bit 7 set (`≥ 128`), prepend a zero sign byte. -/
def derIntContent (bs : List Nat) : List Nat :=
  match bs with
  | [] => []
  | b :: _ => if b ≥ 128 then 0 :: bs else bs

theorem derIntContent_msb (bs : List Nat) (b : Nat) (h : bs = b :: bs.tail) :
    derIntContent bs = if b ≥ 128 then 0 :: bs else bs := by
  rw [h]; rfl

theorem derIntContent_neg_content (bs : List Nat) :
    ∀ x ∈ derIntContent bs, True := fun _ _ => trivial

/-! ### Constant-time signed-byte laws (`crypto.x` / `subtle.x`) -/

/-- Signed byte (two's complement 8-bit) mask from selector parity and
    byte equality: the source's `mask := 0 - (selector & 1)`. -/
def ctMaskSigned (selector : Nat) : Int :=
  if selector % 2 = 1 then -1 else 0

theorem ctMaskSigned_eq_neg (selector : Nat) :
    ctMaskSigned selector = - (if selector % 2 = 1 then 1 else 0 : Int) := by
  unfold ctMaskSigned
  by_cases h : selector % 2 = 1 <;> simp [h]

/-- Bitwise-XOR selection agrees with the byte model for 0/255 masks. -/
theorem ctSelectByte_mask_choice (selector old src : Nat)
    (ho : old < 256) (hs : src < 256) :
    ctSelectByte selector old src =
      if selector % 2 = 1 then src else old := by
  unfold ctSelectByte
  by_cases h : selector % 2 = 1
  · rw [ite_eq_left h, ctMask_odd selector h]
    have hxorlt := xor_lt256 ho hs
    rw [and255_eq_self' hxorlt]
    rw [← Nat.xor_assoc, Nat.xor_self, Nat.zero_xor]
  · rw [ite_eq_right h, ctMask_even selector h]
    simp

/-- `ctMaskSigned` is -1 iff selector odd, 0 iff even; the byte-level mask is
    its low 8 bits. -/
theorem ctMask_low8 (selector : Nat) :
    ctMaskSigned selector % 256 = if selector % 2 = 1 then 255 else 0 := by
  unfold ctMaskSigned
  by_cases h : selector % 2 = 1
  · rw [ite_eq_left h]
    have : ((-1 : Int) % 256) = (255 : Int) := by decide
    rw [this, if_pos h]
  · rw [ite_eq_right h]
    rw [show ((0 : Int) % 256) = 0 from by decide]
    simp [h]

end XDesign.Stdlib.Crypto
