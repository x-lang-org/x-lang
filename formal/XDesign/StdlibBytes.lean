/-
  XDesign.Stdlib.Bytes
  --------------------
  Lean model and proofs for the core of the X standard library module
  `stdlib/core/data/bytes.x` (module `bytes`), the mutable byte buffer that
  is part of the stage0 compiler closure (`bytes`, 12 `bytes_*` runtime
  primitives, 62 call sites).

  Model conventions
  * `Buf` is `(data : List Nat, cap : Nat)`.  The C runtime stores `len`,
    `cap` and a NUL-terminated array; `data` lists exactly the `len` live
    bytes (the trailing NUL is not a live byte).
  * `Inv b` is the buffer invariant `data.length ≤ cap` and every live byte
    is `< 256`.
  * Mutating primitives (`bytes_set`, append, slice, clear, truncate, fill,
    ...) are modelled as functions returning the updated `Buf` (or `Option`
    when the runtime would panic on an invalid index/value).
  * String bytes are `List Nat`; `bfromString` normalises each byte modulo
    256 (matching `unsigned char` storage), so it is the identity on bytes
    already in `0..255`.
  * `matchPrefix`/`matchAt`/`findSub` mirror the nested-loop `bytes_find`;
    `bappendChar` mirrors `bytes_append_char` UTF-8 encoding.  Panic / exit /
    FFI / GC and the runtime `XBuilder` allocation policy are not modelled;
    capacity is abstracted as the `max` growth needed for the invariant.
-/

import XDesign.StdlibErrors

namespace XDesign.Stdlib.Bytes

/-- Byte value predicate (0..255). -/
def IsByte (v : Nat) : Prop := v < 256

/-- Mutable byte buffer model (`Bytes`). -/
structure Buf where
  data : List Nat
  cap : Nat
  deriving Repr, DecidableEq

/-- Buffer invariant: logical length fits capacity and every byte is valid. -/
def Inv (b : Buf) : Prop :=
  b.data.length ≤ b.cap ∧ ∀ x ∈ b.data, x < 256

theorem inv_length_le_cap (b : Buf) (h : Inv b) : b.data.length ≤ b.cap := h.1

theorem inv_byte_lt (b : Buf) (h : Inv b) {x : Nat} (hx : x ∈ b.data) : x < 256 :=
  h.2 x hx

theorem inv_nil (cap : Nat) : Inv { data := [], cap := cap } := by
  constructor <;> simp

/-- `bytes_new(capacity)`: empty buffer with the given capacity. -/
def bnew (cap : Nat) : Buf := { data := [], cap := cap }

theorem bnew_inv (cap : Nat) : Inv (bnew cap) := inv_nil cap

theorem bnew_length (cap : Nat) : (bnew cap).data.length = 0 := rfl

theorem bnew_cap (cap : Nat) : (bnew cap).cap = cap := rfl

/-- `bytes_from_string(text)`: copy string bytes into a fresh buffer. -/
def bfromString (s : List Nat) : Buf :=
  { data := s.map (fun x => x % 256), cap := s.length }

theorem bfromString_length (s : List Nat) : (bfromString s).data.length = s.length := by
  simp [bfromString]

theorem bfromString_inv (s : List Nat) : Inv (bfromString s) := by
  constructor
  · simp [bfromString]
  · intro x hx
    simp [bfromString] at hx
    rcases hx with ⟨y, _, rfl⟩
    exact Nat.mod_lt _ (by decide)

theorem map_mod256_eq_self : ∀ (s : List Nat),
    (∀ x ∈ s, x < 256) → s.map (fun x => x % 256) = s
  | [], _ => rfl
  | x :: xs, h => by
      have hx : x < 256 := h x (by simp)
      have hxs : ∀ y ∈ xs, y < 256 := fun y hy => h y (by simp [hy])
      simp [Nat.mod_eq_of_lt hx, map_mod256_eq_self xs hxs]

theorem bfromString_exact (s : List Nat) (hs : ∀ x ∈ s, x < 256) :
    (bfromString s).data = s := by
  simp [bfromString, map_mod256_eq_self s hs]

/-- `bytes_length(data)`. -/
def blen (b : Buf) : Nat := b.data.length

