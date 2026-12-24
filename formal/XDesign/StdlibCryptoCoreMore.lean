import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 1200000

namespace XDesign.Stdlib.CryptoCoreMore

/-!
# X stdlib crypto/core contracts, uncovered-module pass

Lean 4 core-only (Init) models and machine-checked contracts for pure
computable pieces of:

* `stdlib/core/encoding/ascii85.x`
* `stdlib/core/data/list.x`
* `stdlib/core/text/rsub.x`
* `stdlib/core/data/hashx.x`
* `stdlib/ext/crypto/des.x`
* `stdlib/ext/crypto/ed25519.x`
* `stdlib/ext/crypto/x25519.x`
* `stdlib/ext/crypto/cipherx.x`

The heavily-covered crypto modules (DES, Ed25519, X25519, cipherx) are
targeted at pieces not already proved in `StdlibCrypto2/5.lean`: table
domains, key-schedule rotation algebra, little-endian scalar codec,
borrow-phase subtraction, inverse-exponent pattern, constructor gates and
error messages.  `ascii85`, `list`, `rsub` and `hashx` extend the
previously uncovered or partially covered surfaces.  Cryptographic
hardness, mutable aliasing, constant-time behavior and runtime FFI are not
modelled.  See `formal/ProofLedgerCryptoCoreMore.md`.
-/

/-! ## 1. ascii85 (`stdlib/core/encoding/ascii85.x`) -/

/-- `ascii85_max_encoded_len` (`ascii85.x:47`–`52`), including the negative guard. -/
def a85MaxEncodedLenInt (n : Int) : Nat :=
  if n < 0 then 0 else ((n.toNat + 3) / 4) * 5

/-- `ascii85_encoded_len` (`ascii85.x:54`–`56`). -/
def a85EncodedLen (n : Nat) : Nat := ((n + 3) / 4) * 5

theorem a85MaxEncodedLen_spec (n : Int) :
    (n < 0 → a85MaxEncodedLenInt n = 0) ∧
    (0 ≤ n → a85MaxEncodedLenInt n = a85EncodedLen n.toNat) := by
  constructor
  · intro h
    unfold a85MaxEncodedLenInt
    rw [ite_eq_left h]
  · intro h
    unfold a85MaxEncodedLenInt a85EncodedLen
    have hn : ¬ n < 0 := by omega
    rw [ite_eq_right hn]

theorem a85EncodedLen_laws :
    (∀ a b : Nat, a ≤ b → a85EncodedLen a ≤ a85EncodedLen b) ∧
    (∀ n : Nat, n ≤ a85EncodedLen n) := by
  constructor
  · intro a b h
    unfold a85EncodedLen
    exact Nat.mul_le_mul_right 5 (Nat.div_le_div_right (by omega))
  · intro n
    unfold a85EncodedLen
    let q := (n + 3) / 4
    have hdm := Nat.div_add_mod (n + 3) 4
    have hmod : (n + 3) % 4 < 4 := Nat.mod_lt _ (by decide)
    have hq : n ≤ 4 * q := by
      change n ≤ 4 * ((n + 3) / 4)
      omega
    calc
      n ≤ 4 * q := hq
      _ ≤ 5 * q := Nat.mul_le_mul_right q (by decide)
      _ = q * 5 := Nat.mul_comm 5 q

/-- Five base-85 digits, most significant first (`ascii85.x:84`–`92`). -/
def a85Digits (v : Nat) : List Nat :=
  let q1 := v / 85
  let q2 := q1 / 85
  let q3 := q2 / 85
  let q4 := q3 / 85
  [q4 % 85, q3 % 85, q2 % 85, q1 % 85, v % 85]

def a85DigitsValue (d : List Nat) : Nat :=
  ((((d.getD 0 0 * 85 + d.getD 1 0) * 85 + d.getD 2 0) * 85
      + d.getD 3 0) * 85 + d.getD 4 0)

theorem a85Digits_lt_85 (v d : Nat) (hd : d ∈ a85Digits v) : d < 85 := by
  simp only [a85Digits, List.mem_cons, List.not_mem_nil, or_false] at hd
  rcases hd with rfl | rfl | rfl | rfl | rfl <;> exact Nat.mod_lt _ (by decide)

theorem a85Digits_value (v : Nat) (hv : v < 85 ^ 5) :
    a85DigitsValue (a85Digits v) = v := by
  unfold a85DigitsValue a85Digits
  dsimp only
  simp only [List.getD_cons_zero, List.getD_cons_succ]
  let q1 := v / 85
  let q2 := q1 / 85
  let q3 := q2 / 85
  let q4 := q3 / 85
  change (((((q4 % 85) * 85 + q3 % 85) * 85 + q2 % 85) * 85 + q1 % 85) * 85
      + v % 85) = v
  have hq1lt : q1 < 85 ^ 4 := by
    unfold q1
    apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 85)).mpr
    have hpow : (85 : Nat) ^ 5 = 85 ^ 4 * 85 := by decide
    rw [← hpow]
    exact hv
  have hq2lt : q2 < 85 ^ 3 := by
    unfold q2 q1
    apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 85)).mpr
    have hpow : (85 : Nat) ^ 4 = 85 ^ 3 * 85 := by decide
    rw [← hpow]
    exact hq1lt
  have hq3lt : q3 < 85 ^ 2 := by
    unfold q3 q2 q1
    apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 85)).mpr
    have hpow : (85 : Nat) ^ 3 = 85 ^ 2 * 85 := by decide
    rw [← hpow]
    exact hq2lt
  have hq4lt : q4 < 85 := by
    unfold q4 q3 q2 q1
    apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 85)).mpr
    have hpow : (85 : Nat) ^ 2 = 85 * 85 := by decide
    rw [hpow] at hq3lt
    exact hq3lt
  have hd0 : q4 % 85 = q4 := Nat.mod_eq_of_lt hq4lt
  rw [hd0]
  have e1 : q4 * 85 + q3 % 85 = q3 := by
    have h := Nat.div_add_mod q3 85
    have hq4eq : q3 / 85 = q4 := by unfold q4 q3 q2 q1; rfl
    rw [hq4eq] at h
    rw [Nat.mul_comm] at h
    exact h
  have e2 : q3 * 85 + q2 % 85 = q2 := by
    have h := Nat.div_add_mod q2 85
    have hq3eq : q2 / 85 = q3 := by unfold q3 q2 q1; rfl
    rw [hq3eq] at h
    rw [Nat.mul_comm] at h
    exact h
  have e3 : q2 * 85 + q1 % 85 = q1 := by
    have h := Nat.div_add_mod q1 85
    have hq2eq : q1 / 85 = q2 := by unfold q2 q1; rfl
    rw [hq2eq] at h
    rw [Nat.mul_comm] at h
    exact h
  have e4 : q1 * 85 + v % 85 = v := by
    have h := Nat.div_add_mod v 85
    have hq1eq : v / 85 = q1 := rfl
    rw [hq1eq] at h
    rw [Nat.mul_comm] at h
    exact h
  rw [e1, e2, e3, e4]

/-- Value of a 1..4-byte chunk, big-endian, masked to 32 bits. -/
def a85ChunkValue (bs : List Nat) : Nat :=
  (bs.foldl (fun acc b => acc * 256 + (b &&& 255)) 0) % 4294967296

/-- One chunk of `ascii85_encode_bytes` (`ascii85.x:63`–`110`). -/
def a85EncodeChunk (bs : List Nat) : List Nat :=
  let v := a85ChunkValue bs
  if v = 0 ∧ bs.length = 4 then [122]
  else
    let d := a85Digits v
    let m := min (bs.length + 1) 5
    (d.take m).map (fun x => x + 33)

theorem a85EncodeChunk_zero_cases :
    a85EncodeChunk [0, 0, 0, 0] = [122] ∧
    a85EncodeChunk [0] = [33, 33] := by
  constructor <;> decide

theorem a85EncodeChunk_length (bs : List Nat) :
    (a85EncodeChunk bs).length =
      if a85ChunkValue bs = 0 ∧ bs.length = 4 then 1
      else min (bs.length + 1) 5 := by
  have hdl : (a85Digits (a85ChunkValue bs)).length = 5 := by simp [a85Digits]
  unfold a85EncodeChunk
  dsimp only
  by_cases h : a85ChunkValue bs = 0 ∧ bs.length = 4
  · rw [ite_eq_left h, ite_eq_left h]
    simp
  · rw [ite_eq_right h, ite_eq_right h, List.length_map, List.length_take, hdl]
    have hmle : min (bs.length + 1) 5 ≤ 5 := Nat.min_le_right _ _
    rw [Nat.min_eq_left hmle]

theorem a85EncodeChunk_chars (bs : List Nat) :
    ∀ c ∈ a85EncodeChunk bs, c = 122 ∨ (33 ≤ c ∧ c ≤ 117) := by
  intro c hc
  unfold a85EncodeChunk at hc
  dsimp only at hc
  by_cases h : a85ChunkValue bs = 0 ∧ bs.length = 4
  · rw [ite_eq_left h] at hc
    simp only [List.mem_singleton] at hc
    left; exact hc
  · rw [ite_eq_right h, List.mem_map] at hc
    rcases hc with ⟨d, hd, rfl⟩
    right
    have hdtake : d ∈ a85Digits (a85ChunkValue bs) := List.mem_of_mem_take hd
    have hlt := a85Digits_lt_85 _ d hdtake
    omega

/-- One decoder iteration (`ascii85.x:123`–`151`); `none` is the corrupt-input branch. -/
def a85DecodeStep (b v nb : Nat) : Option (Nat × Nat) :=
  if b ≤ 32 then some (v, nb)
  else if b = 122 ∧ nb = 0 then some (0, 5)
  else if 33 ≤ b ∧ b ≤ 117 then
    some (((v * 85 + (b - 33)) % 4294967296), nb + 1)
  else none

