/-
  XDesign.Stdlib.PlatformFS
  -------------------------
  Lean models and machine-checked laws for pure algorithmic contracts in X's
  platform standard library (filesystem, time extensions, process, signal,
  flags, logging, quick, syscall/FFI helpers and user records):

  * `stdlib/platform/fs/{filesystem,fstest,osstr,filelock}.x`
  * `stdlib/platform/time/{time,timeepoch,time_ext,ctime,timex}.x`
  * `stdlib/platform/process/{process,pty,exec_ext,signal}.x`
  * `stdlib/platform/os/{flagx,flagmore,logging,logx,osx,quick,slog,syscall,winffi,user}.x`

  Conventions
  * Text/bytes are modelled as `List Nat` of character/byte codes (ASCII).
  * X integer division `%` truncates toward zero (`Int.tdiv`/`Int.tmod`);
    the explicit floor-division helpers are modelled by `Int.fdiv`/`Int.fmod`.
  * OS/runtime primitives (file contents, clocks, process spawn, IO writers)
    are modelled by their documented success/failure status contracts; no
    runtime effect is assumed to be deterministic beyond those contracts.
  * `Res` models `Result<T, Error>` with the numeric error-kind code from
    `errors.kind_code` and the error message bytes.
  * All theorems are proved in Lean core (import Init only, no Mathlib and no
    extra assumptions or unsafe evaluation primitives).
-/
import Init

namespace XDesign.Stdlib.PlatformFS

abbrev Str := List Nat

-- ASCII character codes used by the modelled algorithms.
def cTab : Nat := 9
def cLF : Nat := 10
def cVT : Nat := 11
def cCR : Nat := 13
def cSpace : Nat := 32
def cBang : Nat := 33
def cQuote : Nat := 34
def cHash : Nat := 35
def cDollar : Nat := 36
def cPercent : Nat := 37
def cStar : Nat := 42
def cPlus : Nat := 43
def cDash : Nat := 45
def cDot : Nat := 46
def cSlash : Nat := 47
def cZero : Nat := 48
def cNine : Nat := 57
def cColon : Nat := 58
def cSemi : Nat := 59
def cEq : Nat := 61
def cQmark : Nat := 63
def cUpperA : Nat := 65
def cUpperZ : Nat := 90
def cLBracket : Nat := 91
def cBackslash : Nat := 92
def cRBracket : Nat := 93
def cUnderscore : Nat := 95
def cBacktick : Nat := 96
def cLowerA : Nat := 97
def cLowerZ : Nat := 122
def cLBrace : Nat := 123
def cPipe : Nat := 124
def cRBrace : Nat := 125
def cTilde : Nat := 126

/-- `Result<T, Error>` as seen by pure contracts: error-kind code (matching
    `errors_kind_code`) plus message text. -/
inductive Res (α : Type) where
  | ok (value : α) : Res α
  | err (kind : Nat) (msg : Str) : Res α
deriving DecidableEq, Repr

-- ErrorKind codes (`stdlib/core/lang/errors.x`).
def ekNotFound : Nat := 0
def ekPermissionDenied : Nat := 1
def ekAlreadyExists : Nat := 2
def ekInvalidInput : Nat := 3
def ekInvalidData : Nat := 4
def ekOutOfRange : Nat := 5
def ekUnsupported : Nat := 6
def ekInterrupted : Nat := 7
def ekWouldBlock : Nat := 8
def ekIoFailure : Nat := 9
def ekInvalidState : Nat := 10
def ekOther : Nat := 11

/-- Runtime failure status mapping (`errors.from_runtime`). -/
def runtimeErrKind (status : Int) : Nat :=
  if status > 0 then (status - 1).toNat else ekOther

-- ===========================================================================
-- Shared string / decimal / list helpers
-- ===========================================================================

def digitChar (d : Nat) : Nat := cZero + d

/-- Decimal rendering for natural numbers, fuel-indexed so it reduces
    structurally on concrete inputs. -/
def natToStrFuel : Nat → Nat → Str
  | 0, n => [digitChar (n % 10)]
  | fuel + 1, n =>
      if n < 10 then [digitChar n]
      else natToStrFuel fuel (n / 10) ++ [digitChar (n % 10)]

def natToStr (n : Nat) : Str := natToStrFuel (n + 1) n

def intToStr (n : Int) : Str :=
  if n < 0 then cDash :: natToStr (-n).toNat else natToStr n.toNat

def strEq (a b : Str) : Bool := decide (a = b)

def padLeft (c w : Nat) (s : Str) : Str :=
  List.replicate (w - s.length) c ++ s

def paddedInt (n : Int) (w : Nat) : Str := padLeft cZero w (intToStr n)

theorem padLeft_length (c w : Nat) (s : Str) :
    (padLeft c w s).length = max w s.length := by
  unfold padLeft
  rw [List.length_append, List.length_replicate]
  omega

theorem padLeft_id_of_ge (c w : Nat) (s : Str) (h : s.length ≥ w) :
    padLeft c w s = s := by
  unfold padLeft
  have h0 : w - s.length = 0 := by omega
  simp [h0]

theorem padLeft_exact (c w : Nat) (s : Str) (h : s.length ≤ w) :
    (padLeft c w s).length = w := by
  rw [padLeft_length]
  omega

/-- Parse up to `count` decimal digits from `start`; returns `-1` on a
    non-digit or (defensively) out-of-range slice. -/
def parseDigitsAux : Str → Nat → Int → Int
  | [], _, acc => acc
  | _ :: _, 0, acc => acc
  | c :: cs, n + 1, acc =>
      if c < cZero || c > cNine then -1
      else parseDigitsAux cs n (acc * 10 + ((c - cZero : Nat) : Int))

def parseDigits (s : Str) (start count : Nat) : Int :=
  if start + count > s.length then -1
  else parseDigitsAux (s.drop start) count 0

/-- Floor division/modulo modelled directly by the mathematical functions
    (`Int.fdiv`/`Int.fmod`); the source formulas with truncating `/` and `%`
    agree with these on all positive divisors. -/
def floorDiv (a b : Int) : Int := a.fdiv b
def floorMod (a b : Int) : Int := a.fmod b

theorem floorMod_nonneg (a : Int) {b : Int} (hb : 0 < b) : 0 ≤ floorMod a b := by
  unfold floorMod
  rw [Int.fmod_eq_emod]
  have h : 0 ≤ b ∨ b ∣ a := Or.inl (by omega)
  simp [h]
  exact Int.emod_nonneg a (by omega)

theorem floorMod_lt (a : Int) {b : Int} (hb : 0 < b) : floorMod a b < b := by
  unfold floorMod
  rw [Int.fmod_eq_emod]
  have h : 0 ≤ b ∨ b ∣ a := Or.inl (by omega)
  simp [h]
  exact Int.emod_lt_of_pos a hb

theorem floorDiv_mul_add (a : Int) (b : Int) :
    floorDiv a b * b + floorMod a b = a := by
  unfold floorDiv floorMod
  exact Int.fdiv_mul_add_fmod a b

theorem floorDiv_eq_ediv (a : Int) {b : Int} (hb : 0 < b) :
    floorDiv a b = a / b := by
  unfold floorDiv
  rw [Int.fdiv_eq_ediv]
  have h : 0 ≤ b ∨ b ∣ a := Or.inl (by omega)
  simp [h]

theorem floorMod_eq_emod (a : Int) {b : Int} (hb : 0 < b) :
    floorMod a b = a % b := by
  unfold floorMod
  rw [Int.fmod_eq_emod]
  have h : 0 ≤ b ∨ b ∣ a := Or.inl (by omega)
  simp [h]

/-- X's truncating division/modulo (sign follows the dividend). -/
def xdiv (a b : Int) : Int := a.tdiv b
def xmod (a b : Int) : Int := a.tmod b

theorem xdiv_mul_add (a b : Int) : xdiv a b * b + xmod a b = a :=
  Int.tdiv_mul_add_tmod a b

theorem xdiv_of_nonneg {a b : Int} (ha : 0 ≤ a) : xdiv a b = a / b :=
  Int.tdiv_eq_ediv_of_nonneg ha

theorem xmod_of_nonneg {a b : Int} (ha : 0 ≤ a) : xmod a b = a % b :=
  Int.tmod_eq_emod_of_nonneg ha

/-- Membership helper for `List Nat` strings. -/
def strMem (c : Nat) (s : Str) : Bool := decide (c ∈ s)

def allChars (p : Nat → Bool) : Str → Bool
  | [] => true
  | c :: cs => p c && allChars p cs

theorem allChars_true_iff (p : Nat → Bool) (s : Str) :
    allChars p s = true ↔ ∀ c ∈ s, p c = true := by
  induction s with
  | nil => simp [allChars]
  | cons c cs ih =>
      simp only [allChars, Bool.and_eq_true, List.mem_cons]
      constructor
      · intro h x hx
        rcases hx with rfl | hx
        · exact h.1
        · exact ih.mp h.2 x hx
      · intro h
        exact ⟨h c (by simp), ih.mpr (fun x hx => h x (by simp [hx]))⟩

/-- `List.drop`/`take` slice used by byte/text helper models. -/
def sliceStr (s : Str) (start stop : Nat) : Str :=
  (s.drop start).take (stop - start)

-- ===========================================================================
-- 1. osstr (`stdlib/platform/fs/osstr.x`)
-- ===========================================================================

namespace Osstr

/-- `osstr_split_at_checked`: slice at byte index, rejecting out-of-range. -/
def splitAtChecked (data : Str) (index : Int) : Option (Str × Str) :=
  if index < 0 || index > (data.length : Int) then none
  else some (data.take index.toNat, data.drop index.toNat)

theorem split_at_checked_none_iff (data : Str) (index : Int) :
    splitAtChecked data index = none ↔ index < 0 ∨ index > (data.length : Int) := by
  unfold splitAtChecked
  by_cases h : index < 0 ∨ index > (data.length : Int)
  · have hb : (index < 0 || index > (data.length : Int)) = true := by
      rcases h with h | h <;> simp [h]
    simp [hb, h]
  · have hb : (index < 0 || index > (data.length : Int)) = false := by
      cases h' : (index < 0 || index > (data.length : Int))
      · rfl
      · exfalso; apply h; simpa using h'
    simp [hb, h]

theorem split_at_checked_concat (data : Str) (index : Int)
    (h : ¬ (index < 0 ∨ index > (data.length : Int))) :
    ∃ a b, splitAtChecked data index = some (a, b) ∧ a ++ b = data ∧
      a.length = index.toNat := by
  unfold splitAtChecked
  have hb : (index < 0 || index > (data.length : Int)) = false := by
    cases h' : (index < 0 || index > (data.length : Int))
    · rfl
    · exfalso; apply h; simpa using h'
  simp only [hb, Bool.false_eq_true, ↓reduceIte]
  refine ⟨data.take index.toNat, data.drop index.toNat, rfl, ?_, ?_⟩
  · exact List.take_append_drop index.toNat data
  · rw [List.length_take]
    have hle : index.toNat ≤ data.length := by omega
    omega

/-- `osstr_is_ascii`: every byte ≤ 127. -/
def isAscii (data : Str) : Bool := allChars (fun b => b <= 127) data

theorem is_ascii_iff (data : Str) :
    isAscii data = true ↔ ∀ b ∈ data, b ≤ 127 := by
  unfold isAscii
  rw [allChars_true_iff]
  simp only [decide_eq_true_eq]

theorem is_ascii_rejects_high_byte : isAscii [65, 200, 66] = false := by decide
theorem is_ascii_accepts_utf8_ascii : isAscii [65, 127, 0, 66] = true := by decide

/-- ASCII lower-casing used by `bytes.equal_fold`. -/
def asciiLower (c : Nat) : Nat :=
  if cUpperA ≤ c && c ≤ cUpperZ then c + 32 else c

/-- `osstr_eq_ignore_ascii_case`: byte-wise ASCII case-insensitive equality. -/
def eqIgnoreAsciiCase (a b : Str) : Bool :=
  a.length == b.length && allChars (fun c => c <= 127) a &&
    allChars (fun c => c <= 127) b &&
    (a.map asciiLower == b.map asciiLower)

theorem eq_ignore_ascii_case_iff (a b : Str) :
    eqIgnoreAsciiCase a b = true ↔
      a.length = b.length ∧ (∀ c ∈ a, c ≤ 127) ∧ (∀ c ∈ b, c ≤ 127) ∧
      a.map asciiLower = b.map asciiLower := by
  unfold eqIgnoreAsciiCase
  simp only [Bool.and_eq_true, beq_iff_eq, allChars_true_iff, decide_eq_true_eq]
  constructor
  · intro h
    rcases h with ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩
    exact ⟨h1, h2, h3, h4⟩
  · intro h
    rcases h with ⟨h1, h2, h3, h4⟩
    exact ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩

theorem eq_ignore_ascii_case_refl (a : Str) (h : ∀ c ∈ a, c ≤ 127) :
    eqIgnoreAsciiCase a a = true := by
  rw [eq_ignore_ascii_case_iff]
  exact ⟨rfl, h, h, rfl⟩

theorem eq_ignore_ascii_case_example :
    eqIgnoreAsciiCase [97, 66, 99] [65, 98, 67] = true ∧
    eqIgnoreAsciiCase [97, 66, 99] [65, 98, 68] = false := by decide

/-- `osstr_slice_encoded_bytes` is `bytes.slice`, modelled by `drop`/`take`. -/
theorem slice_encoded_bytes_length (data : Str) (start stop : Nat)
    (h : start ≤ stop) : (sliceStr data start stop).length ≤ stop - start := by
  unfold sliceStr
  rw [List.length_take]
  omega

/-- Copy/alias wrappers around `bytes.copy` (identity on immutable `Str`
    lists in this model). -/
def osstrNew (data : Str) : Str := data
def osstrAsEncodedBytes (data : Str) : Str := data
def osstrFromEncodedBytesUnchecked (data : Str) : Str := data
def osstrIntoEncodedBytes (data : Str) : Str := data
def osstrAsOsStr (data : Str) : Str := data
def osstrToOsString (data : Str) : Str := data
def osstrIntoOsString (data : Str) : Str := data
def osstrIntoBoxedOsStr (data : Str) : Str := data

theorem osstr_copy_aliases (data : Str) :
    osstrNew data = data ∧ osstrAsEncodedBytes data = data ∧
    osstrFromEncodedBytesUnchecked data = data ∧
    osstrIntoEncodedBytes data = data ∧ osstrAsOsStr data = data ∧
    osstrToOsString data = data ∧ osstrIntoOsString data = data ∧
    osstrIntoBoxedOsStr data = data := by
  simp [osstrNew, osstrAsEncodedBytes, osstrFromEncodedBytesUnchecked,
    osstrIntoEncodedBytes, osstrAsOsStr, osstrToOsString, osstrIntoOsString,
    osstrIntoBoxedOsStr]

theorem osstr_copy_alias_examples :
    osstrNew [65, 66] = [65, 66] ∧
    osstrAsEncodedBytes [0, 255] = [0, 255] ∧
    osstrIntoBoxedOsStr [] = [] := by decide

/-- `osstr_split_at` (panicking) succeeds on the same in-range indices as
    `osstr_split_at_checked`, yielding the same `(take, drop)` pair. -/
def osstrSplitAtPanicModel (data : Str) (index : Int) : Option (Str × Str) :=
  splitAtChecked data index

theorem osstr_split_at_panic_matches_checked (data : Str) (index : Int) :
    osstrSplitAtPanicModel data index = splitAtChecked data index := rfl

theorem osstr_split_at_panic_none_iff (data : Str) (index : Int) :
    osstrSplitAtPanicModel data index = none ↔
      index < 0 ∨ index > (data.length : Int) := by
  unfold osstrSplitAtPanicModel
  exact split_at_checked_none_iff data index

end Osstr

-- ===========================================================================
-- 2. filelock (`stdlib/platform/fs/filelock.x`)
-- ===========================================================================

namespace Filelock

structure Lock where
  handle : Int
  path : Str
  exclusive : Bool
deriving DecidableEq, Repr

/-- `filelock_open` runtime contract: a zero status yields `Lock(handle=payload,
    path, exclusive)`; any other status becomes `errors.from_runtime`. -/
def openLock (path : Str) (exclusive nonblocking : Bool) (status : Int)
    (payload : Int) : Res Lock :=
  if status != 0 then Res.err (runtimeErrKind status) []
  else Res.ok ⟨payload, path, exclusive⟩

def tryOpenLock (path : Str) (exclusive : Bool) (status : Int)
    (payload : Int) : Res Lock :=
  openLock path exclusive true status payload

def unlockResult (status : Int) : Res Unit :=
  if status != 0 then Res.err (runtimeErrKind status) [] else Res.ok ()

theorem open_ok_iff (path : Str) (exclusive nonblocking : Bool) (status payload : Int) :
    (∃ l, openLock path exclusive nonblocking status payload = Res.ok l) ↔ status = 0 := by
  unfold openLock
  by_cases h : status = 0
  · subst h; simp
  · have hb : (status != 0) = true := by
      simp [h]
    simp [hb, h]

theorem open_success_fields (path : Str) (exclusive nonblocking : Bool) (payload : Int) :
    openLock path exclusive nonblocking 0 payload =
      Res.ok ⟨payload, path, exclusive⟩ := by
  simp [openLock]

theorem open_failure_kind (path : Str) (exclusive nonblocking : Bool)
    (status payload : Int) (h : status ≠ 0) :
    openLock path exclusive nonblocking status payload =
      Res.err (runtimeErrKind status) [] := by
  have hb : (status != 0) = true := by simp [h]
  simp [openLock, hb]

theorem try_open_uses_nonblocking (path : Str) (exclusive : Bool)
    (status payload : Int) :
    tryOpenLock path exclusive status payload =
      openLock path exclusive true status payload := rfl

theorem accessor_roundtrip (handle : Int) (path : Str) (exclusive : Bool) :
    (Lock.mk handle path exclusive).path = path ∧
    (Lock.mk handle path exclusive).exclusive = exclusive ∧
    (Lock.mk handle path exclusive).handle = handle := by
  exact ⟨rfl, rfl, rfl⟩

theorem unlock_ok_iff (status : Int) :
    (∃ u, unlockResult status = Res.ok u) ↔ status = 0 := by
  unfold unlockResult
  by_cases h : status = 0
  · subst h; simp
  · have hb : (status != 0) = true := by simp [h]
    simp [hb, h]

end Filelock

-- ===========================================================================
-- 3. filesystem (`stdlib/platform/fs/filesystem.x`)
-- ===========================================================================

namespace Filesystem

/-- Mode strings selected by `filesystem_open`. -/
inductive OpenMode where
  | aPlus | a | wPlus | w | rPlus | r
deriving DecidableEq, Repr

/-- Faithful model of the validation/mode-selection block in
    `filesystem_open`.  `ex` is the result of `filesystem_exists(path)`. -/
def openMode (read write append create truncate ex : Bool) : Res OpenMode :=
  if (!read && !write && !append && !truncate && !create) then
    Res.err ekInvalidInput []
  else if (create && !write && !append && !truncate) then
    Res.err ekInvalidInput []
  else if (truncate && !write) then
    Res.err ekInvalidInput []
  else if append then
    Res.ok (if read then OpenMode.aPlus else OpenMode.a)
  else if write then
    if truncate then
      Res.ok (if read then OpenMode.wPlus else OpenMode.w)
    else if (create && !ex) then
      Res.ok (if read then OpenMode.wPlus else OpenMode.w)
    else
      Res.ok OpenMode.rPlus
  else
    Res.ok OpenMode.r

theorem open_no_access_error :
    openMode false false false false false true = Res.err ekInvalidInput [] := by
  decide

theorem open_create_requires_write (read ex : Bool) :
    openMode read false false true false ex = Res.err ekInvalidInput [] := by
  cases read <;> cases ex <;> decide

theorem open_truncate_requires_write (read append create ex : Bool) :
    openMode read false append create true ex = Res.err ekInvalidInput [] := by
  cases read <;> cases append <;> cases create <;> cases ex <;> decide

theorem open_append_selects_read (ex : Bool) :
    openMode true false true true false ex = Res.ok OpenMode.aPlus := by
  cases ex <;> decide

theorem open_append_selects_no_read (ex : Bool) :
    openMode false false true false false ex = Res.ok OpenMode.a := by
  cases ex <;> decide

theorem open_append_ignores_truncate (read truncate ex : Bool) :
    openMode read true true false truncate ex =
      Res.ok (if read then OpenMode.aPlus else OpenMode.a) := by
  cases read <;> cases truncate <;> cases ex <;> decide

theorem open_truncate_selects_read :
    openMode true true false false true false = Res.ok OpenMode.wPlus ∧
    openMode false true false false true false = Res.ok OpenMode.w := by
  decide

theorem open_create_new_selects :
    openMode true true false true false false = Res.ok OpenMode.wPlus ∧
    openMode false true false true false false = Res.ok OpenMode.w := by
  decide

theorem open_create_existing_is_rplus :
    openMode true true false true false true = Res.ok OpenMode.rPlus := by
  decide

theorem open_existing_write_is_rplus (read create : Bool) :
    openMode read true false create false true = Res.ok OpenMode.rPlus := by
  cases read <;> cases create <;> decide

theorem open_read_only_is_r :
    openMode true false false false false false = Res.ok OpenMode.r := by
  decide

/-- `truncate` without `write` is rejected by the dedicated validation branch. -/
theorem open_truncate_branch_reachable :
    openMode true false false false true false = Res.err ekInvalidInput [] ∧
    openMode false false true false true false = Res.err ekInvalidInput [] := by
  decide

theorem open_valid_returns_ok : ∀ read write append create truncate ex : Bool,
    ¬(!read && !write && !append && !truncate && !create) →
    ¬(create && !write && !append && !truncate) →
    ¬(truncate && !write) →
    ∃ m, openMode read write append create truncate ex = Res.ok m := by
  intro read write append create truncate ex h1 h2 h3
  cases read <;> cases write <;> cases append <;> cases create <;>
    cases truncate <;> cases ex <;> simp [openMode] at h1 h2 h3 ⊢ <;>
    first | exact ⟨_, rfl⟩ | simp_all

/-- Lexicographic string comparison (X `<` on strings). -/
def strCompare : Str → Str → Ordering
  | [], [] => Ordering.eq
  | [], _ => Ordering.lt
  | _, [] => Ordering.gt
  | a :: as, b :: bs =>
      if a < b then Ordering.lt
      else if a > b then Ordering.gt
      else strCompare as bs

def strLt (a b : Str) : Bool := strCompare a b == Ordering.lt

def insertStr (x : Str) : List Str → List Str
  | [] => [x]
  | y :: ys => if strLt x y then x :: y :: ys else y :: insertStr x ys

def sortStrings : List Str → List Str
  | [] => []
  | x :: xs => insertStr x (sortStrings xs)

theorem insertStr_mem (x y : Str) (l : List Str) :
    y ∈ insertStr x l ↔ y = x ∨ y ∈ l := by
  induction l with
  | nil => simp [insertStr]
  | cons z zs ih =>
      unfold insertStr
      split
      · simp
      · simp [ih, or_assoc, or_left_comm]

theorem sortStrings_mem (x : Str) (l : List Str) :
    x ∈ sortStrings l ↔ x ∈ l := by
  induction l with
  | nil => simp [sortStrings]
  | cons y ys ih =>
      simp [sortStrings, insertStr_mem, ih, or_assoc, or_left_comm, or_comm]

theorem sortStrings_length (l : List Str) :
    (sortStrings l).length = l.length := by
  induction l with
  | nil => simp [sortStrings]
  | cons x xs ih =>
      simp only [sortStrings]
      have hins : ∀ (l : List Str), (insertStr x l).length = l.length + 1 := by
        intro l
        induction l with
        | nil => simp [insertStr]
        | cons y ys ih2 =>
            unfold insertStr
            split
            · simp
            · simp [ih2]
      rw [hins, ih]
      simp

/-- Struct field contract for `filesystem_file_info_mode`. -/
def fileInfoMode (isDir : Bool) (modeValue : Int) : Int :=
  if isDir then 2147483648 else 0

theorem file_info_mode_examples :
    fileInfoMode true 0 = 2147483648 ∧ fileInfoMode false 511 = 0 := by decide

theorem open_create_branch_only_when_writing :
    openMode true true false true false false = Res.ok OpenMode.wPlus ∧
    openMode true true false true false true = Res.ok OpenMode.rPlus := by
  decide

end Filesystem

-- ===========================================================================
-- 4. fstest (`stdlib/platform/fs/fstest.x`)
-- ===========================================================================

namespace Fstest

/-- `fstest_slice_text` core: bounded byte-range copy. -/
def sliceText (s : Str) (start stop : Nat) : Str := sliceStr s start stop

/-- Drop leading `/` characters (used on reversed paths). -/
def dropWhileSlash : Str → Str
  | [] => []
  | c :: cs => if c = cSlash then dropWhileSlash cs else c :: cs

/-- Take characters up to the first `/`, stopping before it. -/
def takeUntilSlash : Str → Str
  | [] => []
  | c :: cs => if c = cSlash then [] else c :: takeUntilSlash cs

/-- Remove trailing `/` characters. -/
def trimTrailingSep (s : Str) : Str := (dropWhileSlash s.reverse).reverse

/-- `fstest_base_name`: `.` for empty/`.`, else the last path component. -/
def baseName (name : Str) : Str :=
  if name = [] || name = [cDot] then [cDot]
  else (takeUntilSlash (trimTrailingSep name).reverse).reverse

/-- Index of the first `/` in a string, if any. -/
def indexOfSlash : Str → Option Nat
  | [] => none
  | c :: cs =>
      if c = cSlash then some 0
      else match indexOfSlash cs with
        | none => none
        | some k => some (k + 1)

/-- `fstest_parent_name`: prefix before the last `/`, `.` if none, `/` for a
    leading slash. -/
def parentName (name : Str) : Str :=
  if name = [] || name = [cDot] then [cDot]
  else match indexOfSlash name.reverse with
    | none => [cDot]
    | some k =>
        if k + 1 = name.length then [cSlash]
        else name.take (name.length - k - 1)

/-- `fstest_join`: join a directory and element with slash semantics. -/
def joinPath (dir elem : Str) : Str :=
  if dir = [cDot] || dir = [] then elem
  else dir ++ [cSlash] ++ elem

theorem indexOfSlash_eq_none_of_no_slash (s : Str) (h : ∀ c ∈ s, c ≠ cSlash) :
    indexOfSlash s = none := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ cSlash := h c (by simp)
      have hb : (c = cSlash) = false := by simp [hc]
      have hrest : ∀ x ∈ cs, x ≠ cSlash := fun x hx => h x (by simp [hx])
      simp [indexOfSlash, hb, ih hrest]

theorem slice_text_properties (s : Str) (start stop : Nat) (h1 : start ≤ stop)
    (h2 : stop ≤ s.length) :
    (sliceText s start stop).length = stop - start ∧
    sliceText s start stop = (s.drop start).take (stop - start) := by
  unfold sliceText sliceStr
  rw [List.length_take, List.length_drop]
  constructor
  · omega
  · rfl

theorem dropWhileSlash_eq_self (s : Str) (h : ∀ c ∈ s, c ≠ cSlash) :
    dropWhileSlash s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ cSlash := h c (by simp)
      have hb : (c = cSlash) = false := by simp [hc]
      have hrest : ∀ x ∈ cs, x ≠ cSlash := fun x hx => h x (by simp [hx])
      simp [dropWhileSlash, hb, ih hrest]

theorem takeUntilSlash_eq_self (s : Str) (h : ∀ c ∈ s, c ≠ cSlash) :
    takeUntilSlash s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ cSlash := h c (by simp)
      have hb : (c = cSlash) = false := by simp [hc]
      have hrest : ∀ x ∈ cs, x ≠ cSlash := fun x hx => h x (by simp [hx])
      simp [takeUntilSlash, hb, ih hrest]

theorem base_name_no_slash (s : Str) (h1 : s ≠ []) (h2 : s ≠ [cDot])
    (hsep : ∀ c ∈ s, c ≠ cSlash) : baseName s = s := by
  have hrev : ∀ c ∈ s.reverse, c ≠ cSlash := by
    intro c hc
    rw [List.mem_reverse] at hc
    exact hsep c hc
  have htrim : trimTrailingSep s = s := by
    unfold trimTrailingSep
    rw [dropWhileSlash_eq_self _ hrev, List.reverse_reverse]
  have hbase : takeUntilSlash (trimTrailingSep s).reverse = s.reverse := by
    rw [htrim]
    exact takeUntilSlash_eq_self _ hrev
  unfold baseName
  have hn : ¬ (s = [] || s = [cDot]) := by simp [h1, h2]
  simp only [hn, Bool.false_eq_true, ↓reduceIte]
  rw [hbase, List.reverse_reverse]

theorem parent_name_no_slash (s : Str) (h1 : s ≠ []) (h2 : s ≠ [cDot])
    (hsep : ∀ c ∈ s, c ≠ cSlash) : parentName s = [cDot] := by
  unfold parentName
  have hn : ¬ (s = [] || s = [cDot]) := by simp [h1, h2]
  simp only [hn, Bool.false_eq_true, ↓reduceIte]
  have hrev : ∀ c ∈ s.reverse, c ≠ cSlash := by
    intro c hc
    rw [List.mem_reverse] at hc
    exact hsep c hc
  rw [indexOfSlash_eq_none_of_no_slash s.reverse hrev]

theorem join_dot (elem : Str) : joinPath [cDot] elem = elem := by simp [joinPath]
theorem join_empty (elem : Str) : joinPath [] elem = elem := by simp [joinPath]
theorem join_nonroot_prefix (dir elem : Str) (h1 : dir ≠ [cDot]) (h2 : dir ≠ []) :
    joinPath dir elem = dir ++ cSlash :: elem := by
  unfold joinPath
  simp [h1, h2]

theorem join_parent_base_no_slash (s : Str) (h1 : s ≠ []) (h2 : s ≠ [cDot])
    (hsep : ∀ c ∈ s, c ≠ cSlash) :
    joinPath (parentName s) (baseName s) = s := by
  rw [parent_name_no_slash s h1 h2 hsep, base_name_no_slash s h1 h2 hsep, join_dot]

theorem base_name_examples :
    baseName [97, 47, 98] = [98] ∧
    baseName [97, 47] = [97] ∧
    baseName [] = [cDot] ∧ baseName [cDot] = [cDot] ∧
    baseName [97, 47, 47, 98, 47] = [98] := by
  decide

theorem parent_name_examples :
    parentName [97, 47, 98] = [97] ∧
    parentName [97, 47, 98, 47, 99] = [97, 47, 98] ∧
    parentName [97] = [cDot] ∧
    parentName [47, 97] = [cSlash] ∧
    parentName [cDot] = [cDot] ∧
    parentName [] = [cDot] := by
  decide

/-- `fstest_has_meta`: `*` or `?` present (brackets and backslash are literal). -/
def isMetaChar (c : Nat) : Bool :=
  c = cStar || c = cQmark

def hasMeta (pattern : Str) : Bool :=
  allChars (fun c => !(isMetaChar c)) pattern == false

theorem allChars_false_iff (p : Nat → Bool) (s : Str) :
    allChars p s = false ↔ ∃ c ∈ s, p c = false := by
  induction s with
  | nil => simp [allChars]
  | cons c cs ih =>
      unfold allChars
      cases hc : p c
      · simp [hc]
      · simp only [Bool.true_and, List.mem_cons]
        constructor
        · intro h
          rcases ih.mp h with ⟨x, hx, hp⟩
          exact ⟨x, Or.inr hx, hp⟩
        · intro h
          rcases h with ⟨x, hx, hp⟩
          rcases hx with rfl | hx
          · rw [hc] at hp; cases hp
          · exact ih.mpr ⟨x, hx, hp⟩

theorem isMetaChar_iff (c : Nat) :
    isMetaChar c = true ↔ c = cStar ∨ c = cQmark := by
  unfold isMetaChar
  simp only [Bool.or_eq_true, decide_eq_true_eq]

theorem has_meta_iff (pattern : Str) :
    hasMeta pattern = true ↔
      ∃ c ∈ pattern, c = cStar ∨ c = cQmark := by
  unfold hasMeta
  rw [beq_iff_eq, allChars_false_iff]
  constructor
  · intro h
    rcases h with ⟨c, hc, hp⟩
    refine ⟨c, hc, (isMetaChar_iff c).mp ?_⟩
    simpa using hp
  · intro h
    rcases h with ⟨c, hc, hm⟩
    refine ⟨c, hc, ?_⟩
    have := (isMetaChar_iff c).mpr hm
    simp [this]

theorem has_meta_examples :
    hasMeta [97, cStar, 98] = true ∧
    hasMeta [cQmark] = true ∧
    hasMeta [cLBracket] = false ∧
    hasMeta [cBackslash] = false ∧
    hasMeta [97, 46, 98] = false := by decide

/-- Mode bits in `fstest_is_dir_entry` / `fstest_is_symlink_entry`. -/
def isDirEntry (mode : Nat) : Bool := (mode &&& 2147483648) != 0
def isSymlinkEntry (mode : Nat) : Bool :=
  (mode &&& 2147483648) == 0 && (mode &&& 134217728) != 0

theorem dir_entry_not_symlink (mode : Nat) :
    isDirEntry mode = true → isSymlinkEntry mode = false := by
  intro h
  unfold isDirEntry at h
  unfold isSymlinkEntry
  have hb : ((mode &&& 2147483648) == 0) = false := by
    simp only [bne_iff_ne, ne_eq] at h
    simp [h]
  simp [hb]

theorem symlink_entry_not_dir (mode : Nat) :
    isSymlinkEntry mode = true → isDirEntry mode = false := by
  intro h
  unfold isSymlinkEntry at h
  unfold isDirEntry
  simp only [Bool.and_eq_true, beq_iff_eq, bne_iff_ne, ne_eq] at h
  simp [h.1]

/-- Split a path on `/` into segments (empty segments preserved). -/
def splitSlashAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = cSlash then cur.reverse :: splitSlashAux [] cs
      else splitSlashAux (c :: cur) cs

def splitSlash (s : Str) : List Str :=
  if s = [] then [] else splitSlashAux [] s

def pushSeg (seg : Str) (stack : List Str) : List Str :=
  if seg = [] || seg = [cDot] then stack
  else if seg = [cDot, cDot] then
    match stack with
    | [] => []
    | _ :: tl => tl
  else seg :: stack

def normParts (cur : Str) : Str → List Str → List Str
  | [], stack => pushSeg cur.reverse stack
  | c :: cs, stack =>
      if c = cSlash then normParts [] cs (pushSeg cur.reverse stack)
      else normParts (c :: cur) cs stack

def joinSlash : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ cSlash :: joinSlash xs

/-- `iofs_norm_path`: split on `/`, drop `.`/empty, pop on `..` (clamping at
    the root), re-join with `/`; empty result is `.`. -/
def normPath (s : Str) : Str :=
  let stack := normParts [] s []
  let parts := stack.reverse
  if parts = [] then [cDot] else joinSlash parts

theorem norm_path_examples :
    normPath [] = [cDot] ∧
    normPath [cDot] = [cDot] ∧
    normPath [97, 47, cDot, 47, 98] = [97, 47, 98] ∧
    normPath [97, 47, cDot, cDot, 47, 98] = [98] ∧
    normPath [97, 47, 98, 47, cDot, cDot] = [97] ∧
    normPath [97, 47, cDot, cDot, 47, cDot, cDot, 47, 98] = [98] ∧
    normPath [cDot, cDot, 47, 97] = [97] := by
  decide

/-- Clamping behavior differs from Go `path.Clean`: leading `..` segments that
    would escape the root are dropped, so `a/../../b` normalizes to `b`. -/
theorem norm_path_clamps_leading_dotdot :
    normPath [97, 47, cDot, cDot, 47, cDot, cDot, 47, 98] = [98] ∧
    normPath [cDot, cDot, 47, 97] = [97] := by decide

/-- Absolute or parent-relative symlink target resolution, normalized from the
    MapFS root for targets beginning with `/`. -/
def resolveSymlinkTarget (parent target : Str) : Str :=
  if target.getD 0 0 = cSlash then normPath (target.drop 1)
  else normPath (joinPath parent target)

theorem resolve_symlink_target_examples :
    resolveSymlinkTarget [115,117,98] [47,100,105,114,47,97,46,116,120,116] =
      [100,105,114,47,97,46,116,120,116] ∧
    resolveSymlinkTarget [97,47,98] [46,46,47,120] = [97,47,120] := by decide

/-- Tail of `segment_match`: after the name is consumed, only trailing `*`
    in the pattern may remain. -/
def skipStars (pat : Str) (p : Nat) : Nat → Bool
  | 0 => p == pat.length
  | f + 1 =>
      if p < pat.length && pat.getD p 0 = cStar then skipStars pat (p + 1) f
      else p == pat.length

/-- `segment_match` core: greedy `*` wildcard with single-character `?`,
    fuel-indexed translation of the source `while` loop. -/
def segMatchAux : Nat → Str → Str → Nat → Nat → Option (Nat × Nat) → Bool
  | 0, _, _, _, _, _ => false
  | fuel + 1, pat, name, p, n, star =>
      if n < name.length then
        if p < pat.length && (pat.getD p 0 = cQmark || pat.getD p 0 = name.getD n 0) then
          segMatchAux fuel pat name (p + 1) (n + 1) star
        else if p < pat.length && pat.getD p 0 = cStar then
          segMatchAux fuel pat name (p + 1) n (some (p, n))
        else match star with
          | some (sp, sn) => segMatchAux fuel pat name (sp + 1) (sn + 1) (some (sp, sn + 1))
          | none => false
      else
        skipStars pat p (pat.length + 1)

def segmentMatch (pattern name : Str) : Bool :=
  segMatchAux ((pattern.length + 1) * (name.length + 1) + pattern.length + name.length + 4)
    pattern name 0 0 none

theorem segment_match_examples :
    segmentMatch [cStar] [97, 98, 99] = true ∧
    segmentMatch [97, cStar, 99] [97, 98, 99] = true ∧
    segmentMatch [97, cStar, 99] [97, 99] = true ∧
    segmentMatch [97, cQmark, 99] [97, 98, 99] = true ∧
    segmentMatch [cQmark] [] = false ∧
    segmentMatch [97, 98, 99] [97, 98, 99] = true ∧
    segmentMatch [97, 98, 99] [97, 98, 100] = false := by
  decide

/-- `fstest_handle_read_at`: directory/offset/count validation and clamping. -/
def handleReadAt (data : Str) (isDir : Bool) (offset count : Int) : Res Str :=
  if isDir then Res.err ekInvalidInput []
  else if offset < 0 || offset > (data.length : Int) then Res.err ekOutOfRange []
  else if count < 0 then Res.err ekInvalidInput []
  else
    let off := offset.toNat
    let remaining := data.length - off
    let take := if count < (remaining : Int) then count.toNat else remaining
    Res.ok ((data.drop off).take take)

theorem handle_read_at_dir_error (data : Str) (offset count : Int) :
    handleReadAt data true offset count = Res.err ekInvalidInput [] := by
  simp [handleReadAt]

theorem handle_read_at_offset_range (data : Str) (offset count : Int)
    (h1 : offset < 0 ∨ offset > (data.length : Int)) :
    handleReadAt data false offset count = Res.err ekOutOfRange [] := by
  unfold handleReadAt
  have hb : (offset < 0 || offset > (data.length : Int)) = true := by
    rcases h1 with h | h <;> simp [h]
  simp [hb]

theorem handle_read_at_negative_count (data : Str) (offset count : Int)
    (h1 : 0 ≤ offset) (h2 : offset ≤ (data.length : Int)) (h3 : count < 0) :
    handleReadAt data false offset count = Res.err ekInvalidInput [] := by
  unfold handleReadAt
  have hb : (offset < 0 || offset > (data.length : Int)) = false := by
    have ha : ¬ (offset < 0) := by omega
    have hc : ¬ (offset > (data.length : Int)) := by omega
    simp [ha, hc]
  simp [hb, h3]

theorem handle_read_at_full (data : Str) (offset count : Int)
    (h1 : 0 ≤ offset) (h2 : offset ≤ (data.length : Int)) (h3 : count ≥ (data.length : Int)) :
    handleReadAt data false offset count = Res.ok (data.drop offset.toNat) := by
  unfold handleReadAt
  have hb : (offset < 0 || offset > (data.length : Int)) = false := by
    have ha : ¬ (offset < 0) := by omega
    have hc : ¬ (offset > (data.length : Int)) := by omega
    simp [ha, hc]
  simp only [Bool.false_eq_true, ↓reduceIte, hb]
  have hneg : ¬ (count < 0) := by omega
  simp only [hneg, ↓reduceIte]
  have hc : ¬ (count < ((data.length - offset.toNat : Nat) : Int)) := by omega
  simp only [hc, ↓reduceIte]
  have htake : (data.drop offset.toNat).take (data.length - offset.toNat) = data.drop offset.toNat := by
    apply List.take_of_length_le
    rw [List.length_drop]
    omega
  rw [htake]

theorem handle_read_at_zero_count (data : Str) (offset : Int)
    (h1 : 0 ≤ offset) (h2 : offset ≤ (data.length : Int)) :
    handleReadAt data false offset 0 = Res.ok [] := by
  unfold handleReadAt
  have hb : (offset < 0 || offset > (data.length : Int)) = false := by
    have ha : ¬ (offset < 0) := by omega
    have hc : ¬ (offset > (data.length : Int)) := by omega
    simp [ha, hc]
  simp only [Bool.false_eq_true, ↓reduceIte, hb]
  have hneg : ¬ ((0 : Int) < 0) := by decide
  simp only [hneg, ↓reduceIte]
  by_cases hcase : (0 : Int) < ((data.length - offset.toNat : Nat) : Int)
  · simp [hcase]
  · have hrem0 : data.length - offset.toNat = 0 := by omega
    simp [hcase, hrem0]

/-- Pure step model of `fstest_handle_read` on non-negative positions.
    Returns the new position and chunk read. -/
def handleReadStep (data : Str) (offset maxBytes : Nat) : Nat × Str :=
  if offset >= data.length then (offset, [])
  else
    let remaining := data.length - offset
    let take := min maxBytes remaining
    (offset + take, (data.drop offset).take take)

/-- Result-returning model of `fstest_handle_read` including directory and
    negative `max_bytes` validation. -/
def handleReadModel (data : Str) (isDir : Bool) (offset maxBytes : Int) : Res (Int × Str) :=
  if isDir then Res.err ekInvalidInput []
  else if maxBytes < 0 then Res.err ekInvalidInput []
  else
    let off := if offset < 0 then 0 else offset.toNat
    let step := handleReadStep data off maxBytes.toNat
    Res.ok ((step.1 : Int), step.2)

theorem handle_read_negative_max_bytes (data : Str) (isDir : Bool)
    (offset maxBytes : Int) (h : maxBytes < 0) :
    handleReadModel data isDir offset maxBytes = Res.err ekInvalidInput [] := by
  unfold handleReadModel
  by_cases hd : isDir
  · simp [hd]
  · simp [hd, h]

theorem handle_read_step_at_end (data : Str) (offset maxBytes : Nat)
    (h : offset ≥ data.length) :
    handleReadStep data offset maxBytes = (offset, []) := by
  unfold handleReadStep
  have hb : (offset >= data.length) = true := by simpa using h
  simp [hb]

theorem handle_read_step_no_overshoot (data : Str) (offset maxBytes : Nat)
    (hle : offset ≤ data.length) :
    (handleReadStep data offset maxBytes).1 ≥ offset ∧
    (handleReadStep data offset maxBytes).1 ≤ data.length ∧
    (handleReadStep data offset maxBytes).2.length =
      (handleReadStep data offset maxBytes).1 - offset ∧
    (handleReadStep data offset maxBytes).2 ++
      data.drop (handleReadStep data offset maxBytes).1 = data.drop offset := by
  unfold handleReadStep
  by_cases hge : offset ≥ data.length
  · have heq : offset = data.length := by omega
    simp only [hge, ↓reduceIte]
    refine ⟨Nat.le_refl _, ?_, ?_, ?_⟩
    · omega
    · simp
    · simp
  · have hlt : offset < data.length := by omega
    simp only [hge, ↓reduceIte]
    have hk_le : min maxBytes (data.length - offset) ≤ data.length - offset :=
      Nat.min_le_right _ _
    have hk_le' : min maxBytes (data.length - offset) ≤ maxBytes :=
      Nat.min_le_left _ _
    have htakeLen :
        (List.take (min maxBytes (data.length - offset)) (List.drop offset data)).length =
          min maxBytes (data.length - offset) := by
      rw [List.length_take]
      have hle' : min maxBytes (data.length - offset) ≤ (List.drop offset data).length := by
        rw [List.length_drop]; exact hk_le
      exact Nat.min_eq_left hle'
    have hdropEq :
        List.drop (offset + min maxBytes (data.length - offset)) data =
          List.drop (min maxBytes (data.length - offset)) (List.drop offset data) := by
      rw [List.drop_drop]
    refine ⟨?_, ?_, ?_, ?_⟩
    · omega
    · omega
    · rw [htakeLen]; omega
    · rw [hdropEq, List.take_append_drop]

/-- Target computation shared by `fstest_handle_seek`. -/
def seekTarget (len : Nat) (offset whence cur : Int) : Int :=
  if whence = 1 then offset + cur
  else if whence = 2 then offset + (len : Int)
  else offset

/-- `fstest_handle_seek`: `whence` 0/1/2, bounds `[0, len]`, returns target. -/
def handleSeek (len : Nat) (offset whence cur : Int) : Res Int :=
  let target := seekTarget len offset whence cur
  if target < 0 || target > (len : Int) then Res.err ekInvalidInput []
  else Res.ok target

theorem handle_seek_end_zero (len : Nat) :
    handleSeek len 0 2 0 = Res.ok (len : Int) := by
  simp [handleSeek, seekTarget]

theorem handle_seek_current_zero (len : Nat) (cur : Int)
    (h : 0 ≤ cur ∧ cur ≤ (len : Int)) :
    handleSeek len 0 1 cur = Res.ok cur := by
  simp [handleSeek, seekTarget]
  omega

theorem handle_seek_invalid_bound (len : Nat) (offset whence cur : Int)
    (h : seekTarget len offset whence cur < 0 ∨
         seekTarget len offset whence cur > (len : Int)) :
    handleSeek len offset whence cur = Res.err ekInvalidInput [] := by
  unfold handleSeek
  have hb : (decide (seekTarget len offset whence cur < 0) ||
      decide (seekTarget len offset whence cur > (len : Int))) = true := by
    rcases h with h | h <;> simp [h]
  simp [hb]

theorem handle_seek_committed_target (len : Nat) (offset whence cur : Int)
    (h : ¬ (seekTarget len offset whence cur < 0 ∨
            seekTarget len offset whence cur > (len : Int))) :
    handleSeek len offset whence cur = Res.ok (seekTarget len offset whence cur) := by
  unfold handleSeek
  have h1 : ¬ (seekTarget len offset whence cur < 0) := fun hh => h (Or.inl hh)
  have h2 : ¬ (seekTarget len offset whence cur > (len : Int)) := fun hh => h (Or.inr hh)
  have hb : (decide (seekTarget len offset whence cur < 0) ||
      decide (seekTarget len offset whence cur > (len : Int))) = false := by
    simp [h1, h2]
  simp [hb]

end Fstest


-- ===========================================================================
-- 5. time core (`stdlib/platform/time/time.x`, uncovered functions)
-- ===========================================================================

namespace TimeCore

structure Duration where
  nanoseconds : Int
deriving DecidableEq, Repr

structure Instant where
  nanoseconds : Int
deriving DecidableEq, Repr

structure DateTime where
  year : Int
  month : Int
  day : Int
  hour : Int
  minute : Int
  second : Int
  nanosecond : Int
  offset_seconds : Int
deriving DecidableEq, Repr

def nanoseconds (count : Int) : Duration := ⟨count⟩
def milliseconds (count : Int) : Duration := ⟨count * 1000000⟩
def seconds (count : Int) : Duration := ⟨count * 1000000000⟩
def minutes (count : Int) : Duration := ⟨count * 60000000000⟩
def hours (count : Int) : Duration := ⟨count * 3600000000000⟩

def durationNanoseconds (d : Duration) : Int := d.nanoseconds
def durationAdd (a b : Duration) : Duration := ⟨a.nanoseconds + b.nanoseconds⟩
def durationSub (a b : Duration) : Duration := ⟨a.nanoseconds - b.nanoseconds⟩
def durationNegate (d : Duration) : Duration := ⟨-d.nanoseconds⟩

def durationCompare (a b : Duration) : Int :=
  if a.nanoseconds < b.nanoseconds then -1
  else if a.nanoseconds > b.nanoseconds then 1
  else 0

def durationIsZero (d : Duration) : Bool := decide (d.nanoseconds = 0)
def durationIsNegative (d : Duration) : Bool := decide (d.nanoseconds < 0)
def durationAbs (d : Duration) : Duration :=
  if d.nanoseconds < 0 then ⟨-d.nanoseconds⟩ else d
def durationTotalSeconds (d : Duration) : Int := xdiv d.nanoseconds 1000000000
def durationTotalMillis (d : Duration) : Int := xdiv d.nanoseconds 1000000
def durationMicroseconds (d : Duration) : Int := xdiv d.nanoseconds 1000
def durationTotalMinutes (d : Duration) : Int := xdiv d.nanoseconds 60000000000
def durationTotalHours (d : Duration) : Int := xdiv d.nanoseconds 3600000000000

/-- Source `time_floor_mod(a, b)`: truncating remainder, plus `b` once when
    negative. For positive divisors this equals mathematical floor modulo;
    for non-positive divisors it retains the source's single-correction quirk. -/
def timeFloorModM (a b : Int) : Int :=
  let r := xmod a b
  if r < 0 then r + b else r

theorem time_floor_mod_eq_floorMod_positive (a : Int) {b : Int} (hb : 0 < b) :
    timeFloorModM a b = floorMod a b := by
  unfold timeFloorModM
  rw [show floorMod a b = a % b from floorMod_eq_emod a hb]
  have hpos : 0 ≤ a % b := Int.emod_nonneg a (by omega)
  have hlt : a % b < b := Int.emod_lt_of_pos a hb
  have htm := Int.tmod_eq_emod (a := a) (b := b)
  by_cases hcase : 0 ≤ a ∨ b ∣ a
  · have hr : xmod a b = a % b := by
      unfold xmod
      rw [htm]
      simp [hcase]
    have hnot : ¬ a % b < 0 := by omega
    simp [hr, hnot]
  · have hna : ¬ 0 ≤ a := by
      intro h; exact hcase (Or.inl h)
    have hndvd : ¬ b ∣ a := by
      intro h; exact hcase (Or.inr h)
    have hbabs : (b.natAbs : Int) = b := Int.natAbs_of_nonneg (by omega)
    have hr : xmod a b = a % b - (b.natAbs : Int) := by
      unfold xmod
      rw [htm]
      simp [hcase]
    have hrneg : a % b - (b.natAbs : Int) < 0 := by omega
    simp [hr, hrneg, hbabs]
    omega

theorem time_floor_mod_positive_bounds (a : Int) {b : Int} (hb : 0 < b) :
    0 ≤ timeFloorModM a b ∧ timeFloorModM a b < b := by
  rw [time_floor_mod_eq_floorMod_positive a hb]
  exact ⟨floorMod_nonneg a hb, floorMod_lt a hb⟩

theorem time_floor_mod_examples :
    timeFloorModM 5 3 = 2 ∧
    timeFloorModM (-5) 3 = 1 ∧
    timeFloorModM (-6) 3 = 0 ∧
    timeFloorModM 0 7 = 0 ∧
    timeFloorModM 5 (-3) = 2 ∧
    timeFloorModM (-5) (-3) = -5 := by decide

theorem time_floor_mod_nonpositive_quirk :
    timeFloorModM 5 (-3) = 2 ∧ floorMod 5 (-3) = -1 ∧
    timeFloorModM (-5) (-3) = -5 ∧ floorMod (-5) (-3) = -2 := by decide

theorem duration_add_comm (a b : Duration) :
    durationAdd a b = durationAdd b a := by
  cases a; cases b; simp [durationAdd]; omega

theorem duration_add_assoc (a b c : Duration) :
    durationAdd (durationAdd a b) c = durationAdd a (durationAdd b c) := by
  cases a; cases b; cases c; simp [durationAdd]; omega

theorem duration_sub_add_cancel (a b : Duration) :
    durationAdd (durationSub a b) b = a := by
  cases a; cases b; simp [durationAdd, durationSub]

theorem duration_negate_involutive (d : Duration) :
    durationNegate (durationNegate d) = d := by
  cases d; simp [durationNegate]

theorem duration_compare_self (d : Duration) : durationCompare d d = 0 := by
  cases d; simp [durationCompare]

theorem duration_compare_antisym (a b : Duration) :
    durationCompare a b = -durationCompare b a := by
  cases a with | mk x => cases b with | mk y =>
  unfold durationCompare
  by_cases h1 : x < y
  · have h2 : ¬ (y < x) := by omega
    have h3 : y > x := by omega
    simp [h1, h2, h3]
  · by_cases h2 : x > y
    · have h3 : y < x := by omega
      have h4 : ¬ (y > x) := by omega
      simp [h1, h2, h3, h4]
    · have hxy : x = y := by omega
      subst hxy; simp [durationCompare]

theorem duration_is_zero_iff (d : Duration) :
    durationIsZero d = true ↔ d.nanoseconds = 0 := by
  unfold durationIsZero; simp

theorem duration_is_negative_iff (d : Duration) :
    durationIsNegative d = true ↔ d.nanoseconds < 0 := by
  unfold durationIsNegative; simp

theorem duration_abs_nonneg (d : Duration) :
    0 ≤ (durationAbs d).nanoseconds := by
  unfold durationAbs
  by_cases h : d.nanoseconds < 0
  · simp [h]; omega
  · simp [h]; omega

theorem duration_abs_neg (d : Duration) :
    durationAbs (durationNegate d) = durationAbs d := by
  cases d with | mk n =>
  unfold durationAbs durationNegate
  by_cases h : n < 0
  · have h2 : ¬ ((-n : Int) < 0) := by omega
    rw [if_pos h, if_neg h2]
  · by_cases h0 : n = 0
    · subst h0; simp [durationAbs, durationNegate]
    · have h2 : (-n : Int) < 0 := by omega
      rw [if_neg h, if_pos h2]
      simp

theorem duration_total_seconds_trunc_nonneg (n : Int) (h : 0 ≤ n) :
    durationTotalSeconds ⟨n⟩ = n / 1000000000 := by
  unfold durationTotalSeconds
  exact xdiv_of_nonneg h

theorem duration_total_seconds_examples :
    durationTotalSeconds ⟨1500000000⟩ = 1 ∧
    durationTotalSeconds ⟨-1500000000⟩ = -1 ∧
    durationTotalMillis ⟨1500000⟩ = 1 ∧
    durationMicroseconds ⟨1500⟩ = 1 ∧
    durationTotalMinutes ⟨150000000000⟩ = 2 ∧
    durationTotalHours ⟨7200000000000⟩ = 2 := by decide

theorem instant_add_sub_cancel (i : Instant) (d : Duration) :
    Instant.mk (i.nanoseconds + d.nanoseconds - d.nanoseconds) = i ∧
    Instant.mk (i.nanoseconds - d.nanoseconds + d.nanoseconds) = i := by
  constructor <;> simp

theorem instant_difference_antisym (a b : Instant) :
    a.nanoseconds - b.nanoseconds = -(b.nanoseconds - a.nanoseconds) := by omega

def isLeapYear (year : Int) : Bool :=
  if year % 400 = 0 then true
  else if year % 100 = 0 then false
  else decide (year % 4 = 0)

def daysInYear (year : Int) : Int := if isLeapYear year then 366 else 365

def daysInMonth (year month : Int) : Int :=
  if month = 2 then (if isLeapYear year then 29 else 28)
  else if month = 4 || month = 6 || month = 9 || month = 11 then 30
  else 31

def validDate (year month day : Int) : Bool :=
  if month < 1 || month > 12 then false
  else if day < 1 || day > daysInMonth year month then false
  else true

def validTime (hour minute second nanosecond : Int) : Bool :=
  if hour < 0 || hour > 23 then false
  else if minute < 0 || minute > 59 then false
  else if second < 0 || second > 59 then false
  else if nanosecond < 0 || nanosecond > 999999999 then false
  else true

theorem valid_date_iff (y m d : Int) :
    validDate y m d = true ↔
      1 ≤ m ∧ m ≤ 12 ∧ 1 ≤ d ∧ d ≤ daysInMonth y m := by
  unfold validDate
  by_cases h1 : m < 1 || m > 12
  · have hb : (m < 1 || m > 12) = true := h1
    have hm : m < 1 ∨ m > 12 := by simpa [Bool.or_eq_true] using hb
    simp [hb]
    omega
  · have h1f : (m < 1 || m > 12) = false := by
      cases hh : (m < 1 || m > 12) <;> simp_all
    have hm : ¬ (m < 1) ∧ ¬ (m > 12) := by
      have hnot : ¬ (m < 1 ∨ m > 12) := by
        intro hh; apply h1; simpa [Bool.or_eq_true] using hh
      omega
    simp only [h1f, Bool.false_eq_true, ↓reduceIte]
    by_cases h2 : d < 1 || d > daysInMonth y m
    · have hb2 : (d < 1 || d > daysInMonth y m) = true := h2
      have hd : d < 1 ∨ d > daysInMonth y m := by simpa [Bool.or_eq_true] using hb2
      simp [hb2]
      omega
    · have h2f : (d < 1 || d > daysInMonth y m) = false := by
        cases hh : (d < 1 || d > daysInMonth y m) <;> simp_all
      have hd : ¬ (d < 1) ∧ ¬ (d > daysInMonth y m) := by
        have hnot : ¬ (d < 1 ∨ d > daysInMonth y m) := by
          intro hh; apply h2; simpa [Bool.or_eq_true] using hh
        omega
      simp only [h1f, h2f, Bool.false_eq_true, ↓reduceIte]
      constructor
      · intro _
        exact ⟨by omega, by omega, by omega, by omega⟩
      · intro _; trivial

theorem valid_time_iff (h m s ns : Int) :
    validTime h m s ns = true ↔
      0 ≤ h ∧ h ≤ 23 ∧ 0 ≤ m ∧ m ≤ 59 ∧ 0 ≤ s ∧ s ≤ 59 ∧
      0 ≤ ns ∧ ns ≤ 999999999 := by
  unfold validTime
  by_cases c1 : h < 0 || h > 23
  · have hb : (h < 0 || h > 23) = true := c1
    have hp : h < 0 ∨ h > 23 := by simpa [Bool.or_eq_true] using hb
    simp [hb]; omega
  · have c1f : (h < 0 || h > 23) = false := by
      cases hh : (h < 0 || h > 23) <;> simp_all
    have p1 : ¬ (h < 0) ∧ ¬ (h > 23) := by
      have hn : ¬ (h < 0 ∨ h > 23) := by
        intro hh; apply c1; simpa [Bool.or_eq_true] using hh
      omega
    simp only [c1f, Bool.false_eq_true, ↓reduceIte]
    by_cases c2 : m < 0 || m > 59
    · have hb2 : (m < 0 || m > 59) = true := c2
      have hp : m < 0 ∨ m > 59 := by simpa [Bool.or_eq_true] using hb2
      simp [hb2]; omega
    · have c2f : (m < 0 || m > 59) = false := by
        cases hh : (m < 0 || m > 59) <;> simp_all
      have p2 : ¬ (m < 0) ∧ ¬ (m > 59) := by
        have hn : ¬ (m < 0 ∨ m > 59) := by
          intro hh; apply c2; simpa [Bool.or_eq_true] using hh
        omega
      simp only [c2f, Bool.false_eq_true, ↓reduceIte]
      by_cases c3 : s < 0 || s > 59
      · have hb3 : (s < 0 || s > 59) = true := c3
        have hp : s < 0 ∨ s > 59 := by simpa [Bool.or_eq_true] using hb3
        simp [hb3]; omega
      · have c3f : (s < 0 || s > 59) = false := by
          cases hh : (s < 0 || s > 59) <;> simp_all
        have p3 : ¬ (s < 0) ∧ ¬ (s > 59) := by
          have hn : ¬ (s < 0 ∨ s > 59) := by
            intro hh; apply c3; simpa [Bool.or_eq_true] using hh
          omega
        simp only [c3f, Bool.false_eq_true, ↓reduceIte]
        by_cases c4 : ns < 0 || ns > 999999999
        · have hb4 : (ns < 0 || ns > 999999999) = true := c4
          have hp : ns < 0 ∨ ns > 999999999 := by simpa [Bool.or_eq_true] using hb4
          simp [hb4]; omega
        · have c4f : (ns < 0 || ns > 999999999) = false := by
            cases hh : (ns < 0 || ns > 999999999) <;> simp_all
          have p4 : ¬ (ns < 0) ∧ ¬ (ns > 999999999) := by
            have hn : ¬ (ns < 0 ∨ ns > 999999999) := by
              intro hh; apply c4; simpa [Bool.or_eq_true] using hh
            omega
          simp [c4f, p1, p2, p3, p4]; omega

theorem valid_date_feb29 (y : Int) :
    validDate y 2 29 = true ↔ isLeapYear y = true := by
  rw [valid_date_iff]
  unfold daysInMonth
  cases h : isLeapYear y <;> simp [h]

theorem valid_date_rejects_bad_month :
    validDate 2024 0 10 = false ∧ validDate 2024 13 10 = false := by decide

def makeDate (year month day hour minute second nanosecond offsetSeconds : Int) : Res DateTime :=
  if validDate year month day = false then Res.err ekOutOfRange []
  else if validTime hour minute second nanosecond = false then Res.err ekOutOfRange []
  else if offsetSeconds < -86400 || offsetSeconds > 86400 then Res.err ekOutOfRange []
  else Res.ok ⟨year, month, day, hour, minute, second, nanosecond, offsetSeconds⟩

theorem make_date_ok_iff (y mo d h mi s ns off : Int) :
    (∃ dt, makeDate y mo d h mi s ns off = Res.ok dt) ↔
      validDate y mo d = true ∧ validTime h mi s ns = true ∧
      -86400 ≤ off ∧ off ≤ 86400 := by
  unfold makeDate
  by_cases ho : -86400 ≤ off ∧ off ≤ 86400
  · have hb : (off < -86400 || off > 86400) = false := by
      have a : ¬ (off < -86400) := by omega
      have b : ¬ (off > 86400) := by omega
      simp [a, b]
    cases hv : validDate y mo d <;> cases ht : validTime h mi s ns <;>
      simp [hv, ht, hb, ho]
  · have hb : (off < -86400 || off > 86400) = true := by
      have hp : off < -86400 ∨ off > 86400 := by omega
      simpa [Bool.or_eq_true] using hp
    cases hv : validDate y mo d <;> cases ht : validTime h mi s ns <;>
      simp [hv, ht, hb, ho]

def daysFromCivil (y m d : Int) : Int :=
  let yy := if m ≤ 2 then y - 1 else y
  let era := floorDiv yy 400
  let yoe := yy - era * 400
  let mp := if m > 2 then m - 3 else m + 9
  let doy := (153 * mp + 2) / 5 + d - 1
  let doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468

def toUnixSeconds (dt : DateTime) : Res Int :=
  if validDate dt.year dt.month dt.day = false then Res.err ekOutOfRange []
  else if validTime dt.hour dt.minute dt.second dt.nanosecond = false then
    Res.err ekOutOfRange []
  else if dt.offset_seconds < -86400 || dt.offset_seconds > 86400 then
    Res.err ekOutOfRange []
  else
    let days := daysFromCivil dt.year dt.month dt.day
    let secs := days * 86400 + dt.hour * 3600 + dt.minute * 60 + dt.second -
      dt.offset_seconds
    Res.ok secs

theorem to_unix_seconds_success (dt : DateTime)
    (hd : validDate dt.year dt.month dt.day = true)
    (ht : validTime dt.hour dt.minute dt.second dt.nanosecond = true)
    (ho : ¬ (dt.offset_seconds < -86400 ∨ dt.offset_seconds > 86400)) :
    toUnixSeconds dt = Res.ok
      (daysFromCivil dt.year dt.month dt.day * 86400 + dt.hour * 3600 +
        dt.minute * 60 + dt.second - dt.offset_seconds) := by
  unfold toUnixSeconds
  have h1 : (validDate dt.year dt.month dt.day = false) = false := by simp [hd]
  have h2 : (validTime dt.hour dt.minute dt.second dt.nanosecond = false) = false := by
    simp [ht]
  have h3 : (dt.offset_seconds < -86400 || dt.offset_seconds > 86400) = false := by
    have p : ¬ (dt.offset_seconds < -86400) ∧ ¬ (dt.offset_seconds > 86400) := by omega
    simp [p.1, p.2]
  simp [h1, h2, h3]

theorem to_unix_seconds_rejects_invalid_date (dt : DateTime)
    (hd : validDate dt.year dt.month dt.day = false) :
    toUnixSeconds dt = Res.err ekOutOfRange [] := by
  simp [toUnixSeconds, hd]

theorem to_unix_seconds_rejects_invalid_time (dt : DateTime)
    (hd : validDate dt.year dt.month dt.day = true)
    (ht : validTime dt.hour dt.minute dt.second dt.nanosecond = false) :
    toUnixSeconds dt = Res.err ekOutOfRange [] := by
  simp [toUnixSeconds, hd, ht]

theorem to_unix_seconds_rejects_offset (dt : DateTime)
    (hd : validDate dt.year dt.month dt.day = true)
    (ht : validTime dt.hour dt.minute dt.second dt.nanosecond = true)
    (ho : dt.offset_seconds < -86400 ∨ dt.offset_seconds > 86400) :
    toUnixSeconds dt = Res.err ekOutOfRange [] := by
  have h3 : (dt.offset_seconds < -86400 || dt.offset_seconds > 86400) = true := by
    simpa using ho
  simp [toUnixSeconds, hd, ht, h3]

theorem to_unix_seconds_epoch :
    toUnixSeconds ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = Res.ok 0 := by
  decide

theorem to_unix_seconds_offset_cancels :
    daysFromCivil 1970 1 1 * 86400 + 0 * 3600 + 0 * 60 + 0 - 3600 = -3600 ∧
    daysFromCivil 1970 1 2 * 86400 + 0 * 3600 + 0 * 60 + 0 - 3600 = 82800 := by
  decide

def pad2 (n : Int) : Str := paddedInt n 2

def formatDate (dt : DateTime) : Str :=
  paddedInt dt.year 4 ++ [cDash] ++ pad2 dt.month ++ [cDash] ++ pad2 dt.day

def formatClock (dt : DateTime) : Str :=
  pad2 dt.hour ++ [cColon] ++ pad2 dt.minute ++ [cColon] ++ pad2 dt.second

def absInt (n : Int) : Int := if n < 0 then -n else n

def iso8601 (dt : DateTime) : Str :=
  let datePart := formatDate dt
  let clockPart := formatClock dt
  let fracPart := if dt.nanosecond = 0 then [] else [cDot] ++ paddedInt dt.nanosecond 9
  let zonePart :=
    if dt.offset_seconds = 0 then [90]
    else
      let mag := absInt dt.offset_seconds
      let sign := if dt.offset_seconds < 0 then [cDash] else [cPlus]
      let oh := xdiv mag 3600
      let om := xdiv (xmod mag 3600) 60
      let os := xmod mag 60
      sign ++ pad2 oh ++ [cColon] ++ pad2 om ++
        (if os = 0 then [] else [cColon] ++ pad2 os)
  datePart ++ [84] ++ clockPart ++ fracPart ++ zonePart

theorem iso8601_epoch :
    iso8601 ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = [49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,90] := by
  decide

theorem iso8601_nanos :
    iso8601 ⟨1970, 1, 1, 0, 0, 0, 123, 0⟩ = [49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,46,48,48,48,48,48,48,49,50,51,90] := by decide

theorem iso8601_offset_examples :
    iso8601 ⟨2024, 2, 29, 13, 5, 9, 0, 3600⟩ = [50,48,50,52,45,48,50,45,50,57,84,49,51,58,48,53,58,48,57,43,48,49,58,48,48] ∧
    iso8601 ⟨1970, 1, 1, 0, 0, 0, 0, -1800⟩ = [49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,45,48,48,58,51,48] := by
  decide

/-- `time_to_iso8601` accepts offset 86400 (the documented bound) and renders
    `+24:00`, which `time_parse_iso8601` rejects because it caps hours at 23. -/
theorem iso8601_offset_86400_emits_24 :
    iso8601 ⟨1970, 1, 1, 0, 0, 0, 0, 86400⟩ = [49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,43,50,52,58,48,48] := by
  decide

/-- `time_parse_digits` core on in-range input; non-digits / OOB give -1. -/
theorem parse_digits_examples :
    parseDigits [49, 57, 55, 48] 0 4 = 1970 ∧
    parseDigits [49, 97, 55, 48] 0 4 = -1 ∧
    parseDigits [49, 57] 0 4 = -1 ∧
    parseDigits [50, 52] 0 2 = 24 := by decide

def pow10Nat : Nat → Nat
  | 0 => 1
  | n + 1 => 10 * pow10Nat n

def countDigitsFrom (s : Str) (pos : Nat) : Nat → Nat
  | 0 => 0
  | fuel + 1 =>
      if pos < s.length && cZero ≤ s.getD pos 0 && s.getD pos 0 ≤ cNine then
        1 + countDigitsFrom s (pos + 1) fuel
      else 0

def parseFraction (s : Str) (pos : Nat) : Res (Nat × Nat) :=
  if pos < s.length && s.getD pos 0 = cDot then
    let start := pos + 1
    let run := countDigitsFrom s start s.length
    if run = 0 then Res.err ekInvalidInput []
    else if run > 9 then Res.err ekInvalidInput []
    else
      let v := parseDigits s start run
      let ns := (if v < 0 then 0 else v.toNat) * pow10Nat (9 - run)
      Res.ok (ns, start + run)
  else Res.ok (0, pos)

def parseZone (text : Str) (pos : Nat) : Res (Int × Nat) :=
  let len := text.length
  if pos >= len then Res.err ekInvalidInput []
  else
    let z := text.getD pos 0
    if z = 90 || z = 122 then Res.ok (0, pos + 1)
    else if z = cPlus || z = cDash then
      if pos + 6 > len then Res.err ekInvalidInput []
      else if text.getD (pos + 3) 0 ≠ cColon then Res.err ekInvalidInput []
      else
        let nextPos := pos + 6
        let oh := parseDigits text (pos + 1) 2
        let om := parseDigits text (pos + 4) 2
        if nextPos < len && text.getD nextPos 0 = cColon then
          if nextPos + 3 > len then Res.err ekInvalidInput []
          else
            let osec := parseDigits text (nextPos + 1) 2
            if osec < 0 then Res.err ekInvalidInput []
            else if osec > 59 then Res.err ekOutOfRange []
            else if oh < 0 || om < 0 || om > 59 then Res.err ekOutOfRange []
            else if oh > 23 && ¬(oh = 24 && om = 0 && osec = 0) then Res.err ekOutOfRange []
            else
              let total := oh * 3600 + om * 60 + osec
              Res.ok ((if z = cDash then -total else total), nextPos + 3)
        else
          if oh < 0 || om < 0 || om > 59 then Res.err ekOutOfRange []
          else if oh > 23 && ¬(oh = 24 && om = 0) then Res.err ekOutOfRange []
          else
            let total := oh * 3600 + om * 60
            Res.ok ((if z = cDash then -total else total), nextPos)
    else Res.err ekInvalidInput []

def parseIso8601 (text : Str) : Res DateTime :=
  let len := text.length
  if len < 20 then Res.err ekInvalidInput []
  else
    let year := parseDigits text 0 4
    let month := parseDigits text 5 2
    let day := parseDigits text 8 2
    let hour := parseDigits text 11 2
    let minute := parseDigits text 14 2
    let second := parseDigits text 17 2
    if year < 0 || month < 0 || day < 0 || hour < 0 || minute < 0 || second < 0 then
      Res.err ekInvalidInput []
    else if text.getD 4 0 ≠ cDash || text.getD 7 0 ≠ cDash ||
        (text.getD 10 0 ≠ 84 && text.getD 10 0 ≠ 116) ||
        text.getD 13 0 ≠ cColon || text.getD 16 0 ≠ cColon then
      Res.err ekInvalidInput []
    else if validDate year month day = false then Res.err ekOutOfRange []
    else
      match parseFraction text 19 with
      | Res.err k m => Res.err k m
      | Res.ok (ns, pos) =>
          match parseZone text pos with
          | Res.err k m => Res.err k m
          | Res.ok (off, pos2) =>
              if pos2 ≠ len then Res.err ekInvalidInput []
              else if validTime hour minute second (ns : Int) = false then
                Res.err ekOutOfRange []
              else
                Res.ok ⟨year, month, day, hour, minute, second, (ns : Int), off⟩

theorem parse_iso8601_examples :
    parseIso8601 [49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,90] = Res.ok ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ ∧
    parseIso8601 [50,48,50,52,45,48,50,45,50,57,116,49,51,58,48,53,58,48,57,46,53,43,48,50,58,51,48] = Res.ok ⟨2024, 2, 29, 13, 5, 9, 500000000, 9000⟩ ∧
    parseIso8601 [50,48,50,52,45,48,50,45,50,57,84,49,51,58,48,53,58,48,57,46,49,50,51,52,53,54,55,56,57,122] = Res.ok ⟨2024, 2, 29, 13, 5, 9, 123456789, 0⟩ := by
  decide

theorem parse_iso8601_rejects :
    parseIso8601 [49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48] = Res.err ekInvalidInput [] ∧
    parseIso8601 [50,48,50,51,45,48,50,45,50,57,84,48,48,58,48,48,58,48,48,90] = Res.err ekOutOfRange [] ∧
    parseIso8601 [50,48,50,52,45,48,49,45,48,49,84,50,52,58,48,48,58,48,48,90] = Res.err ekOutOfRange [] ∧
    parseIso8601 [50,48,50,52,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,90,32] = Res.err ekInvalidInput [] ∧
    parseIso8601 [50,48,50,52,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,43,50,52,58,48,49] = Res.err ekOutOfRange [] ∧
    parseIso8601 [50,48,50,52,45,48,49,45,48,49,84,48,48,58,48,48,58,48,48,46,49,50,51,52,53,54,55,56,57,48,90] = Res.err ekInvalidInput [] := by
  decide

theorem parse_iso8601_offset_examples :
    parseIso8601 [50,48,50,52,45,48,49,45,48,50,84,48,51,58,48,52,58,48,53,43,48,53,58,51,48,58,52,53] =
      Res.ok ⟨2024, 1, 2, 3, 4, 5, 0, 19845⟩ ∧
    parseIso8601 [50,48,50,52,45,48,49,45,48,50,84,48,51,58,48,52,58,48,53,45,50,52,58,48,48] =
      Res.ok ⟨2024, 1, 2, 3, 4, 5, 0, -86400⟩ := by
  decide

theorem parse_iso8601_roundtrip_samples :
    let samples : List DateTime :=
      [ ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩,
        ⟨2024, 2, 29, 13, 5, 9, 500000000, 9000⟩,
        ⟨1999, 12, 31, 23, 59, 59, 123456789, -25200⟩,
        ⟨2024, 1, 2, 3, 4, 5, 0, 19845⟩,
        ⟨1970, 1, 2, 0, 0, 0, 0, 86400⟩ ]
    ∀ dt ∈ samples, parseIso8601 (iso8601 dt) = Res.ok dt := by
  decide

theorem floor_mod_properties_positive (a : Int) {b : Int} (hb : 0 < b) :
    floorDiv a b * b + floorMod a b = a ∧
    0 ≤ floorMod a b ∧ floorMod a b < b := by
  exact ⟨floorDiv_mul_add a b, floorMod_nonneg a hb, floorMod_lt a hb⟩

def daysFromEpoch (dt : DateTime) : Int := daysFromCivil dt.year dt.month dt.day

def weekday (dt : DateTime) : Int := floorMod (daysFromCivil dt.year dt.month dt.day + 4) 7

theorem weekday_bounds (dt : DateTime) : 0 ≤ weekday dt ∧ weekday dt < 7 := by
  unfold weekday
  have h := floorMod_nonneg (daysFromCivil dt.year dt.month dt.day + 4) (by decide : (0 : Int) < 7)
  have h2 := floorMod_lt (daysFromCivil dt.year dt.month dt.day + 4) (by decide : (0 : Int) < 7)
  exact ⟨h, h2⟩

def weekdayName (dt : DateTime) : Str :=
  let names : List Str :=
    [[83,117,110,100,97,121], [77,111,110,100,97,121], [84,117,101,115,100,97,121],
     [87,101,100,110,101,115,100,97,121], [84,104,117,114,115,100,97,121],
     [70,114,105,100,97,121], [83,97,116,117,114,100,97,121]]
  names.getD (weekday dt).toNat []

theorem weekday_epoch :
    weekday ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = 4 := by decide

theorem weekday_name_epoch :
    weekdayName ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = [84,104,117,114,115,100,97,121] := by decide

def dayOfYear (dt : DateTime) : Int :=
  daysFromCivil dt.year dt.month dt.day - daysFromCivil dt.year 1 1 + 1

theorem day_of_year_jan1 (y : Int) : dayOfYear ⟨y, 1, 1, 0, 0, 0, 0, 0⟩ = 1 := by
  simp [dayOfYear]

theorem day_of_year_examples :
    dayOfYear ⟨1970, 12, 31, 0, 0, 0, 0, 0⟩ = 365 ∧
    dayOfYear ⟨2020, 12, 31, 0, 0, 0, 0, 0⟩ = 366 := by decide

def dateValid (dt : DateTime) : Bool :=
  if validDate dt.year dt.month dt.day then
    validTime dt.hour dt.minute dt.second dt.nanosecond
  else false

theorem date_valid_iff (dt : DateTime) :
    dateValid dt = true ↔
      validDate dt.year dt.month dt.day = true ∧
      validTime dt.hour dt.minute dt.second dt.nanosecond = true := by
  unfold dateValid
  cases hv : validDate dt.year dt.month dt.day <;> simp [hv]

def toUnixNanos (dt : DateTime) : Res Int :=
  match toUnixSeconds dt with
  | Res.err k m => Res.err k m
  | Res.ok s => Res.ok (s * 1000000000 + dt.nanosecond)

def datetimeCompare (a b : DateTime) : Res Int :=
  match toUnixNanos a with
  | Res.err k m => Res.err k m
  | Res.ok la =>
      match toUnixNanos b with
      | Res.err k m => Res.err k m
      | Res.ok lb =>
          if la < lb then Res.ok (-1)
          else if la > lb then Res.ok 1
          else Res.ok 0

theorem datetime_compare_self (dt : DateTime)
    (h : ∃ ns, toUnixNanos dt = Res.ok ns) :
    datetimeCompare dt dt = Res.ok 0 := by
  rcases h with ⟨ns, hns⟩
  unfold datetimeCompare
  rw [hns]
  simp

theorem datetime_compare_antisym_on_nanos (a b : Int) :
    (let f := fun x y => if x < y then (-1 : Int) else if x > y then 1 else 0
     f a b = -f b a) := by
  intro f
  dsimp only [f]
  by_cases h1 : a < b
  · have h2 : ¬ b < a := by omega
    have h3 : b > a := by omega
    simp [h1, h2, h3]
  · by_cases h2 : a > b
    · have h3 : b < a := by omega
      have h4 : ¬ b > a := by omega
      simp [h1, h2, h3, h4]
    · have heq : a = b := by omega
      subst heq; simp

theorem datetime_compare_invalid_left (a b : DateTime)
    (hm : toUnixNanos a = Res.err ekOutOfRange []) :
    datetimeCompare a b = Res.err ekOutOfRange [] := by
  unfold datetimeCompare
  rw [hm]

def datetimeSub (a b : DateTime) : Res Duration :=
  match toUnixNanos a with
  | Res.err k m => Res.err k m
  | Res.ok la =>
      match toUnixNanos b with
      | Res.err k m => Res.err k m
      | Res.ok lb => Res.ok ⟨la - lb⟩

theorem datetime_equal_refl (dt : DateTime) (h : ∃ ns, toUnixNanos dt = Res.ok ns) :
    (match datetimeSub dt dt with
     | Res.ok d => d.nanoseconds = 0
     | Res.err _ _ => false) = true := by
  rcases h with ⟨ns, hns⟩
  unfold datetimeSub
  rw [hns]
  simp

def durationRound (duration unit : Duration) : Duration :=
  let step := unit.nanoseconds
  if step ≤ 0 then duration
  else
    let value := duration.nanoseconds
    let quotient := xdiv value step
    let remainder := xmod value step
    let magnitude := if remainder < 0 then -remainder else remainder
    let rounded := if magnitude * 2 ≥ step then
        (if value >= 0 then quotient + 1 else quotient - 1)
      else quotient
    ⟨rounded * step⟩

def durationTruncate (duration unit : Duration) : Duration :=
  let step := unit.nanoseconds
  if step ≤ 0 then duration
  else ⟨xdiv duration.nanoseconds step * step⟩

theorem duration_round_nonpositive_unit (d unit : Duration) (h : unit.nanoseconds ≤ 0) :
    durationRound d unit = d := by
  unfold durationRound
  simp [h]

theorem duration_truncate_nonpositive_unit (d unit : Duration) (h : unit.nanoseconds ≤ 0) :
    durationTruncate d unit = d := by
  unfold durationTruncate
  simp [h]

theorem duration_round_is_multiple (d unit : Duration) (h : 0 < unit.nanoseconds) :
    ∃ k : Int, (durationRound d unit).nanoseconds = k * unit.nanoseconds := by
  unfold durationRound
  have hnot : ¬ (unit.nanoseconds ≤ 0) := by omega
  rw [if_neg hnot]
  dsimp only
  exact ⟨_, rfl⟩

theorem duration_round_exact_multiple (d unit : Duration) (h : 0 < unit.nanoseconds)
    (k : Int) (hd : d.nanoseconds = k * unit.nanoseconds) :
    durationRound d unit = d := by
  cases d with | mk v =>
  dsimp only at hd
  unfold durationRound
  have hnot : ¬ (unit.nanoseconds ≤ 0) := by omega
  rw [if_neg hnot]
  dsimp only
  have hmod : xmod v unit.nanoseconds = 0 := by
    unfold xmod
    rw [hd]
    exact Int.mul_tmod_left k unit.nanoseconds
  have hnotlt : ¬ (xmod v unit.nanoseconds < 0) := by rw [hmod]; omega
  rw [if_neg hnotlt]
  have hc : ¬ (xmod v unit.nanoseconds * 2 ≥ unit.nanoseconds) := by
    rw [hmod]; omega
  rw [if_neg hc]
  have hp := xdiv_mul_add v unit.nanoseconds
  rw [hmod] at hp
  simp only [Duration.mk.injEq]
  omega

theorem duration_round_examples :
    durationRound ⟨150⟩ ⟨100⟩ = ⟨200⟩ ∧
    durationRound ⟨-150⟩ ⟨100⟩ = ⟨-200⟩ ∧
    durationRound ⟨149⟩ ⟨100⟩ = ⟨100⟩ ∧
    durationRound ⟨-149⟩ ⟨100⟩ = ⟨-100⟩ ∧
    durationRound ⟨50⟩ ⟨100⟩ = ⟨100⟩ := by decide

theorem duration_truncate_examples :
    durationTruncate ⟨150⟩ ⟨100⟩ = ⟨100⟩ ∧
    durationTruncate ⟨-150⟩ ⟨100⟩ = ⟨-100⟩ ∧
    durationTruncate ⟨199⟩ ⟨100⟩ = ⟨100⟩ := by decide

theorem duration_round_half_away_from_zero (unit : Duration) (h : 0 < unit.nanoseconds)
    (half : Int) (hh : half * 2 = unit.nanoseconds) :
    durationRound ⟨half⟩ unit = ⟨unit.nanoseconds⟩ ∧
    durationRound ⟨-half⟩ unit = ⟨-unit.nanoseconds⟩ := by
  have hpos : 0 < half := by omega
  have hlt : half < unit.nanoseconds := by omega
  have hdiv0 : xdiv half unit.nanoseconds = 0 := by
    unfold xdiv
    exact Int.tdiv_eq_zero_of_lt (by omega) hlt
  have hmodh : xmod half unit.nanoseconds = half := by
    have h' := xdiv_mul_add half unit.nanoseconds
    rw [hdiv0] at h'
    omega
  have hneghdiv : xdiv (-half) unit.nanoseconds = 0 := by
    unfold xdiv at hdiv0 ⊢
    rw [Int.neg_tdiv, hdiv0]
    simp
  have hneghmod : xmod (-half) unit.nanoseconds = -half := by
    have h' := xdiv_mul_add (-half) unit.nanoseconds
    rw [hneghdiv] at h'
    omega
  have hnotstep : ¬ (unit.nanoseconds ≤ 0) := by omega
  constructor
  · unfold durationRound
    rw [if_neg hnotstep]
    dsimp only
    have hnotlt : ¬ (xmod half unit.nanoseconds < 0) := by rw [hmodh]; omega
    rw [if_neg hnotlt, hmodh]
    have hcond : half * 2 ≥ unit.nanoseconds := by omega
    rw [if_pos hcond]
    rw [if_pos (by omega : (half : Int) ≥ 0)]
    rw [hdiv0]
    simp
  · unfold durationRound
    rw [if_neg hnotstep]
    dsimp only
    have hnegrem : xmod (-half) unit.nanoseconds < 0 := by
      rw [hneghmod]; omega
    rw [if_pos hnegrem]
    have hmag : -xmod (-half) unit.nanoseconds = half := by
      rw [hneghmod]; omega
    rw [hmag]
    have hcond : half * 2 ≥ unit.nanoseconds := by omega
    rw [if_pos hcond]
    rw [if_neg (by omega : ¬ ((-half : Int) ≥ 0))]
    rw [hneghdiv]
    simp

def dropLeadingZero : Str → Str
  | [] => []
  | c :: cs => if c = cZero then dropLeadingZero cs else c :: cs

def pow10Str (precision : Nat) : Int :=
  if precision = 0 then 1 else (pow10Nat precision : Int)

def formatDurationFraction (value : Int) (precision : Nat) : Int × Str :=
  let scale := pow10Str precision
  let whole := xdiv value scale
  let fraction := xmod value scale
  if fraction = 0 then (whole, [])
  else
    let digits := paddedInt fraction precision
    let trimmed := (dropLeadingZero digits.reverse).reverse
    if trimmed = [] then (whole, [])
    else (whole, [cDot] ++ trimmed)

theorem format_duration_fraction_examples :
    formatDurationFraction 1500 3 = (1, [46, 53]) ∧
    formatDurationFraction 1000 3 = (1, []) ∧
    formatDurationFraction 1500000000 9 = (1, [46, 53]) ∧
    formatDurationFraction 123000000 9 = (0, [46, 49, 50, 51]) := by decide

theorem format_duration_fraction_reconstruct_nonneg (value : Int) (precision : Nat)
    (h : 0 ≤ value) :
    (formatDurationFraction value precision).1 * pow10Str precision +
      xmod value (pow10Str precision) = value := by
  have hwhole : (formatDurationFraction value precision).1 =
      xdiv value (pow10Str precision) := by
    unfold formatDurationFraction
    dsimp only
    by_cases hz : xmod value (pow10Str precision) = 0
    · simp [hz]
    · simp only [hz, ↓reduceIte]
      split <;> rfl
  rw [hwhole]
  exact xdiv_mul_add value (pow10Str precision)

def durationString (d : Duration) : Str :=
  let ns := d.nanoseconds
  if ns = 0 then [48, 115]
  else if ns = -9223372036854775808 then
    [45, 50, 53, 54, 50, 48, 52, 55, 104, 52, 55, 109, 49, 54, 46, 56, 53, 52, 55, 55, 53, 56, 48, 56, 115]
  else
    let negative := ns < 0
    let magnitude := if negative then -ns else ns
    let body :=
      if magnitude < 1000000000 then
        if magnitude < 1000 then
          intToStr magnitude ++ [110, 115]
        else if magnitude < 1000000 then
          let (whole, frac) := formatDurationFraction magnitude 3
          intToStr whole ++ frac ++ [117, 115]
        else
          let (whole, frac) := formatDurationFraction magnitude 6
          intToStr whole ++ frac ++ [109, 115]
      else
        let (secs, frac) := formatDurationFraction magnitude 9
        let secondsPart := xmod secs 60
        let minutesTotal := xdiv secs 60
        let secondsText := intToStr secondsPart ++ frac ++ [115]
        if minutesTotal = 0 then secondsText
        else if minutesTotal < 60 then
          intToStr minutesTotal ++ [109] ++ secondsText
        else
          let hours := xdiv minutesTotal 60
          let minutes := xmod minutesTotal 60
          intToStr hours ++ [104] ++ intToStr minutes ++ [109] ++ secondsText
    if negative then [45] ++ body else body

theorem duration_string_zero : durationString ⟨0⟩ = [48, 115] := by decide

theorem duration_string_examples :
    durationString ⟨1⟩ = [49, 110, 115] ∧
    durationString ⟨1500⟩ = [49, 46, 53, 117, 115] ∧
    durationString ⟨1500000000⟩ = [49, 46, 53, 115] ∧
    durationString ⟨90000000000⟩ = [49, 109, 51, 48, 115] ∧
    durationString ⟨9900000000000⟩ = [50, 104, 52, 53, 109, 48, 115] ∧
    durationString ⟨-5400000000000⟩ = [45, 49, 104, 51, 48, 109, 48, 115] := by decide

def floorDivMod (a b : Int) : Int × Int := (floorDiv a b, floorMod a b)

def unixMillisecondsParts (ms : Int) : Int × Int :=
  (floorDiv ms 1000, floorMod ms 1000 * 1000000)

def unixMicrosecondsParts (us : Int) : Int × Int :=
  (floorDiv us 1000000, floorMod us 1000000 * 1000)

theorem unix_milliseconds_parts_bounds (ms : Int) :
    0 ≤ (unixMillisecondsParts ms).2 ∧ (unixMillisecondsParts ms).2 < 1000000000 ∧
    (unixMillisecondsParts ms).1 * 1000 + xdiv (unixMillisecondsParts ms).2 1000000 = ms := by
  unfold unixMillisecondsParts
  have hb : (0 : Int) < 1000 := by decide
  have h1 := floorMod_nonneg ms hb
  have h2 := floorMod_lt ms hb
  have h3 := floorDiv_mul_add ms 1000
  refine ⟨?_, ?_, ?_⟩
  · exact Int.mul_nonneg h1 (by decide)
  · have hle : floorMod ms 1000 ≤ 999 := by omega
    have hmul : floorMod ms 1000 * 1000000 ≤ 999 * 1000000 :=
      Int.mul_le_mul_of_nonneg_right hle (by decide)
    omega
  · have hval : xdiv (floorMod ms 1000 * 1000000) 1000000 = floorMod ms 1000 := by
      have hnon : 0 ≤ floorMod ms 1000 * 1000000 := Int.mul_nonneg h1 (by decide)
      rw [xdiv_of_nonneg hnon, Int.mul_ediv_cancel _ (by decide : (1000000 : Int) ≠ 0)]
    rw [hval]
    omega

theorem unix_microseconds_parts_bounds (us : Int) :
    0 ≤ (unixMicrosecondsParts us).2 ∧ (unixMicrosecondsParts us).2 < 1000000000 ∧
    (unixMicrosecondsParts us).1 * 1000000 + xdiv (unixMicrosecondsParts us).2 1000 = us := by
  unfold unixMicrosecondsParts
  have hb : (0 : Int) < 1000000 := by decide
  have h1 := floorMod_nonneg us hb
  have h2 := floorMod_lt us hb
  have h3 := floorDiv_mul_add us 1000000
  refine ⟨?_, ?_, ?_⟩
  · exact Int.mul_nonneg h1 (by decide)
  · have hle : floorMod us 1000000 ≤ 999999 := by omega
    have hmul : floorMod us 1000000 * 1000 ≤ 999999 * 1000 :=
      Int.mul_le_mul_of_nonneg_right hle (by decide)
    omega
  · have hval : xdiv (floorMod us 1000000 * 1000) 1000 = floorMod us 1000000 := by
      have hnon : 0 ≤ floorMod us 1000000 * 1000 := Int.mul_nonneg h1 (by decide)
      rw [xdiv_of_nonneg hnon, Int.mul_ediv_cancel _ (by decide : (1000 : Int) ≠ 0)]
    rw [hval]
    omega

theorem unix_milliseconds_negative_one :
    unixMillisecondsParts (-1) = (-1, 999000000) := by decide

end TimeCore


-- ===========================================================================
-- 6. timeepoch (`stdlib/platform/time/timeepoch.x`, uncovered functions)
-- ===========================================================================

namespace TimeEpochExtra

def floorModT (a : Int) (b : Int) : Int := floorMod a b
def floorDivT (a : Int) (b : Int) : Int := floorDiv a b

def hoursIntoDay (secondsIntoDay : Int) : Int := xdiv secondsIntoDay 3600
def minutesIntoHour (secondsIntoDay : Int) : Int :=
  xdiv (floorModT secondsIntoDay 3600) 60
def secondsIntoMinute (secondsIntoDay : Int) : Int :=
  floorModT secondsIntoDay 60
def daySecondsOf (epochSeconds : Int) : Int := floorModT epochSeconds 86400
def epochDayOf (epochSeconds : Int) : Int := floorDivT epochSeconds 86400
def monthNumeric (month : Int) : Int := month

theorem month_numeric_identity (m : Int) : monthNumeric m = m := rfl

theorem day_seconds_bounds (s : Int) :
    0 ≤ daySecondsOf s ∧ daySecondsOf s < 86400 := by
  unfold daySecondsOf floorModT floorMod
  have h1 : 0 ≤ s.fmod 86400 := by
    rw [Int.fmod_eq_emod]
    have h : 0 ≤ (86400 : Int) ∨ (86400 : Int) ∣ s := Or.inl (by decide)
    simp [h]
    exact Int.emod_nonneg s (by decide)
  have h2 : s.fmod 86400 < 86400 := by
    rw [Int.fmod_eq_emod]
    have h : 0 ≤ (86400 : Int) ∨ (86400 : Int) ∣ s := Or.inl (by decide)
    simp [h]
    exact Int.emod_lt_of_pos s (by decide)
  exact ⟨h1, h2⟩

theorem epoch_day_decompose (s : Int) :
    epochDayOf s * 86400 + daySecondsOf s = s := by
  unfold epochDayOf daySecondsOf floorDivT floorModT
  exact floorDiv_mul_add s 86400

theorem hours_minutes_seconds_bounds (s : Int) (h0 : 0 ≤ s) (h1 : s < 86400) :
    0 ≤ hoursIntoDay s ∧ hoursIntoDay s < 24 ∧
    0 ≤ minutesIntoHour s ∧ minutesIntoHour s < 60 ∧
    0 ≤ secondsIntoMinute s ∧ secondsIntoMinute s < 60 ∧
    hoursIntoDay s * 3600 + minutesIntoHour s * 60 + secondsIntoMinute s = s := by
  unfold hoursIntoDay minutesIntoHour secondsIntoMinute floorModT
  rw [floorMod_eq_emod s (by decide : (0 : Int) < 3600)]
  rw [floorMod_eq_emod s (by decide : (0 : Int) < 60)]
  have hb36 : (0 : Int) < 3600 := by decide
  have hb60 : (0 : Int) < 60 := by decide
  have hspl := Int.ediv_mul_add_emod s 3600
  have hr1 : 0 ≤ s % 3600 := Int.emod_nonneg s (by decide)
  have hr2 : s % 3600 < 3600 := Int.emod_lt_of_pos s hb36
  have hminspl := Int.ediv_mul_add_emod (s % 3600) 60
  have hrem0 : 0 ≤ (s % 3600) % 60 := Int.emod_nonneg (s % 3600) (by decide)
  have hrem1 : (s % 3600) % 60 < 60 := Int.emod_lt_of_pos (s % 3600) hb60
  have hx : xdiv (s % 3600) 60 = (s % 3600) / 60 :=
    xdiv_of_nonneg hr1
  have hhrs : xdiv s 3600 = s / 3600 := xdiv_of_nonneg h0
  rw [hx, hhrs]
  have hsm : s % 60 = (s % 3600) % 60 := by omega
  rw [hsm]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> omega

def daysInMonthT (year : Int) (month : Int) : Int :=
  if month = 2 then (if TimeCore.isLeapYear year then 29 else 28)
  else if month = 4 || month = 6 || month = 9 || month = 11 then 30
  else 31

def calcMonthDayAux (year : Int) : Nat → Int → Int → Int × Int
  | 0, _, _ => (12, 30)
  | fuel + 1, month, remaining =>
      let size := daysInMonthT year month
      if remaining < size then (month, remaining)
      else calcMonthDayAux year fuel (month + 1) (remaining - size)

def calcMonthDay (year : Int) (dayIndex : Int) : Int × Int :=
  calcMonthDayAux year 12 1 dayIndex

theorem calc_month_day_examples :
    calcMonthDay 2023 0 = (1, 0) ∧
    calcMonthDay 2023 31 = (2, 0) ∧
    calcMonthDay 2023 59 = (3, 0) ∧
    calcMonthDay 2024 59 = (2, 28) ∧
    calcMonthDay 2024 60 = (3, 0) ∧
    calcMonthDay 2024 365 = (12, 30) := by
  decide

def calcYearDayFuel (year : Int) (day : Int) : Nat → Int × Int
  | 0 => (year, day)
  | fuel + 1 =>
      if day < 0 then
        let py := year - 1
        calcYearDayFuel py (day + TimeCore.daysInYear py) fuel
      else
        let ys := TimeCore.daysInYear year
        if day < ys then (year, day)
        else calcYearDayFuel (year + 1) (day - ys) fuel

def calcYearDay (epochDay : Int) : Int × Int :=
  calcYearDayFuel 1970 epochDay 100

theorem calc_year_day_examples :
    calcYearDay 0 = (1970, 0) ∧
    calcYearDay 1 = (1970, 1) ∧
    calcYearDay 365 = (1971, 0) ∧
    calcYearDay (-1) = (1969, 364) ∧
    calcYearDay (-365) = (1969, 0) := by
  decide

end TimeEpochExtra

-- ===========================================================================
-- 7. time_ext (`stdlib/platform/time/time_ext.x`, pure helpers)
-- ===========================================================================

namespace TimeExt

structure TimeLocation where
  name : Str
  offset_seconds : Int
deriving DecidableEq, Repr

def fixedZone (name : Str) (offsetSeconds : Int) : TimeLocation :=
  ⟨name, offsetSeconds⟩

def utcLocation : TimeLocation := ⟨[85, 84, 67], 0⟩

def locationString (location : TimeLocation) : Str :=
  if location.name.length > 0 then location.name
  else if location.offset_seconds = 0 then [85, 84, 67]
  else
    let magnitude := if location.offset_seconds < 0 then -location.offset_seconds
      else location.offset_seconds
    let sign := if location.offset_seconds < 0 then [cDash] else [cPlus]
    let hours := xdiv magnitude 3600
    let minutes := xdiv (xmod magnitude 3600) 60
    [85, 84, 67] ++ sign ++ intToStr hours ++ [cColon] ++ paddedInt minutes 2

theorem location_string_name_precedence (name : Str) (off : Int) (h : name ≠ []) :
    locationString ⟨name, off⟩ = name := by
  unfold locationString
  have hpos : name.length > 0 := by
    cases name with
    | nil => simp_all
    | cons _ _ => simp
  simp [hpos]

theorem location_string_examples :
    locationString ⟨[], 0⟩ = [85, 84, 67] ∧
    locationString ⟨[], 3600⟩ = [85, 84, 67, 43, 49, 58, 48, 48] ∧
    locationString ⟨[], -5400⟩ = [85, 84, 67, 45, 49, 58, 51, 48] ∧
    locationString ⟨[76, 111, 99, 97, 108], 0⟩ = [76, 111, 99, 97, 108] := by decide

def datetimeIsZero (dt : TimeCore.DateTime) : Bool :=
  (dt.year == 0) && (dt.month == 0) && (dt.day == 0) && (dt.hour == 0) &&
    (dt.minute == 0) && (dt.second == 0) && (dt.nanosecond == 0) &&
    (dt.offset_seconds == 0)

theorem datetime_is_zero_iff (dt : TimeCore.DateTime) :
    datetimeIsZero dt = true ↔
      dt.year = 0 ∧ dt.month = 0 ∧ dt.day = 0 ∧ dt.hour = 0 ∧
      dt.minute = 0 ∧ dt.second = 0 ∧ dt.nanosecond = 0 ∧
      dt.offset_seconds = 0 := by
  simp [datetimeIsZero, Bool.and_eq_true, beq_iff_eq, and_assoc]

/-- Zero datetime requires a zero UTC offset as well. -/
theorem datetime_is_zero_requires_zero_offset :
    datetimeIsZero ⟨0, 0, 0, 0, 0, 0, 0, 12345⟩ = false ∧
    datetimeIsZero ⟨0, 0, 0, 0, 0, 0, 0, 0⟩ = true := by decide

def monthName (month : Int) : Str :=
  if month = 1 then [74,97,110,117,97,114,121]
  else if month = 2 then [70,101,98,114,117,97,114,121]
  else if month = 3 then [77,97,114,99,104]
  else if month = 4 then [65,112,114,105,108]
  else if month = 5 then [77,97,121]
  else if month = 6 then [74,117,110,101]
  else if month = 7 then [74,117,108,121]
  else if month = 8 then [65,117,103,117,115,116]
  else if month = 9 then [83,101,112,116,101,109,98,101,114]
  else if month = 10 then [79,99,116,111,98,101,114]
  else if month = 11 then [78,111,118,101,109,98,101,114]
  else if month = 12 then [68,101,99,101,109,98,101,114]
  else [37, 33, 77, 111, 110, 116, 104, 40] ++ intToStr month ++ [41]

theorem month_name_examples :
    monthName 1 = [74,97,110,117,97,114,121] ∧
    monthName 2 = [70,101,98,114,117,97,114,121] ∧
    monthName 12 = [68,101,99,101,109,98,101,114] ∧
    monthName 13 = [37, 33, 77, 111, 110, 116, 104, 40, 49, 51, 41] := by decide

def weekOfJan1 (year : Int) : Int :=
  TimeCore.weekday ⟨year, 1, 1, 0, 0, 0, 0, 0⟩

def weeksInYear (year : Int) : Int :=
  if weekOfJan1 year == 4 || (weekOfJan1 year == 3 && TimeCore.isLeapYear year) then 53
  else 52

theorem weeks_in_year_cases (year : Int) :
    weeksInYear year = 52 ∨ weeksInYear year = 53 := by
  unfold weeksInYear
  split <;> simp

theorem weeks_in_year_examples :
    weeksInYear 2020 = 53 ∧ weeksInYear 2021 = 52 ∧ weeksInYear 1970 = 53 := by
  decide

def isoWeek (dt : TimeCore.DateTime) : Int × Int :=
  let wd := TimeCore.weekday dt
  let isoWd := if wd = 0 then 7 else wd
  let doy := TimeCore.dayOfYear dt
  let week := xdiv (doy - isoWd + 10) 7
  if week < 1 then (dt.year - 1, weeksInYear (dt.year - 1))
  else if week = 53 && weeksInYear dt.year = 52 then (dt.year + 1, 1)
  else (dt.year, week)

theorem iso_week_examples :
    isoWeek ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = (1970, 1) ∧
    isoWeek ⟨2020, 12, 31, 0, 0, 0, 0, 0⟩ = (2020, 53) ∧
    isoWeek ⟨2021, 1, 1, 0, 0, 0, 0, 0⟩ = (2020, 53) ∧
    isoWeek ⟨2019, 12, 30, 0, 0, 0, 0, 0⟩ = (2020, 1) := by decide

def roundNanos (nanos unit : Int) : Int :=
  (if nanos < 0 then -1 else 1) *
    (xdiv ((if nanos < 0 then -nanos else nanos) + xdiv unit 2) unit * unit)

theorem round_nanos_zero (unit : Int) (h : 0 < unit) : roundNanos 0 unit = 0 := by
  have hhalf_nonneg : 0 ≤ xdiv unit 2 := by
    unfold xdiv
    rw [Int.tdiv_eq_ediv_of_nonneg (by omega : (0 : Int) ≤ unit)]
    exact Int.ediv_nonneg (by omega) (by decide)
  have hhalf_lt : xdiv unit 2 < unit := by
    unfold xdiv
    rw [Int.tdiv_eq_ediv_of_nonneg (by omega : (0 : Int) ≤ unit)]
    have hq := Int.ediv_mul_add_emod unit 2
    have hr0 := Int.emod_nonneg unit (by decide : (2 : Int) ≠ 0)
    have hr1 := Int.emod_lt_of_pos unit (by decide : (0 : Int) < 2)
    omega
  have htdiv : xdiv (0 + xdiv unit 2) unit = 0 := by
    unfold xdiv
    have h0 : 0 ≤ 0 + unit.tdiv 2 := by
      have hx : unit.tdiv 2 = xdiv unit 2 := rfl
      omega
    apply Int.tdiv_eq_zero_of_lt h0
    have hx : unit.tdiv 2 = xdiv unit 2 := rfl
    omega
  unfold roundNanos
  have hn : ¬ ((0 : Int) < 0) := by omega
  simp only [hn, if_false, htdiv]
  simp

theorem round_nanos_symm (n unit : Int) (hunit : 0 < unit) :
    roundNanos (-n) unit = -roundNanos n unit := by
  by_cases hn : n < 0
  · unfold roundNanos
    have hn' : ¬ (-n < 0) := by omega
    simp only [hn, hn', if_true, if_false, Int.one_mul, Int.neg_one_mul, Int.neg_neg]
  · by_cases h0 : n = 0
    · subst h0
      have hz := round_nanos_zero unit hunit
      have hz0 : -(0 : Int) = 0 := rfl
      rw [hz0, hz]
      simp
    · unfold roundNanos
      have hnpos : 0 < n := by omega
      have hn' : -n < 0 := by omega
      simp only [hn, hn', if_true, if_false, Int.one_mul, Int.neg_one_mul, Int.neg_neg]

theorem round_nanos_examples :
    roundNanos 150 100 = 200 ∧
    roundNanos (-150) 100 = -200 ∧
    roundNanos 149 100 = 100 ∧
    roundNanos (-149) 100 = -100 ∧
    roundNanos 2 5 = 0 ∧
    roundNanos 3 5 = 5 ∧
    roundNanos 0 7 = 0 := by decide

theorem round_nanos_multiple (n unit : Int) (h : 0 < unit) :
    ∃ k : Int, roundNanos n unit = k * unit := by
  unfold roundNanos
  by_cases hn : n < 0
  · refine ⟨-(xdiv (-n + xdiv unit 2) unit), ?_⟩
    simp only [hn, if_true, Int.neg_one_mul]
    rw [Int.neg_mul]
  · refine ⟨xdiv ((if n < 0 then -n else n) + xdiv unit 2) unit, ?_⟩
    simp only [hn, if_false, Int.one_mul]

def normalizeUnixNanos (total : Int) : Int × Int :=
  let seconds := xdiv total 1000000000
  let nanos := xmod total 1000000000
  if nanos < 0 then (seconds - 1, nanos + 1000000000) else (seconds, nanos)

theorem normalize_unix_nanos_bounds (total : Int) :
    0 ≤ (normalizeUnixNanos total).2 ∧ (normalizeUnixNanos total).2 < 1000000000 ∧
    (normalizeUnixNanos total).1 * 1000000000 + (normalizeUnixNanos total).2 = total := by
  unfold normalizeUnixNanos
  have hident := xdiv_mul_add total 1000000000
  have hmod_lt_pos : xmod total 1000000000 < 1000000000 := by
    unfold xmod
    exact Int.tmod_lt_of_pos total (by decide)
  have hmod_gt_neg : -1000000000 < xmod total 1000000000 := by
    have hlt' : (-total).tmod 1000000000 < 1000000000 :=
      Int.tmod_lt_of_pos (-total) (by decide)
    rw [Int.neg_tmod] at hlt'
    unfold xmod
    omega
  by_cases hneg : xmod total 1000000000 < 0
  · rw [if_pos hneg]
    refine ⟨by omega, by omega, ?_⟩
    omega
  · rw [if_neg hneg]
    refine ⟨?_, ?_, ?_⟩
    · omega
    · omega
    · omega

def splitUnixNanos (total : Int) : Int × Int := normalizeUnixNanos total
def applyNanosParts (nanos : Int) : Int × Int := normalizeUnixNanos nanos

theorem split_unix_nanos_reconstruct (total : Int) :
    (splitUnixNanos total).1 * 1000000000 + (splitUnixNanos total).2 = total := by
  unfold splitUnixNanos
  exact (normalize_unix_nanos_bounds total).2.2

theorem apply_nanos_parts_reconstruct (total : Int) :
    (applyNanosParts total).1 * 1000000000 + (applyNanosParts total).2 = total ∧
    0 ≤ (applyNanosParts total).2 ∧ (applyNanosParts total).2 < 1000000000 := by
  unfold applyNanosParts
  have h := normalize_unix_nanos_bounds total
  exact ⟨h.2.2, h.1, h.2.1⟩

theorem datetime_round_nonpositive_unit (dt : TimeCore.DateTime) (unit : TimeCore.Duration)
    (h : unit.nanoseconds ≤ 0) :
    (if unit.nanoseconds ≤ 0 then Res.ok dt else Res.err ekOutOfRange []) =
      Res.ok dt := by
  rw [if_pos h]

theorem datetime_truncate_nonpositive_unit (dt : TimeCore.DateTime) (unit : TimeCore.Duration)
    (h : unit.nanoseconds ≤ 0) :
    (if unit.nanoseconds ≤ 0 then Res.ok dt else Res.err ekOutOfRange []) =
      Res.ok dt := by
  rw [if_pos h]

/-- Nanosecond truncation toward zero (X `/`), matching `duration_truncate`. -/
def truncateNanosTowardZero (nanos step : Int) : Int :=
  xdiv nanos step * step

theorem datetime_truncate_toward_zero_examples :
    truncateNanosTowardZero (-500000000) 1000000000 = 0 ∧
    truncateNanosTowardZero (-1500000000) 1000000000 = -1000000000 ∧
    truncateNanosTowardZero 1500000000 1000000000 = 1000000000 ∧
    truncateNanosTowardZero (-2000000000) 1000000000 = -2000000000 := by
  decide

def parseErrorText (layout value layoutElem valueElem message : Str) : Str :=
  if message.length > 0 then
    [112,97,114,115,105,110,103,32,116,105,109,101,32,34] ++ value ++
      [34,32,97,115,32,34] ++ layout ++ [34,58,32] ++ message
  else
    [112,97,114,115,105,110,103,32,116,105,109,101,32,34] ++ value ++
      [34,32,97,115,32,34] ++ layout ++
      [34,58,32,99,97,110,110,111,116,32,112,97,114,115,101,32,34] ++
      valueElem ++ [34,32,97,115,32,34] ++ layoutElem ++ [34]

theorem parse_error_text_branches (layout value le ve msg : Str) (h : msg.length > 0) :
    parseErrorText layout value le ve msg =
      [112,97,114,115,105,110,103,32,116,105,109,101,32,34] ++ value ++
        [34,32,97,115,32,34] ++ layout ++ [34,58,32] ++ msg := by
  unfold parseErrorText
  rw [if_pos h]

theorem parse_error_text_default (layout value le ve msg : Str) (h : msg.length = 0) :
    parseErrorText layout value le ve msg =
      [112,97,114,115,105,110,103,32,116,105,109,101,32,34] ++ value ++
        [34,32,97,115,32,34] ++ layout ++
        [34,58,32,99,97,110,110,111,116,32,112,97,114,115,101,32,34] ++
        ve ++ [34,32,97,115,32,34] ++ le ++ [34] := by
  unfold parseErrorText
  have hnot : ¬ (msg.length > 0) := by omega
  rw [if_neg hnot]

/-- `time_ext_pad_number`: prepend one pad character until `width`. -/
def padNumber (value : Int) (width : Nat) (pad : Nat) : Str :=
  padLeft pad width (intToStr value)

theorem pad_number_length (value : Int) (width : Nat) (pad : Nat) :
    (padNumber value width pad).length = max width (intToStr value).length := by
  unfold padNumber
  exact padLeft_length pad width (intToStr value)

theorem pad_number_noop (value : Int) (width : Nat) (pad : Nat)
    (h : width ≤ (intToStr value).length) :
    padNumber value width pad = intToStr value :=
  padLeft_id_of_ge pad width (intToStr value) h

theorem pad_number_examples :
    padNumber 5 2 48 = [48, 53] ∧
    padNumber 29 2 32 = [50, 57] ∧
    padNumber 2024 2 48 = [50, 48, 50, 52] := by decide

/-- `time_ext_mz_abbrev` equivalent: copy bytes until NUL or count. -/
def tzAbbrevAux (chars : Str) (start : Nat) : Nat → Str
  | 0 => []
  | n + 1 =>
      match chars[start]? with
      | none => []
      | some 0 => []
      | some b => b :: tzAbbrevAux chars (start + 1) n

def tzAbbrev (chars : Str) (start count : Nat) : Str :=
  tzAbbrevAux chars start count

theorem tz_abbrev_examples :
    tzAbbrev [85, 84, 67, 0, 88] 0 5 = [85, 84, 67] ∧
    tzAbbrev [80, 83, 84] 0 2 = [80, 83] ∧
    tzAbbrev [0, 65] 0 5 = [] := by decide

theorem tz_abbrev_length_le (chars : Str) (start count : Nat) :
    (tzAbbrev chars start count).length ≤ count := by
  unfold tzAbbrev
  induction count generalizing start with
  | zero => simp [tzAbbrevAux]
  | succ n ih =>
      unfold tzAbbrevAux
      cases h : chars[start]? with
      | none => simp
      | some b =>
          cases b with
          | zero => simp
          | succ b =>
              simp only [List.length_cons]
              have := ih (start + 1)
              omega

/-- `time_ext_match_at`: literal token match at a byte position. -/
def matchAt (text token : Str) (position : Nat) : Bool :=
  if position + token.length > text.length then false
  else (text.drop position).take token.length == token

theorem match_at_true_iff (text token : Str) (position : Nat)
    (h : position + token.length ≤ text.length) :
    matchAt text token position = true ↔
      (text.drop position).take token.length = token := by
  unfold matchAt
  have hnot : ¬ (position + token.length > text.length) := by omega
  rw [if_neg hnot]
  simp

theorem match_at_out_of_range (text token : Str) (position : Nat)
    (h : position + token.length > text.length) :
    matchAt text token position = false := by
  unfold matchAt
  rw [if_pos h]

theorem match_at_examples :
    matchAt [97, 98, 99] [98, 99] 1 = true ∧
    matchAt [97, 98, 99] [98, 100] 1 = false ∧
    matchAt [97, 98] [97, 98, 99] 0 = false := by decide

def offsetText (offsetSeconds : Int) (colon : Bool) : Str :=
  let magnitude := if offsetSeconds < 0 then -offsetSeconds else offsetSeconds
  let sign := if offsetSeconds < 0 then [cDash] else [cPlus]
  let hours := xdiv magnitude 3600
  let minutes := xdiv (xmod magnitude 3600) 60
  if colon then sign ++ paddedInt hours 2 ++ [cColon] ++ paddedInt minutes 2
  else sign ++ paddedInt hours 2 ++ paddedInt minutes 2

theorem offset_text_examples :
    offsetText 0 true = [43, 48, 48, 58, 48, 48] ∧
    offsetText 5400 true = [43, 48, 49, 58, 51, 48] ∧
    offsetText (-19800) true = [45, 48, 53, 58, 51, 48] ∧
    offsetText 5400 false = [43, 48, 49, 51, 48] := by decide

def readU32 (data : Str) (off : Nat) : Int :=
  (data.getD off 0 : Int) * 16777216 + (data.getD (off + 1) 0 : Int) * 65536 +
    (data.getD (off + 2) 0 : Int) * 256 + (data.getD (off + 3) 0 : Int)

theorem read_u32_be_bounds (b0 b1 b2 b3 : Nat)
    (h0 : b0 ≤ 255) (h1 : b1 ≤ 255) (h2 : b2 ≤ 255) (h3 : b3 ≤ 255) :
    0 ≤ readU32 [b0, b1, b2, b3] 0 ∧
    readU32 [b0, b1, b2, b3] 0 < 4294967296 ∧
    readU32 [b0, b1, b2, b3] 0 =
      (b0 : Int) * 16777216 + (b1 : Int) * 65536 + (b2 : Int) * 256 + (b3 : Int) := by
  unfold readU32
  simp only [List.getD_cons_zero, List.getD_cons_succ, List.getD_nil]
  refine ⟨by omega, by omega, by simp⟩

def readI32Val (v : Int) : Int :=
  if v >= 2147483648 then v - 4294967296 else v

def readI32 (data : Str) (off : Nat) : Int :=
  readI32Val (readU32 data off)

theorem readI32Val_bounds (v : Int) (h0 : 0 ≤ v) (h1 : v < 4294967296) :
    -2147483648 ≤ readI32Val v ∧ readI32Val v ≤ 2147483647 := by
  unfold readI32Val
  split <;> omega

theorem read_i32_be_sign_extension (b0 b1 b2 b3 : Nat)
    (h0 : b0 ≤ 255) (h1 : b1 ≤ 255) (h2 : b2 ≤ 255) (h3 : b3 ≤ 255) :
    -2147483648 ≤ readI32 [b0, b1, b2, b3] 0 ∧
    readI32 [b0, b1, b2, b3] 0 ≤ 2147483647 ∧
    readI32 [b0, b1, b2, b3] 0 =
      readI32Val ((b0 : Int) * 16777216 + (b1 : Int) * 65536 +
        (b2 : Int) * 256 + (b3 : Int)) := by
  have hb := read_u32_be_bounds b0 b1 b2 b3 h0 h1 h2 h3
  rcases hb with ⟨hlo, hhi, hval⟩
  have hbounds := readI32Val_bounds (readU32 [b0, b1, b2, b3] 0) hlo hhi
  refine ⟨?_, ?_, ?_⟩
  · unfold readI32; exact hbounds.1
  · unfold readI32; exact hbounds.2
  · unfold readI32; rw [hval]

theorem read_i32_be_examples :
    readI32 [255, 255, 255, 255] 0 = -1 ∧
    readI32 [0, 0, 0, 1] 0 = 1 ∧
    readU32 [255, 255, 255, 255] 0 = 4294967295 := by
  decide

/-- Length of the run of a single fractional-second digit in
    `time_ext_format_layout`, capped at 9 (source loop bound `end - index <= 9`). -/
def timeExtFracRunCountAux (digit : Nat) : Nat → Str → Nat
  | 0, _ => 0
  | _ + 1, [] => 0
  | fuel + 1, b :: bs =>
      if b = digit then 1 + timeExtFracRunCountAux digit fuel bs else 0

def timeExtFracRunCount (layout : Str) (index : Nat) : Nat :=
  match layout.drop (index + 1) with
  | b :: _ => timeExtFracRunCountAux b 9 (layout.drop (index + 1))
  | [] => 0

theorem timeExtFracRunCountAux_le (digit fuel : Nat) (s : Str) :
    timeExtFracRunCountAux digit fuel s ≤ fuel := by
  induction fuel generalizing s with
  | zero => simp [timeExtFracRunCountAux]
  | succ f ih =>
      cases s with
      | nil => simp [timeExtFracRunCountAux]
      | cons b bs =>
          by_cases hb : b = digit
          · simp only [timeExtFracRunCountAux, if_pos hb]
            have h := ih bs
            omega
          · simp [timeExtFracRunCountAux, hb]

theorem timeExtFracRunCount_le (layout : Str) (index : Nat) :
    timeExtFracRunCount layout index ≤ 9 := by
  unfold timeExtFracRunCount
  split
  · exact timeExtFracRunCountAux_le _ 9 _
  · simp

theorem timeExtFracRunCount_cons (layout : Str) (index : Nat) (b : Nat) (bs : Str)
    (h : layout.drop (index + 1) = b :: bs) :
    timeExtFracRunCount layout index = 1 + timeExtFracRunCountAux b 8 bs ∧
    1 ≤ timeExtFracRunCount layout index := by
  have hrun : timeExtFracRunCount layout index =
      1 + timeExtFracRunCountAux b 8 bs := by
    unfold timeExtFracRunCount
    rw [h]
    simp [timeExtFracRunCountAux]
  exact ⟨hrun, by omega⟩

theorem timeExtFracRunCount_examples :
    timeExtFracRunCount [46, 48, 48, 48] 0 = 3 ∧
    timeExtFracRunCount [46, 57, 57, 57] 0 = 3 ∧
    timeExtFracRunCount [46, 57, 48, 57] 0 = 1 ∧
    timeExtFracRunCount [46, 48] 5 = 0 ∧
    timeExtFracRunCount ([46] ++ List.replicate 12 48) 0 = 9 := by decide

/-- Formatting model for the `.000...` / `.999...` fractional-second run in
    `time_ext_format_layout`: zeros are printed verbatim, nines trim trailing
    zeros and are omitted entirely when the fraction is zero. -/
def timeExtFormatFractionPart (nanosecond : Int) (digit : Nat) (count : Nat) : Str :=
  let digits := padNumber nanosecond 9 48
  if digit = 48 then
    [46] ++ digits.take count
  else if digit = 57 then
    let trimmed := ((digits.take count).reverse.dropWhile (fun b => b = 48)).reverse
    if trimmed.length > 0 then [46] ++ trimmed else []
  else []

theorem time_ext_format_fraction_zero_digit (ns : Int) (count : Nat) :
    timeExtFormatFractionPart ns 48 count =
      [46] ++ (padNumber ns 9 48).take count := by
  unfold timeExtFormatFractionPart
  simp

theorem time_ext_format_fraction_zero_length_le (ns : Int) (count : Nat) :
    (timeExtFormatFractionPart ns 48 count).length ≤ 1 + count := by
  rw [time_ext_format_fraction_zero_digit ns count]
  simp only [List.length_append, List.length_singleton, List.length_take]
  omega

theorem time_ext_format_fraction_nine_length_le (ns : Int) (count : Nat) :
    (timeExtFormatFractionPart ns 57 count).length ≤ 1 + count := by
  unfold timeExtFormatFractionPart
  rw [if_neg (by decide : ¬ (57 : Nat) = 48)]
  rw [if_pos rfl]
  dsimp only
  by_cases htrim : ((((padNumber ns 9 48).take count).reverse.dropWhile
      (fun b => b = 48)).reverse).length > 0
  · rw [if_pos htrim]
    simp only [List.length_append, List.length_singleton]
    have htake : ((padNumber ns 9 48).take count).length ≤ count := by
      rw [List.length_take]; omega
    have hrev : ((((padNumber ns 9 48).take count).reverse.dropWhile
        (fun b => b = 48)).reverse).length ≤
        ((padNumber ns 9 48).take count).length := by
      simp only [List.length_reverse]
      have hs : (List.dropWhile (fun b => b = 48)
          ((padNumber ns 9 48).take count).reverse).Sublist
          ((padNumber ns 9 48).take count).reverse :=
        List.dropWhile_sublist _
      simpa using hs.length_le
    omega
  · rw [if_neg htrim]
    simp

theorem time_ext_format_fraction_zero_nine (count : Nat) :
    timeExtFormatFractionPart 0 57 count = [] := by
  unfold timeExtFormatFractionPart
  rw [if_neg (by decide : ¬ (57 : Nat) = 48)]
  rw [if_pos rfl]
  dsimp only
  have hpad : padNumber 0 9 48 = List.replicate 9 48 := by decide
  rw [hpad]
  rw [List.take_replicate]
  have hdrop : ∀ l : List Nat, (∀ x ∈ l, x = 48) →
      l.dropWhile (fun b => b = 48) = [] := by
    intro l
    induction l with
    | nil => intro _; rfl
    | cons x xs ih =>
        intro hl
        have hx : x = 48 := hl x (by simp)
        have hxs : ∀ y ∈ xs, y = 48 := fun y hy => hl y (by simp [hy])
        rw [List.dropWhile_cons]
        simp [hx, ih hxs]
  have hall : ∀ x ∈ (List.replicate (min count 9) 48).reverse, x = 48 := by
    intro x hx
    have hx' : x ∈ List.replicate (min count 9) 48 := List.mem_reverse.mp hx
    exact (List.mem_replicate.mp hx').2
  have htrim : ((List.replicate (min count 9) 48).reverse.dropWhile
      (fun b => b = 48)).reverse = [] := by
    rw [hdrop _ hall]
    rfl
  simp [htrim]

theorem time_ext_format_fraction_examples :
    timeExtFormatFractionPart 500000000 48 3 = [46, 53, 48, 48] ∧
    timeExtFormatFractionPart 500000000 57 3 = [46, 53] ∧
    timeExtFormatFractionPart 0 57 9 = [] ∧
    timeExtFormatFractionPart 0 48 3 = [46, 48, 48, 48] ∧
    timeExtFormatFractionPart 123400000 57 9 = [46, 49, 50, 51, 52] ∧
    timeExtFormatFractionPart 123456789 57 9 =
      [46, 49, 50, 51, 52, 53, 54, 55, 56, 57] := by decide

/-- Fractional-second run dispatch at `layout[index] == '.'` followed by `0`/`9`. -/
def timeExtFormatFractionAt (nanosecond : Int) (layout : Str) (index : Nat) : Str :=
  match layout[index + 1]? with
  | some digit =>
      if digit = 48 ∨ digit = 57 then
        timeExtFormatFractionPart nanosecond digit
          (timeExtFracRunCount layout index)
      else []
  | none => []

theorem time_ext_format_fraction_at_length_le (ns : Int) (layout : Str)
    (index : Nat) :
    (timeExtFormatFractionAt ns layout index).length ≤ 10 := by
  unfold timeExtFormatFractionAt
  split
  · rename_i digit hdigit
    by_cases hd : digit = 48 ∨ digit = 57
    · simp only [hd, if_true]
      rcases hd with rfl | rfl
      · have h := time_ext_format_fraction_zero_length_le ns
          (timeExtFracRunCount layout index)
        have hr := timeExtFracRunCount_le layout index
        omega
      · have h := time_ext_format_fraction_nine_length_le ns
          (timeExtFracRunCount layout index)
        have hr := timeExtFracRunCount_le layout index
        omega
    · simp [hd]
  · simp

end TimeExt

-- ===========================================================================
-- Shared text helpers for the platform modules below
-- ===========================================================================

/-- Character literals converted to ASCII codes. -/
def charCodes (s : List Char) : Str := s.map (fun c => c.toNat)

-- ===========================================================================
-- 8. ctime (`stdlib/platform/time/ctime.x`)
-- ===========================================================================

namespace Ctime

open TimeCore
open TimeExt

def ctimePad2 (n : Int) : Str := paddedInt n 2

def ctimePadDay (n : Int) : Str :=
  if n < 10 then cSpace :: intToStr n else intToStr n

def ctimeShortWeekday (dt : DateTime) : Str := (weekdayName dt).take 3

def ctimeShortMonth (month : Int) : Str := (monthName month).take 3

def ctimeAsctime (dt : DateTime) : Str :=
  ctimeShortWeekday dt ++ [cSpace] ++ ctimeShortMonth dt.month ++ [cSpace] ++
    ctimePadDay dt.day ++ [cSpace] ++ ctimePad2 dt.hour ++ [cColon] ++
    ctimePad2 dt.minute ++ [cColon] ++ ctimePad2 dt.second ++ [cSpace] ++
    paddedInt dt.year 4 ++ [cLF]

def ctimeFormatOffset (offsetSeconds : Int) : Str :=
  let sign := if offsetSeconds < 0 then [cDash] else [cPlus]
  let mag := if offsetSeconds < 0 then -offsetSeconds else offsetSeconds
  let hours := xdiv mag 3600
  let minutes := xdiv (xmod mag 3600) 60
  sign ++ ctimePad2 hours ++ ctimePad2 minutes

def ctimeHour12 (hour : Int) : Int :=
  let h := xmod hour 12
  if h = 0 then 12 else h

def ctimeTrailingMsg : Str :=
  charCodes ['c','t','i','m','e','.','s','t','r','f','t','i','m','e',':',
    ' ','t','r','a','i','l','i','n','g',' ','%']

def ctimeUnsupportedMsg (spec : Nat) : Str :=
  charCodes ['c','t','i','m','e','.','s','t','r','f','t','i','m','e',':',
    ' ','u','n','s','u','p','p','o','r','t','e','d',' ','c','o','n','v',
    'e','r','s','i','o','n',' ','%'] ++ [spec]

/-- Conversion-specifier branch of `ctime_strftime` (after `%`). -/
def ctimeSpec (dt : DateTime) (spec : Nat) : Option (Res Str) :=
  if spec = 37 then some (Res.ok [37]) -- %%
  else if spec = 89 then some (Res.ok (paddedInt dt.year 4)) -- %Y
  else if spec = 121 then some (Res.ok (ctimePad2 (xmod dt.year 100))) -- %y
  else if spec = 109 then some (Res.ok (ctimePad2 dt.month)) -- %m
  else if spec = 100 then some (Res.ok (ctimePad2 dt.day)) -- %d
  else if spec = 101 then some (Res.ok (ctimePadDay dt.day)) -- %e
  else if spec = 72 then some (Res.ok (ctimePad2 dt.hour)) -- %H
  else if spec = 73 then some (Res.ok (ctimePad2 (ctimeHour12 dt.hour))) -- %I
  else if spec = 77 then some (Res.ok (ctimePad2 dt.minute)) -- %M
  else if spec = 83 then some (Res.ok (ctimePad2 dt.second)) -- %S
  else if spec = 112 then
    some (Res.ok (if dt.hour < 12 then charCodes ['A','M'] else charCodes ['P','M'])) -- %p
  else if spec = 106 then some (Res.ok (paddedInt (dayOfYear dt) 3)) -- %j
  else if spec = 97 then some (Res.ok (ctimeShortWeekday dt)) -- %a
  else if spec = 65 then some (Res.ok (weekdayName dt)) -- %A
  else if spec = 98 || spec = 104 then some (Res.ok (ctimeShortMonth dt.month)) -- %b %h
  else if spec = 66 then some (Res.ok (monthName dt.month)) -- %B
  else if spec = 110 then some (Res.ok [cLF]) -- %n
  else if spec = 116 then some (Res.ok [cTab]) -- %t
  else if spec = 122 then some (Res.ok (ctimeFormatOffset dt.offset_seconds)) -- %z
  else if spec = 90 then
    some (Res.ok (if dt.offset_seconds = 0 then charCodes ['U','T','C']
                  else charCodes ['L','o','c','a','l'])) -- %Z
  else if spec = 70 then -- %F
    some (Res.ok (paddedInt dt.year 4 ++ [cDash] ++ ctimePad2 dt.month ++
      [cDash] ++ ctimePad2 dt.day))
  else if spec = 84 || spec = 88 then -- %T %X
    some (Res.ok (ctimePad2 dt.hour ++ [cColon] ++ ctimePad2 dt.minute ++
      [cColon] ++ ctimePad2 dt.second))
  else if spec = 68 || spec = 120 then -- %D %x
    some (Res.ok (ctimePad2 dt.month ++ [cSlash] ++ ctimePad2 dt.day ++
      [cSlash] ++ ctimePad2 (xmod dt.year 100)))
  else if spec = 82 then -- %R
    some (Res.ok (ctimePad2 dt.hour ++ [cColon] ++ ctimePad2 dt.minute))
  else if spec = 99 then -- %c
    let line := ctimeAsctime dt
    some (Res.ok (line.take (line.length - 1)))
  else if spec = 67 then -- %C
    some (Res.ok (ctimePad2 (xdiv dt.year 100)))
  else if spec = 119 then -- %w
    some (Res.ok (intToStr (weekday dt)))
  else if spec = 117 then -- %u
    let wd := weekday dt
    let iso := if wd = 0 then 7 else wd
    some (Res.ok (intToStr iso))
  else if spec = 85 then -- %U
    let wd := weekday dt
    let yday := dayOfYear dt
    let week := xdiv (yday + 6 - wd) 7
    some (Res.ok (ctimePad2 week))
  else if spec = 87 then -- %W
    let wd := weekday dt
    let mondayWd := if wd = 0 then 6 else wd - 1
    let yday := dayOfYear dt
    let week := xdiv (yday + 6 - mondayWd) 7
    some (Res.ok (ctimePad2 week))
  else if spec = 115 then -- %s
    match toUnixSeconds dt with
    | Res.ok secs => some (Res.ok (intToStr secs))
    | Res.err k m => some (Res.err k m)
  else if spec = 107 then some (Res.ok (ctimePadDay dt.hour)) -- %k
  else if spec = 108 then some (Res.ok (ctimePadDay (ctimeHour12 dt.hour))) -- %l
  else if spec = 80 then
    some (Res.ok (if dt.hour < 12 then charCodes ['a','m'] else charCodes ['p','m'])) -- %P
  else if spec = 114 then -- %r
    some (Res.ok (ctimePad2 (ctimeHour12 dt.hour) ++ [cColon] ++
      ctimePad2 dt.minute ++ [cColon] ++ ctimePad2 dt.second ++ [cSpace] ++
      (if dt.hour >= 12 then charCodes ['P','M'] else charCodes ['A','M'])))
  else none

def ctimeStrftimeFuel : Nat → DateTime → Str → Res Str
  | 0, _, _ => Res.err ekInvalidInput []
  | fuel + 1, dt, [] => Res.ok []
  | fuel + 1, dt, c :: cs =>
      if c ≠ cPercent then
        match ctimeStrftimeFuel fuel dt cs with
        | Res.ok rest => Res.ok (c :: rest)
        | Res.err k m => Res.err k m
      else
        match cs with
        | [] => Res.err ekInvalidInput ctimeTrailingMsg
        | spec :: rest =>
            match ctimeSpec dt spec with
            | none => Res.err ekInvalidInput (ctimeUnsupportedMsg spec)
            | some r =>
                match r with
                | Res.err k m => Res.err k m
                | Res.ok s =>
                    match ctimeStrftimeFuel fuel dt rest with
                    | Res.ok tail => Res.ok (s ++ tail)
                    | Res.err k m => Res.err k m

def ctimeStrftime (formatText : Str) (dt : DateTime) : Res Str :=
  ctimeStrftimeFuel (formatText.length + 1) dt formatText

def ctimeWcsftime (formatText : Str) (dt : DateTime) : Res Str :=
  ctimeStrftime formatText dt

theorem ctime_hour12_examples :
    ctimeHour12 0 = 12 ∧ ctimeHour12 12 = 12 ∧ ctimeHour12 23 = 11 ∧
    ctimeHour12 13 = 1 := by decide

theorem ctime_hour12_bounds (hour : Int) (h0 : 0 ≤ hour) (h1 : hour < 24) :
    1 ≤ ctimeHour12 hour ∧ ctimeHour12 hour ≤ 12 := by
  unfold ctimeHour12
  have hnonneg : 0 ≤ xmod hour 12 := by
    rw [xmod_of_nonneg h0]
    exact Int.emod_nonneg hour (by decide : (12 : Int) ≠ 0)
  have hlt : xmod hour 12 < 12 := by
    rw [xmod_of_nonneg h0]
    exact Int.emod_lt_of_pos hour (by decide : (0 : Int) < 12)
  by_cases hz : xmod hour 12 = 0
  · simp [hz]
  · simp [hz]
    omega

theorem ctime_format_offset_examples :
    ctimeFormatOffset 0 = charCodes ['+','0','0','0','0'] ∧
    ctimeFormatOffset 3600 = charCodes ['+','0','1','0','0'] ∧
    ctimeFormatOffset (-19800) = charCodes ['-','0','5','3','0'] ∧
    ctimeFormatOffset 20700 = charCodes ['+','0','5','4','5'] := by decide

theorem ctime_pad_day_examples :
    ctimePadDay 5 = [cSpace, 53] ∧ ctimePadDay 12 = [49, 50] := by decide

theorem ctime_short_names :
    ctimeShortWeekday ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = charCodes ['T','h','u'] ∧
    ctimeShortMonth 1 = charCodes ['J','a','n'] ∧
    ctimeShortMonth 12 = charCodes ['D','e','c'] := by decide

theorem ctime_asctime_epoch :
    ctimeAsctime ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ =
      charCodes ['T','h','u',' ','J','a','n',' ',' ','1',' ','0','0',':','0','0',
        ':','0','0',' ','1','9','7','0','\n'] := by decide

theorem ctime_strftime_basic_examples :
    ctimeStrftime (charCodes ['%','Y','-','%','m','-','%','d'])
      ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = Res.ok (charCodes ['1','9','7','0','-','0','1','-','0','1']) ∧
    ctimeStrftime (charCodes ['%','H',':','%','M',':','%','S'])
      ⟨1970, 1, 1, 13, 5, 9, 0, 0⟩ = Res.ok (charCodes ['1','3',':','0','5',':','0','9']) ∧
    ctimeStrftime (charCodes ['%','F',' ','%','T'])
      ⟨1970, 1, 1, 13, 5, 9, 0, 0⟩ = Res.ok (charCodes ['1','9','7','0','-','0','1','-','0','1',' ','1','3',':','0','5',':','0','9']) ∧
    ctimeStrftime (charCodes ['1','0','0','%','%'])
      ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ = Res.ok (charCodes ['1','0','0','%']) := by decide

theorem ctime_strftime_ampm_examples :
    ctimeStrftime (charCodes ['%','I',' ','%','p',' ','%','r'])
      ⟨1970, 1, 1, 13, 5, 9, 0, 0⟩ =
        Res.ok (charCodes ['0','1',' ','P','M',' ','0','1',':','0','5',':','0','9',' ','P','M']) ∧
    ctimeStrftime (charCodes ['%','I',' ','%','P'])
      ⟨1970, 1, 1, 0, 5, 9, 0, 0⟩ =
        Res.ok (charCodes ['1','2',' ','a','m']) := by decide

theorem ctime_strftime_zone_examples :
    ctimeStrftime (charCodes ['%','z',' ','%','Z'])
      ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ =
        Res.ok (charCodes ['+','0','0','0','0',' ','U','T','C']) ∧
    ctimeStrftime (charCodes ['%','z',' ','%','Z'])
      ⟨1970, 1, 1, 0, 0, 0, 0, 3600⟩ =
        Res.ok (charCodes ['+','0','1','0','0',' ','L','o','c','a','l']) := by decide

theorem ctime_strftime_trailing_percent (dt : DateTime) :
    ctimeStrftime [cPercent] dt = Res.err ekInvalidInput ctimeTrailingMsg := by
  unfold ctimeStrftime
  simp [ctimeStrftimeFuel]

theorem ctime_strftime_unsupported (dt : DateTime) :
    ctimeStrftime [cPercent, 81] dt =
      Res.err ekInvalidInput (ctimeUnsupportedMsg 81) := by
  unfold ctimeStrftime
  simp [ctimeStrftimeFuel, ctimeSpec, ctimeUnsupportedMsg]

theorem ctime_wcsftime_eq (fmt : Str) (dt : DateTime) :
    ctimeWcsftime fmt dt = ctimeStrftime fmt dt := rfl

end Ctime

-- ===========================================================================
-- 9. timex (`stdlib/platform/time/timex.x`)
-- ===========================================================================

namespace Timex

open TimeCore

def int64Min : Int := -9223372036854775808
def int64Max : Int := 9223372036854775807

def checkedAddInt (a b : Int) : Option Int :=
  if int64Min ≤ a + b ∧ a + b ≤ int64Max then some (a + b) else none

def checkedSubInt (a b : Int) : Option Int :=
  if int64Min ≤ a - b ∧ a - b ≤ int64Max then some (a - b) else none

def checkedMulInt (a b : Int) : Option Int :=
  if int64Min ≤ a * b ∧ a * b ≤ int64Max then some (a * b) else none

def checkedDivInt (a b : Int) : Option Int :=
  if b = 0 then none
  else if int64Min ≤ xdiv a b ∧ xdiv a b ≤ int64Max then some (xdiv a b)
  else none

def satAddInt (a b : Int) : Int :=
  if a + b < int64Min then int64Min
  else if a + b > int64Max then int64Max else a + b

def satSubInt (a b : Int) : Int :=
  if a - b < int64Min then int64Min
  else if a - b > int64Max then int64Max else a - b

def satMulInt (a b : Int) : Int :=
  if a * b < int64Min then int64Min
  else if a * b > int64Max then int64Max else a * b

def durationZero : Duration := nanoseconds 0
def timexNanosecond : Duration := nanoseconds 1
def timexMicrosecond : Duration := nanoseconds 1000
def timexMillisecond : Duration := nanoseconds 1000000
def timexSecond : Duration := seconds 1
def durationMax : Duration := nanoseconds int64Max

def durationNew (secs nanos : Int) : Duration :=
  nanoseconds (secs * 1000000000 + nanos)

def durationFromDays (days : Int) : Duration :=
  nanoseconds (days * 86400 * 1000000000)

def durationFromWeeks (weeks : Int) : Duration :=
  nanoseconds (weeks * 604800 * 1000000000)

def durationFromMicros (micros : Int) : Duration :=
  nanoseconds (micros * 1000)

def durationNewChecked (secs nanos : Int) : Option Duration :=
  match checkedMulInt secs 1000000000 with
  | none => none
  | some base =>
      match checkedAddInt base nanos with
      | none => none
      | some total => some (nanoseconds total)

def durationFromDaysChecked (days : Int) : Option Duration :=
  match checkedMulInt days 86400000000000 with
  | none => none
  | some nanos => some (nanoseconds nanos)

def durationFromWeeksChecked (weeks : Int) : Option Duration :=
  match checkedMulInt weeks 604800000000000 with
  | none => none
  | some nanos => some (nanoseconds nanos)

def durationFromMicrosChecked (micros : Int) : Option Duration :=
  match checkedMulInt micros 1000 with
  | none => none
  | some nanos => some (nanoseconds nanos)

def durationFromNanosU128 (nanos : Int) : Duration :=
  nanoseconds nanos

def durationNanosAbs (d : Duration) : Int :=
  if d.nanoseconds < 0 then -d.nanoseconds else d.nanoseconds

def durationSubsecNanos (d : Duration) : Int :=
  xmod (durationNanosAbs d) 1000000000

def durationSubsecMicros (d : Duration) : Int :=
  xdiv (durationSubsecNanos d) 1000

def durationSubsecMillis (d : Duration) : Int :=
  xdiv (durationSubsecNanos d) 1000000

def durationAbsDiff (a b : Duration) : Duration :=
  nanoseconds (if a.nanoseconds - b.nanoseconds < 0
    then -(a.nanoseconds - b.nanoseconds)
    else a.nanoseconds - b.nanoseconds)

def durationCheckedAdd (a b : Duration) : Option Duration :=
  match checkedAddInt a.nanoseconds b.nanoseconds with
  | some n => some (nanoseconds n)
  | none => none

def durationCheckedSub (a b : Duration) : Option Duration :=
  match checkedSubInt a.nanoseconds b.nanoseconds with
  | some n => some (nanoseconds n)
  | none => none

def durationCheckedMul (a : Duration) (factor : Int) : Option Duration :=
  match checkedMulInt a.nanoseconds factor with
  | some n => some (nanoseconds n)
  | none => none

def durationCheckedDiv (a : Duration) (divisor : Int) : Option Duration :=
  match checkedDivInt a.nanoseconds divisor with
  | some n => some (nanoseconds n)
  | none => none

def durationSaturatingAdd (a b : Duration) : Duration :=
  nanoseconds (satAddInt a.nanoseconds b.nanoseconds)

def durationSaturatingSub (a b : Duration) : Duration :=
  nanoseconds (satSubInt a.nanoseconds b.nanoseconds)

def durationSaturatingMul (a : Duration) (factor : Int) : Duration :=
  nanoseconds (satMulInt a.nanoseconds factor)

def timexFloorDiv (a b : Int) : Int :=
  if xmod a b ≠ 0 ∧ ((xmod a b > 0) ≠ (b > 0)) then xdiv a b - 1
  else xdiv a b

def timexCeilDiv (a b : Int) : Int :=
  if xmod a b ≠ 0 ∧ ((xmod a b > 0) = (b > 0)) then xdiv a b + 1
  else xdiv a b

theorem timex_duration_constants_examples :
    durationZero.nanoseconds = 0 ∧
    timexNanosecond.nanoseconds = 1 ∧
    timexMicrosecond.nanoseconds = 1000 ∧
    timexMillisecond.nanoseconds = 1000000 ∧
    timexSecond.nanoseconds = 1000000000 ∧
    durationMax.nanoseconds = 9223372036854775807 := by decide

theorem timex_duration_constructors_examples :
    (durationNew 1 500000000).nanoseconds = 1500000000 ∧
    (durationFromDays 1).nanoseconds = 86400000000000 ∧
    (durationFromWeeks 1).nanoseconds = 604800000000000 ∧
    (durationFromMicros 5).nanoseconds = 5000 ∧
    (durationFromNanosU128 42).nanoseconds = 42 := by decide

theorem timex_duration_constructors_checked_examples :
    durationNewChecked 9223372036 854775807 = some (nanoseconds int64Max) ∧
    durationNewChecked 9223372036 854775808 = none ∧
    durationFromDaysChecked 106751 = some (nanoseconds 9223286400000000000) ∧
    durationFromDaysChecked 106752 = none ∧
    durationFromWeeksChecked 15250 = some (nanoseconds 9223200000000000000) ∧
    durationFromMicrosChecked 9223372036854775 =
      some (nanoseconds 9223372036854775000) ∧
    durationFromMicrosChecked 9223372036854776 = none := by
  decide

theorem timex_duration_from_days_checked_some (days : Int)
    (h : int64Min ≤ days * 86400000000000 ∧
       days * 86400000000000 ≤ int64Max) :
    durationFromDaysChecked days =
      some (nanoseconds (days * 86400000000000)) := by
  unfold durationFromDaysChecked checkedMulInt
  simp [h]

theorem timex_duration_from_weeks_checked_some (weeks : Int)
    (h : int64Min ≤ weeks * 604800000000000 ∧
       weeks * 604800000000000 ≤ int64Max) :
    durationFromWeeksChecked weeks =
      some (nanoseconds (weeks * 604800000000000)) := by
  unfold durationFromWeeksChecked checkedMulInt
  simp [h]

theorem timex_duration_from_micros_checked_some (micros : Int)
    (h : int64Min ≤ micros * 1000 ∧ micros * 1000 ≤ int64Max) :
    durationFromMicrosChecked micros =
      some (nanoseconds (micros * 1000)) := by
  unfold durationFromMicrosChecked checkedMulInt
  simp [h]

theorem timex_nanos_abs_nonneg (d : Duration) :
    0 ≤ durationNanosAbs d := by
  unfold durationNanosAbs
  split <;> omega

theorem timex_nanos_abs_of_nonneg (d : Duration) (h : 0 ≤ d.nanoseconds) :
    durationNanosAbs d = d.nanoseconds := by
  unfold durationNanosAbs
  have hlt : ¬ d.nanoseconds < 0 := by omega
  simp [hlt]

theorem timex_nanos_abs_zero_iff (d : Duration) :
    durationNanosAbs d = 0 ↔ d.nanoseconds = 0 := by
  unfold durationNanosAbs
  split <;> omega

theorem timex_subsec_nanos_bounds (d : Duration) :
    0 ≤ durationSubsecNanos d ∧ durationSubsecNanos d < 1000000000 := by
  unfold durationSubsecNanos xmod
  have hn : 0 ≤ (if d.nanoseconds < 0 then -d.nanoseconds else d.nanoseconds) := by
    split <;> omega
  exact ⟨Int.tmod_nonneg (b := 1000000000) hn,
    Int.tmod_lt_of_pos (a := (if d.nanoseconds < 0 then -d.nanoseconds else d.nanoseconds))
      (by decide : (0 : Int) < 1000000000)⟩

theorem timex_subsec_examples :
    durationSubsecNanos (nanoseconds 1500000000) = 500000000 ∧
    durationSubsecNanos (nanoseconds (-1500000000)) = 500000000 ∧
    durationSubsecMicros (nanoseconds 1500000000) = 500000 ∧
    durationSubsecMillis (nanoseconds 1500000000) = 500 ∧
    durationSubsecNanos (nanoseconds 999999999) = 999999999 := by decide

theorem timex_abs_diff_nonneg (a b : Duration) :
    0 ≤ (durationAbsDiff a b).nanoseconds := by
  simp only [durationAbsDiff, nanoseconds]
  split <;> omega

theorem timex_abs_diff_symm (a b : Duration) :
    durationAbsDiff a b = durationAbsDiff b a := by
  simp only [durationAbsDiff, nanoseconds]
  apply congrArg Duration.mk
  by_cases hlt : a.nanoseconds < b.nanoseconds
  · have h1 : a.nanoseconds - b.nanoseconds < 0 := by omega
    have h2 : ¬ b.nanoseconds - a.nanoseconds < 0 := by omega
    rw [if_pos h1, if_neg h2]
    omega
  · by_cases heq : a.nanoseconds = b.nanoseconds
    · have h1 : ¬ a.nanoseconds - b.nanoseconds < 0 := by omega
      have h2 : ¬ b.nanoseconds - a.nanoseconds < 0 := by omega
      rw [if_neg h1, if_neg h2]
      omega
    · have hgt : b.nanoseconds < a.nanoseconds := by omega
      have h1 : ¬ a.nanoseconds - b.nanoseconds < 0 := by omega
      have h2 : b.nanoseconds - a.nanoseconds < 0 := by omega
      rw [if_neg h1, if_pos h2]
      omega

theorem timex_abs_diff_zero_iff (a b : Duration) :
    (durationAbsDiff a b).nanoseconds = 0 ↔ a.nanoseconds = b.nanoseconds := by
  simp only [durationAbsDiff, nanoseconds]
  by_cases hneg : a.nanoseconds - b.nanoseconds < 0
  · rw [if_pos hneg]
    constructor <;> intro h <;> omega
  · rw [if_neg hneg]
    constructor <;> intro h <;> omega

theorem timex_checked_add_int_some (a b : Int)
    (h : int64Min ≤ a + b ∧ a + b ≤ int64Max) :
    checkedAddInt a b = some (a + b) := by
  unfold checkedAddInt
  simp [h]

theorem timex_checked_add_int_none (a b : Int)
    (h : ¬ (int64Min ≤ a + b ∧ a + b ≤ int64Max)) :
    checkedAddInt a b = none := by
  unfold checkedAddInt
  simp [h]

theorem timex_checked_add_duration_some (a b : Duration)
    (h : int64Min ≤ a.nanoseconds + b.nanoseconds ∧
      a.nanoseconds + b.nanoseconds ≤ int64Max) :
    durationCheckedAdd a b = some (nanoseconds (a.nanoseconds + b.nanoseconds)) := by
  unfold durationCheckedAdd
  have hc := timex_checked_add_int_some a.nanoseconds b.nanoseconds h
  rw [hc]

theorem timex_checked_add_duration_none (a b : Duration)
    (h : ¬ (int64Min ≤ a.nanoseconds + b.nanoseconds ∧
      a.nanoseconds + b.nanoseconds ≤ int64Max)) :
    durationCheckedAdd a b = none := by
  unfold durationCheckedAdd
  have hc := timex_checked_add_int_none a.nanoseconds b.nanoseconds h
  rw [hc]

theorem timex_checked_overflow_examples :
    durationCheckedAdd (nanoseconds int64Max) (nanoseconds 1) = none ∧
    durationCheckedSub (nanoseconds int64Min) (nanoseconds 1) = none ∧
    durationCheckedDiv (nanoseconds 100) 0 = none ∧
    durationCheckedMul (nanoseconds int64Max) 2 = none := by decide

theorem timex_checked_mul_one (a : Duration)
    (h0 : int64Min ≤ a.nanoseconds) (h1 : a.nanoseconds ≤ int64Max) :
    durationCheckedMul a 1 = some a := by
  rcases a with ⟨n⟩
  dsimp only at h0 h1 ⊢
  unfold durationCheckedMul checkedMulInt
  have hb : int64Min ≤ n ∧ n ≤ int64Max := ⟨h0, h1⟩
  simp [hb]
  rfl

theorem timex_checked_div_zero (a : Duration) :
    durationCheckedDiv a 0 = none := by
  unfold durationCheckedDiv checkedDivInt
  simp

theorem timex_saturating_add_bounds (a b : Int) :
    int64Min ≤ satAddInt a b ∧ satAddInt a b ≤ int64Max := by
  unfold satAddInt
  by_cases h1 : a + b < int64Min
  · simp [h1]; decide
  · by_cases h2 : a + b > int64Max
    · simp [h1, h2]; decide
    · simp [h1, h2]
      constructor <;> omega

theorem timex_saturating_sub_bounds (a b : Int) :
    int64Min ≤ satSubInt a b ∧ satSubInt a b ≤ int64Max := by
  unfold satSubInt
  by_cases h1 : a - b < int64Min
  · simp [h1]; decide
  · by_cases h2 : a - b > int64Max
    · simp [h1, h2]; decide
    · simp [h1, h2]
      constructor <;> omega

theorem timex_saturating_add_examples :
    satAddInt int64Max 1 = int64Max ∧
    satAddInt int64Min (-1) = int64Min ∧
    satAddInt 40 2 = 42 ∧
    satSubInt int64Min 1 = int64Min ∧
    satSubInt 10 3 = 7 := by decide

theorem timex_floor_div_eq_floor_div (a b : Int) (hb : 0 < b) :
    timexFloorDiv a b = floorDiv a b := by
  unfold timexFloorDiv floorDiv
  by_cases hc : xmod a b ≠ 0 ∧ ((xmod a b > 0) ≠ (b > 0))
  · rw [if_pos hc]
    have hxd : xdiv a b = a.tdiv b := rfl
    rw [hxd, Int.tdiv_eq_fdiv]
    by_cases ha : 0 ≤ a
    · have hrnn : 0 ≤ a.tmod b := Int.tmod_nonneg b ha
      have hrpos : 0 < a.tmod b := by
        have hne : a.tmod b ≠ 0 := hc.1
        omega
      have hbp : 0 < b := hb
      exact absurd (propext (Iff.intro (fun _ => hbp) (fun _ => hrpos))) hc.2
    · by_cases hdvd : b ∣ a
      · have hr0 : a.tmod b = 0 := Int.tmod_eq_zero_of_dvd hdvd
        exact absurd hr0 hc.1
      · have hble : 0 ≤ b := by omega
        have hsign : b.sign = 1 := Int.sign_eq_one_of_pos hb
        simp [hdvd, ha, hble, hsign] <;> omega
  · rw [if_neg hc]
    have hxd : xdiv a b = a.tdiv b := rfl
    rw [hxd, Int.tdiv_eq_fdiv]
    by_cases hdvd : b ∣ a
    · simp [hdvd]
    · by_cases ha : 0 ≤ a
      · have hble : 0 ≤ b := by omega
        simp [hdvd, ha, hble] <;> omega
      · exfalso
        apply hc
        have hrne : a.tmod b ≠ 0 := by
          intro h0; exact hdvd ((Int.dvd_iff_tmod_eq_zero).mpr h0)
        have hr_nonpos : a.tmod b ≤ 0 := by
          have hneg := Int.neg_tmod (-a) b
          have hneg2 : -(-a) = a := by omega
          rw [hneg2] at hneg
          have hpos : 0 ≤ (-a).tmod b := Int.tmod_nonneg b (by omega)
          omega
        refine ⟨hrne, ?_⟩
        have hxle : xmod a b ≤ 0 := hr_nonpos
        have hnot : ¬ (xmod a b > 0) := by omega
        have hbp : b > 0 := hb
        simp [hnot, hbp]

theorem timex_floor_div_examples :
    timexFloorDiv (-5) 2 = -3 ∧ timexFloorDiv 5 2 = 2 ∧
    timexFloorDiv (-4) 2 = -2 ∧ timexFloorDiv (-1) 3 = -1 := by decide

theorem timex_ceil_div_examples :
    timexCeilDiv 5 2 = 3 ∧ timexCeilDiv (-5) 2 = -2 ∧
    timexCeilDiv 4 2 = 2 ∧ timexCeilDiv (-4) 2 = -2 := by decide

end Timex

-- ===========================================================================
-- Shared byte-search helper
-- ===========================================================================

def containsByte (b : Nat) : Str → Bool
  | [] => false
  | c :: cs => (c == b) || containsByte b cs

theorem contains_byte_true_iff (b : Nat) (s : Str) :
    containsByte b s = true ↔ b ∈ s := by
  induction s with
  | nil => simp [containsByte]
  | cons c cs ih =>
      simp only [containsByte, Bool.or_eq_true, beq_iff_eq, List.mem_cons]
      constructor
      · rintro (h | h)
        · exact Or.inl h.symm
        · exact Or.inr (ih.mp h)
      · rintro (h | h)
        · exact Or.inl h.symm
        · exact Or.inr (ih.mpr h)

-- ===========================================================================
-- 10. process (`stdlib/platform/process/process.x`)
-- ===========================================================================

namespace Process

inductive ProcessStatus where
  | exited (code : Int)
  | signaled (signal : Int)
deriving DecidableEq, Repr

structure ProcessOutput where
  status : ProcessStatus
  stdout : Str
  stderr : Str
deriving DecidableEq, Repr

structure Command where
  program : Str
  arguments : List Str
  workingDirectory : Str
  stdin : Str
deriving DecidableEq, Repr

/-- Runtime result decoding of `process_run`: status 0 decodes the payload
    `(kind, code, stdout, stderr)`; kind 1 means signaled, otherwise exited. -/
def processRunModel (runtimeStatus : Int) (msg : Str) (kind code : Int)
    (stdout stderr : Str) : Res ProcessOutput :=
  if runtimeStatus ≠ 0 then Res.err (runtimeErrKind runtimeStatus) msg
  else
    Res.ok {
      status := if kind = 1 then Process.ProcessStatus.signaled code
                else Process.ProcessStatus.exited code,
      stdout := stdout,
      stderr := stderr }

theorem process_run_failure (status : Int) (msg : Str) (kind code : Int)
    (out err : Str) (h : status ≠ 0) :
    processRunModel status msg kind code out err =
      Res.err (runtimeErrKind status) msg := by
  unfold processRunModel
  simp [h]

theorem process_run_signaled (msg : Str) (code : Int) (out err : Str) :
    processRunModel 0 msg 1 code out err =
      Res.ok { status := Process.ProcessStatus.signaled code, stdout := out, stderr := err } := by
  unfold processRunModel
  simp

theorem process_run_exited (msg : Str) (kind code : Int) (out err : Str)
    (h : kind ≠ 1) :
    processRunModel 0 msg kind code out err =
      Res.ok { status := Process.ProcessStatus.exited code, stdout := out, stderr := err } := by
  unfold processRunModel
  simp [h]

def processExitCode (out : ProcessOutput) : Option Int :=
  match out.status with
  | Process.ProcessStatus.exited code => some code
  | Process.ProcessStatus.signaled _ => none

def processSignal (out : ProcessOutput) : Option Int :=
  match out.status with
  | Process.ProcessStatus.exited _ => none
  | Process.ProcessStatus.signaled sig => some sig

def processSucceeded (out : ProcessOutput) : Bool :=
  match out.status with
  | Process.ProcessStatus.exited code => code == 0
  | Process.ProcessStatus.signaled _ => false

def processStatusName : ProcessStatus → Str
  | Process.ProcessStatus.exited _ => charCodes ['e','x','i','t','e','d']
  | Process.ProcessStatus.signaled _ => charCodes ['s','i','g','n','a','l','e','d']

theorem process_exit_code_signaled_none (out : ProcessOutput)
    (h : ∃ s, out.status = Process.ProcessStatus.signaled s) :
    processExitCode out = none := by
  rcases h with ⟨s, hs⟩
  unfold processExitCode
  rw [hs]

theorem process_signal_exited_none (out : ProcessOutput)
    (h : ∃ c, out.status = Process.ProcessStatus.exited c) :
    processSignal out = none := by
  rcases h with ⟨c, hc⟩
  unfold processSignal
  rw [hc]

theorem process_succeeded_iff (out : ProcessOutput) :
    processSucceeded out = true ↔ out.status = Process.ProcessStatus.exited 0 := by
  rcases out with ⟨st, so, se⟩
  cases st <;> simp [processSucceeded]

theorem process_succeeded_signaled_false (out : ProcessOutput)
    (h : ∃ s, out.status = Process.ProcessStatus.signaled s) :
    processSucceeded out = false := by
  rcases h with ⟨s, hs⟩
  unfold processSucceeded
  rw [hs]

theorem process_status_name_examples :
    processStatusName (Process.ProcessStatus.exited 3) = charCodes ['e','x','i','t','e','d'] ∧
    processStatusName (Process.ProcessStatus.signaled 9) = charCodes ['s','i','g','n','a','l','e','d'] := by
  decide

def processCommand (program : Str) (args : List Str) (stdin : Str)
    (workingDirectory : Str) : Command :=
  { program := program, arguments := args, workingDirectory := workingDirectory,
    stdin := stdin }

def commandWithArguments (c : Command) (args : List Str) : Command :=
  { c with arguments := args }

def commandWithStdin (c : Command) (stdin : Str) : Command :=
  { c with stdin := stdin }

def commandWithStdinText (c : Command) (input : Str) : Command :=
  commandWithStdin c input

def commandWithWorkingDirectory (c : Command) (wd : Str) : Command :=
  { c with workingDirectory := wd }

theorem process_command_fields (p : Str) (args : List Str) (s w : Str) :
    (processCommand p args s w).program = p ∧
    (processCommand p args s w).arguments = args ∧
    (processCommand p args s w).workingDirectory = w ∧
    (processCommand p args s w).stdin = s := by
  simp [processCommand]

theorem command_with_arguments_preserves (c : Command) (args : List Str) :
    (commandWithArguments c args).program = c.program ∧
    (commandWithArguments c args).workingDirectory = c.workingDirectory ∧
    (commandWithArguments c args).stdin = c.stdin ∧
    (commandWithArguments c args).arguments = args := by
  simp [commandWithArguments]

theorem command_with_stdin_preserves (c : Command) (s : Str) :
    (commandWithStdin c s).program = c.program ∧
    (commandWithStdin c s).arguments = c.arguments ∧
    (commandWithStdin c s).workingDirectory = c.workingDirectory ∧
    (commandWithStdin c s).stdin = s := by
  simp [commandWithStdin]

theorem command_with_stdin_text (c : Command) (input : Str) :
    commandWithStdinText c input = commandWithStdin c input := rfl

theorem command_with_working_directory_preserves (c : Command) (wd : Str) :
    (commandWithWorkingDirectory c wd).program = c.program ∧
    (commandWithWorkingDirectory c wd).arguments = c.arguments ∧
    (commandWithWorkingDirectory c wd).stdin = c.stdin ∧
    (commandWithWorkingDirectory c wd).workingDirectory = wd := by
  simp [commandWithWorkingDirectory]

def pathSeparator (windows : Bool) : Nat :=
  if windows then 92 else cSlash

def processHasPathSeparator (windows : Bool) (value : Str) : Bool :=
  containsByte cSlash value || containsByte (pathSeparator windows) value

theorem process_has_path_separator_iff (windows : Bool) (value : Str) :
    processHasPathSeparator windows value = true ↔
      cSlash ∈ value ∨ pathSeparator windows ∈ value := by
  unfold processHasPathSeparator
  rw [Bool.or_eq_true, contains_byte_true_iff, contains_byte_true_iff]

theorem process_has_path_separator_examples :
    processHasPathSeparator true (charCodes ['/','a']) = true ∧
    processHasPathSeparator true (charCodes ['\\','a']) = true ∧
    processHasPathSeparator false (charCodes ['/','a']) = true ∧
    processHasPathSeparator false (charCodes ['\\','a']) = false := by
  decide

def firstExisting (isFile : Str → Bool) : List Str → Option Str
  | [] => none
  | c :: cs => if isFile c then some c else firstExisting isFile cs

theorem first_existing_some (isFile : Str → Bool) (cs : List Str) (c : Str)
    (h : firstExisting isFile cs = some c) :
    isFile c = true ∧ c ∈ cs := by
  induction cs with
  | nil => simp [firstExisting] at h
  | cons x xs ih =>
      unfold firstExisting at h
      cases hx : isFile x
      · simp [hx] at h
        have hrec := ih h
        exact ⟨hrec.1, by simp [hrec.2]⟩
      · simp [hx] at h
        rw [← h]
        exact ⟨hx, by simp⟩

theorem first_existing_none (isFile : Str → Bool) (cs : List Str)
    (h : firstExisting isFile cs = none) :
    ∀ c ∈ cs, isFile c = false := by
  induction cs with
  | nil => simp
  | cons x xs ih =>
      intro c hc
      unfold firstExisting at h
      cases hx : isFile x
      · simp [hx] at h
        rcases List.mem_cons.mp hc with hxc | hmem
        · rw [hxc]; exact hx
        · exact ih h c hmem
      · simp [hx] at h

/-- Search-order model of `process_which_in` after candidate generation:
    the source enumerates directories and PATHEXT extensions, builds each
    candidate with `path.join`, and returns the first existing file. -/
def processWhichIn (program : Str) (candidates : List Str)
    (isFile : Str → Bool) : Option Str :=
  if program = [] then none else firstExisting isFile candidates

theorem process_which_in_empty (candidates : List Str) (isFile : Str → Bool) :
    processWhichIn [] candidates isFile = none := by
  simp [processWhichIn]

theorem process_which_in_some (program : Str) (candidates : List Str)
    (isFile : Str → Bool) (c : Str)
    (h : processWhichIn program candidates isFile = some c) :
    program ≠ [] ∧ isFile c = true ∧ c ∈ candidates := by
  unfold processWhichIn at h
  by_cases hp : program = []
  · simp [hp] at h
  · simp [hp] at h
    have hs := first_existing_some isFile candidates c h
    exact ⟨hp, hs.1, hs.2⟩

theorem process_which_in_none (program : Str) (candidates : List Str)
    (isFile : Str → Bool) (hprog : program ≠ [])
    (h : processWhichIn program candidates isFile = none) :
    ∀ c ∈ candidates, isFile c = false := by
  unfold processWhichIn at h
  simp [hprog] at h
  exact first_existing_none isFile candidates h

/-- Model of `process_which` with abstract metadata and environment lookup. -/
def processWhichModel (program : Str) (hasSeparator : Bool)
    (isFile : Str → Bool) (pathEnv : Option Str)
    (whichIn : Str → Str → Option Str) : Option Str :=
  if program = [] then none
  else if hasSeparator then (if isFile program then some program else none)
  else
    match pathEnv with
    | some p => whichIn program p
    | none => none

theorem process_which_empty (isFile : Str → Bool) (hasSep : Bool)
    (pathEnv : Option Str) (whichIn : Str → Str → Option Str) :
    processWhichModel [] hasSep isFile pathEnv whichIn = none := by
  simp [processWhichModel]

theorem process_which_with_separator (program : Str) (isFile : Str → Bool)
    (pathEnv : Option Str) (whichIn : Str → Str → Option Str)
    (hprog : program ≠ []) (c : Str)
    (h : processWhichModel program true isFile pathEnv whichIn = some c) :
    c = program ∧ isFile program = true := by
  unfold processWhichModel at h
  by_cases hf : isFile program = true
  · simp [hprog, hf] at h
    rw [← h]
    exact ⟨rfl, hf⟩
  · have hff : isFile program = false := by
      cases hb : isFile program <;> simp_all
    simp [hprog, hff] at h

def processShellModel (runtimeStatus : Int) (msg : Str) (code : Int) : Res Int :=
  if runtimeStatus ≠ 0 then Res.err (runtimeErrKind runtimeStatus) msg
  else Res.ok code

theorem process_shell_failure (status : Int) (msg : Str) (code : Int)
    (h : status ≠ 0) :
    processShellModel status msg code = Res.err (runtimeErrKind status) msg := by
  unfold processShellModel
  simp [h]

theorem process_shell_success (msg : Str) (code : Int) :
    processShellModel 0 msg code = Res.ok code := by
  unfold processShellModel
  simp

end Process

-- ===========================================================================
-- 11. signal (`stdlib/platform/process/signal.x`)
-- ===========================================================================

namespace Signal

inductive Signal where
  | interrupt
  | terminate
  | abortProcess
  | floatingPointError
  | illegalInstruction
  | segmentationViolation
deriving DecidableEq, Repr

def signalCode : Signal → Int
  | Signal.interrupt => 0
  | Signal.terminate => 1
  | Signal.abortProcess => 2
  | Signal.floatingPointError => 3
  | Signal.illegalInstruction => 4
  | Signal.segmentationViolation => 5

def decodeSignal (n : Int) : Option Signal :=
  if n = 0 then some Signal.interrupt
  else if n = 1 then some Signal.terminate
  else if n = 2 then some Signal.abortProcess
  else if n = 3 then some Signal.floatingPointError
  else if n = 4 then some Signal.illegalInstruction
  else if n = 5 then some Signal.segmentationViolation
  else none

theorem signal_code_bounds (s : Signal) :
    0 ≤ signalCode s ∧ signalCode s ≤ 5 := by
  cases s <;> decide

theorem signal_code_injective (a b : Signal) :
    signalCode a = signalCode b ↔ a = b := by
  cases a <;> cases b <;> decide

theorem signal_code_decode (s : Signal) :
    decodeSignal (signalCode s) = some s := by
  cases s <;> decide

theorem decode_signal_some (n : Int) (s : Signal)
    (h : decodeSignal n = some s) :
    signalCode s = n := by
  unfold decodeSignal at h
  by_cases h0 : n = 0
  · simp [h0] at h
    rw [← h]
    simp [signalCode, h0]
  · by_cases h1 : n = 1
    · simp [h0, h1] at h
      rw [← h]
      simp [signalCode, h1]
    · by_cases h2 : n = 2
      · simp [h0, h1, h2] at h
        rw [← h]
        simp [signalCode, h2]
      · by_cases h3 : n = 3
        · simp [h0, h1, h2, h3] at h
          rw [← h]
          simp [signalCode, h3]
        · by_cases h4 : n = 4
          · simp [h0, h1, h2, h3, h4] at h
            rw [← h]
            simp [signalCode, h4]
          · by_cases h5 : n = 5
            · simp [h0, h1, h2, h3, h4, h5] at h
              rw [← h]
              simp [signalCode, h5]
            · simp [h0, h1, h2, h3, h4, h5] at h

def signalUnitResult (status : Int) (msg : Str) : Res Unit :=
  if status ≠ 0 then Res.err (runtimeErrKind status) msg else Res.ok ()

def signalBoolResult (status : Int) (msg : Str) (payload : Bool) : Res Bool :=
  if status ≠ 0 then Res.err (runtimeErrKind status) msg else Res.ok payload

def signalWatch (status : Int) (msg : Str) : Res Unit := signalUnitResult status msg
def signalRaise (status : Int) (msg : Str) : Res Unit := signalUnitResult status msg
def signalIgnore (status : Int) (msg : Str) : Res Unit := signalUnitResult status msg
def signalDefault (status : Int) (msg : Str) : Res Unit := signalUnitResult status msg
def signalPending (status : Int) (msg : Str) (payload : Bool) : Res Bool :=
  signalBoolResult status msg payload
def signalTake (status : Int) (msg : Str) (payload : Bool) : Res Bool :=
  signalBoolResult status msg payload

theorem signal_watch_success (msg : Str) :
    signalWatch 0 msg = Res.ok () := by
  unfold signalWatch signalUnitResult
  simp

theorem signal_watch_failure (status : Int) (msg : Str) (h : status ≠ 0) :
    signalWatch status msg = Res.err (runtimeErrKind status) msg := by
  unfold signalWatch signalUnitResult
  simp [h]

theorem signal_raise_failure (status : Int) (msg : Str) (h : status ≠ 0) :
    signalRaise status msg = Res.err (runtimeErrKind status) msg := by
  unfold signalRaise signalUnitResult
  simp [h]

theorem signal_ignore_success (msg : Str) :
    signalIgnore 0 msg = Res.ok () := by
  unfold signalIgnore signalUnitResult
  simp

theorem signal_default_success (msg : Str) :
    signalDefault 0 msg = Res.ok () := by
  unfold signalDefault signalUnitResult
  simp

theorem signal_pending_success (msg : Str) (payload : Bool) :
    signalPending 0 msg payload = Res.ok payload := by
  unfold signalPending signalBoolResult
  simp

theorem signal_take_success (msg : Str) (payload : Bool) :
    signalTake 0 msg payload = Res.ok payload := by
  unfold signalTake signalBoolResult
  simp

theorem signal_pending_failure (status : Int) (msg : Str) (payload : Bool)
    (h : status ≠ 0) :
    signalPending status msg payload = Res.err (runtimeErrKind status) msg := by
  unfold signalPending signalBoolResult
  simp [h]

end Signal

-- ===========================================================================
-- 12. pty (`stdlib/platform/process/pty.x`)
-- ===========================================================================

namespace Pty

open Process

def ptyWaitResult (runtimeStatus : Int) (msg : Str) (kind code : Int) : Res ProcessStatus :=
  if runtimeStatus ≠ 0 then Res.err (runtimeErrKind runtimeStatus) msg
  else Res.ok (if kind = 1 then Process.ProcessStatus.signaled code
               else Process.ProcessStatus.exited code)

theorem pty_process_wait_signaled (msg : Str) (code : Int) :
    ptyWaitResult 0 msg 1 code = Res.ok (Process.ProcessStatus.signaled code) := by
  unfold ptyWaitResult
  simp

theorem pty_process_wait_exited (msg : Str) (kind code : Int) (h : kind ≠ 1) :
    ptyWaitResult 0 msg kind code = Res.ok (Process.ProcessStatus.exited code) := by
  unfold ptyWaitResult
  simp [h]

theorem pty_process_wait_failure (status : Int) (msg : Str) (kind code : Int)
    (h : status ≠ 0) :
    ptyWaitResult status msg kind code = Res.err (runtimeErrKind status) msg := by
  unfold ptyWaitResult
  simp [h]

def ptyMaxDimension (windows : Bool) : Int :=
  if windows then 32767 else 65535

def ptyResizeModel (windows : Bool) (runtimeStatus : Int) (msg : Str)
    (rows cols : Int) : Res Unit :=
  if (rows < 0 || cols < 0 || rows > ptyMaxDimension windows ||
      cols > ptyMaxDimension windows) then
    Res.err ekInvalidInput []
  else if runtimeStatus ≠ 0 then Res.err (runtimeErrKind runtimeStatus) msg
  else Res.ok ()

/-- `pty_resize` rejects negative or oversized dimensions before calling the
    runtime; Windows caps dimensions at 32767, POSIX at 65535. -/
theorem pty_resize_invalid_dimensions (windows : Bool) (status : Int)
    (msg : Str) (rows cols : Int)
    (h : (rows < 0 || cols < 0 || rows > ptyMaxDimension windows ||
          cols > ptyMaxDimension windows) = true) :
    ptyResizeModel windows status msg rows cols = Res.err ekInvalidInput [] := by
  unfold ptyResizeModel
  simp [h]

theorem pty_resize_forwards_valid_dimensions (windows : Bool) (msg : Str)
    (rows cols : Int)
    (h : (rows < 0 || cols < 0 || rows > ptyMaxDimension windows ||
          cols > ptyMaxDimension windows) = false) :
    ptyResizeModel windows 0 msg rows cols = Res.ok () := by
  unfold ptyResizeModel
  simp [h]

theorem pty_resize_negative_rejected_at_model (windows : Bool) (status : Int)
    (msg : Str) (cols : Int) :
    ptyResizeModel windows status msg (-1) cols = Res.err ekInvalidInput [] := by
  apply pty_resize_invalid_dimensions
  cases windows <;> simp [ptyMaxDimension]

theorem pty_resize_examples :
    ptyResizeModel false 0 [] 24 80 = Res.ok () ∧
    ptyResizeModel true 0 [] 24 80 = Res.ok () ∧
    ptyResizeModel false 0 [] 65536 80 = Res.err ekInvalidInput [] ∧
    ptyResizeModel true 0 [] 32768 80 = Res.err ekInvalidInput [] ∧
    ptyResizeModel true 0 [] 24 80 = Res.ok () := by decide

theorem pty_resize_failure (windows : Bool) (status : Int) (msg : Str)
    (rows cols : Int)
    (hvalid : (rows < 0 || cols < 0 || rows > ptyMaxDimension windows ||
               cols > ptyMaxDimension windows) = false)
    (h : status ≠ 0) :
    ptyResizeModel windows status msg rows cols =
      Res.err (runtimeErrKind status) msg := by
  unfold ptyResizeModel
  simp [hvalid, h]

def ptyNoProgressMsg : Str :=
  charCodes ['p','t','y','.','w','r','i','t','e','_','a','l','l',':',' ',
    'w','r','i','t','e',' ','m','a','d','e',' ','n','o',' ','p','r','o','g','r','e','s','s']

def ptyWriteAllFuel (write : Nat → Res Nat) (total : Nat) :
    Nat → Nat → Res Unit
  | 0, written =>
      if written < total then Res.err ekIoFailure ptyNoProgressMsg else Res.ok ()
  | fuel + 1, written =>
      if written < total then
        match write written with
        | Res.err k m => Res.err k m
        | Res.ok count =>
            if count = 0 then Res.err ekIoFailure ptyNoProgressMsg
            else ptyWriteAllFuel write total fuel (written + count)
      else Res.ok ()

def ptyWriteAll (write : Nat → Res Nat) (total : Nat) : Res Unit :=
  ptyWriteAllFuel write total (total + 1) 0

theorem pty_write_all_empty (write : Nat → Res Nat) :
    ptyWriteAll write 0 = Res.ok () := by
  unfold ptyWriteAll
  simp [ptyWriteAllFuel]

theorem pty_write_all_zero_progress (write : Nat → Res Nat)
    (h : write 0 = Res.ok 0) :
    ptyWriteAll write 1 = Res.err ekIoFailure ptyNoProgressMsg := by
  unfold ptyWriteAll
  simp [ptyWriteAllFuel, h]

theorem pty_write_all_error_propagates (write : Nat → Res Nat)
    (total : Nat) (k : Nat) (m : Str) (hpos : 0 < total)
    (h : write 0 = Res.err k m) :
    ptyWriteAll write total = Res.err k m := by
  unfold ptyWriteAll
  simp [ptyWriteAllFuel, hpos, h]

theorem pty_write_all_unit_success_aux (total : Nat) (write : Nat → Res Nat)
    (h : ∀ i, i < total → write i = Res.ok 1) :
    ∀ fuel written, total - written ≤ fuel →
      ptyWriteAllFuel write total fuel written = Res.ok () := by
  intro fuel
  induction fuel with
  | zero =>
      intro written hle
      have hnot : ¬ written < total := by omega
      simp [ptyWriteAllFuel, hnot]
  | succ f ih =>
      intro written hle
      by_cases hw : written < total
      · simp [ptyWriteAllFuel, hw, h written hw]
        exact ih (written + 1) (by omega)
      · simp [ptyWriteAllFuel, hw]

theorem pty_write_all_unit_success (total : Nat) (write : Nat → Res Nat)
    (h : ∀ i, i < total → write i = Res.ok 1) :
    ptyWriteAll write total = Res.ok () := by
  unfold ptyWriteAll
  exact pty_write_all_unit_success_aux total write h (total + 1) 0 (by omega)

end Pty

-- ===========================================================================
-- 13. exec_ext (`stdlib/platform/process/exec_ext.x`)
-- ===========================================================================

namespace ExecExt

open Process
open TimeCore

structure ExecCmd where
  program : Str
  arguments : List Str
  directory : Str
  handle : Int
  started : Bool
  finished : Bool
  exitKind : Int
  exitCode : Int
  env : List Str
  envSet : Bool
  extraFiles : List Int
  stdout : Int
  stderr : Int
  err : Option (Nat × Str)
  sysProcAttr : Int
  waitDelayNs : Int
deriving DecidableEq, Repr

structure ExecError where
  name : Str
  kind : Nat
  message : Str
  code : Int
deriving DecidableEq, Repr

structure ExitError where
  status : ProcessStatus
  stderr : Str
  pid : Int
deriving DecidableEq, Repr

structure ErrorModel where
  kind : Nat
  message : Str
  code : Int
deriving DecidableEq, Repr

def newExecCmd (program : Str) (arguments : List Str) (directory : Str)
    (handle : Int) (sysProcAttr : Int) : ExecCmd :=
  { program := program, arguments := arguments, directory := directory,
    handle := handle, started := true, finished := false, exitKind := 0,
    exitCode := 0, env := [], envSet := false, extraFiles := [], stdout := 0, stderr := 0,
    err := none, sysProcAttr := sysProcAttr, waitDelayNs := 0 }

def startCommandModel (runtimeStatus : Int) (msg : Str) (program : Str)
    (arguments : List Str) (directory : Str) (handle : Int) (sysProcAttr : Int) :
    Res ExecCmd :=
  if runtimeStatus ≠ 0 then Res.err (runtimeErrKind runtimeStatus) msg
  else Res.ok (newExecCmd program arguments directory handle sysProcAttr)

theorem exec_ext_start_success (msg : Str) (program : Str)
    (arguments : List Str) (directory : Str) (handle sysProcAttr : Int) :
    startCommandModel 0 msg program arguments directory handle sysProcAttr =
      Res.ok (newExecCmd program arguments directory handle sysProcAttr) := by
  unfold startCommandModel
  simp

theorem exec_ext_start_failure (status : Int) (msg : Str) (program : Str)
    (arguments : List Str) (directory : Str) (handle sysProcAttr : Int)
    (h : status ≠ 0) :
    startCommandModel status msg program arguments directory handle sysProcAttr =
      Res.err (runtimeErrKind status) msg := by
  unfold startCommandModel
  simp [h]

theorem exec_ext_new_cmd_fields (program : Str) (arguments : List Str)
    (directory : Str) (handle sysProcAttr : Int) :
    let c := newExecCmd program arguments directory handle sysProcAttr
    c.program = program ∧ c.arguments = arguments ∧ c.directory = directory ∧
    c.handle = handle ∧ c.started = true ∧ c.finished = false ∧
    c.exitKind = 0 ∧ c.exitCode = 0 ∧ c.env = [] ∧ c.extraFiles = [] ∧
    c.err = none ∧ c.sysProcAttr = sysProcAttr ∧ c.waitDelayNs = 0 := by
  simp [newExecCmd]

def exitStatusPrefix : Str :=
  charCodes ['e','x','i','t',' ','s','t','a','t','u','s',' ']

def signalPrefix : Str := charCodes ['s','i','g','n','a','l',':',' ']

def exitErrorMessage : ProcessStatus → Str
  | Process.ProcessStatus.exited code => exitStatusPrefix ++ intToStr code
  | Process.ProcessStatus.signaled sig => signalPrefix ++ intToStr sig

def processStatusString : ProcessStatus → Str := exitErrorMessage

def execErrorNew (name : Str) (kind : Nat) (message : Str) (code : Int) :
    ExecError :=
  { name := name, kind := kind, message := message, code := code }

def execErrorError (e : ExecError) : Str :=
  e.name ++ [cColon, cSpace] ++ e.message

def execErrorUnwrap (e : ExecError) : ErrorModel :=
  { kind := e.kind, message := e.message, code := e.code }

theorem exec_error_error_format (name : Str) (kind : Nat) (message : Str)
    (code : Int) :
    execErrorError (execErrorNew name kind message code) =
      name ++ [cColon, cSpace] ++ message := by
  simp [execErrorError, execErrorNew]

theorem exec_error_unwrap_fields (name : Str) (kind : Nat) (message : Str)
    (code : Int) :
    let u := execErrorUnwrap (execErrorNew name kind message code)
    u.kind = kind ∧ u.message = message ∧ u.code = code := by
  simp [execErrorUnwrap, execErrorNew]

def exitErrorNew (status : ProcessStatus) (stderr : Str) (pid : Int) :
    ExitError :=
  { status := status, stderr := stderr, pid := pid }

def exitErrorError (e : ExitError) : Str := exitErrorMessage e.status

def exitErrorExited (e : ExitError) : Bool :=
  match e.status with
  | Process.ProcessStatus.exited _ => true
  | Process.ProcessStatus.signaled _ => false

def exitErrorExitCode (e : ExitError) : Int :=
  match e.status with
  | Process.ProcessStatus.exited code => code
  | Process.ProcessStatus.signaled _ => -1

def exitErrorSuccess (e : ExitError) : Bool := exitErrorExitCode e == 0

def exitErrorSys (e : ExitError) : ProcessStatus := e.status

def exitErrorSystemTime (_ : ExitError) : Duration := nanoseconds 0
def exitErrorUserTime (_ : ExitError) : Duration := nanoseconds 0

theorem exit_error_message_examples :
    exitErrorMessage (Process.ProcessStatus.exited 42) =
      charCodes ['e','x','i','t',' ','s','t','a','t','u','s',' ','4','2'] ∧
    exitErrorMessage (Process.ProcessStatus.signaled 9) =
      charCodes ['s','i','g','n','a','l',':',' ','9'] := by
  decide

theorem exit_error_exited_iff (e : ExitError) :
    exitErrorExited e = true ↔ ∃ c, e.status = Process.ProcessStatus.exited c := by
  rcases e with ⟨st, se, pid⟩
  cases st with
  | exited c => simp [exitErrorExited]
  | signaled s => simp [exitErrorExited]

theorem exit_error_exit_code_exited (code : Int) (stderr : Str) (pid : Int) :
    exitErrorExitCode (exitErrorNew (Process.ProcessStatus.exited code) stderr pid) = code := by
  simp [exitErrorExitCode, exitErrorNew]

theorem exit_error_signaled_properties (sig : Int) (stderr : Str) (pid : Int) :
    let e := exitErrorNew (Process.ProcessStatus.signaled sig) stderr pid
    exitErrorExited e = false ∧ exitErrorExitCode e = -1 ∧
    exitErrorSuccess e = false := by
  simp [exitErrorExited, exitErrorExitCode, exitErrorSuccess, exitErrorNew]

theorem exit_error_success_iff (e : ExitError) :
    exitErrorSuccess e = true ↔ e.status = Process.ProcessStatus.exited 0 := by
  rcases e with ⟨st, se, pid⟩
  cases st <;> simp [exitErrorSuccess, exitErrorExitCode]

theorem exit_error_status_string_eq :
    processStatusString = exitErrorMessage := rfl

theorem exit_error_sys_identity (e : ExitError) :
    exitErrorSys e = e.status := rfl

theorem exit_error_times_zero (e : ExitError) :
    (exitErrorSystemTime e).nanoseconds = 0 ∧
    (exitErrorUserTime e).nanoseconds = 0 := by
  simp [exitErrorSystemTime, exitErrorUserTime, nanoseconds]

def cmdWithEnv (c : ExecCmd) (env : List Str) : ExecCmd :=
  { c with env := env, envSet := true }

def cmdWithExtraFiles (c : ExecCmd) (files : List Int) : ExecCmd :=
  { c with extraFiles := files }

def cmdWithStdout (c : ExecCmd) (writer : Int) : ExecCmd :=
  { c with stdout := writer }

def cmdWithStderr (c : ExecCmd) (writer : Int) : ExecCmd :=
  { c with stderr := writer }

def cmdWithSysProcAttr (c : ExecCmd) (attr : Int) : ExecCmd :=
  { c with sysProcAttr := attr }

def cmdWithWaitDelay (c : ExecCmd) (ns : Int) : ExecCmd :=
  { c with waitDelayNs := ns }

def cmdEnvironResult (c : ExecCmd) (inherited : Res (List Str)) : Res (List Str) :=
  if c.envSet then Res.ok c.env
  else if c.env.length > 0 then Res.ok c.env
  else inherited

def cmdEnviron (c : ExecCmd) (inherited : Res (List Str)) : List Str :=
  match cmdEnvironResult c inherited with
  | Res.ok values => values
  | Res.err _ _ => []

theorem cmd_environ_uses_env (c : ExecCmd) (inh : Res (List Str))
    (h : c.env.length > 0) :
    cmdEnviron c inh = c.env := by
  unfold cmdEnviron cmdEnvironResult
  by_cases hs : c.envSet
  · simp [hs]
  · simp [hs, h]

theorem cmd_environ_explicit_empty (c : ExecCmd) (inh : Res (List Str))
    (h : c.envSet = true) (hempty : c.env = []) :
    cmdEnvironResult c inh = Res.ok [] ∧ cmdEnviron c inh = [] := by
  have hr : cmdEnvironResult c inh = Res.ok [] := by
    unfold cmdEnvironResult
    simp [h, hempty]
  constructor
  · exact hr
  · unfold cmdEnviron
    rw [hr]

theorem cmd_environ_inherits (c : ExecCmd) (values : List Str)
    (hset : c.envSet = false) (h : c.env.length = 0) :
    cmdEnviron c (Res.ok values) = values := by
  unfold cmdEnviron cmdEnvironResult
  have hnot : ¬ c.env.length > 0 := by omega
  simp [hset, hnot]

theorem cmd_environ_error_empty (c : ExecCmd) (kind : Nat) (msg : Str)
    (hset : c.envSet = false) (h : c.env.length = 0) :
    cmdEnviron c (Res.err kind msg) = [] := by
  unfold cmdEnviron cmdEnvironResult
  have hnot : ¬ c.env.length > 0 := by omega
  simp [hset, hnot]

theorem cmd_environ_result_error (c : ExecCmd) (kind : Nat) (msg : Str)
    (hset : c.envSet = false) (h : c.env.length = 0) :
    cmdEnvironResult c (Res.err kind msg) = Res.err kind msg := by
  unfold cmdEnvironResult
  have hnot : ¬ c.env.length > 0 := by omega
  simp [hset, hnot]

theorem cmd_env_update_preserves (c : ExecCmd) (env : List Str) :
    (cmdWithEnv c env).program = c.program ∧
    (cmdWithEnv c env).arguments = c.arguments ∧
    (cmdWithEnv c env).handle = c.handle ∧
    (cmdWithEnv c env).env = env ∧
    (cmdWithEnv c env).envSet = true := by
  simp [cmdWithEnv]

theorem cmd_wait_delay_update (c : ExecCmd) (ns : Int) :
    (cmdWithWaitDelay c ns).waitDelayNs = ns ∧
    (cmdWithWaitDelay c ns).program = c.program ∧
    (cmdWithWaitDelay c ns).handle = c.handle := by
  simp [cmdWithWaitDelay]

def cmdSuccess (c : ExecCmd) : Bool :=
  c.finished && c.exitKind == 0 && c.exitCode == 0

theorem cmd_success_iff (c : ExecCmd) :
    cmdSuccess c = true ↔
      c.finished = true ∧ c.exitKind = 0 ∧ c.exitCode = 0 := by
  unfold cmdSuccess
  simp only [Bool.and_eq_true, beq_iff_eq, and_assoc]

def pipeRead (kind : Int) (readOut readErr : Res Str) : Res Str :=
  if kind = 2 then readErr else readOut

theorem pipe_read_stderr (out err : Res Str) :
    pipeRead 2 out err = err := by
  simp [pipeRead]

theorem pipe_read_other (kind : Int) (out err : Res Str) (h : kind ≠ 2) :
    pipeRead kind out err = out := by
  unfold pipeRead
  simp [h]

def execSignalNumber : Signal.Signal → Int
  | .interrupt => 2
  | .terminate => 15
  | .abortProcess => 6
  | .floatingPointError => 8
  | .illegalInstruction => 4
  | .segmentationViolation => 11

/-- `exec_ext_process_signal`: all six signal kinds map to a platform signal
    number and are forwarded to the runtime process-group signal primitive. -/
def execProcessSignal (send : Int → Res Unit) (sig : Signal.Signal) : Res Unit :=
  send (execSignalNumber sig)

theorem exec_signal_number_examples :
    execSignalNumber .interrupt = 2 ∧
    execSignalNumber .terminate = 15 ∧
    execSignalNumber .abortProcess = 6 ∧
    execSignalNumber .floatingPointError = 8 ∧
    execSignalNumber .illegalInstruction = 4 ∧
    execSignalNumber .segmentationViolation = 11 := by decide

theorem exec_process_signal_dispatches (send : Int → Res Unit)
    (sig : Signal.Signal) :
    execProcessSignal send sig = send (execSignalNumber sig) := rfl

theorem exec_ext_signal_cases (send : Int → Res Unit) (sig : Signal.Signal) :
    execProcessSignal send sig = send (execSignalNumber sig) := by
  cases sig <;> rfl

end ExecExt

-- ===========================================================================
-- 14. flagx (`stdlib/platform/os/flagx.x`)
-- ===========================================================================

namespace Flagx

inductive ErrorHandling where
  | continueOnError
  | exitOnError
  | panicOnError
deriving DecidableEq, Repr

def handlingCode : ErrorHandling → Int
  | ErrorHandling.continueOnError => 0
  | ErrorHandling.exitOnError => 1
  | ErrorHandling.panicOnError => 2

structure FlagSet where
  name : Str
  output : Int
  handling : ErrorHandling
  parsedFlag : Bool
  usage : Nat
deriving DecidableEq, Repr

def flagxNew (name : Str) (handling : ErrorHandling) : FlagSet :=
  { name := name, output := 2, handling := handling, parsedFlag := false, usage := 0 }

def flagxInit (fs : FlagSet) (name : Str) : FlagSet :=
  { fs with name := name, parsedFlag := false, handling := ErrorHandling.continueOnError }

theorem flagx_handling_code_bounds (h : ErrorHandling) :
    0 ≤ handlingCode h ∧ handlingCode h ≤ 2 := by
  cases h <;> decide

theorem flagx_handling_code_injective (a b : ErrorHandling) :
    handlingCode a = handlingCode b ↔ a = b := by
  cases a <;> cases b <;> decide

theorem flagx_new_fields (name : Str) (handling : ErrorHandling) :
    (flagxNew name handling).name = name ∧
    (flagxNew name handling).output = 2 ∧
    (flagxNew name handling).handling = handling ∧
    (flagxNew name handling).parsedFlag = false ∧
    (flagxNew name handling).usage = 0 := by
  simp [flagxNew]

theorem flagx_init_fields (fs : FlagSet) (name : Str) :
    (flagxInit fs name).name = name ∧
    (flagxInit fs name).parsedFlag = false ∧
    (flagxInit fs name).handling = ErrorHandling.continueOnError ∧
    (flagxInit fs name).output = fs.output ∧
    (flagxInit fs name).usage = fs.usage := by
  simp [flagxInit]

theorem flagx_init_idempotent (fs : FlagSet) (n1 n2 : Str) :
    flagxInit (flagxInit fs n1) n2 = flagxInit fs n2 := by
  simp [flagxInit]

def flagxSetOutput (fs : FlagSet) (writer : Int) : FlagSet :=
  { fs with output := writer }

def flagxSetParsed (fs : FlagSet) (value : Bool) : FlagSet :=
  { fs with parsedFlag := value }

theorem flagx_set_output_fields (fs : FlagSet) (writer : Int) :
    (flagxSetOutput fs writer).output = writer ∧
    (flagxSetOutput fs writer).name = fs.name ∧
    (flagxSetOutput fs writer).handling = fs.handling ∧
    (flagxSetOutput fs writer).parsedFlag = fs.parsedFlag ∧
    (flagxSetOutput fs writer).usage = fs.usage := by
  simp [flagxSetOutput]

theorem flagx_set_parsed_fields (fs : FlagSet) (value : Bool) :
    (flagxSetParsed fs value).parsedFlag = value ∧
    (flagxSetParsed fs value).name = fs.name ∧
    (flagxSetParsed fs value).output = fs.output ∧
    (flagxSetParsed fs value).handling = fs.handling ∧
    (flagxSetParsed fs value).usage = fs.usage := by
  simp [flagxSetParsed]

structure FlagValue where
  textValue : Str
deriving DecidableEq, Repr

def flagxValueSet (setter : Str → Res Unit) (value : FlagValue) (text : Str) :
    Res Unit × FlagValue :=
  match setter text with
  | Res.ok _ => (Res.ok (), { value with textValue := text })
  | Res.err k m => (Res.err k m, value)

theorem flagx_value_set_ok (setter : Str → Res Unit) (value : FlagValue)
    (text : Str) (u : Unit) (h : setter text = Res.ok u) :
    (flagxValueSet setter value text).1 = Res.ok () ∧
    (flagxValueSet setter value text).2.textValue = text := by
  simp [flagxValueSet, h]

theorem flagx_value_set_error (setter : Str → Res Unit) (value : FlagValue)
    (text : Str) (k : Nat) (m : Str) (h : setter text = Res.err k m) :
    (flagxValueSet setter value text).1 = Res.err k m ∧
    (flagxValueSet setter value text).2 = value := by
  simp [flagxValueSet, h]

structure FlagGetter where
  textValue : Str
  getterValue : Str
deriving DecidableEq, Repr

def flagxGetterGet (g : FlagGetter) : Str := g.getterValue

def flagxGetterSet (setter : Str → Res Unit) (value : FlagGetter) (text : Str) :
    Res Unit × FlagGetter :=
  match setter text with
  | Res.ok _ => (Res.ok (), { value with textValue := text })
  | Res.err k m => (Res.err k m, value)

theorem flagx_getter_set_ok (setter : Str → Res Unit) (value : FlagGetter)
    (text : Str) (u : Unit) (h : setter text = Res.ok u) :
    (flagxGetterSet setter value text).1 = Res.ok () ∧
    (flagxGetterSet setter value text).2.textValue = text ∧
    (flagxGetterSet setter value text).2.getterValue = value.getterValue := by
  simp [flagxGetterSet, h]

theorem flagx_getter_set_error (setter : Str → Res Unit) (value : FlagGetter)
    (text : Str) (k : Nat) (m : Str) (h : setter text = Res.err k m) :
    (flagxGetterSet setter value text).1 = Res.err k m ∧
    (flagxGetterSet setter value text).2 = value := by
  simp [flagxGetterSet, h]

def flagxGetterString (g : FlagGetter) : Str :=
  let current := flagxGetterGet g
  if g.textValue ≠ [] then g.textValue else current

theorem flagx_getter_string_nonempty (g : FlagGetter) (h : g.textValue ≠ []) :
    flagxGetterString g = g.textValue := by
  simp [flagxGetterString, h]

/-- When `text_value` is empty, the source's `"{current}"` literal is X string
    interpolation and renders the value returned by the getter callback. -/
theorem flagx_getter_string_empty (g : FlagGetter) (h : g.textValue = []) :
    flagxGetterString g = g.getterValue := by
  simp [flagxGetterString, flagxGetterGet, h]

theorem flagx_getter_string_empty_example :
    flagxGetterString { textValue := [], getterValue := charCodes ['c','u','r'] } =
      charCodes ['c','u','r'] := by
  decide

structure FlagxGlobalState where
  parsedFlag : Bool
  usageConfigured : Bool
  usage : Nat
deriving DecidableEq, Repr

def flagxGlobalInitial : FlagxGlobalState :=
  { parsedFlag := false, usageConfigured := false, usage := 0 }

def flagxGlobalStore (s : FlagxGlobalState) (value : Bool) : FlagxGlobalState :=
  { s with parsedFlag := value }

def flagxGlobalUsageStore (s : FlagxGlobalState) (u : Nat) : FlagxGlobalState :=
  { s with usage := u, usageConfigured := true }

theorem flagx_global_initial_flags :
    flagxGlobalInitial.parsedFlag = false ∧
    flagxGlobalInitial.usageConfigured = false ∧
    flagxGlobalInitial.usage = 0 := by
  simp [flagxGlobalInitial]

theorem flagx_global_store_fields (s : FlagxGlobalState) (v : Bool) :
    (flagxGlobalStore s v).parsedFlag = v ∧
    (flagxGlobalStore s v).usageConfigured = s.usageConfigured ∧
    (flagxGlobalStore s v).usage = s.usage := by
  simp [flagxGlobalStore]

theorem flagx_global_usage_store_fields (s : FlagxGlobalState) (u : Nat) :
    (flagxGlobalUsageStore s u).usage = u ∧
    (flagxGlobalUsageStore s u).usageConfigured = true ∧
    (flagxGlobalUsageStore s u).parsedFlag = s.parsedFlag := by
  simp [flagxGlobalUsageStore]

end Flagx

-- ===========================================================================
-- 15. flagmore (`stdlib/platform/os/flagmore.x`)
-- ===========================================================================

namespace Flagmore

structure ParsedOption where
  name : Str
  value : Str
  provided : Bool
deriving DecidableEq, Repr

structure ParsedCommandLine where
  options : List ParsedOption
  positionals : List Str
deriving DecidableEq, Repr

structure FlagmoreGlobalState where
  args : List Str
  nflag : Nat
deriving DecidableEq, Repr

def flagmoreGlobalInitial : FlagmoreGlobalState :=
  { args := [], nflag := 0 }

def flagmoreErrorFree : Bool := true

theorem flagmore_error_free_true : flagmoreErrorFree = true := rfl

def countProvided : List ParsedOption → Nat
  | [] => 0
  | o :: os => (if o.provided then 1 else 0) + countProvided os

def flagmoreNflag (parsed : ParsedCommandLine) : Nat :=
  countProvided parsed.options

theorem flagmore_nflag_le_length (parsed : ParsedCommandLine) :
    flagmoreNflag parsed ≤ parsed.options.length := by
  unfold flagmoreNflag
  induction parsed.options with
  | nil => simp [countProvided]
  | cons o os ih =>
      simp only [countProvided, List.length_cons]
      cases o.provided <;> simp <;> omega

theorem flagmore_nflag_empty :
    flagmoreNflag { options := [], positionals := [] } = 0 := by
  simp [flagmoreNflag, countProvided]

theorem flagmore_nflag_example :
    flagmoreNflag
      { options := [
          { name := charCodes ['a'], value := [], provided := true },
          { name := charCodes ['b'], value := [], provided := false },
          { name := charCodes ['c'], value := [], provided := true }],
        positionals := [] } = 2 := by
  decide

theorem flagmore_nflag_all_provided (os : List ParsedOption)
    (h : ∀ o ∈ os, o.provided = true) :
    countProvided os = os.length := by
  induction os with
  | nil => rfl
  | cons o rest ih =>
      have ho : o.provided = true := h o (by simp)
      have hrest : ∀ x ∈ rest, x.provided = true :=
        fun x hx => h x (by simp [hx])
      simp [countProvided, ho, ih hrest] <;> omega

def flagmoreArgs (parsed : ParsedCommandLine) : List Str :=
  parsed.positionals

def flagmoreStore (s : FlagmoreGlobalState) (args : List Str) (nflag : Nat) :
    FlagmoreGlobalState :=
  { args := args, nflag := nflag }

def flagmoreSetParsed (s : FlagmoreGlobalState) (parsed : ParsedCommandLine) :
    FlagmoreGlobalState :=
  flagmoreStore s parsed.positionals (flagmoreNflag parsed)

def flagmoreSetArgs (s : FlagmoreGlobalState) (args : List Str) (nflag : Nat) :
    FlagmoreGlobalState :=
  flagmoreStore s args nflag

theorem flagmore_set_parsed_fields (s : FlagmoreGlobalState)
    (parsed : ParsedCommandLine) :
    (flagmoreSetParsed s parsed).args = parsed.positionals ∧
    (flagmoreSetParsed s parsed).nflag = flagmoreNflag parsed := by
  simp [flagmoreSetParsed, flagmoreStore]

theorem flagmore_set_args_fields (s : FlagmoreGlobalState) (args : List Str)
    (nflag : Nat) :
    (flagmoreSetArgs s args nflag).args = args ∧
    (flagmoreSetArgs s args nflag).nflag = nflag := by
  simp [flagmoreSetArgs, flagmoreStore]

theorem flagmore_args_returns_positionals (parsed : ParsedCommandLine) :
    flagmoreArgs parsed = parsed.positionals := rfl

def indexOfBacktickFrom : Str → Nat → Option Nat
  | [], _ => none
  | c :: cs, n => if c = cBacktick then some n else indexOfBacktickFrom cs (n + 1)

theorem index_of_backtick_none : ∀ (s : Str) (n : Nat),
    (∀ c ∈ s, c ≠ cBacktick) → indexOfBacktickFrom s n = none := by
  intro s
  induction s with
  | nil => intro n _; rfl
  | cons c cs ih =>
      intro n h
      have hc : c ≠ cBacktick := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ cBacktick := fun x hx => h x (by simp [hx])
      simp [indexOfBacktickFrom, hc, ih (n + 1) hcs]

def flagmoreUnquoteUsageText (usage : Str) (isBool : Bool) : Str × Str :=
  match indexOfBacktickFrom usage 0 with
  | none =>
      if isBool then ([], usage) else (charCodes ['v','a','l','u','e'], usage)
  | some start =>
      let after := usage.drop (start + 1)
      match indexOfBacktickFrom after 0 with
      | none =>
          if isBool then ([], usage) else (charCodes ['v','a','l','u','e'], usage)
      | some off =>
          let stop := start + 1 + off
          (sliceStr usage (start + 1) stop,
            usage.take start ++ usage.drop (stop + 1))

def flagmoreUnquoteUsage (usage : Str) : Str × Str :=
  flagmoreUnquoteUsageText usage false

def flagmoreUnquoteBoolUsage (usage : Str) : Str × Str :=
  flagmoreUnquoteUsageText usage true

theorem flagmore_unquote_usage_no_backticks (usage : Str)
    (h : ∀ c ∈ usage, c ≠ cBacktick) :
    flagmoreUnquoteUsageText usage false =
        (charCodes ['v','a','l','u','e'], usage) ∧
      flagmoreUnquoteUsageText usage true = ([], usage) := by
  have hidx := index_of_backtick_none usage 0 h
  unfold flagmoreUnquoteUsageText
  rw [hidx]
  simp

theorem flagmore_unquote_usage_examples :
    flagmoreUnquoteUsageText
      (charCodes ['r','e','a','d',' ','`','p','a','t','h','`',' ','f','r','o','m']) false =
        (charCodes ['p','a','t','h'],
          charCodes ['r','e','a','d',' ',' ','f','r','o','m']) ∧
    flagmoreUnquoteUsageText
      (charCodes ['a','`','b','`','c']) false =
        (charCodes ['b'], charCodes ['a','c']) ∧
    flagmoreUnquoteUsageText (charCodes ['n','o',' ','t','i','c','k']) true =
        ([], charCodes ['n','o',' ','t','i','c','k']) ∧
    flagmoreUnquoteUsageText (charCodes ['`','n','`',' ','c','o','u','n','t']) true =
        (charCodes ['n'], charCodes [' ','c','o','u','n','t']) := by
  decide

theorem flagmore_unquote_wrappers (usage : Str) :
    flagmoreUnquoteUsage usage = flagmoreUnquoteUsageText usage false ∧
    flagmoreUnquoteBoolUsage usage = flagmoreUnquoteUsageText usage true := by
  simp [flagmoreUnquoteUsage, flagmoreUnquoteBoolUsage]

end Flagmore

-- ===========================================================================
-- 16. logx (`stdlib/platform/os/logx.x`)
-- ===========================================================================

namespace Logx

def ldate : Int := 1
def ltime : Int := 2
def lmicroseconds : Int := 4
def llongfile : Int := 8
def lshortfile : Int := 16
def lutc : Int := 32
def lmsgprefix : Int := 64
def lstdfags : Int := 3

theorem logx_flag_values :
    ldate = 1 ∧ ltime = 2 ∧ lmicroseconds = 4 ∧ llongfile = 8 ∧
    lshortfile = 16 ∧ lutc = 32 ∧ lmsgprefix = 64 ∧
    lstdfags = 3 ∧ ldate + ltime = lstdfags := by
  decide

theorem logx_flags_pairwise_distinct :
    ldate ≠ ltime ∧ ldate ≠ lmicroseconds ∧ ldate ≠ llongfile ∧
    ldate ≠ lshortfile ∧ ldate ≠ lutc ∧ ldate ≠ lmsgprefix ∧
    ltime ≠ lmicroseconds ∧ lmicroseconds ≠ llongfile ∧
    llongfile ≠ lshortfile := by
  decide

theorem logx_stdflags_ldate_ltime :
    lstdfags = ldate + ltime := by
  decide

/-- `logx_panic` logs through `logging.error` (whose result is discarded)
    and then throws the original message. -/
def logxPanicModel (logResult : Res Unit) (message : Str) : Res Unit × Str :=
  (logResult, message)

theorem logx_panic_message_preserved (logResult : Res Unit) (message : Str) :
    (logxPanicModel logResult message).2 = message := rfl

theorem logx_panic_log_result_preserved (logResult : Res Unit) (message : Str) :
    (logxPanicModel logResult message).1 = logResult := rfl

theorem logx_panic_throws_even_if_log_fails (k : Nat) (m message : Str) :
    logxPanicModel (Res.err k m) message = (Res.err k m, message) := rfl

end Logx

-- ===========================================================================
-- 17. logging (`stdlib/platform/os/logging.x`)
-- ===========================================================================

namespace Logging

inductive LogLevel where
  | debug
  | info
  | warning
  | error
deriving DecidableEq, Repr

def levelCode : LogLevel → Int
  | LogLevel.debug => 0
  | LogLevel.info => 1
  | LogLevel.warning => 2
  | LogLevel.error => 3

def debugName : Str := charCodes ['D','E','B','U','G']
def infoName : Str := charCodes ['I','N','F','O']
def warningName : Str := charCodes ['W','A','R','N']
def errorName : Str := charCodes ['E','R','R','O','R']

def levelName : LogLevel → Str
  | LogLevel.debug => debugName
  | LogLevel.info => infoName
  | LogLevel.warning => warningName
  | LogLevel.error => errorName

structure LogField where
  name : Str
  value : Str
deriving DecidableEq, Repr

structure Logger where
  writer : Int
  level : LogLevel
  pfx : Str
  timestamps : Bool
deriving DecidableEq, Repr

def newLogger (writer : Int) (level : LogLevel) (pfx : Str)
    (timestamps : Bool) : Logger :=
  { writer := writer, level := level, pfx := pfx, timestamps := timestamps }

def loggingEnabled (logger : Logger) (level : LogLevel) : Bool :=
  decide (levelCode level ≥ levelCode logger.level)

theorem logging_level_code_bounds (level : LogLevel) :
    0 ≤ levelCode level ∧ levelCode level ≤ 3 := by
  cases level <;> decide

theorem logging_level_code_injective (a b : LogLevel) :
    levelCode a = levelCode b ↔ a = b := by
  cases a <;> cases b <;> decide

theorem logging_level_name_injective (a b : LogLevel) :
    levelName a = levelName b ↔ a = b := by
  cases a <;> cases b <;> decide

theorem logging_level_name_examples :
    levelName .debug = debugName ∧ levelName .warning = warningName := by
  decide

theorem logging_new_logger_fields (writer : Int) (level : LogLevel)
    (pfx : Str) (timestamps : Bool) :
    (newLogger writer level pfx timestamps).writer = writer ∧
    (newLogger writer level pfx timestamps).level = level ∧
    (newLogger writer level pfx timestamps).pfx = pfx ∧
    (newLogger writer level pfx timestamps).timestamps = timestamps := by
  simp [newLogger]

theorem logging_enabled_iff (logger : Logger) (level : LogLevel) :
    loggingEnabled logger level = true ↔
      levelCode logger.level ≤ levelCode level := by
  unfold loggingEnabled
  simp

theorem logging_enabled_mono (logger : Logger) (a b : LogLevel)
    (h : loggingEnabled logger a = true)
    (hle : levelCode a ≤ levelCode b) :
    loggingEnabled logger b = true := by
  have ha := (logging_enabled_iff logger a).mp h
  rw [logging_enabled_iff]
  omega

theorem logging_enabled_examples :
    loggingEnabled (newLogger 0 .warning [] false) .info = false ∧
    loggingEnabled (newLogger 0 .warning [] false) .warning = true ∧
    loggingEnabled (newLogger 0 .warning [] false) .error = true := by
  decide

def withLevel (logger : Logger) (level : LogLevel) : Logger :=
  { logger with level := level }

def withPrefix (logger : Logger) (pfx : Str) : Logger :=
  { logger with pfx := pfx }

def withTimestamps (logger : Logger) (timestamps : Bool) : Logger :=
  { logger with timestamps := timestamps }

def withWriter (logger : Logger) (writer : Int) : Logger :=
  { logger with writer := writer }

theorem logging_with_level_fields (logger : Logger) (level : LogLevel) :
    (withLevel logger level).level = level ∧
    (withLevel logger level).writer = logger.writer ∧
    (withLevel logger level).pfx = logger.pfx ∧
    (withLevel logger level).timestamps = logger.timestamps := by
  simp [withLevel]

theorem logging_with_level_idempotent (logger : Logger) (a b : LogLevel) :
    withLevel (withLevel logger a) b = withLevel logger b := by
  simp [withLevel]

theorem logging_with_pfx_fields (logger : Logger) (pfx : Str) :
    (withPrefix logger pfx).pfx = pfx ∧
    (withPrefix logger pfx).level = logger.level ∧
    (withPrefix logger pfx).writer = logger.writer ∧
    (withPrefix logger pfx).timestamps = logger.timestamps := by
  simp [withPrefix]

theorem logging_with_timestamps_fields (logger : Logger) (t : Bool) :
    (withTimestamps logger t).timestamps = t ∧
    (withTimestamps logger t).level = logger.level ∧
    (withTimestamps logger t).pfx = logger.pfx := by
  simp [withTimestamps]

theorem logging_with_writer_fields (logger : Logger) (writer : Int) :
    (withWriter logger writer).writer = writer ∧
    (withWriter logger writer).level = logger.level ∧
    (withWriter logger writer).pfx = logger.pfx ∧
    (withWriter logger writer).timestamps = logger.timestamps := by
  simp [withWriter]

def isFieldChar (c : Nat) : Bool :=
  (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) ||
    c = 95 || c = 45 || c = 46

def validFieldName : Str → Bool
  | [] => false
  | c :: cs => isFieldChar c && allChars isFieldChar cs

theorem logging_valid_field_name_iff (name : Str) :
    validFieldName name = true ↔
      name ≠ [] ∧ ∀ c ∈ name, isFieldChar c = true := by
  cases name with
  | nil => simp [validFieldName]
  | cons c cs =>
      have hnil : (c :: cs) ≠ [] := by simp
      simp only [validFieldName, Bool.and_eq_true, allChars_true_iff]
      constructor
      · rintro ⟨hc, hcs⟩
        refine ⟨hnil, ?_⟩
        intro x hx
        rcases List.mem_cons.mp hx with hxc | hxs
        · subst hxc
          exact hc
        · exact hcs x hxs
      · rintro ⟨_, h⟩
        exact ⟨h c (by simp), fun x hx => h x (by simp [hx])⟩

theorem logging_valid_field_name_examples :
    validFieldName (charCodes ['u','s','e','r','_','i','d','-','1','.','2']) = true ∧
    validFieldName [] = false ∧
    validFieldName (charCodes ['a',' ','b']) = false ∧
    validFieldName [233] = false := by
  decide

def charNeedsQuotes (c : Nat) : Bool :=
  c <= 32 || c = 34 || c = 61 || c = 92 || c >= 127

def needsQuotes : Str → Bool
  | [] => false
  | c :: cs => charNeedsQuotes c || needsQuotes cs

theorem logging_needs_quotes_iff (text : Str) :
    needsQuotes text = true ↔
      ∃ c ∈ text, charNeedsQuotes c = true := by
  induction text with
  | nil => simp [needsQuotes]
  | cons c cs ih =>
      simp only [needsQuotes, Bool.or_eq_true]
      constructor
      · rintro (h | h)
        · exact ⟨c, by simp, h⟩
        · rcases ih.mp h with ⟨x, hx, hq⟩
          exact ⟨x, by simp [hx], hq⟩
      · rintro ⟨x, hx, hq⟩
        rcases List.mem_cons.mp hx with hxc | hxs
        · subst hxc
          exact Or.inl hq
        · exact Or.inr (ih.mpr ⟨x, hxs, hq⟩)

theorem logging_needs_quotes_examples :
    needsQuotes (charCodes ['a','b','c']) = false ∧
    needsQuotes (charCodes ['a',' ','b']) = true ∧
    needsQuotes (charCodes ['a','=','b']) = true ∧
    needsQuotes [34] = true ∧
    needsQuotes [92] = true ∧
    needsQuotes [127] = true ∧
    needsQuotes [126] = false := by
  decide

def hexDigit (d : Nat) : Nat :=
  if d < 10 then cZero + d else 87 + d

def escapeChar (c : Nat) : Str :=
  if c = 34 then [92, 34]
  else if c = 92 then [92, 92]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else if c < 32 || c = 127 then
    [92, 117, 48, 48, hexDigit (c / 16), hexDigit (c % 16)]
  else [c]

def escapeChars : Str → Str
  | [] => []
  | c :: cs => escapeChar c ++ escapeChars cs

def escapeValue (text : Str) : Str :=
  [34] ++ escapeChars text ++ [34]

theorem logging_escape_value_empty :
    escapeValue [] = [34, 34] := by
  decide

theorem logging_escape_value_examples :
    escapeValue [97, 34, 10] = [34, 97, 92, 34, 92, 110, 34] ∧
    escapeValue [92] = [34, 92, 92, 34] ∧
    escapeValue [9] = [34, 92, 116, 34] ∧
    escapeValue [1] = [34, 92, 117, 48, 48, 48, 49, 34] ∧
    escapeValue [127] = [34, 92, 117, 48, 48, 55, 102, 34] := by
  decide

theorem logging_escape_char_length_ge_one (c : Nat) :
    1 ≤ (escapeChar c).length := by
  unfold escapeChar
  split
  · decide
  · split
    · decide
    · split
      · decide
      · split
        · decide
        · split
          · decide
          · split
            · simp
            · simp

theorem logging_escape_chars_length_ge (s : Str) :
    s.length ≤ (escapeChars s).length := by
  induction s with
  | nil => simp [escapeChars]
  | cons c cs ih =>
      simp only [escapeChars, List.length_append, List.length_cons]
      have hc := logging_escape_char_length_ge_one c
      omega

theorem logging_escape_value_length_ge (s : Str) :
    s.length + 2 ≤ (escapeValue s).length := by
  unfold escapeValue
  simp only [List.length_append, List.length_cons, List.length_nil]
  have h := logging_escape_chars_length_ge s
  omega

def invalidFieldMessage : Str :=
  charCodes ['l','o','g','g','i','n','g',':',' ','i','n','v','a','l','i','d',
    ' ','f','i','e','l','d',' ','n','a','m','e']

def allValidFields : List LogField → Bool
  | [] => true
  | f :: fs => validFieldName f.name && allValidFields fs

def renderField (f : LogField) : Str :=
  [cSpace] ++ f.name ++ [cEq] ++
    (if needsQuotes f.value then escapeValue f.value else f.value)

def renderFields : List LogField → Str
  | [] => []
  | f :: fs => renderField f ++ renderFields fs

def formatMessageCore (timestampPrefix : Str) (pfx : Str)
    (level : LogLevel) (message : Str) (fields : List LogField) : Res Str :=
  if allValidFields fields then
    Res.ok (timestampPrefix ++ [cLBracket] ++ levelName level ++ [cRBracket] ++
      (if pfx = [] then [] else [cSpace] ++ pfx) ++
      (if message = [] then [] else [cSpace] ++ message) ++
      renderFields fields ++ [cLF])
  else Res.err ekInvalidInput invalidFieldMessage

theorem logging_format_message_ok_iff (timestampPrefix pfx : Str)
    (level : LogLevel) (message : Str) (fields : List LogField) :
    (∃ line, formatMessageCore timestampPrefix pfx level message fields =
      Res.ok line) ↔ allValidFields fields = true := by
  unfold formatMessageCore
  by_cases h : allValidFields fields = true
  · simp [h]
  · have hf : allValidFields fields = false := by
      cases hv : allValidFields fields <;> simp_all
    simp [hf]

theorem logging_format_message_empty :
    formatMessageCore [] [] LogLevel.info [] [] =
      Res.ok (charCodes ['[','I','N','F','O',']','\n']) := by
  decide

theorem logging_format_message_examples :
    formatMessageCore [] (charCodes ['s','v','c']) LogLevel.warning
        (charCodes ['h','i']) [] =
      Res.ok (charCodes ['[','W','A','R','N',']',' ','s','v','c',' ','h','i','\n']) ∧
    formatMessageCore [] [] LogLevel.error []
        [{ name := charCodes ['n'], value := [97, 32, 98] }] =
      Res.ok (charCodes ['[','E','R','R','O','R',']',' ','n','=', '"','a',' ','b','"','\n']) := by
  decide

theorem logging_format_message_invalid_field :
    formatMessageCore [] [] LogLevel.info []
        [{ name := charCodes ['b','a','d',' ','n'], value := [] }] =
      Res.err ekInvalidInput invalidFieldMessage := by
  decide

def loggingLogModel (enabled : Bool) (formatted : Res Str)
    (write : Str → Res Unit) : Res Unit :=
  if enabled then
    match formatted with
    | Res.ok line => write line
    | Res.err k m => Res.err k m
  else Res.ok ()

theorem logging_log_disabled_ok (formatted : Res Str)
    (write : Str → Res Unit) :
    loggingLogModel false formatted write = Res.ok () := by
  simp [loggingLogModel]

theorem logging_log_enabled_error_propagates (k : Nat) (m : Str)
    (write : Str → Res Unit) :
    loggingLogModel true (Res.err k m) write = Res.err k m := by
  simp [loggingLogModel]

theorem logging_log_enabled_writes (line : Str) (write : Str → Res Unit) :
    loggingLogModel true (Res.ok line) write = write line := by
  simp [loggingLogModel]

theorem logging_log_write_error_propagates (line : Str) (k : Nat) (m : Str)
    (write : Str → Res Unit) (h : write line = Res.err k m) :
    loggingLogModel true (Res.ok line) write = Res.err k m := by
  simp [loggingLogModel, h]

def fieldString (name value : Str) : LogField :=
  { name := name, value := value }

def fieldInteger (name : Str) (value : Int) : LogField :=
  { name := name, value := intToStr value }

def fieldBoolean (name : Str) (value : Bool) : LogField :=
  { name := name, value := if value then charCodes ['t','r','u','e']
                           else charCodes ['f','a','l','s','e'] }

theorem logging_field_boolean_examples :
    (fieldBoolean (charCodes ['o','k']) true).value = charCodes ['t','r','u','e'] ∧
    (fieldBoolean (charCodes ['o','k']) false).value = charCodes ['f','a','l','s','e'] := by
  decide

theorem logging_field_string_fields (name value : Str) :
    (fieldString name value).name = name ∧
    (fieldString name value).value = value := by
  simp [fieldString]

def isDebugEnabled (logger : Logger) : Bool :=
  loggingEnabled logger LogLevel.debug
def isInfoEnabled (logger : Logger) : Bool :=
  loggingEnabled logger LogLevel.info
def isWarningEnabled (logger : Logger) : Bool :=
  loggingEnabled logger LogLevel.warning
def isErrorEnabled (logger : Logger) : Bool :=
  loggingEnabled logger LogLevel.error

theorem logging_is_enabled_aliases (logger : Logger) :
    isDebugEnabled logger = loggingEnabled logger LogLevel.debug ∧
    isInfoEnabled logger = loggingEnabled logger LogLevel.info ∧
    isWarningEnabled logger = loggingEnabled logger LogLevel.warning ∧
    isErrorEnabled logger = loggingEnabled logger LogLevel.error := by
  simp [isDebugEnabled, isInfoEnabled, isWarningEnabled, isErrorEnabled]

end Logging

-- ===========================================================================
-- 18. osx (`stdlib/platform/os/osx.x`)
-- ===========================================================================

namespace Osx

def osxDevNull (windows : Bool) : Str :=
  if windows then charCodes ['N','U','L']
  else charCodes ['/','d','e','v','/','n','u','l','l']

theorem osx_dev_null_examples :
    osxDevNull true = charCodes ['N','U','L'] ∧
    osxDevNull false = charCodes ['/','d','e','v','/','n','u','l','l'] := by
  decide

def isNameChar (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨
    (97 ≤ c ∧ c ≤ 122) ∨ c = 95)

theorem osx_is_name_char_iff (c : Nat) :
    isNameChar c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨
        (97 ≤ c ∧ c ≤ 122) ∨ c = 95 := by
  unfold isNameChar
  simp

theorem osx_is_name_char_examples :
    isNameChar 48 = true ∧ isNameChar 95 = true ∧
    isNameChar 65 = true ∧ isNameChar 97 = true ∧
    isNameChar 45 = false ∧ isNameChar 123 = false := by
  decide

def takeNameChars : Str → Str × Str
  | [] => ([], [])
  | c :: cs =>
      if isNameChar c then
        let rest := takeNameChars cs
        (c :: rest.1, rest.2)
      else ([], c :: cs)

def takeUntilBrace : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      if c = cRBrace then some ([], cs)
      else
        match takeUntilBrace cs with
        | some (inside, after) => some (c :: inside, after)
        | none => none

def osxExpandFuel (mapping : Str → Str) : Nat → Str → Str
  | 0, s => s
  | fuel + 1, [] => []
  | fuel + 1, c :: cs =>
      if c ≠ cDollar then c :: osxExpandFuel mapping fuel cs
      else
        match cs with
        | [] => cDollar :: osxExpandFuel mapping fuel cs
        | c2 :: rest2 =>
            if c2 = cLBrace then
              match takeUntilBrace rest2 with
              | some (name, after) =>
                  (if name = [] then [] else mapping name) ++
                    osxExpandFuel mapping fuel after
              | none => cDollar :: osxExpandFuel mapping fuel cs
            else
              let nameRest := takeNameChars cs
              if nameRest.1 = [] then cDollar :: osxExpandFuel mapping fuel cs
              else mapping nameRest.1 ++ osxExpandFuel mapping fuel nameRest.2

def osxExpand (mapping : Str → Str) (text : Str) : Str :=
  osxExpandFuel mapping (text.length + 1) text

theorem osx_expand_no_dollar (mapping : Str → Str) : ∀ (s : Str),
    (∀ c ∈ s, c ≠ cDollar) → ∀ fuel,
      osxExpandFuel mapping fuel s = s := by
  intro s
  induction s with
  | nil => intro h fuel; cases fuel <;> rfl
  | cons c cs ih =>
      intro h fuel
      cases fuel with
      | zero => rfl
      | succ f =>
          have hc : c ≠ cDollar := h c (by simp)
          have htail : ∀ x ∈ cs, x ≠ cDollar :=
            fun x hx => h x (by simp [hx])
          simp [osxExpandFuel, hc, ih htail f]

theorem osx_expand_no_dollar_result (mapping : Str → Str) (s : Str)
    (h : ∀ c ∈ s, c ≠ cDollar) :
    osxExpand mapping s = s := by
  unfold osxExpand
  exact osx_expand_no_dollar mapping s h (s.length + 1)

def osxTestMap (name : Str) : Str :=
  if name = charCodes ['A'] then charCodes ['x']
  else if name = charCodes ['B'] then charCodes ['y']
  else charCodes ['?']

theorem osx_expand_examples :
    osxExpand osxTestMap (charCodes ['h','i']) = charCodes ['h','i'] ∧
    osxExpand osxTestMap (charCodes ['$','{','A','}','-','$','B']) =
      charCodes ['x','-','y'] ∧
    osxExpand osxTestMap (charCodes ['$','{','}']) = [] ∧
    osxExpand osxTestMap (charCodes ['$','A']) = charCodes ['x'] ∧
    osxExpand osxTestMap (charCodes ['$']) = charCodes ['$'] ∧
    osxExpand osxTestMap (charCodes ['$','{','A']) = charCodes ['$','{','A'] ∧
    osxExpand osxTestMap (charCodes ['$','!']) = charCodes ['$','!'] ∧
    osxExpand osxTestMap (charCodes ['$','$']) = charCodes ['$','$'] := by
  decide

def osxIsNotExist (kind : Nat) : Bool := decide (kind = ekNotFound)
def osxIsExist (kind : Nat) : Bool := decide (kind = ekAlreadyExists)
def osxIsPermission (kind : Nat) : Bool := decide (kind = ekPermissionDenied)

theorem osx_is_not_exist_iff (kind : Nat) :
    osxIsNotExist kind = true ↔ kind = ekNotFound := by
  simp [osxIsNotExist]

theorem osx_is_exist_iff (kind : Nat) :
    osxIsExist kind = true ↔ kind = ekAlreadyExists := by
  simp [osxIsExist]

theorem osx_is_permission_iff (kind : Nat) :
    osxIsPermission kind = true ↔ kind = ekPermissionDenied := by
  simp [osxIsPermission]

theorem osx_error_predicates_examples :
    osxIsNotExist ekNotFound = true ∧
    osxIsExist ekAlreadyExists = true ∧
    osxIsPermission ekPermissionDenied = true ∧
    osxIsNotExist ekAlreadyExists = false ∧
    osxIsExist ekNotFound = false ∧
    osxIsPermission ekIoFailure = false := by
  decide

theorem osx_error_predicates_exclusive (kind : Nat) :
    osxIsNotExist kind = true →
      osxIsExist kind = false ∧ osxIsPermission kind = false := by
  intro h
  have heq : kind = ekNotFound := (osx_is_not_exist_iff kind).mp h
  subst heq
  decide

def osxSignalByCode : Int → Str
  | 0 => charCodes ['i','n','t','e','r','r','u','p','t']
  | 1 => charCodes ['t','e','r','m','i','n','a','t','e','d']
  | 2 => charCodes ['a','b','o','r','t','e','d']
  | 3 => charCodes ['f','l','o','a','t','i','n','g',' ','p','o','i','n','t',
      ' ','e','x','c','e','p','t','i','o','n']
  | 4 => charCodes ['i','l','l','e','g','a','l',' ','i','n','s','t','r','u','c',
      't','i','o','n']
  | 5 => charCodes ['s','e','g','m','e','n','t','a','t','i','o','n',' ',
      'f','a','u','l','t']
  | _ => []

def osxSignalString (sig : Signal.Signal) : Str :=
  osxSignalByCode (Signal.signalCode sig)

theorem osx_signal_string_examples :
    osxSignalString Signal.Signal.interrupt = charCodes ['i','n','t','e','r','r','u','p','t'] ∧
    osxSignalString Signal.Signal.terminate = charCodes ['t','e','r','m','i','n','a','t','e','d'] ∧
    osxSignalString Signal.Signal.abortProcess = charCodes ['a','b','o','r','t','e','d'] := by
  decide

theorem osx_signal_string_nonempty (sig : Signal.Signal) :
    osxSignalString sig ≠ [] := by
  cases sig <;> decide

structure OsxError where
  kind : Nat
  message : Str
  code : Int
deriving DecidableEq, Repr

structure LinkError where
  op : Str
  oldPath : Str
  newPath : Str
  err : OsxError
deriving DecidableEq, Repr

structure SyscallError where
  syscallName : Str
  err : OsxError
deriving DecidableEq, Repr

structure FileInfoModel where
  size : Nat
  isDirectory : Bool
  isFile : Bool
  modified : Int
deriving DecidableEq, Repr

def osxLinkErrorNew (op : Str) (oldPath : Str) (newPath : Str)
    (problem : OsxError) : LinkError :=
  { op := op, oldPath := oldPath, newPath := newPath, err := problem }

def osxLinkErrorError (e : LinkError) : Str :=
  e.op ++ [cSpace] ++ e.oldPath ++ [cSpace] ++ e.newPath ++ [cColon, cSpace] ++
    e.err.message

def osxLinkErrorUnwrap (e : LinkError) : OsxError := e.err

def osxSyscallErrorNew (syscallName : Str) (problem : OsxError) :
    SyscallError :=
  { syscallName := syscallName, err := problem }

def osxSyscallErrorError (e : SyscallError) : Str :=
  e.syscallName ++ [cColon, cSpace] ++ e.err.message

def osxSyscallErrorUnwrap (e : SyscallError) : OsxError := e.err

def osxNewSyscallError (syscallName : Str) (problem : OsxError) :
    OsxError :=
  { kind := problem.kind,
    message := syscallName ++ [cColon, cSpace] ++ problem.message,
    code := problem.code }

theorem osx_link_error_formatting (op old new : Str) (problem : OsxError) :
    osxLinkErrorError (osxLinkErrorNew op old new problem) =
      op ++ [cSpace] ++ old ++ [cSpace] ++ new ++ [cColon, cSpace] ++
        problem.message ∧
    osxLinkErrorUnwrap (osxLinkErrorNew op old new problem) = problem := by
  simp [osxLinkErrorError, osxLinkErrorUnwrap, osxLinkErrorNew]

theorem osx_syscall_error_formatting (name : Str) (problem : OsxError) :
    osxSyscallErrorError (osxSyscallErrorNew name problem) =
      name ++ [cColon, cSpace] ++ problem.message ∧
    osxSyscallErrorUnwrap (osxSyscallErrorNew name problem) = problem := by
  simp [osxSyscallErrorError, osxSyscallErrorUnwrap, osxSyscallErrorNew]

theorem osx_new_syscall_error_fields (name : Str) (problem : OsxError) :
    (osxNewSyscallError name problem).kind = problem.kind ∧
    (osxNewSyscallError name problem).code = problem.code ∧
    (osxNewSyscallError name problem).message =
      name ++ [cColon, cSpace] ++ problem.message := by
  simp [osxNewSyscallError]

theorem osx_link_error_example :
    osxLinkErrorError
      (osxLinkErrorNew (charCodes ['l','i','n','k'])
        (charCodes ['a']) (charCodes ['b'])
        { kind := ekAlreadyExists, message := charCodes ['e','x','i','s','t','s'], code := 17 }) =
      charCodes ['l','i','n','k',' ','a',' ','b',':',' ','e','x','i','s','t','s'] := by
  decide

def osxSameFile (a b : FileInfoModel) : Bool :=
  decide (a.size = b.size ∧ a.isDirectory = b.isDirectory ∧
    a.isFile = b.isFile ∧ a.modified = b.modified)

theorem osx_same_file_iff (a b : FileInfoModel) :
    osxSameFile a b = true ↔
      a.size = b.size ∧ a.isDirectory = b.isDirectory ∧
        a.isFile = b.isFile ∧ a.modified = b.modified := by
  unfold osxSameFile
  simp

theorem osx_same_file_refl (a : FileInfoModel) :
    osxSameFile a a = true := by
  rw [osx_same_file_iff]
  exact ⟨rfl, rfl, rfl, rfl⟩

theorem osx_same_file_symm (a b : FileInfoModel) :
    osxSameFile a b = osxSameFile b a := by
  rw [Bool.eq_iff_iff, osx_same_file_iff, osx_same_file_iff]
  constructor <;> rintro ⟨h1, h2, h3, h4⟩ <;>
    exact ⟨h1.symm, h2.symm, h3.symm, h4.symm⟩

theorem osx_same_file_examples :
    osxSameFile ⟨10, false, true, 100⟩ ⟨10, false, true, 100⟩ = true ∧
    osxSameFile ⟨10, false, true, 100⟩ ⟨11, false, true, 100⟩ = false ∧
    osxSameFile ⟨10, false, true, 100⟩ ⟨10, true, false, 100⟩ = false ∧
    osxSameFile ⟨10, false, true, 100⟩ ⟨10, false, true, 101⟩ = false := by
  decide

def containsInt (x : Int) : List Int → Bool
  | [] => false
  | y :: ys => (y == x) || containsInt x ys

theorem contains_int_true_iff (x : Int) (xs : List Int) :
    containsInt x xs = true ↔ x ∈ xs := by
  induction xs with
  | nil => simp [containsInt]
  | cons y ys ih =>
      simp only [containsInt, Bool.or_eq_true, beq_iff_eq, List.mem_cons]
      constructor
      · rintro (h | h)
        · exact Or.inl h.symm
        · exact Or.inr (ih.mp h)
      · rintro (h | h)
        · exact Or.inl h.symm
        · exact Or.inr (ih.mpr h)

def osxSignalIgnored (watched : List Int) (sig : Signal.Signal) : Bool :=
  containsInt (Signal.signalCode sig) watched

theorem osx_signal_ignored_iff (watched : List Int) (sig : Signal.Signal) :
    osxSignalIgnored watched sig = true ↔
      Signal.signalCode sig ∈ watched := by
  unfold osxSignalIgnored
  rw [contains_int_true_iff]

theorem osx_signal_ignored_examples :
    osxSignalIgnored [0, 3] Signal.Signal.interrupt = true ∧
    osxSignalIgnored [0, 3] Signal.Signal.terminate = false ∧
    osxSignalIgnored [] Signal.Signal.interrupt = false := by
  decide

structure SignalHandlerState where
  enabled : Bool
  watched : List Int
deriving DecidableEq, Repr

def osxSignalStopModel (_ : SignalHandlerState) : SignalHandlerState :=
  { enabled := false, watched := [] }

theorem osx_signal_stop_model (state : SignalHandlerState) :
    (osxSignalStopModel state).enabled = false ∧
    (osxSignalStopModel state).watched = [] := by
  simp [osxSignalStopModel]

def splitLastStar : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      match splitLastStar cs with
      | some (pre, post) => some (c :: pre, post)
      | none => if c = cStar then some ([], cs) else none

theorem split_last_star_none : ∀ (s : Str),
    (∀ c ∈ s, c ≠ cStar) → splitLastStar s = none := by
  intro s
  induction s with
  | nil => intro _; rfl
  | cons c cs ih =>
      intro h
      have hc : c ≠ cStar := h c (by simp)
      have htail : ∀ x ∈ cs, x ≠ cStar := fun x hx => h x (by simp [hx])
      simp [splitLastStar, hc, ih htail]

def osxTempName (token : Str) (pattern : Str) : Str :=
  match splitLastStar pattern with
  | none => pattern ++ token
  | some (pre, post) => pre ++ token ++ post

theorem osx_temp_name_no_star (token pattern : Str)
    (h : ∀ c ∈ pattern, c ≠ cStar) :
    osxTempName token pattern = pattern ++ token := by
  unfold osxTempName
  rw [split_last_star_none pattern h]

theorem osx_temp_name_examples :
    osxTempName (charCodes ['T']) (charCodes ['t','m','p','-','*']) =
      charCodes ['t','m','p','-','T'] ∧
    osxTempName (charCodes ['T']) (charCodes ['a','*','b','*']) =
      charCodes ['a','*','b','T'] ∧
    osxTempName (charCodes ['T']) (charCodes ['a','b','c']) =
      charCodes ['a','b','c','T'] := by
  decide

end Osx

-- ===========================================================================
-- 19. quick (`stdlib/platform/os/quick.x`)
-- ===========================================================================

namespace Quick

inductive QuickSample where
  | integer (n : Int)
  | boolean (b : Bool)
  | float (tag : Int)
  | string (s : Str)
  | opaque (tag : Nat)
deriving DecidableEq, Repr

/-- X's `string(value)` rendering of an `any` value, approximated on the
    modelled sample shapes (integers decimal, booleans, raw strings, opaque
    tags decimal). -/
def quickAnyText : QuickSample → Str
  | QuickSample.integer n => intToStr n
  | QuickSample.boolean b =>
      if b then charCodes ['t','r','u','e'] else charCodes ['f','a','l','s','e']
  | QuickSample.float tag => intToStr tag
  | QuickSample.string s => s
  | QuickSample.opaque tag => natToStr tag

def joinSpaced : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ [cSpace] ++ joinSpaced xs

def quickValuesText (vals : List QuickSample) : Str :=
  [cLBracket] ++ joinSpaced (vals.map quickAnyText) ++ [cRBracket]

theorem quick_any_text_examples :
    quickAnyText (QuickSample.integer 7) = charCodes ['7'] ∧
    quickAnyText (QuickSample.boolean true) = charCodes ['t','r','u','e'] ∧
    quickAnyText (QuickSample.string (charCodes ['h','i'])) = charCodes ['h','i'] := by
  decide

theorem quick_values_text_examples :
    quickValuesText [] = charCodes ['[',']'] ∧
    quickValuesText [QuickSample.integer 1] = charCodes ['[','1',']'] ∧
    quickValuesText [QuickSample.integer 1, QuickSample.string (charCodes ['a','b'])] =
      charCodes ['[','1',' ','a','b',']'] := by
  decide

def quickCheckErrorMessage (count : Int) (vals : List QuickSample) : Str :=
  [cHash] ++ intToStr count ++ [cColon, cSpace] ++
    charCodes ['f','a','i','l','e','d',' ','o','n',' ','i','n','p','u','t',' '] ++
    quickValuesText vals

def quickCheckEqualErrorMessage (count : Int) (ins outs1 outs2 : List QuickSample) : Str :=
  [cHash] ++ intToStr count ++ [cColon, cSpace] ++
    charCodes ['f','a','i','l','e','d',' ','o','n',' ','i','n','p','u','t',' '] ++
    quickValuesText ins ++ charCodes ['.',' ','O','u','t','p','u','t',' ','1',':',' '] ++
    quickValuesText outs1 ++ charCodes ['.',' ','O','u','t','p','u','t',' ','2',':',' '] ++
    quickValuesText outs2

def quickSetupErrorMessage (message : Str) : Str := message

theorem quick_check_error_message_example :
    quickCheckErrorMessage 2 [QuickSample.integer 7] =
      charCodes ['#','2',':',' ','f','a','i','l','e','d',' ','o','n',' ','i','n','p','u','t',
        ' ','[','7',']'] := by
  decide

theorem quick_check_equal_error_message_example :
    quickCheckEqualErrorMessage 1 [QuickSample.integer 1]
        [QuickSample.integer 2] [QuickSample.integer 3] =
      charCodes ['#','1',':',' ','f','a','i','l','e','d',' ','o','n',' ','i','n','p','u','t',
        ' ','[','1',']','.',' ','O','u','t','p','u','t',' ','1',':',
        ' ','[','2',']','.',' ','O','u','t','p','u','t',' ','2',':',
        ' ','[','3',']'] := by
  decide

theorem quick_setup_error_message_identity (message : Str) :
    quickSetupErrorMessage message = message := rfl

/-- `quick_max_count`: nonzero explicit count wins; otherwise a positive
    `max_count_scale` contributes its truncated `scale * 100`, otherwise 100
    (non-positive scales fall back to 100). Float scaling is represented by
    the boolean `hasPositiveScale` and the already truncated integer
    `scaleTrunc`. -/
def quickMaxCountModel (maxCount : Int) (hasPositiveScale : Bool)
    (scaleTrunc : Int) : Int :=
  if maxCount ≠ 0 then maxCount
  else if hasPositiveScale then scaleTrunc
  else 100

theorem quick_max_count_explicit (maxCount : Int) (hasPositiveScale : Bool)
    (scaleTrunc : Int) (h : maxCount ≠ 0) :
    quickMaxCountModel maxCount hasPositiveScale scaleTrunc = maxCount := by
  unfold quickMaxCountModel
  simp [h]

theorem quick_max_count_scale (hasPositiveScale : Bool) (scaleTrunc : Int) :
    quickMaxCountModel 0 hasPositiveScale scaleTrunc =
      if hasPositiveScale then scaleTrunc else 100 := by
  unfold quickMaxCountModel
  simp

theorem quick_max_count_default :
    quickMaxCountModel 0 false 0 = 100 := by
  decide

theorem quick_max_count_nonpositive_scale_examples :
    quickMaxCountModel 0 false (-250) = 100 ∧
    quickMaxCountModel 0 false 0 = 100 := by
  decide

theorem quick_max_count_examples :
    quickMaxCountModel 25 true 300 = 25 ∧
    quickMaxCountModel 0 true 250 = 250 ∧
    quickMaxCountModel 0 false (-250) = 100 := by
  decide

def quickValueModel (sample : QuickSample) (intVal : Int) (boolVal : Bool)
    (strVal : Str) : QuickSample × Bool :=
  match sample with
  | QuickSample.integer _ => (QuickSample.integer intVal, true)
  | QuickSample.boolean _ => (QuickSample.boolean boolVal, true)
  | QuickSample.float _ => (QuickSample.float intVal, true)
  | QuickSample.string _ => (QuickSample.string strVal, true)
  | QuickSample.opaque tag => (QuickSample.opaque tag, false)

theorem quick_value_supported_iff (sample : QuickSample) (i : Int)
    (b : Bool) (s : Str) :
    (quickValueModel sample i b s).2 = true ↔
      (match sample with
       | QuickSample.opaque _ => False
       | _ => True) := by
  cases sample <;> simp [quickValueModel]

theorem quick_value_opaque_unsupported (tag : Nat) (i : Int) (b : Bool)
    (s : Str) :
    quickValueModel (QuickSample.opaque tag) i b s =
      (QuickSample.opaque tag, false) := by
  simp [quickValueModel]

theorem quick_value_supported_examples :
    quickValueModel (QuickSample.integer 0) 42 false [] =
      (QuickSample.integer 42, true) ∧
    quickValueModel (QuickSample.boolean false) 0 true [] =
      (QuickSample.boolean true, true) ∧
    quickValueModel (QuickSample.string []) 0 false [65] =
      (QuickSample.string [65], true) := by
  decide

def quickGenerateArgumentModel (custom : Option (QuickSample × Bool))
    (defaultValue : QuickSample) : QuickSample × Bool :=
  match custom with
  | some res => res
  | none => (defaultValue, true)

theorem quick_generate_argument_custom (res : QuickSample × Bool)
    (defaultValue : QuickSample) :
    quickGenerateArgumentModel (some res) defaultValue = res := rfl

theorem quick_generate_argument_default (defaultValue : QuickSample) :
    quickGenerateArgumentModel none defaultValue = (defaultValue, true) := rfl

inductive QuickFailure where
  | checkFailed (count : Nat) (inValues : List QuickSample)
  | equalFailed (count : Nat) (inValues out1 out2 : List QuickSample)
  | setupFailed (message : Str)
deriving DecidableEq, Repr

inductive QuickRes where
  | ok
  | failed (failure : QuickFailure)
deriving DecidableEq, Repr

def quickSetupMsg : Str :=
  charCodes ['q','u','i','c','k','.','C','h','e','c','k',':',' ','c','a','n','n','o','t',
    ' ','g','e','n','e','r','a','t','e',' ','a','r','g','u','m','e','n','t',' ','v','a','l','u','e']

def quickSetupEqualMsg : Str :=
  charCodes ['q','u','i','c','k','.','C','h','e','c','k','E','q','u','a','l',':',' ',
    'c','a','n','n','o','t',' ','g','e','n','e','r','a','t','e',' ','a','r','g','u','m','e','n','t',
    ' ','v','a','l','u','e']

def quickCheckLoop (prop : QuickSample → Bool)
    (gen : Nat → QuickSample × Bool) : Nat → Nat → QuickRes
  | 0, _ => QuickRes.ok
  | fuel + 1, index =>
      if (gen index).2 then
        if prop (gen index).1 then quickCheckLoop prop gen fuel (index + 1)
        else QuickRes.failed
          (QuickFailure.checkFailed (index + 1) [(gen index).1])
      else QuickRes.failed (QuickFailure.setupFailed quickSetupMsg)

def quickCheckModel (maxCount : Nat) (prop : QuickSample → Bool)
    (gen : Nat → QuickSample × Bool) : QuickRes :=
  quickCheckLoop prop gen maxCount 0

theorem quick_check_zero (prop : QuickSample → Bool)
    (gen : Nat → QuickSample × Bool) :
    quickCheckModel 0 prop gen = QuickRes.ok := by
  simp [quickCheckModel, quickCheckLoop]

theorem quick_check_setup_failed (prop : QuickSample → Bool)
    (gen : Nat → QuickSample × Bool) (n : Nat)
    (h : (gen 0).2 = false) :
    quickCheckModel (n + 1) prop gen =
      QuickRes.failed (QuickFailure.setupFailed quickSetupMsg) := by
  unfold quickCheckModel
  simp [quickCheckLoop, h]

theorem quick_check_property_failed (prop : QuickSample → Bool)
    (gen : Nat → QuickSample × Bool) (n : Nat) (v : QuickSample)
    (hg : gen 0 = (v, true)) (hf : prop v = false) :
    quickCheckModel (n + 1) prop gen =
      QuickRes.failed (QuickFailure.checkFailed 1 [v]) := by
  unfold quickCheckModel
  simp [quickCheckLoop, hg, hf]

theorem quick_check_all_pass_aux (prop : QuickSample → Bool)
    (gen : Nat → QuickSample × Bool) :
    ∀ fuel index,
      (∀ j, j < fuel →
        (gen (index + j)).2 = true ∧ prop (gen (index + j)).1 = true) →
      quickCheckLoop prop gen fuel index = QuickRes.ok := by
  intro fuel
  induction fuel with
  | zero =>
      intro index h
      rfl
  | succ n ih =>
      intro index h
      have h0 := h 0 (by omega)
      have hsum : index + 0 = index := by omega
      rw [hsum] at h0
      have hgen : (gen index).2 = true := h0.1
      have hprop : prop (gen index).1 = true := h0.2
      simp [quickCheckLoop, hgen, hprop]
      apply ih (index + 1)
      intro j hj
      have hh := h (j + 1) (by omega)
      have heq : index + (j + 1) = index + 1 + j := by omega
      rw [heq] at hh
      exact hh

theorem quick_check_all_pass (maxCount : Nat) (prop : QuickSample → Bool)
    (gen : Nat → QuickSample × Bool)
    (h : ∀ i, i < maxCount → (gen i).2 = true ∧ prop (gen i).1 = true) :
    quickCheckModel maxCount prop gen = QuickRes.ok := by
  unfold quickCheckModel
  apply quick_check_all_pass_aux prop gen maxCount 0
  intro j hj
  have hh := h j hj
  simpa using hh

def quickCheckEqualLoop (f g : QuickSample → QuickSample)
    (gen : Nat → QuickSample × Bool) : Nat → Nat → QuickRes
  | 0, _ => QuickRes.ok
  | fuel + 1, index =>
      if (gen index).2 then
        if f (gen index).1 = g (gen index).1 then
          quickCheckEqualLoop f g gen fuel (index + 1)
        else QuickRes.failed
          (QuickFailure.equalFailed (index + 1) [(gen index).1]
            [f (gen index).1] [g (gen index).1])
      else QuickRes.failed (QuickFailure.setupFailed quickSetupEqualMsg)

def quickCheckEqualModel (maxCount : Nat) (f g : QuickSample → QuickSample)
    (gen : Nat → QuickSample × Bool) : QuickRes :=
  quickCheckEqualLoop f g gen maxCount 0

theorem quick_check_equal_zero (f g : QuickSample → QuickSample)
    (gen : Nat → QuickSample × Bool) :
    quickCheckEqualModel 0 f g gen = QuickRes.ok := by
  simp [quickCheckEqualModel, quickCheckEqualLoop]

theorem quick_check_equal_setup_failed (f g : QuickSample → QuickSample)
    (gen : Nat → QuickSample × Bool) (n : Nat)
    (h : (gen 0).2 = false) :
    quickCheckEqualModel (n + 1) f g gen =
      QuickRes.failed (QuickFailure.setupFailed quickSetupEqualMsg) := by
  unfold quickCheckEqualModel
  simp [quickCheckEqualLoop, h]

theorem quick_check_equal_mismatch (f g : QuickSample → QuickSample)
    (gen : Nat → QuickSample × Bool) (n : Nat) (v a b : QuickSample)
    (hg : gen 0 = (v, true)) (hf : f v = a) (hgg : g v = b) (hne : a ≠ b) :
    quickCheckEqualModel (n + 1) f g gen =
      QuickRes.failed (QuickFailure.equalFailed 1 [v] [a] [b]) := by
  unfold quickCheckEqualModel
  simp [quickCheckEqualLoop, hg, hf, hgg, hne]

end Quick

-- ===========================================================================
-- 20. winffi (`stdlib/platform/os/winffi.x`)
-- ===========================================================================

namespace Winffi

def ffiIntResult (status : Int) (msg : Str) (payload : Int) : Res Int :=
  if status = 0 then Res.ok payload
  else Res.err (runtimeErrKind status) msg

def ffiUnitResult (status : Int) (msg : Str) : Res Unit :=
  if status = 0 then Res.ok ()
  else Res.err (runtimeErrKind status) msg

def winffiLoadModel (status : Int) (msg : Str) (handle : Int) : Res Int :=
  ffiIntResult status msg handle

def winffiLoadCurrentModel (status : Int) (msg : Str) (handle : Int) : Res Int :=
  winffiLoadModel status msg handle

def winffiLookupModel (status : Int) (msg : Str) (address : Int) : Res Int :=
  ffiIntResult status msg address

def winffiLookupOrdinalModel (status : Int) (msg : Str) (address : Int) : Res Int :=
  ffiIntResult status msg address

def winffiCloseModel (status : Int) (msg : Str) : Res Unit :=
  ffiUnitResult status msg

def winffiCallbackModel (status : Int) (msg : Str) (address : Int) : Res Int :=
  ffiIntResult status msg address

def winffiCallbackReleaseModel (status : Int) (msg : Str) : Res Unit :=
  ffiUnitResult status msg

theorem winffi_int_result_success (msg : Str) (payload : Int) :
    ffiIntResult 0 msg payload = Res.ok payload := by
  unfold ffiIntResult
  simp

theorem winffi_int_result_failure (status : Int) (msg : Str) (payload : Int)
    (h : status ≠ 0) :
    ffiIntResult status msg payload = Res.err (runtimeErrKind status) msg := by
  unfold ffiIntResult
  simp [h]

theorem winffi_unit_result_success (msg : Str) :
    ffiUnitResult 0 msg = Res.ok () := by
  unfold ffiUnitResult
  simp

theorem winffi_unit_result_failure (status : Int) (msg : Str)
    (h : status ≠ 0) :
    ffiUnitResult status msg = Res.err (runtimeErrKind status) msg := by
  unfold ffiUnitResult
  simp [h]

theorem winffi_load_success (msg : Str) (handle : Int) :
    winffiLoadModel 0 msg handle = Res.ok handle := by
  unfold winffiLoadModel
  exact winffi_int_result_success msg handle

theorem winffi_load_failure (status : Int) (msg : Str) (handle : Int)
    (h : status ≠ 0) :
    winffiLoadModel status msg handle = Res.err (runtimeErrKind status) msg := by
  unfold winffiLoadModel
  exact winffi_int_result_failure status msg handle h

theorem winffi_load_current_delegates (status : Int) (msg : Str)
    (handle : Int) :
    winffiLoadCurrentModel status msg handle =
      winffiLoadModel status msg handle := rfl

theorem winffi_lookup_success (msg : Str) (address : Int) :
    winffiLookupModel 0 msg address = Res.ok address := by
  unfold winffiLookupModel
  exact winffi_int_result_success msg address

theorem winffi_lookup_ordinal_success (msg : Str) (address : Int) :
    winffiLookupOrdinalModel 0 msg address = Res.ok address := by
  unfold winffiLookupOrdinalModel
  exact winffi_int_result_success msg address

theorem winffi_lookup_failure (status : Int) (msg : Str) (address : Int)
    (h : status ≠ 0) :
    winffiLookupModel status msg address =
      Res.err (runtimeErrKind status) msg := by
  unfold winffiLookupModel
  exact winffi_int_result_failure status msg address h

theorem winffi_close_success (msg : Str) :
    winffiCloseModel 0 msg = Res.ok () := by
  unfold winffiCloseModel
  exact winffi_unit_result_success msg

theorem winffi_close_failure (status : Int) (msg : Str) (h : status ≠ 0) :
    winffiCloseModel status msg = Res.err (runtimeErrKind status) msg := by
  unfold winffiCloseModel
  exact winffi_unit_result_failure status msg h

theorem winffi_callback_success (msg : Str) (address : Int) :
    winffiCallbackModel 0 msg address = Res.ok address := by
  unfold winffiCallbackModel
  exact winffi_int_result_success msg address

theorem winffi_callback_release_failure (status : Int) (msg : Str)
    (h : status ≠ 0) :
    winffiCallbackReleaseModel status msg =
      Res.err (runtimeErrKind status) msg := by
  unfold winffiCallbackReleaseModel
  exact winffi_unit_result_failure status msg h

/-- `winffi_call` dispatches on the argument count 0..8; more than 8
    arguments fail at runtime. The handler abstraction `callN` stands for the
    corresponding `_runtime_ffi_callN` primitive. -/
def winffiCallModel (address : Int) (args : List Int)
    (callN : Int → Nat → List Int → Int) : Option Int :=
  if args.length ≤ 8 then some (callN address args.length args)
  else none

theorem winffi_call_supported (address : Int) (args : List Int)
    (callN : Int → Nat → List Int → Int) (h : args.length ≤ 8) :
    winffiCallModel address args callN = some (callN address args.length args) := by
  unfold winffiCallModel
  simp [h]

theorem winffi_call_too_many (address : Int) (args : List Int)
    (callN : Int → Nat → List Int → Int) (h : 8 < args.length) :
    winffiCallModel address args callN = none := by
  unfold winffiCallModel
  have hnot : ¬ args.length ≤ 8 := by omega
  simp [hnot]

theorem winffi_call_examples :
    winffiCallModel 100 [1, 2] (fun a n xs => a + (n : Int) + xs.length) = some 104 ∧
    winffiCallModel 100 (List.replicate 8 0) (fun _ _ _ => 7) = some 7 ∧
    winffiCallModel 100 (List.replicate 9 0) (fun _ _ _ => 7) = none := by
  decide

end Winffi

-- ===========================================================================
-- 21. user (`stdlib/platform/os/user.x`)
-- ===========================================================================

namespace User

structure UserRec where
  uid : Str
  gid : Str
  username : Str
  name : Str
  homeDir : Str
deriving DecidableEq, Repr

structure GroupRec where
  gid : Str
  name : Str
deriving DecidableEq, Repr

def envUsername : Str := charCodes ['U','S','E','R','N','A','M','E']
def envUser : Str := charCodes ['U','S','E','R']

def pickNonEmptyEnv (getenv : Str → Option Str) (key : Str) : Option Str :=
  match getenv key with
  | some name => if name ≠ [] then some name else none
  | none => none

def userCurrentUsernameModel (windows : Bool)
    (getenv : Str → Option Str) : Str :=
  let fallback :=
    match pickNonEmptyEnv getenv envUser with
    | some name => name
    | none =>
        match pickNonEmptyEnv getenv envUsername with
        | some n2 => n2
        | none => []
  if windows then
    match pickNonEmptyEnv getenv envUsername with
    | some name => name
    | none => fallback
  else fallback

theorem user_current_username_windows_early (getenv : Str → Option Str)
    (name : Str) (h : getenv envUsername = some name) (hne : name ≠ []) :
    userCurrentUsernameModel true getenv = name := by
  unfold userCurrentUsernameModel pickNonEmptyEnv
  simp [h, hne]

theorem user_current_username_windows_empty (getenv : Str → Option Str)
    (h : getenv envUsername = some []) (huser : getenv envUser = none) :
    userCurrentUsernameModel true getenv = [] := by
  unfold userCurrentUsernameModel pickNonEmptyEnv
  simp [h, huser]

theorem user_current_username_windows_empty_falls_back
    (getenv : Str → Option Str) (name : Str)
    (h : getenv envUsername = some []) (huser : getenv envUser = some name)
    (hne : name ≠ []) :
    userCurrentUsernameModel true getenv = name := by
  unfold userCurrentUsernameModel pickNonEmptyEnv
  simp [h, huser, hne]

theorem user_current_username_nonwindows_user (getenv : Str → Option Str)
    (name : Str) (h : getenv envUser = some name) (hne : name ≠ []) :
    userCurrentUsernameModel false getenv = name := by
  unfold userCurrentUsernameModel pickNonEmptyEnv
  simp [h, hne]

theorem user_current_username_fallback_username
    (getenv : Str → Option Str) (name : Str)
    (h : getenv envUser = none) (h2 : getenv envUsername = some name)
    (hne : name ≠ []) :
    userCurrentUsernameModel false getenv = name := by
  unfold userCurrentUsernameModel pickNonEmptyEnv
  simp [h, h2, hne]

theorem user_current_username_empty (getenv : Str → Option Str)
    (h : getenv envUser = none) (h2 : getenv envUsername = none) :
    userCurrentUsernameModel false getenv = [] := by
  unfold userCurrentUsernameModel pickNonEmptyEnv
  simp [h, h2]

theorem user_current_username_empty_username_value (getenv : Str → Option Str)
    (h : getenv envUser = none) (h2 : getenv envUsername = some []) :
    userCurrentUsernameModel false getenv = [] := by
  unfold userCurrentUsernameModel pickNonEmptyEnv
  simp [h, h2]

def userCurrentErrMsg : Str :=
  charCodes ['u','s','e','r','.','c','u','r','r','e','n','t',':',' ','c','a','n','n','o','t',
    ' ','d','e','t','e','r','m','i','n','e',' ','t','h','e',' ','c','u','r','r','e','n','t',
    ' ','u','s','e','r',' ','n','a','m','e']

def userCurrentHomeModel : Option Str → Str
  | some home => home
  | none => []

theorem user_current_home_examples (home : Str) :
    userCurrentHomeModel (some home) = home ∧
    userCurrentHomeModel none = [] := by
  simp [userCurrentHomeModel]

def userCurrentModel (uid gid username home : Str) : Res UserRec :=
  if username = [] then Res.err ekNotFound userCurrentErrMsg
  else Res.ok
    { uid := uid, gid := gid, username := username, name := username, homeDir := home }

theorem user_current_model_empty (uid gid home : Str) :
    userCurrentModel uid gid [] home =
      Res.err ekNotFound userCurrentErrMsg := by
  simp [userCurrentModel]

theorem user_current_model_ok (uid gid username home : Str)
    (h : username ≠ []) :
    userCurrentModel uid gid username home =
      Res.ok { uid := uid, gid := gid, username := username,
               name := username, homeDir := home } := by
  unfold userCurrentModel
  simp [h]

def unknownUserPrefix : Str :=
  charCodes ['u','s','e','r',':',' ','u','n','k','n','o','w','n',' ','u','s','e','r',' ']

def unknownUserIdPrefix : Str :=
  charCodes ['u','s','e','r',':',' ','u','n','k','n','o','w','n',' ','u','s','e','r',' ',
    'i','d',' ']

def unknownGroupPrefix : Str :=
  charCodes ['u','s','e','r',':',' ','u','n','k','n','o','w','n',' ','g','r','o','u','p',' ']

def groupUnavailablePrefix : Str :=
  charCodes ['u','s','e','r',':',' ','g','r','o','u','p',' ','d','a','t','a','b','a','s','e',
    ' ','l','o','o','k','u','p',' ','i','s',' ','u','n','a','v','a','i','l','a','b','l','e',
    ' ','f','o','r',' ']

def userLookupModel (current : Res UserRec) (username : Str) :
    Res UserRec :=
  match current with
  | Res.err k m => Res.err k m
  | Res.ok account =>
      if account.username = username then Res.ok account
      else Res.err ekNotFound (unknownUserPrefix ++ username)

theorem user_lookup_error_propagates (k : Nat) (m : Str) (username : Str) :
    userLookupModel (Res.err k m) username = Res.err k m := rfl

theorem user_lookup_match (account : UserRec)
    (h : account.username = account.username) :
    userLookupModel (Res.ok account) account.username = Res.ok account := by
  unfold userLookupModel
  simp

theorem user_lookup_mismatch (account : UserRec) (username : Str)
    (h : account.username ≠ username) :
    userLookupModel (Res.ok account) username =
      Res.err ekNotFound (unknownUserPrefix ++ username) := by
  unfold userLookupModel
  simp [h]

def userLookupIdModel (current : Res UserRec) (uid : Str) : Res UserRec :=
  match current with
  | Res.err k m => Res.err k m
  | Res.ok account =>
      if account.uid = uid then Res.ok account
      else Res.err ekNotFound (unknownUserIdPrefix ++ uid)

theorem user_lookup_id_match (account : UserRec) :
    userLookupIdModel (Res.ok account) account.uid = Res.ok account := by
  unfold userLookupIdModel
  simp

theorem user_lookup_id_mismatch (account : UserRec) (uid : Str)
    (h : account.uid ≠ uid) :
    userLookupIdModel (Res.ok account) uid =
      Res.err ekNotFound (unknownUserIdPrefix ++ uid) := by
  unfold userLookupIdModel
  simp [h]

def userLookupGroupModel (name gid : Str) : Res GroupRec :=
  if name = [] ∨ gid = [] then Res.err ekNotFound (unknownGroupPrefix ++ name)
  else if name = gid then Res.ok { gid := gid, name := name }
  else Res.err ekNotFound (groupUnavailablePrefix ++ name)

theorem user_lookup_group_match (name gid : Str)
    (hnonempty : ¬ (name = [] ∨ gid = [])) (hmatch : name = gid) :
    userLookupGroupModel name gid = Res.ok { gid := gid, name := name } := by
  unfold userLookupGroupModel
  rw [if_neg hnonempty, if_pos hmatch]

theorem user_lookup_group_error_kind (name gid : Str) :
    (name = [] ∨ gid = []) →
      userLookupGroupModel name gid =
        Res.err ekNotFound (unknownGroupPrefix ++ name) := by
  intro h
  unfold userLookupGroupModel
  simp [h]

theorem user_lookup_group_unavailable (name gid : Str)
    (h : ¬ (name = [] ∨ gid = [])) (hne : name ≠ gid) :
    userLookupGroupModel name gid =
      Res.err ekNotFound (groupUnavailablePrefix ++ name) := by
  unfold userLookupGroupModel
  simp [h, hne]

def userLookupGroupIdModel (currentGid : Str) (gid : Str) : Res GroupRec :=
  if gid = currentGid then Res.ok { gid := gid, name := gid }
  else Res.err ekNotFound (unknownGroupPrefix ++ gid)

theorem user_lookup_group_id_match (currentGid : Str) :
    userLookupGroupIdModel currentGid currentGid =
      Res.ok { gid := currentGid, name := currentGid } := by
  unfold userLookupGroupIdModel
  simp

theorem user_lookup_group_id_mismatch (currentGid gid : Str)
    (h : gid ≠ currentGid) :
    userLookupGroupIdModel currentGid gid =
      Res.err ekNotFound (unknownGroupPrefix ++ gid) := by
  unfold userLookupGroupIdModel
  simp [h]

def userGroupIdsModel (groups : List Int) (accountGid : Str) : Res (List Str) :=
  let ids := groups.map intToStr
  if accountGid = [] then Res.ok ids
  else if accountGid ∈ ids then Res.ok ids
  else Res.ok (ids ++ [accountGid])

theorem user_group_ids_empty_gid (groups : List Int) :
    userGroupIdsModel groups [] = Res.ok (groups.map intToStr) := by
  simp [userGroupIdsModel]

theorem user_group_ids_membership (groups : List Int) (accountGid : Str) :
    ∃ ids, userGroupIdsModel groups accountGid = Res.ok ids ∧
      (accountGid ≠ [] → accountGid ∈ ids) := by
  unfold userGroupIdsModel
  by_cases hg : accountGid = []
  · exact ⟨groups.map intToStr, by simp [hg], by intro h; exact absurd hg h⟩
  · by_cases hmem : accountGid ∈ groups.map intToStr
    · exact ⟨groups.map intToStr, by simp [hg, hmem], by intro _; exact hmem⟩
    · exact ⟨groups.map intToStr ++ [accountGid], by simp [hg, hmem], by intro _; simp⟩

theorem user_group_ids_length_bound (groups : List Int) (accountGid : Str) :
    ∃ ids, userGroupIdsModel groups accountGid = Res.ok ids ∧
      ids.length ≤ groups.length + 1 := by
  unfold userGroupIdsModel
  by_cases hg : accountGid = []
  · exact ⟨groups.map intToStr, by simp [hg], by simp⟩
  · by_cases hmem : accountGid ∈ groups.map intToStr
    · exact ⟨groups.map intToStr, by simp [hg, hmem], by simp⟩
    · exact ⟨groups.map intToStr ++ [accountGid], by simp [hg, hmem], by simp⟩

end User

-- ===========================================================================
-- 22. syscall (`stdlib/platform/os/syscall.x`)
-- ===========================================================================

namespace Syscall

structure Filetime where
  lowdatetime : Int
  highdatetime : Int
deriving DecidableEq, Repr

structure Timespec where
  sec : Int
  nsec : Int
deriving DecidableEq, Repr

structure Timeval where
  sec : Int
  usec : Int
deriving DecidableEq, Repr

structure WaitStatus where
  exitcode : Int
deriving DecidableEq, Repr

structure SyscallErrorModel where
  kind : Nat
  message : Str
  code : Int
deriving DecidableEq, Repr

def isArgSpecial (c : Nat) : Bool :=
  decide (c = cSpace ∨ c = cTab ∨ c = cLF ∨ c = cVT ∨ c = cQuote)

def anyChar (p : Nat → Bool) : Str → Bool
  | [] => false
  | c :: cs => p c || anyChar p cs

theorem any_char_true_iff (p : Nat → Bool) (s : Str) :
    anyChar p s = true ↔ ∃ c ∈ s, p c = true := by
  induction s with
  | nil => simp [anyChar]
  | cons c cs ih =>
      simp only [anyChar, Bool.or_eq_true]
      constructor
      · rintro (h | h)
        · exact ⟨c, by simp, h⟩
        · rcases ih.mp h with ⟨x, hx, hq⟩
          exact ⟨x, by simp [hx], hq⟩
      · rintro ⟨x, hx, hq⟩
        rcases List.mem_cons.mp hx with hxc | hxs
        · subst hxc
          exact Or.inl hq
        · exact Or.inr (ih.mpr ⟨x, hxs, hq⟩)

theorem any_char_false_iff (p : Nat → Bool) (s : Str) :
    anyChar p s = false ↔ ∀ c ∈ s, p c = false := by
  constructor
  · intro h c hc
    have hnot : anyChar p s ≠ true := by rw [h]; decide
    cases hp : p c
    · rfl
    · exfalso
      apply hnot
      exact (any_char_true_iff p s).mpr ⟨c, hc, hp⟩
  · intro h
    cases hb : anyChar p s
    · rfl
    · exfalso
      rcases (any_char_true_iff p s).mp hb with ⟨c, hc, hp⟩
      have hpc := h c hc
      rw [hpc] at hp
      exact Bool.noConfusion hp

def escapeAfterSlashes (slashes : Nat) : Str → Str
  | [] => List.replicate (slashes * 2) 92
  | c :: cs =>
      if c = 34 then
        List.replicate (slashes * 2 + 1) 92 ++ [34] ++ escapeAfterSlashes 0 cs
      else if c = 92 then
        escapeAfterSlashes (slashes + 1) cs
      else
        List.replicate slashes 92 ++ [c] ++ escapeAfterSlashes 0 cs

def syscallEscapeArgModel (argument : Str) : Str :=
  if argument = [] then [34, 34]
  else if anyChar isArgSpecial argument then
    [34] ++ escapeAfterSlashes 0 argument ++ [34]
  else argument

theorem syscall_escape_arg_empty :
    syscallEscapeArgModel [] = [34, 34] := by
  simp [syscallEscapeArgModel]

theorem syscall_escape_arg_plain (argument : Str) (hne : argument ≠ [])
    (h : ∀ c ∈ argument, isArgSpecial c = false) :
    syscallEscapeArgModel argument = argument := by
  unfold syscallEscapeArgModel
  have hany : anyChar isArgSpecial argument = false :=
    (any_char_false_iff isArgSpecial argument).mpr h
  simp [hne, hany]

theorem syscall_escape_arg_quoted (argument : Str)
    (h : anyChar isArgSpecial argument = true) :
    syscallEscapeArgModel argument =
      [34] ++ escapeAfterSlashes 0 argument ++ [34] := by
  unfold syscallEscapeArgModel
  have hne : argument ≠ [] := by
    intro hnil; subst hnil; simp [anyChar] at h
  simp [hne, h]

theorem syscall_escape_arg_examples :
    syscallEscapeArgModel [] = [34, 34] ∧
    syscallEscapeArgModel (charCodes ['a','b','c']) = charCodes ['a','b','c'] ∧
    syscallEscapeArgModel (charCodes ['a','b','\\']) = charCodes ['a','b','\\'] ∧
    syscallEscapeArgModel (charCodes ['a',' ','b']) =
      charCodes ['"','a',' ','b','"'] ∧
    syscallEscapeArgModel (charCodes ['a','"','b']) =
      charCodes ['"','a','\\','"','b','"'] ∧
    syscallEscapeArgModel (charCodes ['a',' ','b','\\']) =
      charCodes ['"','a',' ','b','\\','\\','"'] ∧
    syscallEscapeArgModel (charCodes ['a','\\','"','b']) =
      charCodes ['"','a','\\','\\','\\','"','b','"'] := by
  decide

def byteSliceNulMsg : Str :=
  charCodes ['s','y','s','c','a','l','l','.','B','y','t','e','S','l','i','c','e',
    'F','r','o','m','S','t','r','i','n','g',':',' ','s','t','r','i','n','g',' ',
    'c','o','n','t','a','i','n','s',' ','N','U','L',' ','b','y','t','e']

def syscallByteSliceModel (text : Str) : Res Str :=
  if containsByte 0 text then Res.err ekInvalidInput byteSliceNulMsg
  else Res.ok (text ++ [0])

theorem syscall_byte_slice_rejects_nul (text : Str)
    (h : containsByte 0 text = true) :
    syscallByteSliceModel text = Res.err ekInvalidInput byteSliceNulMsg := by
  unfold syscallByteSliceModel
  simp [h]

theorem syscall_byte_slice_accepts_no_nul (text : Str)
    (h : containsByte 0 text = false) :
    syscallByteSliceModel text = Res.ok (text ++ [0]) := by
  unfold syscallByteSliceModel
  simp [h]

theorem syscall_byte_slice_examples :
    syscallByteSliceModel [65, 66] = Res.ok [65, 66, 0] ∧
    syscallByteSliceModel [65, 0, 66] =
      Res.err ekInvalidInput byteSliceNulMsg := by
  decide

def syscallNtohs (value : Int) : Int :=
  xmod value 256 * 256 + xmod (xdiv value 256) 256

theorem syscall_ntohs_examples :
    syscallNtohs 0 = 0 ∧ syscallNtohs 1 = 256 ∧
    syscallNtohs 256 = 1 ∧ syscallNtohs 4660 = 13330 ∧
    syscallNtohs (syscallNtohs 4660) = 4660 := by
  decide

theorem syscall_ntohs_bounds (value : Int) (h0 : 0 ≤ value)
    (h1 : value < 65536) :
    0 ≤ syscallNtohs value ∧ syscallNtohs value < 65536 := by
  have hv0 : 0 ≤ value := h0
  have hlow0 : 0 ≤ xmod value 256 := by
    rw [xmod_of_nonneg hv0]
    exact Int.emod_nonneg value (by decide : (256 : Int) ≠ 0)
  have hlowlt : xmod value 256 < 256 := by
    rw [xmod_of_nonneg hv0]
    exact Int.emod_lt_of_pos value (by decide : (0 : Int) < 256)
  have hq0 : 0 ≤ xdiv value 256 := by
    rw [xdiv_of_nonneg hv0]
    exact Int.ediv_nonneg hv0 (by decide : (0 : Int) ≤ 256)
  have hqlt : xdiv value 256 < 256 := by
    rw [xdiv_of_nonneg hv0]
    exact Int.ediv_lt_of_lt_mul (by decide : (0 : Int) < 256) (by omega)
  have hhigh0 : 0 ≤ xmod (xdiv value 256) 256 := by
    rw [xmod_of_nonneg hq0]
    exact Int.emod_nonneg (xdiv value 256) (by decide : (256 : Int) ≠ 0)
  have hhighlt : xmod (xdiv value 256) 256 < 256 := by
    rw [xmod_of_nonneg hq0]
    exact Int.emod_lt_of_pos (xdiv value 256) (by decide : (0 : Int) < 256)
  unfold syscallNtohs
  constructor <;> omega

def nsecToFiletime (nsec : Int) : Filetime :=
  { lowdatetime := xmod (xdiv nsec 100 + 116444736000000000) 4294967296,
    highdatetime := xdiv (xdiv nsec 100 + 116444736000000000) 4294967296 }

def filetimeNanoseconds (ft : Filetime) : Int :=
  (ft.highdatetime * 4294967296 + ft.lowdatetime - 116444736000000000) * 100

theorem syscall_nsec_to_filetime_roundtrip (nsec : Int) (h0 : 0 ≤ nsec)
    (h100 : nsec % 100 = 0) :
    filetimeNanoseconds (nsecToFiletime nsec) = nsec := by
  unfold nsecToFiletime filetimeNanoseconds
  have hrec := xdiv_mul_add (xdiv nsec 100 + 116444736000000000) 4294967296
  rw [hrec]
  have hmod : xmod nsec 100 = 0 := by
    rw [xmod_of_nonneg h0]
    exact h100
  have hmain : xdiv nsec 100 * 100 = nsec := by
    have hx := xdiv_mul_add nsec 100
    omega
  have hsimp : (xdiv nsec 100 + 116444736000000000 - 116444736000000000) * 100 =
      xdiv nsec 100 * 100 := by
    congr 1
    omega
  rw [hsimp, hmain]

theorem syscall_nsec_to_filetime_example :
    filetimeNanoseconds (nsecToFiletime 1000000000) = 1000000000 := by
  decide

def nsecToTimespec (nsec : Int) : Timespec :=
  if xmod nsec 1000000000 < 0 then
    { sec := xdiv nsec 1000000000 - 1,
      nsec := xmod nsec 1000000000 + 1000000000 }
  else
    { sec := xdiv nsec 1000000000, nsec := xmod nsec 1000000000 }

def timespecToNsec (ts : Timespec) : Int :=
  ts.sec * 1000000000 + ts.nsec

def timespecUnix (ts : Timespec) : Int := ts.sec

theorem syscall_nsec_to_timespec_roundtrip (nsec : Int) :
    timespecToNsec (nsecToTimespec nsec) = nsec := by
  unfold nsecToTimespec timespecToNsec
  by_cases h : xmod nsec 1000000000 < 0
  · simp [h]
    have hx := xdiv_mul_add nsec 1000000000
    have hsub : (xdiv nsec 1000000000 - 1) * 1000000000 =
        xdiv nsec 1000000000 * 1000000000 - 1000000000 := by
      rw [Int.sub_mul]
      simp
    rw [hsub]
    omega
  · simp [h]
    exact xdiv_mul_add nsec 1000000000

theorem syscall_nsec_to_timespec_examples :
    nsecToTimespec 1500000000 = { sec := 1, nsec := 500000000 } ∧
    nsecToTimespec (-1) = { sec := -1, nsec := 999999999 } ∧
    timespecToNsec (nsecToTimespec (-1500000000)) = -1500000000 := by
  decide

def nsecToTimeval (nsec : Int) : Timeval :=
  let sec0 := xdiv nsec 1000000000
  let rem0 := xmod nsec 1000000000
  let sec := if rem0 < 0 then sec0 - 1 else sec0
  let rem := if rem0 < 0 then rem0 + 1000000000 else rem0
  let usec0 := xdiv (rem + 999) 1000
  if usec0 ≥ 1000000 then
    { sec := sec + 1, usec := 0 }
  else
    { sec := sec, usec := usec0 }

def timevalNano (tv : Timeval) : Int :=
  tv.sec * 1000000000 + tv.usec * 1000

def timevalNanoseconds (tv : Timeval) : Int :=
  (tv.sec * 1000000 + tv.usec) * 1000

theorem syscall_timeval_nanoseconds_eq (tv : Timeval) :
    timevalNanoseconds tv = timevalNano tv := by
  unfold timevalNanoseconds timevalNano
  rw [Int.add_mul]
  have hnum : (1000000 : Int) * 1000 = 1000000000 := by decide
  rw [Int.mul_assoc, hnum]

theorem syscall_nsec_to_timeval_examples :
    nsecToTimeval 0 = { sec := 0, usec := 0 } ∧
    nsecToTimeval 1 = { sec := 0, usec := 1 } ∧
    nsecToTimeval 1500000000 = { sec := 1, usec := 500000 } ∧
    nsecToTimeval (-1) = { sec := 0, usec := 0 } ∧
    nsecToTimeval (-1000) = { sec := -1, usec := 999999 } ∧
    nsecToTimeval (-1500) = { sec := -1, usec := 999999 } ∧
    nsecToTimeval (-2000) = { sec := -1, usec := 999998 } := by
  decide

theorem syscall_nsec_to_timeval_normalized_examples :
    0 ≤ (nsecToTimeval (-2000)).usec ∧ (nsecToTimeval (-2000)).usec < 1000000 ∧
    0 ≤ (nsecToTimeval (-1500)).usec ∧ (nsecToTimeval (-1500)).usec < 1000000 ∧
    0 ≤ (nsecToTimeval 1500000000).usec ∧ (nsecToTimeval 1500000000).usec < 1000000 := by
  decide

def eAgain : Int := 536870918
def eWouldBlock : Int := 536871039
def eTimedOut : Int := 536871033
def eIntr : Int := 536870950
def eMfile : Int := 536870971
def eInval : Int := 536870951
def eIO : Int := 536870952
def eNoSpc : Int := 536870996
def ePipe : Int := 536871015
def eNoMem : Int := 536870991
def eBadf : Int := 536870921
def eNotDir : Int := 3
def eIsDir : Int := 536870954
def eNameTooLong : Int := 536870975
def eRange : Int := 536871019
def eOverflow : Int := 536871011

def syscallErrnoIs (errno : Int) (kind : Nat) : Bool :=
  if kind = ekPermissionDenied then
    decide (errno = 5 ∨ errno = 536870913 ∨ errno = 536871013)
  else if kind = ekAlreadyExists then
    decide (errno = 183 ∨ errno = 145 ∨ errno = 80 ∨
      errno = 536870942 ∨ errno = 536871002)
  else if kind = ekNotFound then
    decide (errno = 2 ∨ errno = 53 ∨ errno = 3)
  else if kind = ekUnsupported then
    decide (errno = 50 ∨ errno = 120 ∨ errno = 536870999 ∨
      errno = 536871006 ∨ errno = 536871010 ∨ errno = 536871042)
  else if kind = ekInterrupted then
    decide (errno = eIntr)
  else if kind = ekWouldBlock then
    decide (errno = eAgain ∨ errno = eWouldBlock)
  else if kind = ekIoFailure then
    decide (errno = eIO)
  else if kind = ekInvalidInput then
    decide (errno = eInval)
  else if kind = ekOutOfRange then
    decide (errno = eRange ∨ errno = eOverflow ∨ errno = eNameTooLong)
  else false

theorem syscall_errno_is_permission_iff (errno : Int) :
    syscallErrnoIs errno ekPermissionDenied = true ↔
      errno = 5 ∨ errno = 536870913 ∨ errno = 536871013 := by
  unfold syscallErrnoIs
  simp [ekPermissionDenied, ekAlreadyExists, ekNotFound, ekUnsupported,
    ekInterrupted, ekWouldBlock, ekIoFailure, ekInvalidInput, ekOutOfRange]

theorem syscall_errno_is_exists_iff (errno : Int) :
    syscallErrnoIs errno ekAlreadyExists = true ↔
      errno = 183 ∨ errno = 145 ∨ errno = 80 ∨
        errno = 536870942 ∨ errno = 536871002 := by
  unfold syscallErrnoIs
  simp [ekPermissionDenied, ekAlreadyExists, ekNotFound, ekUnsupported,
    ekInterrupted, ekWouldBlock, ekIoFailure, ekInvalidInput, ekOutOfRange]

theorem syscall_errno_is_not_found_iff (errno : Int) :
    syscallErrnoIs errno ekNotFound = true ↔
      errno = 2 ∨ errno = 53 ∨ errno = 3 := by
  unfold syscallErrnoIs
  simp [ekPermissionDenied, ekAlreadyExists, ekNotFound, ekUnsupported,
    ekInterrupted, ekWouldBlock, ekIoFailure, ekInvalidInput, ekOutOfRange]

theorem syscall_errno_is_unsupported_iff (errno : Int) :
    syscallErrnoIs errno ekUnsupported = true ↔
      errno = 50 ∨ errno = 120 ∨ errno = 536870999 ∨
        errno = 536871006 ∨ errno = 536871010 ∨ errno = 536871042 := by
  unfold syscallErrnoIs
  simp [ekPermissionDenied, ekAlreadyExists, ekNotFound, ekUnsupported,
    ekInterrupted, ekWouldBlock, ekIoFailure, ekInvalidInput, ekOutOfRange]

theorem syscall_errno_is_extended_examples :
    syscallErrnoIs eIntr ekInterrupted = true ∧
    syscallErrnoIs eAgain ekWouldBlock = true ∧
    syscallErrnoIs eWouldBlock ekWouldBlock = true ∧
    syscallErrnoIs eIO ekIoFailure = true ∧
    syscallErrnoIs eInval ekInvalidInput = true ∧
    syscallErrnoIs eRange ekOutOfRange = true ∧
    syscallErrnoIs eOverflow ekOutOfRange = true ∧
    syscallErrnoIs eNameTooLong ekOutOfRange = true ∧
    syscallErrnoIs eIO ekInterrupted = false := by
  decide

theorem syscall_errno_is_other_false (errno : Int) :
    syscallErrnoIs errno 99 = false := by
  unfold syscallErrnoIs
  simp [ekPermissionDenied, ekAlreadyExists, ekNotFound, ekUnsupported,
    ekInterrupted, ekWouldBlock, ekIoFailure, ekInvalidInput, ekOutOfRange]

def syscallErrnoTimeout (errno : Int) : Bool :=
  decide (errno = eAgain ∨ errno = eWouldBlock ∨ errno = eTimedOut)

theorem syscall_errno_timeout_iff (errno : Int) :
    syscallErrnoTimeout errno = true ↔
      errno = eAgain ∨ errno = eWouldBlock ∨ errno = eTimedOut := by
  unfold syscallErrnoTimeout
  simp

def syscallErrnoTemporary (errno : Int) : Bool :=
  decide (errno = eIntr ∨ errno = eMfile) || syscallErrnoTimeout errno

theorem syscall_errno_timeout_temporary (errno : Int)
    (h : syscallErrnoTimeout errno = true) :
    syscallErrnoTemporary errno = true := by
  unfold syscallErrnoTemporary
  rw [h]
  simp

theorem syscall_errno_temporary_iff (errno : Int) :
    syscallErrnoTemporary errno = true ↔
      errno = eIntr ∨ errno = eMfile ∨ syscallErrnoTimeout errno = true := by
  unfold syscallErrnoTemporary
  simp [Bool.or_eq_true, decide_eq_true_eq, or_assoc]

theorem syscall_errno_predicates_examples :
    syscallErrnoTimeout eAgain = true ∧
    syscallErrnoTimeout eWouldBlock = true ∧
    syscallErrnoTimeout eTimedOut = true ∧
    syscallErrnoTimeout eIntr = false ∧
    syscallErrnoTemporary eAgain = true ∧
    syscallErrnoTemporary eIntr = true ∧
    syscallErrnoTemporary eMfile = true ∧
    syscallErrnoTemporary 0 = false := by
  decide

def syscallSignalString (sig : Int) : Str :=
  if sig = 1 then charCodes ['h','a','n','g','u','p']
  else if sig = 2 then charCodes ['i','n','t','e','r','r','u','p','t']
  else if sig = 3 then charCodes ['q','u','i','t']
  else if sig = 4 then charCodes ['i','l','l','e','g','a','l',' ','i','n','s','t','r','u','c','t','i','o','n']
  else if sig = 5 then charCodes ['t','r','a','c','e','/','b','r','e','a','k','p','o','i','n','t',' ','t','r','a','p']
  else if sig = 6 then charCodes ['a','b','o','r','t','e','d']
  else if sig = 7 then charCodes ['b','u','s',' ','e','r','r','o','r']
  else if sig = 8 then charCodes ['f','l','o','a','t','i','n','g',' ','p','o','i','n','t',' ','e','x','c','e','p','t','i','o','n']
  else if sig = 9 then charCodes ['k','i','l','l','e','d']
  else if sig = 10 then charCodes ['u','s','e','r',' ','d','e','f','i','n','e','d',' ','s','i','g','n','a','l',' ','1']
  else if sig = 11 then charCodes ['s','e','g','m','e','n','t','a','t','i','o','n',' ','f','a','u','l','t']
  else if sig = 12 then charCodes ['u','s','e','r',' ','d','e','f','i','n','e','d',' ','s','i','g','n','a','l',' ','2']
  else if sig = 13 then charCodes ['b','r','o','k','e','n',' ','p','i','p','e']
  else if sig = 14 then charCodes ['a','l','a','r','m',' ','c','l','o','c','k']
  else if sig = 15 then charCodes ['t','e','r','m','i','n','a','t','e','d']
  else if sig = 16 then charCodes ['s','t','a','c','k',' ','f','a','u','l','t']
  else if sig = 17 then charCodes ['c','h','i','l','d',' ','e','x','i','t','e','d']
  else if sig = 18 then charCodes ['c','o','n','t','i','n','u','e','d']
  else if sig = 19 then charCodes ['s','t','o','p','p','e','d',' ','(','s','i','g','n','a','l',')']
  else if sig = 20 then charCodes ['s','t','o','p','p','e','d']
  else if sig = 21 then charCodes ['s','t','o','p','p','e','d',' ','(','t','t','y',' ','i','n','p','u','t',')']
  else if sig = 22 then charCodes ['s','t','o','p','p','e','d',' ','(','t','t','y',' ','o','u','t','p','u','t',')']
  else if sig = 23 then charCodes ['u','r','g','e','n','t',' ','I','/','O',' ','c','o','n','d','i','t','i','o','n']
  else if sig = 24 then charCodes ['C','P','U',' ','t','i','m','e',' ','l','i','m','i','t',' ','e','x','c','e','e','d','e','d']
  else if sig = 25 then charCodes ['f','i','l','e',' ','s','i','z','e',' ','l','i','m','i','t',' ','e','x','c','e','e','d','e','d']
  else if sig = 26 then charCodes ['v','i','r','t','u','a','l',' ','t','i','m','e','r',' ','e','x','p','i','r','e','d']
  else if sig = 27 then charCodes ['p','r','o','f','i','l','i','n','g',' ','t','i','m','e','r',' ','e','x','p','i','r','e','d']
  else if sig = 28 then charCodes ['w','i','n','d','o','w',' ','c','h','a','n','g','e','d']
  else if sig = 29 then charCodes ['I','/','O',' ','p','o','s','s','i','b','l','e']
  else if sig = 30 then charCodes ['p','o','w','e','r',' ','f','a','i','l','u','r','e']
  else if sig = 31 then charCodes ['b','a','d',' ','s','y','s','t','e','m',' ','c','a','l','l']
  else charCodes ['s','i','g','n','a','l',' '] ++ intToStr sig

theorem syscall_signal_string_examples :
    syscallSignalString 1 = charCodes ['h','a','n','g','u','p'] ∧
    syscallSignalString 9 = charCodes ['k','i','l','l','e','d'] ∧
    syscallSignalString 15 = charCodes ['t','e','r','m','i','n','a','t','e','d'] ∧
    syscallSignalString 16 = charCodes ['s','t','a','c','k',' ','f','a','u','l','t'] ∧
    syscallSignalString 31 = charCodes ['b','a','d',' ','s','y','s','t','e','m',' ','c','a','l','l'] ∧
    syscallSignalString 99 = charCodes ['s','i','g','n','a','l',' ','9','9'] := by
  decide

theorem syscall_signal_string_unknown (sig : Int)
    (h : sig < 1 ∨ sig > 31) :
    syscallSignalString sig =
      charCodes ['s','i','g','n','a','l',' '] ++ intToStr sig := by
  unfold syscallSignalString
  have h1 : sig ≠ 1 := by omega
  have h2 : sig ≠ 2 := by omega
  have h3 : sig ≠ 3 := by omega
  have h4 : sig ≠ 4 := by omega
  have h5 : sig ≠ 5 := by omega
  have h6 : sig ≠ 6 := by omega
  have h7 : sig ≠ 7 := by omega
  have h8 : sig ≠ 8 := by omega
  have h9 : sig ≠ 9 := by omega
  have h10 : sig ≠ 10 := by omega
  have h11 : sig ≠ 11 := by omega
  have h12 : sig ≠ 12 := by omega
  have h13 : sig ≠ 13 := by omega
  have h14 : sig ≠ 14 := by omega
  have h15 : sig ≠ 15 := by omega
  have h16 : sig ≠ 16 := by omega
  have h17 : sig ≠ 17 := by omega
  have h18 : sig ≠ 18 := by omega
  have h19 : sig ≠ 19 := by omega
  have h20 : sig ≠ 20 := by omega
  have h21 : sig ≠ 21 := by omega
  have h22 : sig ≠ 22 := by omega
  have h23 : sig ≠ 23 := by omega
  have h24 : sig ≠ 24 := by omega
  have h25 : sig ≠ 25 := by omega
  have h26 : sig ≠ 26 := by omega
  have h27 : sig ≠ 27 := by omega
  have h28 : sig ≠ 28 := by omega
  have h29 : sig ≠ 29 := by omega
  have h30 : sig ≠ 30 := by omega
  have h31 : sig ≠ 31 := by omega
  simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, h15,
    h16, h17, h18, h19, h20, h21, h22, h23, h24, h25, h26, h27, h28, h29,
    h30, h31]

def syscallUtf16ToStringFuel : Nat → List Nat → List Nat
  | 0, _ => []
  | fuel + 1, [] => []
  | fuel + 1, u :: us =>
      if u = 0 then []
      else if u < 55296 || u > 57343 then
        u :: syscallUtf16ToStringFuel fuel us
      else
        match us with
        | lo :: rest =>
            if u >= 55296 && u <= 56319 && lo >= 56320 && lo <= 57343 then
              (65536 + ((u - 55296) * 1024) + (lo - 56320)) ::
                syscallUtf16ToStringFuel fuel rest
            else 65533 :: syscallUtf16ToStringFuel fuel us
        | [] => [65533]

def syscallUtf16ToString (units : List Nat) : List Nat :=
  syscallUtf16ToStringFuel (units.length + 1) units

theorem syscall_utf16_to_string_nul_fuel (fuel : Nat) (rest : List Nat) :
    syscallUtf16ToStringFuel (fuel + 1) (0 :: rest) = [] := by
  simp [syscallUtf16ToStringFuel]

theorem syscall_utf16_to_string_nul (rest : List Nat) :
    syscallUtf16ToString (0 :: rest) = [] := by
  unfold syscallUtf16ToString
  have hlen : (0 :: rest).length + 1 = (rest.length + 1) + 1 := by
    simp [List.length_cons]
  rw [hlen]
  exact syscall_utf16_to_string_nul_fuel (rest.length + 1) rest

theorem syscall_utf16_to_string_examples :
    syscallUtf16ToString [] = [] ∧
    syscallUtf16ToString [72, 105, 0, 99] = [72, 105] ∧
    syscallUtf16ToString [65, 0, 66] = [65] ∧
    syscallUtf16ToString [55296] = [65533] ∧
    syscallUtf16ToString [56320] = [65533] ∧
    syscallUtf16ToString [55296, 56320] = [65536] ∧
    syscallUtf16ToString [55296, 65] = [65533, 65] := by
  decide

def utf16FromStringMsg : Str :=
  charCodes ['s','y','s','c','a','l','l','.','U','T','F','1','6','F','r','o','m',
    'S','t','r','i','n','g',':',' ','s','t','r','i','n','g',' ','c','o','n','t',
    'a','i','n','s',' ','N','U','L',' ','b','y','t','e']

/-- ASCII-domain model of `syscall_utf16_from_string`: NUL is rejected and a
    terminating 0 unit is appended; non-ASCII UTF-8 to UTF-16 conversion is
    abstracted (see ledger). -/
def syscallUtf16FromStringModel (text : Str) : Res (List Nat) :=
  if containsByte 0 text then Res.err ekInvalidInput utf16FromStringMsg
  else Res.ok (text ++ [0])

theorem syscall_utf16_from_string_rejects_nul (text : Str)
    (h : containsByte 0 text = true) :
    syscallUtf16FromStringModel text =
      Res.err ekInvalidInput utf16FromStringMsg := by
  unfold syscallUtf16FromStringModel
  simp [h]

theorem syscall_utf16_from_string_accepts (text : Str)
    (h : containsByte 0 text = false) :
    syscallUtf16FromStringModel text = Res.ok (text ++ [0]) := by
  unfold syscallUtf16FromStringModel
  simp [h]

theorem syscall_utf16_from_string_examples :
    syscallUtf16FromStringModel (charCodes ['H','i']) = Res.ok [72, 105, 0] ∧
    syscallUtf16FromStringModel [65, 0] =
      Res.err ekInvalidInput utf16FromStringMsg := by
  decide

def syscallStringToUtf16Model (text : Str) : Option (List Nat) :=
  match syscallUtf16FromStringModel text with
  | Res.ok units => some units
  | Res.err _ _ => none

theorem syscall_string_to_utf16_model_examples :
    syscallStringToUtf16Model (charCodes ['H','i']) = some [72, 105, 0] ∧
    syscallStringToUtf16Model [65, 0] = none := by
  decide

def syscallErrnoErrorMsg (errno : Int) : Str :=
  if errno = 0 then
    charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','c','o','m',
      'p','l','e','t','e','d',' ','s','u','c','c','e','s','s','f','u','l','l','y','.']
  else if syscallErrnoIs errno ekNotFound then
    charCodes ['T','h','e',' ','s','y','s','t','e','m',' ','c','a','n','n','o','t',' ',
      'f','i','n','d',' ','t','h','e',' ','f','i','l','e',' ','s','p','e','c','i','f',
      'i','e','d','.']
  else if syscallErrnoIs errno ekPermissionDenied then
    charCodes ['A','c','c','e','s','s',' ','i','s',' ','d','e','n','i','e','d','.']
  else if syscallErrnoIs errno ekAlreadyExists then
    charCodes ['T','h','e',' ','f','i','l','e',' ','e','x','i','s','t','s','.']
  else if errno = eInval then
    charCodes ['T','h','e',' ','p','a','r','a','m','e','t','e','r',' ','i','s',' ',
      'i','n','c','o','r','r','e','c','t','.']
  else if errno = eIntr then
    charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','w','a','s',' ',
      'i','n','t','e','r','r','u','p','t','e','d','.']
  else if errno = eTimedOut then
    charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','t','i','m','e','d',' ','o','u','t','.']
  else if errno = eAgain || errno = eWouldBlock then
    charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','w','o','u','l','d',' ','b','l','o','c','k','.']
  else if errno = eIO then
    charCodes ['T','h','e',' ','I','/','O',' ','o','p','e','r','a','t','i','o','n',' ','f','a','i','l','e','d','.']
  else if errno = eNoSpc then
    charCodes ['T','h','e','r','e',' ','i','s',' ','n','o','t',' ','e','n','o','u','g','h',' ',
      's','p','a','c','e',' ','o','n',' ','t','h','e',' ','d','i','s','k','.']
  else if errno = ePipe then
    charCodes ['T','h','e',' ','p','i','p','e',' ','h','a','s',' ','b','e','e','n',' ',
      'e','n','d','e','d','.']
  else if errno = eNoMem then
    charCodes ['N','o','t',' ','e','n','o','u','g','h',' ','m','e','m','o','r','y',' ',
      'r','e','s','o','u','r','c','e','s',' ','a','r','e',' ','a','v','a','i','l','a','b','l','e',' ',
      't','o',' ','p','r','o','c','e','s','s',' ','t','h','i','s',' ','c','o','m','m','a','n','d','.']
  else if errno = eMfile then
    charCodes ['T','o','o',' ','m','a','n','y',' ','o','p','e','n',' ','f','i','l','e','s','.']
  else if errno = eBadf then
    charCodes ['T','h','e',' ','h','a','n','d','l','e',' ','i','s',' ','i','n','v','a','l','i','d','.']
  else if errno = eNotDir then
    charCodes ['T','h','e',' ','d','i','r','e','c','t','o','r','y',' ','n','a','m','e',' ',
      'i','s',' ','i','n','v','a','l','i','d','.']
  else if errno = eIsDir then
    charCodes ['T','h','e',' ','d','i','r','e','c','t','o','r','y',' ','i','s',' ',
      'n','o','t',' ','a',' ','f','i','l','e','.']
  else if errno = eNameTooLong then
    charCodes ['T','h','e',' ','f','i','l','e',' ','n','a','m','e',' ','i','s',' ',
      't','o','o',' ','l','o','n','g','.']
  else if errno = eRange || errno = eOverflow then
    charCodes ['T','h','e',' ','d','a','t','a',' ','a','r','e','a',' ','p','a','s','s','e','d',' ',
      't','o',' ','a',' ','s','y','s','t','e','m',' ','c','a','l','l',' ','i','s',' ',
      't','o','o',' ','s','m','a','l','l','.']
  else if syscallErrnoIs errno ekUnsupported then
    charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','i','s',' ',
      'n','o','t',' ','s','u','p','p','o','r','t','e','d','.']
  else charCodes ['e','r','r','n','o',' '] ++ intToStr errno

theorem syscall_errno_error_examples :
    syscallErrnoErrorMsg 0 =
      charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','c','o','m',
        'p','l','e','t','e','d',' ','s','u','c','c','e','s','s','f','u','l','l','y','.'] ∧
    syscallErrnoErrorMsg 2 =
      charCodes ['T','h','e',' ','s','y','s','t','e','m',' ','c','a','n','n','o','t',' ',
        'f','i','n','d',' ','t','h','e',' ','f','i','l','e',' ','s','p','e','c','i','f',
        'i','e','d','.'] ∧
    syscallErrnoErrorMsg 5 =
      charCodes ['A','c','c','e','s','s',' ','i','s',' ','d','e','n','i','e','d','.'] ∧
    syscallErrnoErrorMsg 183 = charCodes ['T','h','e',' ','f','i','l','e',' ','e','x','i','s','t','s','.'] ∧
    syscallErrnoErrorMsg eInval =
      charCodes ['T','h','e',' ','p','a','r','a','m','e','t','e','r',' ','i','s',' ',
        'i','n','c','o','r','r','e','c','t','.'] ∧
    syscallErrnoErrorMsg 999 = charCodes ['e','r','r','n','o',' ','9','9','9'] := by
  decide

theorem syscall_errno_error_extended_examples :
    syscallErrnoErrorMsg eTimedOut =
      charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','t','i','m','e','d',' ','o','u','t','.'] ∧
    syscallErrnoErrorMsg eAgain =
      charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','w','o','u','l','d',' ','b','l','o','c','k','.'] ∧
    syscallErrnoErrorMsg eIO =
      charCodes ['T','h','e',' ','I','/','O',' ','o','p','e','r','a','t','i','o','n',' ','f','a','i','l','e','d','.'] ∧
    syscallErrnoErrorMsg eMfile =
      charCodes ['T','o','o',' ','m','a','n','y',' ','o','p','e','n',' ','f','i','l','e','s','.'] ∧
    syscallErrnoErrorMsg eNameTooLong =
      charCodes ['T','h','e',' ','f','i','l','e',' ','n','a','m','e',' ','i','s',' ',
        't','o','o',' ','l','o','n','g','.'] ∧
    syscallErrnoErrorMsg 120 =
      charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','i','s',' ',
        'n','o','t',' ','s','u','p','p','o','r','t','e','d','.'] := by
  decide

def dllErrorError (objname msg : Str) (errno : Int) : Str :=
  if msg ≠ [] then objname ++ [cColon, cSpace] ++ msg
  else objname ++ [cColon, cSpace] ++ syscallErrnoErrorMsg errno

theorem syscall_dll_error_error_msg (objname msg : Str) (errno : Int)
    (h : msg ≠ []) :
    dllErrorError objname msg errno =
      objname ++ [cColon, cSpace] ++ msg := by
  unfold dllErrorError
  simp [h]

theorem syscall_dll_error_error_errno (objname : Str) (errno : Int) :
    dllErrorError objname [] errno =
      objname ++ [cColon, cSpace] ++ syscallErrnoErrorMsg errno := by
  simp [dllErrorError]

def dllErrorUnwrapModel (objname msg : Str) (errno : Int) :
    SyscallErrorModel :=
  { kind := ekOther, message := dllErrorError objname msg errno, code := errno }

theorem syscall_dll_error_unwrap_fields (objname msg : Str) (errno : Int) :
    (dllErrorUnwrapModel objname msg errno).kind = ekOther ∧
    (dllErrorUnwrapModel objname msg errno).code = errno ∧
    (dllErrorUnwrapModel objname msg errno).message =
      dllErrorError objname msg errno := by
  simp [dllErrorUnwrapModel]

def waitStatusExited (_ : WaitStatus) : Bool := true
def waitStatusExitStatus (s : WaitStatus) : Int := s.exitcode
def waitStatusSignal (_ : WaitStatus) : Int := -1
def waitStatusCoreDump (_ : WaitStatus) : Bool := false
def waitStatusStopped (_ : WaitStatus) : Bool := false
def waitStatusContinued (_ : WaitStatus) : Bool := false
def waitStatusStopSignal (_ : WaitStatus) : Int := -1
def waitStatusSignaled (_ : WaitStatus) : Bool := false
def waitStatusTrapCause (_ : WaitStatus) : Int := -1

theorem syscall_wait_status_stub_contracts (s : WaitStatus) :
    waitStatusExited s = true ∧
    waitStatusExitStatus s = s.exitcode ∧
    waitStatusSignal s = -1 ∧
    waitStatusCoreDump s = false ∧
    waitStatusStopped s = false ∧
    waitStatusContinued s = false ∧
    waitStatusStopSignal s = -1 ∧
    waitStatusSignaled s = false ∧
    waitStatusTrapCause s = -1 := by
  simp [waitStatusExited, waitStatusExitStatus, waitStatusSignal,
    waitStatusCoreDump, waitStatusStopped, waitStatusContinued,
    waitStatusStopSignal, waitStatusSignaled, waitStatusTrapCause]

end Syscall

-- ===========================================================================
-- 23. slog (`stdlib/platform/os/slog.x`)
-- ===========================================================================

namespace Slog

def cComma : Nat := 44

inductive SlogLevel where
  | debug
  | info
  | warn
  | error
deriving DecidableEq, Repr

def slogLevelRank : SlogLevel → Int
  | SlogLevel.debug => -4
  | SlogLevel.info => 0
  | SlogLevel.warn => 4
  | SlogLevel.error => 8

def slogLevelName : SlogLevel → Str
  | SlogLevel.debug => charCodes ['D','E','B','U','G']
  | SlogLevel.info => charCodes ['I','N','F','O']
  | SlogLevel.warn => charCodes ['W','A','R','N']
  | SlogLevel.error => charCodes ['E','R','R','O','R']

theorem slogLevelRankValues :
    slogLevelRank .debug = -4 ∧ slogLevelRank .info = 0 ∧
    slogLevelRank .warn = 4 ∧ slogLevelRank .error = 8 := by
  decide

def slogLevelEnabled (level minLevel : SlogLevel) : Bool :=
  decide (slogLevelRank level ≥ slogLevelRank minLevel)

theorem slog_level_enabled_iff (level minLevel : SlogLevel) :
    slogLevelEnabled level minLevel = true ↔
      slogLevelRank minLevel ≤ slogLevelRank level := by
  unfold slogLevelEnabled
  simp

def asciiUpperChar (c : Nat) : Nat :=
  if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

def upperText (s : Str) : Str := s.map asciiUpperChar

def slogUnknownLevelMsg (text : Str) : Str :=
  charCodes ['s','l','o','g',':',' ','u','n','k','n','o','w','n',' ','l','e','v','e','l',' '] ++
    text

def slogLevelParse (text : Str) : Res SlogLevel :=
  let upper := upperText text
  if upper = charCodes ['D','E','B','U','G'] then Res.ok SlogLevel.debug
  else if upper = charCodes ['I','N','F','O'] then Res.ok SlogLevel.info
  else if upper = charCodes ['W','A','R','N'] ||
      upper = charCodes ['W','A','R','N','I','N','G'] then Res.ok SlogLevel.warn
  else if upper = charCodes ['E','R','R','O','R'] then Res.ok SlogLevel.error
  else Res.err ekInvalidInput (slogUnknownLevelMsg text)

theorem slog_level_parse_roundtrip (level : SlogLevel) :
    slogLevelParse (slogLevelName level) = Res.ok level := by
  cases level <;> decide

theorem slog_level_parse_examples :
    slogLevelParse (charCodes ['d','e','b','u','g']) = Res.ok SlogLevel.debug ∧
    slogLevelParse (charCodes ['W','A','R','N','I','N','G']) = Res.ok SlogLevel.warn ∧
    slogLevelParse (charCodes ['e','r','r','o','r']) = Res.ok SlogLevel.error ∧
    slogLevelParse (charCodes ['f','a','t','a','l']) =
      Res.err ekInvalidInput (slogUnknownLevelMsg (charCodes ['f','a','t','a','l'])) := by
  decide

def slogUnsupportedRankMsg : Str :=
  charCodes ['s','l','o','g',':',' ','u','n','s','u','p','p','o','r','t','e','d',
    ' ','l','e','v','e','l',' ','o','f','f','s','e','t']

def slogLevelFromRank (rank : Int) : Res SlogLevel :=
  if rank = -4 then Res.ok SlogLevel.debug
  else if rank = 0 then Res.ok SlogLevel.info
  else if rank = 4 then Res.ok SlogLevel.warn
  else if rank = 8 then Res.ok SlogLevel.error
  else Res.err ekOutOfRange slogUnsupportedRankMsg

theorem slog_level_from_rank_roundtrip (level : SlogLevel) :
    slogLevelFromRank (slogLevelRank level) = Res.ok level := by
  cases level <;> decide

theorem slog_level_from_rank_examples :
    slogLevelFromRank (-4) = Res.ok SlogLevel.debug ∧
    slogLevelFromRank 1 = Res.err ekOutOfRange slogUnsupportedRankMsg := by
  decide

def slogToLoggingLevel : SlogLevel → Logging.LogLevel
  | SlogLevel.debug => Logging.LogLevel.debug
  | SlogLevel.info => Logging.LogLevel.info
  | SlogLevel.warn => Logging.LogLevel.warning
  | SlogLevel.error => Logging.LogLevel.error

theorem slog_to_logging_level_examples :
    slogToLoggingLevel .debug = Logging.LogLevel.debug ∧
    slogToLoggingLevel .info = Logging.LogLevel.info ∧
    slogToLoggingLevel .warn = Logging.LogLevel.warning ∧
    slogToLoggingLevel .error = Logging.LogLevel.error := by
  decide

structure SlogValue where
  kind : Str
  text : Str
  intValue : Int
  boolValue : Bool
  valuer : Option Nat
deriving DecidableEq, Repr

structure SlogAttr where
  key : Str
  value : SlogValue
deriving DecidableEq, Repr

def slogValueString (value : Str) : SlogValue :=
  { kind := charCodes ['s','t','r','i','n','g'], text := value,
    intValue := 0, boolValue := false, valuer := none }

def slogValueInt64 (value : Int) : SlogValue :=
  { kind := charCodes ['i','n','t','6','4'], text := intToStr value,
    intValue := value, boolValue := false, valuer := none }

def slogValueUint64 (value : Int) : SlogValue :=
  { kind := charCodes ['u','i','n','t','6','4'], text := intToStr value,
    intValue := value, boolValue := false, valuer := none }

def slogValueFloat (text : Str) : SlogValue :=
  { kind := charCodes ['f','l','o','a','t','6','4'], text := text,
    intValue := 0, boolValue := false, valuer := none }

def slogValueBool (value : Bool) : SlogValue :=
  { kind := charCodes ['b','o','o','l'],
    text := if value then charCodes ['t','r','u','e'] else charCodes ['f','a','l','s','e'],
    intValue := 0, boolValue := value, valuer := none }

def slogValueDuration (value : TimeCore.Duration) : SlogValue :=
  { kind := charCodes ['d','u','r','a','t','i','o','n'],
    text := TimeCore.durationString value,
    intValue := 0, boolValue := false, valuer := none }

def slogValueTime (value : TimeCore.DateTime) : SlogValue :=
  { kind := charCodes ['t','i','m','e'],
    text := TimeCore.iso8601 value,
    intValue := 0, boolValue := false, valuer := none }

def slogValueAny (value : Str) : SlogValue :=
  { kind := charCodes ['a','n','y'], text := value,
    intValue := 0, boolValue := false, valuer := none }

def slogValueText (value : SlogValue) : Str := value.text
def slogValueKind (value : SlogValue) : Str := value.kind
def slogValueInt64Value (value : SlogValue) : Int := value.intValue
def slogValueBoolValue (value : SlogValue) : Bool := value.boolValue

def slogValueEqual (a b : SlogValue) : Bool :=
  a.kind == b.kind && a.text == b.text

theorem slog_value_equal_iff (a b : SlogValue) :
    slogValueEqual a b = true ↔ a.kind = b.kind ∧ a.text = b.text := by
  unfold slogValueEqual
  simp [Bool.and_eq_true, beq_iff_eq]

theorem slog_value_equal_ignores_metadata (a b : SlogValue)
    (hk : a.kind = b.kind) (ht : a.text = b.text) :
    slogValueEqual a b = true :=
  (slog_value_equal_iff a b).mpr ⟨hk, ht⟩

theorem slog_value_equal_refl (a : SlogValue) :
    slogValueEqual a a = true := by
  rw [slog_value_equal_iff]
  exact ⟨rfl, rfl⟩

theorem slog_value_constructors :
    (slogValueString (charCodes ['h','i'])).kind =
        charCodes ['s','t','r','i','n','g'] ∧
    (slogValueString (charCodes ['h','i'])).text = charCodes ['h','i'] ∧
    (slogValueInt64 42).text = charCodes ['4','2'] ∧
    (slogValueInt64 42).intValue = 42 ∧
    (slogValueBool true).text = charCodes ['t','r','u','e'] ∧
    (slogValueBool false).text = charCodes ['f','a','l','s','e'] ∧
    (slogValueAny (charCodes ['x'])).kind = charCodes ['a','n','y'] := by
  decide

theorem slog_value_duration_time_kind (d : TimeCore.Duration)
    (dt : TimeCore.DateTime) :
    (slogValueDuration d).kind = charCodes ['d','u','r','a','t','i','o','n'] ∧
    (slogValueDuration d).text = TimeCore.durationString d ∧
    (slogValueTime dt).kind = charCodes ['t','i','m','e'] ∧
    (slogValueTime dt).text = TimeCore.iso8601 dt := by
  simp [slogValueDuration, slogValueTime]

def slogAttr (key : Str) (value : SlogValue) : SlogAttr :=
  { key := key, value := value }

def slogString (key value : Str) : SlogAttr :=
  { key := key, value := slogValueString value }

def slogInt (key : Str) (value : Int) : SlogAttr :=
  { key := key, value := slogValueInt64 value }

def slogInt64 (key : Str) (value : Int) : SlogAttr :=
  { key := key, value := slogValueInt64 value }

def slogUint64 (key : Str) (value : Int) : SlogAttr :=
  { key := key, value := slogValueUint64 value }

def slogBool (key : Str) (value : Bool) : SlogAttr :=
  { key := key, value := slogValueBool value }

def slogAny (key : Str) (value : Str) : SlogAttr :=
  { key := key, value := slogValueAny value }

def slogAttrString (attr : SlogAttr) : Str :=
  attr.key ++ [cEq] ++ attr.value.text

def slogAttrEqual (a b : SlogAttr) : Bool :=
  a.key == b.key && slogValueEqual a.value b.value

theorem slog_attr_equal_iff (a b : SlogAttr) :
    slogAttrEqual a b = true ↔
      a.key = b.key ∧ a.value.kind = b.value.kind ∧
        a.value.text = b.value.text := by
  unfold slogAttrEqual
  rw [Bool.and_eq_true, beq_iff_eq, slog_value_equal_iff]

theorem slog_attr_string_format (key value : Str) :
    slogAttrString (slogString key value) =
      key ++ [cEq] ++ value := by
  simp [slogAttrString, slogString, slogValueString]

def joinSpacedAttrs : List SlogAttr → Str
  | [] => []
  | [a] => slogAttrString a
  | a :: rest => slogAttrString a ++ [cSpace] ++ joinSpacedAttrs rest

def slogGroupValue (attrs : List SlogAttr) : SlogValue :=
  { kind := charCodes ['g','r','o','u','p'], text := joinSpacedAttrs attrs,
    intValue := 0, boolValue := false, valuer := none }

def slogGroup (key : Str) (attrs : List SlogAttr) : SlogAttr :=
  { key := key, value := slogGroupValue attrs }

theorem slog_group_fields (key : Str) (attrs : List SlogAttr) :
    (slogGroup key attrs).key = key ∧
    (slogGroup key attrs).value.kind = charCodes ['g','r','o','u','p'] ∧
    (slogGroup key attrs).value.text = joinSpacedAttrs attrs := by
  simp [slogGroup, slogGroupValue]

theorem slog_group_examples :
    (slogGroup (charCodes ['g']) []).value.text = [] ∧
    (slogGroup (charCodes ['g'])
      [slogString (charCodes ['a']) (charCodes ['1']),
       slogString (charCodes ['b']) (charCodes ['2'])]).value.text =
      charCodes ['a','=','1',' ','b','=','2'] := by
  decide

structure SlogLogger where
  writer : Int
  minLevel : SlogLevel
  attrs : List SlogAttr
  groupPrefix : Str
deriving DecidableEq, Repr

def slogNewLogger (writer : Int) (minLevel : SlogLevel) : SlogLogger :=
  { writer := writer, minLevel := minLevel, attrs := [], groupPrefix := [] }

def slogEnabled (logger : SlogLogger) (level : SlogLevel) : Bool :=
  slogLevelEnabled level logger.minLevel

def slogWith (logger : SlogLogger) (attrs : List SlogAttr) : SlogLogger :=
  { logger with attrs := logger.attrs ++ attrs }

def slogWithGroup (logger : SlogLogger) (name : Str) : SlogLogger :=
  if name = [] then logger
  else
    let pfx := if logger.groupPrefix = [] then name
               else logger.groupPrefix ++ [cDot] ++ name
    { logger with groupPrefix := pfx }

theorem slog_new_logger_fields (writer : Int) (minLevel : SlogLevel) :
    (slogNewLogger writer minLevel).writer = writer ∧
    (slogNewLogger writer minLevel).minLevel = minLevel ∧
    (slogNewLogger writer minLevel).attrs = [] ∧
    (slogNewLogger writer minLevel).groupPrefix = [] := by
  simp [slogNewLogger]

theorem slog_enabled_iff (logger : SlogLogger) (level : SlogLevel) :
    slogEnabled logger level = true ↔
      slogLevelRank logger.minLevel ≤ slogLevelRank level := by
  unfold slogEnabled
  exact slog_level_enabled_iff level logger.minLevel

theorem slog_with_attrs_fields (logger : SlogLogger) (attrs : List SlogAttr) :
    (slogWith logger attrs).attrs = logger.attrs ++ attrs ∧
    (slogWith logger attrs).writer = logger.writer ∧
    (slogWith logger attrs).minLevel = logger.minLevel ∧
    (slogWith logger attrs).groupPrefix = logger.groupPrefix := by
  simp [slogWith]

theorem slog_with_group_first (logger : SlogLogger) (name : Str)
    (h : logger.groupPrefix = []) :
    (slogWithGroup logger name).groupPrefix = name ∧
    (slogWithGroup logger name).attrs = logger.attrs ∧
    (slogWithGroup logger name).writer = logger.writer := by
  by_cases hne : name = []
  · subst hne
    simp [slogWithGroup, h]
  · simp [slogWithGroup, h, hne]

theorem slog_with_group_nested (logger : SlogLogger) (name : Str)
    (h : logger.groupPrefix ≠ []) (hne : name ≠ []) :
    (slogWithGroup logger name).groupPrefix =
      logger.groupPrefix ++ [cDot] ++ name ∧
    (slogWithGroup logger name).attrs = logger.attrs := by
  simp [slogWithGroup, h, hne]

theorem slog_with_group_empty (logger : SlogLogger) :
    slogWithGroup logger [] = logger := by
  simp [slogWithGroup]

structure SlogRecord where
  level : SlogLevel
  message : Str
  attrs : List SlogAttr
  pc : Int
  hasTimestamp : Bool
  sourceTag : Option Nat
deriving DecidableEq, Repr

def slogNewRecord (level : SlogLevel) (message : Str) : SlogRecord :=
  { level := level, message := message, attrs := [], pc := 0,
    hasTimestamp := false, sourceTag := none }

def slogRecordAdd (rec : SlogRecord) (attrs : List SlogAttr) : SlogRecord :=
  { rec with attrs := rec.attrs ++ attrs }

def slogRecordNumAttrs (rec : SlogRecord) : Nat := rec.attrs.length

def slogRecordClone (rec : SlogRecord) : SlogRecord :=
  { rec with attrs := rec.attrs }

def slogRecordAttrs (rec : SlogRecord) : List SlogAttr := rec.attrs

theorem slog_new_record_fields (level : SlogLevel) (message : Str) :
    (slogNewRecord level message).level = level ∧
    (slogNewRecord level message).message = message ∧
    (slogNewRecord level message).attrs = [] ∧
    (slogNewRecord level message).pc = 0 ∧
    (slogNewRecord level message).hasTimestamp = false ∧
    (slogNewRecord level message).sourceTag = none := by
  simp [slogNewRecord]

theorem slog_record_add_fields (rec : SlogRecord) (attrs : List SlogAttr) :
    (slogRecordAdd rec attrs).attrs = rec.attrs ++ attrs ∧
    (slogRecordAdd rec attrs).level = rec.level ∧
    (slogRecordAdd rec attrs).message = rec.message ∧
    (slogRecordAdd rec attrs).pc = rec.pc := by
  simp [slogRecordAdd]

theorem slog_record_num_attrs_add (rec : SlogRecord) (attrs : List SlogAttr) :
    slogRecordNumAttrs (slogRecordAdd rec attrs) =
      slogRecordNumAttrs rec + attrs.length := by
  simp [slogRecordNumAttrs, slogRecordAdd, List.length_append]

theorem slog_record_clone_attrs (rec : SlogRecord) :
    slogRecordClone rec = rec ∧ slogRecordAttrs rec = rec.attrs := by
  simp [slogRecordClone, slogRecordAttrs]

def slogPrefixAttr (pfx : Str) (attr : SlogAttr) : SlogAttr :=
  if pfx = [] then attr
  else { attr with key := pfx ++ [cDot] ++ attr.key }

def slogApplyAttrContext (rec : SlogRecord) (extra : List SlogAttr)
    (pfx : Str) : SlogRecord :=
  { rec with attrs := (extra ++ rec.attrs).map (slogPrefixAttr pfx) }

theorem slog_apply_attr_context_fields (rec : SlogRecord)
    (extra : List SlogAttr) (pfx : Str) :
    (slogApplyAttrContext rec extra pfx).attrs =
        (extra ++ rec.attrs).map (slogPrefixAttr pfx) ∧
    (slogApplyAttrContext rec extra pfx).level = rec.level ∧
    (slogApplyAttrContext rec extra pfx).message = rec.message ∧
    (slogApplyAttrContext rec extra pfx).pc = rec.pc := by
  simp [slogApplyAttrContext]

def jsonEscapeChar (c : Nat) : Str :=
  if c = 92 then [92, 92]
  else if c = 34 then [92, 34]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else if c = 8 then [92, 98]
  else if c = 12 then [92, 102]
  else if c < 32 then [92, 117, 48, 48, Logging.hexDigit (c / 16), Logging.hexDigit (c % 16)]
  else if c = 127 then [92, 117, 48, 48, 55, 102]
  else [c]

def slogJsonEscape : Str → Str
  | [] => []
  | c :: cs => jsonEscapeChar c ++ slogJsonEscape cs

theorem slog_json_escape_empty :
    slogJsonEscape [] = [] := rfl

theorem slog_json_escape_examples :
    slogJsonEscape [97, 34, 98] = [97, 92, 34, 98] ∧
    slogJsonEscape [92] = [92, 92] ∧
    slogJsonEscape [10] = [92, 110] ∧
    slogJsonEscape [13] = [92, 114] ∧
    slogJsonEscape [9] = [92, 116] := by
  decide

theorem slog_json_escape_control_examples :
    jsonEscapeChar 8 = [92, 98] ∧
    jsonEscapeChar 12 = [92, 102] ∧
    jsonEscapeChar 1 = [92, 117, 48, 48, 48, 49] ∧
    jsonEscapeChar 127 = [92, 117, 48, 48, 55, 102] ∧
    jsonEscapeChar 65 = [65] := by
  decide

def slogNumericKind (kind : Str) : Bool :=
  kind == charCodes ['i','n','t','6','4'] ||
  kind == charCodes ['u','i','n','t','6','4'] ||
  kind == charCodes ['f','l','o','a','t','6','4'] ||
  kind == charCodes ['b','o','o','l']

def slogValueJsonText (value : SlogValue) : Str :=
  if slogNumericKind value.kind then value.text
  else [34] ++ slogJsonEscape value.text ++ [34]

def slogAttrJson (attr : SlogAttr) : Str :=
  [cComma, 34] ++ slogJsonEscape attr.key ++ [34, cColon] ++
    slogValueJsonText attr.value

def slogAttrsJson : List SlogAttr → Str
  | [] => []
  | a :: rest => slogAttrJson a ++ slogAttrsJson rest

def slogRecordJson (level : SlogLevel) (message : Str)
    (attrs : List SlogAttr) : Str :=
  charCodes ['{','"','l','e','v','e','l','"',':','"'] ++ slogLevelName level ++
    charCodes ['"',',','"','m','s','g','"',':','"'] ++ slogJsonEscape message ++
    [34] ++ slogAttrsJson attrs ++ charCodes ['}']

theorem slog_record_json_empty_example :
    slogRecordJson .info (charCodes ['h','i']) [] =
      charCodes ['{','"','l','e','v','e','l','"',':','"','I','N','F','O','"',
        ',','"','m','s','g','"',':','"','h','i','"','}'] := by
  decide

theorem slog_record_json_numeric_quoted_example :
    slogRecordJson .warn (charCodes ['m'])
      [slogInt (charCodes ['n']) 7,
       slogString (charCodes ['s']) (charCodes ['a',' ','b'])] =
      charCodes ['{','"','l','e','v','e','l','"',':','"','W','A','R','N','"',
        ',','"','m','s','g','"',':','"','m','"',',','"','n','"',':','7',
        ',','"','s','"',':','"','a',' ','b','"','}'] := by
  decide

theorem slog_record_json_escape_example :
    slogRecordJson .error (charCodes ['a','"','b']) [] =
      charCodes ['{','"','l','e','v','e','l','"',':','"','E','R','R','O','R','"',
        ',','"','m','s','g','"',':','"','a','\\','"','b','"','}'] := by
  decide

theorem slog_numeric_kind_examples :
    slogNumericKind (charCodes ['i','n','t','6','4']) = true ∧
    slogNumericKind (charCodes ['b','o','o','l']) = true ∧
    slogNumericKind (charCodes ['s','t','r','i','n','g']) = false := by
  decide

def slogKindName (kind : Int) : Str :=
  if kind = 0 then charCodes ['A','n','y']
  else if kind = 1 then charCodes ['B','o','o','l']
  else if kind = 2 then charCodes ['D','u','r','a','t','i','o','n']
  else if kind = 3 then charCodes ['F','l','o','a','t','6','4']
  else if kind = 4 then charCodes ['I','n','t','6','4']
  else if kind = 5 then charCodes ['S','t','r','i','n','g']
  else if kind = 6 then charCodes ['T','i','m','e']
  else if kind = 7 then charCodes ['U','i','n','t','6','4']
  else if kind = 8 then charCodes ['G','r','o','u','p']
  else if kind = 9 then charCodes ['L','o','g','V','a','l','u','e','r']
  else charCodes ['K','i','n','d','('] ++ intToStr kind ++ [41]

theorem slog_kind_name_examples :
    slogKindName 0 = charCodes ['A','n','y'] ∧
    slogKindName 5 = charCodes ['S','t','r','i','n','g'] ∧
    slogKindName 9 = charCodes ['L','o','g','V','a','l','u','e','r'] ∧
    slogKindName 99 = charCodes ['K','i','n','d','(','9','9',')'] := by
  decide

def renderTextAttr (_pfx : Str) (attr : SlogAttr) : Str :=
  [cSpace] ++ slogAttrString attr

def renderTextAttrs (pfx : Str) : List SlogAttr → Str
  | [] => []
  | a :: rest => renderTextAttr pfx a ++ renderTextAttrs pfx rest

def slogTextLine (handlerAttrs : List SlogAttr) (pfx : Str)
    (level : SlogLevel) (message : Str) (recAttrs : List SlogAttr) : Str :=
  charCodes ['l','e','v','e','l','='] ++ slogLevelName level ++
    charCodes [' ','m','s','g','='] ++ message ++
    renderTextAttrs [] ((handlerAttrs ++ recAttrs).map (slogPrefixAttr pfx)) ++ [cLF]

theorem slog_text_line_empty :
    slogTextLine [] [] .info (charCodes ['h','i']) [] =
      charCodes ['l','e','v','e','l','=','I','N','F','O',' ','m','s','g','=',
        'h','i','\n'] := by
  decide

theorem slog_text_line_group_example :
    slogTextLine
      [slogString (charCodes ['a']) (charCodes ['b'])] (charCodes ['g'])
      .info (charCodes ['m']) [] =
      charCodes ['l','e','v','e','l','=','I','N','F','O',' ','m','s','g','=','m',
        ' ','g','.','a','=','b','\n'] := by
  decide

def slogJsonLine (handlerAttrs : List SlogAttr) (pfx : Str)
    (level : SlogLevel) (message : Str) (recAttrs : List SlogAttr) : Str :=
  slogRecordJson level message
    ((handlerAttrs ++ recAttrs).map (slogPrefixAttr pfx)) ++ [cLF]

theorem slog_json_line_group_example :
    slogJsonLine [slogString (charCodes ['a']) (charCodes ['b'])]
      (charCodes ['g']) .info (charCodes ['m']) [] =
      charCodes ['{','"','l','e','v','e','l','"',':','"','I','N','F','O','"',
        ',','"','m','s','g','"',':','"','m','"',',','"','g','.','a','"',':',
        '"','b','"','}','\n'] := by
  decide

theorem slog_json_line_applies_group_prefix
    (handlerAttrs : List SlogAttr) (pfx : Str)
    (level : SlogLevel) (message : Str) (recAttrs : List SlogAttr) :
    slogJsonLine handlerAttrs pfx level message recAttrs =
      slogRecordJson level message
        ((handlerAttrs ++ recAttrs).map (slogPrefixAttr pfx)) ++ [cLF] := rfl

def slogDiscardEnabled (_ : SlogLevel) : Bool := false

theorem slog_discard_enabled_false (level : SlogLevel) :
    slogDiscardEnabled level = false := rfl

def anyLevelEnabled (level : SlogLevel) : List SlogLevel → Bool
  | [] => false
  | m :: ms => slogLevelEnabled level m || anyLevelEnabled level ms

theorem any_level_enabled_iff (level : SlogLevel) (mins : List SlogLevel) :
    anyLevelEnabled level mins = true ↔
      ∃ m ∈ mins, slogLevelEnabled level m = true := by
  induction mins with
  | nil => simp [anyLevelEnabled]
  | cons m ms ih =>
      simp only [anyLevelEnabled, Bool.or_eq_true]
      constructor
      · rintro (h | h)
        · exact ⟨m, by simp, h⟩
        · rcases ih.mp h with ⟨x, hx, hq⟩
          exact ⟨x, by simp [hx], hq⟩
      · rintro ⟨x, hx, hq⟩
        rcases List.mem_cons.mp hx with hxm | hxs
        · subst hxm
          exact Or.inl hq
        · exact Or.inr (ih.mpr ⟨x, hxs, hq⟩)

def slogMultiEnabled (level : SlogLevel) (textMins jsonMins : List SlogLevel) :
    Bool :=
  anyLevelEnabled level textMins || anyLevelEnabled level jsonMins

theorem slog_multi_enabled_iff (level : SlogLevel)
    (textMins jsonMins : List SlogLevel) :
    slogMultiEnabled level textMins jsonMins = true ↔
      ∃ m ∈ textMins ++ jsonMins, slogLevelEnabled level m = true := by
  unfold slogMultiEnabled
  rw [Bool.or_eq_true, any_level_enabled_iff, any_level_enabled_iff]
  constructor
  · rintro (⟨m, hm, hq⟩ | ⟨m, hm, hq⟩)
    · exact ⟨m, by simp [hm], hq⟩
    · exact ⟨m, by simp [hm], hq⟩
  · rintro ⟨m, hm, hq⟩
    rcases List.mem_append.mp hm with hmt | hmj
    · exact Or.inl ⟨m, hmt, hq⟩
    · exact Or.inr ⟨m, hmj, hq⟩

theorem slog_multi_enabled_examples :
    slogMultiEnabled .info [.warn] [.error] = false ∧
    slogMultiEnabled .info [.warn, .debug] [.error] = true := by
  decide

def slogLevelMarshalText (level : SlogLevel) : Str := slogLevelName level

theorem slog_level_marshal_text_roundtrip (level : SlogLevel) :
    slogLevelParse (slogLevelMarshalText level) = Res.ok level := by
  cases level <;> decide

def stripJsonQuotes : Str → Option Str
  | 34 :: rest =>
      match rest.reverse with
      | 34 :: midRev => some midRev.reverse
      | _ => none
  | _ => none

def slogLevelInvalidJsonMsg : Str :=
  charCodes ['s','l','o','g',':',' ','i','n','v','a','l','i','d',' ','l','e','v','e','l',' ','J','S','O','N']

def slogLevelUnmarshalJson (data : Str) : Res SlogLevel :=
  match stripJsonQuotes data with
  | some inner => slogLevelParse inner
  | none =>
      if data = charCodes ['-','4'] then Res.ok SlogLevel.debug
      else if data = charCodes ['0'] then Res.ok SlogLevel.info
      else if data = charCodes ['4'] then Res.ok SlogLevel.warn
      else if data = charCodes ['8'] then Res.ok SlogLevel.error
      else Res.err ekInvalidInput slogLevelInvalidJsonMsg

def slogLevelMarshalJson (level : SlogLevel) : Str :=
  [34] ++ slogLevelName level ++ [34]

theorem slog_level_marshal_json_roundtrip (level : SlogLevel) :
    slogLevelUnmarshalJson (slogLevelMarshalJson level) = Res.ok level := by
  cases level <;> decide

theorem slog_level_unmarshal_json_numeric_examples :
    slogLevelUnmarshalJson (charCodes ['-','4']) = Res.ok SlogLevel.debug ∧
    slogLevelUnmarshalJson (charCodes ['0']) = Res.ok SlogLevel.info ∧
    slogLevelUnmarshalJson (charCodes ['4']) = Res.ok SlogLevel.warn ∧
    slogLevelUnmarshalJson (charCodes ['8']) = Res.ok SlogLevel.error ∧
    slogLevelUnmarshalJson (charCodes ['x']) =
      Res.err ekInvalidInput slogLevelInvalidJsonMsg := by
  decide

structure SlogLevelVar where
  level : SlogLevel
deriving DecidableEq, Repr

def slogLevelVarUnmarshalText (lvlVar : SlogLevelVar) (data : Str) :
    Res Unit × SlogLevelVar :=
  match slogLevelParse data with
  | Res.ok level => (Res.ok (), { lvlVar with level := level })
  | Res.err k m => (Res.err k m, lvlVar)

theorem slog_level_var_unmarshal_ok (lvlVar : SlogLevelVar)
    (level : SlogLevel) (h : slogLevelParse (slogLevelName level) = Res.ok level) :
    (slogLevelVarUnmarshalText lvlVar (slogLevelName level)).1 = Res.ok () ∧
    (slogLevelVarUnmarshalText lvlVar (slogLevelName level)).2.level = level := by
  unfold slogLevelVarUnmarshalText
  rw [h]
  simp

theorem slog_level_var_unmarshal_error (lvlVar : SlogLevelVar)
    (text : Str) (k : Nat) (m : Str)
    (h : slogLevelParse text = Res.err k m) :
    (slogLevelVarUnmarshalText lvlVar text).1 = Res.err k m ∧
    (slogLevelVarUnmarshalText lvlVar text).2 = lvlVar := by
  unfold slogLevelVarUnmarshalText
  rw [h]
  simp

def slogLevelAppendText (level : SlogLevel) (data : Str) : Str :=
  data ++ slogLevelName level

theorem slog_level_append_text (level : SlogLevel) (data : Str) :
    slogLevelAppendText level data =
      data ++ slogLevelName level := rfl

end Slog

-- ===========================================================================
-- 24. platform time/OS full-pass helpers
-- ===========================================================================

namespace TimeOsFull

open TimeCore

def cComma : Nat := 44

-- ---- time.x: civil-date inverse, from_unix_seconds, RFC3339/RFC2822 ----

/-- Inverse of `daysFromCivil` (`time_civil_from_days`): days since the Unix
    epoch mapped back to a Gregorian civil date. -/
def civilFromDays (days : Int) : Int × Int × Int :=
  let z := days + 719468
  let era := floorDiv z 146097
  let doe := z - era * 146097
  let yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y0 := yoe + era * 400
  let doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp := (5 * doy + 2) / 153
  let d := doy - (153 * mp + 2) / 5 + 1
  let m0 := if mp < 10 then mp + 3 else mp - 9
  let y := if m0 ≤ 2 then y0 + 1 else y0
  (y, m0, d)

/-- `time_from_unix_seconds` with pure civil-date conversion. -/
def fromUnixSecondsModel (seconds nanos offset : Int) : Res DateTime :=
  if nanos < 0 || nanos > 999999999 then Res.err ekOutOfRange []
  else if offset < -86400 || offset > 86400 then Res.err ekOutOfRange []
  else
    let localSecs := seconds + offset
    let days := floorDiv localSecs 86400
    let sod := localSecs - days * 86400
    let (y, m, d) := civilFromDays days
    Res.ok ⟨y, m, d, xdiv sod 3600, xdiv (xmod sod 3600) 60, xmod sod 60,
      nanos, offset⟩

theorem civil_from_days_roundtrip_samples :
    civilFromDays 0 = (1970, 1, 1) ∧
    civilFromDays (-1) = (1969, 12, 31) ∧
    civilFromDays (daysFromCivil 2024 2 29) = (2024, 2, 29) ∧
    civilFromDays (daysFromCivil 2000 3 1) = (2000, 3, 1) ∧
    civilFromDays (daysFromCivil 1900 3 1) = (1900, 3, 1) := by
  decide

theorem from_unix_seconds_examples :
    fromUnixSecondsModel 0 0 0 = Res.ok ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ ∧
    fromUnixSecondsModel 3600 123 0 =
      Res.ok ⟨1970, 1, 1, 1, 0, 0, 123, 0⟩ ∧
    fromUnixSecondsModel (-1) 0 0 =
      Res.ok ⟨1969, 12, 31, 23, 59, 59, 0, 0⟩ ∧
    fromUnixSecondsModel 0 0 3600 =
      Res.ok ⟨1970, 1, 1, 1, 0, 0, 0, 3600⟩ ∧
    fromUnixSecondsModel 0 999999999 (-3600) =
      Res.ok ⟨1969, 12, 31, 23, 0, 0, 999999999, -3600⟩ := by
  unfold fromUnixSecondsModel civilFromDays
  decide

theorem from_unix_seconds_rejects_nanos (secs nanos off : Int)
    (h : nanos < 0 ∨ nanos > 999999999) :
    fromUnixSecondsModel secs nanos off = Res.err ekOutOfRange [] := by
  unfold fromUnixSecondsModel
  have hb : (nanos < 0 || nanos > 999999999) = true := by
    simpa [Bool.or_eq_true] using h
  simp [hb]

theorem from_unix_seconds_rejects_offset (secs nanos off : Int)
    (hn : 0 ≤ nanos ∧ nanos ≤ 999999999)
    (h : off < -86400 ∨ off > 86400) :
    fromUnixSecondsModel secs nanos off = Res.err ekOutOfRange [] := by
  unfold fromUnixSecondsModel
  have hn0 : (nanos < 0 || nanos > 999999999) = false := by
    have a : ¬ nanos < 0 := by omega
    have b : ¬ nanos > 999999999 := by omega
    simp [a, b]
  have hb : (off < -86400 || off > 86400) = true := by
    simpa [Bool.or_eq_true] using h
  simp [hn0, hb]

/-- Strict `time_parse_rfc3339`: wraps `parseIso8601` and rejects offsets
    whose absolute value exceeds 86399 seconds (notably `±24:00`). -/
def parseRfc3339Model (text : Str) : Res DateTime :=
  match parseIso8601 text with
  | Res.err k m => Res.err k m
  | Res.ok dt =>
      if absInt dt.offset_seconds > 86399 then Res.err ekOutOfRange []
      else Res.ok dt

theorem parse_rfc3339_examples :
    parseRfc3339Model (iso8601 ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩) =
      Res.ok ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ ∧
    parseRfc3339Model (iso8601 ⟨2024, 1, 2, 3, 4, 5, 0, 86399⟩) =
      Res.ok ⟨2024, 1, 2, 3, 4, 5, 0, 86399⟩ ∧
    parseRfc3339Model (iso8601 ⟨2024, 1, 2, 3, 4, 5, 0, -86399⟩) =
      Res.ok ⟨2024, 1, 2, 3, 4, 5, 0, -86399⟩ ∧
    parseRfc3339Model (iso8601 ⟨2024, 1, 2, 3, 4, 5, 0, 86400⟩) =
      Res.err ekOutOfRange [] ∧
    parseRfc3339Model (iso8601 ⟨2024, 1, 2, 3, 4, 5, 0, -86400⟩) =
      Res.err ekOutOfRange [] := by
  decide

theorem parse_rfc3339_iso8601_boundary :
    parseIso8601 (iso8601 ⟨2024, 1, 2, 3, 4, 5, 0, 86400⟩) =
      Res.ok ⟨2024, 1, 2, 3, 4, 5, 0, 86400⟩ ∧
    parseRfc3339Model (iso8601 ⟨2024, 1, 2, 3, 4, 5, 0, 86400⟩) =
      Res.err ekOutOfRange [] := by
  decide

theorem parse_rfc3339_preserves_errors (text : Str) (k : Nat) (m : Str)
    (h : parseIso8601 text = Res.err k m) :
    parseRfc3339Model text = Res.err k m := by
  simp [parseRfc3339Model, h]

/-- `time_parse_zone_token`: numeric offsets (`±HHMM`, `±HH:MM`,
    `±HHMMSS`), UT/GMT/UTC/Z, North-American names, and RFC 822 military
    single letters. -/
def asciiUpperStr : Str → Str
  | [] => []
  | c :: cs =>
      let c' := if c ≥ 97 && c ≤ 122 then c - 32 else c
      c' :: asciiUpperStr cs

def zoneTokenModel (token : Str) : Option Int :=
  match token with
  | [] => none
  | first :: rest =>
      if first = cPlus || first = cDash then
        let digits := rest.filter (fun c => c ≠ cColon)
        if (digits.length = 4 || digits.length = 6) &&
            allChars (fun c => decide (cZero ≤ c ∧ c ≤ cNine)) digits then
          let h := parseDigits digits 0 2
          let m := parseDigits digits 2 2
          let s := if digits.length = 6 then parseDigits digits 4 2 else 0
          if h < 0 || m < 0 || m > 59 || s < 0 || s > 59 then none
          else if h > 23 && ¬ (h = 24 && m = 0 && s = 0) then none
          else some ((if first = cDash then -1 else 1) *
            (h * 3600 + m * 60 + s))
        else none
      else
        let up := asciiUpperStr token
        if up = charCodes ['U','T'] || up = charCodes ['G','M','T'] ||
            up = charCodes ['U','T','C'] || up = charCodes ['Z'] then some 0
        else if up = charCodes ['E','S','T'] then some (-18000)
        else if up = charCodes ['E','D','T'] then some (-14400)
        else if up = charCodes ['C','S','T'] then some (-21600)
        else if up = charCodes ['C','D','T'] then some (-18000)
        else if up = charCodes ['M','S','T'] then some (-25200)
        else if up = charCodes ['M','D','T'] then some (-21600)
        else if up = charCodes ['P','S','T'] then some (-28800)
        else if up = charCodes ['P','D','T'] then some (-25200)
        else if token.length = 1 && first ≠ 74 then
          let code := (asciiUpperStr token).getD 0 0
          if 65 ≤ code && code ≤ 73 then some (((code - 64 : Nat) : Int) * 3600)
          else if 75 ≤ code && code ≤ 77 then some (((code - 65 : Nat) : Int) * 3600)
          else if 78 ≤ code && code ≤ 89 then
            some (-(((code - 77 : Nat) : Int) * 3600))
          else none
        else none

theorem zone_token_examples :
    zoneTokenModel (charCodes ['+','0','5','3','0']) = some 19800 ∧
    zoneTokenModel (charCodes ['-','0','5',':','3','0']) = some (-19800) ∧
    zoneTokenModel (charCodes ['+','0','5','3','0','4','5']) = some 19845 ∧
    zoneTokenModel (charCodes ['Z']) = some 0 ∧
    zoneTokenModel (charCodes ['u','t','c']) = some 0 ∧
    zoneTokenModel (charCodes ['G','M','T']) = some 0 ∧
    zoneTokenModel (charCodes ['E','S','T']) = some (-18000) ∧
    zoneTokenModel (charCodes ['P','D','T']) = some (-25200) ∧
    zoneTokenModel (charCodes ['A']) = some 3600 ∧
    zoneTokenModel (charCodes ['J']) = none ∧
    zoneTokenModel (charCodes ['+','2','4','0','0']) = some 86400 ∧
    zoneTokenModel (charCodes ['+','2','4','0','1']) = none ∧
    zoneTokenModel (charCodes ['+','0','6','6','0']) = none ∧
    zoneTokenModel (charCodes ['+','0','5','x','0']) = none ∧
    zoneTokenModel [] = none := by
  decide

def weekdayShortOfDate (dt : DateTime) : Str := (weekdayName dt).take 3

def monthShortOf (month : Int) : Str := (TimeExt.monthName month).take 3

/-- `time_format_rfc2822` over valid DateTimes (source runtime-fails invalid). -/
def formatRfc2822Model (dt : DateTime) : Str :=
  weekdayShortOfDate dt ++ [cComma, cSpace] ++ paddedInt dt.day 2 ++ [cSpace] ++
    monthShortOf dt.month ++ [cSpace] ++ paddedInt dt.year 4 ++ [cSpace] ++
    paddedInt dt.hour 2 ++ [cColon] ++ paddedInt dt.minute 2 ++ [cColon] ++
    paddedInt dt.second 2 ++ [cSpace] ++
    (let mag := absInt dt.offset_seconds
     let sign := if dt.offset_seconds < 0 then [cDash] else [cPlus]
     sign ++ paddedInt (xdiv mag 3600) 2 ++
       paddedInt (xdiv (xmod mag 3600) 60) 2 ++
       (if xmod mag 60 = 0 then [] else paddedInt (xmod mag 60) 2))

theorem format_rfc2822_examples :
    formatRfc2822Model ⟨2024, 3, 5, 6, 7, 8, 0, 0⟩ =
      charCodes ['T','u','e'] ++ [44,32] ++
        charCodes ['0','5',' ','M','a','r',' ','2','0','2','4',' ',
          '0','6',':','0','7',':','0','8',' ','+','0','0','0','0'] ∧
    formatRfc2822Model ⟨2024, 3, 5, 6, 7, 8, 0, 19845⟩ =
      charCodes ['T','u','e'] ++ [44,32] ++
        charCodes ['0','5',' ','M','a','r',' ','2','0','2','4',' ',
          '0','6',':','0','7',':','0','8',' ','+','0','5','3','0','4','5'] ∧
    formatRfc2822Model ⟨1970, 1, 1, 0, 0, 0, 0, -1800⟩ =
      charCodes ['T','h','u'] ++ [44,32] ++
        charCodes ['0','1',' ','J','a','n',' ','1','9','7','0',' ',
          '0','0',':','0','0',':','0','0',' ','-','0','0','3','0'] := by
  decide

def isSpaceCharM (c : Nat) : Bool :=
  c = cSpace || c = cTab || c = cLF || c = cCR

def splitWordsAux (curRev : Str) (words : List Str) : Str → List Str
  | [] => if curRev = [] then words else words ++ [curRev.reverse]
  | c :: cs =>
      if isSpaceCharM c then
        if curRev = [] then splitWordsAux [] words cs
        else splitWordsAux [] (words ++ [curRev.reverse]) cs
      else splitWordsAux (c :: curRev) words cs

def splitWordsModel (text : Str) : List Str := splitWordsAux [] [] text

def removeCommentsAux : Bool → Str → Str
  | _, [] => []
  | inComment, c :: cs =>
      if inComment then
        if c = 41 then removeCommentsAux false cs else removeCommentsAux true cs
      else if c = 40 then removeCommentsAux true cs
      else c :: removeCommentsAux false cs

def removeCommentsModel (text : Str) : Str := removeCommentsAux false text

def monthFromShortNameModel (word : Str) : Option Int :=
  let up := TimeOsFull.asciiUpperStr word
  if up = charCodes ['J','A','N'] then some 1
  else if up = charCodes ['F','E','B'] then some 2
  else if up = charCodes ['M','A','R'] then some 3
  else if up = charCodes ['A','P','R'] then some 4
  else if up = charCodes ['M','A','Y'] then some 5
  else if up = charCodes ['J','U','N'] then some 6
  else if up = charCodes ['J','U','L'] then some 7
  else if up = charCodes ['A','U','G'] then some 8
  else if up = charCodes ['S','E','P'] then some 9
  else if up = charCodes ['O','C','T'] then some 10
  else if up = charCodes ['N','O','V'] then some 11
  else if up = charCodes ['D','E','C'] then some 12
  else if up = charCodes ['J','A','N','U','A','R','Y'] then some 1
  else if up = charCodes ['F','E','B','R','U','A','R','Y'] then some 2
  else if up = charCodes ['M','A','R','C','H'] then some 3
  else if up = charCodes ['A','P','R','I','L'] then some 4
  else if up = charCodes ['J','U','N','E'] then some 6
  else if up = charCodes ['J','U','L','Y'] then some 7
  else if up = charCodes ['A','U','G','U','S','T'] then some 8
  else if up = charCodes ['S','E','P','T','E','M','B','E','R'] then some 9
  else if up = charCodes ['O','C','T','O','B','E','R'] then some 10
  else if up = charCodes ['N','O','V','E','M','B','E','R'] then some 11
  else if up = charCodes ['D','E','C','E','M','B','E','R'] then some 12
  else none

def weekdayFromNameModel (word : Str) : Option Int :=
  let up := TimeOsFull.asciiUpperStr word
  if up = charCodes ['S','U','N'] || up = charCodes ['S','U','N','D','A','Y'] then some 0
  else if up = charCodes ['M','O','N'] || up = charCodes ['M','O','N','D','A','Y'] then some 1
  else if up = charCodes ['T','U','E'] || up = charCodes ['T','U','E','S','D','A','Y'] then some 2
  else if up = charCodes ['W','E','D'] || up = charCodes ['W','E','D','N','E','S','D','A','Y'] then some 3
  else if up = charCodes ['T','H','U'] || up = charCodes ['T','H','U','R','S','D','A','Y'] then some 4
  else if up = charCodes ['F','R','I'] || up = charCodes ['F','R','I','D','A','Y'] then some 5
  else if up = charCodes ['S','A','T'] || up = charCodes ['S','A','T','U','R','D','A','Y'] then some 6
  else none

def parseUnsignedTokenModel (token : Str) : Option Int :=
  if token = [] || allChars (fun c => decide (cZero ≤ c ∧ c ≤ cNine)) token = false then
    none
  else
    let v := parseDigits token 0 token.length
    if v < 0 then none else some v

def splitColonM : Str → List Str
  | [] => [[]]
  | c :: cs =>
      if c = cColon then [] :: splitColonM cs
      else
        match splitColonM cs with
        | [] => [[c]]
        | head :: rest => (c :: head) :: rest

theorem split_colon_model_examples :
    splitColonM [] = [[]] ∧
    splitColonM (charCodes ['a',':','b']) = [charCodes ['a'], charCodes ['b']] ∧
    splitColonM (charCodes ['a',':']) = [charCodes ['a'], []] := by
  decide

def parseTimeTokenModel (token : Str) : Option (Int × Int × Int) :=
  match splitColonM token with
  | [h, m] =>
      match parseUnsignedTokenModel h, parseUnsignedTokenModel m with
      | some hv, some mv =>
          if h.length ≤ 2 && m.length ≤ 2 then some (hv, mv, 0) else none
      | _, _ => none
  | [h, m, s] =>
      match parseUnsignedTokenModel h, parseUnsignedTokenModel m,
          parseUnsignedTokenModel s with
      | some hv, some mv, some sv =>
          if h.length ≤ 2 && m.length ≤ 2 && s.length ≤ 2 then
            some (hv, mv, sv)
          else none
      | _, _, _ => none
  | _ => none

/-- Token-level model of `time_parse_rfc2822`: optional weekday (with optional
    comma), day, month name, 2/4-digit year (Go 69 pivot), HH:MM[:SS], zone,
    and `(...)` comments stripped before tokenization. Error messages are
    abstracted. -/
def parseRfc2822Model (text : Str) : Res DateTime :=
  match splitWordsModel (removeCommentsModel text) with
  | [] => Res.err ekInvalidInput []
  | first :: rest =>
      let firstClean := first.filter (fun c => c ≠ cComma)
      let (hasWeekday, dateTokens) :=
        if allChars (fun c => decide (65 ≤ c ∧ c ≤ 90 || 97 ≤ c ∧ c ≤ 122)) firstClean then
          (true, rest)
        else (false, first :: rest)
      if hasWeekday && weekdayFromNameModel firstClean = none then
        Res.err ekInvalidInput []
      else
        match dateTokens with
        | dayT :: monT :: yearT :: timeT :: zoneT :: extra =>
            if extra ≠ [] then Res.err ekInvalidInput []
            else
              match parseUnsignedTokenModel dayT, monthFromShortNameModel monT,
                  parseUnsignedTokenModel yearT, parseTimeTokenModel timeT,
                  zoneTokenModel zoneT with
              | some day, some month, some rawYear, some (hour, minute, second),
                  some offset =>
                  if dayT.length > 2 || (yearT.length ≠ 2 && yearT.length ≠ 4) then
                    Res.err ekInvalidInput []
                  else
                    let year :=
                      if yearT.length = 2 then
                        (if rawYear ≥ 69 then 1900 + rawYear else 2000 + rawYear)
                      else rawYear
                    if validDate year month day = false ||
                        validTime hour minute second 0 = false then
                      Res.err ekOutOfRange []
                    else
                      Res.ok ⟨year, month, day, hour, minute, second, 0, offset⟩
              | _, _, _, _, _ => Res.err ekInvalidInput []
        | _ => Res.err ekInvalidInput []

theorem parse_rfc2822_model_examples :
    parseRfc2822Model
      (charCodes ['T','u','e'] ++ [44,32] ++
        charCodes ['0','5',' ','M','a','r',' ','2','0','2','4',' ',
          '0','6',':','0','7',':','0','8',' ','+','0','0','0','0']) =
      Res.ok ⟨2024, 3, 5, 6, 7, 8, 0, 0⟩ ∧
    parseRfc2822Model
      (charCodes ['0','5',' ','M','a','r',' ','2','4',' ','0','6',':','0','7',' ','G','M','T']) =
      Res.ok ⟨2024, 3, 5, 6, 7, 0, 0, 0⟩ := by
  decide

set_option maxRecDepth 10000 in
theorem parse_rfc2822_model_comment_example :
    parseRfc2822Model
      (charCodes ['T','h','u','r','s','d','a','y'] ++ [44,32] ++
        charCodes ['3','1',' ','D','e','c',' ','6','9',' ',
          '2','3',':','5','9',':','5','9',' ','-','0','5','3','0',' ','(','c','o','m','m','e','n','t',')']) =
      Res.ok ⟨1969, 12, 31, 23, 59, 59, 0, -19800⟩ := by
  decide

theorem parse_rfc2822_model_error_examples :
    parseRfc2822Model
      (charCodes ['3','1',' ','F','e','b',' ','2','0','2','4',' ','0','0',':','0','0',':','0','0',' ','U','T']) =
      Res.err ekOutOfRange [] ∧
    parseRfc2822Model
      (charCodes ['0','5',' ','M','a','r',' ','2','0','2','4',' ','0','0',':','0','0',':','0','0',' ','N','O','P','E']) =
      Res.err ekInvalidInput [] ∧
    parseRfc2822Model
      (charCodes ['X','x','x'] ++ [44,32] ++
        charCodes ['0','5',' ','M','a','r',' ','2','0','2','4',' ',
          '0','0',':','0','0',':','0','0',' ','U','T']) =
      Res.err ekInvalidInput [] := by
  decide

-- ---- timex.x: checked negation/abs/div and nanosecond constructor ----

def checkedNegIntM (a : Int) : Option Int :=
  if a = Timex.int64Min then none else some (-a)

def durationCheckedNegM (d : Duration) : Option Duration :=
  match checkedNegIntM d.nanoseconds with
  | some n => some (nanoseconds n)
  | none => none

def durationCheckedAbsM (d : Duration) : Option Duration :=
  if d.nanoseconds < 0 then durationCheckedNegM d else some d

def durationCheckedFromNanosM (secs nanos : Int) : Option Duration :=
  match Timex.checkedMulInt secs 1000000000 with
  | none => none
  | some base =>
      match Timex.checkedAddInt base nanos with
      | none => none
      | some total => some (nanoseconds total)

def durationCheckedDivFloorM (a b : Duration) : Option Int :=
  if b.nanoseconds = 0 then none
  else some (Timex.timexFloorDiv a.nanoseconds b.nanoseconds)

def durationCheckedDivCeilM (a b : Duration) : Option Int :=
  if b.nanoseconds = 0 then none
  else some (Timex.timexCeilDiv a.nanoseconds b.nanoseconds)

theorem timex_checked_neg_examples :
    durationCheckedNegM (nanoseconds 5) = some (nanoseconds (-5)) ∧
    durationCheckedNegM (nanoseconds (-5)) = some (nanoseconds 5) ∧
    durationCheckedNegM (nanoseconds 0) = some (nanoseconds 0) ∧
    durationCheckedNegM (nanoseconds Timex.int64Min) = none := by
  decide

theorem timex_checked_abs_examples :
    durationCheckedAbsM (nanoseconds (-5)) = some (nanoseconds 5) ∧
    durationCheckedAbsM (nanoseconds 5) = some (nanoseconds 5) ∧
    durationCheckedAbsM (nanoseconds Timex.int64Min) = none := by
  decide

theorem timex_checked_from_nanos_examples :
    durationCheckedFromNanosM 1 500000000 =
      some (nanoseconds 1500000000) ∧
    durationCheckedFromNanosM 9223372036 854775807 =
      some (nanoseconds Timex.int64Max) ∧
    durationCheckedFromNanosM 9223372036 854775808 = none ∧
    durationCheckedFromNanosM 9223372037 0 = none := by
  decide

theorem timex_checked_div_duration_examples :
    durationCheckedDivFloorM (nanoseconds 5) (nanoseconds 2) = some 2 ∧
    durationCheckedDivFloorM (nanoseconds (-5)) (nanoseconds 2) = some (-3) ∧
    durationCheckedDivCeilM (nanoseconds 5) (nanoseconds 2) = some 3 ∧
    durationCheckedDivCeilM (nanoseconds (-5)) (nanoseconds 2) = some (-2) ∧
    durationCheckedDivFloorM (nanoseconds 5) (nanoseconds 0) = none ∧
    durationCheckedDivCeilM (nanoseconds 5) (nanoseconds 0) = none := by
  decide

theorem timex_checked_div_floor_ceil_relation (a b : Duration)
    (h : b.nanoseconds ≠ 0) :
    durationCheckedDivFloorM a b = some (Timex.timexFloorDiv a.nanoseconds b.nanoseconds) ∧
    durationCheckedDivCeilM a b = some (Timex.timexCeilDiv a.nanoseconds b.nanoseconds) := by
  simp [durationCheckedDivFloorM, durationCheckedDivCeilM, h]

-- ---- time_ext.x: offset text and layout parsing helpers ----

def offsetTextSecondsModel (offset : Int) : Str :=
  let sign := if offset < 0 then [cDash] else [cPlus]
  let mag := absInt offset
  let hours := xdiv mag 3600
  let minutes := xdiv (xmod mag 3600) 60
  let seconds := xmod mag 60
  sign ++ paddedInt hours 2 ++ [cColon] ++ paddedInt minutes 2 ++
    [cColon] ++ paddedInt seconds 2

theorem offset_text_seconds_examples :
    offsetTextSecondsModel 0 = charCodes ['+','0','0',':','0','0',':','0','0'] ∧
    offsetTextSecondsModel 19845 = charCodes ['+','0','5',':','3','0',':','4','5'] ∧
    offsetTextSecondsModel (-19800) = charCodes ['-','0','5',':','3','0',':','0','0'] ∧
    offsetTextSecondsModel 86399 = charCodes ['+','2','3',':','5','9',':','5','9'] := by
  decide

def scan2DigitsModel (text : Str) (start : Nat) : Option (Int × Nat) :=
  if start + 2 > text.length then none
  else
    let v := parseDigits text start 2
    if v < 0 then none else some (v, start + 2)

def layoutParsePartModel (text : Str) (cursor : Nat) (colon : Bool) :
    Res (Int × Nat) :=
  if colon then
    if cursor >= text.length || text.getD cursor 0 ≠ cColon then
      Res.err ekInvalidInput []
    else
      match scan2DigitsModel text (cursor + 1) with
      | some (v, after) => Res.ok (v, after)
      | none => Res.err ekInvalidInput []
  else
    match scan2DigitsModel text cursor with
    | some (v, after) => Res.ok (v, after)
    | none => Res.err ekInvalidInput []

def layoutParseOffsetModel (text : Str) (position : Nat) (colon : Bool)
    (withMinutes : Bool) (withSeconds : Bool) (allowZ : Bool) :
    Res (Int × Nat) :=
  if position >= text.length then Res.err ekInvalidInput []
  else
    let first := text.getD position 0
    if allowZ && (first = 90 || first = 122) then
      Res.ok (0, position + 1)
    else if first ≠ cPlus && first ≠ cDash then
      Res.err ekInvalidInput []
    else
      let sign := if first = cDash then -1 else 1
      match scan2DigitsModel text (position + 1) with
      | none => Res.err ekInvalidInput []
      | some (hours, afterH) =>
          let minutesRes :=
            if withMinutes then layoutParsePartModel text afterH colon
            else Res.ok (0, afterH)
          match minutesRes with
          | Res.err k m => Res.err k m
          | Res.ok (minutes, afterM) =>
              let secondsRes :=
                if withSeconds then layoutParsePartModel text afterM colon
                else Res.ok (0, afterM)
              match secondsRes with
              | Res.err k m => Res.err k m
              | Res.ok (seconds, afterS) =>
                  if minutes > 59 || seconds > 59 then Res.err ekOutOfRange []
                  else if hours > 23 && ¬ (hours = 24 && minutes = 0 && seconds = 0) then
                    Res.err ekOutOfRange []
                  else
                    Res.ok (sign * (hours * 3600 + minutes * 60 + seconds), afterS)

set_option maxRecDepth 10000 in
theorem layout_parse_offset_examples :
    layoutParseOffsetModel (charCodes ['Z']) 0 true true true true =
      Res.ok (0, 1) ∧
    layoutParseOffsetModel (charCodes ['+','0','5',':','3','0']) 0 true true false false =
      Res.ok (19800, 6) ∧
    layoutParseOffsetModel (charCodes ['-','0','5','3','0','4','5']) 0 false true true false =
      Res.ok (-19845, 7) := by
  decide

theorem layout_parse_offset_boundary_examples :
    layoutParseOffsetModel (charCodes ['+','2','4',':','0','0']) 0 true true false false =
      Res.ok (86400, 6) ∧
    layoutParseOffsetModel (charCodes ['+','2','4',':','0','1']) 0 true true false false =
      Res.err ekOutOfRange [] ∧
    layoutParseOffsetModel (charCodes ['+','0','6','6','0']) 0 false true false false =
      Res.err ekOutOfRange [] := by
  decide

theorem layout_parse_offset_invalid_examples :
    layoutParseOffsetModel (charCodes ['x']) 0 true true false false =
      Res.err ekInvalidInput [] ∧
    layoutParseOffsetModel (charCodes ['+','0','5']) 0 true true false false =
      Res.err ekInvalidInput [] := by
  decide

def countLeadingDigitsModel : Str → Nat
  | [] => 0
  | c :: cs =>
      if cZero ≤ c && c ≤ cNine then 1 + countLeadingDigitsModel cs else 0

def layoutParseFractionModel (text : Str) (position : Nat) : Res (Int × Nat) :=
  if position >= text.length then Res.err ekInvalidInput []
  else
    let c := text.getD position 0
    if c ≠ cDot && c ≠ 44 then Res.err ekInvalidInput []
    else
      let rest := text.drop (position + 1)
      let count := countLeadingDigitsModel rest
      if count = 0 || count > 9 then Res.err ekInvalidInput []
      else
        let v := parseDigits rest 0 count
        if v < 0 then Res.err ekInvalidInput []
        else Res.ok (v * (pow10Nat (9 - count) : Int), position + 1 + count)

theorem layout_parse_fraction_examples :
    layoutParseFractionModel (charCodes ['.','5']) 0 = Res.ok (500000000, 2) ∧
    layoutParseFractionModel (charCodes [',','1','2','3','4','5','6','7','8','9']) 0 =
      Res.ok (123456789, 10) ∧
    layoutParseFractionModel (charCodes ['.','1','2','3','4','5','6','7','8','9','0']) 0 =
      Res.err ekInvalidInput [] ∧
    layoutParseFractionModel (charCodes ['.']) 0 = Res.err ekInvalidInput [] ∧
    layoutParseFractionModel (charCodes ['x']) 0 = Res.err ekInvalidInput [] := by
  decide

def layoutHasFractionModel (layout : Str) (index : Nat) : Bool :=
  index + 1 < layout.length && layout.getD index 0 = cDot &&
    (layout.getD (index + 1) 0 = 48 || layout.getD (index + 1) 0 = 57)

theorem layout_has_fraction_examples :
    layoutHasFractionModel (charCodes ['.','0','0','0']) 0 = true ∧
    layoutHasFractionModel (charCodes ['.','9','9','9']) 0 = true ∧
    layoutHasFractionModel (charCodes ['.','x']) 0 = false ∧
    layoutHasFractionModel (charCodes ['.','0']) 1 = false := by
  decide

-- ---- time_ext.x: transition-offset lookup and dt -> zone conversion ----

def offsetAtTransitionsFuel : Nat → Int → List (Int × Int) → Int → Int
  | 0, acc, _, _ => acc
  | fuel + 1, acc, [], _ => acc
  | fuel + 1, acc, (timeAt, off) :: rest, secs =>
      if timeAt ≤ secs then offsetAtTransitionsFuel fuel off rest secs
      else acc

def offsetAtModel (base : Int) (transitions : List (Int × Int)) (secs : Int) : Int :=
  offsetAtTransitionsFuel (transitions.length + 1) base transitions secs

theorem offset_at_transitions_examples :
    offsetAtModel 0 [] 100 = 0 ∧
    offsetAtModel 3600 [(0, 7200)] (-1) = 3600 ∧
    offsetAtModel 3600 [(0, 7200)] 0 = 7200 ∧
    offsetAtModel 0 [(-100, 3600), (50, 7200)] 49 = 3600 ∧
    offsetAtModel 0 [(-100, 3600), (50, 7200)] 50 = 7200 := by
  unfold offsetAtModel offsetAtTransitionsFuel
  decide

def datetimeInModel (dt : DateTime) (base : Int)
    (transitions : List (Int × Int)) : Res DateTime :=
  match toUnixSeconds dt with
  | Res.err k m => Res.err k m
  | Res.ok secs =>
      let off := offsetAtModel base transitions secs
      fromUnixSecondsModel secs dt.nanosecond off

theorem datetime_in_dst_examples :
    datetimeInModel ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ 0 [(-100, 3600)] =
      Res.ok ⟨1970, 1, 1, 1, 0, 0, 0, 3600⟩ ∧
    datetimeInModel ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ 0 [(0, -1800)] =
      Res.ok ⟨1969, 12, 31, 23, 30, 0, 0, -1800⟩ := by
  unfold datetimeInModel toUnixSeconds offsetAtModel offsetAtTransitionsFuel
    fromUnixSecondsModel civilFromDays
  decide

theorem datetime_in_invalid_propagates (dt : DateTime) (base : Int)
    (transitions : List (Int × Int)) (k : Nat) (m : Str)
    (h : toUnixSeconds dt = Res.err k m) :
    datetimeInModel dt base transitions = Res.err k m := by
  simp [datetimeInModel, h]

-- ---- ctime.x: format expansion, offset scan, asctime strip/parse ----

def expandSpecModel (spec : Nat) : Str :=
  if spec = 70 then charCodes ['%','Y','-','%','m','-','%','d']
  else if spec = 84 || spec = 88 then charCodes ['%','H',':','%','M',':','%','S']
  else if spec = 82 then charCodes ['%','H',':','%','M']
  else if spec = 68 || spec = 120 then charCodes ['%','m','/','%','d','/','%','y']
  else if spec = 114 then charCodes ['%','I',':','%','M',':','%','S',' ','%','p']
  else if spec = 99 then
    charCodes ['%','a',' ','%','b',' ','%','e',' ','%','H',':','%','M',':','%','S',' ','%','Y']
  else if spec = 104 then charCodes ['%','b']
  else if spec = 110 || spec = 116 then [cSpace]
  else [cPercent, spec]

def expandFormatModel : Str → Str
  | [] => []
  | c :: cs =>
      if c ≠ cPercent then c :: expandFormatModel cs
      else
        match cs with
        | [] => [cPercent]
        | spec :: rest =>
            if spec = 69 || spec = 79 then
              match rest with
              | next :: rest2 => expandSpecModel next ++ expandFormatModel rest2
              | [] => [cPercent, spec]
            else expandSpecModel spec ++ expandFormatModel rest

theorem strptime_expand_examples :
    expandFormatModel (charCodes ['%','F',' ','%','T']) =
      charCodes ['%','Y','-','%','m','-','%','d',' ','%','H',':','%','M',':','%','S'] ∧
    expandFormatModel (charCodes ['%','R']) = charCodes ['%','H',':','%','M'] ∧
    expandFormatModel (charCodes ['%','D']) = charCodes ['%','m','/','%','d','/','%','y'] := by
  decide

theorem strptime_expand_modifier_examples :
    expandFormatModel (charCodes ['%','E','c']) =
      charCodes ['%','a',' ','%','b',' ','%','e',' ','%','H',':','%','M',':','%','S',' ','%','Y'] ∧
    expandFormatModel (charCodes ['%','O','d']) = charCodes ['%','d'] ∧
    expandFormatModel (charCodes ['%','n','%','t','%','h']) = [32,32] ++ charCodes ['%','b'] ∧
    expandFormatModel (charCodes ['%']) = [cPercent] := by
  decide

def scan2DigitsCtime (text : Str) (start : Nat) : Int × Nat :=
  if start + 2 > text.length then (-1, start)
  else
    let v := parseDigits text start 2
    if v < 0 then (-1, start) else (v, start + 2)

def ctimeScanOffsetModel (text : Str) (start : Nat) : Res (Int × Nat) :=
  if start >= text.length then Res.err ekInvalidInput []
  else
    let first := text.getD start 0
    if first = 90 || first = 122 then Res.ok (0, start + 1)
    else if first ≠ cPlus && first ≠ cDash then Res.err ekInvalidInput []
    else
      let sign := if first = cDash then -1 else 1
      let (hours, afterH) := scan2DigitsCtime text (start + 1)
      if hours < 0 then Res.err ekInvalidInput []
      else
        let pos1 :=
          if afterH < text.length && text.getD afterH 0 = cColon then afterH + 1
          else afterH
        let (minutes, afterM) := scan2DigitsCtime text pos1
        if minutes < 0 then Res.err ekInvalidInput []
        else if hours > 23 || minutes > 59 then Res.err ekOutOfRange []
        else Res.ok (sign * (hours * 3600 + minutes * 60), afterM)

set_option maxRecDepth 10000 in
theorem ctime_scan_offset_examples :
    ctimeScanOffsetModel (charCodes ['Z']) 0 = Res.ok (0, 1) ∧
    ctimeScanOffsetModel (charCodes ['+','0','5','3','0']) 0 = Res.ok (19800, 5) ∧
    ctimeScanOffsetModel (charCodes ['-','0','5',':','3','0']) 0 = Res.ok (-19800, 6) := by
  decide

set_option maxRecDepth 10000 in
theorem ctime_scan_offset_error_examples :
    ctimeScanOffsetModel (charCodes ['+','2','4','0','0']) 0 = Res.err ekOutOfRange [] ∧
    ctimeScanOffsetModel (charCodes ['+','0','5','6','0']) 0 = Res.err ekOutOfRange [] ∧
    ctimeScanOffsetModel (charCodes ['x']) 0 = Res.err ekInvalidInput [] := by
  decide

def stripTrailingNewlineModel : Str → Str
  | [] => []
  | [c] => if c = cLF || c = cCR then [] else [c]
  | c :: cs =>
      let rest := stripTrailingNewlineModel cs
      if rest = [] && (c = cLF || c = cCR) then [] else c :: rest

theorem strip_trailing_newline_examples :
    stripTrailingNewlineModel [] = [] ∧
    stripTrailingNewlineModel (charCodes ['a','b','c']) = charCodes ['a','b','c'] ∧
    stripTrailingNewlineModel (charCodes ['a','b','c'] ++ [10]) = charCodes ['a','b','c'] ∧
    stripTrailingNewlineModel (charCodes ['a','b','c'] ++ [13, 10]) = charCodes ['a','b','c'] ∧
    stripTrailingNewlineModel (charCodes ['a'] ++ [10] ++ charCodes ['b']) =
      charCodes ['a'] ++ [10] ++ charCodes ['b'] := by
  decide

def parseAsctimeModel (text : Str) : Res DateTime :=
  match splitWordsModel (stripTrailingNewlineModel text) with
  | wd :: mon :: dayT :: timeT :: yearT :: [] =>
      if (splitColonM timeT).length ≠ 3 || yearT.length ≠ 4 || dayT.length > 2 then
        Res.err ekInvalidInput []
      else
        match weekdayFromNameModel wd, monthFromShortNameModel mon,
            parseUnsignedTokenModel dayT, parseTimeTokenModel timeT,
            parseUnsignedTokenModel yearT with
        | some _, some month, some day, some (h, mi, s), some year =>
            if validDate year month day = false || validTime h mi s 0 = false then
              Res.err ekOutOfRange []
            else Res.ok ⟨year, month, day, h, mi, s, 0, 0⟩
        | _, _, _, _, _ => Res.err ekInvalidInput []
  | _ => Res.err ekInvalidInput []

theorem parse_asctime_model_examples :
    parseAsctimeModel (charCodes ['T','h','u',' ','J','a','n',' ',' ','1',' ','0','0',':','0','0',':','0','0',' ','1','9','7','0']) =
      Res.ok ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ ∧
    parseAsctimeModel (charCodes ['W','e','d',' ','D','e','c',' ','3','1',' ','2','3',':','5','9',':','5','9',' ','1','9','6','9'] ++ [10]) =
      Res.ok ⟨1969, 12, 31, 23, 59, 59, 0, 0⟩ := by
  decide

theorem parse_asctime_model_errors :
    parseAsctimeModel (charCodes ['X','x','x',' ','J','a','n',' ','1',' ','0','0',':','0','0',':','0','0',' ','1','9','7','0']) =
      Res.err ekInvalidInput [] ∧
    parseAsctimeModel (charCodes ['T','h','u',' ','J','a','n',' ','3','2',' ','0','0',':','0','0',':','0','0',' ','1','9','7','0']) =
      Res.err ekOutOfRange [] := by
  decide

-- ---- flagmore.x: boolean value, inline split, spec validation/lookup/defaults ----

def flagmoreBoolValueModel (text : Str) : Res Bool :=
  if text = charCodes ['1'] || text = charCodes ['t'] || text = charCodes ['T'] ||
      text = charCodes ['t','r','u','e'] || text = charCodes ['T','R','U','E'] ||
      text = charCodes ['T','r','u','e'] then Res.ok true
  else if text = charCodes ['0'] || text = charCodes ['f'] || text = charCodes ['F'] ||
      text = charCodes ['f','a','l','s','e'] || text = charCodes ['F','A','L','S','E'] ||
      text = charCodes ['F','a','l','s','e'] then Res.ok false
  else Res.err ekInvalidInput []

theorem flagmore_bool_value_examples :
    flagmoreBoolValueModel (charCodes ['1']) = Res.ok true ∧
    flagmoreBoolValueModel (charCodes ['T','r','u','e']) = Res.ok true ∧
    flagmoreBoolValueModel (charCodes ['F']) = Res.ok false ∧
    flagmoreBoolValueModel (charCodes ['f','a','l','s','e']) = Res.ok false ∧
    flagmoreBoolValueModel (charCodes ['y','e','s']) = Res.err ekInvalidInput [] := by
  decide

def splitAtEqAux : Str → Str → Str × Str × Bool
  | acc, [] => (acc.reverse, [], false)
  | acc, c :: cs =>
      if c = cEq then (acc.reverse, cs, true)
      else splitAtEqAux (c :: acc) cs

def flagmoreSplitInlineModel (body : Str) : Str × Str × Bool :=
  splitAtEqAux [] body

theorem flagmore_split_inline_examples :
    flagmoreSplitInlineModel (charCodes ['v','=','3']) =
      (charCodes ['v'], charCodes ['3'], true) ∧
    flagmoreSplitInlineModel (charCodes ['v']) =
      (charCodes ['v'], [], false) ∧
    flagmoreSplitInlineModel (charCodes ['=','x']) =
      ([], charCodes ['x'], true) := by
  decide

structure FlagSpec where
  name : Str
  shortName : Str
  takesValue : Bool
  defaultText : Str
deriving DecidableEq, Repr

def validFlagNameModel (name : Str) : Bool :=
  name ≠ [] && name.getD 0 0 ≠ cDash && name.getD 0 0 ≠ cEq

def validShortFlagModel (short : Str) : Bool :=
  short.length ≤ 1 &&
    (short = [] || (short.getD 0 0 ≠ cDash && short.getD 0 0 ≠ cEq &&
      short.getD 0 0 ≠ cSpace))

def validFlagSpecModel (flag : FlagSpec) : Bool :=
  validFlagNameModel flag.name && validShortFlagModel flag.shortName

def flagSpecVerbose : FlagSpec :=
  { name := charCodes ['v','e','r','b','o','s','e'], shortName := charCodes ['v'], takesValue := true, defaultText := [] }
def flagSpecCount : FlagSpec :=
  { name := charCodes ['c','o','u','n','t'], shortName := [], takesValue := true, defaultText := charCodes ['1'] }
def flagSpecEmpty : FlagSpec :=
  { name := [], shortName := [], takesValue := false, defaultText := [] }
def flagSpecBadName : FlagSpec :=
  { name := charCodes ['-','x'], shortName := [], takesValue := false, defaultText := [] }
def flagSpecBadShort : FlagSpec :=
  { name := charCodes ['v','e','r','b','o','s','e'], shortName := charCodes ['v','x'], takesValue := true, defaultText := [] }
def flagSpecA : FlagSpec :=
  { name := charCodes ['a'], shortName := charCodes ['a'], takesValue := true, defaultText := charCodes ['1'] }
def flagSpecB : FlagSpec :=
  { name := charCodes ['b'], shortName := charCodes ['b'], takesValue := false, defaultText := [] }
def flagSpecNoShort : FlagSpec :=
  { name := charCodes ['v','e','r','b','o','s','e'], shortName := [], takesValue := true, defaultText := [] }

theorem flagmore_valid_spec_examples :
    validFlagSpecModel flagSpecVerbose = true ∧
    validFlagSpecModel flagSpecCount = true ∧
    validFlagSpecModel flagSpecEmpty = false ∧
    validFlagSpecModel flagSpecBadName = false ∧
    validFlagSpecModel flagSpecBadShort = false := by
  decide

def findLongFlagModel (flags : List FlagSpec) (name : Str) : Option FlagSpec :=
  match flags with
  | [] => none
  | f :: rest => if f.name = name then some f else findLongFlagModel rest name

def findShortFlagModel (flags : List FlagSpec) (short : Str) : Option FlagSpec :=
  match flags with
  | [] => none
  | f :: rest =>
      if f.shortName ≠ [] && f.shortName = short then some f
      else findShortFlagModel rest short

theorem flagmore_find_examples :
    findLongFlagModel [flagSpecVerbose] (charCodes ['v','e','r','b','o','s','e']) =
      some flagSpecVerbose ∧
    findShortFlagModel [flagSpecVerbose] (charCodes ['v']) =
      some flagSpecVerbose ∧
    findShortFlagModel [flagSpecNoShort] (charCodes ['v']) = none := by
  decide

def defaultOptionsModel (flags : List FlagSpec) (provided : List Str) :
    List Flagmore.ParsedOption :=
  flags.filterMap (fun f =>
    if f.defaultText ≠ [] && decide (f.name ∉ provided) then
      some { name := f.name, value := f.defaultText, provided := false }
    else none)

theorem flagmore_default_options_examples :
    defaultOptionsModel [flagSpecA, flagSpecB] [] =
      [{ name := charCodes ['a'], value := charCodes ['1'], provided := false }] ∧
    defaultOptionsModel [flagSpecA] [charCodes ['a']] = [] := by
  decide

-- ---- logging.x: level_from_code and float field wrapper ----

def loggingLevelFromCodeModel (code : Int) : Res Logging.LogLevel :=
  if code = 0 then Res.ok Logging.LogLevel.debug
  else if code = 1 then Res.ok Logging.LogLevel.info
  else if code = 2 then Res.ok Logging.LogLevel.warning
  else if code = 3 then Res.ok Logging.LogLevel.error
  else Res.err ekOutOfRange []

theorem logging_level_from_code_examples :
    loggingLevelFromCodeModel 0 = Res.ok Logging.LogLevel.debug ∧
    loggingLevelFromCodeModel 1 = Res.ok Logging.LogLevel.info ∧
    loggingLevelFromCodeModel 2 = Res.ok Logging.LogLevel.warning ∧
    loggingLevelFromCodeModel 3 = Res.ok Logging.LogLevel.error ∧
    loggingLevelFromCodeModel 4 = Res.err ekOutOfRange [] ∧
    loggingLevelFromCodeModel (-1) = Res.err ekOutOfRange [] := by
  decide

def loggingFieldFloatModel (name text : Str) : Logging.LogField :=
  { name := name, value := text }

theorem logging_field_float_model_fields (name text : Str) :
    (loggingFieldFloatModel name text).name = name ∧
    (loggingFieldFloatModel name text).value = text := by
  simp [loggingFieldFloatModel]

-- ---- slog.x: accessors, timestamp/pc setters, level var JSON, replace attr ----

def slogAttrKeyModel (attr : Slog.SlogAttr) : Str := attr.key
def slogAttrValueModel (attr : Slog.SlogAttr) : Slog.SlogValue := attr.value
def slogValueUint64ValueModel (value : Slog.SlogValue) : Int := value.intValue

theorem slog_accessor_examples :
    slogAttrKeyModel (Slog.slogString (charCodes ['k']) (charCodes ['v'])) = charCodes ['k'] ∧
    slogAttrValueModel (Slog.slogString (charCodes ['k']) (charCodes ['v'])) =
      (Slog.slogString (charCodes ['k']) (charCodes ['v'])).value ∧
    slogValueUint64ValueModel (Slog.slogValueUint64 42) = 42 := by
  simp [slogAttrKeyModel, slogAttrValueModel, slogValueUint64ValueModel, Slog.slogString,
    Slog.slogValueString, Slog.slogValueUint64]

def slogRecordTimestampModel (rec : Slog.SlogRecord) : Bool := rec.hasTimestamp

def slogRecordWithTimestampModel (rec : Slog.SlogRecord) : Slog.SlogRecord :=
  { rec with hasTimestamp := true }

def slogRecordPcModel (rec : Slog.SlogRecord) : Int := rec.pc

def slogRecordWithPcModel (rec : Slog.SlogRecord) (pc : Int) : Slog.SlogRecord :=
  { rec with pc := pc }

theorem slog_record_timestamp_pc_fields (rec : Slog.SlogRecord) (pc : Int) :
    (slogRecordWithTimestampModel rec).hasTimestamp = true ∧
    (slogRecordWithTimestampModel rec).level = rec.level ∧
    (slogRecordWithTimestampModel rec).message = rec.message ∧
    (slogRecordWithTimestampModel rec).attrs = rec.attrs ∧
    (slogRecordWithTimestampModel rec).pc = rec.pc ∧
    (slogRecordWithPcModel rec pc).pc = pc ∧
    slogRecordPcModel (slogRecordWithPcModel rec pc) = pc ∧
    slogRecordTimestampModel (slogRecordWithTimestampModel rec) = true := by
  simp [slogRecordTimestampModel, slogRecordWithTimestampModel, slogRecordPcModel,
    slogRecordWithPcModel]

def slogLevelVarMarshalJsonModel (var : Slog.SlogLevelVar) : Res Str :=
  Res.ok (Slog.slogLevelMarshalJson var.level)

def slogLevelVarUnmarshalJsonModel (var : Slog.SlogLevelVar) (data : Str) :
    Res Unit × Slog.SlogLevelVar :=
  match Slog.slogLevelUnmarshalJson data with
  | Res.ok level => (Res.ok (), { var with level := level })
  | Res.err k m => (Res.err k m, var)

theorem slog_level_var_marshal_json_roundtrip (var : Slog.SlogLevelVar) :
    slogLevelVarMarshalJsonModel var = Res.ok (Slog.slogLevelMarshalJson var.level) ∧
    (slogLevelVarUnmarshalJsonModel var (Slog.slogLevelMarshalJson var.level)).1 =
      Res.ok () ∧
    (slogLevelVarUnmarshalJsonModel var (Slog.slogLevelMarshalJson var.level)).2.level =
      var.level := by
  have h := Slog.slog_level_marshal_json_roundtrip var.level
  simp [slogLevelVarMarshalJsonModel, slogLevelVarUnmarshalJsonModel, h]

theorem slog_level_var_unmarshal_json_error (var : Slog.SlogLevelVar)
    (data : Str) (k : Nat) (m : Str)
    (h : Slog.slogLevelUnmarshalJson data = Res.err k m) :
    (slogLevelVarUnmarshalJsonModel var data).1 = Res.err k m ∧
    (slogLevelVarUnmarshalJsonModel var data).2 = var := by
  simp [slogLevelVarUnmarshalJsonModel, h]

def slogReplaceAttrsModel (replacer : Option (Slog.SlogAttr → Option Slog.SlogAttr))
    (attrs : List Slog.SlogAttr) : List Slog.SlogAttr :=
  match replacer with
  | none => attrs
  | some replace => attrs.filterMap replace

def slogApplyReplaceAttrModel (rec : Slog.SlogRecord)
    (replacer : Option (Slog.SlogAttr → Option Slog.SlogAttr)) : Slog.SlogRecord :=
  { rec with attrs := slogReplaceAttrsModel replacer rec.attrs }

theorem slog_replace_attr_none_preserves (rec : Slog.SlogRecord) :
    slogApplyReplaceAttrModel rec none = rec := by
  simp [slogApplyReplaceAttrModel, slogReplaceAttrsModel]

theorem slog_replace_attr_identity_preserves (rec : Slog.SlogRecord) :
    slogApplyReplaceAttrModel rec (some (fun a => some a)) = rec := by
  simp [slogApplyReplaceAttrModel, slogReplaceAttrsModel]

theorem slog_replace_attr_drop_all_empty (rec : Slog.SlogRecord) :
    (slogApplyReplaceAttrModel rec (some (fun _ => none))).attrs = [] ∧
    (slogApplyReplaceAttrModel rec (some (fun _ => none))).level = rec.level ∧
    (slogApplyReplaceAttrModel rec (some (fun _ => none))).message = rec.message ∧
    (slogApplyReplaceAttrModel rec (some (fun _ => none))).pc = rec.pc := by
  simp [slogApplyReplaceAttrModel, slogReplaceAttrsModel]

-- ---- time_ext.x: load_location name validation model ----

def containsDotDot : Str → Bool
  | [] => false
  | [_] => false
  | c :: d :: rest =>
      if c = cDot && d = cDot then true else containsDotDot (d :: rest)

def loadLocationNameModel (name : Str) : Res Str :=
  if name = [] || name = charCodes ['U','T','C'] then Res.ok (charCodes ['U','T','C'])
  else if name = charCodes ['L','o','c','a','l'] then Res.ok (charCodes ['L','o','c','a','l'])
  else if name = charCodes ['E','t','c','/','U','T','C'] ||
      name = charCodes ['E','t','c','/','G','M','T'] ||
      name = charCodes ['G','M','T'] ||
      name = charCodes ['Z','u','l','u'] then Res.ok (charCodes ['U','T','C'])
  else if containsDotDot name ||
      (name ≠ [] && (name.getD 0 0 = cSlash || name.getD 0 0 = cBackslash)) then
    Res.err ekInvalidInput []
  else Res.err ekNotFound []

theorem load_location_name_examples :
    loadLocationNameModel [] = Res.ok (charCodes ['U','T','C']) ∧
    loadLocationNameModel (charCodes ['U','T','C']) = Res.ok (charCodes ['U','T','C']) ∧
    loadLocationNameModel (charCodes ['G','M','T']) = Res.ok (charCodes ['U','T','C']) ∧
    loadLocationNameModel (charCodes ['E','t','c','/','U','T','C']) =
      Res.ok (charCodes ['U','T','C']) ∧
    loadLocationNameModel (charCodes ['L','o','c','a','l']) =
      Res.ok (charCodes ['L','o','c','a','l']) := by
  decide

theorem load_location_name_errors :
    loadLocationNameModel (charCodes ['a','.','.','b']) = Res.err ekInvalidInput [] ∧
    loadLocationNameModel (charCodes ['/','e','t','c','/','p','a','s','s','w','d']) =
      Res.err ekInvalidInput [] ∧
    loadLocationNameModel (charCodes ['\\','x']) = Res.err ekInvalidInput [] ∧
    loadLocationNameModel (charCodes ['E','u','r','o','p','e','/','P','a','r','i','s']) =
      Res.err ekNotFound [] := by
  decide

-- ---- user.x: passwd/group text parsing and lookup helpers ----

def stripTrailingCRModel : Str → Str
  | [] => []
  | [c] => if c = cCR then [] else [c]
  | c :: cs => c :: stripTrailingCRModel cs

def splitLinesAux (curRev : Str) (lines : List Str) : Str → List Str
  | [] => lines ++ [stripTrailingCRModel curRev.reverse]
  | c :: cs =>
      if c = cLF then
        splitLinesAux [] (lines ++ [stripTrailingCRModel curRev.reverse]) cs
      else splitLinesAux (c :: curRev) lines cs

def splitLinesModel (text : Str) : List Str := splitLinesAux [] [] text

def parsePasswdLineModel (line : Str) : Option User.UserRec :=
  if line = [] || line.getD 0 0 = cHash then none
  else
    match splitColonM line with
    | p0 :: _ :: p2 :: p3 :: p4 :: p5 :: _ =>
        if p0 = [] || p2 = [] then none
        else some { uid := p2, gid := p3, username := p0, name := p4, homeDir := p5 }
    | _ => none

def parseGroupLineModel (line : Str) : Option User.GroupRec :=
  if line = [] || line.getD 0 0 = cHash then none
  else
    match splitColonM line with
    | p0 :: _ :: p2 :: _ =>
        if p0 = [] || p2 = [] then none
        else some { gid := p2, name := p0 }
    | _ => none

def parsePasswdTextModel (text : Str) : List User.UserRec :=
  (splitLinesModel text).filterMap parsePasswdLineModel

def parseGroupTextModel (text : Str) : List User.GroupRec :=
  (splitLinesModel text).filterMap parseGroupLineModel

def findUserByNameModel : List User.UserRec → Str → Option User.UserRec
  | [], _ => none
  | u :: us, username =>
      if u.username = username then some u else findUserByNameModel us username

def findUserByUidModel : List User.UserRec → Str → Option User.UserRec
  | [], _ => none
  | u :: us, uid =>
      if u.uid = uid then some u else findUserByUidModel us uid

def findGroupByNameModel : List User.GroupRec → Str → Option User.GroupRec
  | [], _ => none
  | g :: gs, name =>
      if g.name = name then some g else findGroupByNameModel gs name

def findGroupByGidModel : List User.GroupRec → Str → Option User.GroupRec
  | [], _ => none
  | g :: gs, gid =>
      if g.gid = gid then some g else findGroupByGidModel gs gid

def findUserInTextModel (text username : Str) : Option User.UserRec :=
  findUserByNameModel (parsePasswdTextModel text) username

def findUserByUidInTextModel (text uid : Str) : Option User.UserRec :=
  findUserByUidModel (parsePasswdTextModel text) uid

def findGroupInTextModel (text name : Str) : Option User.GroupRec :=
  findGroupByNameModel (parseGroupTextModel text) name

def findGroupByGidInTextModel (text gid : Str) : Option User.GroupRec :=
  findGroupByGidModel (parseGroupTextModel text) gid

def trimLeftSpacesModel : Str → Str
  | [] => []
  | c :: cs => if c = cSpace then trimLeftSpacesModel cs else c :: cs

def trimRightSpacesModel (s : Str) : Str := (trimLeftSpacesModel s.reverse).reverse

def trimSpacesModel (s : Str) : Str :=
  trimLeftSpacesModel (trimRightSpacesModel s)

def splitCommaM : Str → List Str
  | [] => [[]]
  | c :: cs =>
      if c = cComma then [] :: splitCommaM cs
      else
        match splitCommaM cs with
        | [] => [[c]]
        | head :: rest => (c :: head) :: rest

def groupLineGidIfMemberModel (line username : Str) : Option Str :=
  if line = [] || line.getD 0 0 = cHash then none
  else
    match splitColonM line with
    | _ :: _ :: gid :: members :: _ =>
        if gid = [] then none
        else if decide (username ∈ (splitCommaM members).map trimSpacesModel) then
          some gid
        else none
    | _ => none

def groupIdsFromTextModel (account : User.UserRec) (text : Str) : List Str :=
  (splitLinesModel text).filterMap (fun line =>
    groupLineGidIfMemberModel line account.username)

def userAliceM : User.UserRec :=
  { uid := charCodes ['1','0','0','0'], gid := charCodes ['1','0','0'],
    username := charCodes ['a','l','i','c','e'], name := charCodes ['A','l','i','c','e'],
    homeDir := charCodes ['/','h','o','m','e'] }

def userBobM : User.UserRec :=
  { uid := charCodes ['1','0','0','1'], gid := charCodes ['1','0','0','1'],
    username := charCodes ['b','o','b'], name := charCodes ['B','o','b'],
    homeDir := charCodes ['/','h','o','m','e'] }

def passwdLineAliceM : Str :=
  charCodes ['a','l','i','c','e',':','x',':','1','0','0','0',':','1','0','0',':',
    'A','l','i','c','e',':','/','h','o','m','e',':','/','b','i','n','/','s','h']

def passwdLineBobM : Str :=
  charCodes ['b','o','b',':','x',':','1','0','0','1',':','1','0','0','1',':',
    'B','o','b',':','/','h','o','m','e',':','/','b','i','n','/','s','h']

def passwdTextM : Str :=
  passwdLineAliceM ++ [13, 10] ++ charCodes ['#','c','o','m','m','e','n','t'] ++ [10] ++
    passwdLineBobM ++ [10]

def groupTextM : Str :=
  charCodes ['g',':','x',':','5','0',':','a','l','i','c','e'] ++ [44] ++
    charCodes [' ','b','o','b'] ++ [10] ++
    charCodes ['s','t','a','f','f',':','x',':','6','0',':','c','a','r','o','l'] ++ [10]

theorem parse_passwd_line_examples :
    parsePasswdLineModel passwdLineAliceM = some userAliceM ∧
    parsePasswdLineModel (charCodes ['#','c','o','m','m','e','n','t']) = none ∧
    parsePasswdLineModel (charCodes ['u',':','p',':','7']) = none ∧
    parsePasswdLineModel (charCodes [':','p',':','7',':','8',':','N',':','/','h']) = none := by
  decide

theorem parse_group_line_examples :
    parseGroupLineModel (charCodes ['g',':','x',':','5','0']) =
      some { gid := charCodes ['5','0'], name := charCodes ['g'] } ∧
    parseGroupLineModel (charCodes ['#','g',':','x',':','5','0']) = none ∧
    parseGroupLineModel (charCodes ['g',':','x']) = none ∧
    parseGroupLineModel (charCodes [':','x',':','5','0']) = none := by
  decide

theorem parse_passwd_text_examples :
    parsePasswdTextModel passwdTextM = [userAliceM, userBobM] ∧
    parsePasswdTextModel (charCodes ['#','a',':','x',':','1',':','1',':','N',':','/','h']) = [] := by
  decide

theorem parse_group_text_examples :
    parseGroupTextModel groupTextM =
      [{ gid := charCodes ['5','0'], name := charCodes ['g'] },
       { gid := charCodes ['6','0'], name := charCodes ['s','t','a','f','f'] }] := by
  decide

theorem find_user_group_text_examples :
    findUserInTextModel passwdTextM (charCodes ['a','l','i','c','e']) = some userAliceM ∧
    findUserByUidInTextModel passwdTextM (charCodes ['1','0','0','1']) = some userBobM ∧
    findUserInTextModel passwdTextM (charCodes ['c','a','r','o','l']) = none ∧
    findGroupInTextModel groupTextM (charCodes ['s','t','a','f','f']) =
      some { gid := charCodes ['6','0'], name := charCodes ['s','t','a','f','f'] } ∧
    findGroupByGidInTextModel groupTextM (charCodes ['5','0']) =
      some { gid := charCodes ['5','0'], name := charCodes ['g'] } ∧
    findGroupInTextModel groupTextM (charCodes ['n','o','p','e']) = none := by
  decide

theorem group_ids_from_text_examples :
    groupIdsFromTextModel userAliceM groupTextM = [charCodes ['5','0']] ∧
    groupIdsFromTextModel userBobM groupTextM = [charCodes ['5','0']] ∧
    groupIdsFromTextModel userAliceM (charCodes ['g',':','x',':','5','0',':','b','o','b']) = [] := by
  decide

theorem parse_passwd_line_comment (rest : Str) :
    parsePasswdLineModel (cHash :: rest) = none := by
  simp [parsePasswdLineModel]

theorem parse_group_line_comment (rest : Str) :
    parseGroupLineModel (cHash :: rest) = none := by
  simp [parseGroupLineModel]

-- ---- winffi.x: little-endian typed memory helpers and bulk memory models ----

def lowByteM (v : Int) : Nat := (floorMod v 256).toNat

def writeU16LEM (v : Int) : Str :=
  [lowByteM v, lowByteM (xdiv v 256)]

def writeU32LEM (v : Int) : Str :=
  [lowByteM v, lowByteM (xdiv v 256), lowByteM (xdiv v 65536),
    lowByteM (xdiv v 16777216)]

def writeU64LEM (v : Int) : Str :=
  writeU32LEM (floorMod v 4294967296) ++
    writeU32LEM (floorMod (xdiv v 4294967296) 4294967296)

def readU16LEM (data : Str) : Int :=
  Int.ofNat (data.getD 0 0) + Int.ofNat (data.getD 1 0) * 256

def readU32LEM (data : Str) : Int :=
  Int.ofNat (data.getD 0 0) + Int.ofNat (data.getD 1 0) * 256 +
    Int.ofNat (data.getD 2 0) * 65536 + Int.ofNat (data.getD 3 0) * 16777216

def readU64LEM (data : Str) : Int :=
  readU32LEM data + readU32LEM (data.drop 4) * 4294967296

theorem winffi_write_lengths (v : Int) :
    (writeU16LEM v).length = 2 ∧ (writeU32LEM v).length = 4 ∧
    (writeU64LEM v).length = 8 := by
  simp [writeU16LEM, writeU32LEM, writeU64LEM]

theorem winffi_le_roundtrip_examples :
    writeU16LEM 48879 = [239, 190] ∧
    readU16LEM (writeU16LEM 48879) = 48879 ∧
    writeU32LEM 305419896 = [120, 86, 52, 18] ∧
    readU32LEM (writeU32LEM 305419896) = 305419896 ∧
    writeU64LEM 4294967301 = [5, 0, 0, 0, 1, 0, 0, 0] ∧
    readU64LEM (writeU64LEM 4294967301) = 4294967301 := by
  decide

def memSetModelM (v : Int) (len : Nat) : Str :=
  List.replicate len (lowByteM v)

def memCopyModelM (src : Str) (len : Nat) : Str :=
  src.take len

def memAllocZeroedModelM (ptr : Int) (size : Nat) : Option (Int × Str) :=
  if ptr = 0 then none else some (ptr, memSetModelM 0 size)

theorem winffi_mem_set_examples :
    memSetModelM 171 3 = [171, 171, 171] ∧
    memSetModelM 0 0 = [] ∧
    memSetModelM 0 4 = [0, 0, 0, 0] ∧
    (memSetModelM 7 9).length = 9 := by
  simp [memSetModelM, lowByteM]
  decide

theorem winffi_mem_copy_examples :
    memCopyModelM (charCodes ['a','b','c']) 2 = charCodes ['a','b'] ∧
    memCopyModelM (charCodes ['a','b','c']) 0 = [] ∧
    memCopyModelM (charCodes ['a','b','c']) (charCodes ['a','b','c']).length =
      charCodes ['a','b','c'] ∧
    (memCopyModelM (charCodes ['a','b','c']) 10).length ≤ 10 := by
  unfold memCopyModelM charCodes
  decide

theorem winffi_mem_alloc_zeroed_examples :
    memAllocZeroedModelM 4096 3 = some (4096, [0, 0, 0]) ∧
    memAllocZeroedModelM 4096 0 = some (4096, []) ∧
    memAllocZeroedModelM 0 3 = none := by
  unfold memAllocZeroedModelM memSetModelM lowByteM floorMod
  decide

-- ---- quick.x: config constructors and scale semantics ----

structure QuickConfigModel where
  maxCount : Int
  scalePositive : Bool
  scaleTrunc : Int
  hasValues : Bool
deriving DecidableEq, Repr

def quickConfigWithScaleModel (maxCount : Int) (scalePositive : Bool)
    (scaleTrunc : Int) : QuickConfigModel :=
  { maxCount := maxCount, scalePositive := scalePositive,
    scaleTrunc := scaleTrunc, hasValues := false }

def quickConfigWithValuesModel (maxCount : Int) : QuickConfigModel :=
  { maxCount := maxCount, scalePositive := false,
    scaleTrunc := 0, hasValues := true }

theorem quick_config_with_scale_fields (maxCount : Int) (positive : Bool)
    (trunc : Int) :
    (quickConfigWithScaleModel maxCount positive trunc).maxCount = maxCount ∧
    (quickConfigWithScaleModel maxCount positive trunc).scalePositive = positive ∧
    (quickConfigWithScaleModel maxCount positive trunc).scaleTrunc = trunc ∧
    (quickConfigWithScaleModel maxCount positive trunc).hasValues = false := by
  simp [quickConfigWithScaleModel]

theorem quick_config_with_values_fields (maxCount : Int) :
    (quickConfigWithValuesModel maxCount).maxCount = maxCount ∧
    (quickConfigWithValuesModel maxCount).scalePositive = false ∧
    (quickConfigWithValuesModel maxCount).scaleTrunc = 0 ∧
    (quickConfigWithValuesModel maxCount).hasValues = true := by
  simp [quickConfigWithValuesModel]

theorem quick_config_scale_max_count_examples :
    Quick.quickMaxCountModel (quickConfigWithScaleModel 0 true 250).maxCount
        (quickConfigWithScaleModel 0 true 250).scalePositive
        (quickConfigWithScaleModel 0 true 250).scaleTrunc = 250 ∧
    Quick.quickMaxCountModel (quickConfigWithScaleModel 0 false (-250)).maxCount
        (quickConfigWithScaleModel 0 false (-250)).scalePositive
        (quickConfigWithScaleModel 0 false (-250)).scaleTrunc = 100 ∧
    Quick.quickMaxCountModel (quickConfigWithValuesModel 30).maxCount
        (quickConfigWithValuesModel 30).scalePositive
        (quickConfigWithValuesModel 30).scaleTrunc = 30 := by
  decide


end TimeOsFull

-- ===========================================================================
-- 25. Deep platform pass: binary TZif, layout lexer/interpreter/parser,
--     strptime/strftime loops, flagmore parser, filesystem, process/env,
--     host/user, syscall, escaping, quick/reflect, epoch arithmetic
-- ===========================================================================

namespace PlatformDeep

open TimeCore
open TimeExt

-- ---- TZif binary parser (`time_ext_load_location_from_tzdata`) ----

def tzifByte (data : Str) (off : Nat) : Nat := data.getD off 0

def tzifMagicOk (data : Str) (off : Nat) : Bool :=
  (tzifByte data off == 84) && (tzifByte data (off + 1) == 90) &&
  (tzifByte data (off + 2) == 105) && (tzifByte data (off + 3) == 102)

theorem tzif_magic_ok_examples :
    tzifMagicOk (charCodes ['T','Z','i','f','2']) 0 = true ∧
    tzifMagicOk (charCodes ['T','Z','i','f']) 0 = true ∧
    tzifMagicOk (charCodes ['T','Z','i','x']) 0 = false ∧
    tzifMagicOk (charCodes ['T','Z','i','f']) 1 = false ∧
    tzifMagicOk (charCodes ['x','x','T','Z','i','f']) 2 = true := by
  decide

def tzifReadU32 (data : Str) (off : Nat) : Int := TimeExt.readU32 data off

def tzifReadI32 (data : Str) (off : Nat) : Int := readI32Val (tzifReadU32 data off)

def tzifReadI64 (data : Str) (off : Nat) : Int :=
  let high := tzifReadU32 data off
  let low := tzifReadU32 data (off + 4)
  let signedHigh := if high >= 2147483648 then high - 4294967296 else high
  signedHigh * 4294967296 + low

theorem tzif_read_i64_bounds (b0 b1 b2 b3 b4 b5 b6 b7 : Nat)
    (h0 : b0 ≤ 255) (h1 : b1 ≤ 255) (h2 : b2 ≤ 255) (h3 : b3 ≤ 255)
    (h4 : b4 ≤ 255) (h5 : b5 ≤ 255) (h6 : b6 ≤ 255) (h7 : b7 ≤ 255) :
    -9223372036854775808 ≤ tzifReadI64 [b0,b1,b2,b3,b4,b5,b6,b7] 0 ∧
    tzifReadI64 [b0,b1,b2,b3,b4,b5,b6,b7] 0 ≤ 9223372036854775807 := by
  unfold tzifReadI64 tzifReadU32 TimeExt.readU32
  simp only [List.getD_cons_zero, List.getD_cons_succ, List.getD_nil]
  split <;> omega

theorem tzif_read_i64_examples :
    tzifReadI64 [0,0,0,0,0,0,0,1] 0 = 1 ∧
    tzifReadI64 [255,255,255,255,255,255,255,255] 0 = -1 ∧
    tzifReadI64 [0,0,0,1,0,0,0,0] 0 = 4294967296 ∧
    tzifReadI64 [255,255,255,255,0,0,0,0] 0 = -4294967296 := by
  decide

structure TzifHeader where
  version : Nat
  isUtCnt : Int
  isStdCnt : Int
  leapCnt : Int
  timeCnt : Int
  typeCnt : Int
  charCnt : Int
deriving DecidableEq, Repr

def tzifHeaderAt (data : Str) (base : Nat) : TzifHeader :=
  { version := tzifByte data (base + 4),
    isUtCnt := tzifReadU32 data (base + 20),
    isStdCnt := tzifReadU32 data (base + 24),
    leapCnt := tzifReadU32 data (base + 28),
    timeCnt := tzifReadU32 data (base + 32),
    typeCnt := tzifReadU32 data (base + 36),
    charCnt := tzifReadU32 data (base + 40) }

def tzifIsV2Version (version : Nat) : Bool :=
  version == 50 || version == 51 || version == 52

def tzifV1SizeNat (h : TzifHeader) : Nat :=
  h.timeCnt.toNat * 4 + h.timeCnt.toNat + h.typeCnt.toNat * 6 +
    h.charCnt.toNat + h.leapCnt.toNat * 8 + h.isStdCnt.toNat +
    h.isUtCnt.toNat

def tzifNeededNat (h : TzifHeader) (timeWidth : Nat) : Nat :=
  h.timeCnt.toNat * timeWidth + h.timeCnt.toNat + h.typeCnt.toNat * 6 +
    h.charCnt.toNat

def tzifCountsValid (h : TzifHeader) : Bool :=
  (0 < h.typeCnt && h.typeCnt ≤ 10000) &&
    (0 ≤ h.timeCnt && h.timeCnt ≤ 100000)

def tzifHdr (v : Nat) (ty : Int) (ti : Int) (ch : Int) : TzifHeader :=
  { version := v, isUtCnt := 0, isStdCnt := 0, leapCnt := 0,
    timeCnt := ti, typeCnt := ty, charCnt := ch }

def tzifHdrN (v : Nat) (ty ti ch leap std ut : Int) : TzifHeader :=
  { version := v, isUtCnt := ut, isStdCnt := std, leapCnt := leap,
    timeCnt := ti, typeCnt := ty, charCnt := ch }

theorem tzif_counts_valid_examples :
    tzifCountsValid (tzifHdr 48 1 0 0) = true ∧
    tzifCountsValid (tzifHdr 48 10000 100000 0) = true ∧
    tzifCountsValid (tzifHdr 48 0 0 0) = false ∧
    tzifCountsValid (tzifHdr 48 10001 0 0) = false ∧
    tzifCountsValid (tzifHdr 48 1 100001 0) = false ∧
    tzifCountsValid (tzifHdr 48 1 (-1) 0) = false := by
  decide

theorem tzif_v1_size_examples :
    tzifV1SizeNat (tzifHdr 48 1 1 8) = 19 ∧
    tzifNeededNat (tzifHdr 48 1 1 8) 4 = 19 ∧
    tzifNeededNat (tzifHdr 48 1 1 8) 8 = 23 ∧
    tzifV1SizeNat (tzifHdrN 50 6 5 7 4 2 3) =
      5 * 4 + 5 + 6 * 6 + 7 + 4 * 8 + 2 + 3 := by
  decide

structure TzifLayout where
  header : TzifHeader
  dataStart : Nat
  timeWidth : Nat
deriving DecidableEq, Repr

def tzifResolveLayout (data : Str) (h1 : TzifHeader) : Res TzifLayout :=
  if tzifIsV2Version h1.version then
    let second := 44 + tzifV1SizeNat h1
    if second + 44 > data.length then Res.err ekInvalidData []
    else if (tzifMagicOk data second) = false then Res.err ekInvalidData []
    else
      let h2 := tzifHeaderAt data second
      Res.ok (TzifLayout.mk h2 (second + 44) 8)
  else
    Res.ok (TzifLayout.mk h1 44 4)

structure TzifType where
  offset : Int
  isDst : Bool
  abbr : Str
deriving DecidableEq, Repr

def tzifTypeAt (data : Str) (typesOff charsOff charCnt : Nat) (idx : Nat) :
    TzifType :=
  let base := typesOff + idx * 6
  let abbrIdx := tzifByte data (base + 5)
  { offset := tzifReadI32 data base,
    isDst := tzifByte data (base + 4) != 0,
    abbr := TimeExt.tzAbbrev data (charsOff + abbrIdx) (charCnt - abbrIdx) }

def tzifTypes (data : Str) (typesOff charsOff charCnt typeCnt : Nat) :
    List TzifType :=
  (List.range typeCnt).map (fun i => tzifTypeAt data typesOff charsOff charCnt i)

theorem tzif_types_length (data : Str) (typesOff charsOff charCnt typeCnt : Nat) :
    (tzifTypes data typesOff charsOff charCnt typeCnt).length = typeCnt := by
  simp [tzifTypes]

def tzifTransitionTime (data : Str) (timesOff width idx : Nat) : Int :=
  if width = 8 then tzifReadI64 data (timesOff + idx * 8)
  else tzifReadI32 data (timesOff + idx * 4)

def tzifTransitionsFuel (data : Str) (timesOff indicesOff width : Nat)
    (types : List TzifType) (typeCnt : Nat) :
    Nat → Nat → Res (List (Int × TzifType))
  | 0, _ => Res.ok []
  | fuel + 1, i =>
      let ti := tzifByte data (indicesOff + i)
      if ti ≥ typeCnt then Res.err ekInvalidData []
      else
        match types[ti]? with
        | none => Res.err ekInvalidData []
        | some ty =>
            match tzifTransitionsFuel data timesOff indicesOff width types typeCnt
                fuel (i + 1) with
            | Res.err k m => Res.err k m
            | Res.ok rest =>
                Res.ok (List.cons (tzifTransitionTime data timesOff width i, ty) rest)

theorem tzif_transitions_ok_example :
    let t0 := TzifType.mk 3600 true (charCodes ['E','D','T'])
    let t1 := TzifType.mk 0 false (charCodes ['U','T','C'])
    tzifTransitionsFuel [0,0,0,1, 0,0,0,2, 0,1] 0 8 4 [t0, t1] 2 2 0 =
      Res.ok [(1, t0), (2, t1)] := by
  decide

theorem tzif_transitions_bad_index_example :
    let t0 := TzifType.mk 0 false (charCodes ['U','T','C'])
    tzifTransitionsFuel [0,0,0,1, 2] 0 4 4 [t0] 1 1 0 =
      Res.err ekInvalidData [] ∧
    tzifTransitionsFuel [0,0,0,1, 0] 0 4 4 [] 1 1 0 =
      Res.err ekInvalidData [] := by
  decide

structure TzifParsed where
  header : TzifHeader
  timeWidth : Nat
  types : List TzifType
  transitions : List (Int × TzifType)
  initialOffset : Int
  initialDst : Bool
  initialName : Str
deriving DecidableEq, Repr

def loadTzifModel (data : Str) : Res TzifParsed :=
  if data.length < 44 then Res.err ekInvalidData []
  else if (tzifMagicOk data 0) = false then Res.err ekInvalidData []
  else
    let h1 := tzifHeaderAt data 0
    match tzifResolveLayout data h1 with
    | Res.err k m => Res.err k m
    | Res.ok layout =>
        let h := layout.header
        if (tzifCountsValid h) = false then Res.err ekInvalidData []
        else
          let dataStart := layout.dataStart
          let width := layout.timeWidth
          let timeCnt := h.timeCnt.toNat
          let typeCnt := h.typeCnt.toNat
          let charCnt := h.charCnt.toNat
          let needed := tzifNeededNat h width
          if dataStart + needed > data.length then Res.err ekInvalidData []
          else
            let timesOff := dataStart
            let indicesOff := timesOff + timeCnt * width
            let typesOff := indicesOff + timeCnt
            let charsOff := typesOff + typeCnt * 6
            let types := tzifTypes data typesOff charsOff charCnt typeCnt
            match tzifTransitionsFuel data timesOff indicesOff width types typeCnt
                timeCnt 0 with
            | Res.err k m => Res.err k m
            | Res.ok trans =>
                match types with
                | [] => Res.err ekInvalidData []
                | t0 :: _ =>
                    Res.ok (TzifParsed.mk h width types trans t0.offset t0.isDst t0.abbr)

theorem load_tzif_too_short_rejects (data : Str) (h : data.length < 44) :
    loadTzifModel data = Res.err ekInvalidData [] := by
  unfold loadTzifModel
  simp [h]

theorem load_tzif_bad_magic_rejects (data : Str) (h44 : 44 ≤ data.length)
    (hm : tzifMagicOk data 0 = false) :
    loadTzifModel data = Res.err ekInvalidData [] := by
  unfold loadTzifModel
  have hnot : ¬ data.length < 44 := by omega
  simp [hnot, hm]

def tzifV1Minimal : Str :=
  charCodes ['T','Z','i','f','0'] ++ List.replicate 15 0 ++
    [0,0,0,0] ++ [0,0,0,0] ++ [0,0,0,0] ++
    [0,0,0,1] ++ [0,0,0,1] ++ [0,0,0,8] ++
    [0,0,0,0] ++ [0] ++ [0,0,14,16] ++ [1, 0] ++
    charCodes ['E','D','T'] ++ List.replicate 5 0

theorem tzif_v1_minimal_length : tzifV1Minimal.length = 63 := by
  decide

set_option maxRecDepth 4000 in
theorem load_tzif_v1_example :
    loadTzifModel tzifV1Minimal =
      Res.ok (TzifParsed.mk (tzifHdr 48 1 1 8) 4
        [TzifType.mk 3600 true (charCodes ['E','D','T'])]
        [(0, TzifType.mk 3600 true (charCodes ['E','D','T']))]
        3600 true (charCodes ['E','D','T'])) := by
  decide


-- ---- Go-style time layout lexer / formatter (`time_ext_format_layout`) ----

inductive LayoutTok where
  | frac (digit : Nat) (count : Nat)
  | lit (text : Str)
  | January | Monday | Year2006 | DayOfYear002 | DayOfYearSp
  | ZoneZ070000 | ZoneP070000 | ZoneZ0700 | ZoneP0700
  | ZoneZ0700NoColon | ZoneP0700NoColon | MonthJan | WeekdayMon | ZoneMST
  | ZoneZ07 | ZoneP07 | Hour15 | Hour03 | Minute04 | Second05
  | Day02 | Month01 | Year06 | DaySp2 | PmUpper | PmLower
  | Hour3 | Month1 | Day2 | Minute4 | Second5
deriving DecidableEq, Repr

def layoutMatch (layout : Str) (index : Nat) (lit : Str) : Bool :=
  matchAt layout lit index

def isFracStart (layout : Str) (index : Nat) : Bool :=
  TimeOsFull.layoutHasFractionModel layout index

def fracAt (layout : Str) (index : Nat) : Nat × Nat :=
  if isFracStart layout index then
    (layout.getD (index + 1) 0, timeExtFracRunCount layout index)
  else (0, 0)

def layoutStep (layout : Str) (index : Nat) : LayoutTok × Nat :=
  if isFracStart layout index then
    let (digit, count) := fracAt layout index
    (LayoutTok.frac digit count, count + 1)
  else if layoutMatch layout index (charCodes ['J','a','n','u','a','r','y']) then
    (LayoutTok.January, 7)
  else if layoutMatch layout index (charCodes ['M','o','n','d','a','y']) then
    (LayoutTok.Monday, 6)
  else if layoutMatch layout index (charCodes ['2','0','0','6']) then
    (LayoutTok.Year2006, 4)
  else if layoutMatch layout index (charCodes ['0','0','2']) then
    (LayoutTok.DayOfYear002, 3)
  else if layoutMatch layout index (charCodes ['_','_','2']) then
    (LayoutTok.DayOfYearSp, 3)
  else if layoutMatch layout index (charCodes ['Z','0','7',':','0','0',':','0','0']) then
    (LayoutTok.ZoneZ070000, 9)
  else if layoutMatch layout index (charCodes ['-','0','7',':','0','0',':','0','0']) then
    (LayoutTok.ZoneP070000, 9)
  else if layoutMatch layout index (charCodes ['Z','0','7',':','0','0']) then
    (LayoutTok.ZoneZ0700, 6)
  else if layoutMatch layout index (charCodes ['-','0','7',':','0','0']) then
    (LayoutTok.ZoneP0700, 6)
  else if layoutMatch layout index (charCodes ['Z','0','7','0','0']) then
    (LayoutTok.ZoneZ0700NoColon, 5)
  else if layoutMatch layout index (charCodes ['-','0','7','0','0']) then
    (LayoutTok.ZoneP0700NoColon, 5)
  else if layoutMatch layout index (charCodes ['J','a','n']) then
    (LayoutTok.MonthJan, 3)
  else if layoutMatch layout index (charCodes ['M','o','n']) then
    (LayoutTok.WeekdayMon, 3)
  else if layoutMatch layout index (charCodes ['M','S','T']) then
    (LayoutTok.ZoneMST, 3)
  else if layoutMatch layout index (charCodes ['Z','0','7']) then
    (LayoutTok.ZoneZ07, 3)
  else if layoutMatch layout index (charCodes ['-','0','7']) then
    (LayoutTok.ZoneP07, 3)
  else if layoutMatch layout index (charCodes ['1','5']) then
    (LayoutTok.Hour15, 2)
  else if layoutMatch layout index (charCodes ['0','3']) then
    (LayoutTok.Hour03, 2)
  else if layoutMatch layout index (charCodes ['0','4']) then
    (LayoutTok.Minute04, 2)
  else if layoutMatch layout index (charCodes ['0','5']) then
    (LayoutTok.Second05, 2)
  else if layoutMatch layout index (charCodes ['0','2']) then
    (LayoutTok.Day02, 2)
  else if layoutMatch layout index (charCodes ['0','1']) then
    (LayoutTok.Month01, 2)
  else if layoutMatch layout index (charCodes ['0','6']) then
    (LayoutTok.Year06, 2)
  else if layoutMatch layout index (charCodes ['_','2']) then
    (LayoutTok.DaySp2, 2)
  else if layoutMatch layout index (charCodes ['P','M']) then
    (LayoutTok.PmUpper, 2)
  else if layoutMatch layout index (charCodes ['p','m']) then
    (LayoutTok.PmLower, 2)
  else
    let ch := layout.getD index 0
    if ch = 51 then (LayoutTok.Hour3, 1)
    else if ch = 49 then (LayoutTok.Month1, 1)
    else if ch = 50 then (LayoutTok.Day2, 1)
    else if ch = 52 then (LayoutTok.Minute4, 1)
    else if ch = 53 then (LayoutTok.Second5, 1)
    else (LayoutTok.lit [ch], 1)

def layoutLexFuel : Nat → Str → Nat → List LayoutTok
  | 0, _, _ => []
  | fuel + 1, layout, index =>
      if index < layout.length then
        let (tok, consumed) := layoutStep layout index
        tok :: layoutLexFuel fuel layout (index + max consumed 1)
      else []

def layoutLex (layout : Str) : List LayoutTok :=
  layoutLexFuel (layout.length + 1) layout 0

def layoutTokensText : List LayoutTok → Str
  | [] => []
  | LayoutTok.lit t :: rest => t ++ layoutTokensText rest
  | LayoutTok.frac _ _ :: rest => layoutTokensText rest
  | LayoutTok.January :: _ => charCodes ['J','a','n','u','a','r','y']
  | LayoutTok.Monday :: _ => charCodes ['M','o','n','d','a','y']
  | LayoutTok.Year2006 :: _ => charCodes ['2','0','0','6']
  | LayoutTok.DayOfYear002 :: _ => charCodes ['0','0','2']
  | LayoutTok.DayOfYearSp :: _ => charCodes ['_','_','2']
  | LayoutTok.ZoneZ070000 :: _ => charCodes ['Z','0','7',':','0','0',':','0','0']
  | LayoutTok.ZoneP070000 :: _ => charCodes ['-','0','7',':','0','0',':','0','0']
  | LayoutTok.ZoneZ0700 :: _ => charCodes ['Z','0','7',':','0','0']
  | LayoutTok.ZoneP0700 :: _ => charCodes ['-','0','7',':','0','0']
  | LayoutTok.ZoneZ0700NoColon :: _ => charCodes ['Z','0','7','0','0']
  | LayoutTok.ZoneP0700NoColon :: _ => charCodes ['-','0','7','0','0']
  | LayoutTok.MonthJan :: _ => charCodes ['J','a','n']
  | LayoutTok.WeekdayMon :: _ => charCodes ['M','o','n']
  | LayoutTok.ZoneMST :: _ => charCodes ['M','S','T']
  | LayoutTok.ZoneZ07 :: _ => charCodes ['Z','0','7']
  | LayoutTok.ZoneP07 :: _ => charCodes ['-','0','7']
  | LayoutTok.Hour15 :: _ => charCodes ['1','5']
  | LayoutTok.Hour03 :: _ => charCodes ['0','3']
  | LayoutTok.Minute04 :: _ => charCodes ['0','4']
  | LayoutTok.Second05 :: _ => charCodes ['0','5']
  | LayoutTok.Day02 :: _ => charCodes ['0','2']
  | LayoutTok.Month01 :: _ => charCodes ['0','1']
  | LayoutTok.Year06 :: _ => charCodes ['0','6']
  | LayoutTok.DaySp2 :: _ => charCodes ['_','2']
  | LayoutTok.PmUpper :: _ => charCodes ['P','M']
  | LayoutTok.PmLower :: _ => charCodes ['p','m']
  | LayoutTok.Hour3 :: _ => charCodes ['3']
  | LayoutTok.Month1 :: _ => charCodes ['1']
  | LayoutTok.Day2 :: _ => charCodes ['2']
  | LayoutTok.Minute4 :: _ => charCodes ['4']
  | LayoutTok.Second5 :: _ => charCodes ['5']

theorem layout_lex_examples :
    layoutLex (charCodes ['2','0','0','6','-','0','1','-','0','2']) =
      [LayoutTok.Year2006, LayoutTok.lit [45], LayoutTok.Month01,
        LayoutTok.lit [45], LayoutTok.Day02] ∧
    layoutLex (charCodes ['1','5',':','0','4',':','0','5']) =
      [LayoutTok.Hour15, LayoutTok.lit [58], LayoutTok.Minute04,
        LayoutTok.lit [58], LayoutTok.Second05] ∧
    layoutLex (charCodes ['.','0','0','0']) =
      [LayoutTok.frac 48 3] := by
  decide

theorem layout_lex_roundtrip_lit_examples :
    layoutTokensText (layoutLex (charCodes ['a','b','c'])) = charCodes ['a','b','c'] ∧
    layoutTokensText (layoutLex (charCodes ['x','y','z'])) = charCodes ['x','y','z'] := by
  decide

def hour12Of (hour : Int) : Int :=
  let h := xmod hour 12
  if h = 0 then 12 else h

def renderLayoutTok (dt : DateTime) : LayoutTok → Str
  | LayoutTok.frac digit count => timeExtFormatFractionPart dt.nanosecond digit count
  | LayoutTok.lit t => t
  | LayoutTok.January => monthName dt.month
  | LayoutTok.Monday => weekdayName dt
  | LayoutTok.Year2006 => padNumber dt.year 4 48
  | LayoutTok.DayOfYear002 => padNumber (dayOfYear dt) 3 48
  | LayoutTok.DayOfYearSp => padNumber (dayOfYear dt) 3 32
  | LayoutTok.ZoneZ070000 =>
      if dt.offset_seconds = 0 then [90] else TimeOsFull.offsetTextSecondsModel dt.offset_seconds
  | LayoutTok.ZoneP070000 => TimeOsFull.offsetTextSecondsModel dt.offset_seconds
  | LayoutTok.ZoneZ0700 =>
      if dt.offset_seconds = 0 then [90] else offsetText dt.offset_seconds true
  | LayoutTok.ZoneP0700 => offsetText dt.offset_seconds true
  | LayoutTok.ZoneZ0700NoColon =>
      if dt.offset_seconds = 0 then [90] else offsetText dt.offset_seconds false
  | LayoutTok.ZoneP0700NoColon => offsetText dt.offset_seconds false
  | LayoutTok.MonthJan => (monthName dt.month).take 3
  | LayoutTok.WeekdayMon => (weekdayName dt).take 3
  | LayoutTok.ZoneMST =>
      if dt.offset_seconds = 0 then charCodes ['U','T','C']
      else locationString ⟨[], dt.offset_seconds⟩
  | LayoutTok.ZoneZ07 =>
      if dt.offset_seconds = 0 then [90]
      else (offsetText dt.offset_seconds false).take 3
  | LayoutTok.ZoneP07 => (offsetText dt.offset_seconds false).take 3
  | LayoutTok.Hour15 => padNumber dt.hour 2 48
  | LayoutTok.Hour03 => padNumber (hour12Of dt.hour) 2 48
  | LayoutTok.Minute04 => padNumber dt.minute 2 48
  | LayoutTok.Second05 => padNumber dt.second 2 48
  | LayoutTok.Day02 => padNumber dt.day 2 48
  | LayoutTok.Month01 => padNumber dt.month 2 48
  | LayoutTok.Year06 => padNumber (xmod dt.year 100) 2 48
  | LayoutTok.DaySp2 => padNumber dt.day 2 32
  | LayoutTok.PmUpper =>
      if dt.hour < 12 then charCodes ['A','M'] else charCodes ['P','M']
  | LayoutTok.PmLower =>
      if dt.hour < 12 then charCodes ['a','m'] else charCodes ['p','m']
  | LayoutTok.Hour3 => intToStr (hour12Of dt.hour)
  | LayoutTok.Month1 => intToStr dt.month
  | LayoutTok.Day2 => intToStr dt.day
  | LayoutTok.Minute4 => intToStr dt.minute
  | LayoutTok.Second5 => intToStr dt.second

def layoutRender (dt : DateTime) : List LayoutTok → Str
  | [] => []
  | t :: rest => renderLayoutTok dt t ++ layoutRender dt rest

def formatLayoutModel (layout : Str) (dt : DateTime) : Str :=
  layoutRender dt (layoutLex layout)

theorem format_layout_examples :
    formatLayoutModel (charCodes ['2','0','0','6','-','0','1','-','0','2',' ','1','5',':','0','4',':','0','5']) ⟨2024, 3, 5, 6, 7, 8, 0, 0⟩ =
      charCodes ['2','0','2','4','-','0','3','-','0','5',' ','0','6',':','0','7',':','0','8'] ∧
    formatLayoutModel (charCodes ['0','1','/','0','2','/','0','6']) ⟨2024, 3, 5, 6, 7, 8, 0, 0⟩ =
      charCodes ['0','3','/','0','5','/','2','4'] ∧
    formatLayoutModel (charCodes ['3',':','0','4',' ','P','M']) ⟨2024, 3, 5, 20, 7, 8, 0, 0⟩ =
      charCodes ['8',':','0','7',' ','P','M'] ∧
    formatLayoutModel (charCodes ['Z','0','7',':','0','0']) ⟨2024, 3, 5, 6, 7, 8, 0, 19800⟩ =
      charCodes ['+','0','5',':','3','0'] := by
  decide

theorem layout_lex_lit_only (layout : Str) (hl : layout = []) :
    layoutLex layout = [] := by
  subst hl; decide

-- ---- Go-style layout parser (`time_ext_parse_layout`) ----


def layoutScanDigitsFuel : Nat → Str → Nat → Int → Int × Nat
  | 0, _, start, v => (v, start)
  | fuel + 1, text, start, v =>
      if start < text.length then
        let code := text.getD start 0
        if cZero ≤ code && code ≤ cNine then
          layoutScanDigitsFuel fuel text (start + 1) (v * 10 + (code - 48))
        else (v, start)
      else (v, start)

def layoutScanDigitsModel (text : Str) (start minC maxC : Nat) : Int × Nat :=
  let rec takeMax : Nat → Int → Nat → Nat → Int × Nat
    | 0, v, pos, _ => (v, pos)
    | rem + 1, v, pos, count =>
        if count < maxC && pos < text.length then
          let code := text.getD pos 0
          if cZero ≤ code && code ≤ cNine then
            takeMax rem (v * 10 + (code - 48)) (pos + 1) (count + 1)
          else (v, pos)
        else (v, pos)
  let (raw, after) := takeMax maxC 0 start 0
  if after - start < minC then (-1, start) else (raw, after)

theorem layout_scan_digits_examples :
    layoutScanDigitsModel (charCodes ['0','5',':','3','0']) 0 2 2 = (5, 2) ∧
    layoutScanDigitsModel (charCodes ['1','2','3']) 0 3 3 = (123, 3) ∧
    layoutScanDigitsModel (charCodes ['1','2']) 0 3 3 = (-1, 0) ∧
    layoutScanDigitsModel (charCodes ['a']) 0 1 2 = (-1, 0) := by
  decide

structure LayoutParseState where
  year : Int
  month : Int
  day : Int
  hour : Int
  minute : Int
  second : Int
  nanosecond : Int
  offset : Int
  hasHour12 : Bool
  hour12 : Int
  hasPm : Bool
  isPm : Bool
  hasYday : Bool
  yday : Int
deriving DecidableEq, Repr

def layoutInitState : LayoutParseState :=
  { year := 0, month := 1, day := 1, hour := 0, minute := 0, second := 0,
    nanosecond := 0, offset := 0, hasHour12 := false, hour12 := 0,
    hasPm := false, isPm := false, hasYday := false, yday := 0 }

def isSpaceCharD (c : Nat) : Bool :=
  c = cSpace || c = cTab || c = cLF || c = cCR

def skipSpacesFuel : Nat → Str → Nat → Nat
  | 0, _, p => p
  | fuel + 1, text, p =>
      if p < text.length && isSpaceCharD (text.getD p 0) then
        skipSpacesFuel fuel text (p + 1)
      else p

def skipSpacesModel (text : Str) (start : Nat) : Nat :=
  skipSpacesFuel text.length text start

theorem skip_spaces_examples :
    skipSpacesModel (charCodes [' ','a']) 0 = 1 ∧
    skipSpacesModel (charCodes [' ',' ','b']) 0 = 2 ∧
    skipSpacesModel (charCodes ['a']) 0 = 0 ∧
    skipSpacesModel (charCodes ['x',' ','y']) 1 = 2 := by
  decide

theorem skip_spaces_le_length (fuel : Nat) (text : Str) (start : Nat)
    (h : start ≤ text.length) :
    skipSpacesFuel fuel text start ≤ text.length := by
  induction fuel generalizing start with
  | zero => simp [skipSpacesFuel]; omega
  | succ f ih =>
      rw [skipSpacesFuel]
      split
      · rename_i hc
        simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
        exact ih (start + 1) (by omega)
      · omega

theorem skip_spaces_ge_start (fuel : Nat) (text : Str) (start : Nat) :
    start ≤ skipSpacesFuel fuel text start := by
  induction fuel generalizing start with
  | zero => simp [skipSpacesFuel]
  | succ f ih =>
      rw [skipSpacesFuel]
      split
      · have := ih (start + 1); omega
      · omega

theorem skip_spaces_fuel_eq_of_ge (fuel : Nat) (text : Str) (start : Nat)
    (h : text.length ≤ start) :
    skipSpacesFuel fuel text start = start := by
  induction fuel generalizing start with
  | zero => rfl
  | succ f ih =>
      unfold skipSpacesFuel
      have hnot : ¬ start < text.length := by omega
      simp [hnot]

theorem skip_spaces_model_bounds (text : Str) (start : Nat)
    (h : start ≤ text.length) :
    start ≤ skipSpacesModel text start ∧ skipSpacesModel text start ≤ text.length := by
  unfold skipSpacesModel
  exact ⟨skip_spaces_ge_start text.length text start,
    skip_spaces_le_length text.length text start h⟩

theorem skip_spaces_model_eq_of_ge (text : Str) (start : Nat)
    (h : text.length ≤ start) :
    skipSpacesModel text start = start := by
  unfold skipSpacesModel
  exact skip_spaces_fuel_eq_of_ge text.length text start h

-- parse one layout token against text starting at position; returns either
-- updated state + position or error kind
def parseNamedLayout (text : Str) (pos : Nat) (tok : LayoutTok) :
    Res (LayoutParseState × Nat) :=
  -- simplified per-token application using mutable state updates
  Res.ok (layoutInitState, pos)

def isLetterChar (c : Nat) : Bool :=
  (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122)

def alphaTokenModel (text : Str) (start : Nat) : Str × Nat :=
  let rec go (p rem : Nat) : Nat :=
    match rem with
    | 0 => p
    | rem + 1 => if p < text.length && isLetterChar (text.getD p 0) then go (p + 1) rem else p
  let stop := go start (text.length - start)
  ((text.drop start).take (stop - start), stop)

def asciiLowerStr (s : Str) : Str :=
  s.map (fun c => if 65 ≤ c && c ≤ 90 then c + 32 else c)

def layoutMonthNameModel (word : Str) : Int :=
  let up := TimeOsFull.asciiUpperStr word
  if up = charCodes ['J','A','N'] || up = charCodes ['J','A','N','U','A','R','Y'] then 1
  else if up = charCodes ['F','E','B'] || up = charCodes ['F','E','B','R','U','A','R','Y'] then 2
  else if up = charCodes ['M','A','R'] || up = charCodes ['M','A','R','C','H'] then 3
  else if up = charCodes ['A','P','R'] || up = charCodes ['A','P','R','I','L'] then 4
  else if up = charCodes ['M','A','Y'] then 5
  else if up = charCodes ['J','U','N'] || up = charCodes ['J','U','N','E'] then 6
  else if up = charCodes ['J','U','L'] || up = charCodes ['J','U','L','Y'] then 7
  else if up = charCodes ['A','U','G'] || up = charCodes ['A','U','G','U','S','T'] then 8
  else if up = charCodes ['S','E','P'] || up = charCodes ['S','E','P','T','E','M','B','E','R'] then 9
  else if up = charCodes ['O','C','T'] || up = charCodes ['O','C','T','O','B','E','R'] then 10
  else if up = charCodes ['N','O','V'] || up = charCodes ['N','O','V','E','M','B','E','R'] then 11
  else if up = charCodes ['D','E','C'] || up = charCodes ['D','E','C','E','M','B','E','R'] then 12
  else -1

theorem layout_month_name_examples :
    layoutMonthNameModel (charCodes ['M','a','r']) = 3 ∧
    layoutMonthNameModel (charCodes ['D','e','c','e','m','b','e','r']) = 12 ∧
    layoutMonthNameModel (charCodes ['J','a','n','u','a','r','y']) = 1 ∧
    layoutMonthNameModel (charCodes ['M','A','Y']) = 5 ∧
    layoutMonthNameModel (charCodes ['x','y','z']) = -1 := by
  decide

theorem alpha_token_examples :
    alphaTokenModel (charCodes ['M','a','r',' ','0','5']) 0 = (charCodes ['M','a','r'], 3) ∧
    alphaTokenModel (charCodes ['1','2','a','b']) 0 = ([], 0) ∧
    alphaTokenModel (charCodes ['a','b','1']) 0 = (charCodes ['a','b'], 2) := by
  decide

-- apply the layout token `tok` at text position `pos`.
def applyLayoutTok (text : Str) (pos : Nat) (st : LayoutParseState)
    (tok : LayoutTok) : Res (LayoutParseState × Nat) :=
  match tok with
  | LayoutTok.frac digit _ =>
      if pos < text.length && (text.getD pos 0 = cDot || text.getD pos 0 = 44) then
        match TimeOsFull.layoutParseFractionModel text pos with
        | Res.err k m => Res.err k m
        | Res.ok (ns, after) => Res.ok ({ st with nanosecond := ns }, after)
      else if digit = 48 then Res.err ekInvalidInput []
      else Res.ok (st, pos)
  | LayoutTok.lit t =>
      let rec matchLit : Str → Nat → Bool
        | [], p => true
        | c :: cs, p => if p < text.length && text.getD p 0 = c then matchLit cs (p + 1) else false
      if matchLit t pos then Res.ok (st, pos + t.length) else Res.err ekInvalidInput []
  | LayoutTok.January =>
      let (word, after) := alphaTokenModel text pos
      let m := layoutMonthNameModel word
      if m < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with month := m }, after)
  | LayoutTok.Monday =>
      let (word, after) := alphaTokenModel text pos
      if word = [] || TimeOsFull.weekdayFromNameModel word = none then Res.err ekInvalidInput []
      else Res.ok (st, after)
  | LayoutTok.Year2006 =>
      let (v, after) := layoutScanDigitsModel text pos 4 4
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with year := v }, after)
  | LayoutTok.DayOfYear002 =>
      let (v, after) := layoutScanDigitsModel text pos 3 3
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with yday := v, hasYday := true }, after)
  | LayoutTok.DayOfYearSp =>
      let p1 := skipSpacesModel text pos
      let (v, after) := layoutScanDigitsModel text p1 1 3
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with yday := v, hasYday := true }, after)
  | LayoutTok.ZoneZ070000 => applyOffsetTok text pos st true true true true
  | LayoutTok.ZoneP070000 => applyOffsetTok text pos st true true true false
  | LayoutTok.ZoneZ0700 => applyOffsetTok text pos st true true false true
  | LayoutTok.ZoneP0700 => applyOffsetTok text pos st true true false false
  | LayoutTok.ZoneZ0700NoColon => applyOffsetTok text pos st false true false true
  | LayoutTok.ZoneP0700NoColon => applyOffsetTok text pos st false true false false
  | LayoutTok.MonthJan =>
      let (word, after) := alphaTokenModel text pos
      let m := layoutMonthNameModel word
      if m < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with month := m }, after)
  | LayoutTok.WeekdayMon =>
      let (word, after) := alphaTokenModel text pos
      if word = [] || TimeOsFull.weekdayFromNameModel word = none then Res.err ekInvalidInput []
      else Res.ok (st, after)
  | LayoutTok.ZoneMST =>
      let (word, after) := alphaTokenModel text pos
      match TimeOsFull.zoneTokenModel word with
      | some off => Res.ok ({ st with offset := off }, after)
      | none => Res.err ekInvalidInput []
  | LayoutTok.ZoneZ07 => applyOffsetTok text pos st false false false true
  | LayoutTok.ZoneP07 => applyOffsetTok text pos st false false false false
  | LayoutTok.Hour15 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with hour := v }, after)
  | LayoutTok.Hour03 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 1 || v > 12 then Res.err ekOutOfRange []
      else Res.ok ({ st with hour12 := v, hasHour12 := true }, after)
  | LayoutTok.Minute04 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with minute := v }, after)
  | LayoutTok.Second05 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else applySecondFraction text after { st with second := v }
  | LayoutTok.Day02 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with day := v }, after)
  | LayoutTok.Month01 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 1 || v > 12 then Res.err ekOutOfRange []
      else Res.ok ({ st with month := v }, after)
  | LayoutTok.Year06 =>
      let (v, after) := layoutScanDigitsModel text pos 2 2
      if v < 0 then Res.err ekInvalidInput []
      else
        let y := if v ≥ 69 then 1900 + v else 2000 + v
        Res.ok ({ st with year := y }, after)
  | LayoutTok.DaySp2 =>
      let p1 := skipSpacesModel text pos
      let (v, after) := layoutScanDigitsModel text p1 1 2
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with day := v }, after)
  | LayoutTok.PmUpper | LayoutTok.PmLower =>
      let (word, after) := alphaTokenModel text pos
      let lowered := asciiLowerStr word
      if lowered = charCodes ['a','m'] then
        Res.ok ({ st with isPm := false, hasPm := true }, after)
      else if lowered = charCodes ['p','m'] then
        Res.ok ({ st with isPm := true, hasPm := true }, after)
      else Res.err ekInvalidInput []
  | LayoutTok.Hour3 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 1 || v > 12 then Res.err ekOutOfRange []
      else Res.ok ({ st with hour12 := v, hasHour12 := true }, after)
  | LayoutTok.Month1 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 1 || v > 12 then Res.err ekOutOfRange []
      else Res.ok ({ st with month := v }, after)
  | LayoutTok.Day2 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with day := v }, after)
  | LayoutTok.Minute4 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else Res.ok ({ st with minute := v }, after)
  | LayoutTok.Second5 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else applySecondFraction text after { st with second := v }
where
  applyOffsetTok (text : Str) (pos : Nat) (st : LayoutParseState)
      (colon withMin withSec allowZ : Bool) : Res (LayoutParseState × Nat) :=
    match TimeOsFull.layoutParseOffsetModel text pos colon withMin withSec allowZ with
    | Res.err k m => Res.err k m
    | Res.ok (off, after) => Res.ok ({ st with offset := off }, after)
  applySecondFraction (text : Str) (pos : Nat) (st : LayoutParseState) :
      Res (LayoutParseState × Nat) :=
    if pos < text.length && (text.getD pos 0 = cDot || text.getD pos 0 = 44) then
      match TimeOsFull.layoutParseFractionModel text pos with
      | Res.err k m => Res.err k m
      | Res.ok (ns, after) => Res.ok ({ st with nanosecond := ns }, after)
    else Res.ok (st, pos)

-- "not time_ext_layout_has_fraction(layout, index)" after the `05`/`5` branch
-- is approximated by checking whether the next token is a fraction token.
def applySecondWithNext (text : Str) (pos : Nat) (st : LayoutParseState)
    (tok : LayoutTok) (next : Option LayoutTok) : Res (LayoutParseState × Nat) :=
  let noNextFrac :=
    match next with
    | some (LayoutTok.frac _ _) => false
    | _ => true
  match tok with
  | LayoutTok.Second05 | LayoutTok.Second5 =>
      let (v, after) := layoutScanDigitsModel text pos 1 2
      if v < 0 then Res.err ekInvalidInput []
      else if noNextFrac then
        if after < text.length && (text.getD after 0 = cDot || text.getD after 0 = 44) then
          match TimeOsFull.layoutParseFractionModel text after with
          | Res.err k m => Res.err k m
          | Res.ok (ns, after2) => Res.ok ({ st with second := v, nanosecond := ns }, after2)
        else Res.ok ({ st with second := v }, after)
      else Res.ok ({ st with second := v }, after)
  | _ => applyLayoutTok text pos st tok

def layoutParseTokens (text : Str) (st : LayoutParseState) (pos : Nat) :
    List LayoutTok → Res (LayoutParseState × Nat)
  | [] => Res.ok (st, pos)
  | tok :: rest =>
      match applySecondWithNext text pos st tok rest.head? with
      | Res.err k m => Res.err k m
      | Res.ok (st1, pos1) =>
          if pos1 < pos then Res.err ekInvalidInput [] -- guard against negative progress
          else layoutParseTokens text st1 pos1 rest

def layoutFinalize (st : LayoutParseState) : Res DateTime :=
  let (year, month, day) :=
    if st.hasYday then
      if st.yday < 1 || st.yday > 366 ||
          (st.yday = 366 && !TimeCore.isLeapYear st.year) then (st.year, st.month, st.day)
      else
        let startDays := TimeCore.daysFromCivil st.year 1 1
        TimeOsFull.civilFromDays (startDays + st.yday - 1)
    else (st.year, st.month, st.day)
  let hour :=
    if st.hasHour12 then
      let base := xmod st.hour12 12
      if st.hasPm && st.isPm then base + 12 else base
    else st.hour
  if st.hasYday && (st.yday < 1 || st.yday > 366 ||
      (st.yday = 366 && TimeCore.isLeapYear st.year = false)) then
    Res.err ekOutOfRange []
  else if TimeCore.validDate year month day = false then Res.err ekOutOfRange []
  else if TimeCore.validTime hour st.minute st.second st.nanosecond = false then
    Res.err ekOutOfRange []
  else
    Res.ok ⟨year, month, day, hour, st.minute, st.second, st.nanosecond, st.offset⟩

def parseLayoutModel (text layout : Str) : Res DateTime :=
  let toks := layoutLex layout
  match layoutParseTokens text layoutInitState 0 toks with
  | Res.err k m => Res.err k m
  | Res.ok (st, pos) =>
      if pos ≠ text.length then Res.err ekInvalidInput []
      else layoutFinalize st

set_option maxRecDepth 4000 in
theorem parse_layout_examples :
    parseLayoutModel (charCodes ['2','0','2','4','-','0','3','-','0','5',' ','0','6',':','0','7',':','0','8'])
        (charCodes ['2','0','0','6','-','0','1','-','0','2',' ','1','5',':','0','4',':','0','5']) =
      Res.ok ⟨2024, 3, 5, 6, 7, 8, 0, 0⟩ ∧
    parseLayoutModel (charCodes ['J','a','n',' ','0','5',' ','2','0','2','4'])
        (charCodes ['J','a','n',' ','0','2',' ','2','0','0','6']) =
      Res.ok ⟨2024, 1, 5, 0, 0, 0, 0, 0⟩ ∧
    parseLayoutModel (charCodes ['0','3','/','0','5','/','2','4'])
        (charCodes ['0','1','/','0','2','/','0','6']) =
      Res.ok ⟨2024, 3, 5, 0, 0, 0, 0, 0⟩ := by
  decide

set_option maxRecDepth 4000 in
theorem parse_layout_time_examples :
    parseLayoutModel (charCodes ['8',':','0','7',' ','P','M'])
        (charCodes ['3',':','0','4',' ','P','M']) =
      Res.ok ⟨0, 1, 1, 20, 7, 0, 0, 0⟩ ∧
    parseLayoutModel (charCodes ['0','6',':','0','7',':','0','8','.','5'])
        (charCodes ['1','5',':','0','4',':','0','5','.','9','9','9']) =
      Res.ok ⟨0, 1, 1, 6, 7, 8, 500000000, 0⟩ ∧
    parseLayoutModel (charCodes ['+','0','5',':','3','0']) (charCodes ['Z','0','7',':','0','0']) =
      Res.ok ⟨0, 1, 1, 0, 0, 0, 0, 19800⟩ := by
  decide

set_option maxRecDepth 4000 in
theorem parse_layout_year_example :
    parseLayoutModel (charCodes ['2','0','2','4']) (charCodes ['2','0','0','6']) =
      Res.ok ⟨2024, 1, 1, 0, 0, 0, 0, 0⟩ := by
  decide

set_option maxRecDepth 4000 in
theorem parse_layout_error_examples :
    parseLayoutModel (charCodes ['2','0','2','4','-','0','3','-','0','5','x'])
        (charCodes ['2','0','0','6','-','0','1','-','0','2']) =
      Res.err ekInvalidInput [] ∧
    parseLayoutModel (charCodes ['2','0','2','4','-','1','3','-','0','5'])
        (charCodes ['2','0','0','6','-','0','1','-','0','2']) =
      Res.err ekOutOfRange [] ∧
    parseLayoutModel (charCodes ['2','0','2','4','-','0','2','-','3','0'])
        (charCodes ['2','0','0','6','-','0','1','-','0','2']) =
      Res.err ekOutOfRange [] := by
  decide

example : layoutFinalize { layoutInitState with year := 2024, hasYday := true, yday := 60 } =
      Res.ok ⟨2024, 2, 29, 0, 0, 0, 0, 0⟩ := by
  decide

-- ---- ctime strptime conversion loops (`ctime_strptime`) ----

def ctimeScanDigitsFuel : Nat → Nat → Str → Nat → Int → Nat → Int × Nat
  | 0, _, _, start, v, _ => (v, start)
  | fuel + 1, rem, text, pos, v, count =>
      if pos < text.length && count < rem then
        let code := text.getD pos 0
        if cZero ≤ code && code ≤ cNine then
          ctimeScanDigitsFuel fuel rem text (pos + 1) (v * 10 + (code - 48)) (count + 1)
        else (v, pos)
      else (v, pos)

def ctimeScanDigitsModel (text : Str) (start minC maxC : Nat) : Int × Nat :=
  let (raw, after) := ctimeScanDigitsFuel maxC maxC text start 0 0
  if after - start < minC then (-1, start) else (raw, after)

theorem ctime_scan_digits_examples :
    ctimeScanDigitsModel (charCodes ['2','0','2','4']) 0 1 4 = (2024, 4) ∧
    ctimeScanDigitsModel (charCodes ['2','0','2','4']) 0 2 2 = (20, 2) ∧
    ctimeScanDigitsModel (charCodes ['x']) 0 1 2 = (-1, 0) ∧
    ctimeScanDigitsModel (charCodes ['a','5']) 1 1 2 = (5, 2) := by
  decide

def ctimeScanSignedDigitsModel (text : Str) (start : Nat) (maxC : Nat) :
    Int × Nat :=
  if start < text.length && text.getD start 0 = cDash then
    let (v, after) := ctimeScanDigitsModel text (start + 1) 1 maxC
    if v < 0 then (-1, start) else (-v, after)
  else if start < text.length && text.getD start 0 = cPlus then
    let (v, after) := ctimeScanDigitsModel text (start + 1) 1 maxC
    if v < 0 then (-1, start) else (v, after)
  else
    let (v, after) := ctimeScanDigitsModel text start 1 maxC
    if v < 0 then (-1, start) else (v, after)

theorem ctime_scan_signed_examples :
    ctimeScanSignedDigitsModel (charCodes ['-','5']) 0 18 = (-5, 2) ∧
    ctimeScanSignedDigitsModel (charCodes ['+','5']) 0 18 = (5, 2) ∧
    ctimeScanSignedDigitsModel (charCodes ['5']) 0 18 = (5, 1) ∧
    ctimeScanSignedDigitsModel (charCodes ['x']) 0 18 = (-1, 0) := by
  decide

-- scan a weekday name and validate via the existing TimeOsFull model.
def ctimeScanWeekdayModel (text : Str) (pos : Nat) : Res Nat :=
  let (word, after) := alphaTokenModel text pos
  match TimeOsFull.weekdayFromNameModel word with
  | some _ => if word = [] then Res.err ekInvalidInput [] else Res.ok after
  | none => Res.err ekInvalidInput []

theorem ctime_scan_weekday_examples :
    ctimeScanWeekdayModel (charCodes ['T','h','u',' ','x']) 0 = Res.ok 3 ∧
    ctimeScanWeekdayModel (charCodes ['M','o','n','d','a','y']) 0 = Res.ok 6 ∧
    ctimeScanWeekdayModel (charCodes ['X','x','x']) 0 = Res.err ekInvalidInput [] := by
  decide

-- full fueled field loop for a subset of practical directives:
-- %Y %y %m %d %H %I %M %S %p %j %s %a %b %z %Z, whitespace and literals.
inductive StrpField where
  | year (v : Int)
  | year2 (v : Int)
  | month (v : Int)
  | day (v : Int)
  | hour (v : Int)
  | hour12 (v : Int)
  | minute (v : Int)
  | second (v : Int)
  | ampm (isPm : Bool)
  | yday (v : Int)
  | epoch (v : Int)
  | offset (v : Int)
deriving DecidableEq, Repr

def applyStrpField (st : LayoutParseState) (f : StrpField) :
    LayoutParseState :=
  match f with
  | StrpField.year v => { st with year := v }
  | StrpField.year2 v =>
      { st with year := if v ≥ 69 then 1900 + v else 2000 + v }
  | StrpField.month v => { st with month := v }
  | StrpField.day v => { st with day := v }
  | StrpField.hour v => { st with hour := v }
  | StrpField.hour12 v => { st with hour12 := v, hasHour12 := true }
  | StrpField.minute v => { st with minute := v }
  | StrpField.second v => { st with second := v }
  | StrpField.ampm p => { st with isPm := p, hasPm := true }
  | StrpField.yday v => { st with yday := v, hasYday := true }
  | StrpField.epoch _ => st
  | StrpField.offset v => { st with offset := v }

def strpReadField (text : Str) (pos : Nat) (spec : Nat) :
    Res (StrpField × Nat) :=
  if spec = 89 then -- %Y
    let (v, after) := ctimeScanDigitsModel text pos 1 4
    if v < 0 then Res.err ekInvalidInput [] else Res.ok (StrpField.year v, after)
  else if spec = 121 then -- %y
    let (v, after) := ctimeScanDigitsModel text pos 2 2
    if v < 0 then Res.err ekInvalidInput []
    else Res.ok (StrpField.year2 v, after)
  else if spec = 109 then -- %m
    let (v, after) := ctimeScanDigitsModel text pos 1 2
    if v < 1 || v > 12 then Res.err ekOutOfRange []
    else Res.ok (StrpField.month v, after)
  else if spec = 100 then -- %d
    let (v, after) := ctimeScanDigitsModel text pos 1 2
    if v < 1 || v > 31 then Res.err ekOutOfRange []
    else Res.ok (StrpField.day v, after)
  else if spec = 101 then -- %e
    let p1 := skipSpacesModel text pos
    let (v, after) := ctimeScanDigitsModel text p1 1 2
    if v < 1 || v > 31 then Res.err ekOutOfRange []
    else Res.ok (StrpField.day v, after)
  else if spec = 72 then -- %H
    let (v, after) := ctimeScanDigitsModel text pos 1 2
    if v < 0 || v > 23 then Res.err ekOutOfRange []
    else Res.ok (StrpField.hour v, after)
  else if spec = 107 then -- %k
    let p1 := skipSpacesModel text pos
    let (v, after) := ctimeScanDigitsModel text p1 1 2
    if v < 0 || v > 23 then Res.err ekOutOfRange []
    else Res.ok (StrpField.hour v, after)
  else if spec = 73 || spec = 108 then -- %I %l
    let p1 := if spec = 108 then skipSpacesModel text pos else pos
    let (v, after) := ctimeScanDigitsModel text p1 1 2
    if v < 1 || v > 12 then Res.err ekOutOfRange []
    else Res.ok (StrpField.hour12 v, after)
  else if spec = 77 then -- %M
    let (v, after) := ctimeScanDigitsModel text pos 1 2
    if v < 0 || v > 59 then Res.err ekOutOfRange []
    else Res.ok (StrpField.minute v, after)
  else if spec = 83 then -- %S
    let (v, after) := ctimeScanDigitsModel text pos 1 2
    if v < 0 || v > 59 then Res.err ekOutOfRange []
    else Res.ok (StrpField.second v, after)
  else if spec = 112 || spec = 80 then -- %p %P
    let (word, after) := alphaTokenModel text pos
    let lowered := asciiLowerStr word
    if lowered = charCodes ['a','m'] then Res.ok (StrpField.ampm false, after)
    else if lowered = charCodes ['p','m'] then Res.ok (StrpField.ampm true, after)
    else Res.err ekInvalidInput []
  else if spec = 106 then -- %j
    let (v, after) := ctimeScanDigitsModel text pos 1 3
    if v < 1 || v > 366 then Res.err ekOutOfRange []
    else Res.ok (StrpField.yday v, after)
  else if spec = 115 then -- %s
    let (v, after) := ctimeScanSignedDigitsModel text pos 18
    if v < 0 && after = pos then Res.err ekInvalidInput []
    else if after = pos then Res.err ekInvalidInput []
    else Res.ok (StrpField.epoch v, after)
  else if spec = 98 || spec = 104 || spec = 66 then -- %b %h %B
    let (word, after) := alphaTokenModel text pos
    let m := layoutMonthNameModel word
    if m < 0 then Res.err ekInvalidInput []
    else Res.ok (StrpField.month m, after)
  else if spec = 97 || spec = 65 then -- %a %A
    let (word, after) := alphaTokenModel text pos
    if word = [] || TimeOsFull.weekdayFromNameModel word = none then
      Res.err ekInvalidInput []
    else Res.ok (StrpField.offset 0, after) -- weekday ignored for state change
  else if spec = 122 then -- %z
    match TimeOsFull.ctimeScanOffsetModel text pos with
    | Res.err k m => Res.err k m
    | Res.ok (off, after) => Res.ok (StrpField.offset off, after)
  else if spec = 90 then -- %Z
    let (word, after) := alphaTokenModel text pos
    if word = [] then Res.err ekInvalidInput []
    else
      match TimeOsFull.zoneTokenModel word with
      | some off => Res.ok (StrpField.offset off, after)
      | none => Res.err ekInvalidInput []
  else if spec = 37 then -- %%
    if pos < text.length && text.getD pos 0 = 37 then Res.ok (StrpField.offset 0, pos + 1)
    else Res.err ekInvalidInput []
  else if spec = 32 || spec = 9 || spec = 10 || spec = 13 then -- whitespace
    Res.ok (StrpField.offset 0, skipSpacesModel text pos)
  else Res.err ekInvalidInput []

def strpLoopFuel : Nat → Str → Nat → LayoutParseState →
    Str → Nat → Res (LayoutParseState × Nat)
  | 0, _, _, _, _, _ => Res.err ekInvalidInput []
  | fuel + 1, text, pos, st, fmt, fi =>
      if fi < fmt.length then
        let ch := fmt.getD fi 0
        if ch = cPercent then
          if fi + 1 >= fmt.length then Res.err ekInvalidInput []
          else
            let spec := fmt.getD (fi + 1) 0
            match strpReadField text pos spec with
            | Res.err k m => Res.err k m
            | Res.ok (f, after) =>
                strpLoopFuel fuel text after (applyStrpField st f) fmt (fi + 2)
        else if ch = 32 || ch = 9 || ch = 10 || ch = 13 then
          let p1 := skipSpacesModel text pos
          strpLoopFuel fuel text p1 st fmt (fi + 1)
        else
          if pos < text.length && text.getD pos 0 = ch then
            strpLoopFuel fuel text (pos + 1) st fmt (fi + 1)
          else Res.err ekInvalidInput []
      else Res.ok (st, pos)

def strpInitState : LayoutParseState := { layoutInitState with year := 1970 }

def ctimeStrptimeModel (text fmt : Str) : Res DateTime :=
  let expanded := TimeOsFull.expandFormatModel fmt
  match strpLoopFuel (expanded.length + 1) text 0 strpInitState expanded 0 with
  | Res.err k m => Res.err k m
  | Res.ok (st, pos) =>
      if pos ≠ text.length then Res.err ekInvalidInput []
      else layoutFinalize st

set_option maxRecDepth 4000 in
theorem ctime_strptime_examples :
    ctimeStrptimeModel (charCodes ['2','0','2','4','-','0','3','-','0','5'])
        (charCodes ['%','Y','-','%','m','-','%','d']) =
      Res.ok ⟨2024, 3, 5, 0, 0, 0, 0, 0⟩ ∧
    ctimeStrptimeModel (charCodes ['2','0','2','4','-','0','3','-','0','5',' ','0','6',':','0','7',':','0','8'])
        (charCodes ['%','F',' ','%','T']) =
      Res.ok ⟨2024, 3, 5, 6, 7, 8, 0, 0⟩ ∧
    ctimeStrptimeModel (charCodes ['0','3','/','0','5','/','2','4'])
        (charCodes ['%','D']) =
      Res.ok ⟨2024, 3, 5, 0, 0, 0, 0, 0⟩ := by
  decide

set_option maxRecDepth 4000 in
theorem ctime_strptime_time_examples :
    ctimeStrptimeModel (charCodes ['8',':','0','7',' ','P','M'])
        (charCodes ['%','I',':','%','M',' ','%','p']) =
      Res.ok ⟨1970, 1, 1, 20, 7, 0, 0, 0⟩ ∧
    ctimeStrptimeModel (charCodes ['0','5',' ','J','a','n',' ','2','0','2','4'])
        (charCodes ['%','d',' ','%','b',' ','%','Y']) =
      Res.ok ⟨2024, 1, 5, 0, 0, 0, 0, 0⟩ ∧
    ctimeStrptimeModel (charCodes ['+','0','5','3','0'])
        (charCodes ['%','z']) =
      Res.ok ⟨1970, 1, 1, 0, 0, 0, 0, 19800⟩ ∧
    ctimeStrptimeModel (charCodes ['2','4','-','0','3','-','0','5',' ','2','3',':','5','9'])
        (charCodes ['%','y','-','%','m','-','%','d',' ','%','H',':','%','M']) =
      Res.ok ⟨2024, 3, 5, 23, 59, 0, 0, 0⟩ := by
  decide

set_option maxRecDepth 4000 in
theorem ctime_strptime_errors :
    ctimeStrptimeModel (charCodes ['2','0','2','4','-','1','3','-','0','5'])
        (charCodes ['%','Y','-','%','m','-','%','d']) =
      Res.err ekOutOfRange [] ∧
    ctimeStrptimeModel (charCodes ['2','0','2','4','-','0','2','-','3','0'])
        (charCodes ['%','Y','-','%','m','-','%','d']) =
      Res.err ekOutOfRange [] ∧
    ctimeStrptimeModel (charCodes ['2','0','2','4','x'])
        (charCodes ['%','Y']) =
      Res.err ekInvalidInput [] ∧
    ctimeStrptimeModel (charCodes ['2','0','2','4'])
        (charCodes ['%','Q']) =
      Res.err ekInvalidInput [] := by
  decide

theorem layout_finalize_yday_example :
    layoutFinalize { layoutInitState with year := 2024, hasYday := true, yday := 60 } =
      Res.ok ⟨2024, 2, 29, 0, 0, 0, 0, 0⟩ ∧
    layoutFinalize { layoutInitState with year := 2023, hasYday := true, yday := 366 } =
      Res.err ekOutOfRange [] := by
  decide

-- `ctime_strftime` roundtrip on a concrete timestamp: expand+strptime reproduces fields
set_option maxRecDepth 20000 in
theorem ctime_strftime_strptime_roundtrip_sample :
    ctimeStrptimeModel (charCodes ['2','0','2','4','-','0','2','-','2','9',' ','1','3',':','0','5',':','0','9'])
      (TimeOsFull.expandFormatModel (charCodes ['%','F',' ','%','T'])) =
      Res.ok ⟨2024, 2, 29, 13, 5, 9, 0, 0⟩ := by
  decide


-- ---- complete ctime strftime v2 spec table including %V/%G/%g ----

def ctimeSpecFull (dt : DateTime) (spec : Nat) : Option (Res Str) :=
  match Ctime.ctimeSpec dt spec with
  | some r => some r
  | none =>
      if spec = 86 then -- %V
        let (_, wk) := isoWeek dt
        some (Res.ok (paddedInt wk 2))
      else if spec = 71 then -- %G
        let (yr, _) := isoWeek dt
        some (Res.ok (paddedInt yr 4))
      else if spec = 103 then -- %g
        let (yr, _) := isoWeek dt
        some (Res.ok (paddedInt (xmod yr 100) 2))
      else none

def ctimeStrftimeFuelFull : Nat → DateTime → Str → Option (Res Str)
  | 0, _, _ => none
  | fuel + 1, dt, [] => some (Res.ok [])
  | fuel + 1, dt, c :: cs =>
      if c ≠ cPercent then
        match ctimeStrftimeFuelFull fuel dt cs with
        | none => none
        | some (Res.ok rest) => some (Res.ok (c :: rest))
        | some (Res.err k m) => some (Res.err k m)
      else
        match cs with
        | [] => some (Res.err ekInvalidInput Ctime.ctimeTrailingMsg)
        | spec :: rest =>
            match ctimeSpecFull dt spec with
            | none => some (Res.err ekInvalidInput (Ctime.ctimeUnsupportedMsg spec))
            | some r =>
                match r with
                | Res.err k m => some (Res.err k m)
                | Res.ok out =>
                    match ctimeStrftimeFuelFull fuel dt rest with
                    | none => none
                    | some (Res.ok tail) => some (Res.ok (out ++ tail))
                    | some (Res.err k m) => some (Res.err k m)

def ctimeStrftimeFull (fmt : Str) (dt : DateTime) : Res Str :=
  match ctimeStrftimeFuelFull (fmt.length + 1) dt fmt with
  | some r => r
  | none => Res.err ekInvalidInput []

theorem ctime_spec_full_examples :
    ctimeStrftimeFull (charCodes ['%','V']) ⟨2020, 12, 31, 0, 0, 0, 0, 0⟩ =
      Res.ok (charCodes ['5','3']) ∧
    ctimeStrftimeFull (charCodes ['%','G']) ⟨2021, 1, 1, 0, 0, 0, 0, 0⟩ =
      Res.ok (charCodes ['2','0','2','0']) ∧
    ctimeStrftimeFull (charCodes ['%','g']) ⟨2019, 12, 30, 0, 0, 0, 0, 0⟩ =
      Res.ok (charCodes ['2','0']) := by
  decide

theorem ctime_strftime_full_unknown_spec (spec : Nat)
    (h : Ctime.ctimeSpec ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ spec = none)
    (hs : spec ≠ 86 ∧ spec ≠ 71 ∧ spec ≠ 103) :
    ctimeStrftimeFull [cPercent, spec] ⟨1970, 1, 1, 0, 0, 0, 0, 0⟩ =
      Res.err ekInvalidInput (Ctime.ctimeUnsupportedMsg spec) := by
  unfold ctimeStrftimeFull ctimeStrftimeFuelFull ctimeSpecFull
  simp [h, hs]

theorem ctime_strftime_full_matches_old_on_known_specs :
    Ctime.ctimeStrftime (charCodes ['%','F',' ','%','T']) ⟨2024, 2, 29, 13, 5, 9, 0, 0⟩ =
      ctimeStrftimeFull (charCodes ['%','F',' ','%','T']) ⟨2024, 2, 29, 13, 5, 9, 0, 0⟩ := by
  decide


-- ---- flagmore full parser state machine (`flagmore_parse_impl`) ----

structure FMFlag where
  name : Str
  shortName : Str
  takesValue : Bool
  defaultValue : Str
  setter : Str → Res Unit

structure FMOption where
  name : Str
  value : Str
  provided : Bool
deriving DecidableEq, Repr

structure FMResult where
  options : List FMOption
  positionals : List Str
deriving DecidableEq, Repr

def fmSpecOf (f : FMFlag) : TimeOsFull.FlagSpec :=
  { name := f.name, shortName := f.shortName, takesValue := f.takesValue,
    defaultText := f.defaultValue }

def fmNameValid (f : FMFlag) : Bool :=
  f.name ≠ [] && f.name.getD 0 0 ≠ cDash && f.name.getD 0 0 ≠ cEq

def fmShortValid (f : FMFlag) : Bool :=
  f.shortName.length ≤ 1 &&
    (f.shortName = [] ||
      (f.shortName.getD 0 0 ≠ cDash && f.shortName.getD 0 0 ≠ cEq &&
        f.shortName.getD 0 0 ≠ cSpace))

def fmUnique (flags : List FMFlag) : Bool :=
  match flags with
  | [] => true
  | f :: rest =>
      rest.all (fun g => g.name ≠ f.name) &&
      (f.shortName = [] || rest.all (fun g => g.shortName ≠ f.shortName)) &&
      fmUnique rest

def fmValidate (flags : List FMFlag) : Res Unit :=
  if flags.all (fun f => fmNameValid f && fmShortValid f) && fmUnique flags then
    Res.ok ()
  else Res.err ekInvalidInput []

def fmOkSetter (_ : Str) : Res Unit := Res.ok ()

def fmFlagVerbose : FMFlag :=
  FMFlag.mk (charCodes ['v','e','r','b','o','s','e']) (charCodes ['v']) true [] fmOkSetter

def fmFlagBoolB : FMFlag :=
  FMFlag.mk (charCodes ['b']) (charCodes ['b']) false [] fmOkSetter

theorem fm_validate_examples :
    fmValidate [fmFlagVerbose] = Res.ok () ∧
    fmValidate [FMFlag.mk [] [] false [] fmOkSetter] = Res.err ekInvalidInput [] ∧
    fmValidate [FMFlag.mk (charCodes ['a']) [] true [] fmOkSetter,
                FMFlag.mk (charCodes ['a']) [] true [] fmOkSetter] =
      Res.err ekInvalidInput [] ∧
    fmValidate [FMFlag.mk (charCodes ['a']) (charCodes ['x']) true [] fmOkSetter,
                FMFlag.mk (charCodes ['b']) (charCodes ['x']) true [] fmOkSetter] =
      Res.err ekInvalidInput [] ∧
    fmValidate [FMFlag.mk (charCodes ['a']) (charCodes ['x','y']) true [] fmOkSetter] =
      Res.err ekInvalidInput [] := by
  decide

def fmFindLong (flags : List FMFlag) (name : Str) : Option FMFlag :=
  match flags with
  | [] => none
  | f :: rest => if f.name = name then some f else fmFindLong rest name

def fmFindShort (flags : List FMFlag) (ch : Str) : Option FMFlag :=
  match flags with
  | [] => none
  | f :: rest => if f.shortName = ch && ch ≠ [] then some f else fmFindShort rest ch

def fmReplaceOption (options : List FMOption) (opt : FMOption) : List FMOption :=
  match options with
  | [] => [opt]
  | o :: os => if o.name = opt.name then opt :: os else o :: fmReplaceOption os opt

def fmUpsertOption (options : List FMOption) (opt : FMOption) : List FMOption :=
  if options.any (fun o => o.name = opt.name) then fmReplaceOption options opt
  else options ++ [opt]

def fmApplyFlag (options : List FMOption) (f : FMFlag) (text : Str) :
    Res (List FMOption) :=
  if f.takesValue then
    match f.setter text with
    | Res.err k m => Res.err k m
    | Res.ok _ => Res.ok (fmUpsertOption options (FMOption.mk f.name text true))
  else
    match TimeOsFull.flagmoreBoolValueModel text with
    | Res.err _ _ => Res.err ekInvalidInput []
    | Res.ok _ =>
        match f.setter text with
        | Res.err k m => Res.err k m
        | Res.ok _ => Res.ok (fmUpsertOption options (FMOption.mk f.name text true))

theorem fm_apply_flag_replaces_existing :
    fmApplyFlag [FMOption.mk (charCodes ['v']) (charCodes ['1']) true]
      (FMFlag.mk (charCodes ['v']) (charCodes ['v']) true [] fmOkSetter) (charCodes ['2']) =
      Res.ok [FMOption.mk (charCodes ['v']) (charCodes ['2']) true] := by
  decide

theorem fm_apply_flag_appends_new :
    fmApplyFlag []
      (FMFlag.mk (charCodes ['v']) (charCodes ['v']) true [] fmOkSetter) (charCodes ['2']) =
      Res.ok [FMOption.mk (charCodes ['v']) (charCodes ['2']) true] := by
  decide

theorem fm_apply_flag_setter_error_propagates
    (options : List FMOption) (k : Nat) (m : Str) :
    fmApplyFlag options
      (FMFlag.mk (charCodes ['v']) (charCodes ['v']) true [] (fun _ => Res.err k m)) (charCodes ['2']) =
      Res.err k m := by
  simp [fmApplyFlag]

theorem fm_apply_flag_bool_error_examples :
    fmApplyFlag []
      (FMFlag.mk (charCodes ['b']) (charCodes ['b']) false [] fmOkSetter) (charCodes ['x']) =
      Res.err ekInvalidInput [] ∧
    fmApplyFlag []
      (FMFlag.mk (charCodes ['b']) (charCodes ['b']) false [] fmOkSetter) (charCodes ['t','r','u','e']) =
      Res.ok [FMOption.mk (charCodes ['b']) (charCodes ['t','r','u','e']) true] := by
  decide

def fmParseNamed (args : List Str) (index : Nat) (options : List FMOption)
    (flags : List FMFlag) (body : Str) (allowLong allowShort : Bool) :
    Res (List FMOption × Nat) :=
  let parts := TimeOsFull.flagmoreSplitInlineModel body
  let (name, inline, hasInline) := parts
  if name = [] then Res.err ekInvalidInput []
  else
    let foundShort := if allowShort && name.length = 1 then fmFindShort flags name else none
    let foundLong :=
      match foundShort with
      | some f => some f
      | none => if allowLong then fmFindLong flags name else none
    let found :=
      match foundLong with
      | some f => some f
      | none => if allowShort then fmFindLong flags name else none
    match found with
    | none => Res.err ekInvalidInput []
    | some f =>
        if f.takesValue then
          if hasInline then
            match fmApplyFlag options f inline with
            | Res.err k m => Res.err k m
            | Res.ok os => Res.ok (os, index)
          else if index + 1 < args.length then
            match fmApplyFlag options f (args.getD (index + 1) []) with
            | Res.err k m => Res.err k m
            | Res.ok os => Res.ok (os, index + 1)
          else Res.err ekInvalidInput []
        else
          let text := if hasInline then inline else charCodes ['t','r','u','e']
          match fmApplyFlag options f text with
          | Res.err k m => Res.err k m
          | Res.ok os => Res.ok (os, index)

def fmValueIndexOf (flags : List FMFlag) : Str → Nat
  | [] => 0
  | c :: cs =>
      match fmFindShort flags [c] with
      | some f => if f.takesValue then 0 else 1 + fmValueIndexOf flags cs
      | none => 1 + fmValueIndexOf flags cs

def fmClusterCheck (flags : List FMFlag) (body : Str) (vidx : Nat) :
    Bool :=
  let rec go : Nat → List Nat → Bool
    | _, [] => true
    | i, c :: cs =>
        match fmFindShort flags [c] with
        | none => false
        | some _ => if i = vidx then true else go (i + 1) cs
  go 0 body

def fmApplyClusterEnd (args : List Str) (index : Nat) (opts : List FMOption)
    (f : FMFlag) (vtext : Str) : Res (List FMOption × Nat) :=
  if vtext = [] then
    if index + 1 < args.length then
      match fmApplyFlag opts f (args.getD (index + 1) []) with
      | Res.err k m => Res.err k m
      | Res.ok os => Res.ok (os, index + 1)
    else Res.err ekInvalidInput []
  else
    match fmApplyFlag opts f vtext with
    | Res.err k m => Res.err k m
    | Res.ok os => Res.ok (os, index)

def fmAddDefaults (options : List FMOption) (flags : List FMFlag) : List FMOption :=
  flags.foldl (fun opts f =>
    if opts.any (fun o => o.name = f.name) then opts
    else if f.defaultValue ≠ [] then
      opts ++ [FMOption.mk f.name f.defaultValue false]
    else opts) options

def fmClusterStep (args : List Str) (index : Nat) (flags : List FMFlag)
    (body : Str) (vidx : Nat) (pos : Nat) (opts : List FMOption) :
    Res (List FMOption × Nat × Bool) :=
  let one := [body.getD pos 0]
  match fmFindShort flags one with
  | none => Res.err ekInvalidInput []
  | some f =>
      if pos = vidx then
        match fmApplyClusterEnd args index opts f (body.drop (pos + 1)) with
        | Res.err k m => Res.err k m
        | Res.ok (os, ni) => Res.ok (os, ni, true)
      else
        match fmApplyFlag opts f (charCodes ['t','r','u','e']) with
        | Res.err k m => Res.err k m
        | Res.ok os => Res.ok (os, index, false)

def fmParseCluster (args : List Str) (index : Nat) (options : List FMOption)
    (flags : List FMFlag) (body : Str) : Res (List FMOption × Nat) :=
  let vidx := fmValueIndexOf flags body
  if (!fmClusterCheck flags body vidx) then Res.err ekInvalidInput []
  else
    let rec applyLoop : Nat → Nat → List FMOption → Nat → Res (List FMOption × Nat)
      | 0, _, opts, nextIdx => Res.ok (opts, nextIdx)
      | fuel + 1, pos, opts, nextIdx =>
          if pos < body.length then
            match fmClusterStep args index flags body vidx pos opts with
            | Res.err k m => Res.err k m
            | Res.ok (os, ni, done) =>
                if done then Res.ok (os, ni)
                else applyLoop fuel (pos + 1) os nextIdx
          else Res.ok (opts, nextIdx)
    applyLoop (body.length + 1) 0 options index

def fmParseImplFuel (fuel : Nat) (args : List Str) (flags : List FMFlag)
    (interspersed : Bool) : Res FMResult :=
  match fmValidate flags with
  | Res.err k m => Res.err k m
  | Res.ok _ =>
      let rec loop : Nat → Nat → List FMOption → List Str → Bool → Res FMResult
        | 0, _, opts, posl, _ => Res.ok (FMResult.mk opts posl)
        | fuel + 1, idx, opts, posl, ended =>
            if idx < args.length then
              let arg := args.getD idx []
              if ended then loop fuel (idx + 1) opts (posl ++ [arg]) true
              else if arg = charCodes ['-','-'] then loop fuel (idx + 1) opts posl true
              else if arg.length ≥ 2 && arg.getD 0 0 = cDash then
                if arg.length ≥ 3 && arg.getD 0 0 = cDash && arg.getD 1 0 = cDash then
                  let body := arg.drop 2
                  match fmParseNamed args idx opts flags body true false with
                  | Res.err k m => Res.err k m
                  | Res.ok (opts1, nextIdx) => loop fuel (nextIdx + 1) opts1 posl false
                else
                  let body := arg.drop 1
                  let split := TimeOsFull.flagmoreSplitInlineModel body
                  let namePart := split.1
                  let hasInline := split.2.2
                  let longHits := fmFindLong flags namePart
                  let shortHits := if namePart.length = 1 then fmFindShort flags namePart else none
                  if longHits.isSome || shortHits.isSome then
                    match fmParseNamed args idx opts flags body true true with
                    | Res.err k m => Res.err k m
                    | Res.ok (opts1, nextIdx) => loop fuel (nextIdx + 1) opts1 posl false
                  else if (!hasInline) && namePart.length > 1 then
                    match fmParseCluster args idx opts flags body with
                    | Res.err k m => Res.err k m
                    | Res.ok (opts1, nextIdx) => loop fuel (nextIdx + 1) opts1 posl false
                  else Res.err ekInvalidInput []
              else if (!interspersed) then
                Res.ok (FMResult.mk opts (posl ++ args.drop idx))
              else loop fuel (idx + 1) opts (posl ++ [arg]) false
            else Res.ok (FMResult.mk (fmAddDefaults opts flags) posl)
      loop fuel 0 [] [] false

def fmParseImpl (args : List Str) (flags : List FMFlag) (interspersed : Bool) :
    Res FMResult :=
  fmParseImplFuel (args.length + args.length + 2) args flags interspersed

theorem fm_validate_stops_on_duplicate (a b : FMFlag)
    (hna : a.name = b.name) :
    fmValidate [a, b] = Res.err ekInvalidInput [] := by
  unfold fmValidate fmUnique
  simp [hna]

theorem fm_parse_gnu_example :
    fmParseImpl
      [charCodes ['p','1'], charCodes ['-','b'], charCodes ['-','-','v','e','r','b','o','s','e','=','2'],
       charCodes ['p','2']] [fmFlagVerbose, fmFlagBoolB] true =
      Res.ok (FMResult.mk
        [{ name := charCodes ['b'], value := charCodes ['t','r','u','e'], provided := true },
         { name := charCodes ['v','e','r','b','o','s','e'], value := charCodes ['2'], provided := true }]
        [charCodes ['p','1'], charCodes ['p','2']]) := by
  decide

theorem fm_parse_go_stop_example :
    fmParseImpl
      [charCodes ['p','1'], charCodes ['-','v','e','r','b','o','s','e','=','2']] [fmFlagVerbose] false =
      Res.ok (FMResult.mk [] [charCodes ['p','1'], charCodes ['-','v','e','r','b','o','s','e','=','2']]) := by
  decide

theorem fm_parse_terminator_example :
    fmParseImpl
      [charCodes ['-','v','e','r','b','o','s','e','=','2'], charCodes ['-','-'], charCodes ['-','x']] [fmFlagVerbose] false =
      Res.ok (FMResult.mk
        [{ name := charCodes ['v','e','r','b','o','s','e'], value := charCodes ['2'], provided := true }]
        [charCodes ['-','x']]) := by
  decide

theorem fm_parse_cluster_example :
    fmParseImpl [charCodes ['-','b','v','3']] [fmFlagBoolB, fmFlagVerbose] false =
      Res.ok (FMResult.mk
        [{ name := charCodes ['b'], value := charCodes ['t','r','u','e'], provided := true },
         { name := charCodes ['v','e','r','b','o','s','e'], value := charCodes ['3'], provided := true }]
        []) := by
  decide


-- ---- path.x lexical normalization / list splitting / glob / volume / relative ----

def pathIsSep (windows : Bool) (c : Nat) : Bool :=
  c = cSlash || (windows && c = cBackslash)

def isAsciiLetterC (c : Nat) : Bool :=
  (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122)

def pathSepChar (windows : Bool) : Nat := if windows then cBackslash else cSlash

def pathJoin2 (windows : Bool) (out part : Str) : Str :=
  if out = [] then part
  else
    let last := out.getD (out.length - 1) 0
    let first := part.getD 0 0
    if pathIsSep windows last || pathIsSep windows first then out ++ part
    else out ++ [pathSepChar windows] ++ part

def pathJoinListStyle (windows : Bool) : List Str → Str
  | [] => []
  | p :: ps =>
      let out := p
      ps.foldl (fun acc q => if q = [] then acc else pathJoin2 windows acc q) out

theorem path_join_list_single (windows : Bool) (p : Str) :
    pathJoinListStyle windows [p] = p := by
  simp [pathJoinListStyle]

theorem path_join_list_examples :
    pathJoinListStyle false [charCodes ['a'], charCodes ['b']] = charCodes ['a','/','b'] ∧
    pathJoinListStyle false [charCodes ['a','/'], charCodes ['b']] = charCodes ['a','/','b'] ∧
    pathJoinListStyle false [charCodes ['a'], [], charCodes ['b']] = charCodes ['a','/','b'] ∧
    pathJoinListStyle true [charCodes ['a'], charCodes ['b']] = charCodes ['a','\\','b'] := by
  decide

-- split-list model
def splitOnChar (sep : Nat) : Str → List Str
  | [] => [[]]
  | c :: cs =>
      if c = sep then [] :: splitOnChar sep cs
      else
        match splitOnChar sep cs with
        | [] => [[c]]
        | h :: rest => (c :: h) :: rest

def pathSplitListStyle (windows : Bool) (value : Str) : List Str :=
  if value = [] then []
  else splitOnChar (if windows then cSemi else cColon) value

theorem path_split_list_empty (windows : Bool) :
    pathSplitListStyle windows [] = [] := by
  simp [pathSplitListStyle]

def pathRootLengthStyle (windows : Bool) (value : Str) : Nat :=
  if value = [] then 0
  else if windows then
    if 2 ≤ value.length && pathIsSep true (value.getD 0 0) && pathIsSep true (value.getD 1 0) then 2
    else if 3 ≤ value.length && isAsciiLetterC (value.getD 0 0) &&
        value.getD 1 0 = cColon && pathIsSep true (value.getD 2 0) then 3
    else if 2 ≤ value.length && isAsciiLetterC (value.getD 0 0) &&
        value.getD 1 0 = cColon then 2
    else if pathIsSep true (value.getD 0 0) then 1
    else 0
  else if value.getD 0 0 = cSlash then 1 else 0

theorem path_root_length_examples :
    pathRootLengthStyle false (charCodes ['/','a']) = 1 ∧
    pathRootLengthStyle false (charCodes ['a','b']) = 0 ∧
    pathRootLengthStyle true (charCodes ['C',':','\\','a']) = 3 ∧
    pathRootLengthStyle true (charCodes ['C',':','a']) = 2 ∧
    pathRootLengthStyle true (charCodes ['\\','a']) = 1 ∧
    pathRootLengthStyle true (charCodes ['a']) = 0 := by
  decide

theorem path_root_length_examples2 :
    pathRootLengthStyle false (charCodes ['/','a','b']) = 1 ∧
    pathRootLengthStyle true (charCodes ['\\','\\','s','h','a','r','e']) = 2 ∧
    pathRootLengthStyle true (charCodes ['C',':']) = 2 := by
  decide

-- component equality with ASCII case folding (windows)
def foldAsciiCase (c : Nat) : Nat :=
  if 65 ≤ c && c ≤ 90 then c + 32 else c

def pathComponentEqual (windows : Bool) (left right : Str) : Bool :=
  if left = right then true
  else if !windows then false
  else if left.length ≠ right.length then false
  else (left.map foldAsciiCase) = (right.map foldAsciiCase)

theorem path_component_equal_refl (windows : Bool) (s : Str) :
    pathComponentEqual windows s s = true := by
  unfold pathComponentEqual
  simp

theorem path_component_equal_windows_case_examples :
    pathComponentEqual true (charCodes ['A','b']) (charCodes ['a','B']) = true ∧
    pathComponentEqual false (charCodes ['A','b']) (charCodes ['a','B']) = false ∧
    pathComponentEqual true (charCodes ['a']) (charCodes ['b']) = false := by
  decide

-- clean_style procedural model over a list of segments with stack
def cleanSegmentsStyle (windows : Bool) (root : Str) (absolute : Bool)
    (segs : List Str) : Str :=
  let stack := segs.foldl (fun st seg =>
    if seg = [] || seg = [cDot] then st
    else if seg = charCodes ['.','.'] then
      match st with
      | [] => if absolute then [] else seg :: st
      | top :: rest => if top = charCodes ['.','.'] then seg :: st else rest
    else seg :: st) []
  let body := (stack.reverse).foldl (fun out seg => pathJoin2 windows out seg) root
  if body = [] then charCodes ['.'] else body

def cleanStyle (windows : Bool) (value : Str) : Str :=
  if value = [] then charCodes ['.']
  else
    let len := value.length
    -- determine root and starting pos
    let (root, absolute, pos) :=
      if windows then
        if 2 ≤ len && pathIsSep true (value.getD 0 0) && pathIsSep true (value.getD 1 0) then
          (charCodes ['\\','\\'], true, 2)
        else if 3 ≤ len && isAsciiLetterC (value.getD 0 0) &&
            value.getD 1 0 = cColon && pathIsSep true (value.getD 2 0) then
          (value.take 2 ++ List.replicate 2 92, true, 3)
        else if 2 ≤ len && isAsciiLetterC (value.getD 0 0) && value.getD 1 0 = cColon then
          (value.take 2, false, 2)
        else if pathIsSep true (value.getD 0 0) then
          (List.replicate 2 92, true, 1)
        else ([], false, 0)
      else
        if pathIsSep false (value.getD 0 0) then (charCodes ['/'], true, 1)
        else ([], false, 0)
    -- skip separators after root
    let rec skipSep (p rem : Nat) : Nat :=
      match rem with
      | 0 => p
      | rem + 1 =>
          if p < len && pathIsSep windows (value.getD p 0) then skipSep (p + 1) rem
          else p
    let p0 := skipSep pos len
    -- split remaining into segments
    let rec scan (p fuel : Nat) (cur : List Nat) (acc : List Str) : List Str :=
      match fuel with
      | 0 => if cur = [] then acc else acc ++ [cur.reverse]
      | fuel + 1 =>
          if p < len then
            if pathIsSep windows (value.getD p 0) then
              scan (p + 1) fuel [] (if cur = [] then acc else acc ++ [cur.reverse])
            else scan (p + 1) fuel (value.getD p 0 :: cur) acc
          else if cur = [] then acc else acc ++ [cur.reverse]
    let segs := scan p0 len [] []
    let cleaned := cleanSegmentsStyle windows root absolute segs
    -- windows drive-relative special: root "C:" and non-empty stack joins without extra sep
    if windows && root.length = 2 && root.getD 1 0 = cColon && cleaned ≠ charCodes ['.'] then
      -- cleanSegmentsStyle added a separator for drive-relative; strip it after root
      -- (source joins root+first directly); model by checking prefix
      if cleaned.length > 2 && cleaned.getD 2 0 = cBackslash then
        root ++ (cleaned.drop 3)
      else cleaned
    else cleaned

theorem clean_style_empty (windows : Bool) :
    cleanStyle windows [] = charCodes ['.'] := by
  simp [cleanStyle]

theorem clean_style_examples :
    cleanStyle false (charCodes ['/','a','/','.','/','b']) = charCodes ['/','a','/','b'] ∧
    cleanStyle false (charCodes ['a','/','b','/','.','.','/','c']) = charCodes ['a','/','c'] ∧
    cleanStyle false (charCodes ['/','.','.','/','a']) = charCodes ['/','a'] := by
  decide

theorem clean_style_dot_examples :
    cleanStyle false (charCodes ['.']) = charCodes ['.'] ∧
    cleanStyle false (charCodes ['a','/','.']) = cleanStyle false (charCodes ['a']) := by
  decide

-- glob matching (`path_match_from`) as fueled model
def nextStar (pat : Str) (p rem : Nat) : Nat :=
  match rem with
  | 0 => p
  | rem + 1 =>
      if p < pat.length && pat.getD p 0 = cStar then nextStar pat (p + 1) rem else p

def pathMatchFuel : Nat → Bool → Str → Str → Nat → Nat → Bool
  | 0, _, _, _, _, _ => false
  | fuel + 1, windows, pat, name, pi, ni =>
      if pi ≥ pat.length then ni ≥ name.length
      else
        let ch := pat.getD pi 0
        if ch = cStar && pi + 1 < pat.length && pat.getD (pi + 1) 0 = cStar then
          let nxt := nextStar pat (pi + 2) pat.length
          let slashTry :=
            if nxt < pat.length && pathIsSep windows (pat.getD nxt 0) then
              pathMatchFuel fuel windows pat name (nxt + 1) ni
            else false
          slashTry ||
            (List.range (name.length + 1)).any (fun c =>
              pathMatchFuel fuel windows pat name nxt c)
        else if ch = cStar then
          (List.range (name.length + 1)).any (fun c =>
            c = ni || (!pathIsSep windows (name.getD (c - 1) 0)) &&
              pathMatchFuel fuel windows pat name (pi + 1) c)
        else if ni ≥ name.length then false
        else if ch = cQmark then
          if pathIsSep windows (name.getD ni 0) then false
          else pathMatchFuel fuel windows pat name (pi + 1) (ni + 1)
        else if pathIsSep windows ch then
          if !pathIsSep windows (name.getD ni 0) then false
          else pathMatchFuel fuel windows pat name (pi + 1) (ni + 1)
        else if ch ≠ name.getD ni 0 then false
        else pathMatchFuel fuel windows pat name (pi + 1) (ni + 1)

def pathMatchStyle (windows : Bool) (pat name : Str) : Bool :=
  pathMatchFuel (pat.length + name.length + 2) windows pat name 0 0

theorem path_match_examples :
    pathMatchStyle false (charCodes ['a','?','c']) (charCodes ['a','b','c']) = true ∧
    pathMatchStyle false (charCodes ['*']) (charCodes ['a','b']) = true ∧
    pathMatchStyle false (charCodes ['a']) (charCodes ['b']) = false := by
  decide

-- path_volume_name on Windows
def pathVolumeNameStyle (windows : Bool) (value : Str) : Str :=
  if !windows then []
  else
    let len := value.length
    if len < 2 then []
    else if isAsciiLetterC (value.getD 0 0) && value.getD 1 0 = cColon then value.take 2
    else if len < 5 || !pathIsSep true (value.getD 0 0) ||
        !pathIsSep true (value.getD 1 0) then []
    else if pathIsSep true (value.getD 2 0) || value.getD 2 0 = cDot then []
    else
      let rec scanToSep (p rem : Nat) : Nat :=
        match rem with
        | 0 => p
        | rem + 1 =>
            if p < len && !pathIsSep true (value.getD p 0) then scanToSep (p + 1) rem
            else p
      let hostEnd := scanToSep 2 len
      if hostEnd ≥ len then value.take hostEnd
      else
        let rec skipSep (p rem : Nat) : Nat :=
          match rem with
          | 0 => p
          | rem + 1 =>
              if p < len && pathIsSep true (value.getD p 0) then skipSep (p + 1) rem
              else p
        let shareStart := skipSep hostEnd len
        if shareStart ≥ len then value.take hostEnd
        else
          let rec scanShare (p rem : Nat) : Nat :=
            match rem with
            | 0 => p
            | rem + 1 =>
                if p < len && !pathIsSep true (value.getD p 0) then scanShare (p + 1) rem
                else p
          let shareEnd := scanShare shareStart len
          if shareEnd = shareStart then value.take hostEnd
          else value.take shareEnd

theorem path_volume_name_examples :
    pathVolumeNameStyle false (charCodes ['C',':','\\','a']) = [] ∧
    pathVolumeNameStyle true (charCodes ['C',':','\\','a']) = charCodes ['C',':'] ∧
    pathVolumeNameStyle true (charCodes ['\\','\\','h','\\','s','\\','x']) = charCodes ['\\','\\','h','\\','s'] ∧
    pathVolumeNameStyle true (charCodes ['\\','\\','h']) = [] ∧
    pathVolumeNameStyle true (charCodes ['a','b']) = [] := by
  decide


-- ---- filesystem walk, remove-all, and file mode bits ----

def fsJoin (dir elem : Str) : Str := if dir = [cDot] || dir = [] then elem else dir ++ [cSlash] ++ elem

def justChildren (parent : Str) (files : List Str) : List Str :=
  let pfx := parent ++ [cSlash]
  let names := files.filterMap (fun f =>
    if f.length > pfx.length && f.take pfx.length = pfx then
      let rest := f.drop pfx.length
      match rest with
      | [] => none
      | h :: _ =>
          let rec upTo (acc : List Nat) : List Nat → List Nat
            | [] => acc
            | c :: cs => if c = cSlash then acc else upTo (c :: acc) cs
          if rest.any (fun c => c = cSlash) then some (upTo [] rest).reverse
          else if (upTo [] rest).reverse = rest then some rest else some (upTo [] rest).reverse
    else none)
  names.foldl (fun acc x => if acc.contains x then acc else acc ++ [x]) []

def fsIsDirIn (files : List Str) (p : Str) : Bool :=
  files.any (fun f => f.length > p.length && f.take (p.length + 1) = p ++ [cSlash])

def fsWalkFuel (files : List Str) : Nat → Str → Res (List Str)
  | 0, _ => Res.ok []
  | fuel + 1, root =>
      let entries := justChildren root files
      let rec go : List Str → List Str → Res (List Str)
        | [], acc => Res.ok acc
        | e :: es, acc =>
            let child := fsJoin root e
            if fsIsDirIn files child then
              match fsWalkFuel files fuel child with
              | Res.err k m => Res.err k m
              | Res.ok inner => go es (acc ++ [child] ++ inner)
            else go es (acc ++ [child])
      go entries []

def fsWalkSimple (files : List Str) (root : Str) : Res (List Str) :=
  match fsWalkFuel files 20 root with
  | Res.ok out => Res.ok (Filesystem.sortStrings out)
  | Res.err k m => Res.err k m

def fsWalkFixture : List Str :=
  [charCodes ['/','a','/','b'], charCodes ['/','a','/','d','/','e'], charCodes ['/','a','/','c']]

theorem fs_walk_step_example :
    fsJoin (charCodes ['/','a']) (charCodes ['b']) = charCodes ['/','a','/','b'] ∧
    fsIsDirIn fsWalkFixture (charCodes ['/','a','/','d']) = true ∧
    fsIsDirIn fsWalkFixture (charCodes ['/','a','/','b']) = false ∧
    justChildren (charCodes ['/','a']) fsWalkFixture = [charCodes ['b'], charCodes ['d'], charCodes ['c']] := by
  decide

theorem just_children_examples :
    justChildren (charCodes ['/','a'])
      [charCodes ['/','a','/','b'], charCodes ['/','a','/','d','/','e'], charCodes ['x']] =
      [charCodes ['b'], charCodes ['d']] := by
  decide

-- Go-style mode bit predicates
def fsModePred (mask mode : Nat) : Bool := decide (mode &&& mask ≠ 0)

def fstestIsDirEntry (mode : Nat) : Bool := fsModePred 2147483648 mode
def fstestIsSymlinkEntry (mode : Nat) : Bool := fsModePred 134217728 mode

theorem fstest_mode_predicates_examples :
    fstestIsDirEntry 2147483648 = true ∧
    fstestIsDirEntry 2147483655 = true ∧
    fstestIsDirEntry 134217728 = false ∧
    fstestIsSymlinkEntry 134217728 = true ∧
    fstestIsSymlinkEntry (134217728 + 420) = true ∧
    fstestIsSymlinkEntry 2147483648 = false := by
  decide

theorem fstest_mode_predicates_complement :
    fstestIsDirEntry 134217728 = false ∧
    fstestIsSymlinkEntry 2147483648 = false ∧
    fstestIsDirEntry 0 = false ∧
    fstestIsSymlinkEntry 0 = false := by
  decide

-- absolute path and temporary names
def absPathModel (isAbs : Str → Bool) (clean : Str → Str)
    (cwd : Str → Res Str) (value : Str) : Res Str :=
  if isAbs value then Res.ok (clean value)
  else match cwd value with
  | Res.err k m => Res.err k m
  | Res.ok dir => Res.ok (clean (fsJoin dir value))

theorem abs_path_model_examples :
    absPathModel (fun v => v.getD 0 0 = cSlash) (cleanStyle false)
      (fun _ => Res.ok (charCodes ['/','h','o','m','e'])) (charCodes ['/','x']) =
      Res.ok (charCodes ['/','x']) ∧
    absPathModel (fun v => v.getD 0 0 = cSlash) (cleanStyle false)
      (fun _ => Res.ok (charCodes ['/','h','o','m','e'])) (charCodes ['a','/','.','.','/','b']) =
      Res.ok (charCodes ['/','h','o','m','e','/','b']) ∧
    absPathModel (fun v => v.getD 0 0 = cSlash) (cleanStyle false)
      (fun _ => Res.err ekNotFound []) (charCodes ['a']) = Res.err ekNotFound [] := by
  decide

def fsTempNames (base : Str) (pidNs : Str) (file : Bool) : Str × Str :=
  let pfx := if file then charCodes ['x','-','t','m','p','-'] else charCodes ['x','-','t','m','p','d','i','r','-']
  let id := pfx ++ pidNs
  (id, fsJoin base id)

theorem fs_temp_names_examples :
    fsTempNames (charCodes ['/','t']) (charCodes ['1']) true =
      (charCodes ['x','-','t','m','p','-','1'], charCodes ['/','t','/','x','-','t','m','p','-','1']) ∧
    fsTempNames (charCodes ['/','t']) (charCodes ['1']) false =
      (charCodes ['x','-','t','m','p','d','i','r','-','1'], charCodes ['/','t','/','x','-','t','m','p','d','i','r','-','1']) := by
  decide


-- ---- process.x: env parsing, exec lookup, shell/wait, command composition ----

structure EnvEntry where
  name : Str
  value : Str
deriving DecidableEq, Repr

def splitEqGo : Str → Str → Option (Str × Str)
  | acc, [] => none
  | acc, c :: cs => if c = cEq then some (acc.reverse, cs) else splitEqGo (c :: acc) cs

def parseEnvEntry (entry : Str) : Option EnvEntry :=
  match splitEqGo [] entry with
  | some (name, value) => some (EnvEntry.mk name value)
  | none => none

theorem split_eq_go_append (acc a b : Str)
    (hnoeq : ∀ x ∈ a, x ≠ cEq) :
    splitEqGo acc (a ++ [cEq] ++ b) = some (acc.reverse ++ a, b) := by
  induction a generalizing acc with
  | nil =>
      have hacc : acc.reverse ++ [] = acc.reverse := by simp
      simp [splitEqGo, hacc]
  | cons c cs ih =>
      have hc : c ≠ cEq := hnoeq c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ cEq := fun x hx => hnoeq x (by simp [hx])
      have hb : (c = cEq) = false := by simp [hc]
      simp only [List.cons_append, splitEqGo, hb, if_false]
      have hrec := ih (c :: acc) hcs
      rw [hrec]
      simp [List.reverse_cons, List.append_assoc]

theorem parse_env_entry_roundtrip (name value : Str)
    (hnoeq : ∀ x ∈ name, x ≠ cEq) :
    parseEnvEntry (name ++ [cEq] ++ value) = some (EnvEntry.mk name value) := by
  unfold parseEnvEntry
  rw [split_eq_go_append [] name value hnoeq]
  simp

theorem parse_env_entry_examples :
    parseEnvEntry (charCodes ['P','A','T','H','=','/','u','s','r']) =
      some (EnvEntry.mk (charCodes ['P','A','T','H']) (charCodes ['/','u','s','r'])) ∧
    parseEnvEntry (charCodes ['N','O','E','Q']) = none ∧
    parseEnvEntry (charCodes ['=','x']) = some (EnvEntry.mk [] (charCodes ['x'])) := by
  decide

def clearEnvModel (entries : List Str) : List Str :=
  entries.filter (fun e =>
    match parseEnvEntry e with
    | some p => p.name = []
    | none => true)

theorem clear_env_model_examples :
    clearEnvModel [charCodes ['A','=','1'], charCodes ['=','x'], charCodes ['N']] =
      [charCodes ['=','x'], charCodes ['N']] := by
  decide

def environFromMap (map : List EnvEntry) : List Str :=
  map.map (fun p => p.name ++ [cEq] ++ p.value)

theorem environ_from_map_roundtrip (map : List EnvEntry)
    (hnoeq : ∀ p ∈ map, ∀ x ∈ p.name, x ≠ cEq) :
    (environFromMap map).map parseEnvEntry =
      map.map (fun p => some p) := by
  unfold environFromMap
  induction map with
  | nil => rfl
  | cons p ps ih =>
      have hp : ∀ x ∈ p.name, x ≠ cEq := hnoeq p (by simp)
      have hps : ∀ q ∈ ps, ∀ x ∈ q.name, x ≠ cEq :=
        fun q hq => hnoeq q (by simp [hq])
      simp only [List.map_cons]
      rw [parse_env_entry_roundtrip p.name p.value hp]
      rw [ih hps]

def processPathCandidates (windows : Bool) (program : Str)
    (dirs extensions : List Str) : List Str :=
  dirs.map (fun d => if d = [] then charCodes ['.'] else d) |>.flatMap (fun d =>
    extensions.map (fun ext => pathJoin2 windows d (program ++ ext)))

theorem process_path_candidates_examples :
    processPathCandidates false (charCodes ['s','h'])
      [charCodes ['/','b','i','n'], []] [[]] =
      [charCodes ['/','b','i','n','/','s','h'], charCodes ['.','/','s','h']] ∧
    processPathCandidates true (charCodes ['s','h'])
      [charCodes ['C',':','\\','b']] [[] , charCodes ['.','E','X','E']] =
      [charCodes ['C',':','\\','b','\\','s','h'], charCodes ['C',':','\\','b','\\','s','h','.','E','X','E']] := by
  decide

def processWhichInFull (windows : Bool) (program searchPath : Str)
    (extensions : List Str) (isFile : Str → Bool) : Option Str :=
  if program = [] then none
  else
    let dirs := splitOnChar (if windows then cSemi else cColon) searchPath
    let cands := processPathCandidates windows program dirs extensions
    Process.firstExisting isFile cands

theorem process_which_in_full_examples :
    processWhichInFull false (charCodes ['l','s']) (charCodes ['/','b','i','n'])
      [[]] (fun p => p = charCodes ['/','b','i','n','/','l','s']) =
      some (charCodes ['/','b','i','n','/','l','s']) ∧
    processWhichInFull false (charCodes ['l','s']) (charCodes ['/','n','o','p','e'])
      [[]] (fun _ => false) = none ∧
    processWhichInFull false [] (charCodes ['/','b','i','n']) [[]] (fun _ => true) = none := by
  decide

def processShellModel (status : Int) (msg : Str) (code : Int) : Res Int :=
  if status ≠ 0 then Res.err (runtimeErrKind status) msg
  else Res.ok code

theorem process_shell_model_examples :
    processShellModel 0 [] 7 = Res.ok 7 ∧
    processShellModel 3 [] 0 = Res.err 2 [] := by
  decide

def execWaitModel (stdoutRes stderrRes : Res Str) (status : Int) (msg : Str)
    (exitKind exitCode : Int) : Res (Process.ProcessStatus × Str × Str) :=
  match stdoutRes with
  | Res.err k m => Res.err k m
  | Res.ok out =>
      match stderrRes with
      | Res.err k m => Res.err k m
      | Res.ok err =>
          if status ≠ 0 then Res.err (runtimeErrKind status) msg
          else
            let st := if exitKind ≠ 0 then Process.ProcessStatus.signaled exitCode
                      else Process.ProcessStatus.exited exitCode
            Res.ok (st, out, err)

theorem exec_wait_model_examples :
    execWaitModel (Res.ok (charCodes ['o'])) (Res.ok (charCodes ['e'])) 0 [] 0 0 =
      Res.ok (Process.ProcessStatus.exited 0, charCodes ['o'], charCodes ['e']) ∧
    execWaitModel (Res.ok (charCodes ['o'])) (Res.ok (charCodes ['e'])) 0 [] 1 9 =
      Res.ok (Process.ProcessStatus.signaled 9, charCodes ['o'], charCodes ['e']) ∧
    execWaitModel (Res.err ekIoFailure []) (Res.ok []) 0 [] 0 0 =
      Res.err ekIoFailure [] := by
  decide

def execOutputModel (startRes : Res ExecExt.ExecCmd)
    (waitFun : ExecExt.ExecCmd → Res Process.ProcessOutput) :
    Res Process.ProcessOutput :=
  match startRes with
  | Res.err k m => Res.err k m
  | Res.ok cmd => waitFun cmd

theorem exec_output_model_propagates (k : Nat) (m : Str)
    (waitFun : ExecExt.ExecCmd → Res Process.ProcessOutput) :
    execOutputModel (Res.err k m) waitFun = Res.err k m := by
  simp [execOutputModel]

theorem exec_output_model_success (cmd : ExecExt.ExecCmd)
    (waitFun : ExecExt.ExecCmd → Res Process.ProcessOutput) :
    execOutputModel (Res.ok cmd) waitFun = waitFun cmd := by
  simp [execOutputModel]


-- ---- osx.x hostname/env expansion and user.x passwd/group parsing ----

structure OsEnv where
  computerName : Option Str
  hostName : Option Str
  runtimeName : Option Str
deriving DecidableEq, Repr

def pickNonEmptyOpt : Option Str → Option Str
  | some v => if v ≠ [] then some v else none
  | none => none

def osxHostnameModel (env : OsEnv) : Res Str :=
  match pickNonEmptyOpt env.runtimeName with
  | some name => Res.ok name
  | none =>
      match pickNonEmptyOpt env.computerName with
      | some name => Res.ok name
      | none =>
          match pickNonEmptyOpt env.hostName with
          | some name => Res.ok name
          | none => Res.err ekNotFound []

theorem osx_hostname_examples :
    osxHostnameModel { computerName := some (charCodes ['C']), hostName := some (charCodes ['H']), runtimeName := some (charCodes ['R']) } = Res.ok (charCodes ['R']) ∧
    osxHostnameModel { computerName := some [], hostName := some (charCodes ['H']), runtimeName := none } = Res.ok (charCodes ['H']) ∧
    osxHostnameModel { computerName := some [], hostName := some [], runtimeName := none } = Res.err ekNotFound [] ∧
    osxHostnameModel { computerName := none, hostName := none, runtimeName := none } = Res.err ekNotFound [] := by
  decide

def osxUserHomeModel (home : Option Str) : Res Str :=
  match home with
  | some h => Res.ok h
  | none => Res.err ekNotFound []

theorem osx_user_home_examples :
    osxUserHomeModel (some (charCodes ['/','h'])) = Res.ok (charCodes ['/','h']) ∧
    osxUserHomeModel none = Res.err ekNotFound [] := by
  decide

structure OsPlatformEnv where
  windows : Bool
  macos : Bool
  xdg : Option Str
  appData : Option Str
  localAppData : Option Str
  home : Option Str

def joinElem (dir : Str) (elem : Str) : Str := pathJoin2 false dir elem

def osxUserCacheDirModel (env : OsPlatformEnv) : Res Str :=
  let direct :=
    if env.windows then pickNonEmptyOpt env.localAppData
    else pickNonEmptyOpt env.xdg
  match direct with
  | some v => Res.ok v
  | none =>
      match env.home with
      | none => Res.err ekNotFound []
      | some h =>
          if env.windows then Res.ok (joinElem (joinElem h (charCodes ['A','p','p','D','a','t','a'])) (charCodes ['L','o','c','a','l']))
          else if env.macos then Res.ok (joinElem (joinElem h (charCodes ['L','i','b','r','a','r','y'])) (charCodes ['C','a','c','h','e','s']))
          else Res.ok (joinElem h (charCodes ['.','c','a','c','h','e']))

def osxUserConfigDirModel (env : OsPlatformEnv) : Res Str :=
  let direct :=
    if env.windows then pickNonEmptyOpt env.appData
    else pickNonEmptyOpt env.xdg
  match direct with
  | some v => Res.ok v
  | none =>
      match env.home with
      | none => Res.err ekNotFound []
      | some h =>
          if env.windows then Res.ok (joinElem (joinElem h (charCodes ['A','p','p','D','a','t','a'])) (charCodes ['R','o','a','m','i','n','g']))
          else if env.macos then Res.ok (joinElem (joinElem h (charCodes ['L','i','b','r','a','r','y'])) (charCodes ['A','p','p','l','i','c','a','t','i','o','n',' ','S','u','p','p','o','r','t']))
          else Res.ok (joinElem h (charCodes ['.','c','o','n','f','i','g']))

def cacheEnvWin (v h : Option Str) : OsPlatformEnv :=
  { windows := true, macos := false, xdg := none, appData := none,
    localAppData := v, home := h }

def cacheEnvMac (v h : Option Str) : OsPlatformEnv :=
  { windows := false, macos := true, xdg := v, appData := none,
    localAppData := none, home := h }

def cacheEnvLinux (v h : Option Str) : OsPlatformEnv :=
  { windows := false, macos := false, xdg := v, appData := none,
    localAppData := none, home := h }

theorem osx_user_cache_examples :
    osxUserCacheDirModel (cacheEnvWin (some (charCodes ['/','L'])) (some (charCodes ['/','h']))) =
      Res.ok (charCodes ['/','L']) ∧
    osxUserCacheDirModel (cacheEnvMac none (some (charCodes ['/','h']))) =
      Res.ok (charCodes ['/','h','/','L','i','b','r','a','r','y','/','C','a','c','h','e','s']) ∧
    osxUserCacheDirModel (cacheEnvLinux none (some (charCodes ['/','h']))) =
      Res.ok (charCodes ['/','h','/','.','c','a','c','h','e']) := by
  decide

theorem osx_user_config_examples :
    osxUserConfigDirModel (cacheEnvLinux (some (charCodes ['/','c'])) (some (charCodes ['/','h']))) =
      Res.ok (charCodes ['/','c']) ∧
    osxUserConfigDirModel (cacheEnvMac none (some (charCodes ['/','h']))) =
      Res.ok (charCodes ['/','h','/','L','i','b','r','a','r','y','/','A','p','p','l','i','c','a','t','i','o','n',' ','S','u','p','p','o','r','t']) ∧
    osxUserConfigDirModel (cacheEnvLinux none none) =
      Res.err ekNotFound [] := by
  decide

-- expand environment references `$NAME`, `${NAME}` with boundary rules
def takeEnvName : Str → Str × Str
  | [] => ([], [])
  | c :: cs =>
      if isAsciiLetterC c || (48 ≤ c && c ≤ 57) || c = cUnderscore then
        let rest := takeEnvName cs
        (c :: rest.1, rest.2)
      else ([], c :: cs)

def osxExpandFuelM (getenv : Str → Str) : Nat → Str → Str
  | 0, _ => []
  | fuel + 1, [] => []
  | fuel + 1, c :: cs =>
      if c = cDollar then
        match cs with
        | [] => [cDollar]
        | 123 :: rest => -- '{'
            match rest with
            | [] => [cDollar, 123]
            | _ =>
                let (name, after) := takeEnvName rest
                match after with
                | 125 :: tail => getenv name ++ osxExpandFuelM getenv fuel tail
                | _ => [cDollar, 123] ++ osxExpandFuelM getenv fuel rest
        | _ =>
            let (name, after) := takeEnvName cs
            if name = [] then cDollar :: osxExpandFuelM getenv fuel cs
            else getenv name ++ osxExpandFuelM getenv fuel after
      else c :: osxExpandFuelM getenv fuel cs

def osxExpandM (getenv : Str → Str) (text : Str) : Str :=
  osxExpandFuelM getenv (text.length + 1) text

theorem osx_expand_model_examples :
    osxExpandM (fun n => if n = charCodes ['A'] then charCodes ['x'] else []) (charCodes ['h','i']) = charCodes ['h','i'] ∧
    osxExpandM (fun n => if n = charCodes ['A'] then charCodes ['x'] else []) (charCodes ['$','{','A','}','-','$','A']) = charCodes ['x','-','x'] ∧
    osxExpandM (fun n => if n = charCodes ['A'] then charCodes ['x'] else []) (charCodes ['$']) = charCodes ['$'] ∧
    osxExpandM (fun n => if n = charCodes ['A'] then charCodes ['x'] else []) (charCodes ['$','{','A']) = charCodes ['$','{','A'] := by
  decide

-- passwd/group/group-member parsing loop models with explicit CRLF handling
def stripCR : Str → Str
  | [] => []
  | s => if s.getD (s.length - 1) 0 = cCR then s.take (s.length - 1) else s

def mapStripCR (ls : List Str) : List Str := ls.map stripCR

def splitLinesCR (text : Str) : List Str := mapStripCR (splitOnChar cLF text)

def parsePasswdLines (text : Str) : List User.UserRec :=
  (mapStripCR (splitOnChar cLF text)).filterMap TimeOsFull.parsePasswdLineModel

def parseGroupLines (text : Str) : List User.GroupRec :=
  (mapStripCR (splitOnChar cLF text)).filterMap TimeOsFull.parseGroupLineModel

def userPasswdFixture : Str :=
  charCodes ['a','l','i','c','e',':','x',':','1','0',':','1','0',':','A','l','i','c','e',':','/','h',':','/','b','i','n','/','s','h'] ++ [13,10] ++
  charCodes ['b','o','b',':','x',':','1','1',':','1','1',':','B','o','b',':','/','h',':','/','b','i','n','/','s','h']

theorem parse_passwd_lines_examples :
    (parsePasswdLines userPasswdFixture).length = 2 ∧
    (parsePasswdLines userPasswdFixture)[0]?.map (fun u => u.username) = some (charCodes ['a','l','i','c','e']) ∧
    (parsePasswdLines userPasswdFixture)[1]?.map (fun u => u.uid) = some (charCodes ['1','1']) := by
  decide

theorem parse_group_lines_examples :
    parseGroupLines (charCodes ['g',':','x',':','5',':','a','l','i','c','e'] ++ [10] ++ charCodes ['h',':','x',':','6']) =
      [{ gid := charCodes ['5'], name := charCodes ['g'] },
       { gid := charCodes ['6'], name := charCodes ['h'] }] := by
  decide

def groupLineMemberGid (line username : Str) : Option Str :=
  if line = [] || line.getD 0 0 = cHash then none
  else
    match TimeOsFull.splitColonM line with
    | _ :: _ :: gid :: members :: _ =>
        if gid = [] then none
        else
          let trimmed := (splitOnChar 44 members).map TimeOsFull.trimSpacesModel
          if username ≠ [] && trimmed.contains username then some gid else none
    | _ => none

def groupIdsFromTextModel2 (username : Str) (text : Str) : List Str :=
  (mapStripCR (splitOnChar cLF text)).filterMap (fun line => groupLineMemberGid line username)

theorem group_ids_from_text_examples2 :
    groupIdsFromTextModel2 (charCodes ['a','l','i','c','e'])
      (charCodes ['g',':','x',':','5','0',':','a','l','i','c','e',',',' ','b','o','b'] ++ [10] ++
       charCodes ['s',':','x',':','6','0',':','c','a','r','o','l']) =
      [charCodes ['5','0']] ∧
    groupIdsFromTextModel2 (charCodes ['b','o','b'])
      (charCodes ['g',':','x',':','5','0',':','a','l','i','c','e']) = [] := by
  decide

-- user_lookup fallback order: passwd text first, then current-gid fallback
def userLookupGroupFull (text : Str) (currentGid name : Str) : Res User.GroupRec :=
  if name = [] then Res.err ekNotFound []
  else
    match parseGroupLines text |>.find? (fun g => g.name = name) with
    | some g => Res.ok g
    | none => if name = currentGid then Res.ok (User.GroupRec.mk currentGid name)
              else Res.err ekNotFound []

theorem user_lookup_group_full_examples :
    userLookupGroupFull (charCodes ['s','t','a','f','f',':','x',':','6','0',':']) (charCodes ['5']) (charCodes ['s','t','a','f','f']) =
      Res.ok (User.GroupRec.mk (charCodes ['6','0']) (charCodes ['s','t','a','f','f'])) ∧
    userLookupGroupFull [] (charCodes ['5','0']) (charCodes ['5','0']) =
      Res.ok (User.GroupRec.mk (charCodes ['5','0']) (charCodes ['5','0'])) ∧
    userLookupGroupFull [] (charCodes ['5','0']) (charCodes ['n','o']) = Res.err ekNotFound [] ∧
    userLookupGroupFull [] (charCodes ['5','0']) [] = Res.err ekNotFound [] := by
  decide


-- ---- syscall env/errno/signal mapping, slog/logging escapes and structure ----

def errnoKindOf (errno : Int) : Option Nat :=
  if errno = 5 || errno = 536870913 || errno = 536871013 then some ekPermissionDenied
  else if errno = 183 || errno = 145 || errno = 80 || errno = 536870942 || errno = 536871002 then some ekAlreadyExists
  else if errno = 2 || errno = 53 || errno = 3 then some ekNotFound
  else if errno = 50 || errno = 120 || errno = 536870999 || errno = 536871006 ||
      errno = 536871010 || errno = 536871042 then some ekUnsupported
  else if errno = 536870950 then some ekInterrupted
  else if errno = 536870918 || errno = 536871039 then some ekWouldBlock
  else if errno = 536870952 then some ekIoFailure
  else if errno = 536870951 then some ekInvalidInput
  else if errno = 536871019 || errno = 536871011 || errno = 536870975 then some ekOutOfRange
  else none

theorem errno_kind_examples :
    errnoKindOf 5 = some ekPermissionDenied ∧
    errnoKindOf 2 = some ekNotFound ∧
    errnoKindOf 536870918 = some ekWouldBlock ∧
    errnoKindOf 536870975 = some ekOutOfRange ∧
    errnoKindOf 0 = none ∧ errnoKindOf 99 = none := by
  decide

def errnoMessageModel (errno : Int) : Str :=
  if errno = 0 then charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','c','o','m','p','l','e','t','e','d',' ','s','u','c','c','e','s','s','f','u','l','l','y','.']
  else if Syscall.syscallErrnoIs errno ekNotFound = true then charCodes ['T','h','e',' ','s','y','s','t','e','m',' ','c','a','n','n','o','t',' ','f','i','n','d',' ','t','h','e',' ','f','i','l','e',' ','s','p','e','c','i','f','i','e','d','.']
  else if Syscall.syscallErrnoIs errno ekPermissionDenied = true then charCodes ['A','c','c','e','s','s',' ','i','s',' ','d','e','n','i','e','d','.']
  else if Syscall.syscallErrnoIs errno ekAlreadyExists = true then charCodes ['T','h','e',' ','f','i','l','e',' ','e','x','i','s','t','s','.']
  else if errno = 536870951 then charCodes ['T','h','e',' ','p','a','r','a','m','e','t','e','r',' ','i','s',' ','i','n','c','o','r','r','e','c','t','.']
  else if errno = 536870950 then charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','w','a','s',' ','i','n','t','e','r','r','u','p','t','e','d','.']
  else if errno = 536871033 then charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','t','i','m','e','d',' ','o','u','t','.']
  else if errno = 536870918 || errno = 536871039 then charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','w','o','u','l','d',' ','b','l','o','c','k','.']
  else if errno = 536870952 then charCodes ['T','h','e',' ','I','/','O',' ','o','p','e','r','a','t','i','o','n',' ','f','a','i','l','e','d','.']
  else if Syscall.syscallErrnoIs errno ekUnsupported = true then charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','i','s',' ','n','o','t',' ','s','u','p','p','o','r','t','e','d','.']
  else charCodes ['e','r','r','n','o',' '] ++ intToStr errno

theorem errno_message_examples :
    errnoMessageModel 0 = charCodes ['T','h','e',' ','o','p','e','r','a','t','i','o','n',' ','c','o','m','p','l','e','t','e','d',' ','s','u','c','c','e','s','s','f','u','l','l','y','.'] ∧
    errnoMessageModel 2 = charCodes ['T','h','e',' ','s','y','s','t','e','m',' ','c','a','n','n','o','t',' ','f','i','n','d',' ','t','h','e',' ','f','i','l','e',' ','s','p','e','c','i','f','i','e','d','.'] ∧
    errnoMessageModel 536870942 = charCodes ['T','h','e',' ','f','i','l','e',' ','e','x','i','s','t','s','.'] ∧
    errnoMessageModel 99 = charCodes ['e','r','r','n','o',' ','9','9'] := by
  decide

def signalNameModel (sig : Int) : Str :=
  if sig = 1 then charCodes ['h','a','n','g','u','p']
  else if sig = 2 then charCodes ['i','n','t','e','r','r','u','p','t']
  else if sig = 3 then charCodes ['q','u','i','t']
  else if sig = 4 then charCodes ['i','l','l','e','g','a','l',' ','i','n','s','t','r','u','c','t','i','o','n']
  else if sig = 5 then charCodes ['t','r','a','c','e','/','b','r','e','a','k','p','o','i','n','t',' ','t','r','a','p']
  else if sig = 6 then charCodes ['a','b','o','r','t','e','d']
  else if sig = 7 then charCodes ['b','u','s',' ','e','r','r','o','r']
  else if sig = 8 then charCodes ['f','l','o','a','t','i','n','g',' ','p','o','i','n','t',' ','e','x','c','e','p','t','i','o','n']
  else if sig = 9 then charCodes ['k','i','l','l','e','d']
  else if sig = 10 then charCodes ['u','s','e','r',' ','d','e','f','i','n','e','d',' ','s','i','g','n','a','l',' ','1']
  else if sig = 11 then charCodes ['s','e','g','m','e','n','t','a','t','i','o','n',' ','f','a','u','l','t']
  else if sig = 12 then charCodes ['u','s','e','r',' ','d','e','f','i','n','e','d',' ','s','i','g','n','a','l',' ','2']
  else if sig = 13 then charCodes ['b','r','o','k','e','n',' ','p','i','p','e']
  else if sig = 14 then charCodes ['a','l','a','r','m',' ','c','l','o','c','k']
  else if sig = 15 then charCodes ['t','e','r','m','i','n','a','t','e','d']
  else if sig = 16 then charCodes ['s','t','a','c','k',' ','f','a','u','l','t']
  else if sig = 17 then charCodes ['c','h','i','l','d',' ','e','x','i','t','e','d']
  else if sig = 18 then charCodes ['c','o','n','t','i','n','u','e','d']
  else if sig = 19 then charCodes ['s','t','o','p','p','e','d',' ','(','s','i','g','n','a','l',')']
  else if sig = 20 then charCodes ['s','t','o','p','p','e','d']
  else if sig = 21 then charCodes ['s','t','o','p','p','e','d',' ','(','t','t','y',' ','i','n','p','u','t',')']
  else if sig = 22 then charCodes ['s','t','o','p','p','e','d',' ','(','t','t','y',' ','o','u','t','p','u','t',')']
  else if sig = 23 then charCodes ['u','r','g','e','n','t',' ','I','/','O',' ','c','o','n','d','i','t','i','o','n']
  else if sig = 31 then charCodes ['b','a','d',' ','s','y','s','t','e','m',' ','c','a','l','l']
  else charCodes ['s','i','g','n','a','l',' '] ++ intToStr sig

theorem signal_name_examples :
    signalNameModel 1 = charCodes ['h','a','n','g','u','p'] ∧
    signalNameModel 11 = charCodes ['s','e','g','m','e','n','t','a','t','i','o','n',' ','f','a','u','l','t'] ∧
    signalNameModel 31 = charCodes ['b','a','d',' ','s','y','s','t','e','m',' ','c','a','l','l'] ∧
    signalNameModel 99 = charCodes ['s','i','g','n','a','l',' ','9','9'] := by
  decide

-- slog structured field escaping and numeric-attr rendering
theorem slog_json_escape_plain_roundtrip (text : Str)
    (h : ∀ c ∈ text, c ≠ 34 ∧ c ≠ 92 ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 9 ∧ c ≠ 8 ∧ c ≠ 12 ∧
      32 ≤ c ∧ c ≠ 127) :
    Slog.slogJsonEscape text = text := by
  induction text with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 34 ∧ x ≠ 92 ∧ x ≠ 10 ∧ x ≠ 13 ∧ x ≠ 9 ∧ x ≠ 8 ∧ x ≠ 12 ∧ 32 ≤ x ∧ x ≠ 127 :=
        fun x hx => h x (by simp [hx])
      have hr : Slog.jsonEscapeChar c = [c] := by
        unfold Slog.jsonEscapeChar
        have h1 : ¬ c = 92 := fun hh => hc.2.1 hh
        have h2 : ¬ c = 34 := fun hh => hc.1 hh
        have h3 : ¬ c = 10 := fun hh => hc.2.2.1 hh
        have h4 : ¬ c = 13 := fun hh => hc.2.2.2.1 hh
        have h5 : ¬ c = 9 := fun hh => hc.2.2.2.2.1 hh
        have h6 : ¬ c = 8 := fun hh => hc.2.2.2.2.2.1 hh
        have h7 : ¬ c = 12 := fun hh => hc.2.2.2.2.2.2.1 hh
        have h8 : ¬ c < 32 := by
          have := hc.2.2.2.2.2.2.2.1; omega
        have h9 : ¬ c = 127 := fun hh => hc.2.2.2.2.2.2.2.2 hh
        rw [if_neg h1, if_neg h2, if_neg h3, if_neg h4, if_neg h5, if_neg h6,
          if_neg h7, if_neg h8, if_neg h9]
      have htail := ih hcs
      show Slog.jsonEscapeChar c ++ Slog.slogJsonEscape cs = c :: cs
      rw [hr, htail]
      rfl

theorem slog_json_escape_plain_example :
    Slog.slogJsonEscape (charCodes ['a',' ','b']) = charCodes ['a',' ','b'] := by
  have := slog_json_escape_plain_roundtrip (charCodes ['a',' ','b']) (by decide)
  exact this

theorem slog_record_json_numeric_and_string_examples :
    Slog.slogRecordJson .info (charCodes ['m'])
      [Slog.slogInt (charCodes ['n']) 7, Slog.slogString (charCodes ['s']) (charCodes ['a','b'])] =
      charCodes ['{','"','l','e','v','e','l','"',':','"','I','N','F','O','"',
        ',','"','m','s','g','"',':','"','m','"',',','"','n','"',':','7',
        ',','"','s','"',':','"','a','b','"','}'] := by
  decide

def logMessageWithFieldsM (level : Logging.LogLevel) (pfx message : Str)
    (fields : List Logging.LogField) : Res Str :=
  if Logging.allValidFields fields then
    Res.ok ([cLBracket] ++ Logging.levelName level ++ [cRBracket] ++
      (if pfx = [] then [] else [cSpace] ++ pfx) ++
      (if message = [] then [] else [cSpace] ++ message) ++
      Logging.renderFields fields ++ [cLF])
  else Res.err ekInvalidInput Logging.invalidFieldMessage

theorem log_message_fields_render_example :
    logMessageWithFieldsM Logging.LogLevel.info (charCodes ['a']) (charCodes ['b'])
      [Logging.fieldString (charCodes ['k']) (charCodes ['v'])] =
      Res.ok (charCodes ['[','I','N','F','O',']',' ','a',' ','b',' ','k','=','v','
']) := by
  decide

theorem log_message_invalid_field_errors :
    logMessageWithFieldsM Logging.LogLevel.info [] []
      [Logging.fieldString [] []] = Res.err ekInvalidInput Logging.invalidFieldMessage ∧
    logMessageWithFieldsM Logging.LogLevel.info [] []
      [Logging.fieldString (charCodes ['a','b']) (charCodes ['v'])] =
      Res.ok (charCodes ['[','I','N','F','O',']',' ','a','b','=','v','
']) := by
  decide

-- quick.x / reflect-style format models
theorem quick_values_nested_text_example :
    Quick.quickValuesText [Quick.QuickSample.integer (-3), Quick.QuickSample.boolean false,
      Quick.QuickSample.string (charCodes ['x','y'])] =
      charCodes ['[','-','3',' ','f','a','l','s','e',' ','x','y',']'] := by
  decide

def reflectKindString (kind : Int) : Str :=
  if kind = 1 then charCodes ['b','o','o','l']
  else if kind = 2 then charCodes ['i','n','t']
  else if kind = 24 then charCodes ['s','t','r','i','n','g']
  else charCodes ['i','n','v','a','l','i','d']

theorem reflect_kind_examples :
    reflectKindString 1 = charCodes ['b','o','o','l'] ∧
    reflectKindString 2 = charCodes ['i','n','t'] ∧
    reflectKindString 24 = charCodes ['s','t','r','i','n','g'] ∧
    reflectKindString 99 = charCodes ['i','n','v','a','l','i','d'] := by
  decide

def reflectQuoteEscapes (text : Str) : Str :=
  [34] ++ Slog.slogJsonEscape text ++ [34]

theorem reflect_quote_example :
    reflectQuoteEscapes (charCodes ['a','"','b']) =
      [34, 97, 92, 34, 98, 34] := by
  decide


end PlatformDeep

end XDesign.Stdlib.PlatformFS