theorem blen_eq_length (b : Buf) : blen b = b.data.length := rfl

theorem blen_le_cap (b : Buf) (h : Inv b) : blen b ≤ b.cap := h.1

/-- `bytes_is_empty(data)`. -/
def bisEmpty (b : Buf) : Bool := decide (b.data.length = 0)

theorem bisEmpty_eq_true_iff (b : Buf) : bisEmpty b = true ↔ b.data = [] := by
  simp [bisEmpty, List.length_eq_zero_iff]

theorem bisEmpty_eq_false_iff (b : Buf) : bisEmpty b = false ↔ b.data ≠ [] := by
  simp [bisEmpty, List.length_eq_zero_iff]

/-- `bytes_get(data, index)` for a natural index. -/
def bget? (b : Buf) (i : Nat) : Option Nat := b.data[i]?

theorem bget?_eq_some (b : Buf) {i : Nat} (h : i < b.data.length) :
    bget? b i = some (b.data[i]'h) := by
  simp [bget?, List.getElem?_eq_getElem h]

theorem bget?_eq_none (b : Buf) {i : Nat} (h : b.data.length ≤ i) :
    bget? b i = none := by
  simp [bget?, List.getElem?_eq_none h]

theorem bget?_some_lt (b : Buf) (h : Inv b) {i v : Nat} (hv : bget? b i = some v) :
    v < 256 := by
  have hsome : b.data[i]? = some v := hv
  rcases List.getElem?_eq_some_iff.1 hsome with ⟨hlt, hget⟩
  have hmem : v ∈ b.data := List.mem_iff_getElem.2 ⟨i, hlt, hget⟩
  exact h.2 v hmem

theorem bget?_none_iff (b : Buf) (i : Nat) : bget? b i = none ↔ b.data.length ≤ i := by
  simpa [bget?] using (List.getElem?_eq_none_iff (l := b.data) (i := i))

/-- Structural list update (used by `bytes_set`). -/
def setAt : List Nat → Nat → Nat → List Nat
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: setAt xs i v

theorem setAt_length : ∀ (l : List Nat) (i v : Nat), (setAt l i v).length = l.length
  | [], _, _ => rfl
  | _ :: _, 0, _ => rfl
  | _ :: xs, i + 1, v => by
      simp [setAt, setAt_length xs i v]

theorem setAt_nil (i v : Nat) : setAt [] i v = [] := by cases i <;> rfl

theorem setAt_zero (a : Nat) (xs : List Nat) (v : Nat) :
    setAt (a :: xs) 0 v = v :: xs := rfl

theorem setAt_succ (a : Nat) (xs : List Nat) (i v : Nat) :
    setAt (a :: xs) (i + 1) v = a :: setAt xs i v := rfl

theorem mem_setAt_of_mem : ∀ (l : List Nat) (i v x : Nat),
    x ∈ setAt l i v → x = v ∨ x ∈ l
  | [], _, _, _, hx => by simp [setAt_nil] at hx
  | a :: xs, 0, v, x, hx => by
      rw [setAt_zero] at hx
      simp only [List.mem_cons] at hx
      rcases hx with rfl | hmem
      · exact Or.inl rfl
      · exact Or.inr (by simp [hmem])
  | a :: xs, i + 1, v, x, hx => by
      rw [setAt_succ] at hx
      simp only [List.mem_cons] at hx
      rcases hx with rfl | hmem
      · exact Or.inr (by simp)
      · rcases mem_setAt_of_mem xs i v x hmem with rfl | hxs
        · exact Or.inl rfl
        · exact Or.inr (by simp [hxs])

theorem setAt_get?_self : ∀ (l : List Nat) (i v : Nat),
    i < l.length → (setAt l i v)[i]? = some v
  | [], _, _, h => by simp at h
  | a :: xs, 0, v, _ => by
      show (setAt (a :: xs) 0 v)[0]? = some v
      rw [setAt_zero]
      simp
  | a :: xs, i + 1, v, h => by
      rw [setAt_succ]
      have hxs : i < xs.length := by simpa using h
      have ih := setAt_get?_self xs i v hxs
      show (a :: setAt xs i v)[i + 1]? = some v
      simpa using ih

theorem setAt_get?_ne : ∀ (l : List Nat) (i j v : Nat),
    i ≠ j → (setAt l i v)[j]? = l[j]?
  | [], _, _, _, _ => by simp [setAt_nil]
  | _ :: _, 0, 0, _, h => absurd rfl h
  | a :: xs, 0, j + 1, v, _ => by
      have h1 : (setAt (a :: xs) 0 v)[j + 1]? = xs[j]? := by
        rw [setAt_zero]
        simp
      have h2 : (a :: xs)[j + 1]? = xs[j]? := by simp
      rw [h1, h2]
  | a :: xs, i + 1, 0, v, _ => by
      have h1 : (setAt (a :: xs) (i + 1) v)[0]? = some a := by
        rw [setAt_succ]
        simp
      have h2 : (a :: xs)[0]? = some a := by simp
      rw [h1, h2]
  | a :: xs, i + 1, j + 1, v, h => by
      have hij : i ≠ j := fun heq => h (by rw [heq])
      have ih := setAt_get?_ne xs i j v hij
      have h1 : (setAt (a :: xs) (i + 1) v)[j + 1]? = (setAt xs i v)[j]? := by
        rw [setAt_succ]
        simp
      have h2 : (a :: xs)[j + 1]? = xs[j]? := by simp
      rw [h1, h2, ih]

/-- `bytes_set(data, index, value)` (out-of-range index or value panics at runtime). -/
def bset (b : Buf) (i v : Nat) : Option Buf :=
  if _h : i < b.data.length then
    if _hv : v < 256 then
      some { b with data := setAt b.data i v }
    else none
  else none

theorem bset_some_iff (b : Buf) (i v : Nat) (b' : Buf) :
    bset b i v = some b' ↔
      i < b.data.length ∧ v < 256 ∧ b' = { b with data := setAt b.data i v } := by
  unfold bset
  by_cases hi : i < b.data.length
  · by_cases hv : v < 256
    · simp only [hi, hv, ↓reduceDIte, Option.some.injEq, true_and, and_true]
      constructor <;> intro h <;> exact h.symm
    · simp [hi, hv]
  · simp [hi]

theorem bset_eq_none_iff (b : Buf) (i v : Nat) :
    bset b i v = none ↔ ¬ (i < b.data.length ∧ v < 256) := by
  unfold bset
  by_cases hi : i < b.data.length <;> by_cases hv : v < 256 <;> simp [hi, hv]

theorem bset_inv (b : Buf) (i v : Nat) {b' : Buf} (hset : bset b i v = some b')
    (h : Inv b) : Inv b' := by
  rcases (bset_some_iff b i v b').1 hset with ⟨hlt, hv, rfl⟩
  constructor
  · rw [setAt_length]
    exact h.1
  · intro x hx
    rcases mem_setAt_of_mem b.data i v x hx with rfl | hmem
    · exact hv
    · exact h.2 x hmem

theorem bset_length (b : Buf) (i v : Nat) {b' : Buf} (hset : bset b i v = some b') :
    b'.data.length = b.data.length := by
  rcases (bset_some_iff b i v b').1 hset with ⟨_, _, rfl⟩
  exact setAt_length b.data i v

theorem bset_get?_self (b : Buf) (i v : Nat) {b' : Buf} (hset : bset b i v = some b')
    (h : i < b.data.length) : b'.data[i]? = some v := by
  rcases (bset_some_iff b i v b').1 hset with ⟨_, _, rfl⟩
  exact setAt_get?_self b.data i v h

theorem bset_get?_ne (b : Buf) (i j v : Nat) {b' : Buf} (hset : bset b i v = some b')
    (hne : i ≠ j) : b'.data[j]? = b.data[j]? := by
  rcases (bset_some_iff b i v b').1 hset with ⟨_, _, rfl⟩
  exact setAt_get?_ne b.data i j v hne

/-- `bytes_append(data, value)`. -/
def bappendByte (b : Buf) (v : Nat) : Option Buf :=
  if _hv : v < 256 then
    some { data := b.data ++ [v], cap := max b.cap (b.data.length + 1) }
  else none

theorem bappendByte_none_iff (b : Buf) (v : Nat) :
    bappendByte b v = none ↔ ¬ v < 256 := by
  unfold bappendByte
  by_cases hv : v < 256 <;> simp [hv]

theorem bappendByte_some_iff (b : Buf) (v : Nat) (b' : Buf) :
    bappendByte b v = some b' ↔
      v < 256 ∧ b' = { data := b.data ++ [v], cap := max b.cap (b.data.length + 1) } := by
  unfold bappendByte
  by_cases hv : v < 256
  · simp only [hv, ↓reduceDIte, Option.some.injEq, true_and]
    constructor <;> intro h <;> exact h.symm
  · simp [hv]

theorem bappendByte_inv (b : Buf) (v : Nat) {b' : Buf}
    (happ : bappendByte b v = some b') (h : Inv b) : Inv b' := by
  rcases (bappendByte_some_iff b v b').1 happ with ⟨hv, rfl⟩
  constructor
  · simp [List.length_append]
    exact Nat.le_max_right _ _
  · intro x hx
    rcases List.mem_append.1 hx with hx | hx
    · exact h.2 x hx
    · simp at hx
      subst hx
      exact hv

theorem bappendByte_length (b : Buf) (v : Nat) {b' : Buf}
    (happ : bappendByte b v = some b') : b'.data.length = b.data.length + 1 := by
  rcases (bappendByte_some_iff b v b').1 happ with ⟨_, rfl⟩
  simp [List.length_append]

theorem bappendByte_get?_last (b : Buf) (v : Nat) {b' : Buf}
    (happ : bappendByte b v = some b') : b'.data[b.data.length]? = some v := by
  rcases (bappendByte_some_iff b v b').1 happ with ⟨_, rfl⟩
  have h := List.getElem?_append_right (l₁ := b.data) (l₂ := [v])
    (i := b.data.length) (Nat.le_refl _)
  have hsub : b.data.length - b.data.length = 0 := by omega
  rw [h, hsub]
  simp

theorem bappendByte_get?_old (b : Buf) (v i : Nat) {b' : Buf}
    (happ : bappendByte b v = some b') (hi : i < b.data.length) :
    b'.data[i]? = b.data[i]? := by
  rcases (bappendByte_some_iff b v b').1 happ with ⟨_, rfl⟩
  exact List.getElem?_append_left (l₁ := b.data) (l₂ := [v]) hi

/-- `bytes_append_bytes(data, other)`. -/
def bappendBytes (b other : Buf) : Buf :=
  { data := b.data ++ other.data, cap := max b.cap (b.data.length + other.data.length) }

theorem bappendBytes_inv (b other : Buf) (hb : Inv b) (ho : Inv other) :
    Inv (bappendBytes b other) := by
  constructor
  · simp [bappendBytes, List.length_append]
    exact Nat.le_max_right _ _
  · intro x hx
    simp [bappendBytes] at hx
    rcases hx with hx | hx
    · exact hb.2 x hx
    · exact ho.2 x hx

theorem bappendBytes_length (b other : Buf) :
    (bappendBytes b other).data.length = b.data.length + other.data.length := by
  simp [bappendBytes, List.length_append]

theorem bappendBytes_self_data (b : Buf) :
    (bappendBytes b b).data = b.data ++ b.data := rfl

theorem bappendBytes_get?_left (b other : Buf) {i : Nat} (hi : i < b.data.length) :
    (bappendBytes b other).data[i]? = b.data[i]? :=
  List.getElem?_append_left (l₁ := b.data) (l₂ := other.data) hi

theorem bappendBytes_get?_right (b other : Buf) {j : Nat} (hj : j < other.data.length) :
    (bappendBytes b other).data[b.data.length + j]? = other.data[j]? := by
  change (b.data ++ other.data)[b.data.length + j]? = other.data[j]?
  have h := List.getElem?_append_right (l₁ := b.data) (l₂ := other.data)
    (i := b.data.length + j) (by omega)
  rw [h]
  have hsub : b.data.length + j - b.data.length = j := by omega
  rw [hsub]

/-- `bytes_append_string(data, text)`. -/
def bappendString (b : Buf) (s : List Nat) : Buf :=
  { data := b.data ++ s.map (fun x => x % 256),
    cap := max b.cap (b.data.length + s.length) }

theorem bappendString_inv (b : Buf) (s : List Nat) (hb : Inv b) :
    Inv (bappendString b s) := by
  constructor
  · simp [bappendString, List.length_append]
    exact Nat.le_max_right _ _
  · intro x hx
    simp [bappendString] at hx
    rcases hx with hx | hx
    · exact hb.2 x hx
    · rcases hx with ⟨y, _, rfl⟩
      exact Nat.mod_lt _ (by decide)

theorem bappendString_length (b : Buf) (s : List Nat) :
    (bappendString b s).data.length = b.data.length + s.length := by
  simp [bappendString, List.length_append]

theorem bappendString_exact (b : Buf) (s : List Nat) (hs : ∀ x ∈ s, x < 256) :
    (bappendString b s).data = b.data ++ s := by
  simp [bappendString, map_mod256_eq_self s hs]

/-- `bytes_slice(data, start, end)` (out-of-range bounds panic at runtime). -/
def bslice (b : Buf) (start stop : Nat) : Option Buf :=
  if _h : start ≤ stop ∧ stop ≤ b.data.length then
    some { data := (b.data.drop start).take (stop - start), cap := stop - start }
  else none

theorem bslice_some_iff (b : Buf) (start stop : Nat) (b' : Buf) :
    bslice b start stop = some b' ↔
      start ≤ stop ∧ stop ≤ b.data.length ∧
        b' = { data := (b.data.drop start).take (stop - start),
                cap := stop - start } := by
  unfold bslice
  by_cases h : start ≤ stop ∧ stop ≤ b.data.length
  · simp only [h, ↓reduceDIte, Option.some.injEq, true_and]
    constructor <;> intro e <;> exact e.symm
  · simp only [h, ↓reduceDIte, reduceCtorEq, false_iff]
    intro hx
    exact h ⟨hx.1, hx.2.1⟩

theorem bslice_inv (b : Buf) (start stop : Nat) {b' : Buf}
    (hs : bslice b start stop = some b') (h : Inv b) : Inv b' := by
  rcases (bslice_some_iff b start stop b').1 hs with ⟨hle, hstop, rfl⟩
  constructor
  · simp [List.length_take, List.length_drop]
    omega
  · intro x hx
    have hx1 : x ∈ b.data.drop start := List.mem_of_mem_take hx
    have hx2 : x ∈ b.data := List.mem_of_mem_drop hx1
    exact h.2 x hx2

theorem bslice_length (b : Buf) (start stop : Nat) {b' : Buf}
    (hs : bslice b start stop = some b')
    (hbound : start ≤ stop ∧ stop ≤ b.data.length) :
    b'.data.length = stop - start := by
  rcases (bslice_some_iff b start stop b').1 hs with ⟨_, _, rfl⟩
  simp [List.length_take, List.length_drop]
  omega

/-- `bytes_copy(data)`. -/
def bcopy (b : Buf) : Buf := { data := b.data, cap := b.data.length }

theorem bcopy_inv (b : Buf) (h : Inv b) : Inv (bcopy b) := by
  constructor
  · simp [bcopy]
  · intro x hx
    exact h.2 x hx

theorem bcopy_data (b : Buf) : (bcopy b).data = b.data := rfl

theorem bcopy_length (b : Buf) : (bcopy b).data.length = b.data.length := rfl

theorem bcopy_idempotent (b : Buf) : bcopy (bcopy b) = bcopy b := rfl

/-- `bytes_clear(data)`. -/
def bclear (b : Buf) : Buf := { data := [], cap := b.cap }

theorem bclear_inv (b : Buf) (h : Inv b) : Inv (bclear b) :=
  inv_nil b.cap

theorem bclear_length (b : Buf) : (bclear b).data.length = 0 := rfl

theorem bclear_cap (b : Buf) : (bclear b).cap = b.cap := rfl

/-- `bytes_truncate(data, length)`: only shrinks when `length < bytes_length(data)`. -/
def btruncate (b : Buf) (n : Nat) : Buf :=
  if n < b.data.length then { data := b.data.take n, cap := b.cap } else b

theorem btruncate_inv (b : Buf) (n : Nat) (h : Inv b) : Inv (btruncate b n) := by
  unfold btruncate
  by_cases hn : n < b.data.length
  · simp only [hn, ↓reduceIte]
    constructor
    · show (b.data.take n).length ≤ b.cap
      rw [List.length_take, Nat.min_eq_left (Nat.le_of_lt hn)]
      exact Nat.le_trans (Nat.le_of_lt hn) h.1
    · intro x hx
      exact h.2 x (List.mem_of_mem_take hx)
  · simp only [hn, ↓reduceIte]
    exact h

theorem btruncate_length (b : Buf) (n : Nat) :
    (btruncate b n).data.length = min n b.data.length := by
  unfold btruncate
  by_cases hn : n < b.data.length
  · simp only [hn, ↓reduceIte]
    rw [List.length_take, Nat.min_eq_left (Nat.le_of_lt hn)]
  · simp only [hn, ↓reduceIte]
    exact (Nat.min_eq_right (Nat.le_of_not_lt hn)).symm

theorem btruncate_ge_data (b : Buf) (n : Nat) (h : b.data.length ≤ n) :
    btruncate b n = b := by
  unfold btruncate
  simp [Nat.not_lt.2 h]

/-- `bytes_fill(data, value)` (panics at runtime when `value` is not a byte). -/
def bfill (b : Buf) (v : Nat) : Option Buf :=
  if _hv : v < 256 then some { b with data := b.data.map (fun _ => v) } else none

theorem bfill_some_iff (b : Buf) (v : Nat) (b' : Buf) :
    bfill b v = some b' ↔
      v < 256 ∧ b' = { b with data := b.data.map (fun _ => v) } := by
  unfold bfill
  by_cases hv : v < 256
  · simp only [hv, ↓reduceDIte, Option.some.injEq, true_and]
    constructor <;> intro h <;> exact h.symm
  · simp [hv]

theorem bfill_inv (b : Buf) (v : Nat) {b' : Buf} (hf : bfill b v = some b')
    (h : Inv b) : Inv b' := by
  rcases (bfill_some_iff b v b').1 hf with ⟨hv, rfl⟩
  constructor
  · simp [List.length_map]
    exact h.1
  · intro x hx
    simp at hx
    rcases hx with ⟨y, _, rfl⟩
    exact hv

theorem bfill_length (b : Buf) (v : Nat) {b' : Buf} (hf : bfill b v = some b') :
    b'.data.length = b.data.length := by
  rcases (bfill_some_iff b v b').1 hf with ⟨_, rfl⟩
  simp [List.length_map]

/-- `bytes_equal(a, b)`: elementwise equality (lengths embedded in recursion). -/
def beq : List Nat → List Nat → Bool
  | [], [] => true
  | x :: xs, y :: ys => (x == y) && beq xs ys
  | _, _ => false

theorem beq_true_iff : ∀ (a b : List Nat), beq a b = true ↔ a = b
  | [], [] => by simp [beq]
  | x :: xs, y :: ys => by
      show ((x == y) && beq xs ys) = true ↔ x :: xs = y :: ys
      by_cases hxy : x = y
      · subst hxy
        simp [beq, beq_true_iff xs ys]
      · have hb : (x == y) = false := by simp [hxy]
        simp [beq, hb, hxy]
  | [], _ :: _ => by simp [beq]
  | _ :: _, [] => by simp [beq]

theorem beq_refl (a : List Nat) : beq a a = true :=
  (beq_true_iff a a).2 rfl

/-- `bytes_starts_with(data, prefix)`. -/
def startsWith : List Nat → List Nat → Bool
  | _, [] => true
  | [], _ :: _ => false
  | x :: xs, y :: ys => (x == y) && startsWith xs ys

theorem startsWith_true_iff : ∀ (a p : List Nat),
    startsWith a p = true ↔ ∃ rest, a = p ++ rest
  | _, [] => by simp [startsWith]
  | [], _ :: _ => by simp [startsWith]
  | x :: xs, y :: ys => by
      show ((x == y) && startsWith xs ys) = true ↔ ∃ rest, x :: xs = (y :: ys) ++ rest
      by_cases hxy : x = y
      · subst hxy
        simp [startsWith, startsWith_true_iff xs ys]
      · have hb : (x == y) = false := by simp [hxy]
        simp [startsWith, hb, hxy]

theorem startsWith_append (p rest : List Nat) :
    startsWith (p ++ rest) p = true :=
  (startsWith_true_iff (p ++ rest) p).2 ⟨rest, rfl⟩

theorem startsWith_nil (a : List Nat) : startsWith a [] = true := by simp [startsWith]

/-- `bytes_repeat(data, count)`. -/
def brepeat (b : Buf) : Nat → List Nat
  | 0 => []
  | n + 1 => b.data ++ brepeat b n

theorem brepeat_zero (b : Buf) : brepeat b 0 = [] := rfl

theorem brepeat_length (b : Buf) (n : Nat) :
    (brepeat b n).length = n * b.data.length := by
  induction n with
  | zero => simp [brepeat]
  | succ k ih =>
      simp [brepeat, ih, Nat.succ_mul]
      omega

theorem brepeat_bytes_lt (b : Buf) (h : Inv b) (n : Nat) :
    ∀ x ∈ brepeat b n, x < 256 := by
  intro x hx
  induction n with
  | zero => simp [brepeat] at hx
  | succ k ih =>
      simp [brepeat] at hx
      rcases hx with hx | hx
      · exact h.2 x hx
      · exact ih hx

/-- `bytes_join(items, separator)` (empty list yields empty bytes). -/
def bjoin (sep : List Nat) : List (List Nat) → List Nat
  | [] => []
  | [x] => x
  | x :: xs => x ++ sep ++ bjoin sep xs

/-- `matchPrefix a n`: whether `n` is a prefix of `a`. -/
def matchPrefix : List Nat → List Nat → Bool
  | _, [] => true
  | [], _ :: _ => false
  | x :: xs, y :: ys => (x == y) && matchPrefix xs ys

theorem matchPrefix_true_iff : ∀ (a n : List Nat),
    matchPrefix a n = true ↔ ∃ rest, a = n ++ rest
  | _, [] => by simp [matchPrefix]
  | [], _ :: _ => by simp [matchPrefix]
  | x :: xs, y :: ys => by
      show ((x == y) && matchPrefix xs ys) = true ↔ ∃ rest, x :: xs = (y :: ys) ++ rest
      by_cases hxy : x = y
      · subst hxy
        simp [matchPrefix, matchPrefix_true_iff xs ys]
      · have hb : (x == y) = false := by simp [hxy]
        simp [matchPrefix, hb, hxy]

/-- `matchAt data needle pos`: whether `needle` starts at byte offset `pos`. -/
def matchAt (data needle : List Nat) (pos : Nat) : Bool :=
  matchPrefix (data.drop pos) needle

theorem matchAt_true_iff (data needle : List Nat) (pos : Nat) :
    matchAt data needle pos = true ↔ ∃ rest, data.drop pos = needle ++ rest :=
  matchPrefix_true_iff (data.drop pos) needle

/-- `bytes_find(data, needle)` (empty needle matches at offset 0). -/
def findSub : List Nat → List Nat → Option Nat
  | _, [] => some 0
  | [], _ :: _ => none
  | x :: xs, y :: ys =>
      if (x == y) && matchPrefix xs ys then some 0
      else
        match findSub xs (y :: ys) with
        | some i => some (i + 1)
        | none => none

theorem findSub_empty (data : List Nat) : findSub data [] = some 0 := by
  cases data <;> rfl

theorem findSub_some_lt : ∀ (data needle : List Nat) (i : Nat),
    findSub data needle = some i → i ≤ data.length
  | [], [], i, h => by
      simp [findSub] at h
      subst h
      exact Nat.zero_le _
  | [], _ :: _, i, h => by simp [findSub] at h
  | _ :: _, [], i, h => by
      simp [findSub] at h
      subst h
      exact Nat.zero_le _
  | x :: xs, y :: ys, i, h => by
      by_cases hm : ((x == y) && matchPrefix xs ys) = true
      · simp [findSub, hm] at h
        subst h
        exact Nat.zero_le _
      · simp only [findSub, hm, Bool.false_eq_true, ↓reduceIte] at h
        cases hf : findSub xs (y :: ys) with
        | none => simp [hf] at h
        | some j =>
            simp only [hf, Option.some.injEq] at h
            subst h
            have := findSub_some_lt xs (y :: ys) j hf
            simp
            omega

theorem findSub_sound : ∀ (data needle : List Nat) (i : Nat),
    findSub data needle = some i →
      i ≤ data.length ∧ ∃ rest, data.drop i = needle ++ rest
  | [], [], i, h => by
      simp [findSub] at h
      subst h
      exact ⟨Nat.zero_le _, [], by simp⟩
  | [], _ :: _, i, h => by simp [findSub] at h
  | a :: as, [], i, h => by
      simp [findSub] at h
      subst h
      exact ⟨Nat.zero_le _, a :: as, by simp⟩
  | x :: xs, y :: ys, i, h => by
      by_cases hm : ((x == y) && matchPrefix xs ys) = true
      · simp [findSub, hm] at h
        subst h
        have hm' : (x == y) = true ∧ matchPrefix xs ys = true := by
          simpa using hm
        have hxy : (x == y) = true := hm'.1
        have hmp : matchPrefix xs ys = true := hm'.2
        have hx : x = y := by simpa using hxy
        subst hx
        rcases (matchPrefix_true_iff xs ys).1 hmp with ⟨rest, hrest⟩
        refine ⟨Nat.zero_le _, rest, ?_⟩
        simp [hrest]
      · simp only [findSub, hm, Bool.false_eq_true, ↓reduceIte] at h
        cases hf : findSub xs (y :: ys) with
        | none => simp [hf] at h
        | some j =>
            simp only [hf, Option.some.injEq] at h
            subst h
            have ih := findSub_sound xs (y :: ys) j hf
            refine ⟨?_, ?_⟩
            · simp
              omega
            · rcases ih.2 with ⟨rest, hdrop⟩
              refine ⟨rest, ?_⟩
              simp at hdrop
              simpa using hdrop

/-- `bytes_append_char` UTF-8 encoding for a Unicode scalar value. -/
def appendChar (code : Nat) : List Nat :=
  if code ≤ 0x7F then [code]
  else if code ≤ 0x7FF then
    [0xC0 ||| (code >>> 6), 0x80 ||| (code &&& 0x3F)]
  else if code ≤ 0xFFFF then
    [0xE0 ||| (code >>> 12), 0x80 ||| ((code >>> 6) &&& 0x3F),
     0x80 ||| (code &&& 0x3F)]
  else
    [0xF0 ||| (code >>> 18), 0x80 ||| ((code >>> 12) &&& 0x3F),
     0x80 ||| ((code >>> 6) &&& 0x3F), 0x80 ||| (code &&& 0x3F)]

theorem appendChar_ascii (code : Nat) (h : code ≤ 0x7F) :
    appendChar code = [code] := by
  simp [appendChar, h]

theorem appendChar_length_bounds (code : Nat) :
    (appendChar code).length ≤ 4 := by
  unfold appendChar
  by_cases h1 : code ≤ 0x7F
  · simp [h1]
  · by_cases h2 : code ≤ 0x7FF
    · simp [h1, h2]
    · by_cases h3 : code ≤ 0xFFFF
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem appendChar_ascii_mem (code x : Nat) (h : code ≤ 0x7F) :
    x ∈ appendChar code ↔ x = code := by
  simp [appendChar, h]

/-- `bytes_map(data, transform)`: apply a byte transform to each live byte. -/
def bmap (b : Buf) (f : Nat → Nat) : Buf := { b with data := b.data.map f }

theorem bmap_inv (b : Buf) (f : Nat → Nat) {b' : Buf}
    (hb : Inv b) (hf : ∀ x, x < 256 → f x < 256) (h : b' = bmap b f) : Inv b' := by
  subst h
  constructor
  · simp [bmap, List.length_map]
    exact hb.1
  · intro x hx
    simp [bmap] at hx
    rcases hx with ⟨y, hy, rfl⟩
    exact hf y (hb.2 y hy)

end XDesign.Stdlib.Bytes