theorem a85DecodeStep_spec (b v nb : Nat) :
    (b ≤ 32 → a85DecodeStep b v nb = some (v, nb)) ∧
    (b = 122 →
      a85DecodeStep b v nb = if nb = 0 then some (0, 5) else none) ∧
    (33 ≤ b → b ≤ 117 →
      a85DecodeStep b v nb =
        some (((v * 85 + (b - 33)) % 4294967296), nb + 1)) ∧
    (118 ≤ b → b ≠ 122 → a85DecodeStep b v nb = none) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold a85DecodeStep
    rw [ite_eq_left h]
  · intro hb
    subst b
    unfold a85DecodeStep
    have h1 : ¬ (122 : Nat) ≤ 32 := by decide
    rw [ite_eq_right h1]
    by_cases hnb : nb = 0
    · subst nb
      have h2 : (122 : Nat) = 122 ∧ (0 : Nat) = 0 := ⟨rfl, rfl⟩
      rw [ite_eq_left h2, ite_eq_left (show (0 : Nat) = 0 from rfl)]
    · have h2 : ¬ ((122 : Nat) = 122 ∧ nb = 0) := by omega
      have h3 : ¬ ((33 : Nat) ≤ 122 ∧ 122 ≤ 117) := by decide
      rw [ite_eq_right h2, ite_eq_right h3, ite_eq_right hnb]
  · intro hlo hhi
    unfold a85DecodeStep
    have h1 : ¬ b ≤ 32 := by omega
    rw [ite_eq_right h1]
    have h2 : ¬ (b = 122 ∧ nb = 0) := by omega
    rw [ite_eq_right h2]
    have h3 : 33 ≤ b ∧ b ≤ 117 := ⟨hlo, hhi⟩
    rw [ite_eq_left h3]
  · intro hlo hne
    unfold a85DecodeStep
    have h1 : ¬ b ≤ 32 := by omega
    rw [ite_eq_right h1]
    have h2 : ¬ (b = 122 ∧ nb = 0) := by omega
    rw [ite_eq_right h2]
    have h3 : ¬ (33 ≤ b ∧ b ≤ 117) := by omega
    rw [ite_eq_right h3]

/-- 32-bit accumulator update shared by decoder digit accumulation and padding. -/
def a85Accum (v b : Nat) : Nat := (v * 85 + (b - 33)) % 4294967296

/-- Four output bytes for a 32-bit group (`ascii85.x:143`–`146`). -/
def a85GroupBytes (v : Nat) : List Nat :=
  [ (v >>> 24) &&& 255, (v >>> 16) &&& 255, (v >>> 8) &&& 255, v &&& 255 ]

def a85PadAux : Nat → Nat → Nat
  | 0, v => v
  | k + 1, v => a85PadAux k (a85Accum v 117)

/-- Flush padding: append `'u'` (=84) digits and emit `nb - 1` high bytes. -/
def a85Pad (v nb : Nat) : Nat := a85PadAux (5 - nb) v

def a85FlushBytes (v nb : Nat) : List Nat :=
  (a85GroupBytes (a85Pad v nb)).take (nb - 1)

theorem a85FlushBytes_spec (v nb : Nat) (hlo : 2 ≤ nb) (hhi : nb ≤ 4) :
    (a85FlushBytes v nb).length = nb - 1 ∧
    ∀ b ∈ a85FlushBytes v nb, b < 256 := by
  have hbytes : ∀ x ∈ a85GroupBytes (a85Pad v nb), x < 256 := by
    intro x hx
    simp only [a85GroupBytes, List.mem_cons, List.not_mem_nil, or_false] at hx
    rcases hx with rfl | rfl | rfl | rfl
    · have h := Nat.and_le_right (n := a85Pad v nb >>> 24) (m := 255); omega
    · have h := Nat.and_le_right (n := a85Pad v nb >>> 16) (m := 255); omega
    · have h := Nat.and_le_right (n := a85Pad v nb >>> 8) (m := 255); omega
    · have h := Nat.and_le_right (n := a85Pad v nb) (m := 255); omega
  constructor
  · unfold a85FlushBytes a85GroupBytes
    simp only [List.length_take, List.length_cons, List.length_nil]
    rw [Nat.min_eq_left (by omega)]
  · intro b hb
    unfold a85FlushBytes at hb
    exact hbytes b (List.mem_of_mem_take hb)

structure A85Error where
  kind : String
  message : String
  code : Int

/-- `ascii85_corrupt_error` (`ascii85.x:171`–`176`). -/
def a85CorruptError (offset : Int) : A85Error :=
  { kind := "invalid_data"
    message := "illegal ascii85 data at input byte " ++ toString offset
    code := offset }

theorem a85CorruptError_spec (offset : Int) :
    (a85CorruptError offset).kind = "invalid_data" ∧
    (a85CorruptError offset).message =
      "illegal ascii85 data at input byte " ++ toString offset ∧
    (a85CorruptError offset).code = offset := by
  exact ⟨rfl, rfl, rfl⟩

/-- Streaming encoder buffer step (`ascii85.x:198`–`221`). -/
def a85BufStep (out buf : List Nat) (b : Nat) : List Nat × List Nat :=
  let buf' := buf ++ [b]
  if buf'.length = 4 then (out ++ a85EncodeChunk buf', []) else (out, buf')

def a85EncWriteAux (out buf : List Nat) : List Nat → List Nat × List Nat
  | [] => (out, buf)
  | b :: rest =>
      let p := a85BufStep out buf b
      a85EncWriteAux p.1 p.2 rest

theorem a85EncWriteAux_buf_lt_four (out buf : List Nat) (data : List Nat)
    (h : buf.length < 4) : (a85EncWriteAux out buf data).2.length < 4 := by
  have hstep : ∀ (out buf : List Nat) (b : Nat), buf.length < 4 →
      (a85BufStep out buf b).2.length < 4 := by
    intro o buf b hb
    unfold a85BufStep
    dsimp only
    by_cases h4 : (buf ++ [b]).length = 4
    · rw [ite_eq_left h4]
      simp
    · rw [ite_eq_right h4]
      simp only [List.length_append, List.length_singleton] at h4 ⊢
      omega
  induction data generalizing out buf with
  | nil => exact h
  | cons b rest ih =>
      unfold a85EncWriteAux
      dsimp only
      exact ih _ _ (hstep out buf b h)

/-! ## 2. list (`stdlib/core/data/list.x`) -/

def lInsert (l : List Int) (idx : Nat) (v : Int) : List Int :=
  match idx, l with
  | 0, _ => v :: l
  | _ + 1, [] => [v]
  | n + 1, x :: xs => x :: lInsert xs n v

def lRemoveAt (l : List Int) (idx : Nat) : Option (Int × List Int) :=
  match l, idx with
  | [], _ => none
  | x :: xs, 0 => some (x, xs)
  | x :: xs, n + 1 =>
      match lRemoveAt xs n with
      | some (v, rest) => some (v, x :: rest)
      | none => none

theorem lInsert_spec (l : List Int) (idx : Nat) (v : Int) :
    (lInsert l idx v).length = l.length + 1 ∧
    (∀ x : Int, x ∈ lInsert l idx v ↔ x = v ∨ x ∈ l) ∧
    (idx ≤ l.length → (lInsert l idx v)[idx]? = some v) := by
  refine ⟨?_, ?_, ?_⟩
  · induction l generalizing idx with
    | nil =>
        cases idx with
        | zero => simp [lInsert]
        | succ n => simp [lInsert]
    | cons x xs ih =>
        cases idx with
        | zero => simp [lInsert]
        | succ n => simp [lInsert, ih]
  · intro x
    induction l generalizing idx with
    | nil =>
        cases idx with
        | zero => simp [lInsert]
        | succ n => simp [lInsert]
    | cons y ys ih =>
        cases idx with
        | zero => simp [lInsert]
        | succ n =>
            simp only [lInsert, List.mem_cons]
            rw [ih]
            constructor
            · intro h
              rcases h with h | h | h
              · exact Or.inr (Or.inl h)
              · exact Or.inl h
              · exact Or.inr (Or.inr h)
            · intro h
              rcases h with h | h | h
              · exact Or.inr (Or.inl h)
              · exact Or.inl h
              · exact Or.inr (Or.inr h)
  · intro h
    induction l generalizing idx with
    | nil =>
        cases idx with
        | zero => simp [lInsert]
        | succ n => simp at h
    | cons x xs ih =>
        cases idx with
        | zero => simp [lInsert]
        | succ n =>
            have hn : n ≤ xs.length := by simpa using h
            simp only [lInsert, List.getElem?_cons_succ]
            exact ih n hn

theorem lRemoveAt_spec (l : List Int) (idx : Nat) :
    (∀ (v : Int) (rest : List Int), lRemoveAt l idx = some (v, rest) →
      idx < l.length ∧ rest.length + 1 = l.length ∧ l[idx]? = some v) ∧
    ((lRemoveAt l idx).isSome = true ↔ idx < l.length) := by
  constructor
  · intro v rest h
    induction l generalizing idx v rest with
    | nil =>
        cases idx with
        | zero => simp [lRemoveAt] at h
        | succ n => simp [lRemoveAt] at h
    | cons x xs ih =>
        cases idx with
        | zero =>
            simp only [lRemoveAt, Option.some.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, rfl⟩
            exact ⟨by simp, by simp, by simp⟩
        | succ n =>
            simp only [lRemoveAt] at h
            cases hr : lRemoveAt xs n with
            | none => simp [hr] at h
            | some p =>
                rcases p with ⟨w, rest'⟩
                simp only [hr, Option.some.injEq, Prod.mk.injEq] at h
                rcases h with ⟨rfl, rfl⟩
                have hrec := ih n w rest' hr
                refine ⟨?_, ?_, ?_⟩
                · simp only [List.length_cons]; omega
                · simp only [List.length_cons]; omega
                · simp only [List.getElem?_cons_succ]; exact hrec.2.2
  · induction l generalizing idx with
    | nil =>
        cases idx with
        | zero => simp [lRemoveAt]
        | succ n => simp [lRemoveAt]
    | cons x xs ih =>
        cases idx with
        | zero => simp [lRemoveAt]
        | succ n =>
            simp only [lRemoveAt, List.length_cons]
            cases hr : lRemoveAt xs n with
            | none =>
                have hnot : ¬ n < xs.length := by
                  intro hlt
                  have h := (ih n).mpr hlt
                  rw [hr] at h
                  simp at h
                simp
                omega
            | some p =>
                have hlt : n < xs.length := (ih n).mp (by simp [hr])
                simp
                omega

def listFrontM (l : List Int) : Option Int :=
  match l with
  | [] => none
  | x :: _ => some x

def listBackM : List Int → Option Int
  | [] => none
  | [x] => some x
  | _ :: xs => listBackM xs

def listPushFrontM (l : List Int) (v : Int) : List Int := v :: l

def listPushBackM (l : List Int) (v : Int) : List Int := l ++ [v]

def lIdxBefore (i : Int) (n : Nat) : Nat :=
  if i < 0 ∨ (n : Int) < i then n else i.toNat

def lIdxAfter (i : Int) (n : Nat) : Nat :=
  let atPos := i + 1
  if atPos < 0 then 0 else if (n : Int) < atPos then n else atPos.toNat

def lIdxMoveBefore (src dst : Int) (n : Nat) : Nat :=
  let removed := n - 1
  let target := if dst > src then dst - 1 else dst
  if target < 0 then 0 else if (removed : Int) < target then removed else target.toNat

def lIdxMoveAfter (src dst : Int) (n : Nat) : Nat :=
  let removed := n - 1
  let target0 := dst + 1
  let target := if target0 > src then target0 - 1 else target0
  if target < 0 then 0 else if (removed : Int) < target then removed else target.toNat

abbrev listInRange (l : List Int) (i : Int) : Prop := 0 ≤ i ∧ i < (l.length : Int)

def listInsertBeforeM (l : List Int) (i : Int) (v : Int) : List Int :=
  lInsert l (lIdxBefore i l.length) v

def listInsertAfterM (l : List Int) (i : Int) (v : Int) : List Int :=
  lInsert l (lIdxAfter i l.length) v

def listRemoveM (l : List Int) (i : Int) : Int × List Int :=
  if listInRange l i then
    match lRemoveAt l i.toNat with
    | some (v, rest) => (v, rest)
    | none => (0, l)
  else (0, l)

def listMoveToFrontM (l : List Int) (i : Int) : Int × List Int :=
  if listInRange l i then
    match lRemoveAt l i.toNat with
    | some (v, rest) => (v, v :: rest)
    | none => (0, l)
  else (0, l)

def listMoveToBackM (l : List Int) (i : Int) : Int × List Int :=
  if listInRange l i then
    match lRemoveAt l i.toNat with
    | some (v, rest) => (v, rest ++ [v])
    | none => (0, l)
  else (0, l)

def listMoveBeforeM (l : List Int) (src dst : Int) : Int × List Int :=
  if listInRange l src then
    match lRemoveAt l src.toNat with
    | some (v, rest) => (v, lInsert rest (lIdxMoveBefore src dst l.length) v)
    | none => (0, l)
  else (0, l)

def listMoveAfterM (l : List Int) (src dst : Int) : Int × List Int :=
  if listInRange l src then
    match lRemoveAt l src.toNat with
    | some (v, rest) => (v, lInsert rest (lIdxMoveAfter src dst l.length) v)
    | none => (0, l)
  else (0, l)

def listNextIndexM (l : List Int) (i : Int) : Int :=
  if i + 1 < (l.length : Int) then i + 1 else -1

def listPrevIndexM (l : List Int) (i : Int) : Int :=
  if 0 < i ∧ i < (l.length : Int) then i - 1 else -1

theorem listRemoveM_spec (l : List Int) (i : Int) :
    (listInRange l i →
      (listRemoveM l i).2.length + 1 = l.length ∧
      l[i.toNat]? = some (listRemoveM l i).1) ∧
    (¬ listInRange l i → listRemoveM l i = (0, l)) := by
  constructor
  · intro hi
    unfold listRemoveM
    rw [ite_eq_left hi]
    have hlt : i.toNat < l.length := by
      unfold listInRange at hi
      omega
    have hs := (lRemoveAt_spec l i.toNat).2.mpr hlt
    cases hr : lRemoveAt l i.toNat with
    | none => simp [hr] at hs
    | some p =>
        rcases p with ⟨v, rest⟩
        have hspec := (lRemoveAt_spec l i.toNat).1 v rest hr
        exact ⟨hspec.2.1, hspec.2.2⟩
  · intro hi
    unfold listRemoveM
    rw [ite_eq_right hi]

theorem listMoveToFrontM_spec (l : List Int) (i : Int) (hi : listInRange l i) :
    (listMoveToFrontM l i).2.length = l.length ∧
    listFrontM (listMoveToFrontM l i).2 = some (listMoveToFrontM l i).1 := by
  unfold listMoveToFrontM
  rw [ite_eq_left hi]
  have hlt : i.toNat < l.length := by
    unfold listInRange at hi
    omega
  have hs := (lRemoveAt_spec l i.toNat).2.mpr hlt
  cases hr : lRemoveAt l i.toNat with
  | none => simp [hr] at hs
  | some p =>
      rcases p with ⟨v, rest⟩
      have hlen := ((lRemoveAt_spec l i.toNat).1 v rest hr).2.1
      constructor
      · simp only [List.length_cons]
        exact hlen
      · rfl

theorem listMoveToBackM_spec (l : List Int) (i : Int) (hi : listInRange l i) :
    (listMoveToBackM l i).2.length = l.length ∧
    listBackM (listMoveToBackM l i).2 = some (listMoveToBackM l i).1 := by
  have hback : ∀ (r : List Int) (w : Int), listBackM (r ++ [w]) = some w := by
    intro r w
    induction r with
    | nil => rfl
    | cons x xs ih =>
        rw [List.cons_append]
        cases xs with
        | nil => rfl
        | cons y ys => exact ih
  unfold listMoveToBackM
  rw [ite_eq_left hi]
  have hlt : i.toNat < l.length := by
    unfold listInRange at hi
    omega
  have hs := (lRemoveAt_spec l i.toNat).2.mpr hlt
  cases hr : lRemoveAt l i.toNat with
  | none => simp [hr] at hs
  | some p =>
      rcases p with ⟨v, rest⟩
      have hlen := ((lRemoveAt_spec l i.toNat).1 v rest hr).2.1
      constructor
      · simp only [List.length_append, List.length_singleton]
        exact hlen
      · exact hback rest v

theorem listInsertMove_lengths (l : List Int) (i : Int) (v : Int)
    (src dst : Int) (hi : listInRange l src) :
    (listInsertBeforeM l i v).length = l.length + 1 ∧
    (listInsertAfterM l i v).length = l.length + 1 ∧
    (listMoveBeforeM l src dst).2.length = l.length ∧
    (listMoveAfterM l src dst).2.length = l.length := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · unfold listInsertBeforeM
    exact (lInsert_spec l (lIdxBefore i l.length) v).1
  · unfold listInsertAfterM
    exact (lInsert_spec l (lIdxAfter i l.length) v).1
  · have hlt : src.toNat < l.length := by
      unfold listInRange at hi
      omega
    have hs := (lRemoveAt_spec l src.toNat).2.mpr hlt
    unfold listMoveBeforeM
    rw [ite_eq_left hi]
    cases hr : lRemoveAt l src.toNat with
    | none => simp [hr] at hs
    | some p =>
        rcases p with ⟨w, rest⟩
        have hlen := ((lRemoveAt_spec l src.toNat).1 w rest hr).2.1
        rw [(lInsert_spec rest (lIdxMoveBefore src dst l.length) w).1]
        exact hlen
  · have hlt : src.toNat < l.length := by
      unfold listInRange at hi
      omega
    have hs := (lRemoveAt_spec l src.toNat).2.mpr hlt
    unfold listMoveAfterM
    rw [ite_eq_left hi]
    cases hr : lRemoveAt l src.toNat with
    | none => simp [hr] at hs
    | some p =>
        rcases p with ⟨w, rest⟩
        have hlen := ((lRemoveAt_spec l src.toNat).1 w rest hr).2.1
        rw [(lInsert_spec rest (lIdxMoveAfter src dst l.length) w).1]
        exact hlen

theorem listNextPrev_spec (l : List Int) (i : Int) :
    (listNextIndexM l i = if i + 1 < (l.length : Int) then i + 1 else -1) ∧
    (listPrevIndexM l i =
      if 0 < i ∧ i < (l.length : Int) then i - 1 else -1) ∧
    (0 ≤ i → i + 1 < (l.length : Int) →
      listNextIndexM l i = i + 1 ∧ listPrevIndexM l (i + 1) = i) := by
  refine ⟨rfl, rfl, ?_⟩
  intro hlo hhi
  constructor
  · unfold listNextIndexM
    rw [ite_eq_left hhi]
  · unfold listPrevIndexM
    have h2 : 0 < i + 1 ∧ i + 1 < (l.length : Int) := by omega
    rw [ite_eq_left h2]
    omega

/-! ## 3. rsub (`stdlib/core/text/rsub.x`) -/

def RSUB_OP_CHAR : Nat := 0
def RSUB_OP_SPLIT : Nat := 1
def RSUB_OP_JUMP : Nat := 2
def RSUB_OP_SAVE : Nat := 3
def RSUB_OP_BOL : Nat := 4
def RSUB_OP_EOL : Nat := 5
def RSUB_OP_MARK : Nat := 6
def RSUB_OP_CHECK : Nat := 7
def RSUB_OP_MATCH : Nat := 8

def rsubOpCodes : List Nat := [0, 1, 2, 3, 4, 5, 6, 7, 8]

theorem rsubOpTable_spec (op : Nat) :
    rsubOpCodes = List.range 9 ∧ (op ∈ rsubOpCodes ↔ op ≤ 8) := by
  constructor
  · decide
  · rw [show rsubOpCodes = List.range 9 from by decide, List.mem_range]
    omega

structure RSubInstM where
  op : Nat
  set : Nat
  arg1 : Nat
  arg2 : Nat
  loopId : Nat

structure RSubCompilerM where
  insts : List RSubInstM
  nextLoop : Nat

structure RSubProgramM where
  insts : List RSubInstM
  groups : Nat
  loopCount : Nat

def rsubInstM (op set arg1 arg2 loopId : Nat) : RSubInstM :=
  { op := op, set := set, arg1 := arg1, arg2 := arg2, loopId := loopId }

def rsubEmitM (c : RSubCompilerM) (i : RSubInstM) : RSubCompilerM × Nat :=
  ({ insts := c.insts ++ [i], nextLoop := c.nextLoop }, c.insts.length)

theorem rsubEmit_spec (c : RSubCompilerM) (i : RSubInstM) :
    (rsubEmitM c i).2 = c.insts.length ∧
    (rsubEmitM c i).1.insts.length = c.insts.length + 1 ∧
    (rsubEmitM c i).1.insts[c.insts.length]? = some i ∧
    (rsubEmitM c i).1.nextLoop = c.nextLoop := by
  unfold rsubEmitM
  refine ⟨rfl, by simp, ?_, rfl⟩
  rw [List.getElem?_append_right (Nat.le_refl _)]
  simp

def rsubPatchFirstList : List RSubInstM → Nat → Nat → List RSubInstM
  | [], _, _ => []
  | i :: is, 0, v => { i with arg1 := v } :: is
  | i :: is, n + 1, v => i :: rsubPatchFirstList is n v

def rsubPatchSecondList : List RSubInstM → Nat → Nat → List RSubInstM
  | [], _, _ => []
  | i :: is, 0, v => { i with arg2 := v } :: is
  | i :: is, n + 1, v => i :: rsubPatchSecondList is n v

def rsubPatchFirstM (c : RSubCompilerM) (idx val : Nat) : RSubCompilerM :=
  { c with insts := rsubPatchFirstList c.insts idx val }

def rsubPatchSecondM (c : RSubCompilerM) (idx val : Nat) : RSubCompilerM :=
  { c with insts := rsubPatchSecondList c.insts idx val }

theorem rsubPatch_spec (c : RSubCompilerM) (idx val : Nat) :
    ((rsubPatchFirstM c idx val).insts.length = c.insts.length ∧
     (rsubPatchFirstM c idx val).insts[idx]? =
       (c.insts[idx]?).map (fun i => { i with arg1 := val }) ∧
     (rsubPatchFirstM c idx val).nextLoop = c.nextLoop) ∧
    ((rsubPatchSecondM c idx val).insts.length = c.insts.length ∧
     (rsubPatchSecondM c idx val).insts[idx]? =
       (c.insts[idx]?).map (fun i => { i with arg2 := val }) ∧
     (rsubPatchSecondM c idx val).nextLoop = c.nextLoop) := by
  have hFirstLen : ∀ (is : List RSubInstM) (idx val : Nat),
      (rsubPatchFirstList is idx val).length = is.length := by
    intro is
    induction is with
    | nil => intro idx val; cases idx <;> rfl
    | cons i is ih =>
        intro idx val
        cases idx with
        | zero => rfl
        | succ n => simp [rsubPatchFirstList, ih]
  have hSecondLen : ∀ (is : List RSubInstM) (idx val : Nat),
      (rsubPatchSecondList is idx val).length = is.length := by
    intro is
    induction is with
    | nil => intro idx val; cases idx <;> rfl
    | cons i is ih =>
        intro idx val
        cases idx with
        | zero => rfl
        | succ n => simp [rsubPatchSecondList, ih]
  have hFirstGet : ∀ (is : List RSubInstM) (idx val j : Nat),
      (rsubPatchFirstList is idx val)[j]? =
        if j = idx then
          (is[j]?).map (fun i => { i with arg1 := val })
        else is[j]? := by
    intro is
    induction is with
    | nil =>
        intro idx val j
        cases idx <;> cases j <;> simp [rsubPatchFirstList]
    | cons i is ih =>
        intro idx val j
        cases idx with
        | zero =>
            cases j with
            | zero => simp [rsubPatchFirstList]
            | succ j' => simp [rsubPatchFirstList, List.getElem?_cons_succ]
        | succ idx' =>
            cases j with
            | zero => simp [rsubPatchFirstList]
            | succ j' =>
                simp only [rsubPatchFirstList, List.getElem?_cons_succ]
                rw [ih idx' val j']
                by_cases h : j' = idx'
                · simp [h]
                · simp [h]
  have hSecondGet : ∀ (is : List RSubInstM) (idx val j : Nat),
      (rsubPatchSecondList is idx val)[j]? =
        if j = idx then
          (is[j]?).map (fun i => { i with arg2 := val })
        else is[j]? := by
    intro is
    induction is with
    | nil =>
        intro idx val j
        cases idx <;> cases j <;> simp [rsubPatchSecondList]
    | cons i is ih =>
        intro idx val j
        cases idx with
        | zero =>
            cases j with
            | zero => simp [rsubPatchSecondList]
            | succ j' => simp [rsubPatchSecondList, List.getElem?_cons_succ]
        | succ idx' =>
            cases j with
            | zero => simp [rsubPatchSecondList]
            | succ j' =>
                simp only [rsubPatchSecondList, List.getElem?_cons_succ]
                rw [ih idx' val j']
                by_cases h : j' = idx'
                · simp [h]
                · simp [h]
  constructor
  · refine ⟨?_, ?_, rfl⟩
    · exact hFirstLen c.insts idx val
    · have h := hFirstGet c.insts idx val idx
      simp [rsubPatchFirstM, h]
  · refine ⟨?_, ?_, rfl⟩
    · exact hSecondLen c.insts idx val
    · have h := hSecondGet c.insts idx val idx
      simp [rsubPatchSecondM, h]

inductive RSubSimple where
  | empty
  | set (s : Nat)
  | bol
  | eol
  | capture (index : Nat) (child : RSubSimple)

def rsubEmitSimple : RSubSimple → List RSubInstM
  | .empty => []
  | .set s => [rsubInstM RSUB_OP_CHAR s 0 0 0]
  | .bol => [rsubInstM RSUB_OP_BOL 0 0 0 0]
  | .eol => [rsubInstM RSUB_OP_EOL 0 0 0 0]
  | .capture idx child =>
      rsubInstM RSUB_OP_SAVE 0 (idx * 2) 0 0 ::
        (rsubEmitSimple child ++ [rsubInstM RSUB_OP_SAVE 0 (idx * 2 + 1) 0 0])

def rsubCompileSimple (node : RSubSimple) (groups : Nat) : RSubProgramM :=
  { insts := [rsubInstM RSUB_OP_SAVE 0 0 0 0] ++ rsubEmitSimple node ++
      [rsubInstM RSUB_OP_SAVE 0 1 0 0, rsubInstM RSUB_OP_MATCH 0 0 0 0]
    groups := groups
    loopCount := 0 }

theorem rsubCompileSimple_spec (node : RSubSimple) (groups : Nat) :
    (rsubCompileSimple node groups).insts =
      [rsubInstM RSUB_OP_SAVE 0 0 0 0] ++ rsubEmitSimple node ++
        [rsubInstM RSUB_OP_SAVE 0 1 0 0, rsubInstM RSUB_OP_MATCH 0 0 0 0] ∧
    (rsubCompileSimple node groups).groups = groups ∧
    (rsubCompileSimple node groups).loopCount = 0 ∧
    (rsubCompileSimple node groups).insts[0]? =
      some (rsubInstM RSUB_OP_SAVE 0 0 0 0) ∧
    rsubEmitSimple (.capture 0 node) =
      rsubInstM RSUB_OP_SAVE 0 (0 * 2) 0 0 ::
        (rsubEmitSimple node ++ [rsubInstM RSUB_OP_SAVE 0 (0 * 2 + 1) 0 0]) := by
  refine ⟨rfl, rfl, rfl, ?_, rfl⟩
  show ([rsubInstM RSUB_OP_SAVE 0 0 0 0] ++ rsubEmitSimple node ++
      [rsubInstM RSUB_OP_SAVE 0 1 0 0, rsubInstM RSUB_OP_MATCH 0 0 0 0])[0]? = _
  simp

def rsubEscapeCode (esc : Nat) : Nat :=
  if esc = 110 then 10
  else if esc = 114 then 13
  else if esc = 116 then 9
  else if esc = 102 then 12
  else if esc = 118 then 11
  else esc

theorem rsubEscapeCode_spec (esc : Nat) :
    rsubEscapeCode 110 = 10 ∧ rsubEscapeCode 114 = 13 ∧
    rsubEscapeCode 116 = 9 ∧ rsubEscapeCode 102 = 12 ∧
    rsubEscapeCode 118 = 11 ∧
    (esc ≠ 110 → esc ≠ 114 → esc ≠ 116 → esc ≠ 102 → esc ≠ 118 →
      rsubEscapeCode esc = esc) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> try decide
  intro h1 h2 h3 h4 h5
  unfold rsubEscapeCode
  rw [ite_eq_right (by omega), ite_eq_right (by omega), ite_eq_right (by omega),
    ite_eq_right (by omega), ite_eq_right (by omega)]

def rsubSubmatchGroup (caps : List Int) (text : List Nat) (g : Nat) : List Nat :=
  match caps[2 * g]?, caps[2 * g + 1]? with
  | some start, some stop =>
      if 0 ≤ start ∧ start ≤ stop ∧ stop ≤ (text.length : Int) then
        (text.drop start.toNat).take (stop.toNat - start.toNat)
      else []
  | _, _ => []

def rsubSubmatchStrings (caps : List Int) (text : List Nat) : List (List Nat) :=
  (List.range (caps.length / 2)).map (fun g => rsubSubmatchGroup caps text g)

theorem rsubSubmatchStrings_spec (caps : List Int) (text : List Nat) :
    (rsubSubmatchStrings caps text).length = caps.length / 2 ∧
    (∀ piece ∈ rsubSubmatchStrings caps text, piece.length ≤ text.length) ∧
    (∀ (g : Nat) (s e : Int), caps[2 * g]? = some s →
      caps[2 * g + 1]? = some e → 0 ≤ s → s ≤ e →
      e ≤ (text.length : Int) →
      rsubSubmatchGroup caps text g =
        (text.drop s.toNat).take (e.toNat - s.toNat)) := by
  refine ⟨?_, ?_, ?_⟩
  · unfold rsubSubmatchStrings
    simp only [List.length_map, List.length_range]
  · intro piece hpiece
    unfold rsubSubmatchStrings at hpiece
    rw [List.mem_map] at hpiece
    rcases hpiece with ⟨g, hg, rfl⟩
    unfold rsubSubmatchGroup
    cases h1 : caps[2 * g]? with
    | none => simp
    | some start =>
        cases h2 : caps[2 * g + 1]? with
        | none => simp
        | some stop =>
            dsimp only
            by_cases hc : 0 ≤ start ∧ start ≤ stop ∧ stop ≤ (text.length : Int)
            · rw [ite_eq_left hc]
              have hstop : stop.toNat ≤ text.length := by omega
              have hstart : start.toNat ≤ stop.toNat := by omega
              have hdrop : (text.drop start.toNat).length ≤ text.length := by
                rw [List.length_drop]; omega
              have htake : ((text.drop start.toNat).take (stop.toNat - start.toNat)).length
                  ≤ (text.drop start.toNat).length := by
                rw [List.length_take]; exact Nat.min_le_right _ _
              omega
            · rw [ite_eq_right hc]
              simp
  · intro g s e hs he h0 hle hlen
    unfold rsubSubmatchGroup
    rw [hs, he]
    have hcond : 0 ≤ s ∧ s ≤ e ∧ e ≤ (text.length : Int) := ⟨h0, hle, hlen⟩
    exact ite_eq_left hcond

/-! ## 4. hashx (`stdlib/core/data/hashx.x`) -/

/-- 32-bit mask `HASHX_MASK32` (`hashx.x:13`). -/
def hxMask32 : Nat := 2 ^ 32 - 1

/-- `hashx_mul32` (`hashx.x:27`–`29`), modelled modulo 2^32. -/
def hxMul32 (a b : Nat) : Nat :=
  ((a &&& hxMask32) * (b &&& hxMask32)) &&& hxMask32

/-- `hashx_add32` (`hashx.x:31`–`33`). -/
def hxAdd32 (a b : Nat) : Nat := (a + b) &&& hxMask32

/-- `hashx_rotl32` (`hashx.x:40`–`43`). -/
def hxRotl32 (v c : Nat) : Nat :=
  let w := v &&& hxMask32
  ((w <<< c) ||| (w >>> (32 - c))) &&& hxMask32

/-- `hashx_rotr32` (`hashx.x:35`–`38`). -/
def hxRotr32 (v c : Nat) : Nat :=
  let w := v &&& hxMask32
  ((w >>> c) ||| (w <<< (32 - c))) &&& hxMask32

theorem hxMul32_eq_mod (a b : Nat) :
    hxMul32 a b = (a * b) % (2 ^ 32) := by
  unfold hxMul32 hxMask32
  rw [Nat.and_two_pow_sub_one_eq_mod a 32,
      Nat.and_two_pow_sub_one_eq_mod b 32,
      Nat.and_two_pow_sub_one_eq_mod ((a % 2 ^ 32) * (b % 2 ^ 32)) 32]
  exact (Nat.mul_mod a b (2 ^ 32)).symm

theorem hxAdd32_eq_mod (a b : Nat) :
    hxAdd32 a b = (a + b) % (2 ^ 32) := by
  unfold hxAdd32 hxMask32
  exact Nat.and_two_pow_sub_one_eq_mod (a + b) 32

theorem hxMul32_assoc (a b c : Nat) :
    hxMul32 (hxMul32 a b) c = hxMul32 a (hxMul32 b c) := by
  rw [hxMul32_eq_mod, hxMul32_eq_mod, hxMul32_eq_mod, hxMul32_eq_mod]
  have hL : (a * b % 2 ^ 32 * c) % 2 ^ 32 = (a * b * c) % 2 ^ 32 :=
    Nat.mod_mul_mod (a * b) c (2 ^ 32)
  have hR : (a * (b * c % 2 ^ 32)) % 2 ^ 32 = (a * b * c) % 2 ^ 32 := by
    rw [Nat.mul_mod a (b * c % 2 ^ 32) (2 ^ 32), Nat.mod_mod (b * c) (2 ^ 32),
      ← Nat.mul_mod a (b * c) (2 ^ 32)]
    rw [Nat.mul_assoc a b c]
  rw [hL, hR]

theorem hxAdd32_assoc (a b c : Nat) :
    hxAdd32 (hxAdd32 a b) c = hxAdd32 a (hxAdd32 b c) := by
  rw [hxAdd32_eq_mod, hxAdd32_eq_mod, hxAdd32_eq_mod, hxAdd32_eq_mod]
  have hL : ((a + b) % 2 ^ 32 + c) % 2 ^ 32 = (a + b + c) % 2 ^ 32 :=
    Nat.mod_add_mod (a + b) (2 ^ 32) c
  have hR : (a + (b + c) % 2 ^ 32) % 2 ^ 32 = (a + (b + c)) % 2 ^ 32 := by
    rw [Nat.add_comm a ((b + c) % 2 ^ 32), Nat.mod_add_mod (b + c) (2 ^ 32) a]
    have hcomm : b + c + a = a + (b + c) := by omega
    rw [hcomm]
  rw [hL, hR]
  have hassoc : a + b + c = a + (b + c) := by omega
  rw [hassoc]

theorem hxMul32_distrib_add (a b c : Nat) :
    hxMul32 (hxAdd32 a b) c = hxAdd32 (hxMul32 a c) (hxMul32 b c) := by
  rw [hxMul32_eq_mod, hxAdd32_eq_mod, hxMul32_eq_mod, hxMul32_eq_mod, hxAdd32_eq_mod]
  rw [Nat.mod_mul_mod (a + b) c (2 ^ 32), Nat.add_mul]
  exact Nat.add_mod (a * c) (b * c) (2 ^ 32)

theorem hxRotr32_eq_rotl32_comp (v c : Nat) (hc : c ≤ 32) :
    hxRotr32 v c = hxRotl32 v (32 - c) := by
  unfold hxRotr32 hxRotl32
  dsimp only
  have hsub : 32 - (32 - c) = c := by omega
  rw [hsub]
  rw [Nat.or_comm ((v &&& hxMask32) >>> c) ((v &&& hxMask32) <<< (32 - c))]

/-! ## 5. DES (`stdlib/ext/crypto/des.x`) -/

/-- `des_expansion_table` (`des.x:48`–`50`). -/
def desExpansionTable : List Nat := [31, 0, 1, 2, 3, 4, 3, 4, 5, 6, 7, 8, 7, 8, 9, 10, 11, 12, 11, 12, 13, 14, 15, 16, 15, 16, 17, 18, 19, 20, 19, 20, 21, 22, 23, 24, 23, 24, 25, 26, 27, 28, 27, 28, 29, 30, 31, 0]

/-- `des_p_table` (`des.x:52`–`54`). -/
def desPTable : List Nat := [15, 6, 19, 20, 28, 11, 27, 16, 0, 14, 22, 25, 4, 17, 30, 9, 1, 7, 23, 13, 31, 26, 2, 8, 18, 12, 29, 5, 21, 10, 3, 24]

/-- `des_pc1_table` (`des.x:56`–`58`). -/
def desPc1Table : List Nat := [56, 48, 40, 32, 24, 16, 8, 0, 57, 49, 41, 33, 25, 17, 9, 1, 58, 50, 42, 34, 26, 18, 10, 2, 59, 51, 43, 35, 62, 54, 46, 38, 30, 22, 14, 6, 61, 53, 45, 37, 29, 21, 13, 5, 60, 52, 44, 36, 28, 20, 12, 4, 27, 19, 11, 3]

/-- `des_pc2_table` (`des.x:60`–`62`). -/
def desPc2Table : List Nat := [13, 16, 10, 23, 0, 4, 2, 27, 14, 5, 20, 9, 22, 18, 11, 3, 25, 7, 15, 6, 26, 19, 12, 1, 40, 51, 30, 36, 46, 54, 29, 39, 50, 44, 32, 47, 43, 48, 38, 55, 33, 52, 45, 41, 49, 35, 28, 31]

/-- `des_sboxes` (`des.x:64`–`66`). -/
def desSboxes : List Nat := [14, 4, 13, 1, 2, 15, 11, 8, 3, 10, 6, 12, 5, 9, 0, 7, 0, 15, 7, 4, 14, 2, 13, 1, 10, 6, 12, 11, 9, 5, 3, 8, 4, 1, 14, 8, 13, 6, 2, 11, 15, 12, 9, 7, 3, 10, 5, 0, 15, 12, 8, 2, 4, 9, 1, 7, 5, 11, 3, 14, 10, 0, 6, 13, 15, 1, 8, 14, 6, 11, 3, 4, 9, 7, 2, 13, 12, 0, 5, 10, 3, 13, 4, 7, 15, 2, 8, 14, 12, 0, 1, 10, 6, 9, 11, 5, 0, 14, 7, 11, 10, 4, 13, 1, 5, 8, 12, 6, 9, 3, 2, 15, 13, 8, 10, 1, 3, 15, 4, 2, 11, 6, 7, 12, 0, 5, 14, 9, 10, 0, 9, 14, 6, 3, 15, 5, 1, 13, 12, 7, 11, 4, 2, 8, 13, 7, 0, 9, 3, 4, 6, 10, 2, 8, 5, 14, 12, 11, 15, 1, 13, 6, 4, 9, 8, 15, 3, 0, 11, 1, 2, 12, 5, 10, 14, 7, 1, 10, 13, 0, 6, 9, 8, 7, 4, 15, 14, 3, 11, 5, 2, 12, 7, 13, 14, 3, 0, 6, 9, 10, 1, 2, 8, 5, 11, 12, 4, 15, 13, 8, 11, 5, 6, 15, 0, 3, 4, 7, 2, 12, 1, 10, 14, 9, 10, 6, 9, 0, 12, 11, 7, 13, 15, 1, 3, 14, 5, 2, 8, 4, 3, 15, 0, 6, 10, 1, 13, 8, 9, 4, 5, 11, 12, 7, 2, 14, 2, 12, 4, 1, 7, 10, 11, 6, 8, 5, 3, 15, 13, 0, 14, 9, 14, 11, 2, 12, 4, 7, 13, 1, 5, 0, 15, 10, 3, 9, 8, 6, 4, 2, 1, 11, 10, 13, 7, 8, 15, 9, 12, 5, 6, 3, 0, 14, 11, 8, 12, 7, 1, 14, 2, 13, 6, 15, 0, 9, 10, 4, 5, 3, 12, 1, 10, 15, 9, 2, 6, 8, 0, 13, 3, 4, 14, 7, 5, 11, 10, 15, 4, 2, 7, 12, 9, 5, 6, 1, 13, 14, 0, 11, 3, 8, 9, 14, 15, 5, 2, 8, 12, 3, 7, 0, 4, 10, 1, 13, 11, 6, 4, 3, 2, 12, 9, 5, 15, 10, 11, 14, 1, 7, 6, 0, 8, 13, 4, 11, 2, 14, 15, 0, 8, 13, 3, 12, 9, 7, 5, 10, 6, 1, 13, 0, 11, 7, 4, 9, 1, 10, 14, 3, 5, 12, 2, 15, 8, 6, 1, 4, 11, 13, 12, 3, 7, 14, 10, 15, 6, 8, 0, 5, 9, 2, 6, 11, 13, 8, 1, 4, 10, 7, 9, 5, 0, 15, 14, 2, 3, 12, 13, 2, 8, 4, 6, 15, 11, 1, 10, 9, 3, 14, 5, 0, 12, 7, 1, 15, 13, 8, 10, 3, 7, 4, 12, 5, 6, 11, 0, 14, 9, 2, 7, 11, 4, 1, 9, 12, 14, 2, 0, 6, 10, 13, 15, 3, 5, 8, 2, 1, 14, 7, 4, 10, 8, 13, 15, 12, 9, 0, 3, 5, 6, 11]

/-- `des_shifts` (`des.x:68`–`70`). -/
def desShifts : List Nat := [1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1]

theorem desPermutationTable_domains :
    (∀ i < 48, desExpansionTable.getD i 0 < 32) ∧
    (∀ i < 32, desPTable.getD i 0 < 32) ∧
    (∀ i < 56, desPc1Table.getD i 0 < 64) ∧
    (∀ i < 48, desPc2Table.getD i 0 < 56) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · have hall : (List.range 48).all
        (fun i => decide (desExpansionTable.getD i 0 < 32)) = true := by
      decide
    intro i hi
    exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))
  · have hall : (List.range 32).all
        (fun i => decide (desPTable.getD i 0 < 32)) = true := by
      decide
    intro i hi
    exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))
  · have hall : (List.range 56).all
        (fun i => decide (desPc1Table.getD i 0 < 64)) = true := by
      decide
    intro i hi
    exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))
  · have hall : (List.range 48).all
        (fun i => decide (desPc2Table.getD i 0 < 56)) = true := by
      decide
    intro i hi
    exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))

theorem desSboxes_lt_16 : ∀ x ∈ desSboxes, x < 16 := by
  have hall : desSboxes.all (fun x => decide (x < 16)) = true := by decide
  intro x hx
  exact of_decide_eq_true (List.all_eq_true.mp hall x hx)

/-- S-box lookup index from 6-bit chunks (`des.x:210`–`214`). -/
def desSBoxIndex (mixed : List Nat) (box : Nat) : Nat :=
  let off := box * 6
  let row := mixed.getD off 0 * 2 + mixed.getD (off + 5) 0
  let col := mixed.getD (off + 1) 0 * 8 + mixed.getD (off + 2) 0 * 4 +
    mixed.getD (off + 3) 0 * 2 + mixed.getD (off + 4) 0
  box * 64 + row * 16 + col

theorem desSboxIndex_lt (mixed : List Nat) (box : Nat)
    (hbox : box < 8) (hbits : ∀ b ∈ mixed, b < 2) :
    desSBoxIndex mixed box < 512 := by
  have hD : ∀ i, mixed.getD i 0 ≤ 1 := by
    intro i
    by_cases hi : i < mixed.length
    · rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hi]
      have h := hbits _ (List.getElem_mem hi)
      rw [Option.getD_some]
      omega
    · rw [List.getD_eq_getElem?_getD, List.getElem?_eq_none (by omega)]
      simp
  have h0 := hD (box * 6)
  have h1 := hD (box * 6 + 5)
  have h2 := hD (box * 6 + 1)
  have h3 := hD (box * 6 + 2)
  have h4 := hD (box * 6 + 3)
  have h5 := hD (box * 6 + 4)
  unfold desSBoxIndex
  dsimp only
  omega

/-- `des_rotate_left` (`des.x:113`–`122`). -/
def desRotateLeft (bits : List Nat) (count : Nat) : List Nat :=
  (List.range bits.length).map (fun i => bits.getD ((i + count) % bits.length) 0)

theorem desRotateLeft_spec (bits : List Nat) (count : Nat) :
    (desRotateLeft bits count).length = bits.length ∧
    (∀ i, i < bits.length →
      (desRotateLeft bits count).getD i 0 =
        bits.getD ((i + count) % bits.length) 0) := by
  constructor
  · simp [desRotateLeft]
  · intro i hi
    unfold desRotateLeft
    rw [List.getD_eq_getElem?_getD]
    have hmap : i < ((List.range bits.length).map
        (fun i => bits.getD ((i + count) % bits.length) 0)).length := by
      simp [hi]
    rw [List.getElem?_eq_getElem hmap, Option.getD_some]
    rw [List.getElem_map]
    rw [List.getElem_range]

theorem desRotateLeft_comp (bits : List Nat) (c1 c2 : Nat) :
    desRotateLeft (desRotateLeft bits c1) c2 = desRotateLeft bits (c1 + c2) := by
  have hlen1 : (desRotateLeft bits c1).length = bits.length :=
    (desRotateLeft_spec bits c1).1
  have hlen2 : (desRotateLeft (desRotateLeft bits c1) c2).length = bits.length := by
    rw [(desRotateLeft_spec (desRotateLeft bits c1) c2).1, hlen1]
  have hlen3 : (desRotateLeft bits (c1 + c2)).length = bits.length :=
    (desRotateLeft_spec bits (c1 + c2)).1
  apply List.ext_getElem
  · rw [hlen2, hlen3]
  · intro j hj1 hj2
    have hj : j < bits.length := by rw [← hlen3]; exact hj2
    have hjInner : j < (desRotateLeft bits c1).length := by rw [hlen1]; exact hj
    have hgdL : (desRotateLeft (desRotateLeft bits c1) c2)[j] =
        (desRotateLeft (desRotateLeft bits c1) c2).getD j 0 := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj1, Option.getD_some]
    have hgdR : (desRotateLeft bits (c1 + c2))[j] =
        (desRotateLeft bits (c1 + c2)).getD j 0 := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj2, Option.getD_some]
    rw [hgdL, hgdR]
    rw [(desRotateLeft_spec (desRotateLeft bits c1) c2).2 j hjInner]
    rw [hlen1]
    have hk : (j + c2) % bits.length < bits.length := Nat.mod_lt _ (by omega)
    rw [(desRotateLeft_spec bits c1).2 ((j + c2) % bits.length) hk]
    have hidx : ((j + c2) % bits.length + c1) % bits.length =
        (j + (c1 + c2)) % bits.length := by
      rw [Nat.mod_add_mod (j + c2) bits.length c1]
      have hcomm : j + c2 + c1 = j + (c1 + c2) := by omega
      rw [hcomm]
    rw [hidx, (desRotateLeft_spec bits (c1 + c2)).2 j hj]

/-- Sum of DES key-schedule rotation amounts. -/
def desShiftSum (shifts : List Nat) : Nat :=
  shifts.foldl (fun a s => a + s) 0

/-- Sequential DES key-schedule half rotation fold. -/
def desRotateFold (shifts : List Nat) (bits : List Nat) : List Nat :=
  shifts.foldl (fun b s => desRotateLeft b s) bits

theorem desKeySchedule_roundtrip (bits : List Nat) (hlen : bits.length = 28) :
    desRotateFold desShifts bits = bits := by
  have hsum_gen : ∀ (ts : List Nat) (a : Nat),
      ts.foldl (fun a s => a + s) a = a + desShiftSum ts := by
    intro ts
    induction ts with
    | nil => intro a; simp [desShiftSum]
    | cons t ts ih =>
        intro a
        simp only [List.foldl_cons]
        rw [ih (a + t)]
        have hcons : desShiftSum (t :: ts) = t + desShiftSum ts := by
          calc
            desShiftSum (t :: ts) = List.foldl (fun a s => a + s) (0 + t) ts := rfl
            _ = List.foldl (fun a s => a + s) t ts := by
              rw [show (0 + t) = t by omega]
            _ = t + desShiftSum ts := ih t
        rw [hcons]
        omega
  have haux : ∀ (shifts : List Nat) (count : Nat),
      shifts.foldl (fun b s => desRotateLeft b s) (desRotateLeft bits count) =
        desRotateLeft bits (count + desShiftSum shifts) := by
    intro shifts
    induction shifts with
    | nil =>
        intro count
        simp only [List.foldl_nil, desShiftSum]
        have : count + 0 = count := by omega
        rw [this]
    | cons s ss ih =>
        intro count
        rw [List.foldl_cons]
        have hcomp := desRotateLeft_comp bits count s
        rw [hcomp]
        rw [ih (count + s)]
        have hs : desShiftSum (s :: ss) = s + desShiftSum ss := by
          unfold desShiftSum
          simp only [List.foldl_cons]
          have h := hsum_gen ss s
          have h0 : (0 + s) = s := by omega
          rw [h0]
          exact h
        rw [hs]
        have hcomm : (count + s) + desShiftSum ss =
            count + (s + desShiftSum ss) := by omega
        rw [hcomm]
  have hrot : ∀ count, count % 28 = 0 → desRotateLeft bits count = bits := by
    intro count hcount
    apply List.ext_getElem
    · exact (desRotateLeft_spec bits count).1
    · intro j hj1 hj2
      have hj : j < bits.length := by omega
      have hgdL : (desRotateLeft bits count)[j] =
          (desRotateLeft bits count).getD j 0 := by
        rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj1, Option.getD_some]
      have hgdR : bits[j] = bits.getD j 0 := by
        rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj2, Option.getD_some]
      rw [hgdL, hgdR, (desRotateLeft_spec bits count).2 j hj]
      have hidx : (j + count) % bits.length = j := by
        rw [hlen]
        have h1 := Nat.add_mod j count 28
        rw [hcount, Nat.add_zero, Nat.mod_mod] at h1
        have h2 : j % 28 = j := Nat.mod_eq_of_lt (by omega)
        rw [h1, h2]
      rw [hidx]
  unfold desRotateFold
  have haux0 := haux desShifts 0
  have hsum : desShiftSum desShifts = 28 := by decide
  rw [hsum] at haux0
  have hzero : desRotateLeft bits 0 = bits := hrot 0 (by decide)
  rw [hzero] at haux0
  rw [haux0]
  exact hrot 28 (by decide)

/-! ## 6. Ed25519 scalar codec and point formula (`stdlib/ext/crypto/ed25519.x`) -/

/-- Field prime `p = 2^255 - 19` (`ed25519.x:119`–`121`). -/
def edP : Nat := 2 ^ 255 - 19

/-- Group order `l` (`ed25519.x:122`). -/
def edL : Nat :=
  7237005577332262213973186563042994240857116359379907606001950938285454250989

theorem ed25519_constants_spec :
    edP % 8 = 5 ∧ (2 ^ 252 < edL ∧ edL < 2 ^ 253) ∧
    (edP - 1) / 4 = 2 ^ 253 - 5 := by
  refine ⟨by decide, ?_, by decide⟩
  constructor <;> decide

/-- Little-endian value fold matching `ed25519_le_to_big` (`ed25519.x:52`–`62`). -/
def edLeVal : List Nat → Nat
  | [] => 0
  | b :: rest => (b &&& 255) + 256 * edLeVal rest

/-- Little-endian serialization matching `ed25519_big_to_le` (`ed25519.x:64`–`76`). -/
def edNatToLeAux : Nat → Nat → List Nat
  | 0, _ => []
  | n + 1, v => (v % 256) :: edNatToLeAux n (v / 256)

theorem edLeVal_natToLe (v n : Nat) :
    edLeVal (edNatToLeAux n v) = v % 256 ^ n := by
  induction n generalizing v with
  | zero =>
      simp only [edNatToLeAux, edLeVal, Nat.pow_zero]
      exact (Nat.mod_one v).symm
  | succ n ih =>
      have hband : (v % 256) &&& 255 = v % 256 := by
        rw [show (255 : Nat) = 2 ^ 8 - 1 by decide,
          Nat.and_two_pow_sub_one_eq_mod]
        exact Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
      show ((v % 256) &&& 255) + 256 * edLeVal (edNatToLeAux n (v / 256)) =
        v % 256 ^ (n + 1)
      rw [hband, ih (v / 256)]
      let N := 256 ^ n
      let q := v / 256
      let r := v % 256
      have hr : r < 256 := Nat.mod_lt _ (by decide)
      have hdm : 256 * q + r = v := Nat.div_add_mod v 256
      have hNpos : 0 < N := by
        dsimp [N]
        exact Nat.pow_pos (by decide)
      have hqmod : q % N < N := Nat.mod_lt _ hNpos
      have hbound : r + 256 * (q % N) < 256 * N := by omega
      have hqv : N * (q / N) + q % N = q := Nat.div_add_mod q N
      have hstep : 256 * q + r = 256 * (N * (q / N) + q % N) + r :=
        congrArg (fun x => 256 * x + r) hqv.symm
      have hv_eq : v = (256 * (q % N) + r) + (256 * N) * (q / N) := by
        calc
          v = 256 * q + r := hdm.symm
          _ = 256 * (N * (q / N) + q % N) + r := hstep
          _ = (256 * (q % N) + r) + (256 * N) * (q / N) := by
            rw [Nat.mul_add, ← Nat.mul_assoc 256 N (q / N)]
            omega
      have hpow : 256 ^ (n + 1) = 256 * N := by
        dsimp [N]
        rw [Nat.pow_succ, Nat.mul_comm]
      rw [hpow]
      calc
        r + 256 * (q % N) = (r + 256 * (q % N)) % (256 * N) :=
          (Nat.mod_eq_of_lt hbound).symm
        _ = v % (256 * N) := by
          rw [hv_eq, Nat.add_mul_mod_self_left]
          have hcomm : 256 * (q % N) + r = r + 256 * (q % N) := by omega
          rw [hcomm]

theorem edNatToLeAux_leVal (bs : List Nat)
    (hb : ∀ b ∈ bs, b < 256) :
    edNatToLeAux bs.length (edLeVal bs) = bs := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      have hb0 : b < 256 := hb b (by simp)
      have hrest : ∀ x ∈ rest, x < 256 := by
        intro x hx; exact hb x (by simp [hx])
      have hband : b &&& 255 = b := by
        rw [show (255 : Nat) = 2 ^ 8 - 1 by decide,
          Nat.and_two_pow_sub_one_eq_mod]
        exact Nat.mod_eq_of_lt hb0
      have hval : edLeVal (b :: rest) = b + 256 * edLeVal rest := by
        simp only [edLeVal, hband]
      have hdiv : edLeVal (b :: rest) / 256 = edLeVal rest := by
        rw [hval, Nat.add_mul_div_left b (edLeVal rest) (by decide)]
        rw [Nat.div_eq_of_lt hb0]
        omega
      have hmod : edLeVal (b :: rest) % 256 = b := by
        rw [hval, Nat.add_mul_mod_self_left]
        exact Nat.mod_eq_of_lt hb0
      show (edLeVal (b :: rest) % 256) ::
        edNatToLeAux rest.length (edLeVal (b :: rest) / 256) = b :: rest
      rw [hmod, hdiv]
      exact congrArg (List.cons b) (ih hrest)

structure EdPointM where
  x : Nat
  y : Nat
  z : Nat
  t : Nat

def edMulM (p x y : Nat) : Nat := (x * y) % p
def edAddM (p x y : Nat) : Nat := (x + y) % p
def edSubM (p x y : Nat) : Nat := (x + p - y) % p

/-- Extended-coordinate addition (`ed25519.x:152`–`167`), modulo `p`. -/
def edAddPointM (p d2 : Nat) (P Q : EdPointM) : EdPointM :=
  let a := edMulM p (edSubM p P.y P.x) (edSubM p Q.y Q.x)
  let b := edMulM p (edAddM p P.y P.x) (edAddM p Q.y Q.x)
  let c := edMulM p d2 (edMulM p P.t Q.t)
  let dd := edMulM p 2 (edMulM p P.z Q.z)
  let e := edSubM p b a
  let f := edSubM p dd c
  let g := edAddM p dd c
  let h := edAddM p b a
  { x := edMulM p e f
    y := edMulM p g h
    t := edMulM p e h
    z := edMulM p f g }

theorem edAddPointM_comm (p d2 : Nat) (P Q : EdPointM) :
    edAddPointM p d2 P Q = edAddPointM p d2 Q P := by
  unfold edAddPointM edMulM edAddM edSubM
  dsimp only
  simp only [Nat.mul_comm]

/-! ## 7. X25519 field helpers and clamping (`stdlib/ext/crypto/x25519.x`) -/

/-- Per-byte RFC 7748 clamping (`x25519.x:236`–`241`). -/
def xClampByte (i b : Nat) : Nat :=
  let v := b &&& 255
  if i = 0 then v &&& 248
  else if i = 31 then (v &&& 127) ||| 64
  else v

theorem xClampByte_spec (i b : Nat) :
    xClampByte i b < 256 ∧
    xClampByte i (xClampByte i b) = xClampByte i b := by
  have hle255 : ∀ (i b : Nat), xClampByte i b < 256 := by
    intro i b
    unfold xClampByte
    dsimp only
    by_cases h0 : i = 0
    · rw [ite_eq_left h0]
      have := Nat.and_le_right (n := b &&& 255) (m := 248)
      omega
    · rw [ite_eq_right h0]
      by_cases h31 : i = 31
      · rw [ite_eq_left h31]
        have h1 : (b &&& 255 &&& 127) < 128 := by
          have : b &&& 255 &&& 127 ≤ 127 := Nat.and_le_right
          omega
        have h2 : (64 : Nat) < 128 := by decide
        have hp : (2 : Nat) ^ 7 = 128 := by decide
        have h1' : (b &&& 255 &&& 127) < 2 ^ 7 := by rw [hp]; exact h1
        have h2' : (64 : Nat) < 2 ^ 7 := by rw [hp]; exact h2
        have hor := Nat.or_lt_two_pow h1' h2'
        rw [hp] at hor
        omega
      · rw [ite_eq_right h31]
        have := Nat.and_le_right (n := b) (m := 255)
        omega
  refine ⟨hle255 i b, ?_⟩
  have hAnd255 : ∀ x : Nat, x < 256 → x &&& 255 = x := by
    intro x hx
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide,
      Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_eq_of_lt hx
  unfold xClampByte
  dsimp only
  by_cases h0 : i = 0
  · rw [ite_eq_left h0]
    rw [ite_eq_left h0]
    have hle : ((b &&& 255) &&& 248) < 256 := by
      have := Nat.and_le_right (n := b &&& 255) (m := 248); omega
    rw [hAnd255 _ hle]
    rw [Nat.and_assoc, show (248 : Nat) &&& 248 = 248 from by decide]
  · rw [ite_eq_right h0]
    rw [ite_eq_right h0]
    by_cases h31 : i = 31
    · rw [ite_eq_left h31]
      rw [ite_eq_left h31]
      have hle : (((b &&& 255) &&& 127) ||| 64) < 256 := hle255 31 b
      rw [hAnd255 _ hle]
      rw [Nat.and_or_distrib_right, Nat.and_assoc,
        show (127 : Nat) &&& 127 = 127 from by decide,
        show (64 : Nat) &&& 127 = 64 from by decide]
      rw [Nat.or_assoc, show (64 : Nat) ||| 64 = 64 from by decide]
    · rw [ite_eq_right h31]
      rw [ite_eq_right h31]
      have hle : (b &&& 255) < 256 := by
        have := Nat.and_le_right (n := b) (m := 255); omega
      rw [hAnd255 _ hle]

/-- Applying clamping bytewise to a 32-byte scalar. -/
def xClampList (bs : List Nat) : List Nat :=
  (List.range bs.length).map (fun i => xClampByte i (bs.getD i 0))

theorem xClampList_idempotent (bs : List Nat) :
    xClampList (xClampList bs) = xClampList bs := by
  unfold xClampList
  rw [List.length_map, List.length_range]
  apply List.ext_getElem
  · simp
  · intro j hj1 hj2
    rw [List.getElem_map, List.getElem_map]
    have hlen : (List.range bs.length).length = bs.length := by simp
    have hj : j < bs.length := by
      have h2 := hj2
      rw [List.length_map, hlen] at h2
      exact h2
    have hjrange : j < (List.range bs.length).length := by
      rw [hlen]; exact hj
    rw [List.getElem_range hjrange]
    have hjlen : j < ((List.range bs.length).map
        (fun i => xClampByte i (bs.getD i 0))).length := by
      simp [hj]
    have hgd : ((List.range bs.length).map
          (fun i => xClampByte i (bs.getD i 0))).getD j 0 =
        ((List.range bs.length).map
          (fun i => xClampByte i (bs.getD i 0)))[j] := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hjlen,
        Option.getD_some]
    rw [hgd, List.getElem_map, List.getElem_range hjrange]
    exact (xClampByte_spec j (bs.getD j 0)).2

/-- Source prime limbs `p = [65517, 65535 × 14, 32767]` (`x25519.x:22`–`32`). -/
def x25519FePList : List Nat :=
  [65517] ++ List.replicate 14 65535 ++ [32767]

/-- Little-endian limb value `sum x_i * 65536^i`. -/
def x25519LimbsVal : List Nat → Nat
  | [] => 0
  | x :: xs => x + 65536 * x25519LimbsVal xs

theorem x25519FePList_spec :
    x25519FePList.length = 16 ∧
    x25519LimbsVal x25519FePList = 2 ^ 255 - 19 := by
  constructor
  · simp [x25519FePList]
  · decide

/-- One borrow-propagating limb subtraction (`x25519.x:137`–`154`). -/
def x25519SubLimb (pi ai borrow : Nat) : Nat × Nat :=
  if ai + borrow ≤ pi then (pi - ai - borrow, 0)
  else (pi + 65536 - ai - borrow, 1)

def x25519NegBorrowAux : List Nat → List Nat → Nat → List Nat × Nat
  | [], _, b => ([], b)
  | _, [], b => ([], b)
  | p :: ps, a :: as, b =>
      let s := x25519SubLimb p a b
      let rest := x25519NegBorrowAux ps as s.2
      (s.1 :: rest.1, rest.2)

theorem x25519NegBorrowAux_spec (p a : List Nat)
    (hlen : p.length = a.length)
    (hle : ∀ i, i < p.length → a.getD i 0 ≤ p.getD i 0) :
    (x25519NegBorrowAux p a 0).2 = 0 ∧
    x25519LimbsVal (x25519NegBorrowAux p a 0).1 + x25519LimbsVal a =
      x25519LimbsVal p := by
  induction p generalizing a with
  | nil =>
      cases a with
      | nil => simp [x25519NegBorrowAux, x25519LimbsVal]
      | cons _ _ => simp at hlen
  | cons p0 ps ih =>
      cases a with
      | nil => simp at hlen
      | cons a0 as =>
          have hle0 : a0 ≤ p0 := by
            have h := hle 0 (by simp)
            simpa using h
          have hlen' : ps.length = as.length := by simpa using hlen
          have hle' : ∀ i, i < ps.length → as.getD i 0 ≤ ps.getD i 0 := by
            intro i hi
            have h := hle (i + 1) (by simp; omega)
            simpa using h
          have hrec := ih as hlen' hle'
          have hsub : x25519SubLimb p0 a0 0 = (p0 - a0, 0) := by
            unfold x25519SubLimb
            have hc : a0 + 0 ≤ p0 := by omega
            rw [ite_eq_left hc]
            simp
          simp only [x25519NegBorrowAux, hsub]
          constructor
          · exact hrec.1
          · rw [x25519LimbsVal, x25519LimbsVal, x25519LimbsVal]
            rw [← hrec.2, Nat.mul_add]
            omega

/-- Exponent bits used by `x25519_fe_inv` (`x25519.x:209`–`220`). -/
def x25519InvExpBits : List Nat :=
  (List.range 255).filter (fun i => decide (i ≠ 2 ∧ i ≠ 4))

def x25519InvExponent : Nat :=
  x25519InvExpBits.foldl (fun acc i => acc + 2 ^ i) 0

theorem x25519InvExponent_spec :
    x25519InvExpBits.length = 253 ∧ x25519InvExponent = 2 ^ 255 - 21 := by
  constructor <;> decide

/-! ## 8. cipherx constructor gates and error contracts (`stdlib/ext/crypto/cipherx.x`) -/

structure CxErrorM where
  kind : String
  message : String

def cxIvError : CxErrorM :=
  { kind := "invalid_input", message := "cipher: invalid IV length" }

def cxNotFullBlocksError : CxErrorM :=
  { kind := "invalid_input", message := "cipher: input not full blocks" }

def cxClosedWriterError : CxErrorM :=
  { kind := "invalid_input", message := "cipher: write on closed writer" }

structure CxModeM where
  block : Nat
  iv : List Nat
  decrypt : Bool

structure CxStreamM where
  block : Nat
  counter : List Nat
  keyStream : List Nat
  position : Nat

/-- `cipherx_new_cbc_block_mode` (`cipherx.x:38`–`43`). -/
def cipherxCbcNewModeM (block : Nat) (iv : List Nat) (decrypt : Bool) :
    Option CxModeM :=
  if iv.length = 16 then some { block := block, iv := iv, decrypt := decrypt }
  else none

/-- `cipherx_new_ctr_stream` (`cipherx.x:95`–`101`). -/
def cipherxCtrNewStreamM (block : Nat) (iv : List Nat) : Option CxStreamM :=
  if iv.length = 16 then
    some { block := block, counter := iv, keyStream := [], position := 0 }
  else none

/-- Full-block length gate of `cipherx_block_mode_crypt_blocks` (`cipherx.x:59`–`63`). -/
def cipherxCbcBlockGateM (src : List Nat) : Option (List Nat) :=
  if src.length % 16 = 0 then some src else none

theorem cipherxModeConstructors_spec (block : Nat) (iv : List Nat)
    (decrypt : Bool) :
    (iv.length = 16 →
      cipherxCbcNewModeM block iv decrypt =
        some { block := block, iv := iv, decrypt := decrypt }) ∧
    (iv.length ≠ 16 → cipherxCbcNewModeM block iv decrypt = none) ∧
    (iv.length = 16 →
      cipherxCtrNewStreamM block iv =
        some { block := block, counter := iv, keyStream := [], position := 0 }) ∧
    (iv.length ≠ 16 → cipherxCtrNewStreamM block iv = none) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold cipherxCbcNewModeM
    rw [ite_eq_left h]
  · intro h
    unfold cipherxCbcNewModeM
    rw [ite_eq_right h]
  · intro h
    unfold cipherxCtrNewStreamM
    rw [ite_eq_left h]
  · intro h
    unfold cipherxCtrNewStreamM
    rw [ite_eq_right h]

theorem cipherxErrorMessages_spec :
    cxIvError.kind = "invalid_input" ∧
    cxIvError.message = "cipher: invalid IV length" ∧
    cxNotFullBlocksError.kind = "invalid_input" ∧
    cxNotFullBlocksError.message = "cipher: input not full blocks" ∧
    cxClosedWriterError.kind = "invalid_input" ∧
    cxClosedWriterError.message = "cipher: write on closed writer" := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem cipherxCbcBlockGate_spec (src : List Nat) :
    (src.length % 16 = 0 → cipherxCbcBlockGateM src = some src) ∧
    (src.length % 16 ≠ 0 → cipherxCbcBlockGateM src = none) := by
  constructor
  · intro h
    unfold cipherxCbcBlockGateM
    rw [ite_eq_left h]
  · intro h
    unfold cipherxCbcBlockGateM
    rw [ite_eq_right h]

structure CxWriterM where
  closed : Bool
  err : Option CxErrorM

/-- Closed-writer gate of `cipherx_stream_writer_write` (`cipherx.x:143`–`148`). -/
def cipherxWriterWriteGateM (w : CxWriterM) (okResult : Option Nat) :
    CxWriterM × Option Nat :=
  if w.closed then
    ({ w with err := some cxClosedWriterError }, none)
  else (w, okResult)

theorem cipherxWriterWriteGate_spec (w : CxWriterM) (okResult : Option Nat) :
    (w.closed = true →
      (cipherxWriterWriteGateM w okResult).1.err = some cxClosedWriterError ∧
      (cipherxWriterWriteGateM w okResult).2 = none) ∧
    (w.closed = false → cipherxWriterWriteGateM w okResult = (w, okResult)) := by
  constructor
  · intro h
    unfold cipherxWriterWriteGateM
    rw [ite_eq_left h]
    exact ⟨rfl, rfl⟩
  · intro h
    unfold cipherxWriterWriteGateM
    have hcond : ¬ w.closed = true := by rw [h]; decide
    rw [ite_eq_right hcond]

end XDesign.Stdlib.CryptoCoreMore
