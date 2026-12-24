/-
  XDesign.Stdlib.CompatLang
  -------------------------
  Lean 4 models and machine-checked contracts for deterministic pure helpers
  in X's C-compatibility layer and core `lang` / leftover `data` modules:

  * `stdlib/ext/compat-c/{catomic,cerrno,cfloat,cinttypes,ciso646,clocale,cmath}.x`
  * `stdlib/ext/compat-c/{csetjmp,csignal,cstddef,cstdio,cstdlib,cstdver}.x`
  * `stdlib/ext/compat-c/{cthreads,cwchar,fenv,fenvx,stdint}.x`
  * `stdlib/core/lang/{limits,parse,cmp,doccomment,doclink}.x`
  * `stdlib/core/lang/{error3x,errorx,intr3x,intrinsics,memx,miscx,panicx,ptrx}.x`
  * `stdlib/core/lang/{testing,testing_ext}.x`
  * `stdlib/core/data/{hashif,jsonio}.x`

  Strings are modelled as `List Char` (or byte/code-point `List Nat` where
  the source code indexes code units), slices are `List` operations, and
  mutable state is modelled functionally.  Runtime traps become `Option` /
  `Except` error branches.  Parts already covered by the existing ledgers
  (`parse.x` numeric parsing, `errors.x` kinds) are referenced rather than
  re-proved; this file adds the remaining wrapper/precondition/error-routing
  contracts and all previously unmodelled modules.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`, no
  custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.CompatLang

/-! ## Shared helpers -/

/-- Generic "first element different from `zero`, else `zero`" loop model
    used by `cmp_or_*`. -/
def orFirst {α : Type} [DecidableEq α] (zero : α) : List α → α
  | [] => zero
  | x :: xs => if x = zero then orFirst zero xs else x

theorem orFirst_nil {α : Type} [DecidableEq α] (z : α) :
    orFirst z [] = z := rfl

theorem orFirst_cons_eq_zero {α : Type} [DecidableEq α] {z x : α}
    (xs : List α) (h : x = z) : orFirst z (x :: xs) = orFirst z xs := by
  simp [orFirst, h]

theorem orFirst_cons_ne {α : Type} [DecidableEq α] {z x : α}
    (xs : List α) (h : x ≠ z) : orFirst z (x :: xs) = x := by
  simp [orFirst, h]

theorem orFirst_eq_zero_iff {α : Type} [DecidableEq α] {z : α} :
    ∀ xs : List α, orFirst z xs = z ↔ ∀ x ∈ xs, x = z
  | [] => by simp [orFirst]
  | x :: xs => by
      by_cases h : x = z
      · subst h
        simp [orFirst, orFirst_eq_zero_iff (z := x) xs]
      · have hmem : ∃ y ∈ x :: xs, y ≠ z := ⟨x, by simp, h⟩
        have hne : orFirst z (x :: xs) = x := orFirst_cons_ne xs h
        constructor
        · intro heq
          rw [hne] at heq
          exact absurd heq h
        · intro hall
          exact absurd (hall x (by simp)) h

theorem orFirst_mem {α : Type} [DecidableEq α] (z : α) :
    ∀ xs : List α, orFirst z xs ≠ z → orFirst z xs ∈ xs
  | [] => by simp [orFirst]
  | x :: xs => by
      by_cases h : x = z
      · intro hne
        have hres : orFirst z (x :: xs) = orFirst z xs := orFirst_cons_eq_zero xs h
        rw [hres] at hne ⊢
        exact List.mem_cons_of_mem x (orFirst_mem z xs hne)
      · intro _
        have hres : orFirst z (x :: xs) = x := orFirst_cons_ne xs h
        rw [hres]
        exact List.mem_cons_self

/-- Lexicographic comparison of natural-number lists returning -1/0/1. -/
def cmpLex : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs => if a < b then -1 else if b < a then 1 else cmpLex as bs

theorem cmpLex_self : ∀ xs : List Nat, cmpLex xs xs = 0
  | [] => rfl
  | a :: as => by simp [cmpLex, cmpLex_self as]

theorem cmpLex_nil_left : ∀ ys : List Nat, cmpLex [] ys = if ys.isEmpty then 0 else -1
  | [] => rfl
  | _ :: _ => rfl

/-! ## `catomic.x` — C23 `<stdatomic.h>` helpers -/

def catomicIsLockFree {α : Type} (_obj : α) : Bool := true
def catomicKillDependency {α : Type} (v : α) : α := v

theorem catomicIsLockFree_true {α : Type} (obj : α) :
    catomicIsLockFree obj = true := rfl

theorem catomicKillDependency_id {α : Type} (v : α) :
    catomicKillDependency v = v := rfl

theorem catomicKillDependency_injective {α : Type} :
    ∀ a b : α, catomicKillDependency a = catomicKillDependency b → a = b := by
  intro a b h; exact h

/-! ## `cerrno.x` — C errno codes, kind mapping and per-thread cell -/

inductive ErrKind
  | not_found | permission_denied | already_exists | invalid_input | invalid_data
  | out_of_range | unsupported | interrupted | would_block | io_failure
  | invalid_state | other
  deriving DecidableEq

def CERRNO_EOK : Int := 0
def CERRNO_EPERM : Int := 1
def CERRNO_ENOENT : Int := 2
def CERRNO_EIO : Int := 5
def CERRNO_EBADF : Int := 9
def CERRNO_EAGAIN : Int := 11
def CERRNO_ENOMEM : Int := 12
def CERRNO_EACCES : Int := 13
def CERRNO_EEXIST : Int := 17
def CERRNO_EINVAL : Int := 22
def CERRNO_ENOSPC : Int := 28
def CERRNO_EPIPE : Int := 32
def CERRNO_EDOM : Int := 33
def CERRNO_ERANGE : Int := 34
def CERRNO_EILSEQ : Int := 84
def CERRNO_E2BIG : Int := 7
def CERRNO_EXDEV : Int := 18
def CERRNO_EOVERFLOW : Int := 75

def cerrnoFromKind : ErrKind → Int
  | .not_found => CERRNO_ENOENT
  | .permission_denied => CERRNO_EACCES
  | .already_exists => CERRNO_EEXIST
  | .invalid_input => CERRNO_EINVAL
  | .invalid_data => CERRNO_EILSEQ
  | .out_of_range => CERRNO_ERANGE
  | .unsupported => CERRNO_EINVAL
  | .interrupted => CERRNO_EAGAIN
  | .would_block => CERRNO_EAGAIN
  | .io_failure => CERRNO_EIO
  | .invalid_state => CERRNO_EINVAL
  | .other => CERRNO_EIO

def cerrnoToKind (code : Int) : ErrKind :=
  if code = CERRNO_EPERM || code = CERRNO_EACCES then .permission_denied
  else if code = CERRNO_ENOENT then .not_found
  else if code = CERRNO_EEXIST then .already_exists
  else if code = CERRNO_EDOM || code = CERRNO_ERANGE || code = CERRNO_EOVERFLOW then .out_of_range
  else if code = CERRNO_EILSEQ then .invalid_data
  else if code = CERRNO_EAGAIN then .would_block
  else if code = CERRNO_EBADF || code = CERRNO_EINVAL || code = CERRNO_E2BIG then .invalid_input
  else if code = CERRNO_ENOMEM || code = CERRNO_EIO || code = CERRNO_EPIPE
       || code = CERRNO_ENOSPC || code = CERRNO_EXDEV then .io_failure
  else .other

theorem cerrnoFromKind_codes :
    cerrnoFromKind .not_found = 2 ∧ cerrnoFromKind .permission_denied = 13 ∧
    cerrnoFromKind .already_exists = 17 ∧ cerrnoFromKind .invalid_input = 22 ∧
    cerrnoFromKind .invalid_data = 84 ∧ cerrnoFromKind .out_of_range = 34 ∧
    cerrnoFromKind .unsupported = 22 ∧ cerrnoFromKind .interrupted = 11 ∧
    cerrnoFromKind .would_block = 11 ∧ cerrnoFromKind .io_failure = 5 ∧
    cerrnoFromKind .invalid_state = 22 ∧ cerrnoFromKind .other = 5 := by decide

theorem cerrnoToKind_fromKind_roundtrip :
    cerrnoToKind (cerrnoFromKind .not_found) = .not_found ∧
    cerrnoToKind (cerrnoFromKind .permission_denied) = .permission_denied ∧
    cerrnoToKind (cerrnoFromKind .already_exists) = .already_exists ∧
    cerrnoToKind (cerrnoFromKind .invalid_input) = .invalid_input ∧
    cerrnoToKind (cerrnoFromKind .invalid_data) = .invalid_data ∧
    cerrnoToKind (cerrnoFromKind .out_of_range) = .out_of_range ∧
    cerrnoToKind (cerrnoFromKind .would_block) = .would_block ∧
    cerrnoToKind (cerrnoFromKind .io_failure) = .io_failure := by decide

theorem cerrnoToKind_fromKind_normalized :
    cerrnoToKind (cerrnoFromKind .unsupported) = .invalid_input ∧
    cerrnoToKind (cerrnoFromKind .interrupted) = .would_block ∧
    cerrnoToKind (cerrnoFromKind .invalid_state) = .invalid_input ∧
    cerrnoToKind (cerrnoFromKind .other) = .io_failure := by decide

theorem cerrnoToKind_unknown (code : Int)
    (h1 : code ≠ CERRNO_EPERM) (h2 : code ≠ CERRNO_EACCES)
    (h3 : code ≠ CERRNO_ENOENT) (h4 : code ≠ CERRNO_EEXIST)
    (h5 : code ≠ CERRNO_EDOM) (h6 : code ≠ CERRNO_ERANGE)
    (h7 : code ≠ CERRNO_EOVERFLOW) (h8 : code ≠ CERRNO_EILSEQ)
    (h9 : code ≠ CERRNO_EAGAIN) (h10 : code ≠ CERRNO_EBADF)
    (h11 : code ≠ CERRNO_EINVAL) (h12 : code ≠ CERRNO_E2BIG)
    (h13 : code ≠ CERRNO_ENOMEM) (h14 : code ≠ CERRNO_EIO)
    (h15 : code ≠ CERRNO_EPIPE) (h16 : code ≠ CERRNO_ENOSPC)
    (h17 : code ≠ CERRNO_EXDEV) :
    cerrnoToKind code = .other := by
  unfold cerrnoToKind
  simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, h15, h16, h17]

/-- First match lookup for the per-thread errno cells. -/
def lookupCell : List (Nat × Int) → Nat → Option Int
  | [], _ => none
  | (tid, v) :: rest, t =>
      if tid = t then some v else lookupCell rest t

def errnoSetCell : List (Nat × Int) → Nat → Int → List (Nat × Int)
  | [], tid, v => [(tid, v)]
  | (tid, w) :: rest, t, v =>
      if tid = t then (tid, v) :: rest else (tid, w) :: errnoSetCell rest t v

def errnoGet (cells : List (Nat × Int)) (tid : Nat) : Int :=
  (lookupCell cells tid).getD 0

theorem lookupCell_set_same :
    ∀ (cells : List (Nat × Int)) (tid : Nat) (v : Int),
      lookupCell (errnoSetCell cells tid v) tid = some v
  | [], tid, v => by simp [errnoSetCell, lookupCell]
  | (t, w) :: rest, tid, v => by
      by_cases h : t = tid
      · simp [errnoSetCell, lookupCell, h]
      · simp [errnoSetCell, lookupCell, h, lookupCell_set_same rest tid v]

theorem lookupCell_set_other :
    ∀ (cells : List (Nat × Int)) (tid tid2 : Nat) (v : Int),
      tid2 ≠ tid → lookupCell (errnoSetCell cells tid v) tid2 = lookupCell cells tid2
  | [], tid, tid2, v, h => by simp [errnoSetCell, lookupCell, h.symm]
  | (t, w) :: rest, tid, tid2, v, h => by
      by_cases ht : t = tid
      · have hne_t : t ≠ tid2 := by omega
        have hne_tid : tid ≠ tid2 := by omega
        simp [errnoSetCell, lookupCell, ht, hne_t, hne_tid]
      · by_cases ht2 : t = tid2
        · simp [errnoSetCell, lookupCell, ht, ht2, h]
        · simp [errnoSetCell, lookupCell, ht, ht2,
            lookupCell_set_other rest tid tid2 v h]

theorem errnoGet_set_same (cells : List (Nat × Int)) (tid : Nat) (v : Int) :
    errnoGet (errnoSetCell cells tid v) tid = v := by
  unfold errnoGet
  rw [lookupCell_set_same]
  rfl

theorem errnoGet_set_other (cells : List (Nat × Int)) (tid tid2 : Nat) (v : Int)
    (h : tid2 ≠ tid) :
    errnoGet (errnoSetCell cells tid v) tid2 = errnoGet cells tid2 := by
  unfold errnoGet
  rw [lookupCell_set_other cells tid tid2 v h]

theorem errnoGet_empty (tid : Nat) : errnoGet [] tid = 0 := rfl

/-- `cerrno_set_from_error`: `none` models `Result.ok`, `some k` models
    `Result.error` with kind `k`.  The Result value itself is unchanged. -/
def errnoSetFromError (cells : List (Nat × Int)) (tid : Nat)
    (res : Option ErrKind) : List (Nat × Int) :=
  match res with
  | none => errnoSetCell cells tid 0
  | some k => errnoSetCell cells tid (cerrnoFromKind k)

theorem errnoSetFromError_ok (cells : List (Nat × Int)) (tid : Nat) :
    errnoGet (errnoSetFromError cells tid none) tid = 0 := by
  unfold errnoSetFromError
  exact errnoGet_set_same cells tid 0

theorem errnoSetFromError_error (cells : List (Nat × Int)) (tid : Nat) (k : ErrKind) :
    errnoGet (errnoSetFromError cells tid (some k)) tid = cerrnoFromKind k := by
  unfold errnoSetFromError
  exact errnoGet_set_same cells tid (cerrnoFromKind k)

/-! ## `cfloat.x` — C `<float.h>` NaN sentinels -/

def CFLOAT_SNAN_BITS : Nat := 9218868437227405313
def CFLOAT_NAN_BITS : Nat := 9221120237041090560

/-- IEEE-754 binary64 signaling-NaN pattern: exponent all ones, quiet bit 0,
    non-zero mantissa. -/
def cfloatIsSnanBits (b : Nat) : Bool :=
  ((b / 2 ^ 52) % 2048 = 2047) && ((b % 2 ^ 52) ≠ 0) && (((b / 2 ^ 51) % 2) = 0)

theorem cfloat_snan_bits_true :
    cfloatIsSnanBits CFLOAT_SNAN_BITS = true := by decide

theorem cfloat_nan_bits_not_snan :
    cfloatIsSnanBits CFLOAT_NAN_BITS = false := by decide

theorem cfloat_snan_nan_distinct :
    CFLOAT_SNAN_BITS ≠ CFLOAT_NAN_BITS := by decide

theorem cfloat_snan_bits_hex :
    CFLOAT_SNAN_BITS = 0x7FF0000000000001 := by decide

theorem cfloat_nan_bits_hex :
    CFLOAT_NAN_BITS = 0x7FF8000000000000 := by decide

theorem cfloat_nan_quiet_bit_set :
    ((CFLOAT_NAN_BITS / 2 ^ 51) % 2) = 1 := by decide

def cfloatSnan : Nat := CFLOAT_SNAN_BITS
def cfloatNan : Nat := CFLOAT_NAN_BITS
def cfloatFltSnan : Nat := CFLOAT_SNAN_BITS
def cfloatDblSnan : Nat := CFLOAT_SNAN_BITS
def cfloatLdblSnan : Nat := CFLOAT_SNAN_BITS

theorem cfloat_getters_same_snan :
    cfloatSnan = cfloatFltSnan ∧ cfloatFltSnan = cfloatDblSnan ∧
    cfloatDblSnan = cfloatLdblSnan := by decide

/-! ## `cinttypes.x` — C `<inttypes.h>` fragments and `imaxdiv` -/

def INTEGER_MIN_C : Int := -9223372036854775807 - 1
def INTEGER_MAX_C : Int := 9223372036854775807

/-- Truncating signed division with C `imaxdiv` special cases.  `none` is the
    division-by-zero runtime failure path. -/
def cDivMod (numer denom : Int) : Option (Int × Int) :=
  if denom = 0 then none
  else if numer = INTEGER_MIN_C ∧ denom = -1 then some (numer, 0)
  else some (Int.tdiv numer denom, Int.tmod numer denom)

theorem cDivMod_zero_denom (n : Int) : cDivMod n 0 = none := by
  simp [cDivMod]

theorem cDivMod_min_neg_one :
    cDivMod INTEGER_MIN_C (-1) = some (INTEGER_MIN_C, 0) := by
  decide

theorem cDivMod_spec (n d : Int) (hd : d ≠ 0)
    (hmin : ¬ (n = INTEGER_MIN_C ∧ d = -1)) :
    ∃ q r, cDivMod n d = some (q, r) ∧ q * d + r = n := by
  refine ⟨Int.tdiv n d, Int.tmod n d, ?_, ?_⟩
  · unfold cDivMod
    simp [hd, hmin]
  · exact Int.tdiv_mul_add_tmod n d

theorem cDivMod_examples :
    cDivMod 7 2 = some (3, 1) ∧ cDivMod (-7) 2 = some (-3, -1) ∧
    cDivMod 7 (-2) = some (-3, 1) ∧ cDivMod (-7) (-2) = some (3, -1) ∧
    cDivMod 0 5 = some (0, 0) := by decide

/-- The X format fragment for supported printf/scanf conversions. -/
def cinttypesPriFrag (conv : List Char) : Option (List Char) :=
  if conv = ['d'] || conv = ['i'] then some ['d']
  else if conv = ['u'] then some ['u']
  else if conv = ['o'] then some ['o']
  else if conv = ['x'] then some ['x']
  else if conv = ['X'] then some ['X']
  else none

def cinttypesScnFrag (conv : List Char) : Option (List Char) :=
  if conv = ['d'] || conv = ['i'] then some ['d']
  else if conv = ['u'] then some ['u']
  else if conv = ['o'] then some ['o']
  else if conv = ['x'] then some ['x']
  else if conv = ['X'] then some ['X']
  else none

theorem cinttypes_pri_scn_agree (conv : List Char) :
    cinttypesPriFrag conv = cinttypesScnFrag conv := by
  unfold cinttypesPriFrag cinttypesScnFrag
  rfl

theorem cinttypes_pri_accepts :
    cinttypesPriFrag ['d'] = some ['d'] ∧ cinttypesPriFrag ['i'] = some ['d'] ∧
    cinttypesPriFrag ['u'] = some ['u'] ∧ cinttypesPriFrag ['o'] = some ['o'] ∧
    cinttypesPriFrag ['x'] = some ['x'] ∧ cinttypesPriFrag ['X'] = some ['X'] := by
  decide

theorem cinttypes_pri_rejects :
    cinttypesPriFrag [] = none ∧ cinttypesPriFrag ['p'] = none ∧
    cinttypesPriFrag ['d', 'd'] = none ∧ cinttypesPriFrag ['f'] = none := by
  decide

/-- Every PRI*/SCN* width family returns the conversion character itself
    (the source's 14 width wrappers per conversion collapse onto the single
    64-bit X integer type). -/
def cinttypesFamilyChar (conv : Char) : Option (List Char) :=
  match conv with
  | 'd' | 'i' => some ['d']
  | 'u' => some ['u']
  | 'o' => some ['o']
  | 'x' => some ['x']
  | 'X' => some ['X']
  | _ => none

theorem cinttypes_family_wrappers :
    cinttypesFamilyChar 'd' = some ['d'] ∧ cinttypesFamilyChar 'i' = some ['d'] ∧
    cinttypesFamilyChar 'u' = some ['u'] ∧ cinttypesFamilyChar 'o' = some ['o'] ∧
    cinttypesFamilyChar 'x' = some ['x'] ∧ cinttypesFamilyChar 'X' = some ['X'] ∧
    cinttypesFamilyChar 'f' = none := by decide

theorem cinttypes_family_supported_list :
    cinttypesFamilyChar 'd' = some ['d'] ∧ cinttypesFamilyChar 'i' = some ['d'] ∧
    cinttypesFamilyChar 'u' = some ['u'] ∧ cinttypesFamilyChar 'o' = some ['o'] ∧
    cinttypesFamilyChar 'x' = some ['x'] ∧ cinttypesFamilyChar 'X' = some ['X'] := by decide

/-! ## `ciso646.x` — C `<iso646.h>` alternative spellings -/

def cisBitAnd (a b : BitVec 64) : BitVec 64 := a &&& b
def cisBitOr (a b : BitVec 64) : BitVec 64 := a ||| b
def cisBitXor (a b : BitVec 64) : BitVec 64 := a ^^^ b
def cisCompl (a : BitVec 64) : BitVec 64 := ~~~a
def cisNotEq {α : Type} [DecidableEq α] (a b : α) : Bool := decide (a ≠ b)
def cisAndEq (slot value : BitVec 64) : BitVec 64 := slot &&& value
def cisOrEq (slot value : BitVec 64) : BitVec 64 := slot ||| value
def cisXorEq (slot value : BitVec 64) : BitVec 64 := slot ^^^ value

theorem cisBitAnd_comm (a b : BitVec 64) : cisBitAnd a b = cisBitAnd b a := by
  ext i; simp [cisBitAnd, BitVec.getElem_and, Bool.and_comm]

theorem cisBitOr_comm (a b : BitVec 64) : cisBitOr a b = cisBitOr b a := by
  ext i; simp [cisBitOr, BitVec.getElem_or, Bool.or_comm]

theorem cisBitXor_comm (a b : BitVec 64) : cisBitXor a b = cisBitXor b a := by
  ext i; simp [cisBitXor, BitVec.getElem_xor, Bool.xor_comm]

theorem cisCompl_compl (a : BitVec 64) : cisCompl (cisCompl a) = a := by
  simp [cisCompl]

theorem cisDeMorgan_and (a b : BitVec 64) :
    cisCompl (cisBitAnd a b) = cisBitOr (cisCompl a) (cisCompl b) := by
  ext i
  simp [cisCompl, cisBitAnd, cisBitOr, BitVec.getElem_and, BitVec.getElem_or,
    BitVec.getElem_not, Bool.not_and]

theorem cisAndEq_spec (slot value : BitVec 64) :
    cisAndEq slot value = slot &&& value := rfl

theorem cisOrEq_spec (slot value : BitVec 64) :
    cisOrEq slot value = slot ||| value := rfl

theorem cisXorEq_spec (slot value : BitVec 64) :
    cisXorEq slot value = slot ^^^ value := rfl

theorem cisNotEq_iff {α : Type} [DecidableEq α] (a b : α) :
    cisNotEq a b = true ↔ a ≠ b := by
  unfold cisNotEq
  simp

theorem cisNotEq_refl {α : Type} [DecidableEq α] (a : α) :
    cisNotEq a a = false := by
  simp [cisNotEq]

theorem cisBitOp_examples :
    cisBitAnd (12 : BitVec 64) 10 = 8 ∧ cisBitOr (12 : BitVec 64) 10 = 14 ∧
    cisBitXor (12 : BitVec 64) 10 = 6 ∧
    cisCompl (0 : BitVec 64) = 18446744073709551615 := by decide

/-! ## `clocale.x` — C locale categories and localeconv -/

def clocaleIsSupported (name : List Char) : Bool :=
  name = ['C'] || name = ['P','O','S','I','X'] ||
  name = ['C','.','U','T','F','-','8'] || name = ['C','.','u','t','f','8'] ||
  name = ['U','T','F','-','8']

theorem clocaleIsSupported_iff (name : List Char) :
    clocaleIsSupported name = true ↔
      name = ['C'] ∨ name = ['P','O','S','I','X'] ∨
      name = ['C','.','U','T','F','-','8'] ∨
      name = ['C','.','u','t','f','8'] ∨ name = ['U','T','F','-','8'] := by
  unfold clocaleIsSupported
  simp [Bool.or_eq_true, or_assoc]

theorem clocaleSupported_accepts :
    clocaleIsSupported ['C'] = true ∧ clocaleIsSupported ['P','O','S','I','X'] = true ∧
    clocaleIsSupported ['C','.','U','T','F','-','8'] = true ∧
    clocaleIsSupported ['C','.','u','t','f','8'] = true ∧
    clocaleIsSupported ['U','T','F','-','8'] = true := by decide

theorem clocaleSupported_rejects :
    clocaleIsSupported [] = false ∧
    clocaleIsSupported ['e','n','_','U','S'] = false ∧
    clocaleIsSupported ['c'] = false ∧
    clocaleIsSupported ['C','.','u','t','f','-','8'] = false := by decide

def clocaleValidCategory (category : Int) : Bool :=
  decide (category ≥ 0 ∧ category ≤ 5)

theorem clocaleValidCategory_iff (category : Int) :
    clocaleValidCategory category = true ↔ 0 ≤ category ∧ category ≤ 5 := by
  unfold clocaleValidCategory
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem clocaleValidCategory_examples :
    clocaleValidCategory 0 = true ∧ clocaleValidCategory 5 = true ∧
    clocaleValidCategory (-1) = false ∧ clocaleValidCategory 6 = false := by decide

/-- `setlocale`: `none` models the environment query (`Option.none`), `some name`
    an explicit locale.  `CLOCALE_CURRENT` is `["C"]`, so queries return `"C"`. -/
def clocaleSetlocale (category : Int) (locale : Option (List Char)) :
    Except String (List Char) :=
  if ¬ (0 ≤ category ∧ category ≤ 5) then .error "invalid category"
  else match locale with
    | none => .ok ['C']
    | some name =>
        if name.length = 0 then .ok ['C']
        else if clocaleIsSupported name then .ok ['C']
        else .error "unsupported locale"

theorem clocaleSetlocale_bad_category (category : Int) (locale : Option (List Char))
    (h : ¬ (0 ≤ category ∧ category ≤ 5)) :
    clocaleSetlocale category locale = .error "invalid category" := by
  unfold clocaleSetlocale
  simp [h]

theorem clocaleSetlocale_query (category : Int) (h : 0 ≤ category ∧ category ≤ 5) :
    clocaleSetlocale category none = .ok ['C'] := by
  unfold clocaleSetlocale
  simp [h]

theorem clocaleSetlocale_empty_name (category : Int) (h : 0 ≤ category ∧ category ≤ 5) :
    clocaleSetlocale category (some []) = .ok ['C'] := by
  unfold clocaleSetlocale
  simp [h]

theorem clocaleSetlocale_supported (category : Int) (name : List Char)
    (hc : 0 ≤ category ∧ category ≤ 5) (hs : clocaleIsSupported name = true) :
    clocaleSetlocale category (some name) = .ok ['C'] := by
  unfold clocaleSetlocale
  by_cases hlen : name.length = 0
  · simp [hc, hlen]
  · simp [hc, hlen, hs]

theorem clocaleSetlocale_unsupported (category : Int) (name : List Char)
    (hc : 0 ≤ category ∧ category ≤ 5) (hlen : name.length ≠ 0)
    (hs : clocaleIsSupported name = false) :
    clocaleSetlocale category (some name) = .error "unsupported locale" := by
  unfold clocaleSetlocale
  simp [hc, hlen, hs]

structure Lconv where
  decimal_point : List Char
  thousands_sep : List Char
  grouping : List Char
  int_frac_digits : Int
  frac_digits : Int
  p_cs_precedes : Int
  p_sign_posn : Int

def clocaleLocaleconv : Lconv :=
  { decimal_point := ['.'], thousands_sep := [], grouping := [],
    int_frac_digits := 127, frac_digits := 127,
    p_cs_precedes := 127, p_sign_posn := 127 }

theorem clocaleLocaleconv_values :
    clocaleLocaleconv.decimal_point = ['.'] ∧
    clocaleLocaleconv.thousands_sep = [] ∧
    clocaleLocaleconv.grouping = [] ∧
    clocaleLocaleconv.int_frac_digits = 127 ∧
    clocaleLocaleconv.frac_digits = 127 ∧
    clocaleLocaleconv.p_cs_precedes = 127 ∧
    clocaleLocaleconv.p_sign_posn = 127 := by decide

/-! ## `cmath.x` — C23 `<math.h>` classification, rounding and fromfp -/

/-- Abstract float shape: the boolean tests that `cmath_fpclassify` performs,
    in source branch order. -/
structure CFloatShape where
  isNaN : Bool
  isInf : Bool
  isZero : Bool
  isSubnormal : Bool
  deriving DecidableEq

def cmathFpclassify (v : CFloatShape) : Int :=
  if v.isNaN then 0
  else if v.isInf then 1
  else if v.isZero then 2
  else if v.isSubnormal then 3
  else 4

theorem cmathFpclassify_nan_priority (v : CFloatShape) (h : v.isNaN = true) :
    cmathFpclassify v = 0 := by simp [cmathFpclassify, h]

theorem cmathFpclassify_nan_iff (v : CFloatShape) :
    cmathFpclassify v = 0 ↔ v.isNaN = true := by
  cases h1 : v.isNaN <;> cases h2 : v.isInf <;> cases h3 : v.isZero <;>
    cases h4 : v.isSubnormal <;> simp [cmathFpclassify, h1, h2, h3, h4]

theorem cmathFpclassify_inf_iff (v : CFloatShape) :
    cmathFpclassify v = 1 ↔ v.isNaN = false ∧ v.isInf = true := by
  cases h1 : v.isNaN <;> cases h2 : v.isInf <;> cases h3 : v.isZero <;>
    cases h4 : v.isSubnormal <;> simp [cmathFpclassify, h1, h2, h3, h4]

theorem cmathFpclassify_zero_iff (v : CFloatShape) :
    cmathFpclassify v = 2 ↔ v.isNaN = false ∧ v.isInf = false ∧ v.isZero = true := by
  cases h1 : v.isNaN <;> cases h2 : v.isInf <;> cases h3 : v.isZero <;>
    cases h4 : v.isSubnormal <;> simp [cmathFpclassify, h1, h2, h3, h4]

theorem cmathFpclassify_subnormal_iff (v : CFloatShape) :
    cmathFpclassify v = 3 ↔
      v.isNaN = false ∧ v.isInf = false ∧ v.isZero = false ∧ v.isSubnormal = true := by
  cases h1 : v.isNaN <;> cases h2 : v.isInf <;> cases h3 : v.isZero <;>
    cases h4 : v.isSubnormal <;> simp [cmathFpclassify, h1, h2, h3, h4]

theorem cmathFpclassify_normal_iff (v : CFloatShape) :
    cmathFpclassify v = 4 ↔
      v.isNaN = false ∧ v.isInf = false ∧ v.isZero = false ∧ v.isSubnormal = false := by
  cases h1 : v.isNaN <;> cases h2 : v.isInf <;> cases h3 : v.isZero <;>
    cases h4 : v.isSubnormal <;> simp [cmathFpclassify, h1, h2, h3, h4]

theorem cmathFpclassify_range (v : CFloatShape) :
    0 ≤ cmathFpclassify v ∧ cmathFpclassify v ≤ 4 := by
  cases h1 : v.isNaN <;> cases h2 : v.isInf <;> cases h3 : v.isZero <;>
    cases h4 : v.isSubnormal <;> simp [cmathFpclassify, h1, h2, h3, h4]

/-- C23 rounding directions mapped to the five rounding operations used in
    `cmath_round_direction` (branch order preserved). -/
inductive RoundOp
  | roundEven | floorOp | ceilOp | truncOp | roundAway
  deriving DecidableEq

def cmathRoundOp (round : Int) : Option RoundOp :=
  if round = 0 ∨ round = 4 then some .roundEven
  else if round = 768 ∨ round = 2 then some .floorOp
  else if round = 1024 ∨ round = 1 then some .ceilOp
  else if round = 3072 ∨ round = 3 then some .truncOp
  else if round = 5 ∨ round = 256 then some .roundAway
  else none

theorem cmathRoundOp_examples :
    cmathRoundOp 0 = some .roundEven ∧ cmathRoundOp 4 = some .roundEven ∧
    cmathRoundOp 768 = some .floorOp ∧ cmathRoundOp 2 = some .floorOp ∧
    cmathRoundOp 1024 = some .ceilOp ∧ cmathRoundOp 1 = some .ceilOp ∧
    cmathRoundOp 3072 = some .truncOp ∧ cmathRoundOp 3 = some .truncOp ∧
    cmathRoundOp 5 = some .roundAway ∧ cmathRoundOp 256 = some .roundAway := by decide

theorem cmathRoundOp_invalid :
    cmathRoundOp (-1) = none ∧ cmathRoundOp 6 = none ∧ cmathRoundOp 255 = none := by
  decide

theorem cmathRoundOp_roundEven_iff (r : Int) :
    cmathRoundOp r = some .roundEven ↔ r = 0 ∨ r = 4 := by
  unfold cmathRoundOp
  by_cases h1 : r = 0 ∨ r = 4
  · simp [h1]
  · by_cases h2 : r = 768 ∨ r = 2
    · simp [h1, h2]
    · by_cases h3 : r = 1024 ∨ r = 1
      · simp [h1, h2, h3]
      · by_cases h4 : r = 3072 ∨ r = 3
        · simp [h1, h2, h3, h4]
        · by_cases h5 : r = 5 ∨ r = 256
          · simp [h1, h2, h3, h4, h5]
          · simp [h1, h2, h3, h4, h5]

/-- C23 `fromfp` width handling: `cmath_width_in_range` clamps widths above 64
    and non-positive widths to 64 bits. -/
def cmathEffectiveBits (width : Int) : Nat :=
  if width > 64 then 64 else if width ≤ 0 then 64 else width.toNat

theorem cmathEffectiveBits_clamps :
    cmathEffectiveBits 0 = 64 ∧ cmathEffectiveBits (-5) = 64 ∧
    cmathEffectiveBits 65 = 64 ∧ cmathEffectiveBits 1000 = 64 ∧
    cmathEffectiveBits 8 = 8 ∧ cmathEffectiveBits 64 = 64 := by decide

theorem cmathEffectiveBits_le_64 (width : Int) : cmathEffectiveBits width ≤ 64 := by
  unfold cmathEffectiveBits
  by_cases h64 : width > 64
  · simp [h64]
  · by_cases hle : width ≤ 0
    · simp [h64, hle]
    · have hpos : 0 < width := by omega
      have hle64 : width ≤ 64 := by omega
      simp [h64, hle]
      omega

/-- Integral-value model of `cmath_width_in_range` (finite integral rounded
    values only; float fraction/subnormal details are abstracted). -/
def cmathWidthInRangeInt (value : Int) (width : Int) (unsigned : Bool) : Bool :=
  let bits := cmathEffectiveBits width
  let lim : Int := (2 ^ bits : Nat)
  if unsigned = true then
    decide (0 ≤ value ∧ value < lim)
  else
    let half : Int := (2 ^ (bits - 1) : Nat)
    decide (-half ≤ value ∧ value < half)

theorem cmathWidthInRange_unsigned_full (v : Int) :
    cmathWidthInRangeInt v 0 true = decide (0 ≤ v ∧ v < (2 ^ 64 : Nat)) := by
  simp [cmathWidthInRangeInt, cmathEffectiveBits]

theorem cmathWidthInRange_signed_full (v : Int) :
    cmathWidthInRangeInt v 0 false =
      decide (-(2 ^ 63 : Nat) ≤ v ∧ v < (2 ^ 63 : Nat)) := by
  simp [cmathWidthInRangeInt, cmathEffectiveBits]

theorem cmathWidthInRangeInt_zero_unsigned (width : Int) :
    cmathWidthInRangeInt 0 width true = true := by
  unfold cmathWidthInRangeInt
  simp only [ite_true]
  apply decide_eq_true
  constructor
  · omega
  · have hp : 0 < 2 ^ cmathEffectiveBits width := Nat.pow_pos (by decide)
    omega

theorem cmathWidthInRange_examples :
    cmathWidthInRangeInt 255 8 true = true ∧
    cmathWidthInRangeInt 256 8 true = false ∧
    cmathWidthInRangeInt (-1) 8 true = false ∧
    cmathWidthInRangeInt 127 8 false = true ∧
    cmathWidthInRangeInt 128 8 false = false ∧
    cmathWidthInRangeInt (-128) 8 false = true ∧
    cmathWidthInRangeInt (-129) 8 false = false ∧
    cmathWidthInRangeInt 0 0 true = true ∧
    cmathWidthInRangeInt (-1) 0 false = true ∧
    cmathWidthInRangeInt (-9223372036854775808) 0 false = true ∧
    cmathWidthInRangeInt 9223372036854775807 0 false = true ∧
    cmathWidthInRangeInt 9223372036854775808 0 false = false := by decide

theorem cmathWidthInRange_unsigned_zero :
    cmathWidthInRangeInt 0 32 true = true := by decide

/-- Values for the shared `fromfp`/`fromfpx`/`ufromfp`/`ufromfpx` path:
    `ok` carries the signed X integer bit pattern. -/
inductive CFpErr
  | negativeWidth | negativeUnsigned | outOfWidth
  deriving DecidableEq

def cmathSignedFromUnsigned (rounded : Int) : Int :=
  if (2 ^ 63 : Nat) ≤ rounded then
    INTEGER_MIN_C + (rounded - (2 ^ 63 : Nat))
  else rounded

def cmathFromfpModel (rounded : Int) (width : Int) (unsigned : Bool) :
    Except CFpErr Int :=
  if width < 0 then .error .negativeWidth
  else if unsigned = true then
    if rounded < 0 then .error .negativeUnsigned
    else if width > 0 ∧ cmathWidthInRangeInt rounded width true = false then
      .error .outOfWidth
    else .ok (cmathSignedFromUnsigned rounded)
  else
    if width > 0 ∧ cmathWidthInRangeInt rounded width false = false then
      .error .outOfWidth
    else .ok rounded

/-- `fromfpx`/`ufromfpx` raise FE_INEXACT exactly when a valid rounded result
    differs from the original value; the usual `fromfp` variants never set it. -/
def cmathInexactFlag (exact : Bool) (rounded original : Int) : Bool :=
  exact && (rounded ≠ original)

theorem cmathInexactFlag_iff (exact : Bool) (rounded original : Int) :
    cmathInexactFlag exact rounded original = true ↔ exact = true ∧ rounded ≠ original := by
  cases exact <;> simp [cmathInexactFlag]

theorem cmathFromfpModel_neg_width (rounded : Int) (width : Int) (unsigned : Bool)
    (h : width < 0) :
    cmathFromfpModel rounded width unsigned = .error .negativeWidth := by
  unfold cmathFromfpModel
  simp [h]

theorem cmathFromfpModel_unsigned_neg (rounded : Int) (width : Int)
    (hw : ¬ width < 0) (hr : rounded < 0) :
    cmathFromfpModel rounded width true = .error .negativeUnsigned := by
  unfold cmathFromfpModel
  simp [hw, hr]

theorem cmathFromfpModel_unsigned_zero (width : Int) (hw : 0 ≤ width) :
    cmathFromfpModel 0 width true = .ok 0 := by
  unfold cmathFromfpModel cmathSignedFromUnsigned
  have hnotlt : ¬ width < 0 := by omega
  have hnotneg : ¬ (0 : Int) < 0 := by decide
  have hnotbig : ¬ (2 ^ 63 : Nat) ≤ (0 : Int) := by decide
  have hcheck := cmathWidthInRangeInt_zero_unsigned width
  have hc : ¬ (width > 0 ∧ cmathWidthInRangeInt 0 width true = false) := by
    intro h; rw [hcheck] at h; simp at h
  simp [hnotlt, hnotneg, hnotbig, hc]

theorem cmathFromfpModel_signed_small (v : Int) (width : Int)
    (hw : 0 < width) (hrange : cmathWidthInRangeInt v width false = true)
    (hlt : ¬ (2 ^ 63 : Nat) ≤ v) :
    cmathFromfpModel v width false = .ok v := by
  unfold cmathFromfpModel
  have h1 : ¬ width < 0 := by omega
  simp [h1, hw, hrange]

theorem cmathFromfpModel_unsigned_high (v : Int) (width : Int)
    (hwide : width = 0) (hlow : (2 ^ 63 : Nat) ≤ v) (hhi : v < (2 ^ 64 : Nat)) :
    cmathFromfpModel v width true =
      .ok (INTEGER_MIN_C + (v - (2 ^ 63 : Nat))) := by
  subst hwide
  unfold cmathFromfpModel cmathSignedFromUnsigned
  have hw0 : ¬ (0 : Int) < 0 := by decide
  have hneg : ¬ v < 0 := by omega
  have hcheck : cmathWidthInRangeInt v 0 true = true := by
    unfold cmathWidthInRangeInt cmathEffectiveBits
    simp only [show (true = true) from rfl, if_true, show (64 > 0) from by decide,
      show ¬ ((64 : Int) ≤ 0) from by decide, if_false]
    apply decide_eq_true
    exact ⟨by omega, hhi⟩
  simp [hw0, hneg, hlow, hcheck]
  intro hlt
  omega

theorem cmathFromfpModel_unsigned_high_range (v : Int)
    (hlow : (2 ^ 63 : Nat) ≤ v) (hhi : v < (2 ^ 64 : Nat)) :
    ∃ r, cmathFromfpModel v 0 true = .ok r ∧ INTEGER_MIN_C ≤ r ∧ r < 0 := by
  have hres := cmathFromfpModel_unsigned_high v 0 rfl hlow hhi
  refine ⟨INTEGER_MIN_C + (v - (2 ^ 63 : Nat)), hres, ?_, ?_⟩
  · unfold INTEGER_MIN_C; omega
  · unfold INTEGER_MIN_C; omega

theorem cmathFromfpModel_out_of_range (v : Int) (width : Int) (unsigned : Bool)
    (hw : 0 < width) (hr : cmathWidthInRangeInt v width unsigned = false)
    (hnotneg : ¬ (unsigned = true ∧ v < 0)) :
    cmathFromfpModel v width unsigned = .error .outOfWidth := by
  unfold cmathFromfpModel
  have h1 : ¬ width < 0 := by omega
  by_cases hu : unsigned = true
  · have hnn : ¬ v < 0 := by intro hv; exact hnotneg ⟨hu, hv⟩
    have hr' : cmathWidthInRangeInt v width true = false := by simpa [hu] using hr
    simp [h1, hu, hnn, hw, hr']
  · have hu' : unsigned = false := by cases unsigned <;> simp_all
    have hr' : cmathWidthInRangeInt v width false = false := by simpa [hu'] using hr
    simp [h1, hu', hw, hr']

theorem cmathFromfpModel_unsigned_2p63 :
    cmathFromfpModel (2 ^ 63 : Nat) 0 true = .ok INTEGER_MIN_C := by
  rw [cmathFromfpModel_unsigned_high _ 0 rfl (by decide) (by decide)]
  have hz : ((2 ^ 63 : Nat) : Int) - ((2 ^ 63 : Nat) : Int) = 0 := by omega
  simp [hz]

/-! `cmath_fromfp_common` prefixes every diagnostic with the wrapper label
    (`cmath.fromfp`, `cmath.fromfpx`, `cmath.ufromfp`, `cmath.ufromfpx`). -/
def cmathStr (s : String) : List Char := s.toList

def cmathFromfpErrorMessage (label : List Char) : CFpErr → List Char
  | .negativeWidth => label ++ cmathStr ": width must not be negative"
  | .negativeUnsigned => label ++ cmathStr ": rounded value is negative"
  | .outOfWidth => label ++ cmathStr ": rounded value does not fit the requested width"

def cmathFromfpNotFiniteMessage (label : List Char) : List Char :=
  label ++ cmathStr ": argument is not finite"

def cmathFromfpLabel : List Char := cmathStr "cmath.fromfp"
def cmathFromfpxLabel : List Char := cmathStr "cmath.fromfpx"
def cmathUfromfpLabel : List Char := cmathStr "cmath.ufromfp"
def cmathUfromfpxLabel : List Char := cmathStr "cmath.ufromfpx"

theorem list_append_ne_of_ne {α : Type} {a b c : List α} (h : b ≠ c) :
    a ++ b ≠ a ++ c := by
  intro h'
  apply h
  induction a with
  | nil => exact h'
  | cons x xs ih =>
      simp only [List.cons_append, List.cons.injEq] at h'
      exact ih h'.2

theorem cmath_fromfp_error_message_prefix (label : List Char) (err : CFpErr) :
    ∃ suffix : List Char, cmathFromfpErrorMessage label err = label ++ suffix := by
  cases err <;> exact ⟨_, rfl⟩

theorem cmath_fromfp_not_finite_message_prefix (label : List Char) :
    ∃ suffix : List Char,
      cmathFromfpNotFiniteMessage label = label ++ suffix :=
  ⟨cmathStr ": argument is not finite", rfl⟩

theorem cmath_fromfp_unsigned_negative_message (label : List Char) :
    cmathFromfpErrorMessage label .negativeUnsigned =
      label ++ cmathStr ": rounded value is negative" := rfl

theorem cmath_fromfp_negative_width_message (label : List Char) :
    cmathFromfpErrorMessage label .negativeWidth =
      label ++ cmathStr ": width must not be negative" := rfl

theorem cmath_fromfp_out_of_width_message (label : List Char) :
    cmathFromfpErrorMessage label .outOfWidth =
      label ++ cmathStr ": rounded value does not fit the requested width" := rfl

theorem cmath_fromfp_message_distinct (label : List Char) :
    cmathFromfpErrorMessage label .negativeWidth ≠
      cmathFromfpErrorMessage label .negativeUnsigned ∧
    cmathFromfpErrorMessage label .negativeUnsigned ≠
      cmathFromfpErrorMessage label .outOfWidth ∧
    cmathFromfpErrorMessage label .negativeWidth ≠
      cmathFromfpErrorMessage label .outOfWidth := by
  refine ⟨?_, ?_, ?_⟩
  · apply list_append_ne_of_ne; decide
  · apply list_append_ne_of_ne; decide
  · apply list_append_ne_of_ne; decide

theorem cmath_fromfp_label_examples :
    cmathFromfpErrorMessage cmathFromfpLabel .negativeUnsigned =
      cmathStr "cmath.fromfp: rounded value is negative" ∧
    cmathFromfpErrorMessage cmathFromfpxLabel .negativeWidth =
      cmathStr "cmath.fromfpx: width must not be negative" ∧
    cmathFromfpErrorMessage cmathUfromfpLabel .outOfWidth =
      cmathStr "cmath.ufromfp: rounded value does not fit the requested width" ∧
    cmathFromfpNotFiniteMessage cmathUfromfpxLabel =
      cmathStr "cmath.ufromfpx: argument is not finite" := by decide

/-! ## `csetjmp.x` — C23 `<setjmp.h>` non-local jumps -/

inductive JmpSignal
  | jmpLong (value target thread : Int)
  deriving DecidableEq

structure JmpBuf where
  id : Int
  threadId : Int
  active : Bool
  deriving DecidableEq

/-- `csetjmp_next_id`: increment the shared counter and return the new id. -/
def csetjmpNextId (counter : Int) : Int × Int :=
  let next := counter + 1
  (next, next)

theorem csetjmpNextId_increments (c : Int) :
    (csetjmpNextId c).1 = c + 1 ∧ (csetjmpNextId c).2 = c + 1 := by
  simp [csetjmpNextId]

theorem csetjmpNextId_sequence_distinct (c : Int) :
    (csetjmpNextId c).2 < (csetjmpNextId (csetjmpNextId c).2).2 := by
  simp [csetjmpNextId]; omega

/-- Handler model for the `catch` in `csetjmp_setjmp`: `none` means the signal
    is rethrown (target/thread mismatch); `some v` is the value returned by
    `setjmp` (with C's zero-to-one adjustment). -/
def csetjmpHandleSignal (buf : JmpBuf) (sig : JmpSignal) : Option Int :=
  match sig with
  | .jmpLong v target other =>
      if target ≠ buf.id then none
      else if other ≠ buf.threadId then none
      else if v = 0 then some 1 else some v

def csetjmpNormalResult : Int := 0

theorem csetjmpHandleSignal_value (buf : JmpBuf) (v : Int) (h : v ≠ 0) :
    csetjmpHandleSignal buf (.jmpLong v buf.id buf.threadId) = some v := by
  unfold csetjmpHandleSignal
  simp [h]

theorem csetjmpHandleSignal_zero (buf : JmpBuf) :
    csetjmpHandleSignal buf (.jmpLong 0 buf.id buf.threadId) = some 1 := by
  unfold csetjmpHandleSignal
  simp

theorem csetjmpHandleSignal_wrong_target (buf : JmpBuf) (v target other : Int)
    (h : target ≠ buf.id) :
    csetjmpHandleSignal buf (.jmpLong v target other) = none := by
  unfold csetjmpHandleSignal
  simp [h]

theorem csetjmpHandleSignal_wrong_thread (buf : JmpBuf) (v other : Int)
    (h : other ≠ buf.threadId) :
    csetjmpHandleSignal buf (.jmpLong v buf.id other) = none := by
  unfold csetjmpHandleSignal
  simp [h]

theorem csetjmpNormalResult_zero : csetjmpNormalResult = 0 := rfl

/-! ## `csignal.x` — C `<signal.h>` sentinel -/

def CSIGNAL_SIG_ERR : Int := -1

def csignalSigErr : Bool × ErrKind := (false, .io_failure)

theorem csignal_sig_err_constant : CSIGNAL_SIG_ERR = -1 := rfl

theorem csignal_sig_err_failure :
    csignalSigErr.1 = false ∧ csignalSigErr.2 = .io_failure := by decide

/-! ## `cstddef.x` — byte layout, alignment and offsetof -/

def isPow2Nat (n : Nat) : Bool :=
  decide (0 < n ∧ Nat.land n (n - 1) = 0)

theorem isPow2Nat_examples :
    isPow2Nat 1 = true ∧ isPow2Nat 2 = true ∧ isPow2Nat 4 = true ∧
    isPow2Nat 8 = true ∧ isPow2Nat 64 = true ∧ isPow2Nat 0 = false ∧
    isPow2Nat 3 = false ∧ isPow2Nat 6 = false ∧ isPow2Nat 12 = false := by decide

theorem isPow2Nat_iff (n : Nat) :
    isPow2Nat n = true ↔ 0 < n ∧ Nat.land n (n - 1) = 0 := by
  unfold isPow2Nat
  exact ⟨of_decide_eq_true, decide_eq_true⟩

def alignUpNat (offset align : Nat) : Nat :=
  let rem := offset % align
  if rem = 0 then offset else offset + (align - rem)

theorem alignUpNat_pow2_aligned (offset align : Nat) (h : align > 0) :
    alignUpNat offset align % align = 0 := by
  unfold alignUpNat
  by_cases hrem : offset % align = 0
  · simp [hrem]
  · simp [hrem]
    have hlt : offset % align < align := Nat.mod_lt _ h
    have hsub : align - offset % align > 0 := by omega
    -- offset + (align - rem) ≡ offset - rem ≡ 0 (mod align)
    have hdecomp : offset = align * (offset / align) + offset % align :=
      (Nat.div_add_mod offset align).symm
    have hdiff : offset + (align - offset % align) = align * (offset / align) + align := by omega
    rw [hdiff, Nat.add_comm (align * (offset / align)) align, Nat.add_mul_mod_self_left]
    exact Nat.mod_self align

def cstddefOffsetofLoop (sizes aligns : List Nat) :
    Nat → Nat → Nat → Option Nat
  | 0, i, offset =>
      match aligns[i]? with
      | none => some offset
      | some a =>
          if a > 0 then
            if isPow2Nat a then
              let rem := offset % a
              if rem = 0 then some offset else some (offset + (a - rem))
            else none
          else some offset
  | fuel + 1, i, offset =>
      match sizes[i]?, aligns[i]? with
      | some s, some a =>
          if isPow2Nat a then
            let rem := offset % a
            let off' := if rem = 0 then offset else offset + (a - rem)
            cstddefOffsetofLoop sizes aligns fuel (i + 1) (off' + s)
          else none
      | _, _ => none

def cstddefOffsetof (sizes aligns : List Nat) (fieldIndex : Nat) : Option Nat :=
  if fieldIndex ≥ sizes.length then none
  else if aligns.length ≠ sizes.length then none
  else cstddefOffsetofLoop sizes aligns fieldIndex 0 0

theorem cstddefOffsetof_bad_index (sizes aligns : List Nat) (fi : Nat)
    (h : sizes.length ≤ fi) :
    cstddefOffsetof sizes aligns fi = none := by
  unfold cstddefOffsetof
  simp [h]

theorem cstddefOffsetof_length_mismatch (sizes aligns : List Nat) (fi : Nat)
    (hfi : fi < sizes.length) (hlen : aligns.length ≠ sizes.length) :
    cstddefOffsetof sizes aligns fi = none := by
  unfold cstddefOffsetof
  simp [Nat.not_le.mpr hfi, hlen]

theorem cstddefOffsetof_examples :
    cstddefOffsetof [1, 4, 1] [1, 4, 1] 0 = some 0 ∧
    cstddefOffsetof [1, 4, 1] [1, 4, 1] 1 = some 4 ∧
    cstddefOffsetof [1, 4, 1] [1, 4, 1] 2 = some 8 ∧
    cstddefOffsetof [1, 1] [1, 8] 1 = some 8 ∧
    cstddefOffsetof [2, 3] [2, 4] 1 = some 4 ∧
    cstddefOffsetof [1, 4] [1, 4] 2 = none ∧
    cstddefOffsetof [1, 4] [1] 1 = none ∧
    cstddefOffsetof [1, 4] [1, 3] 1 = none := by decide

def cstddefLayoutLoop (sizes aligns : List Nat) :
    Nat → Nat → Nat → Nat → Option Nat
  | 0, _, offset, maxAlign =>
      let rem := offset % maxAlign
      some (if rem = 0 then offset else offset + (maxAlign - rem))
  | fuel + 1, i, offset, maxAlign =>
      match sizes[i]?, aligns[i]? with
      | some s, some a =>
          if isPow2Nat a then
            let rem := offset % a
            let off' := if rem = 0 then offset else offset + (a - rem)
            cstddefLayoutLoop sizes aligns fuel (i + 1) (off' + s) (max maxAlign a)
          else none
      | _, _ => none

def cstddefLayoutSize (sizes aligns : List Nat) : Option Nat :=
  if aligns.length ≠ sizes.length then none
  else cstddefLayoutLoop sizes aligns sizes.length 0 0 1

theorem cstddefLayoutSize_length_mismatch (sizes aligns : List Nat)
    (h : aligns.length ≠ sizes.length) :
    cstddefLayoutSize sizes aligns = none := by
  unfold cstddefLayoutSize
  simp [h]

theorem cstddefLayoutSize_empty : cstddefLayoutSize [] [] = some 0 := by decide

theorem cstddefLayoutSize_examples :
    cstddefLayoutSize [1, 4, 1] [1, 4, 1] = some 12 ∧
    cstddefLayoutSize [1, 1] [1, 8] = some 16 ∧
    cstddefLayoutSize [4] [4] = some 4 ∧
    cstddefLayoutSize [1, 2] [1, 4] = some 8 ∧
    cstddefLayoutSize [1, 2] [1, 3] = none := by decide

theorem cstddefLayoutSize_aligned_example :
    cstddefLayoutSize [1, 1] [1, 8] = some 16 := by decide

def cstddefAlignas (alignment : Nat) : Option Nat :=
  if isPow2Nat alignment then some alignment else none

theorem cstddefAlignas_iff (a : Nat) :
    cstddefAlignas a = some a ↔ isPow2Nat a = true := by
  unfold cstddefAlignas
  by_cases h : isPow2Nat a = true <;> simp [h]

theorem cstddefAlignas_examples :
    cstddefAlignas 1 = some 1 ∧ cstddefAlignas 2 = some 2 ∧
    cstddefAlignas 8 = some 8 ∧ cstddefAlignas 0 = none ∧
    cstddefAlignas 3 = none ∧ cstddefAlignas 6 = none := by decide

def CSTDDEF_MAX_ALIGN_SIZE : Nat := 16
def CSTDDEF_MAX_ALIGNMENT : Nat := 8
def CSTDDEF_VERSION : String := "C23"

theorem cstddef_alignof_constants :
    CSTDDEF_MAX_ALIGN_SIZE = 16 ∧ CSTDDEF_MAX_ALIGNMENT = 8 ∧
    CSTDDEF_VERSION = "C23" := by decide

/-! ## `cstdver.x` — C23 feature-test/version constants -/

def CSTDVER_VERSION : Int := 202311
def CSTDVER_LIB_EXT1 : Int := 202311
def CSTDVER_WANT_LIB_EXT1 : Int := 1

def cstdverHeaderVersion (header : List Char) : Option Int :=
  if header = ['c','o','m','p','l','e','x'] || header = ['l','i','m','i','t','s'] ||
     header = ['m','a','t','h'] || header = ['s','t','d','a','r','g'] ||
     header = ['s','t','d','a','t','o','m','i','c'] || header = ['s','t','d','b','i','t'] ||
     header = ['s','t','d','c','k','d','i','n','t'] || header = ['s','t','d','d','e','f'] ||
     header = ['s','t','d','i','n','t'] || header = ['s','t','d','i','o'] ||
     header = ['s','t','d','l','i','b'] || header = ['s','t','r','i','n','g'] ||
     header = ['t','g','m','a','t','h'] || header = ['t','i','m','e'] ||
     header = ['u','c','h','a','r'] then some 202311
  else none

theorem cstdverHeaderVersion_accepts :
    cstdverHeaderVersion ['m','a','t','h'] = some 202311 ∧
    cstdverHeaderVersion ['s','t','d','i','o'] = some 202311 ∧
    cstdverHeaderVersion ['u','c','h','a','r'] = some 202311 ∧
    cstdverHeaderVersion ['f','u','t','u','r','e'] = none := by decide

theorem cstdver_constants :
    CSTDVER_VERSION = 202311 ∧ CSTDVER_LIB_EXT1 = 202311 ∧
    CSTDVER_WANT_LIB_EXT1 = 1 := by decide

def cstdverEndianNative (endian : List Char) : List Char :=
  if endian = ['b','i','g'] then ['b','i','g'] else ['l','i','t','t','l','e']

theorem cstdverEndianNative_examples :
    cstdverEndianNative ['b','i','g'] = ['b','i','g'] ∧
    cstdverEndianNative ['l','i','t','t','l','e'] = ['l','i','t','t','l','e'] ∧
    cstdverEndianNative ['m','i','d'] = ['l','i','t','t','l','e'] := by decide

/-! ## `fenv.x` — floating-point environment translations -/

inductive FenvPlat | windows | unixArm64 | unixX86
  deriving DecidableEq

def FENV_ALL_EXCEPT : Nat := 61
def FENV_INVALID : Nat := 1
def FENV_DIVBYZERO : Nat := 4
def FENV_OVERFLOW : Nat := 8
def FENV_UNDERFLOW : Nat := 16
def FENV_INEXACT : Nat := 32
def FENV_TONEAREST : Int := 0
def FENV_DOWNWARD : Int := 768
def FENV_UPWARD : Int := 1024
def FENV_TOWARDZERO : Int := 3072
def FENV_DEC_TONEAREST : Int := 0
def FENV_DEC_DOWNWARD : Int := 1
def FENV_DEC_TOWARDZERO : Int := 2
def FENV_DEC_UPWARD : Int := 3

theorem fenv_exception_constants :
    FENV_INVALID = 1 ∧ FENV_DIVBYZERO = 4 ∧ FENV_OVERFLOW = 8 ∧
    FENV_UNDERFLOW = 16 ∧ FENV_INEXACT = 32 ∧ FENV_ALL_EXCEPT = 61 := by decide

/-- The fixed `ALL_EXCEPT` mask is exactly the union of the five named
    flags; unused bit 2 is not set. -/
theorem fenv_all_except_matches_named_flags :
    FENV_INVALID + FENV_DIVBYZERO + FENV_OVERFLOW + FENV_UNDERFLOW + FENV_INEXACT = 61 ∧
    FENV_ALL_EXCEPT = 61 ∧ (FENV_ALL_EXCEPT / 2) % 2 = 0 := by decide

def fenvBit (m bit : Nat) : Bool := (m / bit) % 2 = 1

def fenvToPlatformExcept (plat : FenvPlat) (mask : Nat) : Nat :=
  if plat = .windows then
    (if fenvBit mask 1 then 16 else 0) + (if fenvBit mask 4 then 8 else 0) +
    (if fenvBit mask 8 then 4 else 0) + (if fenvBit mask 16 then 2 else 0) +
    (if fenvBit mask 32 then 1 else 0)
  else mask % 64

def fenvFromPlatformExcept (plat : FenvPlat) (pmask : Nat) : Nat :=
  if plat = .windows then
    (if fenvBit pmask 16 then 1 else 0) + (if fenvBit pmask 8 then 4 else 0) +
    (if fenvBit pmask 4 then 8 else 0) + (if fenvBit pmask 2 then 16 else 0) +
    (if fenvBit pmask 1 then 32 else 0)
  else pmask % 64

theorem fenvExcept_roundtrip_nonwindows (plat : FenvPlat) (h : plat ≠ .windows)
    (mask : Nat) :
    fenvFromPlatformExcept plat (fenvToPlatformExcept plat mask) = mask % 64 := by
  unfold fenvFromPlatformExcept fenvToPlatformExcept
  simp [h, Nat.mod_mod]

theorem fenvExcept_windows_examples :
    fenvToPlatformExcept .windows 0 = 0 ∧
    fenvToPlatformExcept .windows 1 = 16 ∧
    fenvToPlatformExcept .windows 4 = 8 ∧
    fenvToPlatformExcept .windows 8 = 4 ∧
    fenvToPlatformExcept .windows 16 = 2 ∧
    fenvToPlatformExcept .windows 32 = 1 ∧
    fenvToPlatformExcept .windows 61 = 31 ∧
    fenvToPlatformExcept .windows 63 = 31 ∧
    fenvFromPlatformExcept .windows 0 = 0 ∧
    fenvFromPlatformExcept .windows 16 = 1 ∧
    fenvFromPlatformExcept .windows 8 = 4 ∧
    fenvFromPlatformExcept .windows 4 = 8 ∧
    fenvFromPlatformExcept .windows 2 = 16 ∧
    fenvFromPlatformExcept .windows 1 = 32 ∧
    fenvFromPlatformExcept .windows 31 = 61 := by decide

theorem fenvExcept_windows_all_quirk :
    fenvFromPlatformExcept .windows (fenvToPlatformExcept .windows 63) = 61 := by decide

theorem fenvExcept_nonwindows_examples :
    fenvToPlatformExcept .unixX86 63 = 63 ∧
    fenvFromPlatformExcept .unixX86 63 = 63 ∧
    fenvToPlatformExcept .unixArm64 70 = 6 ∧
    fenvFromPlatformExcept .unixArm64 70 = 6 := by decide

def fenvToPlatformRound (plat : FenvPlat) (mode : Int) : Int :=
  match plat with
  | .windows =>
      if mode = 0 then 0
      else if mode = 768 then 256
      else if mode = 1024 then 512
      else if mode = 3072 then 768
      else -1
  | .unixArm64 =>
      if mode = 0 then 0
      else if mode = 1024 then 4194304
      else if mode = 768 then 8388608
      else if mode = 3072 then 12582912
      else -1
  | .unixX86 =>
      if mode = 0 then 0
      else if mode = 768 then 1024
      else if mode = 1024 then 2048
      else if mode = 3072 then 3072
      else -1

def fenvFromPlatformRound (plat : FenvPlat) (pmode : Int) : Int :=
  match plat with
  | .windows =>
      if pmode = 0 then 0
      else if pmode = 256 then 768
      else if pmode = 512 then 1024
      else if pmode = 768 then 3072
      else pmode
  | .unixArm64 =>
      if pmode = 0 then 0
      else if pmode = 4194304 then 1024
      else if pmode = 8388608 then 768
      else if pmode = 12582912 then 3072
      else pmode
  | .unixX86 =>
      if pmode = 0 then 0
      else if pmode = 1024 then 768
      else if pmode = 2048 then 1024
      else if pmode = 3072 then 3072
      else pmode

theorem fenvRound_to_platform_examples :
    fenvToPlatformRound .windows 0 = 0 ∧
    fenvToPlatformRound .windows 768 = 256 ∧
    fenvToPlatformRound .windows 1024 = 512 ∧
    fenvToPlatformRound .windows 3072 = 768 ∧
    fenvToPlatformRound .unixArm64 0 = 0 ∧
    fenvToPlatformRound .unixArm64 1024 = 4194304 ∧
    fenvToPlatformRound .unixArm64 768 = 8388608 ∧
    fenvToPlatformRound .unixArm64 3072 = 12582912 ∧
    fenvToPlatformRound .unixX86 0 = 0 ∧
    fenvToPlatformRound .unixX86 768 = 1024 ∧
    fenvToPlatformRound .unixX86 1024 = 2048 ∧
    fenvToPlatformRound .unixX86 3072 = 3072 := by decide

theorem fenvRound_roundtrip (plat : FenvPlat) (mode : Int)
    (h : mode = 0 ∨ mode = 768 ∨ mode = 1024 ∨ mode = 3072) :
    fenvFromPlatformRound plat (fenvToPlatformRound plat mode) = mode := by
  cases plat <;> rcases h with h0 | h1 | h2 | h3 <;> subst mode <;> decide

theorem fenvRound_invalid_mode (plat : FenvPlat) (mode : Int)
    (h : mode ≠ 0 ∧ mode ≠ 768 ∧ mode ≠ 1024 ∧ mode ≠ 3072) :
    fenvToPlatformRound plat mode = -1 := by
  cases plat <;> unfold fenvToPlatformRound <;>
    simp [h.1, h.2.1, h.2.2.1, h.2.2.2]

theorem fenvFromPlatformRound_unknown_examples :
    fenvFromPlatformRound .windows 999 = 999 ∧
    fenvFromPlatformRound .unixArm64 999 = 999 ∧
    fenvFromPlatformRound .unixX86 999 = 999 := by decide

def fenvDecimalToRound (mode : Int) : Int :=
  if mode = 0 then 0
  else if mode = 1 then 768
  else if mode = 2 then 3072
  else if mode = 3 then 1024
  else -1

def fenvRoundToDecimal (mode : Int) : Int :=
  if mode = 768 then 1
  else if mode = 3072 then 2
  else if mode = 1024 then 3
  else 0

theorem fenvDecimal_roundtrip :
    fenvRoundToDecimal (fenvDecimalToRound 0) = 0 ∧
    fenvRoundToDecimal (fenvDecimalToRound 1) = 1 ∧
    fenvRoundToDecimal (fenvDecimalToRound 2) = 2 ∧
    fenvRoundToDecimal (fenvDecimalToRound 3) = 3 := by decide

theorem fenvDecimal_invalid :
    fenvDecimalToRound 4 = -1 ∧ fenvDecimalToRound (-1) = -1 := by decide

theorem fenvRoundToDecimal_default (mode : Int)
    (h1 : mode ≠ 768) (h2 : mode ≠ 3072) (h3 : mode ≠ 1024) :
    fenvRoundToDecimal mode = 0 := by
  unfold fenvRoundToDecimal
  simp [h1, h2, h3]

/-- `fenv_set_except_flag` captures `flag.handle & mask & ALL_EXCEPT`; `none`
    in the model means no bits to re-raise. -/
def fenvWantedFlag (handle mask : Nat) : Nat :=
  Nat.land (Nat.land handle mask) 63

theorem fenvWantedFlag_examples :
    fenvWantedFlag 5 7 = 5 ∧ fenvWantedFlag 16 15 = 0 ∧
    fenvWantedFlag 63 63 = 63 ∧ fenvWantedFlag 32 4 = 0 := by decide

theorem fenvWantedFlag_le_mask (handle mask : Nat) :
    fenvWantedFlag handle mask ≤ mask := by
  unfold fenvWantedFlag
  exact Nat.le_trans Nat.and_le_left Nat.and_le_right

theorem fenv_test_except_flag_examples :
    Nat.land 5 (Nat.land 7 63) = 5 ∧ Nat.land 5 (Nat.land 2 63) = 0 := by decide

/-! ## `fenvx.x` — ties-away rounding direction -/

inductive FenvxOp | tiesAway | toEven | down | up | toZero
  deriving DecidableEq

def FENVX_TONEARESTFROMZERO : Int := 256
def FENVX_DOWNWARD : Int := 768
def FENVX_TONEAREST : Int := 0
def FENVX_UPWARD : Int := 1024
def FENVX_TOWARDZERO : Int := 3072

def fenvxRoundOp (mode : Int) : Option FenvxOp :=
  if mode = 256 then some .tiesAway
  else if mode = 0 then some .toEven
  else if mode = 768 then some .down
  else if mode = 1024 then some .up
  else if mode = 3072 then some .toZero
  else none

def fenvxIsTiesAway (mode : Int) : Bool := decide (mode = 256)

theorem fenvxRoundOp_examples :
    fenvxRoundOp 256 = some .tiesAway ∧ fenvxRoundOp 0 = some .toEven ∧
    fenvxRoundOp 768 = some .down ∧ fenvxRoundOp 1024 = some .up ∧
    fenvxRoundOp 3072 = some .toZero ∧ fenvxRoundOp 5 = none := by decide

theorem fenvxIsTiesAway_iff (mode : Int) :
    fenvxIsTiesAway mode = true ↔ mode = 256 := by
  unfold fenvxIsTiesAway
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem fenvxIsTiesAway_unique_op (mode : Int) :
    fenvxIsTiesAway mode = true ↔ fenvxRoundOp mode = some .tiesAway := by
  unfold fenvxIsTiesAway fenvxRoundOp
  by_cases h : mode = 256
  · simp [h]
  · by_cases h0 : mode = 0
    · simp [h, h0]
    · by_cases h2 : mode = 768
      · simp [h, h0, h2]
      · by_cases h3 : mode = 1024
        · simp [h, h0, h2, h3]
        · by_cases h4 : mode = 3072
          · simp [h, h0, h2, h3, h4]
          · simp [h, h0, h2, h3, h4]

theorem fenvx_round_modes_distinct :
    FENVX_TONEARESTFROMZERO ≠ FENVX_TONEAREST ∧
    FENVX_TONEARESTFROMZERO ≠ FENVX_DOWNWARD ∧
    FENVX_TONEARESTFROMZERO ≠ FENVX_UPWARD ∧
    FENVX_TONEARESTFROMZERO ≠ FENVX_TOWARDZERO := by decide

/-! ## `stdint.x` — fixed-width names and pass-through conversions -/

def stdintInt8 (v : Int) : Int := v
def stdintInt16 (v : Int) : Int := v
def stdintInt32 (v : Int) : Int := v
def stdintInt64 (v : Int) : Int := v
def stdintUint8 (v : Int) : Int := v
def stdintUint16 (v : Int) : Int := v
def stdintUint32 (v : Int) : Int := v
def stdintUint64 (v : Int) : Int := v
def stdintIntmax (v : Int) : Int := v
def stdintUintmax (v : Int) : Int := v

theorem stdint_conversions_identity (v : Int) :
    stdintInt8 v = v ∧ stdintInt16 v = v ∧ stdintInt32 v = v ∧
    stdintInt64 v = v ∧ stdintUint8 v = v ∧ stdintUint16 v = v ∧
    stdintUint32 v = v ∧ stdintUint64 v = v ∧
    stdintIntmax v = v ∧ stdintUintmax v = v := by
  simp [stdintInt8, stdintInt16, stdintInt32, stdintInt64, stdintUint8,
    stdintUint16, stdintUint32, stdintUint64, stdintIntmax, stdintUintmax]

theorem stdint_uint8_no_truncation :
    stdintUint8 300 = 300 ∧ stdintUint8 (-1) = -1 ∧
    stdintInt8 200 = 200 := by decide

def STDINT_VERSION : String := "C23"

theorem stdint_version : STDINT_VERSION = "C23" := rfl

/-! ## `cthreads.x` — C `<threads.h>` pure contracts -/

def cthreadsThrdEqual (a b : List Nat) : Bool :=
  match a, b with
  | [], _ => false
  | _, [] => false
  | x :: _, y :: _ => decide (x = y)

theorem cthreadsThrdEqual_refl_nonempty (x : Nat) (xs : List Nat) :
    cthreadsThrdEqual (x :: xs) (x :: xs) = true := by
  simp [cthreadsThrdEqual]

theorem cthreadsThrdEqual_empty (b : List Nat) :
    cthreadsThrdEqual [] b = false := by
  cases b <;> simp [cthreadsThrdEqual]

theorem cthreadsThrdEqual_head_iff (xs ys : List Nat) (x y : Nat) :
    cthreadsThrdEqual (x :: xs) (y :: ys) = true ↔ x = y := by
  unfold cthreadsThrdEqual
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem cthreadsThrdEqual_symm (a b : List Nat) :
    cthreadsThrdEqual a b = cthreadsThrdEqual b a := by
  cases a with
  | nil => cases b <;> simp [cthreadsThrdEqual]
  | cons x xs =>
      cases b with
      | nil => simp [cthreadsThrdEqual]
      | cons y ys =>
          simp [cthreadsThrdEqual]
          exact eq_comm

def cthreadsSleepStatus (secondsWhole nanoseconds : Int) : Int :=
  if nanoseconds < 0 ∨ nanoseconds ≥ 1000000000 then -1
  else if secondsWhole < 0 then -1
  else
    let total := secondsWhole * 1000000000 + nanoseconds
    if total < 0 then -1 else 0

theorem cthreadsSleepStatus_bad_ns (sec ns : Int)
    (h : ns < 0 ∨ ns ≥ 1000000000) :
    cthreadsSleepStatus sec ns = -1 := by
  unfold cthreadsSleepStatus
  simp [h]

theorem cthreadsSleepStatus_neg_seconds (sec ns : Int)
    (hns : ¬ (ns < 0 ∨ ns ≥ 1000000000)) (hsec : sec < 0) :
    cthreadsSleepStatus sec ns = -1 := by
  unfold cthreadsSleepStatus
  simp [hns, hsec]

theorem cthreadsSleepStatus_ok (sec ns : Int)
    (hns0 : 0 ≤ ns) (hns1 : ns < 1000000000) (hsec : 0 ≤ sec) :
    cthreadsSleepStatus sec ns = 0 := by
  unfold cthreadsSleepStatus
  have h1 : ¬ (ns < 0 ∨ ns ≥ 1000000000) := by omega
  have h2 : ¬ sec < 0 := by omega
  have h3 : ¬ sec * 1000000000 + ns < 0 := by omega
  simp [h1, h2, h3]

theorem cthreadsSleepStatus_examples :
    cthreadsSleepStatus 0 0 = 0 ∧
    cthreadsSleepStatus 0 999999999 = 0 ∧
    cthreadsSleepStatus 2 500 = 0 ∧
    cthreadsSleepStatus 0 1000000000 = -1 ∧
    cthreadsSleepStatus 0 (-1) = -1 ∧
    cthreadsSleepStatus (-1) 0 = -1 := by decide

/-- Fixed fractional-second duration: the source now splits `seconds` into
    whole seconds and a fractional nanosecond remainder instead of truncating
    the float to whole seconds. -/
def cthreadsSleepTotalNanoseconds (wholeSeconds fractionNanoseconds nanoseconds : Int) : Int :=
  wholeSeconds * 1000000000 + fractionNanoseconds + nanoseconds

theorem cthreads_sleep_total_preserves_fraction :
    cthreadsSleepTotalNanoseconds 1 250000000 0 = 1250000000 ∧
    cthreadsSleepTotalNanoseconds 2 999999999 1 = 3000000000 ∧
    cthreadsSleepTotalNanoseconds 1 0 500 = 1000000500 := by decide

theorem cthreads_sleep_fractional_nonneg (wholeSeconds fractionNanoseconds nanoseconds : Int)
    (hf0 : 0 ≤ fractionNanoseconds) (hf1 : fractionNanoseconds < 1000000000)
    (hns0 : 0 ≤ nanoseconds) (hns1 : nanoseconds < 1000000000) (hsec : 0 ≤ wholeSeconds) :
    0 ≤ cthreadsSleepTotalNanoseconds wholeSeconds fractionNanoseconds nanoseconds := by
  unfold cthreadsSleepTotalNanoseconds
  omega

def CTHREADS_MAX_TSS_KEYS : Nat := 64

def cthreadsTssCreateIndex (slotCount : Nat) : Option Nat :=
  if slotCount ≥ CTHREADS_MAX_TSS_KEYS then none else some slotCount

theorem cthreadsTssCreateIndex_examples :
    cthreadsTssCreateIndex 0 = some 0 ∧
    cthreadsTssCreateIndex 63 = some 63 ∧
    cthreadsTssCreateIndex 64 = none ∧
    cthreadsTssCreateIndex 100 = none := by decide

theorem cthreadsTssCreateIndex_ok_lt (slots idx : Nat)
    (h : cthreadsTssCreateIndex slots = some idx) : idx < 64 := by
  unfold cthreadsTssCreateIndex at h
  by_cases hge : slots ≥ CTHREADS_MAX_TSS_KEYS
  · simp [hge] at h
  · simp [hge] at h
    subst h
    unfold CTHREADS_MAX_TSS_KEYS at hge
    omega

abbrev TssEntry := Nat × Int × Bool

/-- Active-entry lookup matching the source loop (`tss_get` skips inactive
    entries and returns the first active match). -/
def tssLookupActive : List TssEntry → Nat → Option Int
  | [], _ => none
  | (t, v, a) :: rest, tid =>
      if t = tid then (if a = true then some v else none) else tssLookupActive rest tid

/-- Update-first or append update for `tss_set`.  Under the source's unique
    thread-entry invariant (the constructor only appends when absent, and
    existing entries are updated in place) this matches the source's
    update-all-matching loop. -/
def tssSetEntry : List TssEntry → Nat → Int → List TssEntry
  | [], tid, v => [(tid, v, true)]
  | (t, w, a) :: rest, tid, v =>
      if t = tid then (t, v, true) :: rest
      else (t, w, a) :: tssSetEntry rest tid v

def tssDeactivate : List TssEntry → Nat → List TssEntry
  | [], _ => []
  | (t, v, a) :: rest, tid =>
      if t = tid then (t, v, false) :: rest
      else (t, v, a) :: tssDeactivate rest tid

theorem tssLookupActive_set_same (es : List TssEntry) (tid : Nat) (v : Int) :
    tssLookupActive (tssSetEntry es tid v) tid = some v := by
  induction es with
  | nil => simp [tssSetEntry, tssLookupActive]
  | cons e rest ih =>
      rcases e with ⟨t, w, a⟩
      by_cases h : t = tid
      · simp [tssSetEntry, tssLookupActive, h]
      · simp [tssSetEntry, tssLookupActive, h, ih]

theorem tssLookupActive_set_other (es : List TssEntry) (tid tid2 : Nat) (v : Int)
    (hne : tid2 ≠ tid) :
    tssLookupActive (tssSetEntry es tid v) tid2 = tssLookupActive es tid2 := by
  induction es with
  | nil => simp [tssSetEntry, tssLookupActive, hne.symm]
  | cons e rest ih =>
      rcases e with ⟨t, w, a⟩
      have hne_tid : tid ≠ tid2 := fun he => hne he.symm
      by_cases h : t = tid
      · have ht2 : t ≠ tid2 := by
          intro h2
          exact hne (h2.symm.trans h)
        simp [tssSetEntry, tssLookupActive, h, ht2, hne_tid]
      · by_cases ht2 : t = tid2
        · simp [tssSetEntry, tssLookupActive, h, ht2, hne, hne_tid]
        · simp [tssSetEntry, tssLookupActive, h, ht2, ih]

theorem tssLookupActive_deactivate_same (es : List TssEntry) (tid : Nat) :
    tssLookupActive (tssDeactivate es tid) tid = none := by
  induction es with
  | nil => simp [tssDeactivate, tssLookupActive]
  | cons e rest ih =>
      rcases e with ⟨t, v, a⟩
      by_cases h : t = tid
      · simp [tssDeactivate, tssLookupActive, h]
      · simp [tssDeactivate, tssLookupActive, h, ih]

theorem tssLookupActive_append_new (es : List TssEntry) (tid : Nat) (v : Int)
    (h : ∀ e ∈ es, e.1 ≠ tid) :
    tssLookupActive (es ++ [(tid, v, true)]) tid = some v := by
  induction es with
  | nil => simp [tssLookupActive]
  | cons e rest ih =>
      rcases e with ⟨t, w, a⟩
      have ht : t ≠ tid := h (t, w, a) (by simp)
      have hrest : ∀ e ∈ rest, e.1 ≠ tid := by
        intro e he; exact h e (by simp [he])
      simp [tssLookupActive, ht, ih hrest]

def cthreadsTssGet (stores : List (List TssEntry)) (key : Nat) (tid : Nat) : Option Int :=
  match stores[key]? with
  | none => none
  | some es => tssLookupActive es tid

theorem cthreadsTssGet_invalid_key (stores : List (List TssEntry)) (key tid : Nat)
    (h : stores.length ≤ key) :
    cthreadsTssGet stores key tid = none := by
  unfold cthreadsTssGet
  simp [List.getElem?_eq_none h]

def cthreadsMtxKindValid (kind : Int) : Bool :=
  decide (kind = 0 ∨ kind = 1 ∨ kind = 2)

theorem cthreadsMtxKindValid_iff (kind : Int) :
    cthreadsMtxKindValid kind = true ↔ kind = 0 ∨ kind = 1 ∨ kind = 2 := by
  unfold cthreadsMtxKindValid
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem cthreadsMtxKindValid_examples :
    cthreadsMtxKindValid 0 = true ∧ cthreadsMtxKindValid 1 = true ∧
    cthreadsMtxKindValid 2 = true ∧ cthreadsMtxKindValid (-1) = false ∧
    cthreadsMtxKindValid 3 = false := by decide


/-! ## `cstdio.x` — pure printf/scanf parsing, padding and scanning helpers -/

def cstdioIsFlag (c : Char) : Bool :=
  c = '-' || c = '+' || c = ' ' || c = '#' || c = '0'

def cstdioFlagCore : List Char → List Char × Nat
  | [] => ([], 0)
  | c :: cs =>
      if cstdioIsFlag c then
        let r := cstdioFlagCore cs
        (c :: r.1, r.2 + 1)
      else ([], 0)

def cstdioParseFlags (spec : List Char) (start : Nat) : List Char × Nat :=
  let r := cstdioFlagCore (spec.drop start)
  (r.1, start + r.2)

theorem cstdioFlagCore_len (l : List Char) :
    (cstdioFlagCore l).1.length = (cstdioFlagCore l).2 := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
      unfold cstdioFlagCore
      by_cases h : cstdioIsFlag c = true
      · simp [h, ih]
      · simp [h]

theorem cstdioFlagCore_valid (l : List Char) :
    ∀ c ∈ (cstdioFlagCore l).1, cstdioIsFlag c = true := by
  induction l with
  | nil => simp [cstdioFlagCore]
  | cons c cs ih =>
      unfold cstdioFlagCore
      by_cases h : cstdioIsFlag c = true
      · simp only [h, if_true]
        intro x hx
        rcases List.mem_cons.mp hx with rfl | hmem
        · exact h
        · exact ih x hmem
      · simp [h]

theorem cstdioFlagCore_prefix (l : List Char) :
    ∃ rest, l = (cstdioFlagCore l).1 ++ rest := by
  induction l with
  | nil => exact ⟨[], rfl⟩
  | cons c cs ih =>
      by_cases h : cstdioIsFlag c = true
      · rcases ih with ⟨rest, hrest⟩
        refine ⟨rest, ?_⟩
        have hc : cstdioFlagCore (c :: cs) = (c :: (cstdioFlagCore cs).1, (cstdioFlagCore cs).2 + 1) := by
          rw [cstdioFlagCore.eq_2]
          simp [h]
        have h1 : c :: cs = c :: ((cstdioFlagCore cs).1 ++ rest) := congrArg (List.cons c) hrest
        calc
          c :: cs = c :: ((cstdioFlagCore cs).1 ++ rest) := h1
          _ = (c :: (cstdioFlagCore cs).1) ++ rest := rfl
          _ = (cstdioFlagCore (c :: cs)).1 ++ rest := by rw [hc]
      · have hc : cstdioFlagCore (c :: cs) = ([], 0) := by
          rw [cstdioFlagCore.eq_2]
          simp [h]
        rw [hc]
        exact ⟨c :: cs, rfl⟩

theorem cstdioParseFlags_valid (spec : List Char) (start : Nat) :
    ∀ c ∈ (cstdioParseFlags spec start).1, cstdioIsFlag c = true :=
  cstdioFlagCore_valid (spec.drop start)

theorem cstdioParseFlags_advance (spec : List Char) (start : Nat) :
    (cstdioParseFlags spec start).2 =
      start + (cstdioParseFlags spec start).1.length := by
  unfold cstdioParseFlags
  have h := cstdioFlagCore_len (spec.drop start)
  rw [h]

theorem cstdioParseFlags_examples :
    cstdioParseFlags ['-', '+', '0', 'x'] 0 = (['-', '+', '0'], 3) ∧
    cstdioParseFlags ['x', '-', '0'] 0 = ([], 0) ∧
    cstdioParseFlags ['a', '#', '#', '9'] 1 = (['#', '#'], 3) ∧
    cstdioParseFlags ['-', ' '] 5 = ([], 5) := by decide

def cstdioDigitCore : List Char → Nat × Nat
  | [] => (0, 0)
  | c :: cs =>
      let code := c.toNat
      if 48 ≤ code ∧ code ≤ 57 then
        let r := cstdioDigitCore cs
        ((code - 48) * 10 ^ r.2 + r.1, r.2 + 1)
      else (0, 0)

def cstdioParseSize (spec : List Char) (start : Nat) : Int × Nat :=
  match spec.drop start with
  | [] => (-2, start)
  | '*' :: _ => (-1, start + 1)
  | c :: cs =>
      let code := c.toNat
      if 48 ≤ code ∧ code ≤ 57 then
        let r := cstdioDigitCore (c :: cs)
        (Int.ofNat r.1, start + r.2)
      else (-2, start)

theorem cstdioParseSize_empty_suffix (spec : List Char) (start : Nat)
    (h : spec.drop start = []) :
    cstdioParseSize spec start = (-2, start) := by
  unfold cstdioParseSize
  simp [h]

theorem cstdioParseSize_star_head (cs : List Char) :
    cstdioParseSize ('*' :: cs) 0 = (-1, 1) := by
  simp [cstdioParseSize]

theorem cstdioParseSize_examples :
    cstdioParseSize ['1','2','3','x'] 0 = (123, 3) ∧
    cstdioParseSize ['0','0','1','2'] 0 = (12, 4) ∧
    cstdioParseSize ['1','2','3'] 1 = (23, 3) ∧
    cstdioParseSize ['x'] 0 = (-2, 0) ∧
    cstdioParseSize ['1','2','3'] 4 = (-2, 4) ∧
    cstdioParseSize ['*','1'] 0 = (-1, 1) := by decide

def cstdioParseLength (spec : List Char) (start : Nat) : Int × Nat :=
  match spec.drop start with
  | [] => (0, start)
  | 'h' :: 'h' :: _ => (1, start + 2)
  | 'h' :: _ => (2, start + 1)
  | 'l' :: 'l' :: _ => (3, start + 2)
  | 'l' :: _ => (4, start + 1)
  | 'j' :: _ => (5, start + 1)
  | 'z' :: _ => (6, start + 1)
  | 't' :: _ => (7, start + 1)
  | 'L' :: _ => (8, start + 1)
  | _ => (0, start)

theorem cstdioParseLength_hh (cs : List Char) :
    cstdioParseLength ('h' :: 'h' :: cs) 0 = (1, 2) := by simp [cstdioParseLength]

theorem cstdioParseLength_h_single :
    cstdioParseLength ['h'] 0 = (2, 1) := by decide

theorem cstdioParseLength_h (c : Char) (cs : List Char) (h : c ≠ 'h') :
    cstdioParseLength ('h' :: c :: cs) 0 = (2, 1) := by
  simp [cstdioParseLength, h]

theorem cstdioParseLength_ll (cs : List Char) :
    cstdioParseLength ('l' :: 'l' :: cs) 0 = (3, 2) := by simp [cstdioParseLength]

theorem cstdioParseLength_l (c : Char) (cs : List Char) (h : c ≠ 'l') :
    cstdioParseLength ('l' :: c :: cs) 0 = (4, 1) := by
  simp [cstdioParseLength, h]

theorem cstdioParseLength_examples :
    cstdioParseLength ['j'] 0 = (5, 1) ∧
    cstdioParseLength ['z'] 0 = (6, 1) ∧
    cstdioParseLength ['t'] 0 = (7, 1) ∧
    cstdioParseLength ['L'] 0 = (8, 1) ∧
    cstdioParseLength ['x'] 0 = (0, 0) ∧
    cstdioParseLength ['l'] 0 = (4, 1) ∧
    cstdioParseLength ['h'] 0 = (2, 1) := by decide

def cstdioHasFlag : List Char → Char → Bool
  | [], _ => false
  | c :: cs, f => if c = f then true else cstdioHasFlag cs f

theorem cstdioHasFlag_iff (flags : List Char) (f : Char) :
    cstdioHasFlag flags f = true ↔ f ∈ flags := by
  induction flags with
  | nil => simp [cstdioHasFlag]
  | cons c cs ih =>
      by_cases h : c = f
      · subst h
        simp [cstdioHasFlag]
      · have hfc : f ≠ c := fun hf => h hf.symm
        simp [cstdioHasFlag, h, hfc, ih]

def cstdioSplitLead : List Char → List Char × List Char
  | [] => ([], [])
  | c :: rest =>
      if c = '-' ∨ c = '+' ∨ c = ' ' then ([c], rest) else ([], c :: rest)

def cstdioSplitBase (rest : List Char) : List Char × List Char :=
  match rest with
  | '0' :: x :: tail =>
      if x = 'x' ∨ x = 'X' ∨ x = 'b' ∨ x = 'B' then (['0', x], tail) else ([], rest)
  | _ => ([], rest)

def cstdioPadZero (text : List Char) (missing : Nat) : List Char :=
  let lead := (cstdioSplitLead text).1
  let rest1 := (cstdioSplitLead text).2
  let base := (cstdioSplitBase rest1).1
  let rest2 := (cstdioSplitBase rest1).2
  lead ++ base ++ List.replicate missing '0' ++ rest2

def cstdioPad (text : List Char) (flags : List Char) (width : Nat)
    (zeroOk : Bool) : List Char :=
  let len := text.length
  if width ≤ len then text
  else
    let missing := width - len
    if cstdioHasFlag flags '-' then text ++ List.replicate missing ' '
    else if zeroOk = true ∧ cstdioHasFlag flags '0' = true then cstdioPadZero text missing
    else List.replicate missing ' ' ++ text

theorem cstdioSplitLead_len (text : List Char) :
    (cstdioSplitLead text).1.length + (cstdioSplitLead text).2.length = text.length := by
  cases text with
  | nil => simp [cstdioSplitLead]
  | cons c rest =>
      unfold cstdioSplitLead
      by_cases h : c = '-' ∨ c = '+' ∨ c = ' '
      · simp [h]; omega
      · simp [h]

theorem cstdioSplitBase_len (rest : List Char) :
    (cstdioSplitBase rest).1.length + (cstdioSplitBase rest).2.length = rest.length := by
  cases rest with
  | nil => simp [cstdioSplitBase]
  | cons c r =>
      cases r with
      | nil => simp [cstdioSplitBase]
      | cons x tail =>
          by_cases hc : c = '0'
          · subst hc
            unfold cstdioSplitBase
            by_cases hx : x = 'x' ∨ x = 'X' ∨ x = 'b' ∨ x = 'B'
            · simp [hx]; omega
            · simp [hx]
          · unfold cstdioSplitBase
            simp [hc]

theorem cstdioPadZero_length (text : List Char) (missing : Nat) :
    (cstdioPadZero text missing).length = text.length + missing := by
  have h1 := cstdioSplitLead_len text
  have h2 := cstdioSplitBase_len (cstdioSplitLead text).2
  simp only [cstdioPadZero, List.length_append, List.length_replicate]
  omega

theorem cstdioPad_noop (text : List Char) (flags : List Char) (width : Nat)
    (zeroOk : Bool) (h : width ≤ text.length) :
    cstdioPad text flags width zeroOk = text := by
  unfold cstdioPad
  simp [h]

theorem cstdioPad_left (text : List Char) (flags : List Char) (width : Nat)
    (zeroOk : Bool) (hgt : text.length < width)
    (hleft : cstdioHasFlag flags '-' = true) :
    cstdioPad text flags width zeroOk =
      text ++ List.replicate (width - text.length) ' ' := by
  unfold cstdioPad
  have hle : ¬ width ≤ text.length := by omega
  simp [hle, hleft]

theorem cstdioPad_right (text : List Char) (flags : List Char) (width : Nat)
    (zeroOk : Bool) (hgt : text.length < width)
    (hleft : cstdioHasFlag flags '-' = false)
    (hzero : ¬ (zeroOk = true ∧ cstdioHasFlag flags '0' = true)) :
    cstdioPad text flags width zeroOk =
      List.replicate (width - text.length) ' ' ++ text := by
  unfold cstdioPad
  have hle : ¬ width ≤ text.length := by omega
  simp [hle, hleft, hzero]

theorem cstdioPad_length (text : List Char) (flags : List Char) (width : Nat)
    (zeroOk : Bool) :
    (cstdioPad text flags width zeroOk).length = max width text.length := by
  unfold cstdioPad
  by_cases hle : width ≤ text.length
  · simp [hle]
  · have hgt : text.length < width := by omega
    by_cases hleft : cstdioHasFlag flags '-' = true
    · simp [hle, hleft, List.length_append, List.length_replicate]
      omega
    · by_cases hz : zeroOk = true ∧ cstdioHasFlag flags '0' = true
      · have hnotleft : cstdioHasFlag flags '-' = false := by
          cases h : cstdioHasFlag flags '-' <;> simp_all
        simp [hle, hleft, hz, cstdioPadZero_length]
        omega
      · simp [hle, hleft, hz, List.length_append, List.length_replicate]
        omega

theorem cstdioPad_examples :
    cstdioPad ['-','1','2','3'] ['0'] 6 true = ['-','0','0','1','2','3'] ∧
    cstdioPad ['0','x','1','f'] ['0'] 8 true = ['0','x','0','0','0','0','1','f'] ∧
    cstdioPad ['4','2'] [] 5 true = [' ',' ',' ','4','2'] ∧
    cstdioPad ['4','2'] ['0'] 5 false = [' ',' ',' ','4','2'] ∧
    cstdioPad ['a','b'] ['-'] 4 true = ['a','b',' ',' '] ∧
    cstdioPad ['a','b'] [] 2 true = ['a','b'] ∧
    cstdioPad [] ['0'] 3 true = ['0','0','0'] := by decide

def cstdioStripFractionZeros (text : List Char) : List Char :=
  if cstdioHasFlag text '.' then
    let stripped := (text.reverse.dropWhile (fun c => c = '0')).reverse
    let trimmed :=
      if stripped.length > 0 ∧ stripped.getLast? = some '.' then stripped.dropLast else stripped
    if trimmed.isEmpty then text else trimmed
  else text

theorem cstdioStripFractionZeros_no_dot (text : List Char)
    (h : cstdioHasFlag text '.' = false) :
    cstdioStripFractionZeros text = text := by
  unfold cstdioStripFractionZeros
  simp [h]

theorem cstdioStripFractionZeros_examples :
    cstdioStripFractionZeros ['1','.','2','3','0','0'] = ['1','.','2','3'] ∧
    cstdioStripFractionZeros ['1','.','0','0','0'] = ['1'] ∧
    cstdioStripFractionZeros ['1','.'] = ['1'] ∧
    cstdioStripFractionZeros ['1','0','0'] = ['1','0','0'] ∧
    cstdioStripFractionZeros ['0','.','0','0','0'] = ['0'] ∧
    cstdioStripFractionZeros ['.','0','0'] = ['.','0','0'] ∧
    cstdioStripFractionZeros ['.'] = ['.'] ∧
    cstdioStripFractionZeros [] = [] := by decide

def cstdioTrimHexDotted (stripped : List Char) : List Char :=
  if stripped.length > 1 ∧ stripped.getLast? = some '.' then stripped.dropLast else stripped

def cstdioTrimHexTail (tail : List Char) : List Char :=
  let stripped := (tail.reverse.dropWhile (fun c => c = '0')).reverse
  let dotted := cstdioTrimHexDotted stripped
  if dotted.length ≤ 1 then [] else dotted

theorem cstdioTrimHexTail_examples :
    cstdioTrimHexTail ['a','b','0','0'] = ['a','b'] ∧
    cstdioTrimHexTail ['a','b','.','0','0'] = ['a','b'] ∧
    cstdioTrimHexTail ['a','0','0','0'] = [] ∧
    cstdioTrimHexTail ['0','0','0'] = [] ∧
    cstdioTrimHexTail ['a','.','0','0'] = [] ∧
    cstdioTrimHexTail ['a','b','c'] = ['a','b','c'] ∧
    cstdioTrimHexTail ['a','.','.'] = ['a','.'] ∧
    cstdioTrimHexTail [] = [] := by decide

theorem list_dropWhile_length_le {α : Type} (p : α → Bool) :
    ∀ l : List α, (l.dropWhile p).length ≤ l.length
  | [] => by simp
  | a :: as => by
      unfold List.dropWhile
      by_cases hp : p a = true
      · simp only [hp, if_true]
        have ih := list_dropWhile_length_le p as
        simp only [List.length_cons]
        omega
      · simp [hp]

theorem cstdioTrimHexDotted_length_le (s : List Char) :
    (cstdioTrimHexDotted s).length ≤ s.length := by
  unfold cstdioTrimHexDotted
  by_cases h : s.length > 1 ∧ s.getLast? = some '.'
  · simp only [h, ite_true]
    simp [List.length_dropLast]
  · simp [h]

theorem cstdioTrimHexTail_length_le (tail : List Char) :
    (cstdioTrimHexTail tail).length ≤ tail.length := by
  unfold cstdioTrimHexTail
  have hstrip :
      ((tail.reverse.dropWhile (fun c => c = '0')).reverse).length ≤ tail.length := by
    have h := list_dropWhile_length_le (fun c : Char => c = '0') tail.reverse
    simp only [List.length_reverse] at h
    simpa [List.length_reverse] using h
  have hdot := cstdioTrimHexDotted_length_le
    ((tail.reverse.dropWhile (fun c => c = '0')).reverse)
  by_cases hsmall :
      (cstdioTrimHexDotted ((tail.reverse.dropWhile (fun c => c = '0')).reverse)).length ≤ 1
  · simp [hsmall]
  · simp only [hsmall, ite_false]
    omega

def cstdioIsSpace (ch : Char) : Bool :=
  decide (ch.toNat = 32 ∨ (9 ≤ ch.toNat ∧ ch.toNat ≤ 13))

theorem cstdioIsSpace_iff (ch : Char) :
    cstdioIsSpace ch = true ↔ ch.toNat = 32 ∨ (9 ≤ ch.toNat ∧ ch.toNat ≤ 13) := by
  unfold cstdioIsSpace
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem cstdioIsSpace_examples :
    cstdioIsSpace ' ' = true ∧ cstdioIsSpace '\t' = true ∧
    cstdioIsSpace '\n' = true ∧ cstdioIsSpace '\r' = true ∧
    cstdioIsSpace 'a' = false ∧ cstdioIsSpace '0' = false ∧
    cstdioIsSpace '!' = false := by decide

def cstdioScanSkipSpaceGo (text : List Char) : Nat → Nat → Nat
  | 0, i => i
  | fuel + 1, i =>
      match text[i]? with
      | some c => if cstdioIsSpace c then cstdioScanSkipSpaceGo text fuel (i + 1) else i
      | none => i

def cstdioScanSkipSpace (text : List Char) (start : Nat) : Nat :=
  cstdioScanSkipSpaceGo text (text.length - start) start

theorem cstdioScanSkipSpace_examples :
    cstdioScanSkipSpace [' ','\t','\n',' ','x'] 0 = 4 ∧
    cstdioScanSkipSpace ['a','b','c'] 0 = 0 ∧
    cstdioScanSkipSpace ['a','b','c'] 1 = 1 ∧
    cstdioScanSkipSpace [' ',' ',' '] 0 = 3 ∧
    cstdioScanSkipSpace [' ',' ',' '] 2 = 3 ∧
    cstdioScanSkipSpace ['a'] 5 = 5 := by decide

theorem cstdioScanSkipSpaceGo_bounds (text : List Char) :
    ∀ (fuel i : Nat), i + fuel = text.length →
      i ≤ cstdioScanSkipSpaceGo text fuel i ∧
      cstdioScanSkipSpaceGo text fuel i ≤ text.length
  | 0, i, h => by
      simp [cstdioScanSkipSpaceGo]
      omega
  | fuel + 1, i, h => by
      simp only [cstdioScanSkipSpaceGo]
      by_cases hi : i < text.length
      · have hget : text[i]? = some text[i] := List.getElem?_eq_getElem hi
        simp [hget]
        by_cases hs : cstdioIsSpace text[i] = true
        · simp only [hs, if_true]
          have hrec := cstdioScanSkipSpaceGo_bounds text fuel (i + 1) (by omega)
          omega
        · have hsf : cstdioIsSpace text[i] = false := by
            cases hh : cstdioIsSpace text[i] <;> simp_all
          simp [hsf]
          omega
      · have hnone : text[i]? = none := List.getElem?_eq_none (by omega)
        simp [hnone]
        omega

theorem cstdioScanSkipSpace_bounds (text : List Char) (start : Nat)
    (h : start ≤ text.length) :
    start ≤ cstdioScanSkipSpace text start ∧
    cstdioScanSkipSpace text start ≤ text.length := by
  unfold cstdioScanSkipSpace
  exact cstdioScanSkipSpaceGo_bounds text (text.length - start) start (by omega)

def cstdioHexValue (ch : Char) : Int :=
  let code := ch.toNat
  if 48 ≤ code ∧ code ≤ 57 then Int.ofNat (code - 48)
  else if 97 ≤ code ∧ code ≤ 102 then Int.ofNat (code - 87)
  else if 65 ≤ code ∧ code ≤ 70 then Int.ofNat (code - 55)
  else -1

theorem cstdioHexValue_examples :
    cstdioHexValue '0' = 0 ∧ cstdioHexValue '9' = 9 ∧
    cstdioHexValue 'a' = 10 ∧ cstdioHexValue 'f' = 15 ∧
    cstdioHexValue 'A' = 10 ∧ cstdioHexValue 'F' = 15 ∧
    cstdioHexValue 'g' = -1 ∧ cstdioHexValue 'G' = -1 ∧
    cstdioHexValue ' ' = -1 := by decide

theorem cstdioHexValue_range (ch : Char) :
    cstdioHexValue ch = -1 ∨ (0 ≤ cstdioHexValue ch ∧ cstdioHexValue ch < 16) := by
  unfold cstdioHexValue
  by_cases h1 : 48 ≤ ch.toNat ∧ ch.toNat ≤ 57
  · simp [h1]; omega
  · by_cases h2 : 97 ≤ ch.toNat ∧ ch.toNat ≤ 102
    · simp [h1, h2]; omega
    · by_cases h3 : 65 ≤ ch.toNat ∧ ch.toNat ≤ 70
      · simp [h1, h2, h3]; omega
      · simp [h1, h2, h3]

def cstdioDigitVal (ch : Char) : Int :=
  let code := ch.toNat
  if 48 ≤ code ∧ code ≤ 57 then Int.ofNat (code - 48)
  else if 97 ≤ code ∧ code ≤ 122 then Int.ofNat (code - 87)
  else if 65 ≤ code ∧ code ≤ 90 then Int.ofNat (code - 55)
  else -1

theorem cstdioDigitVal_examples :
    cstdioDigitVal '0' = 0 ∧ cstdioDigitVal '9' = 9 ∧
    cstdioDigitVal 'a' = 10 ∧ cstdioDigitVal 'z' = 35 ∧
    cstdioDigitVal 'A' = 10 ∧ cstdioDigitVal 'Z' = 35 ∧
    cstdioDigitVal '@' = -1 ∧ cstdioDigitVal '[' = -1 := by decide

def cstdioRadixCore (rest : List Char) (base : Nat) : Nat × Nat :=
  if base = 0 then
    match rest with
    | ['0'] => (10, 0)
    | '0' :: 'x' :: c :: _ => if cstdioHexValue c ≥ 0 then (16, 2) else (8, 0)
    | '0' :: 'X' :: c :: _ => if cstdioHexValue c ≥ 0 then (16, 2) else (8, 0)
    | '0' :: 'o' :: c :: _ =>
        if 0 ≤ cstdioHexValue c ∧ cstdioHexValue c < 8 then (8, 2) else (8, 0)
    | '0' :: 'O' :: c :: _ =>
        if 0 ≤ cstdioHexValue c ∧ cstdioHexValue c < 8 then (8, 2) else (8, 0)
    | '0' :: 'b' :: c :: _ => if c = '0' ∨ c = '1' then (2, 2) else (2, 0)
    | '0' :: 'B' :: c :: _ => if c = '0' ∨ c = '1' then (2, 2) else (2, 0)
    | '0' :: 'b' :: [] => (2, 0)
    | '0' :: 'B' :: [] => (2, 0)
    | '0' :: _ :: _ => (8, 0)
    | _ => (10, 0)
  else if base = 16 then
    match rest with
    | '0' :: 'x' :: c :: _ => if cstdioHexValue c ≥ 0 then (16, 2) else (16, 0)
    | '0' :: 'X' :: c :: _ => if cstdioHexValue c ≥ 0 then (16, 2) else (16, 0)
    | _ => (16, 0)
  else (base, 0)

def cstdioScanPrefix (text : List Char) (start : Nat) (base : Nat) :
    Nat × Nat × Bool :=
  match text.drop start with
  | '+' :: t =>
      let r := cstdioRadixCore t base
      (r.1, start + 1 + r.2, false)
  | '-' :: t =>
      let r := cstdioRadixCore t base
      (r.1, start + 1 + r.2, true)
  | rest =>
      let r := cstdioRadixCore rest base
      (r.1, start + r.2, false)

def cstdioScanDigitsGo (text : List Char) (start radix maxWidth : Nat) :
    Nat → Nat → Nat → Nat → Nat × Nat × Nat
  | 0, i, acc, count => (acc, i, count)
  | fuel + 1, i, acc, count =>
      if 0 < maxWidth ∧ maxWidth ≤ i - start then (acc, i, count)
      else
        match text[i]? with
        | none => (acc, i, count)
        | some c =>
            let d := cstdioDigitVal c
            if 0 ≤ d ∧ d < Int.ofNat radix then
              cstdioScanDigitsGo text start radix maxWidth fuel (i + 1)
                (acc * radix + d.toNat) (count + 1)
            else (acc, i, count)

def cstdioScanIntegerAt (text : List Char) (start : Nat) (base maxWidth : Nat) :
    Int × Nat × Bool :=
  let pre := cstdioScanPrefix text start base
  let radix := pre.1
  let pos := pre.2.1
  let neg := pre.2.2
  let r := cstdioScanDigitsGo text start radix maxWidth text.length pos 0 0
  if r.2.2 = 0 then (0, start, false)
  else ((if neg then -Int.ofNat r.1 else Int.ofNat r.1), r.2.1, true)

theorem cstdioScanPrefix_examples :
    cstdioScanPrefix ['1','2'] 0 10 = (10, 0, false) ∧
    cstdioScanPrefix ['-','1','2'] 0 10 = (10, 1, true) ∧
    cstdioScanPrefix ['+','1','2'] 0 10 = (10, 1, false) ∧
    cstdioScanPrefix ['0','x','1','f'] 0 0 = (16, 2, false) ∧
    cstdioScanPrefix ['0','x'] 0 0 = (8, 0, false) ∧
    cstdioScanPrefix ['0','o','7'] 0 0 = (8, 2, false) ∧
    cstdioScanPrefix ['0','o','9'] 0 0 = (8, 0, false) ∧
    cstdioScanPrefix ['0','b','1'] 0 0 = (2, 2, false) ∧
    cstdioScanPrefix ['0','b','2'] 0 0 = (2, 0, false) ∧
    cstdioScanPrefix ['0','9'] 0 0 = (8, 0, false) ∧
    cstdioScanPrefix ['0','1','2'] 0 0 = (8, 0, false) ∧
    cstdioScanPrefix ['0'] 0 0 = (10, 0, false) ∧
    cstdioScanPrefix ['0','x','1'] 0 16 = (16, 2, false) ∧
    cstdioScanPrefix ['0','x'] 0 16 = (16, 0, false) ∧
    cstdioScanPrefix ['-','0','x','1'] 0 0 = (16, 3, true) := by decide

theorem cstdioScanIntegerAt_examples :
    cstdioScanIntegerAt ['1','2','3'] 0 10 0 = (123, 3, true) ∧
    cstdioScanIntegerAt ['-','4','2'] 0 10 0 = (-42, 3, true) ∧
    cstdioScanIntegerAt ['+','7','x'] 0 10 0 = (7, 2, true) ∧
    cstdioScanIntegerAt ['0','x','1','f'] 0 0 0 = (31, 4, true) ∧
    cstdioScanIntegerAt ['0','x'] 0 0 0 = (0, 1, true) ∧
    cstdioScanIntegerAt ['0','b','1','0','1'] 0 0 0 = (5, 5, true) ∧
    cstdioScanIntegerAt ['0','o','1','7'] 0 0 0 = (15, 4, true) ∧
    cstdioScanIntegerAt ['0','9'] 0 0 0 = (0, 1, true) ∧
    cstdioScanIntegerAt [' ','1','2'] 0 10 0 = (0, 0, false) ∧
    cstdioScanIntegerAt ['1','2','3','4'] 0 10 2 = (12, 2, true) ∧
    cstdioScanIntegerAt ['1','2','3','4'] 0 10 0 = (1234, 4, true) ∧
    cstdioScanIntegerAt ['0','x','1','0'] 0 16 0 = (16, 4, true) ∧
    cstdioScanIntegerAt ['0','x'] 0 16 0 = (0, 1, true) ∧
    cstdioScanIntegerAt ['a','b','c'] 0 16 0 = (2748, 3, true) ∧
    cstdioScanIntegerAt ['1','2','a'] 0 10 0 = (12, 2, true) ∧
    cstdioScanIntegerAt ['+'] 0 10 0 = (0, 0, false) := by decide


/-! ## `cstdlib.x` — allocation, division, exit handlers, search and bounds -/

def CSTDLIB_EXIT_SUCCESS : Int := 0
def CSTDLIB_EXIT_FAILURE : Int := 1
def CSTDLIB_RAND_MAX : Int := 4294967295
def CSTDLIB_MB_CUR_MAX : Int := 4
def CSTDLIB_ALIGN_MAX : Int := 16
def CSTDLIB_CONSTRAINT_IGNORE : Int := 1
def CSTDLIB_CONSTRAINT_ABORT : Int := 2
def INTEGER_MAX_STDLIB : Int := 9223372036854775807

def cstdlibZeroBuffer (size : Int) : Option (List Nat) :=
  if size < 0 then none else some (List.replicate size.toNat 0)

theorem cstdlibZeroBuffer_negative (size : Int) (h : size < 0) :
    cstdlibZeroBuffer size = none := by
  unfold cstdlibZeroBuffer
  simp [h]

theorem cstdlibZeroBuffer_spec (size : Int) (h : 0 ≤ size) :
    cstdlibZeroBuffer size = some (List.replicate size.toNat 0) := by
  unfold cstdlibZeroBuffer
  simp [show ¬ size < 0 by omega]

theorem cstdlibZeroBuffer_length (size : Int) (h : 0 ≤ size) :
    ∃ data, cstdlibZeroBuffer size = some data ∧ data.length = size.toNat := by
  refine ⟨List.replicate size.toNat 0, cstdlibZeroBuffer_spec size h, ?_⟩
  simp

theorem cstdlibZeroBuffer_all_zero (size : Int) (h : 0 ≤ size)
    (x : Nat) (hx : x ∈ (List.replicate size.toNat 0 : List Nat)) : x = 0 := by
  simp at hx
  exact hx.2

def cstdlibCalloc (count size : Int) : Option (List Nat) :=
  if count < 0 ∨ size < 0 then none
  else if count ≠ 0 ∧ size > INTEGER_MAX_STDLIB / count then none
  else cstdlibZeroBuffer (count * size)

theorem cstdlibCalloc_negative (count size : Int)
    (h : count < 0 ∨ size < 0) :
    cstdlibCalloc count size = none := by
  unfold cstdlibCalloc
  simp [h]

theorem cstdlibCalloc_examples :
    cstdlibCalloc 2 3 = some [0, 0, 0, 0, 0, 0] ∧
    cstdlibCalloc 0 5 = some [] ∧
    cstdlibCalloc 5 0 = some [] ∧
    cstdlibCalloc (-1) 5 = none ∧
    cstdlibCalloc 2 (-3) = none ∧
    cstdlibCalloc 2 9223372036854775807 = none := by decide

def cstdlibRealloc (data : List Nat) (newSize : Int) : Option (List Nat) :=
  if newSize < 0 then none
  else if newSize.toNat ≤ data.length then some (data.take newSize.toNat)
  else some (data ++ List.replicate (newSize.toNat - data.length) 0)

theorem cstdlibRealloc_negative (data : List Nat) (newSize : Int)
    (h : newSize < 0) :
    cstdlibRealloc data newSize = none := by
  unfold cstdlibRealloc
  simp [h]

theorem cstdlibRealloc_length (data : List Nat) (newSize : Int) (h : 0 ≤ newSize) :
    ∃ out, cstdlibRealloc data newSize = some out ∧ out.length = newSize.toNat := by
  unfold cstdlibRealloc
  have hnot : ¬ newSize < 0 := by omega
  by_cases hn : newSize.toNat ≤ data.length
  · refine ⟨data.take newSize.toNat, ?_, ?_⟩
    · simp [hnot, hn]
    · simp [List.length_take]
      omega
  · refine ⟨data ++ List.replicate (newSize.toNat - data.length) 0, ?_, ?_⟩
    · simp [hnot, hn]
    · simp [List.length_append, List.length_replicate]
      omega

theorem cstdlibRealloc_same_length (data : List Nat) :
    cstdlibRealloc data (data.length : Int) = some data := by
  unfold cstdlibRealloc
  have hnot : ¬ (data.length : Int) < 0 := by omega
  have hto : (data.length : Int).toNat = data.length := by omega
  simp [hnot, hto, List.take_length]

theorem cstdlibRealloc_grow (data : List Nat) (k : Nat) :
    cstdlibRealloc data ((data.length + k : Nat) : Int) =
      some (data ++ List.replicate k 0) := by
  unfold cstdlibRealloc
  have hnot : ¬ ((data.length + k : Nat) : Int) < 0 := by omega
  have hto : ((data.length + k : Nat) : Int).toNat = data.length + k := by omega
  rw [if_neg hnot]
  simp only [hto]
  by_cases hk : k = 0
  · subst hk
    rw [if_pos (by omega : data.length + 0 ≤ data.length)]
    simp [List.take_length]
  · have hkpos : 0 < k := Nat.pos_of_ne_zero hk
    have hgt : ¬ (data.length + k ≤ data.length) := by omega
    rw [if_neg hgt]
    have hsub : data.length + k - data.length = k := by omega
    rw [hsub]

theorem cstdlibRealloc_examples :
    cstdlibRealloc [1,2,3] 2 = some [1,2] ∧
    cstdlibRealloc [1,2] 4 = some [1,2,0,0] ∧
    cstdlibRealloc [1,2] 0 = some [] ∧
    cstdlibRealloc [1,2] (-1) = none := by decide

def cstdlibMemalignment (size : Int) : Int :=
  if size ≤ 0 then 0 else if size ≥ 16 then 16 else 8

theorem cstdlibMemalignment_range (size : Int) :
    cstdlibMemalignment size = 0 ∨ cstdlibMemalignment size = 8 ∨
    cstdlibMemalignment size = 16 := by
  unfold cstdlibMemalignment
  by_cases h0 : size ≤ 0
  · simp [h0]
  · by_cases h16 : size ≥ 16
    · simp [h0, h16]
    · simp [h0, h16]

theorem cstdlibMemalignment_examples :
    cstdlibMemalignment 0 = 0 ∧ cstdlibMemalignment (-4) = 0 ∧
    cstdlibMemalignment 1 = 8 ∧ cstdlibMemalignment 15 = 8 ∧
    cstdlibMemalignment 16 = 16 ∧ cstdlibMemalignment 100 = 16 := by decide

def cstdlibDiv (numer denom : Int) : Option (Int × Int) :=
  cDivMod numer denom

def cstdlibLdiv (numer denom : Int) : Option (Int × Int) := cstdlibDiv numer denom
def cstdlibLldiv (numer denom : Int) : Option (Int × Int) := cstdlibDiv numer denom

theorem cstdlibDiv_zero (numer : Int) : cstdlibDiv numer 0 = none :=
  cDivMod_zero_denom numer

theorem cstdlibDiv_min_neg_one :
    cstdlibDiv INTEGER_MIN_C (-1) = some (INTEGER_MIN_C, 0) := by
  unfold cstdlibDiv
  exact cDivMod_min_neg_one

theorem cstdlibDiv_spec (n d : Int) (hd : d ≠ 0)
    (hmin : ¬ (n = INTEGER_MIN_C ∧ d = -1)) :
    ∃ q r, cstdlibDiv n d = some (q, r) ∧ q * d + r = n :=
  cDivMod_spec n d hd hmin

theorem cstdlibDiv_examples :
    cstdlibDiv 7 3 = some (2, 1) ∧ cstdlibDiv (-7) 3 = some (-2, -1) ∧
    cstdlibDiv 7 (-3) = some (-2, 1) ∧ cstdlibDiv (-7) (-3) = some (2, -1) := by decide

theorem cstdlibLdiv_eq (n d : Int) : cstdlibLdiv n d = cstdlibDiv n d := rfl
theorem cstdlibLldiv_eq (n d : Int) : cstdlibLldiv n d = cstdlibDiv n d := rfl

def cstdlibRunExitHandlers (handlers : List Nat) : List Nat := handlers.reverse

theorem cstdlibRunExitHandlers_empty : cstdlibRunExitHandlers [] = [] := rfl

theorem cstdlibRunExitHandlers_lifo (handlers : List Nat) (h : Nat) :
    cstdlibRunExitHandlers (handlers ++ [h]) =
      h :: cstdlibRunExitHandlers handlers := by
  unfold cstdlibRunExitHandlers
  simp [List.reverse_append]

theorem cstdlibRunExitHandlers_length (handlers : List Nat) :
    (cstdlibRunExitHandlers handlers).length = handlers.length := by
  unfold cstdlibRunExitHandlers
  simp [List.length_reverse]

def cstdlibSetConstraint (current handler : Int) : Int × Int := (handler, current)

theorem cstdlibSetConstraint_spec (current handler : Int) :
    (cstdlibSetConstraint current handler).1 = handler ∧
    (cstdlibSetConstraint current handler).2 = current := by
  simp [cstdlibSetConstraint]

theorem cstdlibSetConstraint_chain :
    (cstdlibSetConstraint (cstdlibSetConstraint 0 1).1 2).2 = 1 ∧
    (cstdlibSetConstraint (cstdlibSetConstraint 0 1).1 2).1 = 2 := by decide

inductive CstdlibGetenvOutcome where
  | ok (value : List Char)
  | tooSmall (needed : Nat)
  deriving DecidableEq

def cstdlibGetenvS (value : Option (List Char)) (destSize : Int) :
    CstdlibGetenvOutcome :=
  match value with
  | none => .ok []
  | some text =>
      let needed := text.length + 1
      if destSize ≤ 0 ∨ (needed : Int) > destSize then .tooSmall needed
      else .ok text

theorem cstdlibGetenvS_missing (destSize : Int) :
    cstdlibGetenvS none destSize = .ok [] := rfl

theorem cstdlibGetenvS_nonpos (text : List Char) (destSize : Int)
    (h : destSize ≤ 0) :
    cstdlibGetenvS (some text) destSize = .tooSmall (text.length + 1) := by
  unfold cstdlibGetenvS
  simp [h]

theorem cstdlibGetenvS_fits (text : List Char) (destSize : Int)
    (hfit : text.length + 1 ≤ destSize.toNat) :
    cstdlibGetenvS (some text) destSize = .ok text := by
  unfold cstdlibGetenvS
  have h1 : ¬ destSize ≤ 0 := by omega
  have hdnat : (destSize.toNat : Int) = destSize := Int.toNat_of_nonneg (by omega)
  have hfitInt : (text.length : Int) + 1 ≤ destSize := by
    have hNat : ((text.length + 1 : Nat) : Int) ≤ destSize := by
      rw [← hdnat]
      exact Int.ofNat_le.mpr hfit
    simpa using hNat
  have h2 : ¬ (text.length : Int) + 1 > destSize := by omega
  simp [h1, h2]

theorem cstdlibGetenvS_too_small (text : List Char) (destSize : Int)
    (hd : 0 < destSize) (hsmall : destSize.toNat < text.length + 1) :
    cstdlibGetenvS (some text) destSize = .tooSmall (text.length + 1) := by
  unfold cstdlibGetenvS
  have h1 : ¬ destSize ≤ 0 := by omega
  have hdnat : (destSize.toNat : Int) = destSize := Int.toNat_of_nonneg (by omega)
  have hsmallInt : destSize < (text.length : Int) + 1 := by
    have hNat : destSize < ((text.length + 1 : Nat) : Int) := by
      rw [← hdnat]
      exact Int.ofNat_lt.mpr hsmall
    simpa using hNat
  have h2 : (text.length : Int) + 1 > destSize := hsmallInt
  simp [h1, h2]

theorem cstdlibGetenvS_examples :
    cstdlibGetenvS none 0 = .ok [] ∧
    cstdlibGetenvS (some ['a','b']) 0 = .tooSmall 3 ∧
    cstdlibGetenvS (some ['a','b']) 3 = .ok ['a','b'] ∧
    cstdlibGetenvS (some ['a','b']) 4 = .ok ['a','b'] ∧
    cstdlibGetenvS (some ['a','b']) 2 = .tooSmall 3 := by decide

def cstdlibWctombS (destSize : Int) (encoded : List Char) : Option (List Char) :=
  if (encoded.length : Int) > destSize then none else some encoded

theorem cstdlibWctombS_spec (destSize : Int) (encoded : List Char) :
    cstdlibWctombS destSize encoded = some encoded ↔
      (encoded.length : Int) ≤ destSize := by
  unfold cstdlibWctombS
  by_cases h : (encoded.length : Int) > destSize
  · simp [h] <;> omega
  · simp [h] <;> omega

theorem cstdlibWctombS_examples :
    cstdlibWctombS 1 ['a'] = some ['a'] ∧
    cstdlibWctombS 0 ['a'] = none ∧
    cstdlibWctombS 2 ['a','b'] = some ['a','b'] ∧
    cstdlibWctombS 1 ['a','b'] = none := by decide

def cstdlibMbstowcsS (destSize : Int) (text : List Char) : Option (List Char) :=
  if ((text.length + 1 : Nat) : Int) > destSize then none else some text

def cstdlibWcstombsS (destSize : Int) (text : List Char) : Option (List Char) :=
  cstdlibMbstowcsS destSize text

theorem cstdlibMbstowcsS_spec (destSize : Int) (text : List Char) :
    cstdlibMbstowcsS destSize text = some text ↔
      ((text.length + 1 : Nat) : Int) ≤ destSize := by
  unfold cstdlibMbstowcsS
  by_cases h : ((text.length + 1 : Nat) : Int) > destSize
  · simp [h] <;> omega
  · simp [h] <;> omega

theorem cstdlibWcstombsS_eq (destSize : Int) (text : List Char) :
    cstdlibWcstombsS destSize text = cstdlibMbstowcsS destSize text := rfl

theorem cstdlibMbstowcsS_examples :
    cstdlibMbstowcsS 3 ['a','b'] = some ['a','b'] ∧
    cstdlibMbstowcsS 2 ['a','b'] = none ∧
    cstdlibMbstowcsS 1 [] = some [] ∧
    cstdlibMbstowcsS 0 [] = none := by decide

def cstdlibCompareNat (a b : Nat) : Int :=
  if a < b then -1 else if b < a then 1 else 0

def cstdlibBsearchGo (items : List Nat) (key : Nat)
    (cmp : Nat → Nat → Int) : Nat → Nat → Nat → Option Nat
  | 0, _, _ => none
  | fuel + 1, low, high =>
      if low ≥ high then none
      else
        match items[low + (high - low) / 2]? with
        | none => none
        | some v =>
            if cmp key v < 0 then
              cstdlibBsearchGo items key cmp fuel low (low + (high - low) / 2)
            else if cmp key v > 0 then
              cstdlibBsearchGo items key cmp fuel (low + (high - low) / 2 + 1) high
            else some (low + (high - low) / 2)

theorem cstdlibBsearchGo_sound (items : List Nat) (key : Nat)
    (cmp : Nat → Nat → Int) :
    ∀ (fuel low high i : Nat),
      cstdlibBsearchGo items key cmp fuel low high = some i →
      ∃ v, items[i]? = some v ∧ cmp key v = 0 := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high i h
      simp [cstdlibBsearchGo] at h
  | succ fuel ih =>
      intro low high i h
      unfold cstdlibBsearchGo at h
      by_cases hge : low ≥ high
      · simp [hge] at h
      · simp only [hge, if_false] at h
        cases hget : items[low + (high - low) / 2]? with
        | none =>
            simp [hget] at h
        | some v =>
            simp only [hget] at h
            by_cases hlt : cmp key v < 0
            · simp only [hlt, if_true] at h
              exact ih low (low + (high - low) / 2) i h
            · have hge0 : ¬ cmp key v < 0 := hlt
              simp only [hge0, if_false] at h
              by_cases hgt : cmp key v > 0
              · simp only [hgt, if_true] at h
                exact ih (low + (high - low) / 2 + 1) high i h
              · have hzero : cmp key v = 0 := by
                  have : ¬ cmp key v > 0 := hgt
                  omega
                simp only [hgt, if_false] at h
                injection h with hi
                subst hi
                exact ⟨v, hget, hzero⟩

def cstdlibBsearchIntegers (items : List Nat) (key : Nat) : Option Nat :=
  cstdlibBsearchGo items key cstdlibCompareNat items.length 0 items.length

theorem cstdlibBsearchIntegers_sound (items : List Nat) (key i : Nat)
    (h : cstdlibBsearchIntegers items key = some i) :
    items[i]? = some key := by
  have hs := cstdlibBsearchGo_sound items key cstdlibCompareNat items.length 0 items.length i h
  rcases hs with ⟨v, hv, hcmp⟩
  have hEq : key = v := by
    unfold cstdlibCompareNat at hcmp
    by_cases hlt : key < v
    · simp [hlt] at hcmp
    · by_cases hgt : v < key
      · simp [hlt, hgt] at hcmp
      · simp only [hlt, hgt, if_false] at hcmp
        omega
  rw [hv]
  exact congrArg some hEq.symm

theorem cstdlibBsearch_s_integers_examples :
    cstdlibBsearchIntegers [1,3,5,7] 5 = some 2 ∧
    cstdlibBsearchIntegers [1,3,5,7] 1 = some 0 ∧
    cstdlibBsearchIntegers [1,3,5,7] 7 = some 3 ∧
    cstdlibBsearchIntegers [1,3,5,7] 4 = none ∧
    cstdlibBsearchIntegers [1,3,5,7] 9 = none ∧
    cstdlibBsearchIntegers [] 1 = none := by decide


/-! ## `cwchar.x` — wide character / multibyte helpers -/

inductive CwErr | invalidInput | invalidData | outOfRange
  deriving DecidableEq

inductive CwResult (α : Type) where
  | ok (value : α)
  | error (err : CwErr)
  deriving DecidableEq

def CWCHAR_WEOF : Int := -1
def CWCHAR_WCHAR_UTF8 : Int := 1
def CWCHAR_WCHAR_UTF16 : Int := 2
def CWCHAR_WCHAR_UTF32 : Int := 4
def CWCHAR_MB_UTF8 : Int := 1
def CWCHAR_MB_UTF16 : Int := 2
def CWCHAR_MB_UTF32 : Int := 4

theorem cwchar_constants :
    CWCHAR_WEOF = -1 ∧ CWCHAR_WCHAR_UTF8 = 1 ∧ CWCHAR_WCHAR_UTF16 = 2 ∧
    CWCHAR_WCHAR_UTF32 = 4 ∧ CWCHAR_MB_UTF8 = 1 ∧ CWCHAR_MB_UTF16 = 2 ∧
    CWCHAR_MB_UTF32 = 4 := by decide

structure CwMbState where
  pending : Nat
  hasPending : Bool
  deriving DecidableEq

def cwcharMbstateZero : CwMbState := { pending := 0, hasPending := false }

def cwcharMbsinit (s : CwMbState) : Bool := decide (s.hasPending = false)

theorem cwcharMbsinit_zero : cwcharMbsinit cwcharMbstateZero = true := by decide

theorem cwcharMbsinit_iff (s : CwMbState) :
    cwcharMbsinit s = true ↔ s.hasPending = false := by
  unfold cwcharMbsinit
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem cwcharMbsinit_pending (p : Nat) :
    cwcharMbsinit { pending := p, hasPending := true } = false := by
  simp [cwcharMbsinit]

def cwcharWctob (ch : Char) : Int :=
  if ch.toNat < 128 then (ch.toNat : Int) else -1

theorem cwcharWctob_ascii (ch : Char) (h : ch.toNat < 128) :
    cwcharWctob ch = (ch.toNat : Int) := by
  unfold cwcharWctob; simp [h]

theorem cwcharWctob_non_ascii (ch : Char) (h : ¬ ch.toNat < 128) :
    cwcharWctob ch = -1 := by
  unfold cwcharWctob; simp [h]

theorem cwcharWctob_examples :
    cwcharWctob 'A' = 65 ∧ cwcharWctob '0' = 48 ∧
    cwcharWctob '\x7f' = 127 ∧ cwcharWctob 'é' = -1 := by decide

def cwcharMbrtoc16 (cp : Int) : CwResult (Int × Int) :=
  if cp < 0 ∨ cp > 1114111 ∨ (55296 ≤ cp ∧ cp ≤ 57343) then .error .invalidData
  else if cp ≤ 65535 then .ok (cp, 1)
  else .ok (55296 + (cp - 65536) / 1024, 1)

theorem cwcharMbrtoc16_bmp (cp : Int) (h0 : 0 ≤ cp) (h1 : cp ≤ 65535)
    (hsurr : ¬ (55296 ≤ cp ∧ cp ≤ 57343)) :
    cwcharMbrtoc16 cp = .ok (cp, 1) := by
  unfold cwcharMbrtoc16
  have hn : ¬ (cp < 0 ∨ cp > 1114111 ∨ (55296 ≤ cp ∧ cp ≤ 57343)) := by
    intro h
    rcases h with h | h | h
    · omega
    · omega
    · exact hsurr h
  simp [hn, h1]

theorem cwcharMbrtoc16_supp (cp : Int) (h0 : 65536 ≤ cp) (h1 : cp ≤ 1114111) :
    cwcharMbrtoc16 cp = .ok (55296 + (cp - 65536) / 1024, 1) := by
  unfold cwcharMbrtoc16
  have hs : ¬ (55296 ≤ cp ∧ cp ≤ 57343) := by intro h; omega
  have hn : ¬ (cp < 0 ∨ cp > 1114111 ∨ (55296 ≤ cp ∧ cp ≤ 57343)) := by
    intro h
    rcases h with h | h | h
    · omega
    · omega
    · exact hs h
  have hgt : ¬ cp ≤ 65535 := by omega
  simp [hn, hgt]

theorem cwcharMbrtoc16_examples :
    cwcharMbrtoc16 0 = .ok (0, 1) ∧
    cwcharMbrtoc16 55295 = .ok (55295, 1) ∧
    cwcharMbrtoc16 65535 = .ok (65535, 1) ∧
    cwcharMbrtoc16 65536 = .ok (55296, 1) ∧
    cwcharMbrtoc16 128512 = .ok (55357, 1) ∧
    cwcharMbrtoc16 1114111 = .ok (56319, 1) ∧
    cwcharMbrtoc16 57344 = .ok (57344, 1) ∧
    cwcharMbrtoc16 55296 = .error .invalidData ∧
    cwcharMbrtoc16 57343 = .error .invalidData ∧
    cwcharMbrtoc16 (-1) = .error .invalidData ∧
    cwcharMbrtoc16 1114112 = .error .invalidData := by decide

def cwcharMbrtoc16StateStep (state : CwMbState) (hasInput : Bool)
    (cp : Int) : CwResult (Int × Int) × CwMbState :=
  if state.hasPending then
    (.ok ((state.pending : Int), -3), { pending := 0, hasPending := false })
  else if hasInput = false then
    (.ok (0, 0), state)
  else
    match cwcharMbrtoc16 cp with
    | .error e => (.error e, state)
    | .ok (unit, used) =>
        if cp > 65535 then
          let adjusted := cp - 65536
          (.ok (unit, used),
            { pending := (56320 + adjusted % 1024).toNat, hasPending := true })
        else (.ok (unit, used), state)

theorem cwcharMbrtoc16State_pending (p : Nat) (hasInput : Bool) (cp : Int) :
    cwcharMbrtoc16StateStep { pending := p, hasPending := true } hasInput cp =
      (.ok ((p : Int), -3), cwcharMbstateZero) := by
  unfold cwcharMbrtoc16StateStep
  simp [cwcharMbstateZero]

theorem cwcharMbrtoc16State_empty (s : CwMbState) (h : s.hasPending = false) :
    cwcharMbrtoc16StateStep s false 0 = (.ok (0, 0), s) := by
  unfold cwcharMbrtoc16StateStep
  simp [h]

theorem cwcharMbrtoc16State_supp (cp : Int) (h0 : 65536 ≤ cp) (h1 : cp ≤ 1114111) :
    let r := cwcharMbrtoc16StateStep cwcharMbstateZero true cp
    r.1 = .ok (55296 + (cp - 65536) / 1024, 1) ∧
    r.2 = { pending := (56320 + (cp - 65536) % 1024).toNat,
            hasPending := true } := by
  unfold cwcharMbrtoc16StateStep
  simp only [cwcharMbstateZero, Bool.false_eq_true, if_false]
  rw [cwcharMbrtoc16_supp cp h0 h1]
  have hgt : 65535 < cp := by omega
  simp [hgt]

theorem cwcharMbrtoc16_state_examples :
    (cwcharMbrtoc16StateStep cwcharMbstateZero true 128512).1 = .ok (55357, 1) ∧
    (cwcharMbrtoc16StateStep cwcharMbstateZero true 128512).2 =
      { pending := 56832, hasPending := true } ∧
    cwcharMbrtoc16StateStep { pending := 56832, hasPending := true } false 0 =
      (.ok (56832, -3), cwcharMbstateZero) ∧
    (cwcharMbrtoc16StateStep cwcharMbstateZero true 55296).1 = .error .invalidData := by
  decide

theorem cwcharMbrtoc16State_invalid (s : CwMbState) (h : s.hasPending = false)
    (cp : Int)
    (hbad : cp < 0 ∨ cp > 1114111 ∨ (55296 ≤ cp ∧ cp ≤ 57343)) :
    cwcharMbrtoc16StateStep s true cp = (.error .invalidData, s) := by
  unfold cwcharMbrtoc16StateStep cwcharMbrtoc16
  simp [h, hbad]

theorem cwcharMbrtoc16State_continuation_roundtrip (cp : Int)
    (h0 : 65536 ≤ cp) (h1 : cp ≤ 1114111) :
    (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).1 =
        .ok (55296 + (cp - 65536) / 1024, 1) ∧
    (cwcharMbrtoc16StateStep
        (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).2 true 0).1 =
        .ok (((56320 + (cp - 65536) % 1024).toNat : Int), -3) ∧
    (cwcharMbrtoc16StateStep
        (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).2 true 0).2 =
        cwcharMbstateZero ∧
    (cwcharMbrtoc16StateStep
        (cwcharMbrtoc16StateStep
          (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).2 true 0).2
        false 0).1 = .ok (0, 0) := by
  have hfirst := cwcharMbrtoc16State_supp cp h0 h1
  have hres : (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).1 =
      .ok (55296 + (cp - 65536) / 1024, 1) := hfirst.1
  have hstate : (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).2 =
      { pending := (56320 + (cp - 65536) % 1024).toNat, hasPending := true } := hfirst.2
  refine ⟨hres, ?_, ?_, ?_⟩
  · rw [hstate]
    exact congrArg Prod.fst (cwcharMbrtoc16State_pending
      (56320 + (cp - 65536) % 1024).toNat true 0)
  · rw [hstate]
    exact congrArg Prod.snd (cwcharMbrtoc16State_pending
      (56320 + (cp - 65536) % 1024).toNat true 0)
  · have hsecond : (cwcharMbrtoc16StateStep
        (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).2 true 0).2 =
        cwcharMbstateZero := by
      rw [hstate]
      exact congrArg Prod.snd (cwcharMbrtoc16State_pending
        (56320 + (cp - 65536) % 1024).toNat true 0)
    rw [hsecond]
    simpa using congrArg Prod.fst (cwcharMbrtoc16State_empty cwcharMbstateZero rfl)

theorem cwchar_mbrtoc16_stateless_wrapper (cp : Int) :
    (cwcharMbrtoc16StateStep cwcharMbstateZero true cp).1 = cwcharMbrtoc16 cp := by
  unfold cwcharMbrtoc16StateStep
  simp only [cwcharMbstateZero, Bool.false_eq_true, if_false]
  cases h : cwcharMbrtoc16 cp with
  | error e => simp [h]
  | ok p =>
      obtain ⟨unit, used⟩ := p
      by_cases hgt : 65535 < cp <;> simp [h, hgt]

def cwcharC16rtomb (unit : Int) : CwResult Nat :=
  if unit < 0 ∨ unit > 65535 then .error .invalidInput
  else if unit ≥ 56320 ∧ unit ≤ 57343 then .error .invalidData
  else if unit ≥ 55296 ∧ unit ≤ 56319 then .error .invalidData
  else .ok unit.toNat

theorem cwcharC16rtomb_bmp (unit : Int) (h0 : 0 ≤ unit) (h1 : unit ≤ 65535)
    (hlo : ¬ (56320 ≤ unit ∧ unit ≤ 57343))
    (hhi : ¬ (55296 ≤ unit ∧ unit ≤ 56319)) :
    cwcharC16rtomb unit = .ok unit.toNat := by
  unfold cwcharC16rtomb
  have hn : ¬ (unit < 0 ∨ unit > 65535) := by omega
  simp [hn, hlo, hhi]

theorem cwcharC16rtomb_examples :
    cwcharC16rtomb 0 = .ok 0 ∧
    cwcharC16rtomb 65 = .ok 65 ∧
    cwcharC16rtomb 55295 = .ok 55295 ∧
    cwcharC16rtomb 57344 = .ok 57344 ∧
    cwcharC16rtomb 55296 = .error .invalidData ∧
    cwcharC16rtomb 56319 = .error .invalidData ∧
    cwcharC16rtomb 56320 = .error .invalidData ∧
    cwcharC16rtomb 57343 = .error .invalidData ∧
    cwcharC16rtomb (-1) = .error .invalidInput ∧
    cwcharC16rtomb 65536 = .error .invalidInput := by decide

def cwcharC16rtombPair (high low : Int) : CwResult Nat :=
  if high < 55296 ∨ high > 56319 then .error .invalidInput
  else if low < 56320 ∨ low > 57343 then .error .invalidData
  else .ok (65536 + (high - 55296) * 1024 + (low - 56320)).toNat

theorem cwcharC16rtombPair_examples :
    cwcharC16rtombPair 55296 56320 = .ok 65536 ∧
    cwcharC16rtombPair 56319 57343 = .ok 1114111 ∧
    cwcharC16rtombPair 55357 56832 = .ok 128512 ∧
    cwcharC16rtombPair 55295 56320 = .error .invalidInput ∧
    cwcharC16rtombPair 55296 56319 = .error .invalidData ∧
    cwcharC16rtombPair 55296 57344 = .error .invalidData := by decide



def cwcharC8rtomb (code : Int) : CwResult Nat :=
  if code < 0 ∨ code > 127 then .error .invalidInput else .ok code.toNat

theorem cwcharC8rtomb_ok (code : Int) (h0 : 0 ≤ code) (h127 : code ≤ 127) :
    cwcharC8rtomb code = .ok code.toNat := by
  unfold cwcharC8rtomb
  have h : ¬ (code < 0 ∨ code > 127) := by omega
  simp [h]

theorem cwcharC8rtomb_err (code : Int) (h : code < 0 ∨ code > 127) :
    cwcharC8rtomb code = .error .invalidInput := by
  unfold cwcharC8rtomb
  simp [h]

theorem cwcharC8rtomb_examples :
    cwcharC8rtomb 0 = .ok 0 ∧ cwcharC8rtomb 127 = .ok 127 ∧
    cwcharC8rtomb (-1) = .error .invalidInput ∧
    cwcharC8rtomb 128 = .error .invalidInput := by decide

def cwcharC8rtombScalar (cp : Int) : CwResult Nat :=
  if cp < 0 ∨ cp > 1114111 ∨ (55296 ≤ cp ∧ cp ≤ 57343) then .error .invalidInput
  else .ok cp.toNat

theorem cwcharC8rtombScalar_ok (cp : Int) (h0 : 0 ≤ cp) (hmax : cp ≤ 1114111)
    (hsurr : ¬ (55296 ≤ cp ∧ cp ≤ 57343)) :
    cwcharC8rtombScalar cp = .ok cp.toNat := by
  unfold cwcharC8rtombScalar
  have h : ¬ (cp < 0 ∨ cp > 1114111 ∨ (55296 ≤ cp ∧ cp ≤ 57343)) := by
    intro hc
    rcases hc with hc | hc | hc
    · omega
    · omega
    · exact hsurr hc
  simp [h]

theorem cwcharC8rtombScalar_examples :
    cwcharC8rtombScalar 0 = .ok 0 ∧
    cwcharC8rtombScalar 1114111 = .ok 1114111 ∧
    cwcharC8rtombScalar 55296 = .error .invalidInput ∧
    cwcharC8rtombScalar 57343 = .error .invalidInput ∧
    cwcharC8rtombScalar (-1) = .error .invalidInput ∧
    cwcharC8rtombScalar 1114112 = .error .invalidInput := by decide

def cwcharIsNul (c : Char) : Bool := decide (c.toNat = 0)
def cwcharNul : Char := Char.ofNat 0

theorem cwcharIsNul_nul : cwcharIsNul cwcharNul = true := by decide

def cwcharWcslen : List Char → Nat
  | [] => 0
  | c :: cs => if cwcharIsNul c then 0 else 1 + cwcharWcslen cs

theorem cwcharWcslen_le_length (text : List Char) :
    cwcharWcslen text ≤ text.length := by
  induction text with
  | nil => simp [cwcharWcslen]
  | cons c cs ih =>
      rw [cwcharWcslen.eq_2]
      by_cases h : cwcharIsNul c = true
      · simp [h]
      · simp [h]; omega

theorem cwcharWcslen_eq_length_of_no_nul (text : List Char)
    (h : ∀ c ∈ text, cwcharIsNul c = false) :
    cwcharWcslen text = text.length := by
  induction text with
  | nil => simp [cwcharWcslen]
  | cons c cs ih =>
      have hc : cwcharIsNul c = false := h c (by simp)
      have hcs : ∀ x ∈ cs, cwcharIsNul x = false := by
        intro x hx; exact h x (by simp [hx])
      rw [cwcharWcslen.eq_2]
      simp [hc, ih hcs]
      omega

theorem cwcharWcslen_stops_at_nul (pre suffix : List Char)
    (h : ∀ c ∈ pre, cwcharIsNul c = false) :
    cwcharWcslen (pre ++ cwcharNul :: suffix) = pre.length := by
  induction pre with
  | nil => simp [cwcharWcslen, cwcharIsNul_nul]
  | cons c cs ih =>
      have hc : cwcharIsNul c = false := h c (by simp)
      have hcs : ∀ x ∈ cs, cwcharIsNul x = false := by
        intro x hx; exact h x (by simp [hx])
      rw [List.cons_append, cwcharWcslen.eq_2]
      simp [hc, ih hcs]
      omega

theorem cwcharWcslen_examples :
    cwcharWcslen [] = 0 ∧
    cwcharWcslen ['a','b','c'] = 3 ∧
    cwcharWcslen [cwcharNul] = 0 ∧
    cwcharWcslen ['a', cwcharNul, 'b'] = 1 := by decide

def cwcharWcsnlen (text : List Char) (maxCount : Int) : Nat :=
  if maxCount ≤ 0 then 0 else min (cwcharWcslen text) maxCount.toNat

def cwcharWcsnlenS (text : List Char) (maxCount : Int) : Nat :=
  cwcharWcsnlen text maxCount

theorem cwcharWcsnlen_nonpos (text : List Char) (maxCount : Int)
    (h : maxCount ≤ 0) :
    cwcharWcsnlen text maxCount = 0 := by
  unfold cwcharWcsnlen; simp [h]

theorem cwcharWcsnlen_le_wcslen (text : List Char) (maxCount : Int) :
    cwcharWcsnlen text maxCount ≤ cwcharWcslen text := by
  unfold cwcharWcsnlen
  by_cases h : maxCount ≤ 0
  · simp [h]
  · simp [h]; exact Nat.min_le_left _ _

theorem cwcharWcsnlen_le_max (text : List Char) (maxCount : Int)
    (h : 0 < maxCount) :
    cwcharWcsnlen text maxCount ≤ maxCount.toNat := by
  unfold cwcharWcsnlen
  have hn : ¬ maxCount ≤ 0 := by omega
  simp [hn]
  exact Nat.min_le_right _ _

theorem cwcharWcsnlen_all_of_le (text : List Char) (maxCount : Int)
    (h : 0 < maxCount) (hle : cwcharWcslen text ≤ maxCount.toNat) :
    cwcharWcsnlen text maxCount = cwcharWcslen text := by
  unfold cwcharWcsnlen
  have hn : ¬ maxCount ≤ 0 := by omega
  simp [hn, Nat.min_eq_left hle]

theorem cwcharWcsnlenS_eq (text : List Char) (maxCount : Int) :
    cwcharWcsnlenS text maxCount = cwcharWcsnlen text maxCount := rfl

theorem cwcharWcsnlen_examples :
    cwcharWcsnlen ['a','b','c'] 2 = 2 ∧
    cwcharWcsnlen ['a','b','c'] 10 = 3 ∧
    cwcharWcsnlen ['a', cwcharNul, 'b'] 10 = 1 ∧
    cwcharWcsnlen ['a','b'] 0 = 0 ∧
    cwcharWcsnlen ['a','b'] (-1) = 0 := by decide

def cwcharCopyInto (unitsLen capacityUnits destinationBytes : Nat) :
    CwResult Nat :=
  if unitsLen + 1 > capacityUnits then .error .outOfRange
  else if destinationBytes < capacityUnits * 2 then .error .outOfRange
  else .ok unitsLen

theorem cwcharCopyInto_ok_iff (unitsLen capacityUnits destinationBytes : Nat) :
    cwcharCopyInto unitsLen capacityUnits destinationBytes = .ok unitsLen ↔
      unitsLen + 1 ≤ capacityUnits ∧ capacityUnits * 2 ≤ destinationBytes := by
  unfold cwcharCopyInto
  by_cases h1 : unitsLen + 1 > capacityUnits
  · have h1' : ¬ unitsLen + 1 ≤ capacityUnits := by omega
    simp [h1, h1']
  · by_cases h2 : destinationBytes < capacityUnits * 2
    · have h2' : ¬ capacityUnits * 2 ≤ destinationBytes := by omega
      simp [h1, h2, h2']
    · have h1le : unitsLen + 1 ≤ capacityUnits := by omega
      have h2' : capacityUnits * 2 ≤ destinationBytes := by omega
      simp [h1, h2, h1le, h2']

theorem cwcharCopyInto_examples :
    cwcharCopyInto 3 4 8 = .ok 3 ∧
    cwcharCopyInto 2 2 4 = .error .outOfRange ∧
    cwcharCopyInto 2 3 6 = .ok 2 ∧
    cwcharCopyInto 3 4 7 = .error .outOfRange ∧
    cwcharCopyInto 0 1 2 = .ok 0 ∧
    cwcharCopyInto 0 1 1 = .error .outOfRange := by decide

def cwcharWcscpyS (dstSize : Int) (unitsLen destinationBytes : Nat) :
    CwResult Nat :=
  if dstSize ≤ 0 then .error .outOfRange
  else cwcharCopyInto unitsLen dstSize.toNat destinationBytes

theorem cwcharWcscpyS_nonpos (dstSize : Int) (h : dstSize ≤ 0)
    (unitsLen destinationBytes : Nat) :
    cwcharWcscpyS dstSize unitsLen destinationBytes = .error .outOfRange := by
  unfold cwcharWcscpyS
  simp [h]

theorem cwcharWcscpyS_pos (dstSize : Int) (h : 0 < dstSize)
    (unitsLen destinationBytes : Nat) :
    cwcharWcscpyS dstSize unitsLen destinationBytes =
      cwcharCopyInto unitsLen dstSize.toNat destinationBytes := by
  unfold cwcharWcscpyS
  have hle : ¬ dstSize ≤ 0 := by omega
  simp [hle]

theorem cwcharWcscpyS_examples :
    cwcharWcscpyS 4 3 8 = .ok 3 ∧
    cwcharWcscpyS 2 2 4 = .error .outOfRange ∧
    cwcharWcscpyS 3 2 6 = .ok 2 ∧
    cwcharWcscpyS 0 0 0 = .error .outOfRange ∧
    cwcharWcscpyS 4 4 8 = .error .outOfRange := by decide

def cwcharWcsncpyS (dstSize count : Int) (sourceUnits destinationBytes : Nat) :
    CwResult Nat :=
  if count < 0 ∨ dstSize ≤ 0 then .error .outOfRange
  else if count = 0 then .ok 0
  else if count.toNat < sourceUnits then .error .outOfRange
  else cwcharWcscpyS dstSize sourceUnits destinationBytes

theorem cwcharWcsncpyS_examples :
    cwcharWcsncpyS 3 2 2 6 = .ok 2 ∧
    cwcharWcsncpyS 3 1 2 6 = .error .outOfRange ∧
    cwcharWcsncpyS 3 0 2 6 = .ok 0 ∧
    cwcharWcsncpyS 2 2 2 4 = .error .outOfRange ∧
    cwcharWcsncpyS 3 (-1) 2 6 = .error .outOfRange := by decide

def cwcharCompareChar : List Char → List Char → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
      if a.toNat < b.toNat then -1
      else if b.toNat < a.toNat then 1
      else cwcharCompareChar as bs

theorem cwcharCompareChar_self : ∀ s : List Char, cwcharCompareChar s s = 0
  | [] => rfl
  | a :: as => by
      unfold cwcharCompareChar
      simp [cwcharCompareChar_self as]

theorem cwcharCompareChar_symm : ∀ a b : List Char,
    cwcharCompareChar a b = -cwcharCompareChar b a
  | [], [] => by simp [cwcharCompareChar]
  | [], _ :: _ => by simp [cwcharCompareChar]
  | _ :: _, [] => by simp [cwcharCompareChar]
  | a :: as, b :: bs => by
      unfold cwcharCompareChar
      by_cases h1 : a.toNat < b.toNat
      · have h2 : ¬ b.toNat < a.toNat := by omega
        simp [h1, h2]
      · by_cases h2 : b.toNat < a.toNat
        · simp [h1, h2]
        · simp [h1, h2]
          exact cwcharCompareChar_symm as bs

def cwcharWcsncmp (a b : List Char) (count : Int) : Int :=
  if count ≤ 0 then 0
  else cwcharCompareChar (a.take count.toNat) (b.take count.toNat)

theorem cwcharWcsncmp_nonpos (a b : List Char) (count : Int) (h : count ≤ 0) :
    cwcharWcsncmp a b count = 0 := by
  unfold cwcharWcsncmp; simp [h]

theorem cwcharWcsncmp_equal_prefix (a b : List Char) (count : Int)
    (hpos : 0 < count) (h : a.take count.toNat = b.take count.toNat) :
    cwcharWcsncmp a b count = 0 := by
  unfold cwcharWcsncmp
  have hn : ¬ count ≤ 0 := by omega
  rw [if_neg hn, h]
  exact cwcharCompareChar_self _

theorem cwcharWcsncmp_symm (a b : List Char) (count : Int) :
    cwcharWcsncmp a b count = -cwcharWcsncmp b a count := by
  unfold cwcharWcsncmp
  by_cases h : count ≤ 0
  · simp [h]
  · have hn : ¬ count ≤ 0 := h
    rw [if_neg hn, if_neg hn]
    exact cwcharCompareChar_symm _ _

theorem cwcharWcsncmp_examples :
    cwcharWcsncmp ['a','b','c'] ['a','b','d'] 2 = 0 ∧
    cwcharWcsncmp ['a','b','c'] ['a','b','d'] 3 = -1 ∧
    cwcharWcsncmp ['a','b','d'] ['a','b','c'] 3 = 1 ∧
    cwcharWcsncmp ['a','b','c'] ['a','b'] 3 = 1 ∧
    cwcharWcsncmp ['a','b'] ['a','b','c'] 3 = -1 ∧
    cwcharWcsncmp ['a','b','c'] ['x','y','z'] 0 = 0 ∧
    cwcharWcsncmp ['a','b','c'] ['x','y','z'] (-3) = 0 := by decide

def cwcharWmemcmp : List Nat → List Nat → Nat → Int
  | [], _, _ => 0
  | _, [], _ => 0
  | _, _, 0 => 0
  | a :: as, b :: bs, k + 1 =>
      if a < b then -1 else if b < a then 1 else cwcharWmemcmp as bs k

theorem cwcharWmemcmp_zero_count (a b : List Nat) :
    cwcharWmemcmp a b 0 = 0 := by
  cases a <;> cases b <;> simp [cwcharWmemcmp]

theorem cwcharWmemcmp_prefix_eq (k : Nat) :
    ∀ (a b : List Nat), a.take k = b.take k → cwcharWmemcmp a b k = 0 := by
  induction k with
  | zero => intro a b h; exact cwcharWmemcmp_zero_count a b
  | succ k ih =>
      intro a b h
      cases a with
      | nil =>
          cases b <;> simp_all [cwcharWmemcmp]
      | cons x xs =>
          cases b with
          | nil => simp [cwcharWmemcmp]
          | cons y ys =>
              simp only [List.take_succ_cons, List.cons.injEq] at h
              rcases h with ⟨hxy, htail⟩
              simp [cwcharWmemcmp, hxy, ih xs ys htail]

theorem cwcharWmemcmp_examples :
    cwcharWmemcmp [1,2,3] [1,2,4] 2 = 0 ∧
    cwcharWmemcmp [1,2,3] [1,2,4] 3 = -1 ∧
    cwcharWmemcmp [1,2] [1,2,3] 3 = 0 ∧
    cwcharWmemcmp [1,5] [1,2] 2 = 1 ∧
    cwcharWmemcmp [1,2,3] [1,2,3] 5 = 0 ∧
    cwcharWmemcmp [1,2,3] [4,5,6] 0 = 0 := by decide

def cwcharWcsncat (text suffix : List Char) (count : Int) : List Char :=
  if count ≤ 0 then text else text ++ suffix.take count.toNat

theorem cwcharWcsncat_nonpos (text suffix : List Char) (count : Int)
    (h : count ≤ 0) :
    cwcharWcsncat text suffix count = text := by
  unfold cwcharWcsncat; simp [h]

theorem cwcharWcsncat_length (text suffix : List Char) (count : Int)
    (hpos : 0 < count) :
    (cwcharWcsncat text suffix count).length =
      text.length + min count.toNat suffix.length := by
  unfold cwcharWcsncat
  have hn : ¬ count ≤ 0 := by omega
  simp [hn, List.length_take]

theorem cwcharWcsncat_examples :
    cwcharWcsncat ['a'] ['b','c'] 1 = ['a','b'] ∧
    cwcharWcsncat ['a'] ['b','c'] 2 = ['a','b','c'] ∧
    cwcharWcsncat ['a'] ['b','c'] 5 = ['a','b','c'] ∧
    cwcharWcsncat ['a'] ['b','c'] 0 = ['a'] ∧
    cwcharWcsncat ['a'] ['b','c'] (-2) = ['a'] := by decide

def cwcharContainsChar : List Char → Char → Bool
  | [], _ => false
  | c :: cs, x => if c = x then true else cwcharContainsChar cs x

theorem cwcharContainsChar_iff (chars : List Char) (x : Char) :
    cwcharContainsChar chars x = true ↔ x ∈ chars := by
  induction chars with
  | nil => simp [cwcharContainsChar]
  | cons c cs ih =>
      by_cases h : c = x
      · subst h; simp [cwcharContainsChar]
      · have hxc : x ≠ c := fun hc => h hc.symm
        simp [cwcharContainsChar, h, hxc, ih]

def cwcharWcsspnGo : List Char → List Char → Nat
  | [], _ => 0
  | c :: cs, accept =>
      if cwcharContainsChar accept c = true then 1 + cwcharWcsspnGo cs accept else 0

def cwcharWcsspn (text accept : List Char) : Nat := cwcharWcsspnGo text accept

theorem cwcharWcsspn_le_length (text accept : List Char) :
    cwcharWcsspn text accept ≤ text.length := by
  unfold cwcharWcsspn
  induction text with
  | nil => simp [cwcharWcsspnGo]
  | cons c cs ih =>
      rw [cwcharWcsspnGo.eq_2]
      by_cases h : cwcharContainsChar accept c = true
      · simp [h]; omega
      · simp [h]

theorem cwcharWcsspn_eq_length (text accept : List Char)
    (h : ∀ c ∈ text, c ∈ accept) :
    cwcharWcsspn text accept = text.length := by
  unfold cwcharWcsspn
  induction text with
  | nil => simp [cwcharWcsspnGo]
  | cons c cs ih =>
      have hc : cwcharContainsChar accept c = true :=
        (cwcharContainsChar_iff accept c).mpr (h c (by simp))
      have hcs : ∀ x ∈ cs, x ∈ accept := by
        intro x hx; exact h x (by simp [hx])
      rw [cwcharWcsspnGo.eq_2]
      simp [hc, ih hcs]
      omega

theorem cwcharWcsspn_examples :
    cwcharWcsspn ['a','a','b','b','c'] ['a','b'] = 4 ∧
    cwcharWcsspn ['a','b','c'] ['x','y','z'] = 0 ∧
    cwcharWcsspn [] ['a'] = 0 ∧
    cwcharWcsspn ['a','b'] ['a','b','c'] = 2 := by decide

def cwcharWcscspnGo : List Char → List Char → Nat
  | [], _ => 0
  | c :: cs, reject =>
      if cwcharContainsChar reject c = true then 0 else 1 + cwcharWcscspnGo cs reject

def cwcharWcscspn (text reject : List Char) : Nat := cwcharWcscspnGo text reject

theorem cwcharWcscspn_le_length (text reject : List Char) :
    cwcharWcscspn text reject ≤ text.length := by
  unfold cwcharWcscspn
  induction text with
  | nil => simp [cwcharWcscspnGo]
  | cons c cs ih =>
      rw [cwcharWcscspnGo.eq_2]
      by_cases h : cwcharContainsChar reject c = true
      · simp [h]
      · simp [h]; omega

theorem cwcharWcscspn_eq_length (text reject : List Char)
    (h : ∀ c ∈ text, c ∉ reject) :
    cwcharWcscspn text reject = text.length := by
  unfold cwcharWcscspn
  induction text with
  | nil => simp [cwcharWcscspnGo]
  | cons c cs ih =>
      have hc : cwcharContainsChar reject c = false := by
        cases hb : cwcharContainsChar reject c
        · rfl
        · exact absurd ((cwcharContainsChar_iff reject c).mp hb) (h c (by simp))
      have hcs : ∀ x ∈ cs, x ∉ reject := by
        intro x hx; exact h x (by simp [hx])
      rw [cwcharWcscspnGo.eq_2]
      simp [hc, ih hcs]
      omega

theorem cwcharWcscspn_examples :
    cwcharWcscspn ['a','b','c','a','b','c'] ['c'] = 2 ∧
    cwcharWcscspn ['a','b','c'] ['x','y','z'] = 3 ∧
    cwcharWcscspn [] ['a'] = 0 ∧
    cwcharWcscspn ['a','b'] ['a'] = 0 := by decide

def cwcharWctypeOk (name : List Char) : Bool :=
  name = ['a','l','p','h','a'] || name = ['a','l','n','u','m'] ||
  name = ['b','l','a','n','k'] || name = ['c','n','t','r','l'] ||
  name = ['d','i','g','i','t'] || name = ['g','r','a','p','h'] ||
  name = ['l','o','w','e','r'] || name = ['p','r','i','n','t'] ||
  name = ['p','u','n','c','t'] || name = ['s','p','a','c','e'] ||
  name = ['u','p','p','e','r'] || name = ['x','d','i','g','i','t']

theorem cwcharWctypeOk_examples :
    cwcharWctypeOk ['a','l','p','h','a'] = true ∧
    cwcharWctypeOk ['d','i','g','i','t'] = true ∧
    cwcharWctypeOk ['x','d','i','g','i','t'] = true ∧
    cwcharWctypeOk [] = false ∧
    cwcharWctypeOk ['f','o','o'] = false ∧
    cwcharWctypeOk ['d','i','g','i','t','s'] = false := by decide

def cwcharWctransKind (name : List Char) : Option Bool :=
  if name = ['t','o','l','o','w','e','r'] then some true
  else if name = ['t','o','u','p','p','e','r'] then some false
  else none

theorem cwcharWctransKind_examples :
    cwcharWctransKind ['t','o','l','o','w','e','r'] = some true ∧
    cwcharWctransKind ['t','o','u','p','p','e','r'] = some false ∧
    cwcharWctransKind [] = none ∧
    cwcharWctransKind ['t','o','l','o','w','e','r','r'] = none := by decide


/-! ## `limits.x` — numeric limits constants and relations -/

def LIMITS_INTEGER_MAX : Int := 9223372036854775807
def LIMITS_INTEGER_MIN : Int := -9223372036854775807 - 1
def LIMITS_INTEGER_WIDTH : Int := 64
def LIMITS_INTEGER_RADIX : Int := 2
def LIMITS_CHARACTER_MAX : Int := 1114111
def LIMITS_CHARACTER_MIN : Int := 0
def LIMITS_CHAR_BIT : Int := 8
def LIMITS_MB_LEN_MAX : Int := 4
def LIMITS_BITINT_MAXWIDTH : Int := 65535
def LIMITS_BOOL_MAX : Int := 1
def LIMITS_BOOL_WIDTH : Int := 1
def LIMITS_INT8_MAX : Int := 127
def LIMITS_INT8_MIN : Int := -128
def LIMITS_INT16_MAX : Int := 32767
def LIMITS_INT16_MIN : Int := -32768
def LIMITS_INT32_MAX : Int := 2147483647
def LIMITS_INT32_MIN : Int := -2147483648
def LIMITS_INT64_MAX : Int := 9223372036854775807
def LIMITS_INT64_MIN : Int := -9223372036854775807 - 1
def LIMITS_UINT8_MAX : Int := 255
def LIMITS_UINT16_MAX : Int := 65535
def LIMITS_UINT32_MAX : Int := 4294967295
def LIMITS_UINT64_MAX : Int := -1
def LIMITS_LLONG_MAX : Int := 9223372036854775807
def LIMITS_LLONG_MIN : Int := -9223372036854775807 - 1
def LIMITS_ULLONG_MAX : Int := -1
def LIMITS_LONG_MAX : Int := 9223372036854775807
def LIMITS_LONG_MIN : Int := -9223372036854775807 - 1
def LIMITS_ULONG_MAX : Int := -1
def LIMITS_SIZE_MAX : Int := -1
def LIMITS_SIZE_WIDTH : Int := 64
def LIMITS_PTRDIFF_MAX : Int := 9223372036854775807
def LIMITS_PTRDIFF_MIN : Int := -9223372036854775807 - 1
def LIMITS_PTRDIFF_WIDTH : Int := 64
def LIMITS_RSIZE_MAX : Int := 9223372036854775807
def LIMITS_INT_WIDTH : Int := 32
def LIMITS_UINT_WIDTH : Int := 32
def LIMITS_LONG_WIDTH : Int := 64
def LIMITS_ULONG_WIDTH : Int := 64
def LIMITS_LLONG_WIDTH : Int := 64
def LIMITS_ULLONG_WIDTH : Int := 64
def LIMITS_SHRT_WIDTH : Int := 16
def LIMITS_USHRT_WIDTH : Int := 16
def LIMITS_CHAR_WIDTH : Int := 8
def LIMITS_SCHAR_WIDTH : Int := 8
def LIMITS_UCHAR_WIDTH : Int := 8
def LIMITS_WCHAR_MAX : Int := 65535
def LIMITS_WCHAR_MIN : Int := 0
def LIMITS_WCHAR_WIDTH : Int := 16
def LIMITS_WINT_MAX : Int := 65535
def LIMITS_WINT_MIN : Int := 0
def LIMITS_WINT_WIDTH : Int := 16
def LIMITS_SIG_ATOMIC_MAX : Int := 2147483647
def LIMITS_SIG_ATOMIC_MIN : Int := -2147483648
def LIMITS_SIG_ATOMIC_WIDTH : Int := 32
def LIMITS_FLOAT_RADIX : Int := 2
def LIMITS_FLOAT_DIG : Int := 15
def LIMITS_FLOAT_DECIMAL_DIG : Int := 17
def LIMITS_FLOAT_MANT_DIG : Int := 53
def LIMITS_FLOAT_MAX_EXP : Int := 1024
def LIMITS_FLOAT_MIN_EXP : Int := -1021
def LIMITS_FLOAT_MAX_10_EXP : Int := 308
def LIMITS_FLOAT_MIN_10_EXP : Int := -307
def LIMITS_FLOAT_HAS_SUBNORM : Int := 1
def LIMITS_FLOAT32_DIG : Int := 6
def LIMITS_FLOAT32_DECIMAL_DIG : Int := 9
def LIMITS_FLOAT32_MANT_DIG : Int := 24
def LIMITS_FLOAT32_MAX_EXP : Int := 128
def LIMITS_FLOAT32_MIN_EXP : Int := -125
def LIMITS_FLOAT32_MAX_10_EXP : Int := 38
def LIMITS_FLOAT32_MIN_10_EXP : Int := -37
def LIMITS_FLOAT32_HAS_SUBNORM : Int := 1
def LIMITS_LONG_FLOAT_MANT_DIG : Int := 53
def LIMITS_LONG_FLOAT_DIG : Int := 15
def LIMITS_LONG_FLOAT_DECIMAL_DIG : Int := 17

theorem limits_integer_bounds :
    LIMITS_INTEGER_MAX = (2 ^ 63 : Nat) - 1 ∧
    LIMITS_INTEGER_MIN = -(2 ^ 63 : Nat) ∧
    LIMITS_INTEGER_WIDTH = 64 ∧ LIMITS_INTEGER_RADIX = 2 := by decide

theorem limits_character_and_misc :
    LIMITS_CHARACTER_MIN = 0 ∧ LIMITS_CHARACTER_MAX = 0x10FFFF ∧
    LIMITS_CHARACTER_MAX = 1114111 ∧ LIMITS_CHAR_BIT = 8 ∧
    LIMITS_MB_LEN_MAX = 4 ∧ LIMITS_BITINT_MAXWIDTH = 65535 ∧
    LIMITS_BOOL_MAX = 1 ∧ LIMITS_BOOL_WIDTH = 1 := by decide

theorem limits_signed_bounds :
    LIMITS_INT8_MIN = -128 ∧ LIMITS_INT8_MAX = 127 ∧
    LIMITS_INT16_MIN = -32768 ∧ LIMITS_INT16_MAX = 32767 ∧
    LIMITS_INT32_MIN = -2147483648 ∧ LIMITS_INT32_MAX = 2147483647 ∧
    LIMITS_INT64_MIN = -(2 ^ 63 : Nat) ∧ LIMITS_INT64_MAX = (2 ^ 63 : Nat) - 1 := by decide

theorem limits_unsigned_bounds :
    LIMITS_UINT8_MAX = 255 ∧ LIMITS_UINT16_MAX = 65535 ∧
    LIMITS_UINT32_MAX = 4294967295 ∧
    LIMITS_UINT64_MAX = -1 ∧ LIMITS_ULLONG_MAX = -1 ∧
    LIMITS_SIZE_MAX = -1 := by decide

theorem limits_max_equals_width_formula :
    LIMITS_INT8_MAX = (2 ^ 7 : Nat) - 1 ∧ LIMITS_INT8_MIN = -(2 ^ 7 : Nat) ∧
    LIMITS_INT16_MAX = (2 ^ 15 : Nat) - 1 ∧ LIMITS_INT16_MIN = -(2 ^ 15 : Nat) ∧
    LIMITS_INT32_MAX = (2 ^ 31 : Nat) - 1 ∧ LIMITS_INT32_MIN = -(2 ^ 31 : Nat) ∧
    LIMITS_INT64_MAX = (2 ^ 63 : Nat) - 1 ∧ LIMITS_INT64_MIN = -(2 ^ 63 : Nat) := by decide

theorem limits_llong_equals_integer :
    LIMITS_LLONG_MAX = LIMITS_INTEGER_MAX ∧ LIMITS_LLONG_MIN = LIMITS_INTEGER_MIN ∧
    LIMITS_PTRDIFF_MAX = LIMITS_INTEGER_MAX ∧ LIMITS_PTRDIFF_MIN = LIMITS_INTEGER_MIN ∧
    LIMITS_RSIZE_MAX = LIMITS_INTEGER_MAX ∧ LIMITS_SIZE_WIDTH = 64 ∧
    LIMITS_PTRDIFF_WIDTH = 64 := by decide

theorem limits_widths :
    LIMITS_CHAR_WIDTH = 8 ∧ LIMITS_SCHAR_WIDTH = 8 ∧ LIMITS_UCHAR_WIDTH = 8 ∧
    LIMITS_SHRT_WIDTH = 16 ∧ LIMITS_USHRT_WIDTH = 16 ∧
    LIMITS_INT_WIDTH = 32 ∧ LIMITS_UINT_WIDTH = 32 ∧
    LIMITS_LONG_WIDTH = 64 ∧ LIMITS_ULONG_WIDTH = 64 ∧
    LIMITS_LLONG_WIDTH = 64 ∧ LIMITS_ULLONG_WIDTH = 64 ∧
    LIMITS_WCHAR_WIDTH = 16 ∧ LIMITS_WINT_WIDTH = 16 ∧
    LIMITS_SIG_ATOMIC_WIDTH = 32 := by decide

theorem limits_wide_and_signal :
    LIMITS_WCHAR_MIN = 0 ∧ LIMITS_WCHAR_MAX = 65535 ∧
    LIMITS_WINT_MIN = 0 ∧ LIMITS_WINT_MAX = 65535 ∧
    LIMITS_SIG_ATOMIC_MAX = (2 ^ 31 : Nat) - 1 ∧
    LIMITS_SIG_ATOMIC_MIN = -(2 ^ 31 : Nat) := by decide

/-- Fixed: 64-bit `long` bounds agree with the declared 64-bit widths, and
    `ULONG_MAX` uses the same all-ones `-1` sentinel as the other unsigned
    64-bit maxima. -/
theorem limits_long_matches_width :
    LIMITS_LONG_MAX = (2 ^ 63 : Nat) - 1 ∧
    LIMITS_LONG_MIN = -(2 ^ 63 : Nat) ∧
    LIMITS_ULONG_MAX = -1 ∧
    LIMITS_LONG_WIDTH = 64 ∧ LIMITS_ULONG_WIDTH = 64 ∧
    LIMITS_LONG_MAX = LIMITS_INT64_MAX ∧ LIMITS_LONG_MIN = LIMITS_INT64_MIN ∧
    LIMITS_ULONG_MAX = LIMITS_UINT64_MAX := by decide

theorem limits_float_parameters :
    LIMITS_FLOAT_RADIX = 2 ∧ LIMITS_FLOAT_DIG = 15 ∧
    LIMITS_FLOAT_DECIMAL_DIG = 17 ∧ LIMITS_FLOAT_MANT_DIG = 53 ∧
    LIMITS_FLOAT_MAX_EXP = 1024 ∧ LIMITS_FLOAT_MIN_EXP = -1021 ∧
    LIMITS_FLOAT_MAX_10_EXP = 308 ∧ LIMITS_FLOAT_MIN_10_EXP = -307 ∧
    LIMITS_FLOAT_HAS_SUBNORM = 1 := by decide

theorem limits_float32_parameters :
    LIMITS_FLOAT32_DIG = 6 ∧ LIMITS_FLOAT32_DECIMAL_DIG = 9 ∧
    LIMITS_FLOAT32_MANT_DIG = 24 ∧ LIMITS_FLOAT32_MAX_EXP = 128 ∧
    LIMITS_FLOAT32_MIN_EXP = -125 ∧ LIMITS_FLOAT32_MAX_10_EXP = 38 ∧
    LIMITS_FLOAT32_MIN_10_EXP = -37 ∧ LIMITS_FLOAT32_HAS_SUBNORM = 1 ∧
    LIMITS_FLOAT32_MANT_DIG < LIMITS_FLOAT_MANT_DIG ∧
    LIMITS_FLOAT32_DIG < LIMITS_FLOAT_DIG ∧
    LIMITS_FLOAT32_MAX_EXP < LIMITS_FLOAT_MAX_EXP := by decide

theorem limits_long_double_parameters :
    LIMITS_LONG_FLOAT_MANT_DIG = LIMITS_FLOAT_MANT_DIG ∧
    LIMITS_LONG_FLOAT_DIG = LIMITS_FLOAT_DIG ∧
    LIMITS_LONG_FLOAT_DECIMAL_DIG = LIMITS_FLOAT_DECIMAL_DIG := by decide

/-! ## `parse.x` — complementary contracts for `parse_integer`

    The numeric grammar/value proofs for `parse_integer`, `parse_float`,
    `parse_boolean` and `parse_character` live in
    `ProofLedgerFormats.md` / `StdlibFormats.lean`.  Here we model the
    remaining wrapper behaviour: base precondition, whitespace trimming,
    prefix/sign handling, and error-kind routing. -/

inductive ParseErr | invalidInput | outOfRange
  deriving DecidableEq

inductive ParseRes | ok (value : Int) | err (err : ParseErr)
  deriving DecidableEq

def parseBaseOk (base : Int) : Bool :=
  decide (base = 0 ∨ (2 ≤ base ∧ base ≤ 36))

theorem parseBaseOk_iff (base : Int) :
    parseBaseOk base = true ↔ base = 0 ∨ (2 ≤ base ∧ base ≤ 36) := by
  unfold parseBaseOk
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem parseBaseOk_examples :
    parseBaseOk 0 = true ∧ parseBaseOk 2 = true ∧ parseBaseOk 10 = true ∧
    parseBaseOk 36 = true ∧ parseBaseOk 1 = false ∧ parseBaseOk 37 = false ∧
    parseBaseOk (-2) = false := by decide

def parseIsWs (c : Char) : Bool :=
  decide (c.toNat = 32 ∨ c.toNat = 9 ∨ c.toNat = 10 ∨ c.toNat = 13)

def parseTrimL (l : List Char) : List Char :=
  let start := l.dropWhile parseIsWs
  (start.reverse.dropWhile parseIsWs).reverse

def parseDigitVal (ch : Char) : Int :=
  let code := ch.toNat
  if 48 ≤ code ∧ code ≤ 57 then (code - 48 : Nat)
  else if 97 ≤ code ∧ code ≤ 122 then (code - 87 : Nat)
  else if 65 ≤ code ∧ code ≤ 90 then (code - 55 : Nat)
  else -1

def parseRadixConsume (base : Int) (rest : List Char) : Nat × List Char :=
  if base = 0 then
    match rest with
    | '0' :: (m :: _) =>
        if m = 'x' ∨ m = 'X' then (16, rest.drop 2)
        else if m = 'o' ∨ m = 'O' then (8, rest.drop 2)
        else if m = 'b' ∨ m = 'B' then (2, rest.drop 2)
        else (10, rest)
    | _ => (10, rest)
  else (base.toNat, rest)

def parseDigitsGo (radix : Nat) : List Char → Int → Nat → ParseRes
  | [], acc, count =>
      if count = 0 then .err .invalidInput else .ok acc
  | c :: cs, acc, count =>
      let d := parseDigitVal c
      if d < 0 ∨ (radix : Int) ≤ d then .err .invalidInput
      else if acc < (LIMITS_INTEGER_MIN + d).tdiv (radix : Int) then .err .outOfRange
      else parseDigitsGo radix cs (acc * (radix : Int) - d) (count + 1)

def parseIntModel (text : List Char) (base : Int) (allowWs : Bool) : ParseRes :=
  if ¬ (parseBaseOk base = true) then .err .invalidInput
  else
    let src := if allowWs = true then parseTrimL text else text
    match src with
    | [] => .err .invalidInput
    | _ =>
        let pair :=
          match src with
          | '+' :: r => (false, r)
          | '-' :: r => (true, r)
          | _ => (false, src)
        let neg := pair.1
        let rest1 := pair.2
        let rc := parseRadixConsume base rest1
        match parseDigitsGo rc.1 rc.2 0 0 with
        | .err e => .err e
        | .ok acc =>
            if neg = true then .ok acc
            else if acc = LIMITS_INTEGER_MIN then .err .outOfRange
            else .ok (-acc)

theorem parseIntModel_invalid_base (text : List Char) (base : Int) (allowWs : Bool)
    (h : parseBaseOk base = false) :
    parseIntModel text base allowWs = .err .invalidInput := by
  unfold parseIntModel
  simp [h]

theorem parseTrimL_nil : parseTrimL [] = [] := by
  unfold parseTrimL
  rfl

theorem parseIntModel_empty (base : Int) (hb : parseBaseOk base = true) (allowWs : Bool) :
    parseIntModel [] base allowWs = .err .invalidInput := by
  unfold parseIntModel
  simp [hb, parseTrimL_nil]

theorem parseIntModel_whitespace_only (base : Int) (hb : parseBaseOk base = true) :
    parseIntModel [' ', '\t', '\n'] base true = .err .invalidInput := by
  unfold parseIntModel parseTrimL parseIsWs
  simp [hb]

theorem parseIntModel_examples :
    parseIntModel ['4','2'] 10 false = .ok 42 ∧
    parseIntModel [' ','4','2',' '] 10 true = .ok 42 ∧
    parseIntModel [' ','4','2'] 10 false = .err .invalidInput ∧
    parseIntModel ['+','7'] 10 false = .ok 7 ∧
    parseIntModel ['-','7'] 10 false = .ok (-7) ∧
    parseIntModel ['+','0'] 10 false = .ok 0 ∧
    parseIntModel ['-','0'] 10 false = .ok 0 ∧
    parseIntModel ['0','x','1','f'] 0 false = .ok 31 ∧
    parseIntModel ['0','X','1','F'] 0 false = .ok 31 ∧
    parseIntModel ['0','b','1','0','1'] 0 false = .ok 5 ∧
    parseIntModel ['0','o','1','7'] 0 false = .ok 15 ∧
    parseIntModel ['z'] 36 false = .ok 35 ∧
    parseIntModel ['1','0'] 2 false = .ok 2 := by decide

theorem parseIntModel_rejections :
    parseIntModel ['0','x'] 0 false = .err .invalidInput ∧
    parseIntModel ['+'] 10 false = .err .invalidInput ∧
    parseIntModel ['-'] 10 false = .err .invalidInput ∧
    parseIntModel ['1','_','0'] 10 false = .err .invalidInput ∧
    parseIntModel ['1','2'] 2 false = .err .invalidInput ∧
    parseIntModel ['0','x','1','0'] 16 false = .err .invalidInput ∧
    parseIntModel ['z'] 10 false = .err .invalidInput := by decide

theorem parseIntModel_bounds :
    parseIntModel ['-','9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','8'] 10 false =
      .ok LIMITS_INTEGER_MIN ∧
    parseIntModel ['9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','7'] 10 false =
      .ok LIMITS_INTEGER_MAX ∧
    parseIntModel ['9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','8'] 10 false =
      .err .outOfRange ∧
    parseIntModel ['-','9','2','2','3','3','7','2','0','3','6','8','5','4','7','7','5','8','0','9'] 10 false =
      .err .outOfRange := by decide

theorem parseIntModel_error_kinds :
    parseIntModel ['4','2'] 1 false = .err .invalidInput ∧
    parseIntModel [] 10 false = .err .invalidInput ∧
    parseIntModel ['x'] 10 false = .err .invalidInput ∧
    parseIntModel ['9','9','9','9','9','9','9','9','9','9','9','9','9','9','9','9','9','9','9','9'] 10 false =
      .err .outOfRange := by decide

/-! ## `cmp.x` — total comparison helpers and `*_or_*` loops -/

def cmpCompareInt (a b : Int) : Int :=
  if a < b then -1 else if a > b then 1 else 0

def cmpLessInt (a b : Int) : Bool := decide (a < b)

theorem cmpCompareInt_self (a : Int) : cmpCompareInt a a = 0 := by
  unfold cmpCompareInt; simp

theorem cmpCompareInt_eq_neg_one_iff (a b : Int) :
    cmpCompareInt a b = -1 ↔ a < b := by
  unfold cmpCompareInt
  by_cases h : a < b
  · simp [h]
  · by_cases h2 : a > b <;> simp [h, h2] <;> omega

theorem cmpCompareInt_eq_one_iff (a b : Int) :
    cmpCompareInt a b = 1 ↔ a > b := by
  unfold cmpCompareInt
  by_cases h : a < b
  · simp [h]; omega
  · by_cases h2 : a > b <;> simp [h, h2]

theorem cmpCompareInt_eq_zero_iff (a b : Int) :
    cmpCompareInt a b = 0 ↔ a = b := by
  unfold cmpCompareInt
  by_cases h : a < b
  · simp [h]; omega
  · by_cases h2 : a > b <;> simp [h, h2] <;> omega

theorem cmpCompareInt_antisym (a b : Int) :
    cmpCompareInt a b = -cmpCompareInt b a := by
  unfold cmpCompareInt
  by_cases h1 : a < b
  · have h2 : ¬ b < a := by omega
    have h3 : b > a := by omega
    simp [h1, h2, h3]
  · by_cases h2 : b < a
    · have h3 : a > b := h2
      simp [h1, h2, h3]
    · have h3 : ¬ a > b := by omega
      have h4 : ¬ b > a := by omega
      simp [h1, h2, h3, h4]

theorem cmpLessInt_iff (a b : Int) : cmpLessInt a b = true ↔ a < b := by
  unfold cmpLessInt
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem cmpLessInt_examples :
    cmpLessInt 1 2 = true ∧ cmpLessInt 2 1 = false ∧
    cmpLessInt 2 2 = false ∧ cmpCompareInt 1 2 = -1 ∧
    cmpCompareInt 2 1 = 1 ∧ cmpCompareInt 2 2 = 0 := by decide

/-- Abstract float ordering matching fixed `cmp_compare`: ordinary values use
    the ordered comparison, while NaN compares greater than every number and
    equal to another NaN. -/
inductive CmpOrderedValue where
  | number (value : Int)
  | nan
  deriving DecidableEq

def cmpCompareTotal : CmpOrderedValue → CmpOrderedValue → Int
  | .nan, .nan => 0
  | .nan, .number _ => 1
  | .number _, .nan => -1
  | .number a, .number b => cmpCompareInt a b

theorem cmpCompareTotal_nan_nan : cmpCompareTotal .nan .nan = 0 := rfl

theorem cmpCompareTotal_nan_number (n : Int) :
    cmpCompareTotal .nan (.number n) = 1 := rfl

theorem cmpCompareTotal_number_nan (n : Int) :
    cmpCompareTotal (.number n) .nan = -1 := rfl

theorem cmpCompareTotal_antisym (a b : CmpOrderedValue) :
    cmpCompareTotal a b = -cmpCompareTotal b a := by
  cases a with
  | nan =>
      cases b with
      | nan => simp [cmpCompareTotal]
      | number n => simp [cmpCompareTotal]
  | number x =>
      cases b with
      | nan => simp [cmpCompareTotal]
      | number y =>
          simp [cmpCompareTotal]
          exact cmpCompareInt_antisym x y

theorem cmpCompareTotal_examples :
    cmpCompareTotal (.number 1) (.number 2) = -1 ∧
    cmpCompareTotal (.number 2) (.number 2) = 0 ∧
    cmpCompareTotal (.number 3) (.number 2) = 1 ∧
    cmpCompareTotal .nan (.number 0) = 1 ∧
    cmpCompareTotal (.number 0) .nan = -1 ∧
    cmpCompareTotal .nan .nan = 0 := by decide

theorem cmpOrIntegers_zero_iff (xs : List Int) :
    orFirst (0 : Int) xs = 0 ↔ ∀ x ∈ xs, x = 0 :=
  orFirst_eq_zero_iff (z := (0 : Int)) xs

theorem cmpOrIntegers_mem (xs : List Int) (h : orFirst (0 : Int) xs ≠ 0) :
    orFirst (0 : Int) xs ∈ xs :=
  orFirst_mem 0 xs h

theorem cmpOrStrings_empty_iff (xs : List (List Char)) :
    orFirst ([] : List Char) xs = [] ↔ ∀ x ∈ xs, x = [] :=
  orFirst_eq_zero_iff (z := ([] : List Char)) xs

theorem cmpOrStrings_mem (xs : List (List Char)) (h : orFirst ([] : List Char) xs ≠ []) :
    orFirst ([] : List Char) xs ∈ xs :=
  orFirst_mem [] xs h

theorem cmpOrFloats_zero_iff (xs : List Float) :
    orFirst (0.0 : Float) xs = 0.0 ↔ ∀ x ∈ xs, x = 0.0 :=
  orFirst_eq_zero_iff (z := (0.0 : Float)) xs

theorem cmpOr_examples :
    orFirst (0 : Int) [0, 0, 3, 4] = 3 ∧
    orFirst (0 : Int) [0, 0, 0] = 0 ∧
    orFirst ([] : List Char) [[], [], ['x'], ['y']] = ['x'] ∧
    orFirst ([] : List Char) [[], []] = [] ∧
    orFirst (0.0 : Float) [0.0, 2.5, 0.0] = 2.5 := by decide


/-! ## `doccomment.x` — Go doc comment parsing/printing helpers -/

def docStr (s : String) : List Char := s.toList

def docIsBlankChar (c : Char) : Bool := decide (c = ' ' ∨ c = '\t')

def docIsBlank : List Char → Bool
  | [] => true
  | c :: cs => if c = ' ' ∨ c = '\t' then docIsBlank cs else false

theorem docIsBlank_nil : docIsBlank [] = true := rfl

theorem docIsBlank_iff (line : List Char) :
    docIsBlank line = true ↔ ∀ c ∈ line, c = ' ' ∨ c = '\t' := by
  induction line with
  | nil => simp [docIsBlank]
  | cons c cs ih =>
      unfold docIsBlank
      by_cases h : c = ' ' ∨ c = '\t'
      · simp [h, ih]
      · simp [h]

theorem docIsBlank_examples :
    docIsBlank (docStr " \t ") = true ∧
    docIsBlank (docStr "  x") = false ∧
    docIsBlank (docStr "") = true := by decide

def docLeadingSpace : List Char → Nat
  | [] => 0
  | c :: cs => if c = ' ' ∨ c = '\t' then 1 + docLeadingSpace cs else 0

theorem docLeadingSpace_le_length (line : List Char) :
    docLeadingSpace line ≤ line.length := by
  induction line with
  | nil => simp [docLeadingSpace]
  | cons c cs ih =>
      unfold docLeadingSpace
      by_cases h : c = ' ' ∨ c = '\t'
      · simp [h, List.length_cons]
        omega
      · simp [h]

theorem docLeadingSpace_pos_iff (line : List Char) :
    0 < docLeadingSpace line ↔
      ∃ c cs, line = c :: cs ∧ (c = ' ' ∨ c = '\t') := by
  cases line with
  | nil => simp [docLeadingSpace]
  | cons c cs =>
      unfold docLeadingSpace
      by_cases h : c = ' ' ∨ c = '\t'
      · simp [h]
        omega
      · simp [h]

theorem docLeadingSpace_examples :
    docLeadingSpace (docStr " \t x") = 3 ∧
    docLeadingSpace (docStr "abc") = 0 ∧
    docLeadingSpace [] = 0 ∧
    docLeadingSpace (docStr "\t ") = 2 := by decide

def docTrimRight (l : List Char) : List Char :=
  (l.reverse.dropWhile docIsBlankChar).reverse

theorem docTrimRight_nil : docTrimRight [] = [] := rfl

theorem docTrimRight_length_le (s : List Char) :
    (docTrimRight s).length ≤ s.length := by
  unfold docTrimRight
  simp only [List.length_reverse]
  have h := list_dropWhile_length_le docIsBlankChar s.reverse
  simpa [List.length_reverse] using h

theorem docTrimRight_examples :
    docTrimRight (docStr "abc \t") = docStr "abc" ∧
    docTrimRight (docStr " \t ") = [] ∧
    docTrimRight (docStr "a b  ") = docStr "a b" ∧
    docTrimRight [] = [] := by decide

def docTrim (l : List Char) : List Char := parseTrimL l

theorem docTrim_examples :
    docTrim (docStr "  hi \t") = docStr "hi" ∧
    docTrim (docStr "   ") = [] ∧
    docTrim [] = [] := by decide

def docHeadingHashes : List Char → Nat
  | [] => 0
  | c :: cs => if c = '#' then 1 + docHeadingHashes cs else 0

theorem docHeadingHashes_le_length (line : List Char) :
    docHeadingHashes line ≤ line.length := by
  induction line with
  | nil => simp [docHeadingHashes]
  | cons c cs ih =>
      unfold docHeadingHashes
      by_cases h : c = '#'
      · simp [h]; omega
      · simp [h]

def docIsHeading (line : List Char) : Bool :=
  let n := docHeadingHashes line
  decide (0 < n ∧ n + 1 < line.length ∧ (line.drop n).head? = some ' ')

theorem docIsHeading_iff (line : List Char) :
    docIsHeading line = true ↔
      0 < docHeadingHashes line ∧ docHeadingHashes line + 1 < line.length ∧
        (line.drop (docHeadingHashes line)).head? = some ' ' := by
  unfold docIsHeading
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem docIsHeading_length_ge (line : List Char) (h : docIsHeading line = true) :
    3 ≤ line.length := by
  have h' := (docIsHeading_iff line).mp h
  rcases h' with ⟨hn, hlt, _⟩
  omega

theorem docIsHeading_examples :
    docIsHeading (docStr "# Title") = true ∧
    docIsHeading (docStr "## Title") = true ∧
    docIsHeading (docStr "### Sub") = true ∧
    docIsHeading (docStr "# ") = false ∧
    docIsHeading (docStr "## ") = false ∧
    docIsHeading (docStr "##") = false ∧
    docIsHeading (docStr "#a") = false ∧
    docIsHeading (docStr "Title") = false := by decide

def docHeadingText (line : List Char) : List Char :=
  docTrim ((line.drop 1).dropWhile (fun c => decide (c = '#')))

theorem docHeadingText_single_hash (rest : List Char) :
    docHeadingText ('#' :: ' ' :: rest) = docTrim (' ' :: rest) := by
  unfold docHeadingText
  simp

theorem docHeadingText_examples :
    docHeadingText (docStr "# Title") = docStr "Title" ∧
    docHeadingText (docStr "## Sub  ") = docStr "Sub" ∧
    docHeadingText (docStr "###") = [] := by decide

structure DocListMarker where
  number : List Char
  content : List Char
  ok : Bool
  deriving DecidableEq

def docIsDigit (c : Char) : Bool :=
  decide ('0'.toNat ≤ c.toNat ∧ c.toNat ≤ '9'.toNat)

def docNumberedMarker (line : List Char) : DocListMarker :=
  let n := (line.takeWhile docIsDigit).length
  if 0 < n ∧ n < line.length ∧ n + 1 < line.length then
    match line.drop n with
    | sep :: ' ' :: rest =>
        if sep = '.' ∨ sep = ')' then
          ⟨line.take (n + 1), rest, true⟩
        else ⟨[], [], false⟩
    | _ => ⟨[], [], false⟩
  else ⟨[], [], false⟩

def docListMarker (line : List Char) : DocListMarker :=
  match line with
  | c :: ' ' :: rest =>
      if c = '*' ∨ c = '-' ∨ c = '+' then
        ⟨[], rest, true⟩
      else docNumberedMarker line
  | _ => docNumberedMarker line

theorem docListMarker_nil : docListMarker [] = ⟨[], [], false⟩ := by
  simp [docListMarker, docNumberedMarker]

theorem docListMarker_star (rest : List Char) :
    docListMarker ('*' :: ' ' :: rest) = ⟨[], rest, true⟩ := by
  simp [docListMarker]

theorem docListMarker_dash (rest : List Char) :
    docListMarker ('-' :: ' ' :: rest) = ⟨[], rest, true⟩ := by
  simp [docListMarker]

theorem docListMarker_plus (rest : List Char) :
    docListMarker ('+' :: ' ' :: rest) = ⟨[], rest, true⟩ := by
  simp [docListMarker]

theorem docListMarker_examples :
    docListMarker (docStr "1. foo") = ⟨docStr "1.", docStr "foo", true⟩ ∧
    docListMarker (docStr "12) bar") = ⟨docStr "12)", docStr "bar", true⟩ ∧
    docListMarker (docStr "1. ") = ⟨docStr "1.", [], true⟩ ∧
    docListMarker (docStr "1.x") = ⟨[], [], false⟩ ∧
    docListMarker (docStr "• x") = ⟨[], [], false⟩ ∧
    docListMarker (docStr "*  x") = ⟨[], docStr " x", true⟩ ∧
    docListMarker (docStr "*") = ⟨[], [], false⟩ := by decide

theorem docListMarker_bullet_content (rest : List Char) :
    (docListMarker ('-' :: ' ' :: rest)).ok = true ∧
    (docListMarker ('-' :: ' ' :: rest)).number = [] ∧
    (docListMarker ('-' :: ' ' :: rest)).content = rest := by
  simp [docListMarker_dash]

def docIsLinkDef : List Char → Bool
  | '[' :: rest =>
      let before := rest.takeWhile (fun c => decide (c ≠ ']'))
      match rest.drop before.length with
      | ']' :: ':' :: _ => true
      | _ => false
  | _ => false

theorem docIsLinkDef_examples :
    docIsLinkDef (docStr "[fmt]: https://x") = true ∧
    docIsLinkDef (docStr "[]:") = true ∧
    docIsLinkDef (docStr "[a] : x") = false ∧
    docIsLinkDef (docStr "[a]x") = false ∧
    docIsLinkDef (docStr "[abc") = false ∧
    docIsLinkDef (docStr "") = false ∧
    docIsLinkDef (docStr "a]: b") = false := by decide

structure DocLinkDefPair where
  text : List Char
  url : List Char
  deriving DecidableEq

def docParseLinkDef (line : List Char) : DocLinkDefPair :=
  let rest := line.drop 1
  let before := rest.takeWhile (fun c => decide (c ≠ ']'))
  let afterClose := rest.drop before.length
  let tail := afterClose.drop 2
  let url := docTrim (tail.dropWhile docIsBlankChar)
  ⟨before, url⟩

theorem docParseLinkDef_examples :
    docParseLinkDef (docStr "[fmt]: https://pkg.go.dev/fmt") =
      ⟨docStr "fmt", docStr "https://pkg.go.dev/fmt"⟩ ∧
    docParseLinkDef (docStr "[X]:   http://x") =
      ⟨docStr "X", docStr "http://x"⟩ ∧
    docParseLinkDef (docStr "[]:") = ⟨[], []⟩ ∧
    docParseLinkDef (docStr "[a]:\t\tu") = ⟨docStr "a", docStr "u"⟩ := by decide

theorem docParseLinkDef_text_eq (line : List Char) :
    (docParseLinkDef line).text =
      ((line.drop 1).takeWhile (fun c => decide (c ≠ ']'))) := rfl

def docEscapeChar (c : Char) : List Char :=
  if c = '<' then docStr "&lt;"
  else if c = '>' then docStr "&gt;"
  else if c = '&' then docStr "&amp;"
  else if c = '"' then docStr "&#34;"
  else [c]

def docEscapeHtml : List Char → List Char
  | [] => []
  | c :: cs => docEscapeChar c ++ docEscapeHtml cs

theorem docEscapeChar_length_pos (c : Char) :
    1 ≤ (docEscapeChar c).length := by
  unfold docEscapeChar
  by_cases h1 : c = '<'
  · simp [h1, docStr]
  · by_cases h2 : c = '>'
    · simp [h1, h2, docStr]
    · by_cases h3 : c = '&'
      · simp [h1, h2, h3, docStr]
      · by_cases h4 : c = '"'
        · simp [h1, h2, h3, h4, docStr]
        · simp [h1, h2, h3, h4]

theorem docEscapeChar_no_angle_quote (c : Char) :
    ∀ x ∈ docEscapeChar c, x ≠ '<' ∧ x ≠ '>' ∧ x ≠ '"' := by
  intro x hx
  unfold docEscapeChar at hx
  by_cases h1 : c = '<'
  · simp [h1, docStr] at hx
    rcases hx with rfl | rfl | rfl | rfl <;> decide
  · by_cases h2 : c = '>'
    · simp [h1, h2, docStr] at hx
      rcases hx with rfl | rfl | rfl | rfl <;> decide
    · by_cases h3 : c = '&'
      · simp [h1, h2, h3, docStr] at hx
        rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
      · by_cases h4 : c = '"'
        · simp [h1, h2, h3, h4, docStr] at hx
          rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
        · simp [h1, h2, h3, h4] at hx
          subst x
          exact ⟨h1, h2, h4⟩

theorem docEscapeHtml_length_ge (s : List Char) :
    s.length ≤ (docEscapeHtml s).length := by
  induction s with
  | nil => simp [docEscapeHtml]
  | cons c cs ih =>
      unfold docEscapeHtml
      rw [List.length_append, List.length_cons]
      have hc := docEscapeChar_length_pos c
      omega

theorem docEscapeHtml_no_angle_quote (s : List Char) :
    ∀ c ∈ docEscapeHtml s, c ≠ '<' ∧ c ≠ '>' ∧ c ≠ '"' := by
  induction s with
  | nil => simp [docEscapeHtml]
  | cons c cs ih =>
      intro x hx
      unfold docEscapeHtml at hx
      rw [List.mem_append] at hx
      rcases hx with hx | hx
      · exact docEscapeChar_no_angle_quote c x hx
      · exact ih x hx

theorem docEscapeHtml_examples :
    docEscapeHtml (docStr "<a href=\"x\">&") =
      docStr "&lt;a href=&#34;x&#34;&gt;&amp;" ∧
    docEscapeHtml (docStr "plain") = docStr "plain" ∧
    docEscapeHtml [] = [] := by decide

def docHeadingIdAllowed (c : Char) : Bool :=
  decide ((('a'.toNat ≤ c.toNat ∧ c.toNat ≤ 'z'.toNat) ∨
    ('A'.toNat ≤ c.toNat ∧ c.toNat ≤ 'Z'.toNat) ∨
    ('0'.toNat ≤ c.toNat ∧ c.toNat ≤ '9'.toNat) ∨ c = '_'))

def docHeadingIdChar (c : Char) : Char :=
  if docHeadingIdAllowed c = true then c else '_'

def docHeadingId (s : List Char) : List Char :=
  let t := docTrim s
  if t = [] then []
  else ['h', 'd', 'r', '-'] ++ t.map docHeadingIdChar

theorem docHeadingId_nil_iff (s : List Char) :
    docHeadingId s = [] ↔ docTrim s = [] := by
  unfold docHeadingId
  by_cases h : docTrim s = []
  · simp [h]
  · simp [h]

theorem docHeadingIdChar_allowed (c : Char) :
    docHeadingIdAllowed (docHeadingIdChar c) = true := by
  unfold docHeadingIdChar
  by_cases h : docHeadingIdAllowed c = true
  · simp [h]
  · simp [h]
    unfold docHeadingIdAllowed
    decide

theorem docHeadingId_length (s : List Char) (h : docTrim s ≠ []) :
    (docHeadingId s).length = 4 + (docTrim s).length := by
  unfold docHeadingId
  simp [h, List.length_map]
  omega

theorem docHeadingId_suffix_allowed (s : List Char) :
    ∀ c ∈ (docHeadingId s).drop 4, docHeadingIdAllowed c = true := by
  intro c hc
  unfold docHeadingId at hc
  by_cases h : docTrim s = []
  · simp [h] at hc
  · simp [h] at hc
    rcases hc with ⟨a, _ha, rfl⟩
    exact docHeadingIdChar_allowed a

theorem docHeadingId_examples :
    docHeadingId (docStr "Hello World") = docStr "hdr-Hello_World" ∧
    docHeadingId (docStr "  Foo_123  ") = docStr "hdr-Foo_123" ∧
    docHeadingId (docStr "a-b.c") = docStr "hdr-a_b_c" ∧
    docHeadingId (docStr "   ") = [] ∧
    docHeadingId [] = [] := by decide

def docDefaultLookupPackage (name : List Char) : Option (List Char) := some name

theorem docDefaultLookupPackage_iff (name : List Char) :
    docDefaultLookupPackage name = some name ∧
    docDefaultLookupPackage name ≠ none := by
  simp [docDefaultLookupPackage]

structure DocItem where
  number : List Char
  content : List Char
  deriving DecidableEq

def docItemText (it : DocItem) : List Char :=
  if it.number.length > 0 then it.number ++ [' '] ++ it.content
  else ['-', ' '] ++ it.content

def docItemsText : List DocItem → List Char
  | [] => []
  | it :: rest =>
      if rest = [] then docItemText it
      else docItemText it ++ ['\n'] ++ docItemsText rest

theorem docItemsText_nil : docItemsText [] = [] := rfl

theorem docItemsText_single (it : DocItem) :
    docItemsText (it :: []) = docItemText it := by
  simp [docItemsText]

theorem docItemText_numbered (it : DocItem) (h : it.number.length > 0) :
    docItemText it = it.number ++ [' '] ++ it.content := by
  unfold docItemText
  simp [h]

theorem docItemText_bullet (it : DocItem) (h : it.number.length = 0) :
    docItemText it = ['-', ' '] ++ it.content := by
  unfold docItemText
  simp [h]

theorem docItemsText_cons_newline (a b : DocItem) (rest : List DocItem) :
    docItemsText (a :: b :: rest) =
      docItemText a ++ ['\n'] ++ docItemsText (b :: rest) := by
  simp [docItemsText]

theorem docItemsText_examples :
    docItemsText [] = [] ∧
    docItemsText [⟨docStr "1.", docStr "one"⟩] = docStr "1. one" ∧
    docItemsText [⟨[], docStr "a"⟩, ⟨docStr "2)", docStr "b"⟩] =
      docStr "- a\n2) b" := by decide

inductive DocLineKind | blank | linkDef | heading | indented | listItem | paragraph
  deriving DecidableEq

def docClassifyLine (line : List Char) : DocLineKind :=
  if docIsBlank line = true then .blank
  else if docIsLinkDef line = true then .linkDef
  else if docIsHeading line = true then .heading
  else if docLeadingSpace line > 0 then .indented
  else if (docListMarker line).ok = true then .listItem
  else .paragraph

theorem docClassifyLine_precedence :
    docClassifyLine (docStr " \t ") = .blank ∧
    docClassifyLine (docStr "# Title") = .heading ∧
    docClassifyLine (docStr "[x]: u") = .linkDef ∧
    docClassifyLine (docStr "  code") = .indented ∧
    docClassifyLine (docStr "  * not-item") = .indented ∧
    docClassifyLine (docStr "- item") = .listItem ∧
    docClassifyLine (docStr "1. item") = .listItem ∧
    docClassifyLine (docStr "plain text") = .paragraph := by decide

structure DocLinkNode where
  text : List Char
  importPath : List Char
  recv : List Char
  name : List Char
  deriving DecidableEq

def docEndsWithSlash (b : List Char) : Bool :=
  match b.reverse with
  | '/' :: _ => true
  | _ => false

def docLinkDefaultUrl (link : DocLinkNode) (baseUrl : List Char) : List Char :=
  if link.importPath.length > 0 then
    let base := if docEndsWithSlash baseUrl = true then baseUrl else baseUrl ++ ['/']
    if link.name.length = 0 then base ++ link.importPath
    else if link.recv.length > 0 then
      base ++ link.importPath ++ ['#'] ++ link.recv ++ ['.'] ++ link.name
    else
      base ++ link.importPath ++ ['#'] ++ link.name
  else if link.recv.length > 0 then
    ['#'] ++ link.recv ++ ['.'] ++ link.name
  else
    ['#'] ++ link.name

theorem docEndsWithSlash_examples :
    docEndsWithSlash (docStr "https://pkg/") = true ∧
    docEndsWithSlash (docStr "https://pkg") = false ∧
    docEndsWithSlash [] = false := by decide

theorem docLinkDefaultUrl_examples :
    docLinkDefaultUrl ⟨[], docStr "fmt", [], docStr "Println"⟩ (docStr "https://pkg.go.dev") =
      docStr "https://pkg.go.dev/fmt#Println" ∧
    docLinkDefaultUrl ⟨[], docStr "fmt", [], docStr "Println"⟩ (docStr "https://pkg.go.dev/") =
      docStr "https://pkg.go.dev/fmt#Println" ∧
    docLinkDefaultUrl ⟨[], docStr "fmt", [], []⟩ (docStr "https://pkg.go.dev") =
      docStr "https://pkg.go.dev/fmt" ∧
    docLinkDefaultUrl ⟨[], docStr "fmt", [], []⟩ (docStr "https://pkg.go.dev/") =
      docStr "https://pkg.go.dev/fmt" ∧
    docLinkDefaultUrl ⟨[], [], docStr "T", docStr "M"⟩ (docStr "https://pkg.go.dev") =
      docStr "#T.M" ∧
    docLinkDefaultUrl ⟨[], docStr "fmt", docStr "T", docStr "M"⟩ (docStr "https://pkg.go.dev") =
      docStr "https://pkg.go.dev/fmt#T.M" ∧
    docLinkDefaultUrl ⟨[], docStr "fmt", docStr "T", []⟩ (docStr "https://pkg") =
      docStr "https://pkg/fmt" ∧
    docLinkDefaultUrl ⟨[], [], [], docStr "Sym"⟩ (docStr "https://pkg.go.dev") =
      docStr "#Sym" ∧
    docLinkDefaultUrl ⟨[], [], [], []⟩ [] = docStr "#" := by decide

theorem docLinkDefaultUrl_no_import_with_recv (recv name base : List Char)
    (h : recv.length > 0) :
    docLinkDefaultUrl ⟨[], [], recv, name⟩ base =
      ['#'] ++ recv ++ ['.'] ++ name := by
  unfold docLinkDefaultUrl
  simp [h]

theorem docLinkDefaultUrl_no_import_no_recv (name base : List Char) :
    docLinkDefaultUrl ⟨[], [], [], name⟩ base = ['#'] ++ name := by
  unfold docLinkDefaultUrl
  simp

theorem docLinkDefaultUrl_import_base_slash (imp sym base : List Char)
    (hi : imp.length > 0) (hs : docEndsWithSlash base = true) (hsym : sym.length > 0) :
    docLinkDefaultUrl ⟨[], imp, [], sym⟩ base =
      base ++ imp ++ ['#'] ++ sym := by
  have hsne : sym ≠ [] := by
    intro he
    rw [he] at hsym
    simp at hsym
  unfold docLinkDefaultUrl
  simp [hi, hs, hsne]

theorem docLinkDefaultUrl_import_base_no_slash (imp sym base : List Char)
    (hi : imp.length > 0) (hs : docEndsWithSlash base = false) (hsym : sym.length > 0) :
    docLinkDefaultUrl ⟨[], imp, [], sym⟩ base =
      base ++ ['/'] ++ imp ++ ['#'] ++ sym := by
  have hsne : sym ≠ [] := by
    intro he
    rw [he] at hsym
    simp at hsym
  unfold docLinkDefaultUrl
  simp [hi, hs, hsne]

theorem docLinkDefaultUrl_import_empty_name (imp base : List Char)
    (hi : imp.length > 0) :
    docLinkDefaultUrl ⟨[], imp, [], []⟩ base =
      (if docEndsWithSlash base = true then base else base ++ ['/']) ++ imp := by
  unfold docLinkDefaultUrl
  simp [hi]

/-! ## `doclink.x` — inline span parsing and rendering -/

structure DocSpanList where
  kinds : List Nat
  texts : List (List Char)
  urls : List (List Char)
  extra : List (List Char)
  deriving DecidableEq

def docSpanEmpty : DocSpanList := ⟨[], [], [], []⟩

def pushSpan (sp : DocSpanList) (kind : Nat) (text url extra : List Char) : DocSpanList :=
  { kinds := sp.kinds ++ [kind]
    texts := sp.texts ++ [text]
    urls := sp.urls ++ [url]
    extra := sp.extra ++ [extra] }

def DocSpanList.WellFormed (sp : DocSpanList) : Prop :=
  sp.kinds.length = sp.texts.length ∧
  sp.texts.length = sp.urls.length ∧
  sp.urls.length = sp.extra.length

theorem docSpanEmpty_wellFormed : docSpanEmpty.WellFormed := by
  simp [docSpanEmpty, DocSpanList.WellFormed]

theorem pushSpan_wellFormed (sp : DocSpanList) (h : sp.WellFormed)
    (kind : Nat) (text url extra : List Char) :
    (pushSpan sp kind text url extra).WellFormed := by
  rcases sp with ⟨kinds, texts, urls, extra_⟩
  rcases h with ⟨h1, h2, h3⟩
  simp [pushSpan, DocSpanList.WellFormed]
  refine ⟨?_, ?_, ?_⟩ <;> omega

def doclinkRange (l : List Char) (a b : Nat) : List Char :=
  (l.drop a).take (b - a)

def doclinkScan (stop : Char → Bool) : List Char → Nat
  | [] => 0
  | c :: cs => if stop c = true then 0 else 1 + doclinkScan stop cs

def doclinkStarStop (c : Char) : Bool := decide (c = '*' ∨ c = '\n')
def doclinkBracketStop (c : Char) : Bool := decide (c = ']' ∨ c = '\n')
def doclinkParenStop (c : Char) : Bool := decide (c = ')' ∨ c = '\n')
def doclinkSpaceStop (c : Char) : Bool := decide (c = ' ' ∨ c = '\n' ∨ c = '\t')

def DOC_HTTPS : List Char := ['h', 't', 't', 'p', 's', ':', '/', '/']
def DOC_HTTP : List Char := ['h', 't', 't', 'p', ':', '/', '/']

structure DocLinkState where
  i : Nat
  plainStart : Nat
  spans : DocSpanList
  deriving DecidableEq

def doclinkPushPlainIf (sp : DocSpanList) (text : List Char)
    (plainStart i : Nat) : DocSpanList :=
  if i > plainStart then
    pushSpan sp 0 (doclinkRange text plainStart i) [] []
  else sp

def doclinkMakeDocLink (text : List Char) (st : DocLinkState)
    (plainStart i j : Nat) : DocLinkState :=
  let sp := doclinkPushPlainIf st.spans text plainStart i
  let label := doclinkRange text (i + 1) j
  ⟨j + 1, j + 1, pushSpan sp 3 label [] label⟩

def doclinkStep (text : List Char) (st : DocLinkState) : DocLinkState :=
  let i := st.i
  let plainStart := st.plainStart
  let length := text.length
  if i < length then
    let ch := text.getD i (Char.ofNat 0)
    if ch = '*' ∧ i + 1 < length ∧
        text.getD (i + 1) (Char.ofNat 0) ≠ ' ' ∧
        text.getD (i + 1) (Char.ofNat 0) ≠ '*' then
      let j := i + 1 + doclinkScan doclinkStarStop (text.drop (i + 1))
      if j < length ∧ text.getD j (Char.ofNat 0) = '*' ∧ j > i + 1 then
        let sp := doclinkPushPlainIf st.spans text plainStart i
        let sp2 := pushSpan sp 1 (doclinkRange text (i + 1) j) [] []
        ⟨j + 1, j + 1, sp2⟩
      else
        ⟨i + 1, plainStart, st.spans⟩
    else if ch = '[' then
      let j := i + 1 + doclinkScan doclinkBracketStop (text.drop (i + 1))
      if j < length ∧ text.getD j (Char.ofNat 0) = ']' then
        if j + 1 < length ∧ text.getD (j + 1) (Char.ofNat 0) = '(' then
          let k := j + 2 + doclinkScan doclinkParenStop (text.drop (j + 2))
          if k < length ∧ text.getD k (Char.ofNat 0) = ')' then
            let sp := doclinkPushPlainIf st.spans text plainStart i
            let sp2 := pushSpan sp 2
              (doclinkRange text (i + 1) j) (doclinkRange text (j + 2) k) []
            ⟨k + 1, k + 1, sp2⟩
          else
            doclinkMakeDocLink text st plainStart i j
        else
          doclinkMakeDocLink text st plainStart i j
      else
        ⟨i + 1, plainStart, st.spans⟩
    else if ch = 'h' ∧
        ((i + 8 ≤ length ∧ doclinkRange text i (i + 8) = DOC_HTTPS) ∨
         (i + 7 ≤ length ∧ doclinkRange text i (i + 7) = DOC_HTTP)) then
      let j := i + doclinkScan doclinkSpaceStop (text.drop i)
      let url := doclinkRange text i j
      let sp := doclinkPushPlainIf st.spans text plainStart i
      let sp2 := pushSpan sp 2 url url []
      ⟨j, j, sp2⟩
    else
      ⟨i + 1, plainStart, st.spans⟩
  else st

def doclinkFinish (text : List Char) (st : DocLinkState) : DocSpanList :=
  doclinkPushPlainIf st.spans text st.plainStart text.length

def doclinkLoop (text : List Char) : Nat → DocLinkState → DocSpanList
  | 0, st => doclinkFinish text st
  | fuel + 1, st =>
      if st.i < text.length then
        doclinkLoop text fuel (doclinkStep text st)
      else
        doclinkFinish text st

def doclinkParseInline (text : List Char) : DocSpanList :=
  doclinkLoop text (text.length + 1) ⟨0, 0, docSpanEmpty⟩

theorem doclinkPushPlainIf_wellFormed (sp : DocSpanList) (text : List Char)
    (plainStart i : Nat) (h : sp.WellFormed) :
    (doclinkPushPlainIf sp text plainStart i).WellFormed := by
  unfold doclinkPushPlainIf
  by_cases hp : i > plainStart
  · simp [hp]
    exact pushSpan_wellFormed sp h 0 _ [] []
  · simp [hp, h]

theorem doclinkMakeDocLink_wellFormed (text : List Char) (st : DocLinkState)
    (plainStart i j : Nat) (h : st.spans.WellFormed) :
    (doclinkMakeDocLink text st plainStart i j).spans.WellFormed := by
  unfold doclinkMakeDocLink
  apply pushSpan_wellFormed
  exact doclinkPushPlainIf_wellFormed _ _ _ _ h

theorem doclinkStep_wellFormed (text : List Char) (st : DocLinkState)
    (h : st.spans.WellFormed) : (doclinkStep text st).spans.WellFormed := by
  unfold doclinkStep
  dsimp only
  split
  · split
    · split
      · apply pushSpan_wellFormed
        exact doclinkPushPlainIf_wellFormed _ _ _ _ h
      · exact h
    · split
      · split
        · split
          · split
            · apply pushSpan_wellFormed
              exact doclinkPushPlainIf_wellFormed _ _ _ _ h
            · exact doclinkMakeDocLink_wellFormed text st _ _ _ h
          · exact doclinkMakeDocLink_wellFormed text st _ _ _ h
        · exact h
      · split
        · apply pushSpan_wellFormed
          exact doclinkPushPlainIf_wellFormed _ _ _ _ h
        · exact h
  · exact h

theorem doclinkFinish_wellFormed (text : List Char) (st : DocLinkState)
    (h : st.spans.WellFormed) : (doclinkFinish text st).WellFormed := by
  unfold doclinkFinish
  exact doclinkPushPlainIf_wellFormed _ _ _ _ h

theorem doclinkLoop_wellFormed (text : List Char) :
    ∀ fuel st, st.spans.WellFormed →
      (doclinkLoop text fuel st).WellFormed := by
  intro fuel
  induction fuel with
  | zero =>
      intro st h
      unfold doclinkLoop
      exact doclinkFinish_wellFormed text st h
  | succ fuel ih =>
      intro st h
      unfold doclinkLoop
      split
      · apply ih
        exact doclinkStep_wellFormed text st h
      · exact doclinkFinish_wellFormed text st h

theorem doclinkParseInline_wellFormed (text : List Char) :
    (doclinkParseInline text).WellFormed := by
  unfold doclinkParseInline
  exact doclinkLoop_wellFormed text (text.length + 1) _ docSpanEmpty_wellFormed

def docConcat : List (List Char) → List Char
  | [] => []
  | x :: xs => x ++ docConcat xs

theorem docConcat_append_single (xs : List (List Char)) (a : List Char) :
    docConcat (xs ++ [a]) = docConcat xs ++ a := by
  induction xs with
  | nil => simp [docConcat]
  | cons x xs ih =>
      simp [docConcat, ih, List.append_assoc]

def doclinkSpansText (sp : DocSpanList) : List Char := docConcat sp.texts

theorem doclinkSpansText_empty : doclinkSpansText docSpanEmpty = [] := rfl

theorem doclinkSpansText_pushSpan (sp : DocSpanList) (kind : Nat)
    (text url extra : List Char) :
    doclinkSpansText (pushSpan sp kind text url extra) =
      doclinkSpansText sp ++ text := by
  unfold doclinkSpansText pushSpan
  exact docConcat_append_single sp.texts text

theorem doclinkSpansText_ignores_kinds_urls_extra (sp : DocSpanList) :
    doclinkSpansText sp = docConcat sp.texts := rfl

theorem doclinkParseInline_empty :
    doclinkParseInline [] = docSpanEmpty := by decide

theorem doclinkParseInline_examples :
    doclinkParseInline (docStr "hi") =
      ⟨[0], [docStr "hi"], [[]], [[]]⟩ ∧
    doclinkParseInline (docStr "a *b*") =
      ⟨[0, 1], [docStr "a ", docStr "b"], [[], []], [[], []]⟩ ∧
    doclinkParseInline (docStr "[txt](url)") =
      ⟨[2], [docStr "txt"], [docStr "url"], [[]]⟩ ∧
    doclinkParseInline (docStr "[fmt.Println]") =
      ⟨[3], [docStr "fmt.Println"], [[]], [docStr "fmt.Println"]⟩ ∧
    doclinkParseInline (docStr "https://a") =
      ⟨[2], [docStr "https://a"], [docStr "https://a"], [[]]⟩ ∧
    doclinkParseInline (docStr "a *b") =
      ⟨[0], [docStr "a *b"], [[]], [[]]⟩ ∧
    doclinkParseInline (docStr "* x*") =
      ⟨[0], [docStr "* x*"], [[]], [[]]⟩ ∧
    doclinkParseInline (docStr "**") =
      ⟨[0], [docStr "**"], [[]], [[]]⟩ := by decide

theorem doclinkParseInline_malformed_link :
    doclinkParseInline (docStr "[a](b") =
      ⟨[3, 0], [docStr "a", docStr "(b"], [[], []], [docStr "a", []]⟩ ∧
    doclinkParseInline (docStr "see https://x/y now") =
      ⟨[0, 2, 0],
       [docStr "see ", docStr "https://x/y", docStr " now"],
       [[], docStr "https://x/y", []],
       [[], [], []]⟩ := by decide

theorem doclinkParseInline_spansText_examples :
    doclinkSpansText (doclinkParseInline (docStr "a *b* [c](u)")) =
      docStr "a b c" ∧
    doclinkSpansText (doclinkParseInline (docStr "https://x")) =
      docStr "https://x" := by decide


/-! ## Shared X core `Error` model for `error3x.x` / `errorx.x` -/

inductive XErrKind where
  | notFound | permissionDenied | alreadyExists | invalidInput | invalidData | outOfRange
  | unsupported | interrupted | wouldBlock | ioFailure | invalidState | other
  deriving DecidableEq

structure XError where
  kind : XErrKind
  message : List Char
  code : Int
  deriving DecidableEq

def xErrKindCode : XErrKind → Int
  | .notFound => 0
  | .permissionDenied => 1
  | .alreadyExists => 2
  | .invalidInput => 3
  | .invalidData => 4
  | .outOfRange => 5
  | .unsupported => 6
  | .interrupted => 7
  | .wouldBlock => 8
  | .ioFailure => 9
  | .invalidState => 10
  | .other => 11

def xErrorNew (kind : XErrKind) (message : List Char) (code : Int := 0) : XError :=
  { kind := kind, message := message, code := code }

theorem xErrKindCode_values :
    xErrKindCode .notFound = 0 ∧ xErrKindCode .permissionDenied = 1 ∧
    xErrKindCode .alreadyExists = 2 ∧ xErrKindCode .invalidInput = 3 ∧
    xErrKindCode .invalidData = 4 ∧ xErrKindCode .outOfRange = 5 ∧
    xErrKindCode .unsupported = 6 ∧ xErrKindCode .interrupted = 7 ∧
    xErrKindCode .wouldBlock = 8 ∧ xErrKindCode .ioFailure = 9 ∧
    xErrKindCode .invalidState = 10 ∧ xErrKindCode .other = 11 := by decide

/-! ## `error3x.x` — description/source/Request/Report helpers -/

structure ErrorRequest where
  requested : List Char
  provided : List (Option (List Char))
  deriving DecidableEq

structure ErrorReport where
  message : List Char
  prettyMode : Bool
  backtraceVisible : Bool
  deriving DecidableEq

def error3xDescription (error : XError) : List Char := error.message

def error3xCause (_error : XError) : Option XError := none

def error3xSource (_error : XError) : Option XError := none

def error3xSources (error : XError) : List XError := [error]

theorem error3x_description_is_message (error : XError) :
    error3xDescription error = error.message := rfl

theorem error3x_cause_none (error : XError) : error3xCause error = none := rfl

theorem error3x_source_none (error : XError) : error3xSource error = none := rfl

theorem error3x_sources_length (error : XError) : (error3xSources error).length = 1 := by
  simp [error3xSources]

theorem error3x_sources_mem (error : XError) : error ∈ error3xSources error := by
  simp [error3xSources]

def error3xMatchesType (error : XError) (typeName : List Char) : Bool :=
  decide (error.message = typeName)

theorem error3x_matches_type_iff (error : XError) (typeName : List Char) :
    error3xMatchesType error typeName = true ↔ error.message = typeName := by
  unfold error3xMatchesType
  exact ⟨of_decide_eq_true, decide_eq_true⟩

def error3xProvideWitness (error : XError) (request : ErrorRequest) : Bool :=
  error3xMatchesType error request.requested

theorem error3x_provide_witness_iff (error : XError) (request : ErrorRequest) :
    error3xProvideWitness error request = true ↔ request.requested = error.message := by
  unfold error3xProvideWitness
  have h := error3x_matches_type_iff error request.requested
  constructor
  · intro hh
    exact (h.mp hh).symm
  · intro hh
    exact h.mpr hh.symm

/-- Model of `provide`: on a matching type name, fills the first provider slot
    with the error message (the flat record's type name). -/
def error3xProvide (error : XError) (request : ErrorRequest) : ErrorRequest :=
  if error3xMatchesType error request.requested = true then
    { request with provided :=
        match request.provided with
        | _ :: rest => some error.message :: rest
        | [] => [some error.message] }
  else request

theorem error3x_provide_match (error : XError) (rest : List (Option (List Char))) :
    (error3xProvide error { requested := error.message, provided := none :: rest }).provided =
      some error.message :: rest := by
  simp [error3xProvide, error3xMatchesType]

theorem error3x_provide_mismatch (error : XError) (request : ErrorRequest)
    (h : error.message ≠ request.requested) :
    error3xProvide error request = request := by
  unfold error3xProvide
  have hm : error3xMatchesType error request.requested ≠ true := by
    intro hh
    exact h ((error3x_matches_type_iff error request.requested).mp hh)
  simp [hm]

def error3xIs (error : XError) (typeName : List Char) : Bool :=
  error3xMatchesType error typeName

theorem error3x_is_iff (error : XError) (typeName : List Char) :
    error3xIs error typeName = true ↔ error.message = typeName := by
  unfold error3xIs
  exact error3x_matches_type_iff error typeName

def error3xDowncastRef (error : XError) (typeName : List Char) : Option XError :=
  if error3xMatchesType error typeName = true then some error else none

def error3xDowncastMut (error : XError) (typeName : List Char) : Option XError :=
  error3xDowncastRef error typeName

def error3xDowncast (error : XError) (typeName : List Char) : Option XError :=
  error3xDowncastRef error typeName

theorem error3x_downcast_ref_some_iff (error : XError) (typeName : List Char) :
    error3xDowncastRef error typeName = some error ↔ error.message = typeName := by
  unfold error3xDowncastRef
  by_cases h : error3xMatchesType error typeName = true
  · rw [if_pos h]
    simp only [true_iff]
    exact (error3x_matches_type_iff error typeName).mp h
  · rw [if_neg h]
    constructor
    · intro hnone
      cases hnone
    · intro hm
      exfalso
      exact absurd ((error3x_matches_type_iff error typeName).mpr hm) h

theorem error3x_downcast_ref_none (error : XError) (typeName : List Char)
    (h : error.message ≠ typeName) : error3xDowncastRef error typeName = none := by
  unfold error3xDowncastRef
  have hm : error3xMatchesType error typeName ≠ true := by
    intro hh
    exact h ((error3x_matches_type_iff error typeName).mp hh)
  simp [hm]

theorem error3x_downcast_mut_eq (error : XError) (typeName : List Char) :
    error3xDowncastMut error typeName = error3xDowncastRef error typeName := rfl

theorem error3x_downcast_eq (error : XError) (typeName : List Char) :
    error3xDowncast error typeName = error3xDowncastRef error typeName := rfl

/-- Fixed consistency: `is` and a successful `downcast_ref` use the same type
    match predicate. -/
theorem error3x_is_downcast_ref_agree (error : XError) (typeName : List Char) :
    error3xIs error typeName = true ↔ error3xDowncastRef error typeName = some error := by
  rw [error3x_is_iff, error3x_downcast_ref_some_iff]

theorem error3x_is_examples :
    error3xIs ⟨XErrKind.invalidInput, docStr "bad", 0⟩ (docStr "bad") = true ∧
    error3xIs ⟨XErrKind.other, docStr "x", 0⟩ (docStr "x") = true ∧
    error3xIs ⟨XErrKind.notFound, docStr "x", 0⟩ (docStr "y") = false ∧
    error3xIs ⟨XErrKind.other, [], 0⟩ [] = true := by decide

theorem error3x_provide_examples :
    (error3xProvide ⟨XErrKind.other, docStr "T", 0⟩ ⟨docStr "T", [none]⟩).provided =
      [some (docStr "T")] ∧
    (error3xProvide ⟨XErrKind.other, docStr "T", 0⟩ ⟨docStr "U", [none]⟩).provided =
      [none] := by decide

def error3xRequestNew (requested : List Char) : ErrorRequest :=
  { requested := requested, provided := [none] }

def xSetFirstSome {α : Type} (opts : List (Option α)) (value : α) : List (Option α) :=
  match opts with
  | _ :: rest => some value :: rest
  | [] => [some value]

def error3xRequestProvideRef (request : ErrorRequest) (value : List Char) : ErrorRequest :=
  { request with provided := xSetFirstSome request.provided value }

def error3xRequestProvideRefWith (request : ErrorRequest) (make : Unit → List Char) : ErrorRequest :=
  error3xRequestProvideRef request (make ())

def error3xRequestProvideValue (request : ErrorRequest) (value : List Char) : ErrorRequest :=
  error3xRequestProvideRef request value

def error3xRequestProvideValueWith (request : ErrorRequest) (make : Unit → List Char) : ErrorRequest :=
  error3xRequestProvideRef request (make ())

theorem error3x_request_new_fields (requested : List Char) :
    (error3xRequestNew requested).requested = requested ∧
    (error3xRequestNew requested).provided = [none] := by
  simp [error3xRequestNew]

theorem error3x_request_provide_ref_new (requested value : List Char) :
    error3xRequestProvideRef (error3xRequestNew requested) value =
      ⟨requested, [some value]⟩ := rfl

theorem error3x_request_provide_ref_requested (request : ErrorRequest) (value : List Char) :
    (error3xRequestProvideRef request value).requested = request.requested := rfl

theorem error3x_request_provide_ref_head (request : ErrorRequest) (value : List Char)
    (h : request.provided ≠ []) :
    (error3xRequestProvideRef request value).provided.head? = some (some value) := by
  cases hreq : request.provided with
  | nil => exact absurd hreq h
  | cons o rest =>
      simp [error3xRequestProvideRef, xSetFirstSome, hreq]

theorem error3x_request_provide_ref_with_eq (request : ErrorRequest)
    (make : Unit → List Char) :
    error3xRequestProvideRefWith request make =
      error3xRequestProvideRef request (make ()) := rfl

theorem error3x_request_provide_value_eq (request : ErrorRequest) (value : List Char) :
    error3xRequestProvideValue request value =
      error3xRequestProvideRef request value := rfl

theorem error3x_request_provide_value_with_eq (request : ErrorRequest)
    (make : Unit → List Char) :
    error3xRequestProvideValueWith request make =
      error3xRequestProvideRef request (make ()) := rfl

def error3xRequestWouldBeSatisfiedByRefOf (request : ErrorRequest)
    (typeName : List Char) : Bool :=
  decide (request.requested = typeName)

def error3xRequestWouldBeSatisfiedByValueOf (request : ErrorRequest)
    (typeName : List Char) : Bool :=
  decide (request.requested = typeName)

theorem error3x_request_would_be_ref_iff (request : ErrorRequest)
    (typeName : List Char) :
    error3xRequestWouldBeSatisfiedByRefOf request typeName = true ↔
      request.requested = typeName := by
  unfold error3xRequestWouldBeSatisfiedByRefOf
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem error3x_request_would_be_value_iff (request : ErrorRequest)
    (typeName : List Char) :
    error3xRequestWouldBeSatisfiedByValueOf request typeName = true ↔
      request.requested = typeName := by
  unfold error3xRequestWouldBeSatisfiedByValueOf
  exact ⟨of_decide_eq_true, decide_eq_true⟩

def xFirstOption {α : Type} : List (Option α) → Option α
  | o :: _ => o
  | [] => none

def error3xRequestRef (request : ErrorRequest) (typeName : List Char) : Option (List Char) :=
  if request.requested ≠ typeName then none else xFirstOption request.provided

def error3xRequestValue (request : ErrorRequest) (typeName : List Char) : Option (List Char) :=
  error3xRequestRef request typeName

theorem error3x_request_ref_mismatch (request : ErrorRequest) (typeName : List Char)
    (h : request.requested ≠ typeName) :
    error3xRequestRef request typeName = none := by
  unfold error3xRequestRef
  simp [h]

theorem error3x_request_ref_match (request : ErrorRequest) (typeName : List Char)
    (h : request.requested = typeName) :
    error3xRequestRef request typeName = xFirstOption request.provided := by
  unfold error3xRequestRef
  simp [h]

theorem error3x_request_ref_roundtrip (requested value : List Char) :
    error3xRequestRef
      (error3xRequestProvideRef (error3xRequestNew requested) value) requested =
      some value := by
  rw [error3x_request_provide_ref_new]
  unfold error3xRequestRef xFirstOption
  simp

theorem error3x_request_ref_wrong_type (requested value other : List Char)
    (h : requested ≠ other) :
    error3xRequestRef
      (error3xRequestProvideRef (error3xRequestNew requested) value) other = none := by
  rw [error3x_request_provide_ref_new]
  unfold error3xRequestRef xFirstOption
  simp [h]

theorem error3x_request_ref_before_provide (requested : List Char) :
    error3xRequestRef (error3xRequestNew requested) requested = none := by
  unfold error3xRequestNew error3xRequestRef xFirstOption
  simp

theorem error3x_request_would_be_vs_ref (requested : List Char) :
    error3xRequestWouldBeSatisfiedByRefOf (error3xRequestNew requested) requested = true ∧
    error3xRequestRef (error3xRequestNew requested) requested = none := by
  constructor
  · unfold error3xRequestWouldBeSatisfiedByRefOf error3xRequestNew
    simp
  · exact error3x_request_ref_before_provide requested

theorem error3x_request_value_eq_ref (request : ErrorRequest) (typeName : List Char) :
    error3xRequestValue request typeName = error3xRequestRef request typeName := rfl

def error3xReportNew (error : XError) : ErrorReport :=
  { message := error.message, prettyMode := false, backtraceVisible := false }

def error3xReportPretty (report : ErrorReport) : ErrorReport :=
  { report with prettyMode := true }

def error3xReportShowBacktrace (report : ErrorReport) (visible : Bool) : ErrorReport :=
  { report with backtraceVisible := visible }

theorem error3x_report_new_fields (error : XError) :
    (error3xReportNew error).message = error.message ∧
    (error3xReportNew error).prettyMode = false ∧
    (error3xReportNew error).backtraceVisible = false := by
  simp [error3xReportNew]

theorem error3x_report_pretty_fields (report : ErrorReport) :
    (error3xReportPretty report).message = report.message ∧
    (error3xReportPretty report).prettyMode = true ∧
    (error3xReportPretty report).backtraceVisible = report.backtraceVisible := by
  simp [error3xReportPretty]

theorem error3x_report_show_backtrace_fields (report : ErrorReport) (visible : Bool) :
    (error3xReportShowBacktrace report visible).message = report.message ∧
    (error3xReportShowBacktrace report visible).prettyMode = report.prettyMode ∧
    (error3xReportShowBacktrace report visible).backtraceVisible = visible := by
  simp [error3xReportShowBacktrace]

theorem error3x_report_pretty_idempotent (report : ErrorReport) :
    error3xReportPretty (error3xReportPretty report) =
      error3xReportPretty report := by
  cases report; rfl

theorem error3x_report_show_backtrace_idempotent (report : ErrorReport) (visible : Bool) :
    error3xReportShowBacktrace (error3xReportShowBacktrace report visible) visible =
      error3xReportShowBacktrace report visible := by
  cases report; rfl

theorem error3x_report_pretty_preserves_backtrace (report : ErrorReport) :
    (error3xReportPretty report).backtraceVisible = report.backtraceVisible := by
  simp [error3xReportPretty]

theorem error3x_report_show_preserves_pretty (report : ErrorReport) (visible : Bool) :
    (error3xReportShowBacktrace report visible).prettyMode = report.prettyMode := by
  simp [error3xReportShowBacktrace]

/-! ## `errorx.x` — classification, joining, sentinels, timeout, As/AsType -/

def errorxIs (problem target : XError) : Bool :=
  decide (xErrKindCode problem.kind = xErrKindCode target.kind ∧
    problem.code = target.code)

theorem errorx_is_iff (problem target : XError) :
    errorxIs problem target = true ↔
      xErrKindCode problem.kind = xErrKindCode target.kind ∧
      problem.code = target.code := by
  unfold errorxIs
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem errorx_is_refl (problem : XError) : errorxIs problem problem = true := by
  unfold errorxIs; simp

theorem errorx_is_comm (a b : XError) : errorxIs a b = errorxIs b a := by
  unfold errorxIs
  have hp : (xErrKindCode b.kind = xErrKindCode a.kind ∧ b.code = a.code) ↔
      (xErrKindCode a.kind = xErrKindCode b.kind ∧ a.code = b.code) := by
    constructor
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
  simp only [hp]

theorem errorx_is_examples :
    errorxIs ⟨XErrKind.notFound, docStr "a", 7⟩ ⟨XErrKind.notFound, docStr "b", 7⟩ = true ∧
    errorxIs ⟨XErrKind.notFound, docStr "a", 7⟩ ⟨XErrKind.notFound, docStr "a", 8⟩ = false ∧
    errorxIs ⟨XErrKind.notFound, docStr "a", 7⟩ ⟨XErrKind.other, docStr "a", 7⟩ = false ∧
    errorxIs ⟨XErrKind.other, docStr "a", 0⟩ ⟨XErrKind.other, docStr "z", 0⟩ = true := by decide

def errorxJoinMessages : List XError → List Char
  | [] => []
  | e :: [] => e.message
  | e :: (e2 :: rest) => e.message ++ ['\n'] ++ errorxJoinMessages (e2 :: rest)

def errorxJoin : List XError → XError
  | [] => { kind := XErrKind.other, message := [], code := 0 }
  | e :: rest => { e with message := errorxJoinMessages (e :: rest) }

theorem errorx_join_nil :
    errorxJoin [] = { kind := XErrKind.other, message := [], code := 0 } := rfl

theorem errorx_join_single (e : XError) : errorxJoin [e] = e := by
  cases e with
  | mk k m c => simp [errorxJoin, errorxJoinMessages]

theorem errorx_join_preserves_head_kind_code (e : XError) (rest : List XError) :
    (errorxJoin (e :: rest)).kind = e.kind ∧
    (errorxJoin (e :: rest)).code = e.code := by
  cases rest <;> simp [errorxJoin]

theorem errorx_join_examples :
    errorxJoin [⟨XErrKind.invalidInput, docStr "a", 1⟩,
                ⟨XErrKind.notFound, docStr "b", 2⟩,
                ⟨XErrKind.other, docStr "c", 3⟩] =
      ⟨XErrKind.invalidInput, docStr "a\nb\nc", 1⟩ ∧
    errorxJoin [⟨XErrKind.other, docStr "", 0⟩,
                ⟨XErrKind.other, docStr "", 0⟩] =
      ⟨XErrKind.other, docStr "\n", 0⟩ ∧
    errorxJoin [] = ⟨XErrKind.other, [], 0⟩ := by decide

def errorxMsgLenSum : List XError → Nat
  | [] => 0
  | e :: es => e.message.length + errorxMsgLenSum es

theorem errorx_join_message_length (es : List XError) :
    (errorxJoinMessages es).length =
      errorxMsgLenSum es + (es.length - 1) := by
  induction es with
  | nil => simp [errorxJoinMessages, errorxMsgLenSum]
  | cons e rest ih =>
      cases rest with
      | nil => simp [errorxJoinMessages, errorxMsgLenSum]
      | cons e2 r =>
          simp only [errorxJoinMessages, errorxMsgLenSum, List.length_cons, List.length_append]
          rw [ih]
          simp only [errorxMsgLenSum, List.length_cons, List.length_nil]
          omega

theorem errorx_join_message_nil_iff (es : List XError) :
    errorxJoinMessages es = [] ↔
      es = [] ∨ (∃ e, es = [e] ∧ e.message = []) := by
  cases es with
  | nil => simp [errorxJoinMessages]
  | cons e rest =>
      cases rest with
      | nil => simp [errorxJoinMessages]
      | cons e2 r =>
          have hlen := errorx_join_message_length (e :: e2 :: r)
          have hpos : 0 < (errorxJoinMessages (e :: e2 :: r)).length := by
            rw [hlen]
            simp [errorxMsgLenSum, List.length_cons]
            omega
          have hne : errorxJoinMessages (e :: e2 :: r) ≠ [] := by
            intro h
            rw [h] at hpos
            simp at hpos
          simp [hne]

def errorxUnsupported : XError :=
  xErrorNew XErrKind.unsupported (docStr "unsupported operation")

theorem errorx_unsupported_fields :
    errorxUnsupported.kind = XErrKind.unsupported ∧
    errorxUnsupported.message = docStr "unsupported operation" ∧
    errorxUnsupported.code = 0 := by decide

def errorxUnwrap (_problem : XError) : Option XError := none

theorem errorx_unwrap_none (problem : XError) : errorxUnwrap problem = none := rfl

def ERRORX_CODE_EOF : Int := 1001
def ERRORX_CODE_UNEXPECTED_EOF : Int := 1002
def ERRORX_CODE_CLOSED_PIPE : Int := 1003
def ERRORX_CODE_NO_PROGRESS : Int := 1004
def ERRORX_CODE_SHORT_BUFFER : Int := 1005
def ERRORX_CODE_SHORT_WRITE : Int := 1006
def ERRORX_CODE_TIMEOUT : Int := 1007
def ERRORX_CODE_DEADLINE_EXCEEDED : Int := 1008
def ERRORX_CODE_NO_DEADLINE : Int := 1009
def ERRORX_CODE_NO_HANDLE : Int := 1010
def ERRORX_CODE_PROCESS_DONE : Int := 1011
def ERRORX_CODE_EXEC_DOT : Int := 1012
def ERRORX_CODE_EXEC_WAIT_DELAY : Int := 1013
def ERRORX_CODE_BUFIO_UNREAD_BYTE : Int := 1014
def ERRORX_CODE_BUFIO_UNREAD_RUNE : Int := 1015
def ERRORX_CODE_BUFIO_BUFFER_FULL : Int := 1016
def ERRORX_CODE_BUFIO_NEGATIVE_COUNT : Int := 1017
def ERRORX_CODE_BUFIO_TOO_LONG : Int := 1018
def ERRORX_CODE_BUFIO_NEGATIVE_ADVANCE : Int := 1019
def ERRORX_CODE_BUFIO_ADVANCE_TOO_FAR : Int := 1020
def ERRORX_CODE_BUFIO_BAD_READ_COUNT : Int := 1021
def ERRORX_CODE_BUFIO_FINAL_TOKEN : Int := 1022
def ERRORX_CODE_FLAG_HELP : Int := 1023
def ERRORX_CODE_FS_SKIP_DIR : Int := 1024
def ERRORX_CODE_FS_SKIP_ALL : Int := 1025
def ERRORX_CODE_FILEPATH_SKIP_DIR : Int := 1026
def ERRORX_CODE_FILEPATH_SKIP_ALL : Int := 1027
def ERRORX_CODE_INVALID : Int := 1028
def ERRORX_CODE_PERMISSION : Int := 1029
def ERRORX_CODE_EXIST : Int := 1030
def ERRORX_CODE_NOT_EXIST : Int := 1031
def ERRORX_CODE_CLOSED : Int := 1032
def ERRORX_CODE_HEX_ODD_LENGTH : Int := 1033

theorem errorx_code_sequence :
    ERRORX_CODE_EOF = 1001 ∧
    ERRORX_CODE_UNEXPECTED_EOF = 1002 ∧
    ERRORX_CODE_CLOSED_PIPE = 1003 ∧
    ERRORX_CODE_NO_PROGRESS = 1004 ∧
    ERRORX_CODE_SHORT_BUFFER = 1005 ∧
    ERRORX_CODE_SHORT_WRITE = 1006 ∧
    ERRORX_CODE_TIMEOUT = 1007 ∧
    ERRORX_CODE_DEADLINE_EXCEEDED = 1008 ∧
    ERRORX_CODE_NO_DEADLINE = 1009 ∧
    ERRORX_CODE_NO_HANDLE = 1010 ∧
    ERRORX_CODE_PROCESS_DONE = 1011 ∧
    ERRORX_CODE_EXEC_DOT = 1012 ∧
    ERRORX_CODE_EXEC_WAIT_DELAY = 1013 ∧
    ERRORX_CODE_BUFIO_UNREAD_BYTE = 1014 ∧
    ERRORX_CODE_BUFIO_UNREAD_RUNE = 1015 ∧
    ERRORX_CODE_BUFIO_BUFFER_FULL = 1016 ∧
    ERRORX_CODE_BUFIO_NEGATIVE_COUNT = 1017 ∧
    ERRORX_CODE_BUFIO_TOO_LONG = 1018 ∧
    ERRORX_CODE_BUFIO_NEGATIVE_ADVANCE = 1019 ∧
    ERRORX_CODE_BUFIO_ADVANCE_TOO_FAR = 1020 ∧
    ERRORX_CODE_BUFIO_BAD_READ_COUNT = 1021 ∧
    ERRORX_CODE_BUFIO_FINAL_TOKEN = 1022 ∧
    ERRORX_CODE_FLAG_HELP = 1023 ∧
    ERRORX_CODE_FS_SKIP_DIR = 1024 ∧
    ERRORX_CODE_FS_SKIP_ALL = 1025 ∧
    ERRORX_CODE_FILEPATH_SKIP_DIR = 1026 ∧
    ERRORX_CODE_FILEPATH_SKIP_ALL = 1027 ∧
    ERRORX_CODE_INVALID = 1028 ∧
    ERRORX_CODE_PERMISSION = 1029 ∧
    ERRORX_CODE_EXIST = 1030 ∧
    ERRORX_CODE_NOT_EXIST = 1031 ∧
    ERRORX_CODE_CLOSED = 1032 ∧
    ERRORX_CODE_HEX_ODD_LENGTH = 1033 ∧
    ERRORX_CODE_HEX_ODD_LENGTH = ERRORX_CODE_CLOSED + 1 ∧
    ERRORX_CODE_HEX_ODD_LENGTH - ERRORX_CODE_EOF + 1 = 33 := by decide

def errorxSentinelCodes : List Int :=
  [ERRORX_CODE_EOF, ERRORX_CODE_UNEXPECTED_EOF, ERRORX_CODE_CLOSED_PIPE,
   ERRORX_CODE_NO_PROGRESS, ERRORX_CODE_SHORT_BUFFER, ERRORX_CODE_SHORT_WRITE,
   ERRORX_CODE_TIMEOUT, ERRORX_CODE_DEADLINE_EXCEEDED, ERRORX_CODE_NO_DEADLINE,
   ERRORX_CODE_NO_HANDLE, ERRORX_CODE_PROCESS_DONE, ERRORX_CODE_EXEC_DOT,
   ERRORX_CODE_EXEC_WAIT_DELAY, ERRORX_CODE_BUFIO_UNREAD_BYTE,
   ERRORX_CODE_BUFIO_UNREAD_RUNE, ERRORX_CODE_BUFIO_BUFFER_FULL,
   ERRORX_CODE_BUFIO_NEGATIVE_COUNT, ERRORX_CODE_BUFIO_TOO_LONG,
   ERRORX_CODE_BUFIO_NEGATIVE_ADVANCE, ERRORX_CODE_BUFIO_ADVANCE_TOO_FAR,
   ERRORX_CODE_BUFIO_BAD_READ_COUNT, ERRORX_CODE_BUFIO_FINAL_TOKEN,
   ERRORX_CODE_FLAG_HELP, ERRORX_CODE_FS_SKIP_DIR, ERRORX_CODE_FS_SKIP_ALL,
   ERRORX_CODE_FILEPATH_SKIP_DIR, ERRORX_CODE_FILEPATH_SKIP_ALL,
   ERRORX_CODE_INVALID, ERRORX_CODE_PERMISSION, ERRORX_CODE_EXIST,
   ERRORX_CODE_NOT_EXIST, ERRORX_CODE_CLOSED, ERRORX_CODE_HEX_ODD_LENGTH]

theorem errorx_sentinel_codes_shape :
    errorxSentinelCodes.length = 33 ∧
    errorxSentinelCodes.head? = some 1001 ∧
    errorxSentinelCodes.reverse.head? = some 1033 ∧
    errorxSentinelCodes.Nodup := by decide

def errorxSentinel (code : Int) (message : List Char) : XError :=
  xErrorNew XErrKind.other message code

theorem errorx_sentinel_fields (code : Int) (message : List Char) :
    (errorxSentinel code message).kind = XErrKind.other ∧
    (errorxSentinel code message).message = message ∧
    (errorxSentinel code message).code = code := by
  simp [errorxSentinel, xErrorNew]

def errorxIoEof : XError := errorxSentinel ERRORX_CODE_EOF (docStr "EOF")
def errorxIoUnexpectedEof : XError := errorxSentinel ERRORX_CODE_UNEXPECTED_EOF (docStr "unexpected EOF")
def errorxIoErrClosedPipe : XError := errorxSentinel ERRORX_CODE_CLOSED_PIPE (docStr "io: read/write on closed pipe")
def errorxIoErrNoProgress : XError := errorxSentinel ERRORX_CODE_NO_PROGRESS (docStr "multiple Read calls return no data or error")
def errorxIoErrShortBuffer : XError := errorxSentinel ERRORX_CODE_SHORT_BUFFER (docStr "short buffer")
def errorxIoErrShortWrite : XError := errorxSentinel ERRORX_CODE_SHORT_WRITE (docStr "short write")
def errorxIoTimeout : XError := errorxSentinel ERRORX_CODE_TIMEOUT (docStr "timeout")
def errorxOsErrDeadlineExceeded : XError := errorxSentinel ERRORX_CODE_DEADLINE_EXCEEDED (docStr "i/o timeout")
def errorxOsErrNoDeadline : XError := errorxSentinel ERRORX_CODE_NO_DEADLINE (docStr "file type does not support deadline")
def errorxOsErrNoHandle : XError := errorxSentinel ERRORX_CODE_NO_HANDLE (docStr "os: process handle unavailable")
def errorxOsErrProcessDone : XError := errorxSentinel ERRORX_CODE_PROCESS_DONE (docStr "os: process already finished")
def errorxExecErrDot : XError := errorxSentinel ERRORX_CODE_EXEC_DOT (docStr "cannot run executable found relative to current directory")
def errorxExecErrWaitDelay : XError := errorxSentinel ERRORX_CODE_EXEC_WAIT_DELAY (docStr "exec: WaitDelay expired before I/O complete")
def errorxBufioErrInvalidUnreadByte : XError := errorxSentinel ERRORX_CODE_BUFIO_UNREAD_BYTE (docStr "bufio: invalid use of UnreadByte")
def errorxBufioErrInvalidUnreadRune : XError := errorxSentinel ERRORX_CODE_BUFIO_UNREAD_RUNE (docStr "bufio: invalid use of UnreadRune")
def errorxBufioErrBufferFull : XError := errorxSentinel ERRORX_CODE_BUFIO_BUFFER_FULL (docStr "bufio: buffer full")
def errorxBufioErrNegativeCount : XError := errorxSentinel ERRORX_CODE_BUFIO_NEGATIVE_COUNT (docStr "bufio: negative count")
def errorxBufioErrTooLong : XError := errorxSentinel ERRORX_CODE_BUFIO_TOO_LONG (docStr "bufio.Scanner: token too long")
def errorxBufioErrNegativeAdvance : XError := errorxSentinel ERRORX_CODE_BUFIO_NEGATIVE_ADVANCE (docStr "bufio.Scanner: SplitFunc returns negative advance count")
def errorxBufioErrAdvanceTooFar : XError := errorxSentinel ERRORX_CODE_BUFIO_ADVANCE_TOO_FAR (docStr "bufio.Scanner: SplitFunc returns advance count beyond input")
def errorxBufioErrBadReadCount : XError := errorxSentinel ERRORX_CODE_BUFIO_BAD_READ_COUNT (docStr "bufio.Scanner: Read returned impossible count")
def errorxBufioErrFinalToken : XError := errorxSentinel ERRORX_CODE_BUFIO_FINAL_TOKEN (docStr "final token")
def errorxFlagErrHelp : XError := errorxSentinel ERRORX_CODE_FLAG_HELP (docStr "flag: help requested")
def errorxFsSkipDir : XError := errorxSentinel ERRORX_CODE_FS_SKIP_DIR (docStr "skip this directory")
def errorxFsSkipAll : XError := errorxSentinel ERRORX_CODE_FS_SKIP_ALL (docStr "skip everything and stop the walk")
def errorxFilepathSkipDir : XError := errorxFsSkipDir
def errorxFilepathSkipAll : XError := errorxFsSkipAll
def errorxErrInvalid : XError := errorxSentinel ERRORX_CODE_INVALID (docStr "invalid argument")
def errorxErrPermission : XError := errorxSentinel ERRORX_CODE_PERMISSION (docStr "permission denied")
def errorxErrExist : XError := errorxSentinel ERRORX_CODE_EXIST (docStr "file already exists")
def errorxErrNotExist : XError := errorxSentinel ERRORX_CODE_NOT_EXIST (docStr "file does not exist")
def errorxErrClosed : XError := errorxSentinel ERRORX_CODE_CLOSED (docStr "file already closed")



def errorxHexErrLength : XError :=
  errorxSentinel ERRORX_CODE_HEX_ODD_LENGTH (docStr "encoding/hex: odd length hex string")

theorem errorx_sentinel_concrete :
    errorxIoEof = ⟨XErrKind.other, docStr "EOF", ERRORX_CODE_EOF⟩ ∧
    errorxIoTimeout = ⟨XErrKind.other, docStr "timeout", ERRORX_CODE_TIMEOUT⟩ ∧
    errorxOsErrDeadlineExceeded =
      ⟨XErrKind.other, docStr "i/o timeout", ERRORX_CODE_DEADLINE_EXCEEDED⟩ ∧
    errorxFilepathSkipDir = errorxFsSkipDir ∧
    errorxFilepathSkipAll = errorxFsSkipAll ∧
    errorxHexErrLength =
      ⟨XErrKind.other, docStr "encoding/hex: odd length hex string",
        ERRORX_CODE_HEX_ODD_LENGTH⟩ := by decide

def errorxIsSentinel (problem : XError) (code : Int) : Bool :=
  decide (problem.code = code)

theorem errorx_is_sentinel_iff (problem : XError) (code : Int) :
    errorxIsSentinel problem code = true ↔ problem.code = code := by
  unfold errorxIsSentinel
  exact ⟨of_decide_eq_true, decide_eq_true⟩

def xLowerChar (c : Char) : Char :=
  if 'A'.toNat ≤ c.toNat ∧ c.toNat ≤ 'Z'.toNat then
    Char.ofNat (c.toNat + 32)
  else c

def xToLower (s : List Char) : List Char := s.map xLowerChar

def xStartsWith : List Char → List Char → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => if a = b then xStartsWith as bs else false

def xContainsSub (needle : List Char) : List Char → Bool
  | [] => needle = []
  | h :: hs =>
      if xStartsWith needle (h :: hs) then true else xContainsSub needle hs

def errorxIsTimeoutCode (code : Int) : Bool :=
  decide (code = ERRORX_CODE_TIMEOUT ∨ code = ERRORX_CODE_DEADLINE_EXCEEDED ∨
    code = 1460 ∨ code = 258 ∨ code = 110 ∨ code = 10060)

def errorxIsTimeoutMessage (message : List Char) : Bool :=
  let lower := xToLower message
  xContainsSub (docStr "timeout") lower ||
  xContainsSub (docStr "timed out") lower ||
  xContainsSub (docStr "deadline exceeded") lower

def errorxIsTimeout (problem : XError) : Bool :=
  errorxIsTimeoutCode problem.code || errorxIsTimeoutMessage problem.message

theorem errorx_is_timeout_code_iff (code : Int) :
    errorxIsTimeoutCode code = true ↔
      code = ERRORX_CODE_TIMEOUT ∨ code = ERRORX_CODE_DEADLINE_EXCEEDED ∨
      code = 1460 ∨ code = 258 ∨ code = 110 ∨ code = 10060 := by
  unfold errorxIsTimeoutCode ERRORX_CODE_TIMEOUT ERRORX_CODE_DEADLINE_EXCEEDED
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem errorx_is_timeout_iff (problem : XError) :
    errorxIsTimeout problem = true ↔
      errorxIsTimeoutCode problem.code = true ∨
      errorxIsTimeoutMessage problem.message = true := by
  unfold errorxIsTimeout
  cases errorxIsTimeoutCode problem.code <;>
    cases errorxIsTimeoutMessage problem.message <;> simp

theorem errorx_is_timeout_code_rule (message : List Char) :
    errorxIsTimeout ⟨XErrKind.other, message, ERRORX_CODE_TIMEOUT⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, message, ERRORX_CODE_DEADLINE_EXCEEDED⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, message, 1460⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, message, 258⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, message, 110⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, message, 10060⟩ = true := by
  unfold errorxIsTimeout errorxIsTimeoutCode
  simp [ERRORX_CODE_TIMEOUT, ERRORX_CODE_DEADLINE_EXCEEDED]

theorem errorx_is_timeout_examples :
    errorxIsTimeout ⟨XErrKind.other, docStr "timeout", 0⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "TiMeOuT", 0⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "operation timed out", 0⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "deadline exceeded", 0⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.ioFailure, docStr "request TIMEOUT while reading", 0⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "timeoutish", 0⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "no limit", 0⟩ = false ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "time", 0⟩ = false ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "x", 1007⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "x", 1008⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "x", 1460⟩ = true ∧
    errorxIsTimeout ⟨XErrKind.other, docStr "x", 99999⟩ = false := by decide

theorem errorx_is_timeout_hex_error :
    errorxIsTimeout errorxHexErrLength = false ∧
    errorxIsSentinel errorxHexErrLength 1033 = true ∧
    errorxIsSentinel errorxHexErrLength 1007 = false := by decide

def errorxAs (_problem : XError) (target : Option XError) : Bool :=
  match target with
  | some _ => true
  | none => false

theorem errorx_as_iff (problem : XError) (target : Option XError) :
    errorxAs problem target = true ↔ target.isSome = true := by
  cases target <;> simp [errorxAs]

theorem errorx_as_independent_of_problem (p1 p2 : XError) (target : Option XError) :
    errorxAs p1 target = errorxAs p2 target := rfl

theorem errorx_as_examples :
    errorxAs ⟨XErrKind.other, [], 0⟩ (some ⟨XErrKind.notFound, docStr "x", 1⟩) = true ∧
    errorxAs ⟨XErrKind.other, [], 0⟩ none = false := by decide

def errorxAsType (problem : XError) : XError × Bool := (problem, true)

theorem errorx_as_type_returns_error (problem : XError) :
    (errorxAsType problem).1 = problem ∧ (errorxAsType problem).2 = true := by
  simp [errorxAsType]

def errorxAsMatching (problem : XError) (predicate : XError → Bool) : Bool :=
  predicate problem

theorem errorx_as_matching_eq (problem : XError) (predicate : XError → Bool) :
    errorxAsMatching problem predicate = predicate problem := rfl

theorem errorx_as_matching_is (problem target : XError) :
    errorxAsMatching problem (fun e => errorxIs e target) = errorxIs problem target := rfl

theorem errorx_hex_err_length_fields :
    errorxHexErrLength.kind = XErrKind.other ∧
    errorxHexErrLength.code = 1033 ∧
    errorxHexErrLength.message = docStr "encoding/hex: odd length hex string" := by decide


/-! ## `intr3x.x` — intrinsic fallback helpers, TypeId, va_list, SSE tuples -/

structure TypeId where
  typeName : List Char
  typeSize : Int
  signedType : Bool
  fieldNames : List (List Char)
  variantNames : List (List Char)
  deriving DecidableEq

structure VaList where
  values : List Int
  index : List Int
  deriving DecidableEq

structure SseTuple2 where
  first : Int
  second : Int
  deriving DecidableEq

structure SseTuple3 where
  first : Int
  second : Int
  third : Int
  deriving DecidableEq

structure SseTuple4 where
  first : Int
  second : Int
  third : Int
  fourth : Int
  deriving DecidableEq

def intr3xTypeIdOf (typeName : List Char) (typeSize : Int)
    (signedType : Bool) : TypeId :=
  { typeName := typeName, typeSize := typeSize, signedType := signedType,
    fieldNames := [], variantNames := [] }

theorem intr3x_type_id_of_fields (typeName : List Char) (typeSize : Int)
    (signedType : Bool) :
    (intr3xTypeIdOf typeName typeSize signedType).typeName = typeName ∧
    (intr3xTypeIdOf typeName typeSize signedType).typeSize = typeSize ∧
    (intr3xTypeIdOf typeName typeSize signedType).signedType = signedType ∧
    (intr3xTypeIdOf typeName typeSize signedType).fieldNames = [] ∧
    (intr3xTypeIdOf typeName typeSize signedType).variantNames = [] := by
  simp [intr3xTypeIdOf]

def intr3xTypeId (typeName : List Char) : TypeId :=
  intr3xTypeIdOf typeName 8 false

def intr3xTypeIdFull (typeName : List Char) (typeSize : Int) (signedType : Bool)
    (fieldNames : List (List Char)) (variantNames : List (List Char)) : TypeId :=
  { typeName := typeName, typeSize := typeSize, signedType := signedType,
    fieldNames := fieldNames, variantNames := variantNames }

theorem intr3x_type_id_defaults (typeName : List Char) :
    intr3xTypeId typeName =
      { typeName := typeName, typeSize := 8, signedType := false,
        fieldNames := [], variantNames := [] } := rfl

def intr3xTypeName (id : TypeId) : List Char := id.typeName

theorem intr3x_type_name_eq (id : TypeId) : intr3xTypeName id = id.typeName := rfl

def intr3xTypeNameOfVal {α : Type} (_value : α) : List Char := docStr "x-value"

theorem intr3x_type_name_of_val (v : α) :
    intr3xTypeNameOfVal v = docStr "x-value" := rfl

def intr3xTypeOf {α : Type} (_value : α) : TypeId :=
  intr3xTypeIdOf (docStr "x-value") 8 false

theorem intr3x_type_of_fields (v : α) :
    (intr3xTypeOf v).typeName = intr3xTypeNameOfVal v ∧
    (intr3xTypeOf v).typeSize = 8 ∧
    (intr3xTypeOf v).signedType = false ∧
    (intr3xTypeOf v).fieldNames = [] ∧
    (intr3xTypeOf v).variantNames = [] := by
  simp [intr3xTypeOf, intr3xTypeNameOfVal, intr3xTypeIdOf]

def intr3xSizeOfTypeId : Int := 8

theorem intr3x_size_of_type_id : intr3xSizeOfTypeId = 8 := rfl

def intr3xTypeIdEq (first second : TypeId) : Bool :=
  decide (first.typeName = second.typeName ∧ first.typeSize = second.typeSize)

theorem intr3x_type_id_eq_iff (first second : TypeId) :
    intr3xTypeIdEq first second = true ↔
      first.typeName = second.typeName ∧ first.typeSize = second.typeSize := by
  unfold intr3xTypeIdEq
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem intr3x_type_id_eq_refl (id : TypeId) : intr3xTypeIdEq id id = true := by
  unfold intr3xTypeIdEq; simp

theorem intr3x_type_id_eq_comm (a b : TypeId) :
    intr3xTypeIdEq a b = intr3xTypeIdEq b a := by
  unfold intr3xTypeIdEq
  have hp : (b.typeName = a.typeName ∧ b.typeSize = a.typeSize) ↔
      (a.typeName = b.typeName ∧ a.typeSize = b.typeSize) := by
    constructor
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
  simp only [hp]

theorem intr3x_type_id_eq_ignores_extras :
    intr3xTypeIdEq
      (intr3xTypeIdFull (docStr "T") 4 true [docStr "a"] [])
      (intr3xTypeIdFull (docStr "T") 4 false [] [docStr "V"]) = true := by decide

def intr3xTypeIdIsSigned (id : TypeId) : Bool := id.signedType

def intr3xTypeIdFields (id : TypeId) : List (List Char) := id.fieldNames

def intr3xTypeIdVariants (id : TypeId) : List (List Char) := id.variantNames

def intr3xTypeIdGenerics (_id : TypeId) : Int := 0

def intr3xTypeIdField (id : TypeId) (index : Int) : List Char :=
  if index < 0 ∨ (id.fieldNames.length : Int) ≤ index then []
  else id.fieldNames.getD index.toNat []

theorem intr3x_type_id_field_neg (id : TypeId) (index : Int) (h : index < 0) :
    intr3xTypeIdField id index = [] := by
  unfold intr3xTypeIdField
  simp [h]

theorem intr3x_type_id_field_ge (id : TypeId) (index : Int)
    (h : (id.fieldNames.length : Int) ≤ index) :
    intr3xTypeIdField id index = [] := by
  unfold intr3xTypeIdField
  simp [h]

def intr3xFieldTestId : TypeId :=
  intr3xTypeIdFull (docStr "T") 8 false [docStr "a", docStr "b"] []

theorem intr3x_type_id_field_examples :
    intr3xTypeIdField intr3xFieldTestId 0 = docStr "a" ∧
    intr3xTypeIdField intr3xFieldTestId 1 = docStr "b" ∧
    intr3xTypeIdField intr3xFieldTestId 2 = [] ∧
    intr3xTypeIdField intr3xFieldTestId (-1) = [] := by decide

def intr3xTypeIdInfo (id : TypeId) : TypeId := id
def intr3xTypeIdVtable (_id : TypeId) : Int := 0
def intr3xTypeIdIsSignedType (id : TypeId) : Bool := id.signedType
def intr3xTypeIdFieldsCount (id : TypeId) : Int := (id.fieldNames.length : Int)

theorem intr3x_type_id_info_id (id : TypeId) : intr3xTypeIdInfo id = id := rfl
theorem intr3x_type_id_vtable_zero (id : TypeId) : intr3xTypeIdVtable id = 0 := rfl
theorem intr3x_type_id_is_signed_eq (id : TypeId) :
    intr3xTypeIdIsSignedType id = intr3xTypeIdIsSigned id := rfl
theorem intr3x_type_id_generics_zero (id : TypeId) : intr3xTypeIdGenerics id = 0 := rfl
theorem intr3x_type_id_fields_exact (id : TypeId) : intr3xTypeIdFields id = id.fieldNames := rfl
theorem intr3x_type_id_variants_exact (id : TypeId) :
    intr3xTypeIdVariants id = id.variantNames := rfl
theorem intr3x_type_id_fields_count_exact (id : TypeId) :
    intr3xTypeIdFieldsCount id = (id.fieldNames.length : Int) := rfl
theorem intr3x_type_id_fields_count_nonneg (id : TypeId) :
    0 ≤ intr3xTypeIdFieldsCount id := by
  unfold intr3xTypeIdFieldsCount
  omega

def intr3xCheck (condition : Bool) : Option Unit :=
  if condition then some () else none

theorem intr3x_check_true : intr3xCheck true = some () := rfl
theorem intr3x_check_false : intr3xCheck false = none := rfl
theorem intr3x_check_iff (condition : Bool) :
    intr3xCheck condition = some () ↔ condition = true := by
  cases condition <;> simp [intr3xCheck]

def intr3xAssertInhabited (condition : Bool := true) : Option Unit := intr3xCheck condition
def intr3xAssertMemUninitializedValid (condition : Bool := true) : Option Unit :=
  intr3xCheck condition
def intr3xAssertZeroValid (condition : Bool := true) : Option Unit := intr3xCheck condition

theorem intr3x_assert_inhabited_accepts_default :
    intr3xAssertInhabited = some () := rfl
theorem intr3x_assert_inhabited_true :
    intr3xAssertInhabited true = some () := rfl
theorem intr3x_assert_inhabited_false :
    intr3xAssertInhabited false = none := rfl
theorem intr3x_assert_mem_uninitialized_valid_true :
    intr3xAssertMemUninitializedValid true = some () := rfl
theorem intr3x_assert_mem_uninitialized_valid_false :
    intr3xAssertMemUninitializedValid false = none := rfl
theorem intr3x_assert_zero_valid_true :
    intr3xAssertZeroValid true = some () := rfl
theorem intr3x_assert_zero_valid_false :
    intr3xAssertZeroValid false = none := rfl

def intr3xContractCheckRequires (condition : Bool) : Option Unit := intr3xCheck condition
def intr3xContractCheckEnsures (condition : Bool) : Option Unit := intr3xCheck condition

theorem intr3x_contract_check_requires_iff (condition : Bool) :
    intr3xContractCheckRequires condition = some () ↔ condition = true :=
  intr3x_check_iff condition
theorem intr3x_contract_check_ensures_iff (condition : Bool) :
    intr3xContractCheckEnsures condition = some () ↔ condition = true :=
  intr3x_check_iff condition

def intr3xReplicateZero : Nat → List Nat
  | 0 => []
  | n + 1 => 0 :: intr3xReplicateZero n

theorem intr3x_replicate_zero_length (n : Nat) :
    (intr3xReplicateZero n).length = n := by
  induction n with
  | zero => rfl
  | succ n ih =>
      unfold intr3xReplicateZero
      simp [ih]

theorem intr3x_replicate_zero_all (n : Nat) :
    ∀ b ∈ intr3xReplicateZero n, b = 0 := by
  induction n with
  | zero => simp [intr3xReplicateZero]
  | succ n ih =>
      intro b hb
      unfold intr3xReplicateZero at hb
      simp at hb
      rcases hb with rfl | hb
      · rfl
      · exact ih b hb

def intr3xConstAllocate (size : Int) : Option (List Nat) :=
  if size < 0 then none else some (intr3xReplicateZero size.toNat)

theorem intr3x_const_allocate_negative (size : Int) (h : size < 0) :
    intr3xConstAllocate size = none := by
  unfold intr3xConstAllocate
  simp [h]

theorem intr3x_const_allocate_length (size : Int) (h : 0 ≤ size) :
    ∃ bytes : List Nat,
      intr3xConstAllocate size = some bytes ∧
      bytes.length = size.toNat ∧
      ∀ b ∈ bytes, b = 0 := by
  have hnot : ¬ size < 0 := by omega
  refine ⟨intr3xReplicateZero size.toNat, ?_, ?_, ?_⟩
  · unfold intr3xConstAllocate
    simp [hnot]
  · exact intr3x_replicate_zero_length size.toNat
  · exact intr3x_replicate_zero_all size.toNat

theorem intr3x_const_allocate_examples :
    intr3xConstAllocate 0 = some [] ∧
    intr3xConstAllocate 4 = some [0, 0, 0, 0] ∧
    intr3xConstAllocate (-1) = none := by decide

def intr3xConstDeallocate (data : List Nat) : List Nat := []

theorem intr3x_const_deallocate_clears (data : List Nat) :
    intr3xConstDeallocate data = [] := rfl

theorem intr3x_const_deallocate_length (data : List Nat) :
    (intr3xConstDeallocate data).length = 0 := rfl

def intr3xConstEvalSelect {α : Type} (condition : Bool)
    (constantPath runtimePath : Unit → α) : α :=
  if condition then constantPath () else runtimePath ()

theorem intr3x_const_eval_select_true {α : Type} (constantPath runtimePath : Unit → α) :
    intr3xConstEvalSelect true constantPath runtimePath = constantPath () := rfl

theorem intr3x_const_eval_select_false {α : Type} (constantPath runtimePath : Unit → α) :
    intr3xConstEvalSelect false constantPath runtimePath = runtimePath () := rfl

def intr3xConstMakeGlobal {α : Type} (value : α) : α := value

theorem intr3x_const_make_global_eq {α : Type} (value : α) :
    intr3xConstMakeGlobal value = value := rfl

def intr3xNonExhaustive : Bool := false

theorem intr3x_non_exhaustive : intr3xNonExhaustive = false := rfl

def intr3xOffload {α : Type} (action : Unit → α) : α := action ()

theorem intr3x_offload_eq {α : Type} (action : Unit → α) :
    intr3xOffload action = action () := rfl

def intr3xReturnAddress : List Char := docStr "<return address unavailable>"

theorem intr3x_return_address :
    intr3xReturnAddress = docStr "<return address unavailable>" := rfl

def intr3xVaNew (values : List Int) : VaList :=
  { values := values, index := [0] }

def vaFirstInt (l : List Int) : Int :=
  match l with
  | i :: _ => i
  | [] => 0

def intr3xVaIndex (l : VaList) : Int := vaFirstInt l.index

def setFirstInt (l : List Int) (v : Int) : List Int :=
  match l with
  | _ :: rest => v :: rest
  | [] => [v]

def intr3xVaSetIndex (l : VaList) (v : Int) : VaList :=
  { l with index := setFirstInt l.index v }

theorem intr3x_va_set_index_values (l : VaList) (v : Int) :
    (intr3xVaSetIndex l v).values = l.values := rfl

theorem intr3x_va_set_index_index (l : VaList) (v : Int) :
    vaFirstInt (intr3xVaSetIndex l v).index = v := by
  unfold intr3xVaSetIndex vaFirstInt setFirstInt
  cases l.index <;> rfl

def intr3xVaArg (list : VaList) : Option (Int × VaList) :=
  let current := vaFirstInt list.index
  if (list.values.length : Int) ≤ current then none
  else
    let value := list.values.getD current.toNat 0
    some (value, intr3xVaSetIndex list (current + 1))

def intr3xVaCopy (list : VaList) : VaList :=
  { values := list.values, index := [vaFirstInt list.index] }

def intr3xVaEnd (list : VaList) : VaList :=
  intr3xVaSetIndex list (list.values.length : Int)

theorem intr3x_va_new_fields (values : List Int) :
    (intr3xVaNew values).values = values ∧
    (intr3xVaNew values).index = [0] := by
  simp [intr3xVaNew]

theorem intr3x_va_arg_none_when_exhausted (list : VaList)
    (h : (list.values.length : Int) ≤ vaFirstInt list.index) :
    intr3xVaArg list = none := by
  unfold intr3xVaArg
  simp [h]

theorem intr3x_va_arg_sequence :
    intr3xVaArg (intr3xVaNew [7, 8]) = some (7, ⟨[7, 8], [1]⟩) ∧
    intr3xVaArg ⟨[7, 8], [1]⟩ = some (8, ⟨[7, 8], [2]⟩) ∧
    intr3xVaArg ⟨[7, 8], [2]⟩ = none ∧
    intr3xVaArg (intr3xVaNew []) = none := by decide

theorem intr3x_va_arg_none_after_two (list : VaList)
    (h : (list.values.length : Int) ≤ vaFirstInt list.index) :
    intr3xVaArg (intr3xVaSetIndex list (vaFirstInt list.index + 1)) = none
      ∨ vaFirstInt list.index + 1 < (list.values.length : Int) := by
  by_cases hlt : vaFirstInt list.index + 1 < (list.values.length : Int)
  · exact Or.inr hlt
  · apply Or.inl
    unfold intr3xVaArg
    rw [intr3x_va_set_index_index, intr3x_va_set_index_values]
    have hle : (list.values.length : Int) ≤ vaFirstInt list.index + 1 := by omega
    simp [hle]

theorem intr3x_va_end_index (list : VaList) :
    vaFirstInt (intr3xVaEnd list).index = (list.values.length : Int) := by
  unfold intr3xVaEnd intr3xVaSetIndex vaFirstInt setFirstInt
  cases list.index <;> rfl

theorem intr3x_va_end_preserves_values (list : VaList) :
    (intr3xVaEnd list).values = list.values := rfl

theorem intr3x_va_arg_after_end (list : VaList) :
    intr3xVaArg (intr3xVaEnd list) = none := by
  unfold intr3xVaArg
  rw [intr3x_va_end_index]
  have hvals : (intr3xVaEnd list).values = list.values := rfl
  rw [hvals]
  simp

theorem intr3x_va_copy_fields (list : VaList) :
    (intr3xVaCopy list).values = list.values ∧
    vaFirstInt (intr3xVaCopy list).index = vaFirstInt list.index := by
  constructor
  · rfl
  · unfold intr3xVaCopy vaFirstInt; simp

theorem intr3x_va_copy_none_after_end (list : VaList) :
    intr3xVaArg (intr3xVaCopy (intr3xVaEnd list)) = none := by
  apply intr3x_va_arg_none_when_exhausted
  have h := intr3x_va_end_index list
  have hcv : (intr3xVaCopy (intr3xVaEnd list)).values = list.values := rfl
  have hc : vaFirstInt (intr3xVaCopy (intr3xVaEnd list)).index =
      vaFirstInt (intr3xVaEnd list).index := by
    unfold intr3xVaCopy vaFirstInt; simp
  rw [hcv, hc, h]
  simp

theorem intr3x_va_arg_some_head (values : List Int) (v : Int) (rest : List Int)
    (h0 : 0 < (values.length : Int)) :
    ∃ tail, intr3xVaArg (intr3xVaNew (v :: rest)) =
      some (v, { values := v :: rest, index := [1] }) ∧
      (v :: rest) = tail := by
  refine ⟨v :: rest, ?_, rfl⟩
  unfold intr3xVaArg intr3xVaNew vaFirstInt intr3xVaSetIndex setFirstInt
  have hlen : (((v :: rest).length : Int)) = (rest.length : Int) + 1 := by simp
  have hnot : ¬ ((v :: rest).length : Int) ≤ 0 := by omega
  simp [hnot]

def intr3xSveTupleCreate2 (first second : Int) : SseTuple2 :=
  { first := first, second := second }

def intr3xSveTupleCreate3 (first second third : Int) : SseTuple3 :=
  { first := first, second := second, third := third }

def intr3xSveTupleCreate4 (first second third fourth : Int) : SseTuple4 :=
  { first := first, second := second, third := third, fourth := fourth }

def intr3xSveTupleGet (tuple : SseTuple2) (index : Int) : Int :=
  if index = 0 then tuple.first else tuple.second

def intr3xSveTupleSet (tuple : SseTuple2) (index : Int) (value : Int) : SseTuple2 :=
  if index = 0 then
    { first := value, second := tuple.second }
  else
    { first := tuple.first, second := value }

theorem intr3x_sve_tuple_get_zero (tuple : SseTuple2) :
    intr3xSveTupleGet tuple 0 = tuple.first := by
  simp [intr3xSveTupleGet]

theorem intr3x_sve_tuple_get_nonzero (tuple : SseTuple2) (index : Int)
    (h : index ≠ 0) :
    intr3xSveTupleGet tuple index = tuple.second := by
  unfold intr3xSveTupleGet
  simp [h]

theorem intr3x_sve_tuple_set_zero (tuple : SseTuple2) (value : Int) :
    intr3xSveTupleSet tuple 0 value = ⟨value, tuple.second⟩ := by
  simp [intr3xSveTupleSet]

theorem intr3x_sve_tuple_set_nonzero (tuple : SseTuple2) (index value : Int)
    (h : index ≠ 0) :
    intr3xSveTupleSet tuple index value = ⟨tuple.first, value⟩ := by
  unfold intr3xSveTupleSet
  simp [h]

theorem intr3x_sve_tuple_set_get_zero (tuple : SseTuple2) (value : Int) :
    intr3xSveTupleGet (intr3xSveTupleSet tuple 0 value) 0 = value := by
  simp [intr3xSveTupleGet, intr3xSveTupleSet]

theorem intr3x_sve_tuple_set_get_nonzero (tuple : SseTuple2) (index value : Int)
    (h : index ≠ 0) :
    intr3xSveTupleGet (intr3xSveTupleSet tuple index value) index = value := by
  unfold intr3xSveTupleGet intr3xSveTupleSet
  simp [h]

theorem intr3x_sve_tuple_examples :
    intr3xSveTupleCreate2 1 2 = ⟨1, 2⟩ ∧
    intr3xSveTupleGet ⟨1, 2⟩ 0 = 1 ∧
    intr3xSveTupleGet ⟨1, 2⟩ 1 = 2 ∧
    intr3xSveTupleGet ⟨1, 2⟩ 99 = 2 ∧
    intr3xSveTupleCreate3 1 2 3 = ⟨1, 2, 3⟩ ∧
    intr3xSveTupleCreate4 1 2 3 4 = ⟨1, 2, 3, 4⟩ := by decide

def intr3xSimdAlignVector : Int := 0

theorem intr3x_simd_align_vector : intr3xSimdAlignVector = 0 := rfl

/-! ## `intrinsics.x` — capability helpers and traps -/

def intrinsicsAbort : Option Unit := none
def intrinsicsUnreachable : Option Unit := none
def intrinsicsPanic : Option Unit := none

theorem intrinsics_traps :
    intrinsicsAbort = none ∧ intrinsicsUnreachable = none ∧ intrinsicsPanic = none := by
  simp [intrinsicsAbort, intrinsicsUnreachable, intrinsicsPanic]

def intrinsicsCheck (condition : Bool) : Option Unit :=
  if condition then some () else none

def intrinsicsAssume (condition : Bool) : Option Unit := intrinsicsCheck condition

def intrinsicsAssertUnchecked (condition : Bool) : Option Unit :=
  intrinsicsCheck condition

theorem intrinsics_assume_true : intrinsicsAssume true = some () := rfl
theorem intrinsics_assume_false : intrinsicsAssume false = none := rfl
theorem intrinsics_assume_iff (condition : Bool) :
    intrinsicsAssume condition = some () ↔ condition = true := by
  cases condition <;> simp [intrinsicsAssume, intrinsicsCheck]

theorem intrinsics_assert_unchecked_true :
    intrinsicsAssertUnchecked true = some () := rfl
theorem intrinsics_assert_unchecked_false :
    intrinsicsAssertUnchecked false = none := rfl
theorem intrinsics_assert_unchecked_iff (condition : Bool) :
    intrinsicsAssertUnchecked condition = some () ↔ condition = true := by
  cases condition <;> simp [intrinsicsAssertUnchecked, intrinsicsCheck]

def intrinsicsLikely {α : Type} (value : α) : α := value
def intrinsicsUnlikely {α : Type} (value : α) : α := value
def intrinsicsBlackBox {α : Type} (value : α) : α := value

theorem intrinsics_likely_eq {α : Type} (value : α) :
    intrinsicsLikely value = value := rfl
theorem intrinsics_unlikely_eq {α : Type} (value : α) :
    intrinsicsUnlikely value = value := rfl
theorem intrinsics_black_box_eq {α : Type} (value : α) :
    intrinsicsBlackBox value = value := rfl

def intrinsicsBreakpoint : Unit := ()

theorem intrinsics_breakpoint_unit : intrinsicsBreakpoint = () := rfl

def intrinsicsColdPath : Bool := false

theorem intrinsics_cold_path_false : intrinsicsColdPath = false := rfl

def intrinsicsSelectUnpredictable {α : Type} (condition : Bool) (a b : α) : α :=
  if condition then a else b

theorem intrinsics_select_true {α : Type} (a b : α) :
    intrinsicsSelectUnpredictable true a b = a := rfl

theorem intrinsics_select_false {α : Type} (a b : α) :
    intrinsicsSelectUnpredictable false a b = b := rfl

def intrinsicsFloatToIntUnchecked (value : Int) : Int := value

theorem intrinsics_float_to_int_unchecked_model (value : Int) :
    intrinsicsFloatToIntUnchecked value = value := rfl

def intrinsicsNeedsDrop {α : Type} : Bool := false

theorem intrinsics_needs_drop_false {α : Type} : intrinsicsNeedsDrop (α := α) = false := rfl

def intrinsicsRawEq {α : Type} [DecidableEq α] (a b : α) : Bool :=
  decide (a = b)

theorem intrinsics_raw_eq_iff {α : Type} [DecidableEq α] (a b : α) :
    intrinsicsRawEq a b = true ↔ a = b := by
  unfold intrinsicsRawEq
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem intrinsics_raw_eq_refl {α : Type} [DecidableEq α] (a : α) :
    intrinsicsRawEq a a = true := by
  unfold intrinsicsRawEq; simp

theorem intrinsics_raw_eq_examples :
    intrinsicsRawEq 3 3 = true ∧
    intrinsicsRawEq 3 4 = false ∧
    intrinsicsRawEq (docStr "ab") (docStr "ab") = true ∧
    intrinsicsRawEq (docStr "ab") (docStr "ac") = false := by decide

inductive CatchResult (α : Type) where
  | ok (value : α)
  | error (problem : List Char)
  deriving DecidableEq

def intrinsicsCatchUnwind {α : Type}
    (action : Unit → Except (List Char) α) : CatchResult α :=
  match action () with
  | .ok value => .ok value
  | .error problem => .error problem

theorem intrinsics_catch_unwind_ok {α : Type} (value : α) :
    intrinsicsCatchUnwind (fun _ => .ok value) = .ok value := rfl

theorem intrinsics_catch_unwind_error {α : Type} (problem : List Char) :
    intrinsicsCatchUnwind (α := α)
      (fun _ => (Except.error problem : Except (List Char) α)) =
      CatchResult.error problem := rfl

theorem intrinsics_catch_unwind_matches_action {α : Type}
    (action : Unit → Except (List Char) α) :
    intrinsicsCatchUnwind action =
      match action () with
      | .ok value => .ok value
      | .error problem => .error problem := rfl

def intrinsicsCallerLocation : List Char := docStr "<caller location unavailable>"

theorem intrinsics_caller_location :
    intrinsicsCallerLocation = docStr "<caller location unavailable>" := rfl

def intrinsicsPrefetchReadData {α : Type} (_value : α) : Unit := ()
def intrinsicsPrefetchReadInstruction {α : Type} (_value : α) : Unit := ()
def intrinsicsPrefetchWriteData {α : Type} (_value : α) : Unit := ()
def intrinsicsPrefetchWriteInstruction {α : Type} (_value : α) : Unit := ()
def intrinsicsNontemporalStore {α : Type} (_value : α) : Unit := ()

theorem intrinsics_prefetch_noops (value : Nat) :
    intrinsicsPrefetchReadData value = () ∧
    intrinsicsPrefetchReadInstruction value = () ∧
    intrinsicsPrefetchWriteData value = () ∧
    intrinsicsPrefetchWriteInstruction value = () ∧
    intrinsicsNontemporalStore value = () := by
  simp [intrinsicsPrefetchReadData, intrinsicsPrefetchReadInstruction,
    intrinsicsPrefetchWriteData, intrinsicsPrefetchWriteInstruction,
    intrinsicsNontemporalStore]

def intrinsicsUbChecks : Bool := true
def intrinsicsOverflowChecks : Bool := true

theorem intrinsics_checks_enabled :
    intrinsicsUbChecks = true ∧ intrinsicsOverflowChecks = true := by
  simp [intrinsicsUbChecks, intrinsicsOverflowChecks]

def intrinsicsIsValStaticallyKnown {α : Type} (_value : α) : Bool := false

theorem intrinsics_is_val_statically_known_false (value : Nat) :
    intrinsicsIsValStaticallyKnown value = false := rfl


/-! ## `memx.x` — alignment, copy, diff, collapse, search and concat helpers -/

def memxAlignBackward (address alignment : Int) : Int :=
  if alignment ≤ 0 then address
  else address - address.tmod alignment

def memxAlignForward (address alignment : Int) : Int :=
  if alignment ≤ 0 then address
  else
    let remainder := address.tmod alignment
    if remainder = 0 then address
    else address + (alignment - remainder)

theorem memx_align_backward_nonpos (address alignment : Int) (h : alignment ≤ 0) :
    memxAlignBackward address alignment = address := by
  unfold memxAlignBackward
  simp [h]

theorem memx_align_forward_nonpos (address alignment : Int) (h : alignment ≤ 0) :
    memxAlignForward address alignment = address := by
  unfold memxAlignForward
  simp [h]

def memxAlignBackwardAnyAlign (address alignment : Int) : Int :=
  memxAlignBackward address alignment

def memxAlignForwardAnyAlign (address alignment : Int) : Int :=
  memxAlignForward address alignment

theorem memx_align_backward_any_align_eq (address alignment : Int) :
    memxAlignBackwardAnyAlign address alignment =
      memxAlignBackward address alignment := rfl

theorem memx_align_forward_any_align_eq (address alignment : Int) :
    memxAlignForwardAnyAlign address alignment =
      memxAlignForward address alignment := rfl

def memxPow2Nat : Nat → Int
  | 0 => 1
  | n + 1 => 2 * memxPow2Nat n

def memxPow2 (exponent : Int) : Int :=
  if exponent ≤ 0 then 1 else memxPow2Nat exponent.toNat

theorem memx_pow2_nonpos (exponent : Int) (h : exponent ≤ 0) :
    memxPow2 exponent = 1 := by
  unfold memxPow2
  simp [h]

theorem memx_pow2_zero : memxPow2 0 = 1 := rfl

theorem memx_pow2Nat_pos : ∀ n : Nat, 1 ≤ memxPow2Nat n
  | 0 => by simp [memxPow2Nat]
  | n + 1 => by
      unfold memxPow2Nat
      have ih := memx_pow2Nat_pos n
      omega

theorem memx_pow2Nat_succ (n : Nat) :
    memxPow2Nat (n + 1) = 2 * memxPow2Nat n := rfl

theorem memx_pow2_examples :
    memxPow2 0 = 1 ∧ memxPow2 (-3) = 1 ∧
    memxPow2 1 = 2 ∧ memxPow2 2 = 4 ∧ memxPow2 10 = 1024 := by decide

def memxAlignForwardLog2 (address log2Alignment : Int) : Int :=
  if log2Alignment ≤ 0 then address
  else memxAlignForward address (memxPow2 log2Alignment)

def memxAlignBackwardLog2 (address log2Alignment : Int) : Int :=
  if log2Alignment ≤ 0 then address
  else memxAlignBackward address (memxPow2 log2Alignment)

theorem memx_align_forward_log2_nonpos (address log2Alignment : Int)
    (h : log2Alignment ≤ 0) :
    memxAlignForwardLog2 address log2Alignment = address := by
  unfold memxAlignForwardLog2
  simp [h]

theorem memx_align_backward_log2_nonpos (address log2Alignment : Int)
    (h : log2Alignment ≤ 0) :
    memxAlignBackwardLog2 address log2Alignment = address := by
  unfold memxAlignBackwardLog2
  simp [h]

theorem memx_align_examples :
    memxAlignForward 9 8 = 16 ∧
    memxAlignForward 16 8 = 16 ∧
    memxAlignForward 0 8 = 0 ∧
    memxAlignForward 7 0 = 7 ∧
    memxAlignBackward 9 8 = 8 ∧
    memxAlignBackward 17 8 = 16 ∧
    memxAlignBackward 7 0 = 7 ∧
    memxAlignForward 9 (-1) = 9 ∧
    memxAlignForwardLog2 9 3 = 16 ∧
    memxAlignBackwardLog2 9 3 = 8 ∧
    memxAlignForwardLog2 9 0 = 9 ∧
    memxAlignBackwardLog2 9 (-1) = 9 := by decide

/-- Negative addresses with truncating `%` can align forward past the next
    multiple for alignments whose remainder is negative. -/
theorem memx_align_forward_negative_quirk :
    memxAlignForward (-9) 8 = 0 ∧
    memxAlignForward (-1) 16 = 16 ∧
    memxAlignBackward (-9) 8 = -8 := by decide

def memxAlignPointer (address alignment : Int) : Option Int :=
  if alignment ≤ 0 then none
  else some (memxAlignForward address alignment)

theorem memx_align_pointer_none_nonpos (address alignment : Int) (h : alignment ≤ 0) :
    memxAlignPointer address alignment = none := by
  unfold memxAlignPointer
  simp [h]

theorem memx_align_pointer_some_pos (address alignment : Int) (h : 0 < alignment) :
    memxAlignPointer address alignment =
      some (memxAlignForward address alignment) := by
  unfold memxAlignPointer
  have hnot : ¬ alignment ≤ 0 := by omega
  simp [hnot]

def memxCopyForwards {α : Type} (dest source : List α) : List α :=
  let count := Nat.min dest.length source.length
  source.take count ++ dest.drop count

def memxCopyBackwards {α : Type} (dest source : List α) : List α :=
  let count := Nat.min dest.length source.length
  source.take count ++ dest.drop count

theorem memx_copy_forwards_length {α : Type} (dest source : List α) :
    (memxCopyForwards dest source).length = dest.length := by
  unfold memxCopyForwards
  dsimp only
  rw [List.length_append, List.length_take, List.length_drop]
  have hminS : Nat.min dest.length source.length ≤ source.length :=
    Nat.min_le_right _ _
  rw [Nat.min_eq_left hminS]
  have hminD : Nat.min dest.length source.length ≤ dest.length := Nat.min_le_left _ _
  omega

theorem memx_copy_backwards_length {α : Type} (dest source : List α) :
    (memxCopyBackwards dest source).length = dest.length := by
  unfold memxCopyBackwards
  dsimp only
  rw [List.length_append, List.length_take, List.length_drop]
  have hminS : Nat.min dest.length source.length ≤ source.length :=
    Nat.min_le_right _ _
  rw [Nat.min_eq_left hminS]
  have hminD : Nat.min dest.length source.length ≤ dest.length := Nat.min_le_left _ _
  omega

theorem memx_copy_forwards_nil_source {α : Type} (dest : List α) :
    memxCopyForwards dest [] = dest := by
  simp [memxCopyForwards]

theorem memx_copy_forwards_nil_dest {α : Type} (source : List α) :
    memxCopyForwards [] source = [] := by
  simp [memxCopyForwards]

theorem memx_copy_examples :
    memxCopyForwards [1, 2, 3] [9, 8] = [9, 8, 3] ∧
    memxCopyForwards [1] [9, 8] = [9] ∧
    memxCopyBackwards [1, 2, 3] [9, 8] = [9, 8, 3] ∧
    memxCopyBackwards [] [9] = [] := by decide

def memxFindDiffAux {α : Type} [DecidableEq α] (i : Nat) :
    List α → List α → Option Nat
  | [], _ => none
  | _ :: _, [] => none
  | a :: as, b :: bs =>
      if a = b then memxFindDiffAux (i + 1) as bs else some i

theorem memx_find_diff_aux_self {α : Type} [DecidableEq α] (xs : List α) :
    ∀ i : Nat, memxFindDiffAux i xs xs = none := by
  induction xs with
  | nil => intro i; rfl
  | cons a as ih =>
      intro i
      simp [memxFindDiffAux, ih]

def memxFindDiff {α : Type} [DecidableEq α] (first second : List α) : Option Nat :=
  match memxFindDiffAux 0 first second with
  | some i => some i
  | none =>
      if first.length = second.length then none
      else some (Nat.min first.length second.length)

theorem memx_find_diff_self {α : Type} [DecidableEq α] (xs : List α) :
    memxFindDiff xs xs = none := by
  unfold memxFindDiff
  have h := memx_find_diff_aux_self xs 0
  simp [h]

theorem memx_find_diff_nil_left {α : Type} [DecidableEq α] (second : List α) :
    memxFindDiff [] second = if second = [] then none else some 0 := by
  unfold memxFindDiff
  cases second with
  | nil => simp [memxFindDiffAux]
  | cons b bs => simp [memxFindDiffAux]

theorem memx_find_diff_examples :
    memxFindDiff [1, 2, 3] [1, 9, 3] = some 1 ∧
    memxFindDiff [1, 2] [1, 2, 3] = some 2 ∧
    memxFindDiff [1, 2, 3] [1, 2] = some 2 ∧
    memxFindDiff [] [1] = some 0 ∧
    memxFindDiff [1] [] = some 0 ∧
    memxFindDiff [1, 2] [1, 2] = none ∧
    memxFindDiff ([] : List Int) [] = none := by decide

def memxCollapseRepeats {α : Type} [DecidableEq α] : List α → α → List α
  | [], _ => []
  | x :: xs, element =>
      let rest := memxCollapseRepeats xs element
      if x = element then
        if rest.head? = some element then rest else x :: rest
      else x :: rest

theorem memx_collapse_repeats_nil {α : Type} [DecidableEq α] (element : α) :
    memxCollapseRepeats [] element = [] := rfl

theorem memx_collapse_repeats_no_element {α : Type} [DecidableEq α] (element : α) :
    ∀ items : List α, (∀ x ∈ items, x ≠ element) →
      memxCollapseRepeats items element = items := by
  intro items
  induction items with
  | nil => intro _; rfl
  | cons x xs ih =>
      intro h
      have hx : x ≠ element := h x (by simp)
      have hxs : ∀ y ∈ xs, y ≠ element := fun y hy => h y (by simp [hy])
      simp [memxCollapseRepeats, hx, ih hxs]

theorem memx_collapse_repeats_length_le {α : Type} [DecidableEq α] (element : α) :
    ∀ items : List α,
      (memxCollapseRepeats items element).length ≤ items.length := by
  intro items
  induction items with
  | nil => simp [memxCollapseRepeats]
  | cons x xs ih =>
      rw [memxCollapseRepeats]
      dsimp only
      by_cases hx : x = element
      · simp only [hx, if_true]
        by_cases hh : (memxCollapseRepeats xs element).head? = some element
        · simp only [hh, if_true]
          simp only [List.length_cons]
          omega
        · simp only [hh, if_false]
          simp only [List.length_cons]
          omega
      · simp only [hx, if_false]
        simp only [List.length_cons]
        omega

theorem memx_collapse_repeats_examples :
    memxCollapseRepeats [1, 1, 2, 1, 1, 1, 3] 1 = [1, 2, 1, 3] ∧
    memxCollapseRepeats [1, 1, 1] 1 = [1] ∧
    memxCollapseRepeats [2, 2, 2] 1 = [2, 2, 2] ∧
    memxCollapseRepeats [] 1 = [] := by decide

def memxMatchesAt (haystack needle : List Int) (i : Nat) : Bool :=
  decide ((haystack.drop i).take needle.length = needle)

def memxSearchLoop (haystack needle : List Int) (expectedCount found : Int) :
    Nat → Nat → Bool
  | 0, _ => false
  | fuel + 1, i =>
      if i + needle.length ≤ haystack.length then
        if memxMatchesAt haystack needle i then
          if expectedCount ≤ found + 1 then true
          else
            memxSearchLoop haystack needle expectedCount (found + 1)
              fuel (i + needle.length)
        else
          memxSearchLoop haystack needle expectedCount found fuel (i + 1)
      else false

def memxContainsAtLeastIntegers (haystack : List Int) (expectedCount : Int)
    (needle : List Int) : Bool :=
  if expectedCount ≤ 0 then true
  else if needle.length = 0 then true
  else memxSearchLoop haystack needle expectedCount 0 (haystack.length + 1) 0

theorem memx_contains_at_least_nonpos (haystack needle : List Int)
    (expectedCount : Int) (h : expectedCount ≤ 0) :
    memxContainsAtLeastIntegers haystack expectedCount needle = true := by
  unfold memxContainsAtLeastIntegers
  simp [h]

theorem memx_contains_at_least_empty_needle (haystack : List Int)
    (expectedCount : Int) :
    memxContainsAtLeastIntegers haystack expectedCount [] = true := by
  unfold memxContainsAtLeastIntegers
  by_cases hc : expectedCount ≤ 0
  · simp [hc]
  · simp [hc]

theorem memx_contains_at_least_needle_longer (haystack needle : List Int)
    (expectedCount : Int) (hc : 0 < expectedCount)
    (hlong : haystack.length < needle.length) :
    memxContainsAtLeastIntegers haystack expectedCount needle = false := by
  have hcnot : ¬ expectedCount ≤ 0 := by omega
  have hnlen : ¬ needle.length = 0 := by omega
  unfold memxContainsAtLeastIntegers
  rw [if_neg hcnot, if_neg hnlen]
  have hcond : ¬ (needle.length ≤ haystack.length) := by omega
  simp only [memxSearchLoop, Nat.zero_add, hcond, if_false]

theorem memx_contains_at_least_examples :
    memxContainsAtLeastIntegers [1, 2, 1, 2] 2 [1, 2] = true ∧
    memxContainsAtLeastIntegers [1, 2, 1, 2] 3 [1, 2] = false ∧
    memxContainsAtLeastIntegers [1, 2, 1, 2] 1 [2, 1] = true ∧
    memxContainsAtLeastIntegers [1, 1, 1] 2 [1, 1] = false ∧
    memxContainsAtLeastIntegers [1, 1, 1] 1 [1, 1] = true ∧
    memxContainsAtLeastIntegers [1, 2] 5 [] = true ∧
    memxContainsAtLeastIntegers [1, 2] 0 [9] = true ∧
    memxContainsAtLeastIntegers [1, 2] 1 [9, 8, 7] = false ∧
    memxContainsAtLeastIntegers [] 1 [1] = false := by decide

def memxConcatSlices {α : Type} : List (List α) → List α
  | [] => []
  | s :: rest => s ++ memxConcatSlices rest

def memxSliceLenSum {α : Type} : List (List α) → Nat
  | [] => 0
  | s :: rest => s.length + memxSliceLenSum rest

theorem memx_concat_slices_length {α : Type} (slices : List (List α)) :
    (memxConcatSlices slices).length = memxSliceLenSum slices := by
  induction slices with
  | nil => rfl
  | cons s rest ih =>
      unfold memxConcatSlices
      rw [List.length_append, ih]
      rfl

def memxConcatWithSentinel {α : Type} (slices : List (List α))
    (sentinel : α) : List α :=
  memxConcatSlices slices ++ [sentinel]

theorem memx_concat_with_sentinel_length {α : Type} (slices : List (List α))
    (sentinel : α) :
    (memxConcatWithSentinel slices sentinel).length =
      memxSliceLenSum slices + 1 := by
  unfold memxConcatWithSentinel
  rw [List.length_append, memx_concat_slices_length]
  rfl

theorem memx_concat_with_sentinel_mem {α : Type} (slices : List (List α))
    (sentinel : α) :
    sentinel ∈ memxConcatWithSentinel slices sentinel := by
  unfold memxConcatWithSentinel
  simp

theorem memx_concat_with_sentinel_examples :
    memxConcatWithSentinel [[1, 2], [3], [], []] 9 = [1, 2, 3, 9] ∧
    memxConcatWithSentinel ([] : List (List Int)) 9 = [9] ∧
    memxSliceLenSum [[1, 2], [3]] = 3 := by decide

def memxIsValidAlign (alignment : Int) : Bool :=
  if alignment ≤ 0 then false else isPow2Nat alignment.toNat

theorem memx_is_valid_align_nonpos (alignment : Int) (h : alignment ≤ 0) :
    memxIsValidAlign alignment = false := by
  unfold memxIsValidAlign
  simp [h]

theorem memx_is_valid_align_iff (alignment : Int) :
    memxIsValidAlign alignment = true ↔
      0 < alignment ∧ isPow2Nat alignment.toNat = true := by
  unfold memxIsValidAlign
  by_cases h : alignment ≤ 0
  · simp [h]
    omega
  · have hpos : 0 < alignment := by omega
    simp [h, hpos]

theorem memx_is_valid_align_examples :
    memxIsValidAlign 1 = true ∧ memxIsValidAlign 2 = true ∧
    memxIsValidAlign 4 = true ∧ memxIsValidAlign 8 = true ∧
    memxIsValidAlign 64 = true ∧ memxIsValidAlign 0 = false ∧
    memxIsValidAlign (-1) = false ∧ memxIsValidAlign 3 = false ∧
    memxIsValidAlign 6 = false ∧ memxIsValidAlign 12 = false := by decide

def memxIsAligned (address alignment : Int) : Bool :=
  if memxIsValidAlign alignment = false then false
  else decide (address.tmod alignment = 0)

theorem memx_is_aligned_invalid (address alignment : Int)
    (h : memxIsValidAlign alignment = false) :
    memxIsAligned address alignment = false := by
  unfold memxIsAligned
  simp [h]

theorem memx_is_aligned_iff (address alignment : Int)
    (h : memxIsValidAlign alignment = true) :
    memxIsAligned address alignment = true ↔ address.tmod alignment = 0 := by
  unfold memxIsAligned
  have h' : ¬ memxIsValidAlign alignment = false := by simp [h]
  simp only [h', if_false]
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem memx_is_aligned_examples :
    memxIsAligned 16 8 = true ∧ memxIsAligned 17 8 = false ∧
    memxIsAligned 0 8 = true ∧ memxIsAligned 8 4 = true ∧
    memxIsAligned 16 3 = false ∧ memxIsAligned 16 0 = false ∧
    memxIsAligned 16 (-8) = false := by decide

def memxAlignOfLoopNat (size : Nat) : Nat → Nat → Nat
  | value, 0 => value
  | value, fuel + 1 =>
      if value < size then memxAlignOfLoopNat size (value * 2) fuel else value

def memxAlignmentOf (size : Int) : Int :=
  if size ≤ 1 then 1
  else (memxAlignOfLoopNat size.toNat 1 (size.toNat + 1) : Int)

theorem memx_alignment_of_le_one (size : Int) (h : size ≤ 1) :
    memxAlignmentOf size = 1 := by
  unfold memxAlignmentOf
  simp [h]

theorem memx_align_of_loop_nat_ge (size : Nat) :
    ∀ value fuel : Nat, size ≤ value * 2 ^ fuel →
      size ≤ memxAlignOfLoopNat size value fuel := by
  intro value fuel
  induction fuel generalizing value with
  | zero =>
      intro h
      unfold memxAlignOfLoopNat
      simpa using h
  | succ fuel ih =>
      intro h
      unfold memxAlignOfLoopNat
      by_cases hv : value < size
      · simp only [hv, if_true]
        apply ih (value * 2)
        have hp : 2 ^ (fuel + 1) = 2 ^ fuel * 2 := Nat.pow_succ 2 fuel
        rw [hp] at h
        -- h : size ≤ value * (2 ^ fuel * 2)
        have heq : (value * 2) * 2 ^ fuel = value * (2 ^ fuel * 2) := by ac_rfl
        omega
      · simp only [hv, if_false]
        omega

theorem memx_alignment_of_ge (size : Int) (h : 2 ≤ size) :
    size ≤ memxAlignmentOf size := by
  unfold memxAlignmentOf
  have hnot : ¬ size ≤ 1 := by omega
  simp only [hnot, if_false]
  have hge : size.toNat ≤ 2 ^ (size.toNat + 1) := by
    have hp : 2 ^ (size.toNat + 1) = 2 ^ size.toNat * 2 :=
      Nat.pow_succ 2 size.toNat
    rw [hp]
    have ht : size.toNat < 2 ^ size.toNat := Nat.lt_two_pow_self
    have h1 : 1 ≤ 2 ^ size.toNat := Nat.one_le_two_pow
    omega
  have hloop := memx_align_of_loop_nat_ge size.toNat 1 (size.toNat + 1) (by
    simp only [Nat.one_mul]
    exact hge)
  have hcast : (size.toNat : Int) = size := by
    have h0 : 0 ≤ size := by omega
    exact Int.toNat_of_nonneg h0
  rw [← hcast]
  exact Int.ofNat_le.mpr hloop

theorem memx_alignment_of_examples :
    memxAlignmentOf (-4) = 1 ∧ memxAlignmentOf 0 = 1 ∧
    memxAlignmentOf 1 = 1 ∧ memxAlignmentOf 2 = 2 ∧
    memxAlignmentOf 3 = 4 ∧ memxAlignmentOf 5 = 8 ∧
    memxAlignmentOf 8 = 8 ∧ memxAlignmentOf 9 = 16 ∧
    memxAlignmentOf 17 = 32 := by decide

def memxMin (a b : Int) : Int :=
  if a < b then a else b

theorem memx_min_le_left (a b : Int) : memxMin a b ≤ a := by
  unfold memxMin
  by_cases h : a < b <;> simp [h] <;> omega

theorem memx_min_le_right (a b : Int) : memxMin a b ≤ b := by
  unfold memxMin
  by_cases h : a < b <;> simp [h] <;> omega

theorem memx_min_eq_left (a b : Int) (h : a ≤ b) : memxMin a b = a := by
  unfold memxMin
  by_cases hlt : a < b
  · simp [hlt]
  · have heq : a = b := by omega
    simp [hlt, heq]

theorem memx_min_eq_right (a b : Int) (h : b ≤ a) : memxMin a b = b := by
  unfold memxMin
  by_cases hlt : a < b
  · have : a = b := by omega
    simp [hlt, this]
  · simp [hlt]

theorem memx_min_self (a : Int) : memxMin a a = a := by
  simp [memxMin]

theorem memx_min_comm (a b : Int) : memxMin a b = memxMin b a := by
  unfold memxMin
  by_cases h : a < b
  · have h2 : ¬ b < a := by omega
    simp [h, h2]
  · by_cases h2 : b < a
    · simp [h, h2]
    · have heq : a = b := by omega
      simp [h, h2, heq]

theorem memx_min_examples :
    memxMin 3 5 = 3 ∧ memxMin 5 3 = 3 ∧ memxMin 4 4 = 4 ∧
    memxMin (-2) 1 = -2 := by decide


/-! ## `panicx.x` — panic traps, hook registry and backtrace model -/

def panicxTrap (_message : List Char) : Option Unit := none

theorem panicx_trap_always_none (message : List Char) :
    panicxTrap message = none := rfl

/-- Single panic sink: every panic entry point delegates through `panicxPanic`. -/
def panicxPanic (message : List Char) : Option Unit := panicxTrap message

/-- Const-panic entry points delegate through `panicxPanicConst`/`panicxPanic`. -/
def panicxPanicConst (message : List Char) : Option Unit := panicxPanic message
def panicxPanicStr2015 (message : List Char) : Option Unit := panicxPanic message
def panicxPanicFmt (message : List Char) : Option Unit := panicxPanic message
def panicxPanicDisplay (message : List Char) : Option Unit := panicxPanic message
def panicxPanicNounwind (message : List Char) : Option Unit := panicxPanic message
def panicxPanicNounwindFmt (message : List Char) : Option Unit := panicxPanic message
def panicxPanicNounwindNobacktrace (message : List Char) : Option Unit := panicxPanic message
def panicxConstPanicFmt (message : List Char) : Option Unit := panicxPanicConst message

theorem panicx_panic_const_delegates (message : List Char) :
    panicxPanicConst message = panicxPanic message := rfl

theorem panicx_message_entries_delegate (message : List Char) :
    panicxPanicStr2015 message = panicxPanic message ∧
    panicxPanicFmt message = panicxPanic message ∧
    panicxPanicDisplay message = panicxPanic message ∧
    panicxPanicNounwind message = panicxPanic message ∧
    panicxPanicNounwindFmt message = panicxPanic message ∧
    panicxPanicNounwindNobacktrace message = panicxPanic message := by
  simp [panicxPanicStr2015, panicxPanicFmt, panicxPanicDisplay,
    panicxPanicNounwind, panicxPanicNounwindFmt,
    panicxPanicNounwindNobacktrace]

theorem panicx_const_panic_fmt_delegates (message : List Char) :
    panicxConstPanicFmt message = panicxPanicConst message := rfl

theorem panicx_single_sink_chain (message : List Char) :
    panicxPanic message = panicxTrap message ∧
    panicxPanicConst message = panicxPanic message ∧
    panicxConstPanicFmt message = panicxPanicConst message := by
  simp [panicxPanic, panicxPanicConst, panicxConstPanicFmt]

theorem panicx_message_panics_trap (message : List Char) :
    panicxPanic message = none ∧ panicxPanicConst message = none ∧
    panicxPanicStr2015 message = none ∧ panicxPanicFmt message = none ∧
    panicxPanicDisplay message = none ∧ panicxPanicNounwind message = none ∧
    panicxPanicNounwindFmt message = none ∧
    panicxPanicNounwindNobacktrace message = none ∧
    panicxConstPanicFmt message = none := by
  simp [panicxPanic, panicxPanicConst, panicxPanicStr2015, panicxPanicFmt,
    panicxPanicDisplay, panicxPanicNounwind, panicxPanicNounwindFmt,
    panicxPanicNounwindNobacktrace, panicxConstPanicFmt, panicxTrap]

def panicxUnreachableDisplay : Option Unit :=
  panicxPanic (docStr "entered unreachable code")

theorem panicx_unreachable_display_trap : panicxUnreachableDisplay = none := rfl

theorem panicx_unreachable_display_delegates :
    panicxUnreachableDisplay = panicxPanic (docStr "entered unreachable code") := rfl

def panicxPanicConstAddOverflow : Option Unit := panicxPanicConst (docStr "attempt to add with overflow")
def panicxPanicConstSubOverflow : Option Unit := panicxPanicConst (docStr "attempt to subtract with overflow")
def panicxPanicConstMulOverflow : Option Unit := panicxPanicConst (docStr "attempt to multiply with overflow")
def panicxPanicConstDivByZero : Option Unit := panicxPanicConst (docStr "attempt to divide by zero")
def panicxPanicConstRemByZero : Option Unit := panicxPanicConst (docStr "attempt to calculate the remainder with a divisor of zero")
def panicxPanicConstDivOverflow : Option Unit := panicxPanicConst (docStr "attempt to divide with overflow")
def panicxPanicConstRemOverflow : Option Unit := panicxPanicConst (docStr "attempt to calculate the remainder with overflow")
def panicxPanicConstNegOverflow : Option Unit := panicxPanicConst (docStr "attempt to negate with overflow")
def panicxPanicConstShlOverflow : Option Unit := panicxPanicConst (docStr "attempt to shift left with overflow")
def panicxPanicConstShrOverflow : Option Unit := panicxPanicConst (docStr "attempt to shift right with overflow")
def panicxPanicConstAsyncFnResumed : Option Unit := panicxPanicConst (docStr "`async fn` resumed after completion")
def panicxPanicConstAsyncFnResumedDrop : Option Unit := panicxPanicConst (docStr "`async fn` resumed after completion while dropping")
def panicxPanicConstAsyncFnResumedPanic : Option Unit := panicxPanicConst (docStr "`async fn` resumed after panicking")
def panicxPanicConstAsyncGenFnResumed : Option Unit := panicxPanicConst (docStr "`async gen fn` resumed after completion")
def panicxPanicConstAsyncGenFnResumedDrop : Option Unit := panicxPanicConst (docStr "`async gen fn` resumed after completion while dropping")
def panicxPanicConstAsyncGenFnResumedPanic : Option Unit := panicxPanicConst (docStr "`async gen fn` resumed after panicking")
def panicxPanicConstCoroutineResumed : Option Unit := panicxPanicConst (docStr "coroutine resumed after completion")
def panicxPanicConstCoroutineResumedDrop : Option Unit := panicxPanicConst (docStr "coroutine resumed after completion while dropping")
def panicxPanicConstCoroutineResumedPanic : Option Unit := panicxPanicConst (docStr "coroutine resumed after panicking")
def panicxPanicConstGenFnNone : Option Unit := panicxPanicConst (docStr "`gen fn` returned None")
def panicxPanicConstGenFnNoneDrop : Option Unit := panicxPanicConst (docStr "`gen fn` returned None while dropping")
def panicxPanicConstGenFnNonePanic : Option Unit := panicxPanicConst (docStr "`gen fn` returned None after panicking")

theorem panicx_const_panics_trap :
    panicxPanicConstAddOverflow = none ∧
    panicxPanicConstSubOverflow = none ∧
    panicxPanicConstMulOverflow = none ∧
    panicxPanicConstDivByZero = none ∧
    panicxPanicConstRemByZero = none ∧
    panicxPanicConstDivOverflow = none ∧
    panicxPanicConstRemOverflow = none ∧
    panicxPanicConstNegOverflow = none ∧
    panicxPanicConstShlOverflow = none ∧
    panicxPanicConstShrOverflow = none ∧
    panicxPanicConstAsyncFnResumed = none ∧
    panicxPanicConstAsyncFnResumedDrop = none ∧
    panicxPanicConstAsyncFnResumedPanic = none ∧
    panicxPanicConstAsyncGenFnResumed = none ∧
    panicxPanicConstAsyncGenFnResumedDrop = none ∧
    panicxPanicConstAsyncGenFnResumedPanic = none ∧
    panicxPanicConstCoroutineResumed = none ∧
    panicxPanicConstCoroutineResumedDrop = none ∧
    panicxPanicConstCoroutineResumedPanic = none ∧
    panicxPanicConstGenFnNone = none ∧
    panicxPanicConstGenFnNoneDrop = none ∧
    panicxPanicConstGenFnNonePanic = none := by
  simp [panicxTrap, panicxPanic, panicxPanicConst, panicxPanicConstAddOverflow, panicxPanicConstSubOverflow, panicxPanicConstMulOverflow, panicxPanicConstDivByZero, panicxPanicConstRemByZero, panicxPanicConstDivOverflow, panicxPanicConstRemOverflow, panicxPanicConstNegOverflow, panicxPanicConstShlOverflow, panicxPanicConstShrOverflow, panicxPanicConstAsyncFnResumed, panicxPanicConstAsyncFnResumedDrop, panicxPanicConstAsyncFnResumedPanic, panicxPanicConstAsyncGenFnResumed, panicxPanicConstAsyncGenFnResumedDrop, panicxPanicConstAsyncGenFnResumedPanic, panicxPanicConstCoroutineResumed, panicxPanicConstCoroutineResumedDrop, panicxPanicConstCoroutineResumedPanic, panicxPanicConstGenFnNone, panicxPanicConstGenFnNoneDrop, panicxPanicConstGenFnNonePanic]

inductive BacktraceStatus where
  | captured
  | disabled
  | unsupported
  deriving DecidableEq

inductive BacktraceStyle where
  | full
  | off
  | short
  deriving DecidableEq

structure Backtrace where
  frames : List (List Char)
  status : BacktraceStatus
  deriving DecidableEq

structure BacktraceFrame where
  index : Int
  symbol : List Char
  deriving DecidableEq

structure PanicHookInfo where
  canUnwind : Bool
  location : List Char
  payload : List Char
  deriving DecidableEq

structure PanicRegistry where
  hooks : List Nat
  backtraceStyle : BacktraceStyle
  deriving DecidableEq

def panicxPanicHookInfoNew (canUnwind : Bool) (location payload : List Char) :
    PanicHookInfo :=
  { canUnwind := canUnwind, location := location, payload := payload }

def panicxPanicHookInfoCanUnwind (info : PanicHookInfo) : Bool := info.canUnwind
def panicxPanicHookInfoLocation (info : PanicHookInfo) : List Char := info.location
def panicxPanicHookInfoPayload (info : PanicHookInfo) : List Char := info.payload
def panicxPanicHookInfoPayloadAsStr (info : PanicHookInfo) : List Char := info.payload

theorem panicx_panic_hook_info_fields (canUnwind : Bool) (location payload : List Char) :
    (panicxPanicHookInfoNew canUnwind location payload).canUnwind = canUnwind ∧
    (panicxPanicHookInfoNew canUnwind location payload).location = location ∧
    (panicxPanicHookInfoNew canUnwind location payload).payload = payload ∧
    panicxPanicHookInfoCanUnwind (panicxPanicHookInfoNew canUnwind location payload) =
      canUnwind ∧
    panicxPanicHookInfoLocation (panicxPanicHookInfoNew canUnwind location payload) =
      location ∧
    panicxPanicHookInfoPayload (panicxPanicHookInfoNew canUnwind location payload) =
      payload := by
  simp [panicxPanicHookInfoNew, panicxPanicHookInfoCanUnwind,
    panicxPanicHookInfoLocation, panicxPanicHookInfoPayload]

theorem panicx_payload_as_str_eq (info : PanicHookInfo) :
    panicxPanicHookInfoPayloadAsStr info = panicxPanicHookInfoPayload info := rfl

def panicSetLast {α : Type} (xs : List α) (x : α) : List α :=
  xs.take (xs.length - 1) ++ [x]

theorem panicSetLast_empty {α : Type} (x : α) : panicSetLast [] x = [x] := by
  simp [panicSetLast]

theorem panicSetLast_single {α : Type} (old x : α) :
    panicSetLast [old] x = [x] := by
  simp [panicSetLast]

theorem panicSetLast_append_single {α : Type} (pre : List α) (old x : α) :
    panicSetLast (pre ++ [old]) x = pre ++ [x] := by
  unfold panicSetLast
  simp

theorem panicSetLast_length_nonempty {α : Type} (xs : List α) (x : α)
    (h : xs ≠ []) :
    (panicSetLast xs x).length = xs.length := by
  unfold panicSetLast
  rw [List.length_append, List.length_take]
  simp only [List.length_singleton]
  have hle : xs.length - 1 ≤ xs.length := by
    have hpos : 0 < xs.length := by
      cases xs with
      | nil => contradiction
      | cons _ _ => simp
    omega
  rw [Nat.min_eq_left hle]
  have hpos : 0 < xs.length := by
    cases xs with
    | nil => contradiction
    | cons _ _ => simp
  omega

theorem panicSetLast_contains {α : Type} (xs : List α) (x : α) :
    x ∈ panicSetLast xs x := by
  unfold panicSetLast
  simp

def panicxRegistryNew : PanicRegistry :=
  { hooks := [], backtraceStyle := BacktraceStyle.off }

theorem panicx_registry_new_fields :
    panicxRegistryNew.hooks = [] ∧
    panicxRegistryNew.backtraceStyle = BacktraceStyle.off := by
  simp [panicxRegistryNew]

def panicxSetHook (registry : PanicRegistry) (hook : Nat) : PanicRegistry :=
  { registry with hooks := panicSetLast registry.hooks hook }

def panicxUpdateHook (registry : PanicRegistry) (hook : Nat) : PanicRegistry :=
  { registry with hooks := panicSetLast registry.hooks hook }

def panicxTakeHook (registry : PanicRegistry) : Int × PanicRegistry :=
  if registry.hooks = [] then (0, registry)
  else (1, { registry with hooks := [] })

theorem panicx_set_hook_empty (hook : Nat) :
    (panicxSetHook panicxRegistryNew hook).hooks = [hook] ∧
    (panicxSetHook panicxRegistryNew hook).backtraceStyle =
      BacktraceStyle.off := by
  simp [panicxSetHook, panicxRegistryNew, panicSetLast_empty]

theorem panicx_set_hook_preserves_length (registry : PanicRegistry) (hook : Nat)
    (h : registry.hooks ≠ []) :
    (panicxSetHook registry hook).hooks.length = registry.hooks.length := by
  unfold panicxSetHook
  simp only
  exact panicSetLast_length_nonempty registry.hooks hook h

theorem panicx_set_hook_contains (registry : PanicRegistry) (hook : Nat) :
    hook ∈ (panicxSetHook registry hook).hooks := by
  unfold panicxSetHook
  simp only
  exact panicSetLast_contains registry.hooks hook

theorem panicx_set_hook_preserves_style (registry : PanicRegistry) (hook : Nat) :
    (panicxSetHook registry hook).backtraceStyle = registry.backtraceStyle := rfl

theorem panicx_update_hook_eq_set_hook (registry : PanicRegistry) (hook : Nat) :
    panicxUpdateHook registry hook = panicxSetHook registry hook := rfl

theorem panicx_take_hook_empty :
    panicxTakeHook panicxRegistryNew = (0, panicxRegistryNew) := by
  simp [panicxTakeHook, panicxRegistryNew]

theorem panicx_take_hook_nonempty (registry : PanicRegistry)
    (h : registry.hooks ≠ []) :
    (panicxTakeHook registry).1 = 1 ∧
    (panicxTakeHook registry).2.hooks = [] ∧
    (panicxTakeHook registry).2.backtraceStyle = registry.backtraceStyle := by
  unfold panicxTakeHook
  simp [h]

theorem panicx_take_hook_clears (registry : PanicRegistry) :
    (panicxTakeHook registry).2.hooks = [] := by
  unfold panicxTakeHook
  by_cases h : registry.hooks = []
  · simp [h]
  · simp [h]

theorem panicx_take_hook_code (registry : PanicRegistry) :
    (panicxTakeHook registry).1 = if registry.hooks = [] then 0 else 1 := by
  unfold panicxTakeHook
  by_cases h : registry.hooks = []
  · simp [h]
  · simp [h]

def panicxSetBacktraceStyle (registry : PanicRegistry) (style : BacktraceStyle) :
    BacktraceStyle × PanicRegistry :=
  (style, { registry with backtraceStyle := style })

def panicxGetBacktraceStyle (registry : PanicRegistry) : BacktraceStyle :=
  registry.backtraceStyle

theorem panicx_set_backtrace_style_fields (registry : PanicRegistry)
    (style : BacktraceStyle) :
    (panicxSetBacktraceStyle registry style).1 = style ∧
    (panicxSetBacktraceStyle registry style).2.backtraceStyle = style ∧
    (panicxSetBacktraceStyle registry style).2.hooks = registry.hooks := by
  simp [panicxSetBacktraceStyle]

theorem panicx_get_backtrace_style_after_set (registry : PanicRegistry)
    (style : BacktraceStyle) :
    panicxGetBacktraceStyle (panicxSetBacktraceStyle registry style).2 = style := by
  simp [panicxGetBacktraceStyle, panicxSetBacktraceStyle]

theorem panicx_get_backtrace_style_get (registry : PanicRegistry) :
    panicxGetBacktraceStyle registry = registry.backtraceStyle := rfl

def panicxBacktraceStyleFull : BacktraceStyle := BacktraceStyle.full
def panicxBacktraceStyleOff : BacktraceStyle := BacktraceStyle.off
def panicxBacktraceStyleShort : BacktraceStyle := BacktraceStyle.short

theorem panicx_backtrace_styles_distinct :
    BacktraceStyle.full ≠ BacktraceStyle.off ∧
    BacktraceStyle.off ≠ BacktraceStyle.short ∧
    BacktraceStyle.full ≠ BacktraceStyle.short ∧
    panicxBacktraceStyleFull = BacktraceStyle.full ∧
    panicxBacktraceStyleOff = BacktraceStyle.off ∧
    panicxBacktraceStyleShort = BacktraceStyle.short := by decide

def panicxBacktraceFromCapture (status : Int) (payload : List (List Char)) : Backtrace :=
  if status = 0 then { frames := payload, status := BacktraceStatus.captured }
  else { frames := [], status := BacktraceStatus.unsupported }

theorem panicx_backtrace_from_capture_zero (payload : List (List Char)) :
    panicxBacktraceFromCapture 0 payload =
      { frames := payload, status := BacktraceStatus.captured } := by
  simp [panicxBacktraceFromCapture]

theorem panicx_backtrace_from_capture_nonzero (status : Int)
    (payload : List (List Char)) (h : status ≠ 0) :
    panicxBacktraceFromCapture status payload =
      { frames := [], status := BacktraceStatus.unsupported } := by
  unfold panicxBacktraceFromCapture
  simp [h]

def panicxBacktraceDisabled : Backtrace :=
  { frames := [], status := BacktraceStatus.disabled }

theorem panicx_backtrace_disabled_fields :
    panicxBacktraceDisabled.frames = [] ∧
    panicxBacktraceDisabled.status = BacktraceStatus.disabled := by
  simp [panicxBacktraceDisabled]

def panicxBacktraceFrames (bt : Backtrace) : List (List Char) := bt.frames
def panicxBacktraceStatus (bt : Backtrace) : BacktraceStatus := bt.status

theorem panicx_backtrace_accessors (bt : Backtrace) :
    panicxBacktraceFrames bt = bt.frames ∧
    panicxBacktraceStatus bt = bt.status := by
  simp [panicxBacktraceFrames, panicxBacktraceStatus]

def panicxBacktraceFrameNew (index : Int) (symbol : List Char) : BacktraceFrame :=
  { index := index, symbol := symbol }

theorem panicx_backtrace_frame_new_fields (index : Int) (symbol : List Char) :
    (panicxBacktraceFrameNew index symbol).index = index ∧
    (panicxBacktraceFrameNew index symbol).symbol = symbol := by
  simp [panicxBacktraceFrameNew]

def panicxBacktraceStatusCaptured : BacktraceStatus := BacktraceStatus.captured
def panicxBacktraceStatusDisabled : BacktraceStatus := BacktraceStatus.disabled
def panicxBacktraceStatusUnsupported : BacktraceStatus := BacktraceStatus.unsupported

theorem panicx_backtrace_status_distinct :
    BacktraceStatus.captured ≠ BacktraceStatus.disabled ∧
    BacktraceStatus.disabled ≠ BacktraceStatus.unsupported ∧
    BacktraceStatus.captured ≠ BacktraceStatus.unsupported ∧
    panicxBacktraceStatusCaptured = BacktraceStatus.captured ∧
    panicxBacktraceStatusDisabled = BacktraceStatus.disabled ∧
    panicxBacktraceStatusUnsupported = BacktraceStatus.unsupported := by decide


/-! ## `ptrx.x` — checked pointer abstraction over list + index pairs -/

def listSet {α : Type} : List α → Nat → α → List α
  | [], _, _ => []
  | _ :: as, 0, v => v :: as
  | a :: as, n + 1, v => a :: listSet as n v

theorem listSet_length {α : Type} (l : List α) (i : Nat) (v : α) :
    (listSet l i v).length = l.length := by
  induction l generalizing i with
  | nil => cases i <;> rfl
  | cons a as ih =>
      cases i with
      | zero => rfl
      | succ i => simp [listSet, ih]

theorem listSet_get_self {α : Type} (l : List α) (i : Nat) (v : α)
    (h : i < l.length) :
    (listSet l i v)[i]? = some v := by
  induction l generalizing i with
  | nil => simp at h
  | cons a as ih =>
      cases i with
      | zero => simp [listSet]
      | succ i =>
          simp only [listSet]
          apply ih
          simp at h
          omega

structure Ptr (α : Type) where
  items : List α
  pos : Int
  deriving DecidableEq

structure NonNull (α : Type) where
  items : List α
  pos : Int
  deriving DecidableEq

def ptrxValid {α : Type} (items : List α) (pos : Int) : Bool :=
  decide (0 ≤ pos ∧ pos < (items.length : Int))

theorem ptrx_valid_iff {α : Type} (items : List α) (pos : Int) :
    ptrxValid items pos = true ↔ 0 ≤ pos ∧ pos < (items.length : Int) := by
  unfold ptrxValid
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem ptrx_valid_examples :
    ptrxValid [1, 2, 3] 0 = true ∧ ptrxValid [1, 2, 3] 2 = true ∧
    ptrxValid [1, 2, 3] 3 = false ∧ ptrxValid [1, 2, 3] (-1) = false ∧
    ptrxValid ([] : List Nat) 0 = false := by decide

def ptrxNew {α : Type} (items : List α) (index : Int) : Ptr α :=
  { items := items, pos := index }

def ptrxNull (α : Type) : Ptr α :=
  { items := [], pos := -1 }

def ptrxDangling (α : Type) : Ptr α := ptrxNull α

def ptrxFromAddr (α : Type) (address : Int) : Ptr α :=
  { items := [], pos := address }

theorem ptrx_new_fields {α : Type} (items : List α) (index : Int) :
    (ptrxNew items index).items = items ∧
    (ptrxNew items index).pos = index := by
  simp [ptrxNew]

theorem ptrx_null_fields (α : Type) :
    (ptrxNull α).items = [] ∧ (ptrxNull α).pos = -1 := by
  simp [ptrxNull]

theorem ptrx_dangling_eq_null (α : Type) : ptrxDangling α = ptrxNull α := rfl

theorem ptrx_from_addr_fields (α : Type) (address : Int) :
    (ptrxFromAddr α address).items = [] ∧
    (ptrxFromAddr α address).pos = address := by
  simp [ptrxFromAddr]

def ptrxIsNull {α : Type} (ptr : Ptr α) : Bool :=
  decide (ptr.pos < 0 ∨ ptr.items.length = 0)

theorem ptrx_is_null_iff {α : Type} (ptr : Ptr α) :
    ptrxIsNull ptr = true ↔ ptr.pos < 0 ∨ ptr.items.length = 0 := by
  unfold ptrxIsNull
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem ptrx_is_null_null (α : Type) : ptrxIsNull (ptrxNull α) = true := by
  simp [ptrxIsNull, ptrxNull]

theorem ptrx_is_null_examples :
    ptrxIsNull (⟨[1, 2], 0⟩ : Ptr Nat) = false ∧
    ptrxIsNull (⟨[1, 2], -1⟩ : Ptr Nat) = true ∧
    ptrxIsNull (⟨[], 0⟩ : Ptr Nat) = true ∧
    ptrxIsNull (⟨[], 5⟩ : Ptr Nat) = true := by decide

def ptrxAddr {α : Type} (ptr : Ptr α) : Int := ptr.pos

theorem ptrx_addr_eq {α : Type} (ptr : Ptr α) : ptrxAddr ptr = ptr.pos := rfl

def ptrxAsRef {α : Type} (ptr : Ptr α) : Option α :=
  if ptrxValid ptr.items ptr.pos then ptr.items[ptr.pos.toNat]? else none

theorem ptrx_as_ref_invalid {α : Type} (ptr : Ptr α)
    (h : ptrxValid ptr.items ptr.pos = false) :
    ptrxAsRef ptr = none := by
  unfold ptrxAsRef
  simp [h]

theorem ptrx_as_ref_valid_get {α : Type} (ptr : Ptr α)
    (h : ptrxValid ptr.items ptr.pos = true) :
    ptrxAsRef ptr = ptr.items[ptr.pos.toNat]? := by
  unfold ptrxAsRef
  simp [h]

theorem ptrx_as_ref_valid_some {α : Type} (ptr : Ptr α)
    (h : ptrxValid ptr.items ptr.pos = true) :
    ∃ v : α, ptrxAsRef ptr = some v := by
  unfold ptrxAsRef
  simp only [h, if_true]
  have hv := (ptrx_valid_iff ptr.items ptr.pos).mp h
  have h0 : 0 ≤ ptr.pos := hv.1
  have hltInt : ptr.pos < (ptr.items.length : Int) := hv.2
  have hnat : ptr.pos.toNat < ptr.items.length := by omega
  refine ⟨ptr.items[ptr.pos.toNat]'hnat, ?_⟩
  exact List.getElem?_eq_getElem hnat

theorem ptrx_as_ref_examples :
    ptrxAsRef (⟨[10, 20, 30], 0⟩ : Ptr Nat) = some 10 ∧
    ptrxAsRef (⟨[10, 20, 30], 1⟩ : Ptr Nat) = some 20 ∧
    ptrxAsRef (⟨[10, 20, 30], 2⟩ : Ptr Nat) = some 30 ∧
    ptrxAsRef (⟨[10, 20, 30], 3⟩ : Ptr Nat) = none ∧
    ptrxAsRef (⟨[10, 20, 30], -1⟩ : Ptr Nat) = none := by decide

def ptrxRead {α : Type} (ptr : Ptr α) : Option α := ptrxAsRef ptr

theorem ptrx_read_eq_as_ref {α : Type} (ptr : Ptr α) :
    ptrxRead ptr = ptrxAsRef ptr := rfl

def ptrxWriteItems {α : Type} (ptr : Ptr α) (value : α) : Option (List α) :=
  if ptrxValid ptr.items ptr.pos then
    some (listSet ptr.items ptr.pos.toNat value)
  else none

theorem ptrx_write_invalid {α : Type} (ptr : Ptr α) (value : α)
    (h : ptrxValid ptr.items ptr.pos = false) :
    ptrxWriteItems ptr value = none := by
  unfold ptrxWriteItems
  simp [h]

theorem ptrx_write_valid_length {α : Type} (ptr : Ptr α) (value : α)
    (h : ptrxValid ptr.items ptr.pos = true) :
    ∃ items, ptrxWriteItems ptr value = some items ∧
      items.length = ptr.items.length := by
  refine ⟨listSet ptr.items ptr.pos.toNat value, ?_, listSet_length _ _ _⟩
  unfold ptrxWriteItems
  simp [h]

theorem ptrx_read_after_write {α : Type} (ptr : Ptr α) (value : α)
    (h : ptrxValid ptr.items ptr.pos = true) :
    ptrxRead { ptr with items := listSet ptr.items ptr.pos.toNat value } =
      some value := by
  have hv := (ptrx_valid_iff ptr.items ptr.pos).mp h
  have h0 : 0 ≤ ptr.pos := hv.1
  have hltInt : ptr.pos < (ptr.items.length : Int) := hv.2
  have hnat : ptr.pos.toNat < ptr.items.length := by omega
  have hnewLen : (listSet ptr.items ptr.pos.toNat value).length =
      ptr.items.length := listSet_length _ _ _
  have hvalid' : ptrxValid
      (listSet ptr.items ptr.pos.toNat value) ptr.pos = true := by
    apply (ptrx_valid_iff _ _).mpr
    constructor
    · exact h0
    · rw [hnewLen]
      exact hltInt
  unfold ptrxRead ptrxAsRef
  simp only [hvalid', if_true]
  have hnat' : ptr.pos.toNat <
      (listSet ptr.items ptr.pos.toNat value).length := by
    rw [hnewLen]; exact hnat
  have hget := listSet_get_self ptr.items ptr.pos.toNat value hnat
  exact hget

def ptrxReplaceItems {α : Type} (ptr : Ptr α) (value : α) :
    Option (α × List α) :=
  match ptrxRead ptr, ptrxWriteItems ptr value with
  | some old, some items => some (old, items)
  | _, _ => none

theorem ptrx_replace_examples :
    ptrxReplaceItems (⟨[1, 2, 3], 1⟩ : Ptr Nat) 9 = some (2, [1, 9, 3]) ∧
    ptrxReplaceItems (⟨[1, 2, 3], 3⟩ : Ptr Nat) 9 = none ∧
    ptrxReplaceItems (⟨[1, 2, 3], -1⟩ : Ptr Nat) 9 = none := by decide

theorem ptrx_replace_valid {α : Type} (ptr : Ptr α) (value : α)
    (h : ptrxValid ptr.items ptr.pos = true) :
    ∃ old items, ptrxReplaceItems ptr value = some (old, items) ∧
      items.length = ptr.items.length := by
  have hr := ptrx_as_ref_valid_some ptr h
  rcases hr with ⟨old, hold⟩
  have hw := ptrx_write_valid_length ptr value h
  rcases hw with ⟨items, hsome, hlen⟩
  refine ⟨old, items, ?_, hlen⟩
  unfold ptrxReplaceItems
  rw [show ptrxRead ptr = some old from hold, hsome]

def ptrxOffset {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  { ptr with pos := ptr.pos + count }

def ptrxAdd {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr count

def ptrxSub {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr (0 - count)

def ptrxWrappingAdd {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr count

def ptrxWrappingSub {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr (0 - count)

def ptrxByteAdd {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr count

def ptrxByteSub {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr (0 - count)

def ptrxByteOffset {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr count

def ptrxWrappingByteAdd {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr count

def ptrxWrappingByteSub {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr (0 - count)

def ptrxWrappingByteOffset {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr count

def ptrxWrappingOffset {α : Type} (ptr : Ptr α) (count : Int) : Ptr α :=
  ptrxOffset ptr count

theorem ptrx_offset_fields {α : Type} (ptr : Ptr α) (count : Int) :
    (ptrxOffset ptr count).items = ptr.items ∧
    (ptrxOffset ptr count).pos = ptr.pos + count := by
  simp [ptrxOffset]

theorem ptrx_add_sub_eq_offset {α : Type} (ptr : Ptr α) (count : Int) :
    ptrxAdd ptr count = ptrxOffset ptr count ∧
    ptrxSub ptr count = ptrxOffset ptr (0 - count) := by
  constructor <;> rfl

theorem ptrx_offset_aliases {α : Type} (ptr : Ptr α) (count : Int) :
    ptrxWrappingAdd ptr count = ptrxAdd ptr count ∧
    ptrxByteAdd ptr count = ptrxAdd ptr count ∧
    ptrxByteOffset ptr count = ptrxAdd ptr count ∧
    ptrxWrappingByteAdd ptr count = ptrxAdd ptr count ∧
    ptrxWrappingByteOffset ptr count = ptrxAdd ptr count ∧
    ptrxWrappingOffset ptr count = ptrxAdd ptr count ∧
    ptrxWrappingSub ptr count = ptrxSub ptr count ∧
    ptrxByteSub ptr count = ptrxSub ptr count ∧
    ptrxWrappingByteSub ptr count = ptrxSub ptr count := by
  simp [ptrxWrappingAdd, ptrxByteAdd, ptrxByteOffset, ptrxWrappingByteAdd,
    ptrxWrappingByteOffset, ptrxWrappingOffset, ptrxAdd, ptrxWrappingSub,
    ptrxByteSub, ptrxWrappingByteSub, ptrxSub]

theorem ptrx_offset_comp {α : Type} (ptr : Ptr α) (c1 c2 : Int) :
    ptrxOffset (ptrxOffset ptr c1) c2 = ptrxOffset ptr (c1 + c2) := by
  cases ptr with
  | mk items pos =>
      simp [ptrxOffset, Int.add_assoc]

theorem ptrx_sub_add_cancel {α : Type} (ptr : Ptr α) (count : Int) :
    ptrxSub (ptrxAdd ptr count) count = ptr := by
  cases ptr with
  | mk items pos =>
      simp [ptrxSub, ptrxAdd, ptrxOffset]
      omega

def ptrxOffsetFrom {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) : Option Int :=
  if origin.items = ptr.items then some (ptr.pos - origin.pos) else none

def ptrxOffsetFromUnsigned {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) : Option Int :=
  ptrxOffsetFrom origin ptr

def ptrxByteOffsetFrom {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) : Option Int :=
  ptrxOffsetFrom origin ptr

def ptrxByteOffsetFromUnsigned {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) : Option Int :=
  ptrxOffsetFrom origin ptr

theorem ptrx_offset_from_self {α : Type} [DecidableEq α] (ptr : Ptr α) :
    ptrxOffsetFrom ptr ptr = some 0 := by
  unfold ptrxOffsetFrom
  simp

theorem ptrx_offset_from_diff_items {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) (h : origin.items ≠ ptr.items) :
    ptrxOffsetFrom origin ptr = none := by
  unfold ptrxOffsetFrom
  simp [h]

theorem ptrx_offset_from_same_items {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) (h : origin.items = ptr.items) :
    ptrxOffsetFrom origin ptr = some (ptr.pos - origin.pos) := by
  unfold ptrxOffsetFrom
  simp [h]

theorem ptrx_offset_from_antisym {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) (d : Int)
    (h : ptrxOffsetFrom origin ptr = some d) :
    ptrxOffsetFrom ptr origin = some (-d) := by
  unfold ptrxOffsetFrom at h ⊢
  by_cases he : origin.items = ptr.items
  · have hb : ptr.items = origin.items := he.symm
    simp only [he, if_true] at h
    simp only [hb, if_true]
    injection h with hd
    rw [← hd]
    congr 1
    omega
  · have hb : ptr.items ≠ origin.items := fun hh => he hh.symm
    simp only [he, if_false] at h
    cases h

theorem ptrx_offset_from_aliases {α : Type} [DecidableEq α]
    (origin ptr : Ptr α) :
    ptrxOffsetFromUnsigned origin ptr = ptrxOffsetFrom origin ptr ∧
    ptrxByteOffsetFrom origin ptr = ptrxOffsetFrom origin ptr ∧
    ptrxByteOffsetFromUnsigned origin ptr = ptrxOffsetFrom origin ptr := by
  constructor
  · constructor <;> rfl
  · constructor <;> rfl

theorem ptrx_offset_from_examples :
    ptrxOffsetFrom (⟨[1, 2], 4⟩ : Ptr Nat) (⟨[1, 2], 7⟩ : Ptr Nat) = some 3 ∧
    ptrxOffsetFrom (⟨[1, 2], 7⟩ : Ptr Nat) (⟨[1, 2], 4⟩ : Ptr Nat) = some (-3) ∧
    ptrxOffsetFrom (⟨[1, 2], 4⟩ : Ptr Nat) (⟨[1, 3], 4⟩ : Ptr Nat) = none := by decide

def ptrxEq {α : Type} [DecidableEq α] (a b : Ptr α) : Bool :=
  decide (a.items = b.items ∧ a.pos = b.pos)

theorem ptrx_eq_iff {α : Type} [DecidableEq α] (a b : Ptr α) :
    ptrxEq a b = true ↔ a.items = b.items ∧ a.pos = b.pos := by
  unfold ptrxEq
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem ptrx_eq_refl {α : Type} [DecidableEq α] (a : Ptr α) :
    ptrxEq a a = true := by
  unfold ptrxEq; simp

theorem ptrx_eq_comm {α : Type} [DecidableEq α] (a b : Ptr α) :
    ptrxEq a b = ptrxEq b a := by
  unfold ptrxEq
  have hp : (b.items = a.items ∧ b.pos = a.pos) ↔
      (a.items = b.items ∧ a.pos = b.pos) := by
    constructor
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
  simp only [hp]

def ptrxGuaranteedEq {α : Type} [DecidableEq α] (a b : Ptr α) : Bool :=
  ptrxEq a b

def ptrxGuaranteedNe {α : Type} [DecidableEq α] (a b : Ptr α) : Bool :=
  if ptrxEq a b then false else true

theorem ptrx_guaranteed_eq_eq {α : Type} [DecidableEq α] (a b : Ptr α) :
    ptrxGuaranteedEq a b = ptrxEq a b := rfl

theorem ptrx_guaranteed_ne_iff {α : Type} [DecidableEq α] (a b : Ptr α) :
    ptrxGuaranteedNe a b = true ↔ ptrxEq a b = false := by
  unfold ptrxGuaranteedNe
  by_cases h : ptrxEq a b = true
  · simp [h]
  · have hf : ptrxEq a b = false := by
      cases hb : ptrxEq a b with
      | false => rfl
      | true => contradiction
    simp [h, hf]

theorem ptrx_eq_examples :
    ptrxEq (⟨[1, 2], 1⟩ : Ptr Nat) (⟨[1, 2], 1⟩ : Ptr Nat) = true ∧
    ptrxEq (⟨[1, 2], 1⟩ : Ptr Nat) (⟨[1, 2], 2⟩ : Ptr Nat) = false ∧
    ptrxGuaranteedNe (⟨[1, 2], 1⟩ : Ptr Nat) (⟨[1, 3], 1⟩ : Ptr Nat) = true := by decide

def ptrxLen {α : Type} (ptr : Ptr α) : Int :=
  if ptr.pos < 0 then 0
  else if (ptr.items.length : Int) < ptr.pos then 0
  else (ptr.items.length : Int) - ptr.pos

theorem ptrx_len_nonneg {α : Type} (ptr : Ptr α) : 0 ≤ ptrxLen ptr := by
  unfold ptrxLen
  by_cases hneg : ptr.pos < 0
  · simp [hneg]
  · by_cases hbig : (ptr.items.length : Int) < ptr.pos
    · simp [hneg, hbig]
    · simp [hneg, hbig]
      omega

theorem ptrx_len_negative {α : Type} (ptr : Ptr α) (h : ptr.pos < 0) :
    ptrxLen ptr = 0 := by
  unfold ptrxLen
  simp [h]

theorem ptrx_len_beyond {α : Type} (ptr : Ptr α)
    (h : (ptr.items.length : Int) < ptr.pos) :
    ptrxLen ptr = 0 := by
  unfold ptrxLen
  by_cases hneg : ptr.pos < 0
  · simp [hneg]
  · simp [hneg, h]

theorem ptrx_len_within {α : Type} (ptr : Ptr α)
    (h0 : ¬ ptr.pos < 0) (h1 : ¬ (ptr.items.length : Int) < ptr.pos) :
    ptrxLen ptr = (ptr.items.length : Int) - ptr.pos := by
  unfold ptrxLen
  simp [h0, h1]

theorem ptrx_len_examples :
    ptrxLen (⟨[1, 2, 3], 0⟩ : Ptr Nat) = 3 ∧
    ptrxLen (⟨[1, 2, 3], 2⟩ : Ptr Nat) = 1 ∧
    ptrxLen (⟨[1, 2, 3], 3⟩ : Ptr Nat) = 0 ∧
    ptrxLen (⟨[1, 2, 3], 4⟩ : Ptr Nat) = 0 ∧
    ptrxLen (⟨[1, 2, 3], -1⟩ : Ptr Nat) = 0 ∧
    ptrxLen (ptrxNull Nat) = 0 := by decide

def ptrxIsEmpty {α : Type} (ptr : Ptr α) : Bool :=
  decide (ptrxLen ptr = 0)

theorem ptrx_is_empty_iff {α : Type} (ptr : Ptr α) :
    ptrxIsEmpty ptr = true ↔ ptrxLen ptr = 0 := by
  unfold ptrxIsEmpty
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem ptrx_is_empty_examples :
    ptrxIsEmpty (⟨[1, 2, 3], 0⟩ : Ptr Nat) = false ∧
    ptrxIsEmpty (⟨[1, 2, 3], 2⟩ : Ptr Nat) = false ∧
    ptrxIsEmpty (⟨[1, 2, 3], 3⟩ : Ptr Nat) = true ∧
    ptrxIsEmpty (⟨[1, 2, 3], -1⟩ : Ptr Nat) = true ∧
    ptrxIsEmpty (ptrxNull Nat) = true := by decide

def ptrxIsAlignedTo {α : Type} (ptr : Ptr α) (align : Int) : Option Bool :=
  if align ≤ 0 then none
  else some (decide ((ptr.pos * 8).tmod align = 0))

def ptrxIsAligned {α : Type} (ptr : Ptr α) : Bool :=
  match ptrxIsAlignedTo ptr 8 with
  | some b => b
  | none => false

theorem ptrx_is_aligned_to_nonpos {α : Type} (ptr : Ptr α) (align : Int)
    (h : align ≤ 0) :
    ptrxIsAlignedTo ptr align = none := by
  unfold ptrxIsAlignedTo
  simp [h]

theorem ptrx_is_aligned_to_pos {α : Type} (ptr : Ptr α) (align : Int)
    (h : 0 < align) :
    ptrxIsAlignedTo ptr align =
      some (decide ((ptr.pos * 8).tmod align = 0)) := by
  unfold ptrxIsAlignedTo
  have hnot : ¬ align ≤ 0 := by omega
  simp [hnot]

theorem ptrx_is_aligned_always {α : Type} (ptr : Ptr α) :
    ptrxIsAligned ptr = true := by
  unfold ptrxIsAligned ptrxIsAlignedTo
  have hnot : ¬ (8 : Int) ≤ 0 := by omega
  simp only [hnot, if_false]
  have hdvd : (8 : Int) ∣ ptr.pos * 8 := ⟨ptr.pos, by rw [Int.mul_comm]⟩
  have hrem : (ptr.pos * 8).tmod 8 = 0 := Int.tmod_eq_zero_of_dvd hdvd
  simp [hrem]

theorem ptrx_is_aligned_to_examples :
    ptrxIsAlignedTo (⟨[1], 1⟩ : Ptr Nat) 8 = some true ∧
    ptrxIsAlignedTo (⟨[1], 1⟩ : Ptr Nat) 16 = some false ∧
    ptrxIsAlignedTo (⟨[1], 3⟩ : Ptr Nat) 3 = some true ∧
    ptrxIsAlignedTo (⟨[1], 1⟩ : Ptr Nat) 0 = none ∧
    ptrxIsAlignedTo (⟨[1], 1⟩ : Ptr Nat) (-8) = none := by decide

def ptrxNormalizeMod (value align : Int) : Int :=
  let rem := value.tmod align
  if rem < 0 then rem + align else rem

theorem ptrxNormalizeMod_nonneg (value align : Int) (h : 0 < align) :
    0 ≤ ptrxNormalizeMod value align := by
  unfold ptrxNormalizeMod
  by_cases hr : value.tmod align < 0
  · simp [hr]
    have := Int.lt_tmod_of_pos value h
    omega
  · simp [hr]; omega

theorem ptrxNormalizeMod_lt (value align : Int) (h : 0 < align) :
    ptrxNormalizeMod value align < align := by
  unfold ptrxNormalizeMod
  by_cases hr : value.tmod align < 0
  · simp [hr]; omega
  · simp [hr]
    exact Int.tmod_lt_of_pos value h

def ptrxAlignOffset {α : Type} (ptr : Ptr α) (align : Int) : Option Int :=
  if align ≤ 0 then none
  else
    let rem := ptrxNormalizeMod (ptr.pos * 8) align
    if rem = 0 then some 0 else some (align - rem)

theorem ptrx_align_offset_nonpos {α : Type} (ptr : Ptr α) (align : Int)
    (h : align ≤ 0) :
    ptrxAlignOffset ptr align = none := by
  unfold ptrxAlignOffset
  simp [h]

theorem ptrx_align_offset_pos_zero {α : Type} (ptr : Ptr α) (align : Int)
    (h : 0 < align) (hrem : ptrxNormalizeMod (ptr.pos * 8) align = 0) :
    ptrxAlignOffset ptr align = some 0 := by
  unfold ptrxAlignOffset
  have hnot : ¬ align ≤ 0 := by omega
  simp [hnot, hrem]

theorem ptrx_align_offset_pos_nonzero {α : Type} (ptr : Ptr α) (align : Int)
    (h : 0 < align) (hrem : ptrxNormalizeMod (ptr.pos * 8) align ≠ 0) :
    ptrxAlignOffset ptr align = some (align - ptrxNormalizeMod (ptr.pos * 8) align) := by
  unfold ptrxAlignOffset
  have hnot : ¬ align ≤ 0 := by omega
  simp [hnot, hrem]

theorem ptrx_align_offset_bounded {α : Type} (ptr : Ptr α) (align : Int)
    (h : 0 < align) :
    ∃ off, ptrxAlignOffset ptr align = some off ∧ 0 ≤ off ∧ off < align := by
  unfold ptrxAlignOffset
  have hnot : ¬ align ≤ 0 := by omega
  simp only [hnot, if_false]
  have hnn := ptrxNormalizeMod_nonneg (ptr.pos * 8) align h
  have hlt := ptrxNormalizeMod_lt (ptr.pos * 8) align h
  by_cases hz : ptrxNormalizeMod (ptr.pos * 8) align = 0
  · refine ⟨0, ?_, by omega, by omega⟩
    simp [hz]
  · refine ⟨align - ptrxNormalizeMod (ptr.pos * 8) align, ?_, by omega, by omega⟩
    simp [hz]

theorem ptrx_align_offset_examples :
    ptrxAlignOffset (⟨[1], 1⟩ : Ptr Nat) 8 = some 0 ∧
    ptrxAlignOffset (⟨[1], 1⟩ : Ptr Nat) 16 = some 8 ∧
    ptrxAlignOffset (⟨[1], 1⟩ : Ptr Nat) 3 = some 1 ∧
    ptrxAlignOffset (⟨[1], 1⟩ : Ptr Nat) 0 = none := by decide

/-- Fixed negative-position alignment: the remainder is normalized into
    `[0, align)` before computing the nonzero offset. -/
theorem ptrx_align_offset_negative_fixed :
    ptrxAlignOffset (⟨[1], -1⟩ : Ptr Nat) 16 = some 8 ∧
    ptrxAlignOffset (⟨[1], -2⟩ : Ptr Nat) 16 = some 0 ∧
    ptrxAlignOffset (⟨[1], -1⟩ : Ptr Nat) 8 = some 0 ∧
    ptrxAlignOffset (⟨[1], -1⟩ : Ptr Nat) 3 = some 2 := by decide

def ptrxCast {α : Type} (ptr : Ptr α) : Ptr α := ptr

def ptrxMapAddr {α : Type} (ptr : Ptr α) (address : Int) : Ptr α :=
  { ptr with pos := address }

def ptrxWithAddr {α : Type} (ptr : Ptr α) (address : Int) : Ptr α :=
  ptrxMapAddr ptr address

def ptrxExposeProvenance {α : Type} (ptr : Ptr α) : Int := ptr.pos

def ptrxWithExposedProvenance (α : Type) (address : Int) : Ptr α :=
  ptrxFromAddr α address

def ptrxWithoutProvenance (α : Type) (address : Int) : Ptr α :=
  ptrxFromAddr α address

theorem ptrx_cast_eq {α : Type} (ptr : Ptr α) : ptrxCast ptr = ptr := rfl

theorem ptrx_map_addr_fields {α : Type} (ptr : Ptr α) (address : Int) :
    (ptrxMapAddr ptr address).items = ptr.items ∧
    (ptrxMapAddr ptr address).pos = address := by
  simp [ptrxMapAddr]

theorem ptrx_with_addr_eq {α : Type} (ptr : Ptr α) (address : Int) :
    ptrxWithAddr ptr address = ptrxMapAddr ptr address := rfl

theorem ptrx_expose_provenance_eq {α : Type} (ptr : Ptr α) :
    ptrxExposeProvenance ptr = ptr.pos := rfl

theorem ptrx_from_addr_provenance_eq (α : Type) (address : Int) :
    ptrxWithExposedProvenance α address = ptrxFromAddr α address ∧
    ptrxWithoutProvenance α address = ptrxFromAddr α address := by
  constructor <;> rfl

theorem ptrx_map_addr_examples :
    ptrxMapAddr (⟨[1, 2], 0⟩ : Ptr Nat) 5 = ⟨[1, 2], 5⟩ ∧
    ptrxExposeProvenance (⟨[1, 2], 7⟩ : Ptr Nat) = 7 := by decide

def ptrxAsPtr {α : Type} (ptr : Ptr α) : Ptr α := ptr
def ptrxAsMutPtr {α : Type} (ptr : Ptr α) : Ptr α := ptr
def ptrxAsMut {α : Type} (ptr : Ptr α) : Ptr α := ptr

theorem ptrx_as_ptr_identities {α : Type} (ptr : Ptr α) :
    ptrxAsPtr ptr = ptr ∧ ptrxAsMutPtr ptr = ptr ∧ ptrxAsMut ptr = ptr := by
  constructor
  · rfl
  · constructor <;> rfl

def ptrxGetUnchecked {α : Type} (ptr : Ptr α) (index : Int) : Option α :=
  ptrxRead (ptrxOffset ptr index)

theorem ptrx_get_unchecked_eq {α : Type} (ptr : Ptr α) (index : Int) :
    ptrxGetUnchecked ptr index = ptrxRead (ptrxOffset ptr index) := rfl

theorem ptrx_get_unchecked_examples :
    ptrxGetUnchecked (⟨[10, 20, 30], 0⟩ : Ptr Nat) 2 = some 30 ∧
    ptrxGetUnchecked (⟨[10, 20, 30], 1⟩ : Ptr Nat) 1 = some 30 ∧
    ptrxGetUnchecked (⟨[10, 20, 30], 0⟩ : Ptr Nat) 3 = none ∧
    ptrxGetUnchecked (⟨[10, 20, 30], 0⟩ : Ptr Nat) (-1) = none := by decide

def ptrxSplitAtMut {α : Type} (ptr : Ptr α) (mid : Int) :
    Option (Ptr α × Ptr α) :=
  if mid < 0 ∨ (ptr.items.length : Int) < ptr.pos + mid then none
  else some ({ ptr with pos := ptr.pos }, { ptr with pos := ptr.pos + mid })

def ptrxSplitAtMutUnchecked {α : Type} (ptr : Ptr α) (mid : Int) :
    Ptr α × Ptr α :=
  ({ ptr with pos := ptr.pos }, { ptr with pos := ptr.pos + mid })

theorem ptrx_split_at_mut_negative {α : Type} (ptr : Ptr α) (mid : Int)
    (h : mid < 0) :
    ptrxSplitAtMut ptr mid = none := by
  unfold ptrxSplitAtMut
  have hcond : mid < 0 ∨ (ptr.items.length : Int) < ptr.pos + mid := Or.inl h
  simp [hcond]

theorem ptrx_split_at_mut_beyond {α : Type} (ptr : Ptr α) (mid : Int)
    (h : (ptr.items.length : Int) < ptr.pos + mid) :
    ptrxSplitAtMut ptr mid = none := by
  unfold ptrxSplitAtMut
  have hcond : mid < 0 ∨ (ptr.items.length : Int) < ptr.pos + mid := Or.inr h
  simp [hcond]

theorem ptrx_split_at_mut_valid {α : Type} (ptr : Ptr α) (mid : Int)
    (h : ¬ (mid < 0 ∨ (ptr.items.length : Int) < ptr.pos + mid)) :
    ptrxSplitAtMut ptr mid =
      some ({ ptr with pos := ptr.pos }, { ptr with pos := ptr.pos + mid }) := by
  unfold ptrxSplitAtMut
  simp [h]

theorem ptrx_split_at_mut_examples :
    ptrxSplitAtMut (⟨[1, 2, 3], 0⟩ : Ptr Nat) 1 =
      some (⟨[1, 2, 3], 0⟩, ⟨[1, 2, 3], 1⟩) ∧
    ptrxSplitAtMut (⟨[1, 2, 3], 0⟩ : Ptr Nat) 4 = none ∧
    ptrxSplitAtMut (⟨[1, 2, 3], 0⟩ : Ptr Nat) (-1) = none ∧
    ptrxSplitAtMutUnchecked (⟨[1, 2, 3], 0⟩ : Ptr Nat) 4 =
      (⟨[1, 2, 3], 0⟩, ⟨[1, 2, 3], 4⟩) := by decide

def ptrxToRawParts {α : Type} (ptr : Ptr α) : Ptr α × Int :=
  (ptr, ptrxLen ptr)

theorem ptrx_to_raw_parts_fields {α : Type} (ptr : Ptr α) :
    (ptrxToRawParts ptr).1 = ptr ∧ (ptrxToRawParts ptr).2 = ptrxLen ptr := by
  simp [ptrxToRawParts]

def ptrxNonNullNew {α : Type} (items : List α) (index : Int) :
    Option (NonNull α) :=
  if ptrxValid items index then some { items := items, pos := index } else none

def ptrxNonNullNewUnchecked {α : Type} (items : List α) (index : Int) :
    NonNull α :=
  { items := items, pos := index }

def ptrxNonNullDangling (α : Type) : NonNull α :=
  { items := [], pos := -1 }

def ptrxNonNullFromRef {α : Type} (items : List α) (index : Int) :
    Option (NonNull α) :=
  if ptrxValid items index then some { items := items, pos := index } else none

def ptrxNonNullFromMut {α : Type} (items : List α) (index : Int) :
    Option (NonNull α) :=
  ptrxNonNullFromRef items index

def ptrxNonNullFromRawParts {α : Type} (items : List α) (index : Int) :
    NonNull α :=
  { items := items, pos := index }

theorem ptrx_nonnull_new_some_iff {α : Type} (items : List α) (index : Int) :
    ptrxNonNullNew items index = some ⟨items, index⟩ ↔
      ptrxValid items index = true := by
  unfold ptrxNonNullNew
  by_cases h : ptrxValid items index = true
  · simp [h]
  · simp [h]

theorem ptrx_nonnull_new_none_iff {α : Type} (items : List α) (index : Int) :
    ptrxNonNullNew items index = none ↔ ptrxValid items index = false := by
  unfold ptrxNonNullNew
  by_cases h : ptrxValid items index = true
  · have hf : ptrxValid items index = false → False := by
      intro hh
      rw [h] at hh
      cases hh
    simp [h, hf]
  · have hf : ptrxValid items index = false := by
      cases hb : ptrxValid items index with
      | false => rfl
      | true => contradiction
    simp [h, hf]

theorem ptrx_nonnull_new_examples :
    ptrxNonNullNew [1, 2] 1 = some ⟨[1, 2], 1⟩ ∧
    ptrxNonNullNew [1, 2] 2 = none ∧
    ptrxNonNullNew ([] : List Nat) 0 = none := by decide

theorem ptrx_nonnull_unchecked_fields {α : Type} (items : List α) (index : Int) :
    (ptrxNonNullNewUnchecked items index).items = items ∧
    (ptrxNonNullNewUnchecked items index).pos = index ∧
    (ptrxNonNullFromRawParts items index).items = items ∧
    (ptrxNonNullFromRawParts items index).pos = index := by
  simp [ptrxNonNullNewUnchecked, ptrxNonNullFromRawParts]

theorem ptrx_nonnull_from_ref_eq_new {α : Type} (items : List α) (index : Int) :
    ptrxNonNullFromRef items index = ptrxNonNullNew items index := rfl

theorem ptrx_nonnull_from_mut_eq_ref {α : Type} (items : List α) (index : Int) :
    ptrxNonNullFromMut items index = ptrxNonNullFromRef items index := rfl

theorem ptrx_nonnull_dangling_fields (α : Type) :
    (ptrxNonNullDangling α).items = [] ∧
    (ptrxNonNullDangling α).pos = -1 := by
  simp [ptrxNonNullDangling]

def ptrxNonNullAsPtr {α : Type} (ptr : NonNull α) : Ptr α :=
  { items := ptr.items, pos := ptr.pos }

def ptrxNonNullAsMutPtr {α : Type} (ptr : NonNull α) : Ptr α :=
  { items := ptr.items, pos := ptr.pos }

def ptrxNonNullAsNonNullPtr {α : Type} (ptr : NonNull α) : NonNull α := ptr

theorem ptrx_nonnull_as_ptr_fields {α : Type} (ptr : NonNull α) :
    (ptrxNonNullAsPtr ptr).items = ptr.items ∧
    (ptrxNonNullAsPtr ptr).pos = ptr.pos ∧
    (ptrxNonNullAsMutPtr ptr).items = ptr.items ∧
    (ptrxNonNullAsMutPtr ptr).pos = ptr.pos ∧
    ptrxNonNullAsNonNullPtr ptr = ptr := by
  simp [ptrxNonNullAsPtr, ptrxNonNullAsMutPtr, ptrxNonNullAsNonNullPtr]

def ptrxNonNullAddr {α : Type} (ptr : NonNull α) : Int := ptr.pos

def ptrxNonNullRead {α : Type} (ptr : NonNull α) : Option α :=
  ptrxRead (ptrxNonNullAsPtr ptr)

def ptrxNonNullWriteItems {α : Type} (ptr : NonNull α) (value : α) :
    Option (List α) :=
  ptrxWriteItems (ptrxNonNullAsPtr ptr) value

def ptrxNonNullAsRef {α : Type} (ptr : NonNull α) : Option α :=
  ptrxNonNullRead ptr

def ptrxNonNullAsMut {α : Type} (ptr : NonNull α) : Option α :=
  ptrxNonNullRead ptr

def ptrxNonNullReplace {α : Type} (ptr : NonNull α) (value : α) :
    Option (α × List α) :=
  ptrxReplaceItems (ptrxNonNullAsPtr ptr) value

theorem ptrx_nonnull_addr_eq {α : Type} (ptr : NonNull α) :
    ptrxNonNullAddr ptr = ptr.pos := rfl

theorem ptrx_nonnull_read_eq_as_ref {α : Type} (ptr : NonNull α) :
    ptrxNonNullAsRef ptr = ptrxNonNullRead ptr ∧
    ptrxNonNullAsMut ptr = ptrxNonNullRead ptr := by
  constructor <;> rfl

theorem ptrx_nonnull_read_eq_ptr {α : Type} (ptr : NonNull α) :
    ptrxNonNullRead ptr = ptrxRead (ptrxNonNullAsPtr ptr) := rfl

theorem ptrx_nonnull_write_eq_ptr {α : Type} (ptr : NonNull α) (value : α) :
    ptrxNonNullWriteItems ptr value =
      ptrxWriteItems (ptrxNonNullAsPtr ptr) value := rfl

theorem ptrx_nonnull_replace_eq_ptr {α : Type} (ptr : NonNull α) (value : α) :
    ptrxNonNullReplace ptr value =
      ptrxReplaceItems (ptrxNonNullAsPtr ptr) value := rfl

def ptrxNonNullOffset {α : Type} (ptr : NonNull α) (count : Int) : NonNull α :=
  { ptr with pos := ptr.pos + count }

def ptrxNonNullAdd {α : Type} (ptr : NonNull α) (count : Int) : NonNull α :=
  ptrxNonNullOffset ptr count

def ptrxNonNullSub {α : Type} (ptr : NonNull α) (count : Int) : NonNull α :=
  ptrxNonNullOffset ptr (0 - count)

theorem ptrx_nonnull_offset_fields {α : Type} (ptr : NonNull α) (count : Int) :
    (ptrxNonNullOffset ptr count).items = ptr.items ∧
    (ptrxNonNullOffset ptr count).pos = ptr.pos + count := by
  simp [ptrxNonNullOffset]

theorem ptrx_nonnull_add_sub_eq_offset {α : Type} (ptr : NonNull α) (count : Int) :
    ptrxNonNullAdd ptr count = ptrxNonNullOffset ptr count ∧
    ptrxNonNullSub ptr count = ptrxNonNullOffset ptr (0 - count) := by
  constructor <;> rfl

def ptrxNonNullOffsetFrom {α : Type} [DecidableEq α]
    (origin ptr : NonNull α) : Option Int :=
  ptrxOffsetFrom (ptrxNonNullAsPtr origin) (ptrxNonNullAsPtr ptr)

def ptrxNonNullOffsetFromUnsigned {α : Type} [DecidableEq α]
    (origin ptr : NonNull α) : Option Int :=
  ptrxNonNullOffsetFrom origin ptr

theorem ptrx_nonnull_offset_from_same_items {α : Type} [DecidableEq α]
    (origin ptr : NonNull α) (h : origin.items = ptr.items) :
    ptrxNonNullOffsetFrom origin ptr = some (ptr.pos - origin.pos) := by
  unfold ptrxNonNullOffsetFrom ptrxNonNullAsPtr ptrxOffsetFrom
  simp [h]

theorem ptrx_nonnull_offset_from_unsigned_eq {α : Type} [DecidableEq α]
    (origin ptr : NonNull α) :
    ptrxNonNullOffsetFromUnsigned origin ptr =
      ptrxNonNullOffsetFrom origin ptr := rfl

def ptrxNonNullCast {α : Type} (ptr : NonNull α) : NonNull α := ptr

def ptrxNonNullMapAddr {α : Type} (ptr : NonNull α) (address : Int) : NonNull α :=
  { ptr with pos := address }

def ptrxNonNullWithAddr {α : Type} (ptr : NonNull α) (address : Int) : NonNull α :=
  ptrxNonNullMapAddr ptr address

def ptrxNonNullExposeProvenance {α : Type} (ptr : NonNull α) : Int := ptr.pos

def ptrxNonNullWithExposedProvenance (α : Type) (address : Int) : NonNull α :=
  { items := [], pos := address }

def ptrxNonNullWithoutProvenance (α : Type) (address : Int) : NonNull α :=
  ptrxNonNullWithExposedProvenance α address

theorem ptrx_nonnull_map_addr_fields {α : Type} (ptr : NonNull α) (address : Int) :
    (ptrxNonNullMapAddr ptr address).items = ptr.items ∧
    (ptrxNonNullMapAddr ptr address).pos = address := by
  simp [ptrxNonNullMapAddr]

theorem ptrx_nonnull_with_addr_eq {α : Type} (ptr : NonNull α) (address : Int) :
    ptrxNonNullWithAddr ptr address = ptrxNonNullMapAddr ptr address := rfl

theorem ptrx_nonnull_expose_eq {α : Type} (ptr : NonNull α) :
    ptrxNonNullExposeProvenance ptr = ptr.pos := rfl

theorem ptrx_nonnull_with_exposed_fields (α : Type) (address : Int) :
    (ptrxNonNullWithExposedProvenance α address).items = [] ∧
    (ptrxNonNullWithExposedProvenance α address).pos = address ∧
    ptrxNonNullWithoutProvenance α address =
      ptrxNonNullWithExposedProvenance α address := by
  constructor
  · rfl
  · constructor <;> rfl

def ptrxNonNullLen {α : Type} (ptr : NonNull α) : Int :=
  ptrxLen (ptrxNonNullAsPtr ptr)

def ptrxNonNullIsEmpty {α : Type} (ptr : NonNull α) : Bool :=
  decide (ptrxNonNullLen ptr = 0)

def ptrxNonNullIsAligned {α : Type} (ptr : NonNull α) : Bool :=
  ptrxIsAligned (ptrxNonNullAsPtr ptr)

def ptrxNonNullIsAlignedTo {α : Type} (ptr : NonNull α) (align : Int) : Option Bool :=
  ptrxIsAlignedTo (ptrxNonNullAsPtr ptr) align

def ptrxNonNullAlignOffset {α : Type} (ptr : NonNull α) (align : Int) : Option Int :=
  ptrxAlignOffset (ptrxNonNullAsPtr ptr) align

def ptrxNonNullSliceFromRawParts {α : Type} (ptr : NonNull α) : Ptr α :=
  { items := ptr.items, pos := ptr.pos }

theorem ptrx_nonnull_len_eq_ptr_len {α : Type} (ptr : NonNull α) :
    ptrxNonNullLen ptr = ptrxLen (ptrxNonNullAsPtr ptr) := rfl

theorem ptrx_nonnull_is_empty_eq {α : Type} (ptr : NonNull α) :
    ptrxNonNullIsEmpty ptr = ptrxIsEmpty (ptrxNonNullAsPtr ptr) := rfl

theorem ptrx_nonnull_is_aligned_eq {α : Type} (ptr : NonNull α) :
    ptrxNonNullIsAligned ptr = true := by
  unfold ptrxNonNullIsAligned
  exact ptrx_is_aligned_always _

theorem ptrx_nonnull_is_aligned_to_eq {α : Type} (ptr : NonNull α) (align : Int) :
    ptrxNonNullIsAlignedTo ptr align =
      ptrxIsAlignedTo (ptrxNonNullAsPtr ptr) align := rfl

theorem ptrx_nonnull_align_offset_eq {α : Type} (ptr : NonNull α) (align : Int) :
    ptrxNonNullAlignOffset ptr align =
      ptrxAlignOffset (ptrxNonNullAsPtr ptr) align := rfl

theorem ptrx_nonnull_slice_from_raw_parts_fields {α : Type} (ptr : NonNull α) :
    (ptrxNonNullSliceFromRawParts ptr).items = ptr.items ∧
    (ptrxNonNullSliceFromRawParts ptr).pos = ptr.pos := by
  simp [ptrxNonNullSliceFromRawParts]

/-- Drop-in-place guard: X values are garbage-collected, so `ptrx_drop_in_place`
    has no cleanup to run but still validates the pointee like the other checked
    dereference operations. `none` models the runtime failure branch. -/
def ptrxDropInPlace {α : Type} (ptr : Ptr α) : Option Unit :=
  if ptrxValid ptr.items ptr.pos then some () else none

theorem ptrx_drop_in_place_valid {α : Type} (ptr : Ptr α)
    (h : ptrxValid ptr.items ptr.pos = true) :
    ptrxDropInPlace ptr = some () := by
  unfold ptrxDropInPlace
  simp [h]

theorem ptrx_drop_in_place_invalid {α : Type} (ptr : Ptr α)
    (h : ptrxValid ptr.items ptr.pos = false) :
    ptrxDropInPlace ptr = none := by
  unfold ptrxDropInPlace
  simp [h]

theorem ptrx_drop_in_place_iff {α : Type} (ptr : Ptr α) :
    ptrxDropInPlace ptr = some () ↔ ptrxValid ptr.items ptr.pos = true := by
  unfold ptrxDropInPlace
  by_cases h : ptrxValid ptr.items ptr.pos = true
  · simp [h]
  · have hf : ptrxValid ptr.items ptr.pos = false := by
      cases hv : ptrxValid ptr.items ptr.pos <;> simp_all
    simp [hf]

theorem ptrx_drop_in_place_examples :
    ptrxDropInPlace (⟨[10, 20], 0⟩ : Ptr Nat) = some () ∧
    ptrxDropInPlace (⟨[10, 20], 1⟩ : Ptr Nat) = some () ∧
    ptrxDropInPlace (⟨[10, 20], 2⟩ : Ptr Nat) = none ∧
    ptrxDropInPlace (⟨[10, 20], -1⟩ : Ptr Nat) = none ∧
    ptrxDropInPlace (⟨[], 0⟩ : Ptr Nat) = none := by decide

theorem ptrx_drop_in_place_preserves_read {α : Type} (ptr : Ptr α)
    (h : ptrxValid ptr.items ptr.pos = true) :
    ptrxDropInPlace ptr = some () ∧ ptrxRead ptr = ptrxAsRef ptr :=
  ⟨ptrx_drop_in_place_valid ptr h, rfl⟩

def ptrxAsRefUnchecked {α : Type} (ptr : Ptr α) : Option α := ptrxRead ptr
def ptrxAsMutUnchecked {α : Type} (ptr : Ptr α) : Option α := ptrxRead ptr
def ptrxGetUncheckedMut {α : Type} (ptr : Ptr α) (index : Int) : Option α :=
  ptrxGetUnchecked ptr index

theorem ptrx_unchecked_getters_eq {α : Type} (ptr : Ptr α) (index : Int) :
    ptrxAsRefUnchecked ptr = ptrxRead ptr ∧
    ptrxAsMutUnchecked ptr = ptrxRead ptr ∧
    ptrxGetUncheckedMut ptr index = ptrxGetUnchecked ptr index := by
  simp [ptrxAsRefUnchecked, ptrxAsMutUnchecked, ptrxGetUncheckedMut]

theorem ptrx_unchecked_getters_examples :
    ptrxAsRefUnchecked (⟨[4, 5], 1⟩ : Ptr Nat) = some 5 ∧
    ptrxAsMutUnchecked (⟨[4, 5], 0⟩ : Ptr Nat) = some 4 ∧
    ptrxGetUncheckedMut (⟨[4, 5], 0⟩ : Ptr Nat) 1 = some 5 := by decide

theorem ptrx_write_items_length {α : Type} (ptr : Ptr α) (value : α)
    (out : List α) (h : ptrxWriteItems ptr value = some out) :
    out.length = ptr.items.length := by
  unfold ptrxWriteItems at h
  by_cases hv : ptrxValid ptr.items ptr.pos = true
  · simp only [hv, if_true, Option.some.injEq] at h
    subst h
    exact listSet_length ptr.items ptr.pos.toNat value
  · have hf : ptrxValid ptr.items ptr.pos = false := by
      cases hb : ptrxValid ptr.items ptr.pos <;> simp_all
    simp [hf] at h

/-- Fueled `ptrx_write_bytes` loop: write `value` at positions
    `pos + i` for `i = 0 .. fuel-1`. -/
def ptrxWriteBytesGo {α : Type} (basePos : Int) (value : α) :
    Nat → Nat → List α → Option (List α)
  | 0, _, items => some items
  | fuel + 1, i, items =>
      match ptrxWriteItems { items := items, pos := basePos + (i : Int) } value with
      | none => none
      | some items' => ptrxWriteBytesGo basePos value fuel (i + 1) items'

def ptrxWriteBytesModel {α : Type} (ptr : Ptr α) (value : α) (count : Int) :
    Option (List α) :=
  if count ≤ 0 then some ptr.items
  else ptrxWriteBytesGo ptr.pos value count.toNat 0 ptr.items

theorem ptrx_write_bytes_go_length {α : Type} (basePos : Int) (value : α) :
    ∀ (fuel i : Nat) (items out : List α),
      ptrxWriteBytesGo basePos value fuel i items = some out →
      out.length = items.length := by
  intro fuel
  induction fuel with
  | zero =>
      intro i items out h
      simp only [ptrxWriteBytesGo, Option.some.injEq] at h
      subst h
      rfl
  | succ fuel ih =>
      intro i items out h
      unfold ptrxWriteBytesGo at h
      cases hstep : ptrxWriteItems
          { items := items, pos := basePos + (i : Int) } value with
      | none => simp [hstep] at h
      | some items' =>
          simp only [hstep] at h
          have hlen := ptrx_write_items_length
            { items := items, pos := basePos + (i : Int) } value items' hstep
          exact (ih (i + 1) items' out h).trans hlen

theorem ptrx_write_bytes_nonpos {α : Type} (ptr : Ptr α) (value : α) (count : Int)
    (h : count ≤ 0) :
    ptrxWriteBytesModel ptr value count = some ptr.items := by
  unfold ptrxWriteBytesModel
  simp [h]

theorem ptrx_write_bytes_length {α : Type} (ptr : Ptr α) (value : α)
    (count : Int) (out : List α)
    (h : ptrxWriteBytesModel ptr value count = some out) :
    out.length = ptr.items.length := by
  unfold ptrxWriteBytesModel at h
  by_cases hc : count ≤ 0
  · simp only [hc, if_true, Option.some.injEq] at h
    subst h
    rfl
  · simp only [hc, if_false] at h
    exact ptrx_write_bytes_go_length ptr.pos value count.toNat 0 ptr.items out h

theorem ptrx_write_bytes_examples :
    ptrxWriteBytesModel (⟨[1, 2, 3], 0⟩ : Ptr Nat) 9 2 = some [9, 9, 3] ∧
    ptrxWriteBytesModel (⟨[1, 2, 3], 1⟩ : Ptr Nat) 9 2 = some [1, 9, 9] ∧
    ptrxWriteBytesModel (⟨[1, 2, 3], 2⟩ : Ptr Nat) 9 2 = none ∧
    ptrxWriteBytesModel (⟨[1, 2, 3], 0⟩ : Ptr Nat) 9 (-1) = some [1, 2, 3] := by decide

def ptrxReadRangeGo {α : Type} (ptr : Ptr α) :
    Nat → Nat → List α → Option (List α)
  | 0, _, acc => some acc
  | fuel + 1, i, acc =>
      match ptrxRead (ptrxOffset ptr (i : Int)) with
      | none => none
      | some v => ptrxReadRangeGo ptr fuel (i + 1) (acc ++ [v])

def ptrxWriteListGo {α : Type} (basePos : Int) :
    Nat → Nat → List α → List α → Option (List α)
  | 0, _, _, items => some items
  | fuel + 1, i, vals, items =>
      match vals with
      | [] => some items
      | v :: vs =>
          match ptrxWriteItems { items := items, pos := basePos + (i : Int) } v with
          | none => none
          | some items' => ptrxWriteListGo basePos fuel (i + 1) vs items'

/-- `ptrx_copy` snapshots `count` elements from `src` before writing them to
    `dest` (so overlapping ranges copy like `memmove`). -/
def ptrxCopyModel {α : Type} (dest src : Ptr α) (count : Int) :
    Option (List α) :=
  if count ≤ 0 then some dest.items
  else
    match ptrxReadRangeGo src count.toNat 0 [] with
    | none => none
    | some vals => ptrxWriteListGo dest.pos count.toNat 0 vals dest.items

theorem ptrx_copy_nonpos {α : Type} (dest src : Ptr α) (count : Int)
    (h : count ≤ 0) :
    ptrxCopyModel dest src count = some dest.items := by
  unfold ptrxCopyModel
  simp [h]

theorem ptrx_write_list_go_some_length {α : Type} (basePos : Int) :
    ∀ (fuel i : Nat) (vals items out : List α),
      ptrxWriteListGo basePos fuel i vals items = some out →
      out.length = items.length := by
  intro fuel
  induction fuel with
  | zero =>
      intro i vals items out h
      simp only [ptrxWriteListGo, Option.some.injEq] at h
      subst h
      rfl
  | succ fuel ih =>
      intro i vals items out h
      cases vals with
      | nil =>
          simp only [ptrxWriteListGo, Option.some.injEq] at h
          subst h
          rfl
      | cons v vs =>
          unfold ptrxWriteListGo at h
          cases hstep : ptrxWriteItems
              { items := items, pos := basePos + (i : Int) } v with
          | none => simp [hstep] at h
          | some items' =>
              simp only [hstep] at h
              have hlen := ptrx_write_items_length
                { items := items, pos := basePos + (i : Int) } v items' hstep
              exact (ih (i + 1) vs items' out h).trans hlen

theorem ptrx_copy_length {α : Type} (dest src : Ptr α) (count : Int)
    (out : List α) (h : ptrxCopyModel dest src count = some out) :
    out.length = dest.items.length := by
  unfold ptrxCopyModel at h
  by_cases hc : count ≤ 0
  · simp only [hc, if_true, Option.some.injEq] at h
    subst h
    rfl
  · simp only [hc, if_false] at h
    cases hread : ptrxReadRangeGo src count.toNat 0 [] with
    | none => simp [hread] at h
    | some vals =>
        simp only [hread] at h
        exact ptrx_write_list_go_some_length dest.pos count.toNat 0 vals dest.items out h

def ptrxCopyNonoverlapping {α : Type} (dest src : Ptr α) (count : Int) :
    Option (List α) := ptrxCopyModel dest src count
def ptrxCopyFrom {α : Type} (dest src : Ptr α) (count : Int) :
    Option (List α) := ptrxCopyModel dest src count
def ptrxCopyFromNonoverlapping {α : Type} (dest src : Ptr α) (count : Int) :
    Option (List α) := ptrxCopyModel dest src count
def ptrxCopyTo {α : Type} (src dest : Ptr α) (count : Int) :
    Option (List α) := ptrxCopyModel dest src count
def ptrxCopyToNonoverlapping {α : Type} (src dest : Ptr α) (count : Int) :
    Option (List α) := ptrxCopyModel dest src count

theorem ptrx_copy_aliases_delegate {α : Type} (dest src : Ptr α) (count : Int) :
    ptrxCopyNonoverlapping dest src count = ptrxCopyModel dest src count ∧
    ptrxCopyFrom dest src count = ptrxCopyModel dest src count ∧
    ptrxCopyFromNonoverlapping dest src count = ptrxCopyModel dest src count ∧
    ptrxCopyTo src dest count = ptrxCopyModel dest src count ∧
    ptrxCopyToNonoverlapping src dest count = ptrxCopyModel dest src count := by
  simp [ptrxCopyNonoverlapping, ptrxCopyFrom, ptrxCopyFromNonoverlapping,
    ptrxCopyTo, ptrxCopyToNonoverlapping]

theorem ptrx_copy_examples :
    ptrxCopyModel (⟨[0, 0, 0], 0⟩ : Ptr Nat) (⟨[7, 8, 9], 0⟩ : Ptr Nat) 3 =
      some [7, 8, 9] ∧
    ptrxCopyModel (⟨[1, 2, 3, 4], 2⟩ : Ptr Nat) (⟨[1, 2, 3, 4], 0⟩ : Ptr Nat) 2 =
      some [1, 2, 1, 2] ∧
    ptrxCopyModel (⟨[1, 2], 0⟩ : Ptr Nat) (⟨[9, 9], 0⟩ : Ptr Nat) 0 =
      some [1, 2] ∧
    ptrxCopyModel (⟨[1, 2], 0⟩ : Ptr Nat) (⟨[9, 9], 0⟩ : Ptr Nat) 3 = none := by
  decide

def ptrxNonNullDropInPlace {α : Type} (ptr : NonNull α) : Option Unit :=
  ptrxDropInPlace (ptrxNonNullAsPtr ptr)

theorem ptrx_nonnull_drop_in_place_iff {α : Type} (ptr : NonNull α) :
    ptrxNonNullDropInPlace ptr = some () ↔ ptrxValid ptr.items ptr.pos = true := by
  unfold ptrxNonNullDropInPlace ptrxNonNullAsPtr
  exact ptrx_drop_in_place_iff ⟨ptr.items, ptr.pos⟩

theorem ptrx_nonnull_drop_in_place_examples :
    ptrxNonNullDropInPlace (⟨[10, 20], 1⟩ : NonNull Nat) = some () ∧
    ptrxNonNullDropInPlace (⟨[10, 20], 2⟩ : NonNull Nat) = none ∧
    ptrxNonNullDropInPlace (⟨[], 0⟩ : NonNull Nat) = none := by decide

def ptrxNonNullWriteBytes {α : Type} (ptr : NonNull α) (value : α)
    (count : Int) : Option (List α) :=
  ptrxWriteBytesModel (ptrxNonNullAsPtr ptr) value count

theorem ptrx_nonnull_write_bytes_eq {α : Type} (ptr : NonNull α) (value : α)
    (count : Int) :
    ptrxNonNullWriteBytes ptr value count =
      ptrxWriteBytesModel (ptrxNonNullAsPtr ptr) value count := rfl

theorem ptrx_nonnull_write_bytes_examples :
    ptrxNonNullWriteBytes (⟨[1, 2], 0⟩ : NonNull Nat) 7 2 = some [7, 7] ∧
    ptrxNonNullWriteBytes (⟨[1, 2], 1⟩ : NonNull Nat) 7 2 = none := by decide

def ptrxNonNullGetUncheckedMut {α : Type} (ptr : NonNull α) : Option α :=
  ptrxNonNullRead ptr

theorem ptrx_nonnull_get_unchecked_mut_eq {α : Type} (ptr : NonNull α) :
    ptrxNonNullGetUncheckedMut ptr = ptrxNonNullRead ptr := rfl

theorem ptrx_nonnull_get_unchecked_mut_examples :
    ptrxNonNullGetUncheckedMut (⟨[10, 20], 1⟩ : NonNull Nat) = some 20 ∧
    ptrxNonNullGetUncheckedMut (⟨[10, 20], 2⟩ : NonNull Nat) = none := by decide

def ptrxNonNullCopyFrom {α : Type} (dest src : NonNull α) (count : Int) :
    Option (List α) :=
  ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count
def ptrxNonNullCopyFromNonoverlapping {α : Type} (dest src : NonNull α)
    (count : Int) : Option (List α) :=
  ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count
def ptrxNonNullCopyTo {α : Type} (src dest : NonNull α) (count : Int) :
    Option (List α) :=
  ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count
def ptrxNonNullCopyToNonoverlapping {α : Type} (src dest : NonNull α)
    (count : Int) : Option (List α) :=
  ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count

theorem ptrx_nonnull_copy_aliases_delegate {α : Type} (dest src : NonNull α)
    (count : Int) :
    ptrxNonNullCopyFrom dest src count =
      ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count ∧
    ptrxNonNullCopyFromNonoverlapping dest src count =
      ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count ∧
    ptrxNonNullCopyTo src dest count =
      ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count ∧
    ptrxNonNullCopyToNonoverlapping src dest count =
      ptrxCopyModel (ptrxNonNullAsPtr dest) (ptrxNonNullAsPtr src) count := by
  simp [ptrxNonNullCopyFrom, ptrxNonNullCopyFromNonoverlapping,
    ptrxNonNullCopyTo, ptrxNonNullCopyToNonoverlapping]

theorem ptrx_nonnull_copy_example :
    ptrxNonNullCopyFrom (⟨[0, 0], 0⟩ : NonNull Nat)
      (⟨[5, 6], 0⟩ : NonNull Nat) 2 = some [5, 6] := by decide


/-! ## `miscx.x` — miscellaneous identity, Option/Result, Step, error-kind and macro helpers -/

def miscxIdentity {α : Type} (value : α) : α := value
def miscxClone {α : Type} (value : α) : α := value
def miscxCloneFrom {α : Type} (_destination source : α) : α := source
def miscxBorrow {α : Type} (value : α) : α := value
def miscxBorrowMut {α : Type} (value : α) : α := value
def miscxFrom {α : Type} (value : α) : α := value
def miscxInto {α : Type} (value : α) : α := value
def miscxTryFrom {α : Type} (value : α) : α := value
def miscxTryInto {α : Type} (value : α) : α := value
def miscxDefaultValue : Int := 0

theorem miscx_identity_group {α : Type} (value : α) :
    miscxIdentity value = value ∧ miscxClone value = value ∧
    miscxBorrow value = value ∧ miscxBorrowMut value = value ∧
    miscxFrom value = value ∧ miscxInto value = value ∧
    miscxTryFrom value = value ∧ miscxTryInto value = value := by
  simp [miscxIdentity, miscxClone, miscxBorrow, miscxBorrowMut, miscxFrom,
    miscxInto, miscxTryFrom, miscxTryInto]

theorem miscx_clone_from_returns_source {α : Type} (destination source : α) :
    miscxCloneFrom destination source = source := rfl

theorem miscx_default_value : miscxDefaultValue = 0 := rfl

def miscxEq (a b : Int) : Bool := decide (a = b)
def miscxNe (a b : Int) : Bool := decide (a ≠ b)
def miscxLt (a b : Int) : Bool := decide (a < b)
def miscxLe (a b : Int) : Bool := decide (a ≤ b)
def miscxGt (a b : Int) : Bool := decide (a > b)
def miscxGe (a b : Int) : Bool := decide (a ≥ b)

theorem miscx_eq_iff (a b : Int) : miscxEq a b = true ↔ a = b := by
  unfold miscxEq; exact ⟨of_decide_eq_true, decide_eq_true⟩
theorem miscx_ne_iff (a b : Int) : miscxNe a b = true ↔ a ≠ b := by
  unfold miscxNe; exact ⟨of_decide_eq_true, decide_eq_true⟩
theorem miscx_lt_iff (a b : Int) : miscxLt a b = true ↔ a < b := by
  unfold miscxLt; exact ⟨of_decide_eq_true, decide_eq_true⟩
theorem miscx_le_iff (a b : Int) : miscxLe a b = true ↔ a ≤ b := by
  unfold miscxLe; exact ⟨of_decide_eq_true, decide_eq_true⟩
theorem miscx_gt_iff (a b : Int) : miscxGt a b = true ↔ a > b := by
  unfold miscxGt; exact ⟨of_decide_eq_true, decide_eq_true⟩
theorem miscx_ge_iff (a b : Int) : miscxGe a b = true ↔ a ≥ b := by
  unfold miscxGe; exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem miscx_comparison_examples :
    miscxEq 3 3 = true ∧ miscxNe 3 3 = false ∧ miscxLt 2 3 = true ∧
    miscxLe 3 3 = true ∧ miscxGt 3 2 = true ∧ miscxGe 2 3 = false := by decide

inductive MiscResult (α ε : Type) where
  | ok (value : α)
  | error (problem : ε)
  deriving DecidableEq

def miscxOptionExpect {α : Type} (value : Option α) (_message : List Char) : Option α :=
  value

theorem miscx_option_expect_some {α : Type} (v : α) (message : List Char) :
    miscxOptionExpect (some v) message = some v := rfl
theorem miscx_option_expect_none {α : Type} (message : List Char) :
    miscxOptionExpect (none : Option α) message = none := rfl
theorem miscx_option_expect_eq {α : Type} (value : Option α) (message : List Char) :
    miscxOptionExpect value message = value := rfl

def miscxOptionUnwrap {α : Type} (value : Option α) : Option α :=
  miscxOptionExpect value (docStr "called Option::unwrap on None")

def miscxOptionUnwrapUnchecked {α : Type} (value : Option α) : Option α :=
  miscxOptionUnwrap value

theorem miscx_option_unwrap_eq {α : Type} (value : Option α) :
    miscxOptionUnwrap value = value ∧
    miscxOptionUnwrapUnchecked value = value := by
  constructor <;> rfl

def miscxResultExpect {α ε : Type} (value : MiscResult α ε)
    (_message : List Char) : Option α :=
  match value with
  | .ok v => some v
  | .error _ => none

theorem miscx_result_expect_ok {α ε : Type} (v : α) (message : List Char) :
    miscxResultExpect (.ok v : MiscResult α ε) message = some v := rfl
theorem miscx_result_expect_error {α ε : Type} (e : ε) (message : List Char) :
    miscxResultExpect (.error e : MiscResult α ε) message = none := rfl

def miscxResultUnwrap {α ε : Type} (value : MiscResult α ε) : Option α :=
  miscxResultExpect value (docStr "called Result::unwrap on Err")
def miscxResultUnwrapUnchecked {α ε : Type} (value : MiscResult α ε) : Option α :=
  miscxResultUnwrap value

def miscxResultExpectErr {α ε : Type} (value : MiscResult α ε)
    (_message : List Char) : Option ε :=
  match value with
  | .ok _ => none
  | .error e => some e

theorem miscx_result_expect_err_ok {α ε : Type} (v : α) (message : List Char) :
    miscxResultExpectErr (.ok v : MiscResult α ε) message = none := rfl
theorem miscx_result_expect_err_error {α ε : Type} (e : ε) (message : List Char) :
    miscxResultExpectErr (.error e : MiscResult α ε) message = some e := rfl

def miscxResultUnwrapErr {α ε : Type} (value : MiscResult α ε) : Option ε :=
  miscxResultExpectErr value (docStr "called Result::unwrap_err on Ok")
def miscxResultUnwrapErrUnchecked {α ε : Type} (value : MiscResult α ε) : Option ε :=
  miscxResultUnwrapErr value

theorem miscx_result_unwrap_examples :
    miscxResultUnwrap (.ok 5 : MiscResult Nat Nat) = some 5 ∧
    miscxResultUnwrap (.error 9 : MiscResult Nat Nat) = none ∧
    miscxResultUnwrapErr (.ok 5 : MiscResult Nat Nat) = none ∧
    miscxResultUnwrapErr (.error 9 : MiscResult Nat Nat) = some 9 := by decide

def miscxOptionItems {α : Type} : Option α → List α
  | some v => [v]
  | none => []

theorem miscx_option_items_some {α : Type} (v : α) :
    miscxOptionItems (some v) = [v] := rfl
theorem miscx_option_items_none {α : Type} :
    miscxOptionItems (none : Option α) = [] := rfl

def miscxOptionFlattenItems {α : Type} : Option (Option α) → List α
  | some (some v) => [v]
  | _ => []

theorem miscx_option_flatten_items_some_some {α : Type} (v : α) :
    miscxOptionFlattenItems (some (some v)) = [v] := rfl
theorem miscx_option_flatten_items_some_none {α : Type} :
    miscxOptionFlattenItems (some (none : Option α)) = [] := rfl
theorem miscx_option_flatten_items_none {α : Type} :
    miscxOptionFlattenItems (none : Option (Option α)) = [] := rfl

structure OptionIntoIter (α : Type) where
  items : List α
  index : List Int
  deriving DecidableEq

structure OptionIter (α : Type) where
  items : List α
  deriving DecidableEq

structure OptionIterMut (α : Type) where
  items : List α
  deriving DecidableEq

structure OptionFlatten (α : Type) where
  items : List α
  deriving DecidableEq

structure ResultIntoIter (α : Type) where
  items : List α
  index : List Int
  deriving DecidableEq

structure ResultIter (α : Type) where
  items : List α
  deriving DecidableEq

structure ResultIterMut (α : Type) where
  items : List α
  deriving DecidableEq

def miscxOptionIntoIter {α : Type} (value : Option α) : OptionIntoIter α :=
  { items := miscxOptionItems value, index := [0] }

def miscxOptionIter {α : Type} (value : Option α) : OptionIter α :=
  { items := miscxOptionItems value }

def miscxOptionIterMut {α : Type} (value : Option α) : OptionIterMut α :=
  { items := miscxOptionItems value }

def miscxOptionFlatten {α : Type} (value : Option (Option α)) : OptionFlatten α :=
  { items := miscxOptionFlattenItems value }

def miscxResultItems {α ε : Type} : MiscResult α ε → List α
  | .ok v => [v]
  | .error _ => []

def miscxResultIntoIter {α ε : Type} (value : MiscResult α ε) : ResultIntoIter α :=
  { items := miscxResultItems value, index := [0] }

def miscxResultIter {α ε : Type} (value : MiscResult α ε) : ResultIter α :=
  { items := miscxResultItems value }

def miscxResultIterMut {α ε : Type} (value : MiscResult α ε) : ResultIterMut α :=
  { items := miscxResultItems value }

theorem miscx_option_iterators_items {α : Type} (value : Option α) :
    (miscxOptionIntoIter value).items = miscxOptionItems value ∧
    (miscxOptionIntoIter value).index = [0] ∧
    (miscxOptionIter value).items = miscxOptionItems value ∧
    (miscxOptionIterMut value).items = miscxOptionItems value := by
  simp [miscxOptionIntoIter, miscxOptionIter, miscxOptionIterMut]

theorem miscx_option_iterators_some {α : Type} (v : α) :
    (miscxOptionIntoIter (some v)).items = [v] ∧
    (miscxOptionIter (some v)).items = [v] ∧
    (miscxOptionIterMut (some v)).items = [v] ∧
    (miscxOptionIntoIter (none : Option α)).items = [] := by
  simp [miscxOptionIntoIter, miscxOptionIter, miscxOptionIterMut, miscxOptionItems]

theorem miscx_result_iterators_items {α ε : Type} (value : MiscResult α ε) :
    (miscxResultIntoIter value).items = miscxResultItems value ∧
    (miscxResultIntoIter value).index = [0] ∧
    (miscxResultIter value).items = miscxResultItems value ∧
    (miscxResultIterMut value).items = miscxResultItems value := by
  simp [miscxResultIntoIter, miscxResultIter, miscxResultIterMut]

theorem miscx_result_iterators_examples :
    (miscxResultIntoIter (.ok 7 : MiscResult Nat Nat)).items = [7] ∧
    (miscxResultIter (.error 3 : MiscResult Nat Nat)).items = [] ∧
    (miscxOptionFlatten (some (some 4))).items = [4] ∧
    (miscxOptionFlatten (some (none : Option Nat))).items = [] := by decide

def miscxAnyTypeId {α : Type} (_value : α) : TypeId :=
  intr3xTypeId (docStr "x-value")

theorem miscx_any_type_id_fields {α : Type} (value : α) :
    (miscxAnyTypeId value).typeName = docStr "x-value" ∧
    (miscxAnyTypeId value).typeSize = 8 ∧
    (miscxAnyTypeId value).signedType = false ∧
    (miscxAnyTypeId value).fieldNames = [] ∧
    (miscxAnyTypeId value).variantNames = [] := by
  simp [miscxAnyTypeId, intr3xTypeId, intr3xTypeIdOf]

def miscxAnyIs {α : Type} (_value : α) (typeName : List Char) : Bool :=
  decide (typeName = docStr "x-value")

theorem miscx_any_is_iff {α : Type} (value : α) (typeName : List Char) :
    miscxAnyIs value typeName = true ↔ typeName = docStr "x-value" := by
  unfold miscxAnyIs
  exact ⟨of_decide_eq_true, decide_eq_true⟩

def miscxAnyDowncastRef {α : Type} (value : α) (typeName : List Char) : Option α :=
  if typeName = docStr "x-value" then some value else none

theorem miscx_any_downcast_ref_iff {α : Type} (value : α) (typeName : List Char) :
    miscxAnyDowncastRef value typeName = some value ↔
      typeName = docStr "x-value" := by
  unfold miscxAnyDowncastRef
  by_cases h : typeName = docStr "x-value"
  · simp [h]
  · simp [h]

def miscxAnyDowncastMut {α : Type} (value : α) (typeName : List Char) : Option α :=
  miscxAnyDowncastRef value typeName

def miscxAnyDowncast {α : Type} (value : α) (typeName : List Char) :
    MiscResult α α :=
  match miscxAnyDowncastRef value typeName with
  | some v => .ok v
  | none => .error value

theorem miscx_any_downcast_ok {α : Type} (value : α) (h : docStr "x-value" = docStr "x-value") :
    miscxAnyDowncast value (docStr "x-value") = .ok value := by
  unfold miscxAnyDowncast miscxAnyDowncastRef
  simp

theorem miscx_any_downcast_error {α : Type} (value : α) (typeName : List Char)
    (h : typeName ≠ docStr "x-value") :
    miscxAnyDowncast value typeName = .error value := by
  unfold miscxAnyDowncast miscxAnyDowncastRef
  simp [h]

def miscxAnyDowncastUnchecked {α : Type} (value : α) (_typeName : List Char) : α :=
  value

def miscxTryAsDyn {α : Type} (value : α) : Option α := some value

def miscxTryAsDynMut {α : Type} (value : α) : Option α := some value

theorem miscx_any_helpers_examples :
    miscxAnyIs (7 : Nat) (docStr "x-value") = true ∧
    miscxAnyIs (7 : Nat) (docStr "other") = false ∧
    miscxAnyDowncastRef (7 : Nat) (docStr "x-value") = some 7 ∧
    miscxAnyDowncastRef (7 : Nat) (docStr "other") = none ∧
    miscxAnyDowncastMut (7 : Nat) (docStr "x-value") = some 7 ∧
    miscxTryAsDyn (7 : Nat) = some 7 ∧
    miscxTryAsDynMut (7 : Nat) = some 7 ∧
    miscxAnyDowncastUnchecked (7 : Nat) (docStr "other") = 7 := by decide

def miscxStepForward (value count : Int) : Int := value + count
def miscxStepForwardUnchecked (value count : Int) : Int := value + count
def miscxStepBackward (value count : Int) : Int := value - count
def miscxStepBackwardUnchecked (value count : Int) : Int := value - count

theorem miscx_step_forward_eq (value count : Int) :
    miscxStepForward value count = value + count ∧
    miscxStepForwardUnchecked value count = value + count := by
  constructor <;> rfl

theorem miscx_step_backward_eq (value count : Int) :
    miscxStepBackward value count = value - count ∧
    miscxStepBackwardUnchecked value count = value - count := by
  constructor <;> rfl

def miscxCheckedAdd (a b : Int) : Option Int :=
  let r := a + b
  if LIMITS_INTEGER_MIN ≤ r ∧ r ≤ LIMITS_INTEGER_MAX then some r else none

def miscxCheckedSub (a b : Int) : Option Int :=
  let r := a - b
  if LIMITS_INTEGER_MIN ≤ r ∧ r ≤ LIMITS_INTEGER_MAX then some r else none

def miscxStepForwardChecked (value count : Int) : Option Int :=
  miscxCheckedAdd value count

def miscxStepBackwardChecked (value count : Int) : Option Int :=
  miscxCheckedSub value count

theorem miscx_checked_add_in_range (a b : Int)
    (h : LIMITS_INTEGER_MIN ≤ a + b ∧ a + b ≤ LIMITS_INTEGER_MAX) :
    miscxCheckedAdd a b = some (a + b) := by
  unfold miscxCheckedAdd
  simp [h]

theorem miscx_checked_add_overflow (a b : Int)
    (h : ¬ (LIMITS_INTEGER_MIN ≤ a + b ∧ a + b ≤ LIMITS_INTEGER_MAX)) :
    miscxCheckedAdd a b = none := by
  unfold miscxCheckedAdd
  simp [h]

theorem miscx_checked_sub_in_range (a b : Int)
    (h : LIMITS_INTEGER_MIN ≤ a - b ∧ a - b ≤ LIMITS_INTEGER_MAX) :
    miscxCheckedSub a b = some (a - b) := by
  unfold miscxCheckedSub
  simp [h]

theorem miscx_checked_arithmetic_examples :
    miscxStepForwardChecked 2 3 = some 5 ∧
    miscxStepForwardChecked LIMITS_INTEGER_MAX 1 = none ∧
    miscxStepBackwardChecked 5 3 = some 2 ∧
    miscxStepBackwardChecked LIMITS_INTEGER_MIN 1 = none := by decide

def miscxStepForwardOverflowing (value count : Int) : Int × Bool :=
  let r := value + count
  if r > LIMITS_INTEGER_MAX ∨ r < LIMITS_INTEGER_MIN then (r, true) else (r, false)

def miscxStepBackwardOverflowing (value count : Int) : Int × Bool :=
  let r := value - count
  if r > LIMITS_INTEGER_MAX ∨ r < LIMITS_INTEGER_MIN then (r, true) else (r, false)

theorem miscx_overflowing_in_range (value count : Int)
    (h : LIMITS_INTEGER_MIN ≤ value + count ∧ value + count ≤ LIMITS_INTEGER_MAX) :
    miscxStepForwardOverflowing value count = (value + count, false) := by
  unfold miscxStepForwardOverflowing
  have hnot : ¬ (value + count > LIMITS_INTEGER_MAX ∨
      value + count < LIMITS_INTEGER_MIN) := by omega
  simp [hnot]

def miscxStepStepsBetween (start end_ : Int) : Int × Bool :=
  if start ≤ end_ then (end_ - start, false) else (0, true)

theorem miscx_steps_between_forward (start end_ : Int) (h : start ≤ end_) :
    miscxStepStepsBetween start end_ = (end_ - start, false) := by
  unfold miscxStepStepsBetween
  simp [h]

theorem miscx_steps_between_backward (start end_ : Int) (h : end_ < start) :
    miscxStepStepsBetween start end_ = (0, true) := by
  unfold miscxStepStepsBetween
  have hnot : ¬ start ≤ end_ := by omega
  simp [hnot]

theorem miscx_step_examples :
    miscxStepForward 4 3 = 7 ∧ miscxStepBackward 4 3 = 1 ∧
    miscxStepStepsBetween 2 5 = (3, false) ∧
    miscxStepStepsBetween 5 2 = (0, true) ∧
    miscxStepStepsBetween 2 2 = (0, false) := by decide

def miscxPeekablePeekMut {α : Type} (items : List α) : Option α :=
  match items.reverse with
  | [] => none
  | x :: _ => some x

theorem miscx_peekable_peek_mut_nil {α : Type} :
    miscxPeekablePeekMut ([] : List α) = none := by
  simp [miscxPeekablePeekMut]

theorem miscx_peekable_peek_mut_append {α : Type} (pre : List α) (x : α) :
    miscxPeekablePeekMut (pre ++ [x]) = some x := by
  unfold miscxPeekablePeekMut
  simp

theorem miscx_peekable_peek_mut_examples :
    miscxPeekablePeekMut [1, 2, 3] = some 3 ∧
    miscxPeekablePeekMut [9] = some 9 ∧
    miscxPeekablePeekMut ([] : List Int) = none := by decide

def miscxRevIntoInner {α : Type} (items : List α) : List α := items.reverse

theorem miscx_rev_into_inner_reverse {α : Type} (items : List α) :
    miscxRevIntoInner (miscxRevIntoInner items) = items := by
  unfold miscxRevIntoInner
  simp

theorem miscx_rev_into_inner_length {α : Type} (items : List α) :
    (miscxRevIntoInner items).length = items.length := by
  unfold miscxRevIntoInner
  simp

theorem miscx_rev_into_inner_examples :
    miscxRevIntoInner [1, 2, 3] = [3, 2, 1] ∧
    miscxRevIntoInner ([] : List Int) = [] := by decide

def miscxFromCoroutine {α : Type} (action : Unit → α) : List α := [action ()]

theorem miscx_from_coroutine_single {α : Type} (action : Unit → α) :
    miscxFromCoroutine action = [action ()] := rfl

def miscxSumIntegers : List Int → Int
  | [] => 0
  | x :: xs => x + miscxSumIntegers xs

theorem miscx_sum_integers_nil : miscxSumIntegers [] = 0 := rfl
theorem miscx_sum_integers_cons (x : Int) (xs : List Int) :
    miscxSumIntegers (x :: xs) = x + miscxSumIntegers xs := rfl

theorem miscx_sum_integers_append (xs ys : List Int) :
    miscxSumIntegers (xs ++ ys) = miscxSumIntegers xs + miscxSumIntegers ys := by
  induction xs with
  | nil => simp [miscxSumIntegers]
  | cons x xs ih =>
      simp [miscxSumIntegers, ih]
      omega

theorem miscx_sum_integers_examples :
    miscxSumIntegers [1, 2, 3] = 6 ∧ miscxSumIntegers [] = 0 := by decide

inductive Locality where
  | l1 | l2 | l3
  deriving DecidableEq

def miscxLocalityL1 : Locality := .l1
def miscxLocalityL2 : Locality := .l2
def miscxLocalityL3 : Locality := .l3

theorem miscx_locality_constants :
    miscxLocalityL1 = Locality.l1 ∧ miscxLocalityL2 = Locality.l2 ∧
    miscxLocalityL3 = Locality.l3 ∧
    Locality.l1 ≠ Locality.l2 ∧ Locality.l2 ≠ Locality.l3 ∧
    Locality.l1 ≠ Locality.l3 := by decide

structure NonZeroValue where
  nzValue : Int
  deriving DecidableEq

def miscxNonZeroNew (value : Int) : Option NonZeroValue :=
  if value = 0 then none else some { nzValue := value }

def miscxNonZeroGet (value : NonZeroValue) : Int := value.nzValue
def miscxNonZeroCastSigned (value : NonZeroValue) : Int := value.nzValue
def miscxNonZeroCastUnsigned (value : NonZeroValue) : Int := value.nzValue

theorem miscx_nonzero_new_zero : miscxNonZeroNew 0 = none := by
  simp [miscxNonZeroNew]

theorem miscx_nonzero_new_nonzero (value : Int) (h : value ≠ 0) :
    miscxNonZeroNew value = some { nzValue := value } := by
  unfold miscxNonZeroNew
  simp [h]

theorem miscx_nonzero_new_iff (value : Int) :
    miscxNonZeroNew value = some { nzValue := value } ↔ value ≠ 0 := by
  unfold miscxNonZeroNew
  by_cases h : value = 0
  · simp [h]
  · simp [h]

theorem miscx_nonzero_get_roundtrip (value : Int) (h : value ≠ 0) :
    miscxNonZeroGet { nzValue := value } = value ∧
    miscxNonZeroCastSigned { nzValue := value } = value ∧
    miscxNonZeroCastUnsigned { nzValue := value } = value := by
  simp [miscxNonZeroGet, miscxNonZeroCastSigned, miscxNonZeroCastUnsigned]

theorem miscx_nonzero_examples :
    miscxNonZeroNew 5 = some ⟨5⟩ ∧ miscxNonZeroNew 0 = none ∧
    miscxNonZeroGet ⟨-3⟩ = -3 := by
  decide

inductive IntErrorKindValue where
  | empty
  | invalidDigit
  | negOverflow
  | notAPowerOfTwo
  | posOverflow
  | zero
  deriving DecidableEq

structure ParseIntError where
  kindValue : Int
  deriving DecidableEq

structure TryFromIntError where
  kindValue : Int
  deriving DecidableEq

def miscxIntErrorKindEmpty : IntErrorKindValue := .empty
def miscxIntErrorKindInvalidDigit : IntErrorKindValue := .invalidDigit
def miscxIntErrorKindNegOverflow : IntErrorKindValue := .negOverflow
def miscxIntErrorKindNotAPowerOfTwo : IntErrorKindValue := .notAPowerOfTwo
def miscxIntErrorKindPosOverflow : IntErrorKindValue := .posOverflow
def miscxIntErrorKindZero : IntErrorKindValue := .zero

theorem miscx_int_error_kind_constructors :
    miscxIntErrorKindEmpty = .empty ∧
    miscxIntErrorKindInvalidDigit = .invalidDigit ∧
    miscxIntErrorKindNegOverflow = .negOverflow ∧
    miscxIntErrorKindNotAPowerOfTwo = .notAPowerOfTwo ∧
    miscxIntErrorKindPosOverflow = .posOverflow ∧
    miscxIntErrorKindZero = .zero := by
  simp [miscxIntErrorKindEmpty, miscxIntErrorKindInvalidDigit,
    miscxIntErrorKindNegOverflow, miscxIntErrorKindNotAPowerOfTwo,
    miscxIntErrorKindPosOverflow, miscxIntErrorKindZero]

def miscxParseIntErrorKind (error : ParseIntError) : IntErrorKindValue :=
  if error.kindValue = 0 then .empty
  else if error.kindValue = 1 then .invalidDigit
  else if error.kindValue = 2 then .posOverflow
  else if error.kindValue = 3 then .negOverflow
  else if error.kindValue = 4 then .zero
  else .notAPowerOfTwo

def miscxTryFromIntErrorKind (error : TryFromIntError) : IntErrorKindValue :=
  if error.kindValue = 0 then .posOverflow else .negOverflow

theorem miscx_parse_int_error_kind_examples :
    miscxParseIntErrorKind ⟨0⟩ = .empty ∧
    miscxParseIntErrorKind ⟨1⟩ = .invalidDigit ∧
    miscxParseIntErrorKind ⟨2⟩ = .posOverflow ∧
    miscxParseIntErrorKind ⟨3⟩ = .negOverflow ∧
    miscxParseIntErrorKind ⟨4⟩ = .zero ∧
    miscxParseIntErrorKind ⟨5⟩ = .notAPowerOfTwo ∧
    miscxParseIntErrorKind ⟨-1⟩ = .notAPowerOfTwo := by decide

theorem miscx_try_from_int_error_kind_examples :
    miscxTryFromIntErrorKind ⟨0⟩ = .posOverflow ∧
    miscxTryFromIntErrorKind ⟨1⟩ = .negOverflow ∧
    miscxTryFromIntErrorKind ⟨-7⟩ = .negOverflow := by decide

structure SystemRng where
  marker : Int
  deriving DecidableEq

def miscxSystemRngNew : SystemRng := { marker := 0 }

theorem miscx_system_rng_new_marker : miscxSystemRngNew.marker = 0 := rfl

structure RangePattern where
  patternMin : Int
  patternMax : Int
  deriving DecidableEq

def miscxRangePatternNew (minimum maximum : Int) : RangePattern :=
  { patternMin := minimum, patternMax := maximum }

def miscxRangePatternMax : Int := 9223372036854775807
def miscxRangePatternMin : Int := -9223372036854775807 - 1
def miscxRangePatternSubOne (value : Int) : Int := value - 1

theorem miscx_range_pattern_new_fields (minimum maximum : Int) :
    (miscxRangePatternNew minimum maximum).patternMin = minimum ∧
    (miscxRangePatternNew minimum maximum).patternMax = maximum := by
  simp [miscxRangePatternNew]

theorem miscx_range_pattern_bounds :
    miscxRangePatternMax = LIMITS_INTEGER_MAX ∧
    miscxRangePatternMin = LIMITS_INTEGER_MIN ∧
    miscxRangePatternSubOne 0 = -1 ∧
    miscxRangePatternSubOne LIMITS_INTEGER_MIN + 1 = LIMITS_INTEGER_MIN := by decide

def miscxFormatArgs (text : List Char) : List Char := text
def miscxFormat (text : List Char) : List Char := text
def miscxConstFormatArgs (text : List Char) : List Char := text

theorem miscx_format_identities (text : List Char) :
    miscxFormatArgs text = text ∧ miscxFormat text = text ∧
    miscxConstFormatArgs text = text := by
  simp [miscxFormatArgs, miscxFormat, miscxConstFormatArgs]

def miscxConcatParts : List (List Char) → List Char
  | [] => []
  | part :: rest => part ++ miscxConcatParts rest

theorem miscx_concat_parts_nil : miscxConcatParts [] = [] := rfl
theorem miscx_concat_parts_cons (part : List Char) (rest : List (List Char)) :
    miscxConcatParts (part :: rest) = part ++ miscxConcatParts rest := rfl

theorem miscx_concat_parts_single (part : List Char) :
    miscxConcatParts [part] = part := by
  simp [miscxConcatParts]

theorem miscx_concat_parts_examples :
    miscxConcatParts [docStr "ab", docStr "cd", []] = docStr "abcd" ∧
    miscxConcatParts ([] : List (List Char)) = [] := by decide

def miscxFile : List Char := docStr "<source>"
def miscxLine : Int := 0
def miscxColumn : Int := 0
def miscxModulePath : List Char := docStr "x"
def miscxStringify {α : Type} (_value : α) : List Char := docStr "<value>"

theorem miscx_location_placeholders :
    miscxFile = docStr "<source>" ∧ miscxLine = 0 ∧ miscxColumn = 0 ∧
    miscxModulePath = docStr "x" ∧ miscxStringify (7 : Nat) = docStr "<value>" := by
  simp [miscxFile, miscxLine, miscxColumn, miscxModulePath, miscxStringify]

def miscxMatches {α : Type} (value : α) (predicate : α → Bool) : Bool :=
  predicate value

theorem miscx_matches_eq {α : Type} (value : α) (predicate : α → Bool) :
    miscxMatches value predicate = predicate value := rfl

def miscxAssertMatches {α : Type} (value : α) (predicate : α → Bool) : Option α :=
  if predicate value then some value else none

theorem miscx_assert_matches_true {α : Type} (value : α) (predicate : α → Bool)
    (h : predicate value = true) :
    miscxAssertMatches value predicate = some value := by
  unfold miscxAssertMatches
  simp [h]

theorem miscx_assert_matches_false {α : Type} (value : α) (predicate : α → Bool)
    (h : predicate value = false) :
    miscxAssertMatches value predicate = none := by
  unfold miscxAssertMatches
  simp [h]

def miscxTypeAscribe {α : Type} (value : α) : α := value
def miscxTryValue {α : Type} (value : α) : α := value
def miscxThreadLocal {α : Type} (value : α) : α := value
def miscxDirectConstArg {α : Type} (value : α) : α := value
def miscxCompilerCopy {α : Type} (value : α) : α := value
def miscxCompilerMove {α : Type} (value : α) : α := value
def miscxWrapBinder {α : Type} (value : α) : α := value
def miscxUnwrapBinder {α : Type} (value : α) : α := value

theorem miscx_more_identities {α : Type} (value : α) :
    miscxTypeAscribe value = value ∧ miscxTryValue value = value ∧
    miscxThreadLocal value = value ∧ miscxDirectConstArg value = value ∧
    miscxCompilerCopy value = value ∧ miscxCompilerMove value = value ∧
    miscxWrapBinder value = value ∧ miscxUnwrapBinder value = value := by
  simp [miscxTypeAscribe, miscxTryValue, miscxThreadLocal, miscxDirectConstArg,
    miscxCompilerCopy, miscxCompilerMove, miscxWrapBinder, miscxUnwrapBinder]

def miscxTodo : Option Unit := panicxTrap (docStr "not yet implemented")
def miscxUnimplemented : Option Unit := panicxTrap (docStr "not implemented")
def miscxUnreachable : Option Unit :=
  panicxTrap (docStr "entered unreachable code")
def miscxCompileError (message : List Char) : Option Unit := panicxTrap message

theorem miscx_macro_traps :
    miscxTodo = none ∧ miscxUnimplemented = none ∧
    miscxUnreachable = none ∧ miscxCompileError (docStr "x") = none := by
  simp [miscxTodo, miscxUnimplemented, miscxUnreachable, miscxCompileError,
    panicxTrap]

def miscxCfg : Bool := true

theorem miscx_cfg_true : miscxCfg = true := rfl

def miscxCfgSelect {α : Type} (condition : Bool)
    (first second : Unit → α) : α :=
  if condition then first () else second ()

theorem miscx_cfg_select_true {α : Type} (first second : Unit → α) :
    miscxCfgSelect true first second = first () := rfl
theorem miscx_cfg_select_false {α : Type} (first second : Unit → α) :
    miscxCfgSelect false first second = second () := rfl

def miscxLogSyntax (value : Bool) : Bool := value
def miscxTraceMacros (value : Bool) : Bool := value

theorem miscx_log_trace_identity (value : Bool) :
    miscxLogSyntax value = value ∧ miscxTraceMacros value = value := by
  simp [miscxLogSyntax, miscxTraceMacros]

def miscxViewType : List Char := docStr "x-value"
def miscxPatternType : List Char := docStr "x-pattern"

theorem miscx_view_pattern_types :
    miscxViewType = docStr "x-value" ∧
    miscxPatternType = docStr "x-pattern" := by
  simp [miscxViewType, miscxPatternType]

def miscxPointerMask (value mask : Int) : Int :=
  (BitVec.ofInt 64 value &&& BitVec.ofInt 64 mask).toInt

theorem miscx_pointer_mask_examples :
    miscxPointerMask 0x0F 0x03 = 3 ∧
    miscxPointerMask 5 (-1) = 5 ∧
    miscxPointerMask 8 7 = 0 := by decide

def miscxAssertUnsafePrecondition (condition : Bool) (_message : List Char) :
    Option Unit :=
  if condition then some () else none

theorem miscx_assert_unsafe_precondition_true (message : List Char) :
    miscxAssertUnsafePrecondition true message = some () := rfl
theorem miscx_assert_unsafe_precondition_false (message : List Char) :
    miscxAssertUnsafePrecondition false message = none := rfl


/-! ## `testing.x` — assertion outcome models -/

inductive TestOutcome where
  | ok
  | fail (message : List Char)
  deriving DecidableEq

theorem testOutcome_fail_ne_ok (message : List Char) :
    TestOutcome.fail message ≠ TestOutcome.ok := by
  intro h
  cases h

theorem testOutcome_ok_ne_fail (message : List Char) :
    TestOutcome.ok ≠ TestOutcome.fail message := by
  intro h
  cases h

def testingFail (message : List Char) : TestOutcome := TestOutcome.fail message

theorem testing_fail_is_fail (message : List Char) :
    testingFail message = TestOutcome.fail message := rfl

def testingFailureDetail (base message : List Char) : List Char :=
  if message.length > 0 then
    base ++ docStr " (" ++ message ++ docStr ")"
  else base

theorem testing_failure_detail_empty (base : List Char) :
    testingFailureDetail base [] = base := by
  simp [testingFailureDetail]

theorem testing_failure_detail_nonempty (base message : List Char)
    (h : message.length > 0) :
    testingFailureDetail base message =
      base ++ docStr " (" ++ message ++ docStr ")" := by
  unfold testingFailureDetail
  simp [h]

def testingIsTrue (condition : Bool) (message : List Char := []) : TestOutcome :=
  if condition then TestOutcome.ok
  else if message.length > 0 then
    TestOutcome.fail (docStr "testing.is_true failed: " ++ message)
  else TestOutcome.fail (docStr "testing.is_true failed")

theorem testing_is_true_accepts (message : List Char) :
    testingIsTrue true message = TestOutcome.ok := rfl

theorem testing_is_true_rejects_empty_message :
    testingIsTrue false = TestOutcome.fail (docStr "testing.is_true failed") := rfl

theorem testing_is_true_rejects_with_message (message : List Char)
    (h : message.length > 0) :
    testingIsTrue false message =
      TestOutcome.fail (docStr "testing.is_true failed: " ++ message) := by
  unfold testingIsTrue
  simp [h]

theorem testing_is_true_ok_iff (condition : Bool) (message : List Char) :
    testingIsTrue condition message = TestOutcome.ok ↔ condition = true := by
  unfold testingIsTrue
  by_cases hc : condition = true
  · simp [hc]
  · have hf : condition = false := by
      cases condition <;> simp_all
    by_cases hm : message.length > 0 <;> simp [hf, hm]

def testingIsFalse (condition : Bool) (message : List Char := []) : TestOutcome :=
  if condition then
    if message.length > 0 then
      TestOutcome.fail (docStr "testing.is_false failed: " ++ message)
    else TestOutcome.fail (docStr "testing.is_false failed")
  else TestOutcome.ok

theorem testing_is_false_accepts (message : List Char) :
    testingIsFalse false message = TestOutcome.ok := rfl

theorem testing_is_false_rejects_empty :
    testingIsFalse true = TestOutcome.fail (docStr "testing.is_false failed") := rfl

theorem testing_is_false_rejects_with_message (message : List Char)
    (h : message.length > 0) :
    testingIsFalse true message =
      TestOutcome.fail (docStr "testing.is_false failed: " ++ message) := by
  unfold testingIsFalse
  simp [h]

theorem testing_is_false_ok_iff (condition : Bool) (message : List Char) :
    testingIsFalse condition message = TestOutcome.ok ↔ condition = false := by
  unfold testingIsFalse
  by_cases hm : message.length > 0 <;> cases condition <;> simp [hm]

def testingEqual {α : Type} [DecidableEq α] (actual expected : α)
    (message : List Char := []) : TestOutcome :=
  if actual = expected then TestOutcome.ok
  else TestOutcome.fail
    (testingFailureDetail (docStr "testing.equal failed") message)

theorem testing_equal_accepts {α : Type} [DecidableEq α] (value : α)
    (message : List Char) :
    testingEqual value value message = TestOutcome.ok := by
  unfold testingEqual
  simp

theorem testing_equal_ok_iff {α : Type} [DecidableEq α] (actual expected : α)
    (message : List Char) :
    testingEqual actual expected message = TestOutcome.ok ↔ actual = expected := by
  unfold testingEqual
  by_cases h : actual = expected
  · simp [h]
  · simp [h, testingFailureDetail]

theorem testing_equal_failure {α : Type} [DecidableEq α] (actual expected : α)
    (message : List Char) (h : actual ≠ expected) :
    testingEqual actual expected message =
      TestOutcome.fail
        (testingFailureDetail (docStr "testing.equal failed") message) := by
  unfold testingEqual
  simp [h]

def testingNotEqual {α : Type} [DecidableEq α] (actual expected : α)
    (message : List Char := []) : TestOutcome :=
  if actual = expected then
    TestOutcome.fail
      (testingFailureDetail (docStr "testing.not_equal failed") message)
  else TestOutcome.ok

theorem testing_not_equal_ok_iff {α : Type} [DecidableEq α] (actual expected : α)
    (message : List Char) :
    testingNotEqual actual expected message = TestOutcome.ok ↔ actual ≠ expected := by
  unfold testingNotEqual
  by_cases h : actual = expected
  · have hnot : ¬ actual ≠ expected := fun hne => hne h
    simp [h, testingFailureDetail, hnot]
  · simp [h]

theorem testing_not_equal_failure {α : Type} [DecidableEq α] (actual expected : α)
    (message : List Char) (h : actual = expected) :
    testingNotEqual actual expected message =
      TestOutcome.fail
        (testingFailureDetail (docStr "testing.not_equal failed") message) := by
  unfold testingNotEqual
  simp [h]

def testingIsNone {α : Type} (value : Option α) (message : List Char := []) :
    TestOutcome :=
  match value with
  | none => TestOutcome.ok
  | some _ =>
      TestOutcome.fail
        (testingFailureDetail (docStr "testing.is_none failed") message)

theorem testing_is_none_accepts {α : Type} (message : List Char) :
    testingIsNone (none : Option α) message = TestOutcome.ok := rfl

theorem testing_is_none_rejects_some {α : Type} (v : α) (message : List Char) :
    testingIsNone (some v) message =
      TestOutcome.fail
        (testingFailureDetail (docStr "testing.is_none failed") message) := rfl

theorem testing_is_none_ok_iff {α : Type} (value : Option α) (message : List Char) :
    testingIsNone value message = TestOutcome.ok ↔ value = none := by
  cases value with
  | none => simp [testingIsNone]
  | some v => simp [testingIsNone, testingFailureDetail]

def testingIsSome {α : Type} (value : Option α) (message : List Char := []) :
    TestOutcome :=
  match value with
  | some _ => TestOutcome.ok
  | none =>
      if message.length > 0 then
        TestOutcome.fail (docStr "testing.is_some failed: " ++ message)
      else TestOutcome.fail (docStr "testing.is_some failed")

theorem testing_is_some_accepts {α : Type} (v : α) (message : List Char) :
    testingIsSome (some v) message = TestOutcome.ok := rfl

theorem testing_is_some_rejects_none {α : Type} (message : List Char)
    (h : message.length > 0) :
    testingIsSome (none : Option α) message =
      TestOutcome.fail (docStr "testing.is_some failed: " ++ message) := by
  unfold testingIsSome
  simp [h]

theorem testing_is_some_rejects_none_empty {α : Type} :
    testingIsSome (none : Option α) =
      TestOutcome.fail (docStr "testing.is_some failed") := rfl

theorem testing_is_some_ok_iff {α : Type} (value : Option α) (message : List Char) :
    testingIsSome value message = TestOutcome.ok ↔ ∃ v, value = some v := by
  cases value with
  | none =>
      constructor
      · intro h
        by_cases hm : message.length > 0 <;> simp [testingIsSome, hm] at h
      · intro h
        rcases h with ⟨v, hv⟩
        cases hv
  | some v =>
      simp [testingIsSome]

def testingAbsDiff (a b : Int) : Int :=
  if a ≥ b then a - b else b - a

theorem testing_abs_diff_symm (a b : Int) :
    testingAbsDiff a b = testingAbsDiff b a := by
  unfold testingAbsDiff
  by_cases h : a ≥ b
  · by_cases hba : b ≥ a
    · simp only [h, hba, if_true]
      omega
    · simp only [h, hba, if_true, if_false]
  · have hba : b ≥ a := by omega
    simp only [h, hba, if_false, if_true]

theorem testing_abs_diff_nonneg (a b : Int) : 0 ≤ testingAbsDiff a b := by
  unfold testingAbsDiff
  by_cases h : a ≥ b <;> simp [h] <;> omega

def testingCloseEnough (actual expected : Option Int) (tolerance : Int)
    (message : List Char := []) : TestOutcome :=
  if tolerance < 0 then
    TestOutcome.fail (docStr "testing.close_enough: tolerance must not be negative")
  else
    match actual, expected with
    | some a, some e =>
        if testingAbsDiff a e ≤ tolerance then TestOutcome.ok
        else TestOutcome.fail
          (testingFailureDetail (docStr "testing.close_enough failed") message)
    | _, _ =>
        TestOutcome.fail
          (testingFailureDetail (docStr "testing.close_enough failed") message)

theorem testing_close_enough_negative_tolerance (actual expected : Option Int)
    (tolerance : Int) (message : List Char) (h : tolerance < 0) :
    testingCloseEnough actual expected tolerance message =
      TestOutcome.fail
        (docStr "testing.close_enough: tolerance must not be negative") := by
  unfold testingCloseEnough
  simp [h]

theorem testing_close_enough_ok_iff (actual expected : Option Int)
    (tolerance : Int) (message : List Char) (h : ¬ tolerance < 0) :
    testingCloseEnough actual expected tolerance message = TestOutcome.ok ↔
      ∃ a e, actual = some a ∧ expected = some e ∧
        testingAbsDiff a e ≤ tolerance := by
  unfold testingCloseEnough
  simp only [h, if_false]
  cases actual with
  | none => simp [testingFailureDetail]
  | some a =>
      cases expected with
      | none => simp [testingFailureDetail]
      | some e =>
          by_cases hle : testingAbsDiff a e ≤ tolerance
          · simp [hle]
          · simp [hle, testingFailureDetail]

theorem testing_close_enough_nan (actual expected : Option Int) (tolerance : Int)
    (message : List Char) (htol : ¬ tolerance < 0)
    (hnan : actual = none ∨ expected = none) :
    testingCloseEnough actual expected tolerance message =
      TestOutcome.fail
        (testingFailureDetail (docStr "testing.close_enough failed") message) := by
  unfold testingCloseEnough
  simp only [htol, if_false]
  rcases hnan with ha | he
  · rw [ha]
  · rw [he]
    cases actual <;> simp [testingFailureDetail]

theorem testing_close_enough_examples :
    testingCloseEnough (some 10) (some 12) 2 = TestOutcome.ok ∧
    testingCloseEnough (some 10) (some 12) 1 =
      TestOutcome.fail (docStr "testing.close_enough failed") ∧
    testingCloseEnough (some 10) (some 10) 0 = TestOutcome.ok ∧
    testingCloseEnough none (some 10) 5 =
      TestOutcome.fail (docStr "testing.close_enough failed") ∧
    testingCloseEnough (some 10) (some 10) (-1) =
      TestOutcome.fail
        (docStr "testing.close_enough: tolerance must not be negative") ∧
    testingAbsDiff 3 7 = 4 ∧ testingAbsDiff 7 3 = 4 := by decide

theorem testing_message_examples :
    testingIsTrue false (docStr "boom") =
      TestOutcome.fail (docStr "testing.is_true failed: boom") ∧
    testingEqual (1 : Nat) 2 (docStr "oops") =
      TestOutcome.fail (docStr "testing.equal failed (oops)") ∧
    testingNotEqual (1 : Nat) 1 (docStr "same") =
      TestOutcome.fail (docStr "testing.not_equal failed (same)") ∧
    testingIsNone (some (1 : Nat)) (docStr "extra") =
      TestOutcome.fail (docStr "testing.is_none failed (extra)") ∧
    testingIsSome (none : Option Nat) (docStr "why") =
      TestOutcome.fail (docStr "testing.is_some failed: why") := by decide


/-! ## `testing_ext.x` — TestState, benchmark, coverage and example helpers -/

structure TestState where
  name : List Char
  failed : Bool
  skipped : Bool
  parallelFlag : Bool
  parallelism : Int
  logs : List (List Char)
  attrs : List (List Char × List Char)
  cleanups : List Nat
  tempDirs : List (List Char)
  savedEnv : List (List Char × Option (List Char))
  savedDir : Option (List Char)
  ctx : Bool
  helperCalls : Int
  n : Int
  loopCount : Int
  timerStart : Option Int
  elapsedNs : Int
  bytesPerOp : Int
  reportAllocsFlag : Bool
  metrics : List (List Char × Int)
  deriving DecidableEq

structure TestingBenchmarkResult where
  n : Int
  elapsedNs : Int
  bytesPerOp : Int
  allocsPerOp : Int
  metrics : List (List Char × Int)
  deriving DecidableEq

def testingExtNew (name : List Char) : TestState :=
  { name := name, failed := false, skipped := false, parallelFlag := false,
    parallelism := 1, logs := [], attrs := [], cleanups := [], tempDirs := [],
    savedEnv := [], savedDir := none, ctx := true, helperCalls := 0, n := 1,
    loopCount := 0, timerStart := none, elapsedNs := 0, bytesPerOp := 0,
    reportAllocsFlag := false, metrics := [] }

def testingExtNewBenchmark (name : List Char) (iterations : Int) : TestState :=
  { testingExtNew name with n := iterations }

theorem testing_ext_new_defaults (name : List Char) :
    (testingExtNew name).name = name ∧
    (testingExtNew name).failed = false ∧
    (testingExtNew name).skipped = false ∧
    (testingExtNew name).parallelFlag = false ∧
    (testingExtNew name).parallelism = 1 ∧
    (testingExtNew name).logs = [] ∧
    (testingExtNew name).attrs = [] ∧
    (testingExtNew name).cleanups = [] ∧
    (testingExtNew name).tempDirs = [] ∧
    (testingExtNew name).savedEnv = [] ∧
    (testingExtNew name).savedDir = none ∧
    (testingExtNew name).ctx = true ∧
    (testingExtNew name).helperCalls = 0 ∧
    (testingExtNew name).n = 1 ∧
    (testingExtNew name).loopCount = 0 ∧
    (testingExtNew name).timerStart = none ∧
    (testingExtNew name).elapsedNs = 0 ∧
    (testingExtNew name).bytesPerOp = 0 ∧
    (testingExtNew name).reportAllocsFlag = false ∧
    (testingExtNew name).metrics = [] := by
  simp [testingExtNew]

theorem testing_ext_new_benchmark_fields (name : List Char) (iterations : Int) :
    (testingExtNewBenchmark name iterations).name = name ∧
    (testingExtNewBenchmark name iterations).n = iterations ∧
    (testingExtNewBenchmark name iterations).loopCount = 0 ∧
    (testingExtNewBenchmark name iterations).failed = false := by
  simp [testingExtNewBenchmark, testingExtNew]

def testingExtName (state : TestState) : List Char := state.name
def testingExtLogs (state : TestState) : List (List Char) := state.logs
def testingExtFailed (state : TestState) : Bool := state.failed
def testingExtSkipped (state : TestState) : Bool := state.skipped
def testingExtParallelism (state : TestState) : Int := state.parallelism
def testingExtContext (state : TestState) : Bool := state.ctx

theorem testing_ext_new_accessors (name : List Char) :
    testingExtName (testingExtNew name) = name ∧
    testingExtLogs (testingExtNew name) = [] ∧
    testingExtFailed (testingExtNew name) = false ∧
    testingExtSkipped (testingExtNew name) = false ∧
    testingExtParallelism (testingExtNew name) = 1 ∧
    testingExtContext (testingExtNew name) = true := by
  simp [testingExtName, testingExtLogs, testingExtFailed, testingExtSkipped,
    testingExtParallelism, testingExtContext, testingExtNew]

def testingJoinLines : List (List Char) → List Char
  | [] => []
  | x :: [] => x
  | x :: rest => x ++ ['\n'] ++ testingJoinLines rest

theorem testing_join_lines_nil : testingJoinLines [] = [] := rfl
theorem testing_join_lines_single (x : List Char) :
    testingJoinLines [x] = x := rfl
theorem testing_join_lines_cons (x : List Char) (rest : List (List Char))
    (h : rest ≠ []) :
    testingJoinLines (x :: rest) = x ++ ['\n'] ++ testingJoinLines rest := by
  cases rest with
  | nil => contradiction
  | cons y ys => rfl

theorem testing_join_lines_examples :
    testingJoinLines [docStr "a", docStr "b"] = docStr "a\nb" ∧
    testingJoinLines [docStr "a", docStr "b", docStr "c"] = docStr "a\nb\nc" ∧
    testingJoinLines [] = [] := by decide

def testingExtOutput (state : TestState) : List Char :=
  testingJoinLines state.logs

theorem testing_ext_output_eq (state : TestState) :
    testingExtOutput state = testingJoinLines state.logs := rfl

def testingExtLog (state : TestState) (message : List Char) : TestState :=
  { state with logs := state.logs ++ [message] }

theorem testing_ext_log_appends (state : TestState) (message : List Char) :
    (testingExtLog state message).logs = state.logs ++ [message] ∧
    (testingExtLog state message).failed = state.failed ∧
    (testingExtLog state message).name = state.name := by
  simp [testingExtLog]

def testingExtError (state : TestState) (message : List Char) : TestState :=
  { state with logs := state.logs ++ [message], failed := true }

theorem testing_ext_error_fields (state : TestState) (message : List Char) :
    (testingExtError state message).logs = state.logs ++ [message] ∧
    (testingExtError state message).failed = true ∧
    testingExtFailed (testingExtError state message) = true := by
  simp [testingExtError, testingExtFailed]

def testingExtFail (state : TestState) : TestState :=
  { state with failed := true }

theorem testing_ext_fail_fields (state : TestState) :
    (testingExtFail state).failed = true ∧
    (testingExtFail state).logs = state.logs ∧
    (testingExtFail state).skipped = state.skipped := by
  simp [testingExtFail]

def testingExtFatal (state : TestState) (message : List Char) : TestState × Bool :=
  ({ state with logs := state.logs ++ [message], failed := true }, true)

theorem testing_ext_fatal_fields (state : TestState) (message : List Char) :
    (testingExtFatal state message).1.logs = state.logs ++ [message] ∧
    (testingExtFatal state message).1.failed = true ∧
    (testingExtFatal state message).2 = true := by
  simp [testingExtFatal]

def testingExtFailNow (state : TestState) : TestState × Bool :=
  ({ state with failed := true }, true)

theorem testing_ext_fail_now_fields (state : TestState) :
    (testingExtFailNow state).1.failed = true ∧
    (testingExtFailNow state).2 = true ∧
    (testingExtFailNow state).1.logs = state.logs := by
  simp [testingExtFailNow]

def testingExtSkip (state : TestState) (message : List Char) : TestState :=
  let logs :=
    if message.length > 0 then state.logs ++ [docStr "SKIP: " ++ message]
    else state.logs
  { state with skipped := true, logs := logs }

theorem testing_ext_skip_empty_message (state : TestState) :
    (testingExtSkip state []).skipped = true ∧
    (testingExtSkip state []).logs = state.logs := by
  simp [testingExtSkip]

theorem testing_ext_skip_with_message (state : TestState) (message : List Char)
    (h : message.length > 0) :
    (testingExtSkip state message).skipped = true ∧
    (testingExtSkip state message).logs = state.logs ++ [docStr "SKIP: " ++ message] := by
  unfold testingExtSkip
  simp [h]

theorem testing_ext_skip_preserves_failed (state : TestState) (message : List Char) :
    (testingExtSkip state message).failed = state.failed := by
  unfold testingExtSkip
  by_cases h : message.length > 0 <;> simp [h]

def testingExtParallel (state : TestState) : TestState :=
  { state with parallelFlag := true }

theorem testing_ext_parallel_sets_flag (state : TestState) :
    (testingExtParallel state).parallelFlag = true ∧
    (testingExtParallel state).logs = state.logs := by
  simp [testingExtParallel]

def testingExtHelper (state : TestState) : TestState :=
  { state with helperCalls := state.helperCalls + 1 }

theorem testing_ext_helper_increments (state : TestState) :
    (testingExtHelper state).helperCalls = state.helperCalls + 1 := by
  simp [testingExtHelper]

theorem testing_ext_helper_twice (state : TestState) :
    (testingExtHelper (testingExtHelper state)).helperCalls =
      state.helperCalls + 2 := by
  simp [testingExtHelper]
  omega

def testingExtAttr (state : TestState) (key value : List Char) : TestState :=
  { state with attrs := state.attrs ++ [(key, value)] }

theorem testing_ext_attr_appends (state : TestState) (key value : List Char) :
    (testingExtAttr state key value).attrs = state.attrs ++ [(key, value)] := rfl

def testingExtCleanup (state : TestState) (action : Nat) : TestState :=
  { state with cleanups := state.cleanups ++ [action] }

theorem testing_ext_cleanup_appends (state : TestState) (action : Nat) :
    (testingExtCleanup state action).cleanups = state.cleanups ++ [action] := rfl

def testingExtRunCleanups (state : TestState) : TestState :=
  { state with ctx := false }

theorem testing_ext_run_cleanups_fields (state : TestState) :
    (testingExtRunCleanups state).ctx = false ∧
    (testingExtRunCleanups state).failed = state.failed ∧
    (testingExtRunCleanups state).logs = state.logs ∧
    (testingExtRunCleanups state).name = state.name := by
  simp [testingExtRunCleanups]

def testingExtTempDirFrom (state : TestState) (created : Option (List Char)) :
    Option (List Char) × TestState :=
  match created with
  | some dir =>
      (some dir, { state with tempDirs := state.tempDirs ++ [dir] })
  | none => (none, state)

theorem testing_ext_temp_dir_success (state : TestState) (dir : List Char) :
    (testingExtTempDirFrom state (some dir)).1 = some dir ∧
    (testingExtTempDirFrom state (some dir)).2.tempDirs =
      state.tempDirs ++ [dir] := by
  simp [testingExtTempDirFrom]

theorem testing_ext_temp_dir_failure (state : TestState) :
    (testingExtTempDirFrom state none).1 = none ∧
    (testingExtTempDirFrom state none).2 = state := by
  simp [testingExtTempDirFrom]

def testingExtArtifactDirFrom (state : TestState) (created : Option (List Char)) :
    Option (List Char) × TestState :=
  testingExtTempDirFrom state created

theorem testing_ext_artifact_dir_eq (state : TestState) (created : Option (List Char)) :
    testingExtArtifactDirFrom state created = testingExtTempDirFrom state created := rfl

def testingExtSetenvFrom (state : TestState) (name value : List Char)
    (previous : Option (List Char)) (ok : Bool) : Bool × TestState :=
  (ok, { state with savedEnv := state.savedEnv ++ [(name, previous)] })

theorem testing_ext_setenv_fields (state : TestState) (name value : List Char)
    (previous : Option (List Char)) (ok : Bool) :
    (testingExtSetenvFrom state name value previous ok).1 = ok ∧
    (testingExtSetenvFrom state name value previous ok).2.savedEnv =
      state.savedEnv ++ [(name, previous)] := by
  simp [testingExtSetenvFrom]

def testingExtChdirFrom (state : TestState) (directory : List Char)
    (current : Option (List Char)) (ok : Bool) : Bool × TestState :=
  let saved :=
    match state.savedDir with
    | none =>
        match current with
        | some prev => some prev
        | none => none
    | some prev => some prev
  (ok, { state with savedDir := saved })

theorem testing_ext_chdir_preserves_existing_saved (state : TestState)
    (directory : List Char) (saved current : List Char) (ok : Bool)
    (h : state.savedDir = some saved) :
    (testingExtChdirFrom state directory (some current) ok).2.savedDir = some saved := by
  unfold testingExtChdirFrom
  simp [h]

theorem testing_ext_chdir_saves_first_directory (state : TestState)
    (directory previous : List Char) (ok : Bool)
    (h : state.savedDir = none) :
    (testingExtChdirFrom state directory (some previous) ok).2.savedDir =
      some previous := by
  unfold testingExtChdirFrom
  simp [h]

theorem testing_ext_chdir_no_current (state : TestState)
    (directory : List Char) (ok : Bool) (h : state.savedDir = none) :
    (testingExtChdirFrom state directory none ok).2.savedDir = none := by
  unfold testingExtChdirFrom
  simp [h]

def testingExtRun (state : TestState) (name : List Char)
    (body : TestState → TestState) : Bool × TestState :=
  let child := testingExtRunCleanups (body (testingExtNew name))
  if child.failed then (false, { state with failed := true })
  else (true, state)

theorem testing_ext_run_failing (state : TestState) (name : List Char)
    (body : TestState → TestState)
    (h : (testingExtRunCleanups (body (testingExtNew name))).failed = true) :
    (testingExtRun state name body).1 = false ∧
    (testingExtRun state name body).2.failed = true := by
  unfold testingExtRun
  simp [h]

theorem testing_ext_run_passing (state : TestState) (name : List Char)
    (body : TestState → TestState)
    (h : (testingExtRunCleanups (body (testingExtNew name))).failed = false) :
    (testingExtRun state name body).1 = true ∧
    (testingExtRun state name body).2 = state := by
  unfold testingExtRun
  simp [h]

def testingExtRunTests : List (List Char × (TestState → TestState)) → Bool
  | [] => true
  | (name, body) :: rest =>
      let child := testingExtRunCleanups (body (testingExtNew name))
      if child.failed then false else testingExtRunTests rest

theorem testing_ext_run_tests_nil : testingExtRunTests [] = true := rfl

theorem testing_ext_run_tests_single_pass (name : List Char)
    (body : TestState → TestState)
    (h : (testingExtRunCleanups (body (testingExtNew name))).failed = false) :
    testingExtRunTests [(name, body)] = true := by
  unfold testingExtRunTests
  simp [h, testing_ext_run_tests_nil]

theorem testing_ext_run_tests_single_fail (name : List Char)
    (body : TestState → TestState)
    (h : (testingExtRunCleanups (body (testingExtNew name))).failed = true) :
    testingExtRunTests [(name, body)] = false := by
  unfold testingExtRunTests
  simp [h]

def testingExtResetTimer (state : TestState) (now : Int) : TestState :=
  { state with elapsedNs := 0, timerStart := some now }

theorem testing_ext_reset_timer_fields (state : TestState) (now : Int) :
    (testingExtResetTimer state now).elapsedNs = 0 ∧
    (testingExtResetTimer state now).timerStart = some now := by
  simp [testingExtResetTimer]

def testingExtStartTimer (state : TestState) (now : Int) : TestState :=
  match state.timerStart with
  | none => { state with timerStart := some now }
  | some _ => state

theorem testing_ext_start_timer_none (state : TestState) (now : Int)
    (h : state.timerStart = none) :
    (testingExtStartTimer state now).timerStart = some now := by
  unfold testingExtStartTimer
  simp [h]

theorem testing_ext_start_timer_some (state : TestState) (started now : Int)
    (h : state.timerStart = some started) :
    (testingExtStartTimer state now).timerStart = some started ∧
    (testingExtStartTimer state now) = state := by
  unfold testingExtStartTimer
  simp [h]

def testingExtStopTimer (state : TestState) (now : Int) : TestState :=
  match state.timerStart with
  | some started =>
      { state with
        elapsedNs := state.elapsedNs + (now - started)
        timerStart := none }
  | none => state

def testingExtElapsed (state : TestState) (now : Int) : Int :=
  match state.timerStart with
  | some started => state.elapsedNs + (now - started)
  | none => state.elapsedNs

theorem testing_ext_elapsed_none (state : TestState) (now : Int)
    (h : state.timerStart = none) :
    testingExtElapsed state now = state.elapsedNs := by
  unfold testingExtElapsed
  simp [h]

theorem testing_ext_elapsed_some (state : TestState) (started now : Int)
    (h : state.timerStart = some started) :
    testingExtElapsed state now = state.elapsedNs + (now - started) := by
  unfold testingExtElapsed
  simp [h]

theorem testing_ext_stop_timer_none (state : TestState) (now : Int)
    (h : state.timerStart = none) :
    testingExtStopTimer state now = state := by
  unfold testingExtStopTimer
  simp [h]

theorem testing_ext_stop_timer_some_fields (state : TestState) (started now : Int)
    (h : state.timerStart = some started) :
    (testingExtStopTimer state now).elapsedNs =
      state.elapsedNs + (now - started) ∧
    (testingExtStopTimer state now).timerStart = none ∧
    testingExtElapsed (testingExtStopTimer state now) now =
      state.elapsedNs + (now - started) := by
  unfold testingExtStopTimer testingExtElapsed
  simp [h]

theorem testing_ext_reset_timer_elapsed (state : TestState) (now : Int) :
    testingExtElapsed (testingExtResetTimer state now) now = 0 := by
  simp [testingExtElapsed, testingExtResetTimer]

def testingExtBenchmarkNext (state : TestState) (now : Int) : Bool × TestState :=
  if state.loopCount ≥ state.n then
    (false, testingExtStopTimer state now)
  else
    let withTimer :=
      if state.loopCount = 0 then
        match state.timerStart with
        | none => { state with timerStart := some now }
        | some _ => state
      else state
    (true, { withTimer with loopCount := withTimer.loopCount + 1 })

theorem testing_ext_benchmark_next_exhausted (state : TestState) (now : Int)
    (h : state.loopCount ≥ state.n) :
    (testingExtBenchmarkNext state now).1 = false ∧
    (testingExtBenchmarkNext state now).2 = testingExtStopTimer state now := by
  unfold testingExtBenchmarkNext
  simp [h]

theorem testing_ext_benchmark_next_progress (state : TestState) (now : Int)
    (h : state.loopCount < state.n) :
    (testingExtBenchmarkNext state now).1 = true ∧
    (testingExtBenchmarkNext state now).2.loopCount = state.loopCount + 1 := by
  unfold testingExtBenchmarkNext
  have hnot : ¬ state.loopCount ≥ state.n := by omega
  rw [if_neg hnot]
  dsimp only
  constructor
  · rfl
  · by_cases hz : state.loopCount = 0
    · simp only [hz, if_true]
      cases state.timerStart <;> simp [hz]
    · simp only [hz, if_false]

theorem testing_ext_benchmark_next_starts_timer (state : TestState) (now : Int)
    (h : state.loopCount < state.n) (hz : state.loopCount = 0)
    (ht : state.timerStart = none) :
    (testingExtBenchmarkNext state now).2.timerStart = some now := by
  unfold testingExtBenchmarkNext
  have hnot : ¬ state.loopCount ≥ state.n := by omega
  rw [if_neg hnot]
  dsimp only
  simp only [hz, if_true, ht]

theorem testing_ext_benchmark_next_new (name : List Char) (iterations : Int)
    (now : Int) (hpos : 0 < iterations) :
    (testingExtBenchmarkNext (testingExtNewBenchmark name iterations) now).1 = true ∧
    (testingExtBenchmarkNext (testingExtNewBenchmark name iterations) now).2.loopCount = 1 ∧
    (testingExtBenchmarkNext (testingExtNewBenchmark name iterations) now).2.timerStart =
      some now := by
  unfold testingExtBenchmarkNext testingExtNewBenchmark testingExtNew
  have hnot : ¬ iterations ≤ 0 := by omega
  simp [hnot]

theorem testing_ext_benchmark_next_new_examples :
    (testingExtBenchmarkNext (testingExtNewBenchmark (docStr "b") 1) 5).1 = true ∧
    (testingExtBenchmarkNext (testingExtNewBenchmark (docStr "b") 0) 5).1 = false := by
  decide

def testingExtSetBytes (state : TestState) (count : Int) : TestState :=
  { state with bytesPerOp := count }

theorem testing_ext_set_bytes_field (state : TestState) (count : Int) :
    (testingExtSetBytes state count).bytesPerOp = count := rfl

def testingExtReportMetric (state : TestState) (unit : List Char) (value : Int) :
    TestState :=
  { state with metrics := state.metrics ++ [(unit, value)] }

theorem testing_ext_report_metric_appends (state : TestState) (unit : List Char)
    (value : Int) :
    (testingExtReportMetric state unit value).metrics =
      state.metrics ++ [(unit, value)] := rfl

def testingExtReportAllocs (state : TestState) : TestState :=
  { state with reportAllocsFlag := true }

theorem testing_ext_report_allocs_flag (state : TestState) :
    (testingExtReportAllocs state).reportAllocsFlag = true := rfl

def testingExtResult (state : TestState) (now : Int) : TestingBenchmarkResult :=
  let elapsed := testingExtElapsed state now
  let iterations := if state.loopCount ≤ 0 then state.n else state.loopCount
  { n := iterations, elapsedNs := elapsed, bytesPerOp := state.bytesPerOp,
    allocsPerOp := 0, metrics := state.metrics }

theorem testing_ext_result_fields (state : TestState) (now : Int) :
    (testingExtResult state now).n =
      (if state.loopCount ≤ 0 then state.n else state.loopCount) ∧
    (testingExtResult state now).elapsedNs = testingExtElapsed state now ∧
    (testingExtResult state now).bytesPerOp = state.bytesPerOp ∧
    (testingExtResult state now).allocsPerOp = 0 ∧
    (testingExtResult state now).metrics = state.metrics := by
  simp [testingExtResult]

theorem testing_ext_result_n_positive_loop (state : TestState) (now : Int)
    (h : 0 < state.loopCount) :
    (testingExtResult state now).n = state.loopCount := by
  unfold testingExtResult
  have hnot : ¬ state.loopCount ≤ 0 := by omega
  simp [hnot]

theorem testing_ext_result_n_nonpositive_loop (state : TestState) (now : Int)
    (h : state.loopCount ≤ 0) :
    (testingExtResult state now).n = state.n := by
  unfold testingExtResult
  simp [h]

def testingExtResultNsPerOp (result : TestingBenchmarkResult) : Int :=
  if result.n ≤ 0 then 0 else result.elapsedNs.tdiv result.n

theorem testing_ext_result_ns_per_op_nonpos (result : TestingBenchmarkResult)
    (h : result.n ≤ 0) :
    testingExtResultNsPerOp result = 0 := by
  unfold testingExtResultNsPerOp
  simp [h]

theorem testing_ext_result_ns_per_op_pos (result : TestingBenchmarkResult)
    (h : 0 < result.n) :
    testingExtResultNsPerOp result = result.elapsedNs.tdiv result.n := by
  unfold testingExtResultNsPerOp
  have hnot : ¬ result.n ≤ 0 := by omega
  simp [hnot]

theorem testing_ext_result_ns_per_op_examples :
    testingExtResultNsPerOp ⟨4, 12, 0, 0, []⟩ = 3 ∧
    testingExtResultNsPerOp ⟨0, 12, 0, 0, []⟩ = 0 ∧
    testingExtResultNsPerOp ⟨(-2), 12, 0, 0, []⟩ = 0 := by decide

def testingExtResultAllocedBytesPerOp (result : TestingBenchmarkResult) : Int :=
  result.bytesPerOp
def testingExtResultAllocsPerOp (result : TestingBenchmarkResult) : Int :=
  result.allocsPerOp

theorem testing_ext_result_accessors (result : TestingBenchmarkResult) :
    testingExtResultAllocedBytesPerOp result = result.bytesPerOp ∧
    testingExtResultAllocsPerOp result = result.allocsPerOp := by
  constructor <;> rfl

def testingExtBenchmarkFrom (body : TestState → TestState) (iterations : Int)
    (now : Int) : TestingBenchmarkResult :=
  let s0 := testingExtNewBenchmark (docStr "benchmark") iterations
  let s1 := testingExtResetTimer s0 now
  let s2 := body s1
  let s3 := testingExtStopTimer s2 now
  let s4 := if s3.loopCount = 0 then { s3 with loopCount := iterations } else s3
  testingExtResult s4 now

theorem testing_ext_benchmark_identity (iterations now : Int) :
    (testingExtBenchmarkFrom (fun s => s) iterations now).n = iterations ∧
    (testingExtBenchmarkFrom (fun s => s) iterations now).elapsedNs = 0 ∧
    (testingExtBenchmarkFrom (fun s => s) iterations now).bytesPerOp = 0 ∧
    (testingExtBenchmarkFrom (fun s => s) iterations now).allocsPerOp = 0 ∧
    (testingExtBenchmarkFrom (fun s => s) iterations now).metrics = [] := by
  unfold testingExtBenchmarkFrom testingExtNewBenchmark testingExtNew
    testingExtResetTimer testingExtStopTimer testingExtResult testingExtElapsed
  simp

structure PB where
  n : Int
  index : Int
  deriving DecidableEq

def testingExtNewPb (n : Int) : PB := { n := n, index := 0 }

def testingExtPbNext (pb : PB) : Bool × PB :=
  if pb.index ≥ pb.n then (false, pb)
  else (true, { pb with index := pb.index + 1 })

theorem testing_ext_new_pb_fields (n : Int) :
    (testingExtNewPb n).n = n ∧ (testingExtNewPb n).index = 0 := by
  simp [testingExtNewPb]

theorem testing_ext_pb_next_exhausted (pb : PB) (h : pb.index ≥ pb.n) :
    (testingExtPbNext pb).1 = false ∧ (testingExtPbNext pb).2 = pb := by
  unfold testingExtPbNext
  simp [h]

theorem testing_ext_pb_next_progress (pb : PB) (h : pb.index < pb.n) :
    (testingExtPbNext pb).1 = true ∧
    (testingExtPbNext pb).2.index = pb.index + 1 ∧
    (testingExtPbNext pb).2.n = pb.n := by
  unfold testingExtPbNext
  have hnot : ¬ pb.index ≥ pb.n := by omega
  simp [hnot]

theorem testing_ext_pb_examples :
    let p0 := testingExtNewPb 2
    let p1 := (testingExtPbNext p0).2
    let p2 := (testingExtPbNext p1).2
    (testingExtPbNext p0).1 = true ∧ p1.index = 1 ∧
    (testingExtPbNext p1).1 = true ∧ p2.index = 2 ∧
    (testingExtPbNext p2).1 = false := by decide

structure InternalTest where
  name : List Char
  f : TestState → TestState

structure InternalBenchmark where
  name : List Char
  f : TestState → TestState

structure InternalExample where
  name : List Char
  f : Unit → Unit
  output : List Char
  unordered : Bool

structure InternalFuzzTarget where
  name : List Char
  fn : TestState → TestState

def testingExtInternalTest (name : List Char) (f : TestState → TestState) :
    InternalTest :=
  { name := name, f := f }

def testingExtInternalBenchmark (name : List Char) (f : TestState → TestState) :
    InternalBenchmark :=
  { name := name, f := f }

def testingExtInternalExample (name : List Char) (f : Unit → Unit)
    (output : List Char := []) (unordered : Bool := false) : InternalExample :=
  { name := name, f := f, output := output, unordered := unordered }

def testingExtInternalFuzzTarget (name : List Char) (fn : TestState → TestState) :
    InternalFuzzTarget :=
  { name := name, fn := fn }

theorem testing_ext_internal_test_fields (name : List Char)
    (f : TestState → TestState) :
    (testingExtInternalTest name f).name = name ∧
    (testingExtInternalTest name f).f = f := by
  constructor <;> rfl

theorem testing_ext_internal_benchmark_fields (name : List Char)
    (f : TestState → TestState) :
    (testingExtInternalBenchmark name f).name = name ∧
    (testingExtInternalBenchmark name f).f = f := by
  constructor <;> rfl

theorem testing_ext_internal_example_defaults (name : List Char)
    (f : Unit → Unit) :
    (testingExtInternalExample name f).name = name ∧
    (testingExtInternalExample name f).output = [] ∧
    (testingExtInternalExample name f).unordered = false := by
  simp [testingExtInternalExample]

theorem testing_ext_internal_fuzz_target_fields (name : List Char)
    (fn : TestState → TestState) :
    (testingExtInternalFuzzTarget name fn).name = name ∧
    (testingExtInternalFuzzTarget name fn).fn = fn := by
  constructor <;> rfl

structure TestingFlags where
  shortFlag : Bool
  verboseFlag : Bool
  testingFlag : Bool
  deriving DecidableEq

def TESTING_EXT_FLAGS : TestingFlags :=
  { shortFlag := false, verboseFlag := false, testingFlag := false }

def testingExtFlagsStoreShort (flags : TestingFlags) (value : Bool) : TestingFlags :=
  { flags with shortFlag := value }
def testingExtFlagsStoreVerbose (flags : TestingFlags) (value : Bool) : TestingFlags :=
  { flags with verboseFlag := value }
def testingExtFlagsStoreTesting (flags : TestingFlags) (value : Bool) : TestingFlags :=
  { flags with testingFlag := value }

def testingExtShort (flags : TestingFlags) : Bool := flags.shortFlag
def testingExtVerbose (flags : TestingFlags) : Bool := flags.verboseFlag
def testingExtTesting (flags : TestingFlags) : Bool := flags.testingFlag

def testingExtSetShort (flags : TestingFlags) (value : Bool) : TestingFlags :=
  testingExtFlagsStoreShort flags value
def testingExtSetVerbose (flags : TestingFlags) (value : Bool) : TestingFlags :=
  testingExtFlagsStoreVerbose flags value
def testingExtSetTesting (flags : TestingFlags) (value : Bool) : TestingFlags :=
  testingExtFlagsStoreTesting flags value

theorem testing_ext_flags_initial :
    TESTING_EXT_FLAGS.shortFlag = false ∧
    TESTING_EXT_FLAGS.verboseFlag = false ∧
    TESTING_EXT_FLAGS.testingFlag = false ∧
    testingExtShort TESTING_EXT_FLAGS = false ∧
    testingExtVerbose TESTING_EXT_FLAGS = false ∧
    testingExtTesting TESTING_EXT_FLAGS = false := by
  simp [TESTING_EXT_FLAGS, testingExtShort, testingExtVerbose, testingExtTesting]

theorem testing_ext_flags_store_short_get (flags : TestingFlags) (value : Bool) :
    testingExtShort (testingExtFlagsStoreShort flags value) = value ∧
    testingExtVerbose (testingExtFlagsStoreShort flags value) = flags.verboseFlag := by
  constructor <;> rfl

theorem testing_ext_flags_store_verbose_get (flags : TestingFlags) (value : Bool) :
    testingExtVerbose (testingExtFlagsStoreVerbose flags value) = value := rfl

theorem testing_ext_flags_store_testing_get (flags : TestingFlags) (value : Bool) :
    testingExtTesting (testingExtFlagsStoreTesting flags value) = value := rfl

theorem testing_ext_flags_set_get (flags : TestingFlags) (value : Bool) :
    testingExtShort (testingExtSetShort flags value) = value ∧
    testingExtVerbose (testingExtSetVerbose flags value) = value ∧
    testingExtTesting (testingExtSetTesting flags value) = value := by
  constructor
  · rfl
  · constructor <;> rfl

def testingExtSetParallelism (state : TestState) (count : Int) :
    Option TestState :=
  if count < 1 then none else some { state with parallelism := count }

theorem testing_ext_set_parallelism_nonpos (state : TestState) (count : Int)
    (h : count < 1) :
    testingExtSetParallelism state count = none := by
  unfold testingExtSetParallelism
  simp [h]

theorem testing_ext_set_parallelism_positive (state : TestState) (count : Int)
    (h : ¬ count < 1) :
    testingExtSetParallelism state count =
      some { state with parallelism := count } := by
  unfold testingExtSetParallelism
  simp [h]

theorem testing_ext_set_parallelism_roundtrip (state : TestState) (count : Int)
    (h : 1 ≤ count) :
    ∃ st, testingExtSetParallelism state count = some st ∧
      testingExtParallelism st = count := by
  have hn : ¬ count < 1 := by omega
  refine ⟨{ state with parallelism := count }, ?_, ?_⟩
  · exact testing_ext_set_parallelism_positive state count hn
  · simp [testingExtParallelism]

def testingExtClampWorkers (available parallelism : Int) : Int :=
  let workers := available * parallelism
  if workers < 1 then 1
  else if workers > 64 then 64
  else workers

theorem testing_ext_clamp_workers_bounds (available parallelism : Int) :
    1 ≤ testingExtClampWorkers available parallelism ∧
    testingExtClampWorkers available parallelism ≤ 64 := by
  unfold testingExtClampWorkers
  by_cases h1 : available * parallelism < 1
  · simp [h1]
  · have h1' : ¬ available * parallelism < 1 := h1
    by_cases h2 : available * parallelism > 64
    · simp [h1, h2]
    · have h2' : ¬ available * parallelism > 64 := h2
      simp [h1, h2]
      omega

theorem testing_ext_clamp_workers_examples :
    testingExtClampWorkers 4 2 = 8 ∧
    testingExtClampWorkers 0 2 = 1 ∧
    testingExtClampWorkers 100 2 = 64 ∧
    testingExtClampWorkers 4 (-2) = 1 := by decide


/-! ## `testing_ext.x` — coverage, allocation, examples and fuzz helpers -/

structure TestingCoverBlock where
  line0 : Int
  col0 : Int
  line1 : Int
  col1 : Int
  stmts : Int
  deriving DecidableEq

def testingCoverBlock (stmts : Int) : TestingCoverBlock :=
  { line0 := 0, col0 := 0, line1 := 0, col1 := 0, stmts := stmts }

structure TestingCover where
  mode : List Char
  blocks : List (List Char × List TestingCoverBlock)
  counters : List (List Char × List Int)
  coveredPackages : List (List Char)
  active : Bool
  deriving DecidableEq

def testingAssocBlocksLookup :
    List (List Char × List TestingCoverBlock) → List Char →
      List TestingCoverBlock
  | [], _ => []
  | (k, v) :: rest, name =>
      if k = name then v else testingAssocBlocksLookup rest name

def testingAssocCountersLookup :
    List (List Char × List Int) → List Char → List Int
  | [], _ => []
  | (k, v) :: rest, name =>
      if k = name then v else testingAssocCountersLookup rest name

def testingAssocBlocksSet :
    List (List Char × List TestingCoverBlock) → List Char →
      List TestingCoverBlock → List (List Char × List TestingCoverBlock)
  | [], name, v => [(name, v)]
  | (k, old) :: rest, name, v =>
      if k = name then (k, v) :: rest
      else (k, old) :: testingAssocBlocksSet rest name v

def testingAssocCountersSet :
    List (List Char × List Int) → List Char → List Int →
      List (List Char × List Int)
  | [], name, v => [(name, v)]
  | (k, old) :: rest, name, v =>
      if k = name then (k, v) :: rest
      else (k, old) :: testingAssocCountersSet rest name v

theorem testing_assoc_blocks_lookup_set
    (m : List (List Char × List TestingCoverBlock)) (name : List Char)
    (v : List TestingCoverBlock) :
    testingAssocBlocksLookup (testingAssocBlocksSet m name v) name = v := by
  induction m with
  | nil => simp [testingAssocBlocksSet, testingAssocBlocksLookup]
  | cons kv rest ih =>
      rcases kv with ⟨k, old⟩
      by_cases h : k = name
      · simp [testingAssocBlocksSet, testingAssocBlocksLookup, h]
      · simp [testingAssocBlocksSet, testingAssocBlocksLookup, h, ih]

theorem testing_assoc_counters_lookup_set
    (m : List (List Char × List Int)) (name : List Char) (v : List Int) :
    testingAssocCountersLookup (testingAssocCountersSet m name v) name = v := by
  induction m with
  | nil => simp [testingAssocCountersSet, testingAssocCountersLookup]
  | cons kv rest ih =>
      rcases kv with ⟨k, old⟩
      by_cases h : k = name
      · simp [testingAssocCountersSet, testingAssocCountersLookup, h]
      · simp [testingAssocCountersSet, testingAssocCountersLookup, h, ih]

def testingExtFreshCover : TestingCover :=
  { mode := docStr "set", blocks := [], counters := [],
    coveredPackages := [], active := false }

theorem testing_ext_fresh_cover_fields :
    testingExtFreshCover.mode = docStr "set" ∧
    testingExtFreshCover.blocks = [] ∧
    testingExtFreshCover.counters = [] ∧
    testingExtFreshCover.coveredPackages = [] ∧
    testingExtFreshCover.active = false := by
  simp [testingExtFreshCover]

def testingExtCoverRegister (cover : TestingCover) (packageName : List Char)
    (blocks : List TestingCoverBlock) (counters : List Int) : TestingCover :=
  { cover with
    coveredPackages := cover.coveredPackages ++ [packageName]
    blocks := testingAssocBlocksSet cover.blocks packageName blocks
    counters := testingAssocCountersSet cover.counters packageName counters }

theorem testing_ext_cover_register_packages (cover : TestingCover)
    (packageName : List Char) (blocks : List TestingCoverBlock)
    (counters : List Int) :
    (testingExtCoverRegister cover packageName blocks counters).coveredPackages =
      cover.coveredPackages ++ [packageName] := rfl

theorem testing_ext_cover_register_mem (cover : TestingCover)
    (packageName : List Char) (blocks : List TestingCoverBlock)
    (counters : List Int) :
    packageName ∈
      (testingExtCoverRegister cover packageName blocks counters).coveredPackages := by
  unfold testingExtCoverRegister
  simp

theorem testing_ext_cover_register_length (cover : TestingCover)
    (packageName : List Char) (blocks : List TestingCoverBlock)
    (counters : List Int) :
    (testingExtCoverRegister cover packageName blocks counters).coveredPackages.length =
      cover.coveredPackages.length + 1 := by
  simp [testingExtCoverRegister]

theorem testing_ext_cover_register_blocks (cover : TestingCover)
    (packageName : List Char) (blocks : List TestingCoverBlock)
    (counters : List Int) :
    testingAssocBlocksLookup
        (testingExtCoverRegister cover packageName blocks counters).blocks
        packageName = blocks := by
  unfold testingExtCoverRegister
  exact testing_assoc_blocks_lookup_set cover.blocks packageName blocks

theorem testing_ext_cover_register_counters (cover : TestingCover)
    (packageName : List Char) (blocks : List TestingCoverBlock)
    (counters : List Int) :
    testingAssocCountersLookup
        (testingExtCoverRegister cover packageName blocks counters).counters
        packageName = counters := by
  unfold testingExtCoverRegister
  exact testing_assoc_counters_lookup_set cover.counters packageName counters

theorem testing_ext_cover_register_preserves (cover : TestingCover)
    (packageName : List Char) (blocks : List TestingCoverBlock)
    (counters : List Int) :
    (testingExtCoverRegister cover packageName blocks counters).mode = cover.mode ∧
    (testingExtCoverRegister cover packageName blocks counters).active =
      cover.active := by
  constructor <;> rfl

structure TestingCoverState where
  cover : TestingCover
  deriving DecidableEq

def testingExtCoverStore (_state : TestingCoverState) (cover : TestingCover) :
    TestingCoverState :=
  { cover := cover }

theorem testing_ext_cover_store_fields (state : TestingCoverState)
    (cover : TestingCover) :
    (testingExtCoverStore state cover).cover = cover := rfl

def testingExtCoverMode (cover : TestingCover) : List Char := cover.mode

def testingExtCoverBlocks (cover : TestingCover) (packageName : List Char) :
    List TestingCoverBlock :=
  testingAssocBlocksLookup cover.blocks packageName

def testingExtCoverCounters (cover : TestingCover) (packageName : List Char) :
    List Int :=
  testingAssocCountersLookup cover.counters packageName

def testingExtCoverCoveredPackages (cover : TestingCover) : List (List Char) :=
  cover.coveredPackages

theorem testing_ext_cover_accessors (cover : TestingCover) (packageName : List Char) :
    testingExtCoverMode cover = cover.mode ∧
    testingExtCoverBlocks cover packageName =
      testingAssocBlocksLookup cover.blocks packageName ∧
    testingExtCoverCounters cover packageName =
      testingAssocCountersLookup cover.counters packageName ∧
    testingExtCoverCoveredPackages cover = cover.coveredPackages := by
  simp [testingExtCoverMode, testingExtCoverBlocks, testingExtCoverCounters,
    testingExtCoverCoveredPackages]

def testingExtCoverSetActive (cover : TestingCover) (active : Bool) :
    TestingCover :=
  { cover with active := active }

theorem testing_ext_cover_set_active_fields (cover : TestingCover) (active : Bool) :
    (testingExtCoverSetActive cover active).active = active ∧
    (testingExtCoverSetActive cover active).mode = cover.mode ∧
    (testingExtCoverSetActive cover active).blocks = cover.blocks ∧
    (testingExtCoverSetActive cover active).counters = cover.counters ∧
    (testingExtCoverSetActive cover active).coveredPackages =
      cover.coveredPackages := by
  simp [testingExtCoverSetActive]

def testingExtResetCoverState : TestingCover := testingExtFreshCover

theorem testing_ext_reset_cover_state_fields :
    testingExtResetCoverState.mode = docStr "set" ∧
    testingExtResetCoverState.coveredPackages = [] ∧
    testingExtResetCoverState.active = false ∧
    testingExtResetCoverState.blocks = [] ∧
    testingExtResetCoverState.counters = [] := by
  simp [testingExtResetCoverState, testingExtFreshCover]

def testingExtDiscardCover (_cover : TestingCover) : TestingCover :=
  testingExtFreshCover

theorem testing_ext_discard_cover_fields (cover : TestingCover) :
    (testingExtDiscardCover cover).mode = docStr "set" ∧
    (testingExtDiscardCover cover).active = false ∧
    (testingExtDiscardCover cover).coveredPackages = [] := by
  simp [testingExtDiscardCover, testingExtFreshCover]

def testingExtZeroCounters :
    List (List Char × List Int) → List (List Char × List Int)
  | [] => []
  | (k, cs) :: rest =>
      (k, cs.map (fun _ => 0)) :: testingExtZeroCounters rest

theorem testing_ext_zero_counters_lookup
    (m : List (List Char × List Int)) (name : List Char) :
    testingAssocCountersLookup (testingExtZeroCounters m) name =
      (testingAssocCountersLookup m name).map (fun _ => 0) := by
  induction m with
  | nil => simp [testingExtZeroCounters, testingAssocCountersLookup]
  | cons kv rest ih =>
      rcases kv with ⟨k, cs⟩
      by_cases h : k = name
      · simp [testingExtZeroCounters, testingAssocCountersLookup, h]
      · simp [testingExtZeroCounters, testingAssocCountersLookup, h, ih]

def testingExtCoverReset (cover : TestingCover) : TestingCover :=
  { cover with counters := testingExtZeroCounters cover.counters }

theorem testing_ext_cover_reset_lookup (cover : TestingCover)
    (name : List Char) :
    testingAssocCountersLookup (testingExtCoverReset cover).counters name =
      (testingAssocCountersLookup cover.counters name).map (fun _ => 0) := by
  unfold testingExtCoverReset
  exact testing_ext_zero_counters_lookup cover.counters name

theorem testing_ext_cover_reset_preserves (cover : TestingCover) :
    (testingExtCoverReset cover).mode = cover.mode ∧
    (testingExtCoverReset cover).blocks = cover.blocks ∧
    (testingExtCoverReset cover).coveredPackages = cover.coveredPackages ∧
    (testingExtCoverReset cover).active = cover.active := by
  simp [testingExtCoverReset]

def testingExtBlockPairs : List TestingCoverBlock → List Int → Int × Int
  | b :: bs, c :: cs =>
      let rest := testingExtBlockPairs bs cs
      (rest.1 + (if c > 0 then b.stmts else 0), rest.2 + b.stmts)
  | _, _ => (0, 0)

theorem testing_ext_block_pairs_nil_left (counters : List Int) :
    testingExtBlockPairs [] counters = (0, 0) := rfl

theorem testing_ext_block_pairs_nil_right (blocks : List TestingCoverBlock) :
    testingExtBlockPairs blocks [] = (0, 0) := by
  cases blocks <;> rfl

theorem testing_ext_block_pairs_single_positive (b : TestingCoverBlock) (c : Int)
    (h : c > 0) :
    testingExtBlockPairs [b] [c] = (b.stmts, b.stmts) := by
  simp [testingExtBlockPairs, h]

theorem testing_ext_block_pairs_single_nonpositive (b : TestingCoverBlock) (c : Int)
    (h : ¬ c > 0) :
    testingExtBlockPairs [b] [c] = (0, b.stmts) := by
  simp [testingExtBlockPairs, h]

theorem testing_ext_block_pairs_bounds (blocks : List TestingCoverBlock) :
    ∀ counters : List Int, (∀ b ∈ blocks, 0 ≤ b.stmts) →
      0 ≤ (testingExtBlockPairs blocks counters).1 ∧
      (testingExtBlockPairs blocks counters).1 ≤
        (testingExtBlockPairs blocks counters).2 ∧
      0 ≤ (testingExtBlockPairs blocks counters).2 := by
  induction blocks with
  | nil => intro counters _; simp [testingExtBlockPairs]
  | cons b bs ih =>
      intro counters h
      cases counters with
      | nil => simp [testingExtBlockPairs]
      | cons c cs =>
          have hb : 0 ≤ b.stmts := h b (by simp)
          have hbs : ∀ x ∈ bs, 0 ≤ x.stmts := by
            intro x hx
            exact h x (by simp [hx])
          have hih := ih cs hbs
          simp only [testingExtBlockPairs]
          by_cases hc : c > 0
          · simp only [hc, if_true]
            omega
          · simp only [hc, if_false]
            omega

def testingExtCoverageCountsFrom (cover : TestingCover) :
    List (List Char) → Int × Int
  | [] => (0, 0)
  | name :: rest =>
      let p := testingExtBlockPairs
        (testingAssocBlocksLookup cover.blocks name)
        (testingAssocCountersLookup cover.counters name)
      let q := testingExtCoverageCountsFrom cover rest
      (p.1 + q.1, p.2 + q.2)

def testingExtCoverageCounts (cover : TestingCover) : Int × Int :=
  testingExtCoverageCountsFrom cover cover.coveredPackages

theorem testing_ext_coverage_counts_from_nil (cover : TestingCover) :
    testingExtCoverageCountsFrom cover [] = (0, 0) := rfl

theorem testing_ext_coverage_register_single (name : List Char)
    (blocks : List TestingCoverBlock) (counters : List Int) :
    testingExtCoverageCounts
        (testingExtCoverRegister testingExtFreshCover name blocks counters) =
      testingExtBlockPairs blocks counters := by
  unfold testingExtCoverageCounts testingExtCoverageCountsFrom
    testingExtCoverRegister testingExtFreshCover
  simp only [List.nil_append,
    testing_assoc_blocks_lookup_set, testing_assoc_counters_lookup_set]
  simp [testingExtBlockPairs, testingExtCoverageCountsFrom]

theorem testing_ext_coverage_fresh :
    testingExtCoverageCounts testingExtFreshCover = (0, 0) := by
  simp [testingExtCoverageCounts, testingExtFreshCover, testingExtCoverageCountsFrom]

def testingExtCoverExample : TestingCover :=
  testingExtCoverRegister testingExtFreshCover (docStr "p")
    [testingCoverBlock 2, testingCoverBlock 4] [1, 0]

theorem testing_ext_cover_example_counts :
    testingExtCoverageCounts testingExtCoverExample = (2, 6) := by decide

def testingExtCoverage (cover : TestingCover) : Option (Int × Int) :=
  let counts := testingExtCoverageCounts cover
  if counts.2 = 0 then none else some counts

theorem testing_ext_coverage_zero_total (cover : TestingCover)
    (h : (testingExtCoverageCounts cover).2 = 0) :
    testingExtCoverage cover = none := by
  unfold testingExtCoverage
  simp [h]

theorem testing_ext_coverage_nonzero_total (cover : TestingCover)
    (h : (testingExtCoverageCounts cover).2 ≠ 0) :
    testingExtCoverage cover = some (testingExtCoverageCounts cover) := by
  unfold testingExtCoverage
  simp [h]

theorem testing_ext_coverage_examples :
    testingExtCoverage testingExtCoverExample = some (2, 6) ∧
    testingExtCoverage testingExtFreshCover = none := by decide

def testingExtAllocsPerRunResult (runs delta : Int) : Int × Int :=
  if runs ≤ 0 then (0, 1)
  else if delta < 0 then (0, 1)
  else (delta, runs)

theorem testing_ext_allocs_per_run_nonpos (runs delta : Int) (h : runs ≤ 0) :
    testingExtAllocsPerRunResult runs delta = (0, 1) := by
  unfold testingExtAllocsPerRunResult
  simp [h]

theorem testing_ext_allocs_per_run_negative_delta (runs delta : Int)
    (hr : 0 < runs) (hd : delta < 0) :
    testingExtAllocsPerRunResult runs delta = (0, 1) := by
  unfold testingExtAllocsPerRunResult
  have hnot : ¬ runs ≤ 0 := by omega
  simp [hnot, hd]

theorem testing_ext_allocs_per_run_nonnegative (runs delta : Int)
    (hr : 0 < runs) (hd : 0 ≤ delta) :
    testingExtAllocsPerRunResult runs delta = (delta, runs) := by
  unfold testingExtAllocsPerRunResult
  have hnot : ¬ runs ≤ 0 := by omega
  have hnotneg : ¬ delta < 0 := by omega
  simp [hnot, hnotneg]

theorem testing_ext_allocs_per_run_examples :
    testingExtAllocsPerRunResult 4 12 = (12, 4) ∧
    testingExtAllocsPerRunResult 0 12 = (0, 1) ∧
    testingExtAllocsPerRunResult 4 (-3) = (0, 1) := by decide

def testingExtSplitLinesAux (cur : List Char) : List Char → List (List Char)
  | [] => [cur.reverse]
  | c :: rest =>
      if c = '\n' then cur.reverse :: testingExtSplitLinesAux [] rest
      else testingExtSplitLinesAux (c :: cur) rest

def testingExtSplitLines (cs : List Char) : List (List Char) :=
  testingExtSplitLinesAux [] cs

def testingExtRemoveFirst (target : List Char) :
    List (List Char) → Option (List (List Char))
  | [] => none
  | x :: xs =>
      if x = target then some xs
      else
        match testingExtRemoveFirst target xs with
        | some rest => some (x :: rest)
        | none => none

def testingExtSameMultiset : List (List Char) → List (List Char) → Bool
  | [], ys => decide (ys = [])
  | x :: xs, ys =>
      match testingExtRemoveFirst x ys with
      | some rest => testingExtSameMultiset xs rest
      | none => false

theorem testing_ext_same_multiset_examples :
    testingExtSameMultiset (testingExtSplitLines (docStr "a\nb"))
      (testingExtSplitLines (docStr "b\na")) = true ∧
    testingExtSameMultiset (testingExtSplitLines (docStr "a\nb"))
      (testingExtSplitLines (docStr "a\nb")) = true ∧
    testingExtSameMultiset (testingExtSplitLines (docStr "a\na"))
      (testingExtSplitLines (docStr "a\na")) = true ∧
    testingExtSameMultiset (testingExtSplitLines (docStr "a\nb"))
      (testingExtSplitLines (docStr "a\nc")) = false ∧
    testingExtSameMultiset (testingExtSplitLines (docStr "a\na"))
      (testingExtSplitLines (docStr "a\nb")) = false := by decide

def testingExtExamplePasses (ex : InternalExample) (outputText : List Char) :
    Bool :=
  if ex.output.length > 0 ∧ outputText.length > 0 then
    if ex.unordered then
      testingExtSameMultiset (testingExtSplitLines ex.output)
        (testingExtSplitLines outputText)
    else decide (outputText = ex.output)
  else true

theorem testing_ext_example_passes_empty_output (ex : InternalExample)
    (outputText : List Char) (h : ex.output = []) :
    testingExtExamplePasses ex outputText = true := by
  unfold testingExtExamplePasses
  simp [h]

theorem testing_ext_example_passes_empty_actual (ex : InternalExample)
    (outputText : List Char) (h : outputText = []) :
    testingExtExamplePasses ex outputText = true := by
  unfold testingExtExamplePasses
  simp [h]

theorem testing_ext_example_passes_ordered_same (ex : InternalExample)
    (h : ex.unordered = false) :
    testingExtExamplePasses ex ex.output = true := by
  unfold testingExtExamplePasses
  by_cases hcond : ex.output.length > 0 ∧ ex.output.length > 0
  · simp [hcond, h]
  · have houtlen : ex.output.length = 0 := by omega
    have hnil : ex.output = [] := List.eq_nil_of_length_eq_zero houtlen
    simp [hnil]

theorem testing_ext_example_passes_unordered_multiset
    (name : List Char) (output actual : List Char)
    (h : testingExtSameMultiset (testingExtSplitLines output)
      (testingExtSplitLines actual) = true) :
    testingExtExamplePasses
        { name := name, f := fun _ => (), output := output, unordered := true }
        actual = true := by
  unfold testingExtExamplePasses
  by_cases hcond : output.length > 0 ∧ actual.length > 0
  · simp [hcond, h]
  · simp [hcond]

theorem testing_ext_example_passes_ordered_different (name : List Char)
    (output actual : List Char) (hout : 0 < output.length)
    (hact : 0 < actual.length) (hne : actual ≠ output) :
    testingExtExamplePasses
        { name := name, f := fun _ => (), output := output, unordered := false }
        actual = false := by
  unfold testingExtExamplePasses
  have hcond : output.length > 0 ∧ actual.length > 0 := ⟨hout, hact⟩
  simp [hcond, hne]

def testingExtExampleABC : InternalExample :=
  testingExtInternalExample (docStr "e") (fun _ => ()) (docStr "a\nb") true

theorem testing_ext_example_passes_examples :
    testingExtExamplePasses testingExtExampleABC (docStr "b\na") = true ∧
    testingExtExamplePasses testingExtExampleABC (docStr "a\nb") = true ∧
    testingExtExamplePasses testingExtExampleABC (docStr "a\nc") = false ∧
    testingExtExamplePasses testingExtExampleABC (docStr "a\nb\nc") = false ∧
    testingExtExamplePasses
      { name := docStr "o", f := fun _ => (), output := docStr "ab",
        unordered := false } (docStr "ab") = true ∧
    testingExtExamplePasses
      { name := docStr "o", f := fun _ => (), output := docStr "ab",
        unordered := false } (docStr "cd") = false := by decide

def testingExtRunExamples : List InternalExample → List Char → Bool
  | [], _ => true
  | ex :: rest, outputText =>
      if testingExtExamplePasses ex outputText then
        testingExtRunExamples rest outputText
      else false

theorem testing_ext_run_examples_nil (outputText : List Char) :
    testingExtRunExamples [] outputText = true := rfl

theorem testing_ext_run_examples_cons (ex : InternalExample)
    (rest : List InternalExample) (outputText : List Char) :
    testingExtRunExamples (ex :: rest) outputText =
      if testingExtExamplePasses ex outputText then
        testingExtRunExamples rest outputText
      else false := rfl

theorem testing_ext_run_examples_true_iff (examples : List InternalExample)
    (outputText : List Char) :
    testingExtRunExamples examples outputText = true ↔
      ∀ ex ∈ examples,
        testingExtExamplePasses ex outputText = true := by
  induction examples with
  | nil => simp [testingExtRunExamples]
  | cons ex rest ih =>
      by_cases hp : testingExtExamplePasses ex outputText = true
      · simp [testingExtRunExamples, hp, ih]
      · have hpf : testingExtExamplePasses ex outputText = false := by
          cases hv : testingExtExamplePasses ex outputText <;> simp_all
        simp [testingExtRunExamples, hpf]

structure TestingF where
  seeds : List (List Int)
  hasFuzzFunc : Bool
  deriving DecidableEq

def testingExtFFAdd (f : TestingF) (values : List Int) : TestingF :=
  { f with seeds := f.seeds ++ [values] }

def testingExtFFuzz (f : TestingF) : TestingF :=
  { f with hasFuzzFunc := true }

def testingExtFHasFuzzTarget (f : TestingF) : Bool := f.hasFuzzFunc

theorem testing_ext_f_add_appends (f : TestingF) (values : List Int) :
    (testingExtFFAdd f values).seeds = f.seeds ++ [values] := rfl

theorem testing_ext_f_fuzz_sets_flag (f : TestingF) :
    testingExtFHasFuzzTarget (testingExtFFuzz f) = true := rfl


/-! ## `hashif.x` — hash interface records, FNV-1a digest and XOF helpers -/

/-- 64-bit all-ones mask used by the source's `&` shifts/masks. -/
def hashifMask64 : Nat := 2 ^ 64 - 1

/-- FNV-1a 64-bit fold model matching `hash.fnv1a_64` used by hashif. -/
def hashifDigestGo (init : Nat) (data : List Nat) : Nat :=
  data.foldl
    (fun st b => ((st ^^^ (b &&& 255)) * 1099511628211) &&& hashifMask64)
    init

def hashifDigest (data : List Nat) : Nat :=
  hashifDigestGo 14695981039346656037 data

theorem hashif_digest_go_nil (init : Nat) :
    hashifDigestGo init [] = init := rfl

theorem hashif_digest_go_cons (init b : Nat) (rest : List Nat) :
    hashifDigestGo init (b :: rest) =
      hashifDigestGo
        (((init ^^^ (b &&& 255)) * 1099511628211) &&& hashifMask64) rest := rfl

theorem hashif_digest_append (a b : List Nat) :
    hashifDigest (a ++ b) = hashifDigestGo (hashifDigest a) b := by
  unfold hashifDigest hashifDigestGo
  rw [List.foldl_append]

theorem hashif_digest_go_lt (data : List Nat) :
    ∀ init : Nat, init < 2 ^ 64 → hashifDigestGo init data < 2 ^ 64 := by
  induction data with
  | nil => intro init hinit; exact hinit
  | cons b rest ih =>
      intro init hinit
      rw [hashif_digest_go_cons]
      apply ih
      unfold hashifMask64
      rw [Nat.and_two_pow_sub_one_eq_mod]
      exact Nat.mod_lt _ (by decide)

theorem hashif_digest_lt (data : List Nat) :
    hashifDigest data < 2 ^ 64 := by
  unfold hashifDigest
  exact hashif_digest_go_lt data 14695981039346656037 (by decide)

theorem hashif_digest_examples :
    hashifDigest [] = 0xcbf29ce484222325 ∧
    hashifDigest [97] = 0xaf63dc4c8601ec8c := by decide

/-- Source's little-endian byte-extraction loop `while i < count { append(v & 255); v >>= 8 }`. -/
def hashifLowBytesAux (v : Nat) : Nat → List Nat → List Nat
  | 0, out => out
  | n + 1, out =>
      hashifLowBytesAux (v / 256) n (out ++ [v % 256])

def hashifLowBytes (v n : Nat) : List Nat :=
  hashifLowBytesAux v n []

theorem hashif_low_bytes_aux_length (n : Nat) :
    ∀ (v : Nat) (out : List Nat),
      (hashifLowBytesAux v n out).length = out.length + n := by
  induction n with
  | zero => intro v out; rfl
  | succ n ih =>
      intro v out
      simp only [hashifLowBytesAux]
      rw [ih]
      simp only [List.length_append, List.length_singleton]
      omega

theorem hashif_low_bytes_length (v n : Nat) :
    (hashifLowBytes v n).length = n := by
  unfold hashifLowBytes
  rw [hashif_low_bytes_aux_length]
  simp

theorem hashif_low_bytes_aux_lt (n : Nat) :
    ∀ (v : Nat) (out : List Nat),
      (∀ b ∈ out, b < 256) →
      ∀ b ∈ hashifLowBytesAux v n out, b < 256 := by
  induction n with
  | zero => intro v out h; exact h
  | succ n ih =>
      intro v out h b hb
      simp only [hashifLowBytesAux] at hb
      apply ih (v / 256) (out ++ [v % 256]) ?_ b hb
      intro x hx
      rcases List.mem_append.mp hx with hx | hx
      · exact h x hx
      · have hx' : x = v % 256 := by simpa using hx
        subst hx'
        exact Nat.mod_lt _ (by decide)

theorem hashif_low_bytes_lt (v n b : Nat) (hb : b ∈ hashifLowBytes v n) :
    b < 256 := by
  unfold hashifLowBytes at hb
  exact hashif_low_bytes_aux_lt n v [] (by simp) b hb

theorem hashif_low_bytes_examples :
    hashifLowBytes 0x8844 2 = [0x44, 0x88] ∧
    hashifLowBytes 0x0102030405060708 8 = [8, 7, 6, 5, 4, 3, 2, 1] ∧
    hashifLowBytes 0 3 = [0, 0, 0] := by decide

/-- Fixed sum truncation: return the low `size` bytes (prefix of the
    little-endian digest) when `0 < size < out.length`. -/
def hashifTakeLow (out : List Nat) (size : Int) : List Nat :=
  if size > 0 ∧ (out.length : Int) > size then
    out.take size.toNat
  else out

theorem hashif_take_low_no_trunc (out : List Nat) (size : Int)
    (h : ¬ (size > 0 ∧ (out.length : Int) > size)) :
    hashifTakeLow out size = out := by
  unfold hashifTakeLow
  simp [h]

theorem hashif_take_low_length (out : List Nat) (size : Int)
    (h0 : 0 < size) (hlt : size < (out.length : Int)) :
    (hashifTakeLow out size).length = size.toNat := by
  unfold hashifTakeLow
  have hcond : size > 0 ∧ (out.length : Int) > size := ⟨h0, hlt⟩
  rw [if_pos hcond]
  rw [List.length_take]
  omega

theorem hashif_take_low_length_full (out : List Nat) (size : Int)
    (h : ¬ (size > 0 ∧ (out.length : Int) > size)) :
    (hashifTakeLow out size).length = out.length := by
  rw [hashif_take_low_no_trunc out size h]

/-- Hash sum bytes for a 64-bit digest and declared digest size. -/
def hashifSumBytes (digest : Nat) (size : Int) : List Nat :=
  hashifTakeLow (hashifLowBytes digest 8) size

theorem hashif_sum_bytes_length (digest : Nat) (size : Int)
    (h0 : 0 < size) (hlt : size < 8) :
    (hashifSumBytes digest size).length = size.toNat := by
  unfold hashifSumBytes
  apply hashif_take_low_length
  · exact h0
  · rw [hashif_low_bytes_length]
    exact hlt

theorem hashif_sum_bytes_full_ge_eight (digest : Nat) (size : Int)
    (h : size ≥ 8) :
    hashifSumBytes digest size = hashifLowBytes digest 8 := by
  unfold hashifSumBytes
  apply hashif_take_low_no_trunc
  intro hc
  rw [hashif_low_bytes_length] at hc
  omega

theorem hashif_sum_bytes_nonpositive (digest : Nat) (size : Int)
    (h : size ≤ 0) :
    hashifSumBytes digest size = hashifLowBytes digest 8 := by
  unfold hashifSumBytes
  apply hashif_take_low_no_trunc
  intro hc
  omega

theorem hashif_sum_bytes_lt (digest : Nat) (size : Int) (b : Nat)
    (hb : b ∈ hashifSumBytes digest size) :
    b < 256 := by
  unfold hashifSumBytes at hb
  unfold hashifTakeLow at hb
  by_cases hc : size > 0 ∧ ((hashifLowBytes digest 8).length : Int) > size
  · simp only [hc, if_true] at hb
    have hsub : b ∈ hashifLowBytes digest 8 :=
      List.mem_of_mem_take hb
    exact hashif_low_bytes_lt digest 8 b hsub
  · simp only [hc, if_false] at hb
    exact hashif_low_bytes_lt digest 8 b hb

theorem hashif_sum_bytes_trunc_eq_take (digest : Nat) (size : Int)
    (h0 : 0 < size) (hlt : size < 8) :
    hashifSumBytes digest size = (hashifLowBytes digest 8).take size.toNat := by
  unfold hashifSumBytes hashifTakeLow
  have hlen : (hashifLowBytes digest 8).length = 8 := hashif_low_bytes_length digest 8
  have hcond : size > 0 ∧ ((hashifLowBytes digest 8).length : Int) > size := by
    rw [hlen]; omega
  rw [if_pos hcond]

/-- Fixed: a size-4 sum takes the low four little-endian bytes. -/
theorem hashif_sum_size_four_low_bytes :
    hashifSumBytes (hashifDigest []) 4 = [0x25, 0x23, 0x22, 0x84] ∧
    hashifSumBytes (hashifDigest []) 4 = hashifLowBytes (hashifDigest []) 4 := by
  decide

structure HashState where
  data : List Nat
  block_size : Int
  size : Int
  deriving DecidableEq

structure Hash32State where
  data : List Nat
  block_size : Int
  size : Int
  deriving DecidableEq

structure Hash64State where
  data : List Nat
  block_size : Int
  size : Int
  deriving DecidableEq

structure XofState where
  data : List Nat
  block_size : Int
  read_pos : Int
  deriving DecidableEq

structure Cloner where
  source : HashState
  deriving DecidableEq

def hashifHashBlockSize (state : HashState) : Int := state.block_size

theorem hashif_hash_block_size_spec (state : HashState) :
    hashifHashBlockSize state = state.block_size := rfl

def hashifHashSize (state : HashState) : Int := state.size

theorem hashif_hash_size_spec (state : HashState) :
    hashifHashSize state = state.size := rfl

def hashifHashReset (state : HashState) : HashState :=
  { state with data := [] }

theorem hashif_hash_reset_data (state : HashState) :
    (hashifHashReset state).data = [] := rfl

theorem hashif_hash_reset_preserves (state : HashState) :
    (hashifHashReset state).block_size = state.block_size ∧
    (hashifHashReset state).size = state.size := by
  constructor <;> rfl

theorem hashif_hash_reset_idempotent (state : HashState) :
    hashifHashReset (hashifHashReset state) = hashifHashReset state := by
  cases state
  rfl

/-- `hashif_hash_write`: mutating append returns `Result.ok(data.length)`. -/
def hashifHashWrite (state : HashState) (data : List Nat) : HashState × Nat :=
  ({ state with data := state.data ++ data }, data.length)

theorem hashif_hash_write_data (state : HashState) (data : List Nat) :
    (hashifHashWrite state data).1.data = state.data ++ data := rfl

theorem hashif_hash_write_length (state : HashState) (data : List Nat) :
    (hashifHashWrite state data).2 = data.length := rfl

theorem hashif_hash_write_preserves (state : HashState) (data : List Nat) :
    (hashifHashWrite state data).1.block_size = state.block_size ∧
    (hashifHashWrite state data).1.size = state.size := by
  constructor <;> rfl

theorem hashif_hash_write_data_length (state : HashState) (data : List Nat) :
    (hashifHashWrite state data).1.data.length = state.data.length + data.length := by
  simp [hashifHashWrite]

def hashifHashSum (state : HashState) : List Nat :=
  hashifSumBytes (hashifDigest state.data) state.size

def hashifHashSum32 (state : HashState) : Nat :=
  hashifDigest state.data &&& 0xffffffff

def hashifHashSum64 (state : HashState) : Nat :=
  hashifDigest state.data

theorem hashif_hash_sum32_lt (state : HashState) :
    hashifHashSum32 state < 2 ^ 32 := by
  unfold hashifHashSum32
  change (hashifDigest state.data &&& (2 ^ 32 - 1)) < 2 ^ 32
  rw [Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem hashif_hash_sum64_lt (state : HashState) :
    hashifHashSum64 state < 2 ^ 64 := by
  unfold hashifHashSum64
  exact hashif_digest_lt state.data

theorem hashif_hash_sum32_eq_mod (state : HashState) :
    hashifHashSum32 state = hashifHashSum64 state % 2 ^ 32 := by
  unfold hashifHashSum32 hashifHashSum64
  rw [show (4294967295 : Nat) = 2 ^ 32 - 1 by decide,
    Nat.and_two_pow_sub_one_eq_mod]

theorem hashif_hash_write_sum64 (state : HashState) (data : List Nat) :
    hashifHashSum64 (hashifHashWrite state data).1 =
      hashifDigestGo (hashifDigest state.data) data := by
  unfold hashifHashSum64
  rw [hashif_hash_write_data, hashif_digest_append]

def hashifHash32BlockSize (state : Hash32State) : Int := state.block_size

theorem hashif_hash32_block_size_spec (state : Hash32State) :
    hashifHash32BlockSize state = state.block_size := rfl

def hashifHash32Size (state : Hash32State) : Int := state.size

theorem hashif_hash32_size_spec (state : Hash32State) :
    hashifHash32Size state = state.size := rfl

def hashifHash32Reset (state : Hash32State) : Hash32State :=
  { state with data := [] }

theorem hashif_hash32_reset_data (state : Hash32State) :
    (hashifHash32Reset state).data = [] := rfl

theorem hashif_hash32_reset_preserves (state : Hash32State) :
    (hashifHash32Reset state).block_size = state.block_size ∧
    (hashifHash32Reset state).size = state.size := by
  constructor <;> rfl

def hashifHash32Write (state : Hash32State) (data : List Nat) :
    Hash32State × Nat :=
  ({ state with data := state.data ++ data }, data.length)

theorem hashif_hash32_write_data (state : Hash32State) (data : List Nat) :
    (hashifHash32Write state data).1.data = state.data ++ data := rfl

theorem hashif_hash32_write_length (state : Hash32State) (data : List Nat) :
    (hashifHash32Write state data).2 = data.length := rfl

def hashifHash32Sum32 (state : Hash32State) : Nat :=
  hashifDigest state.data &&& 0xffffffff

def hashifHash32Sum (state : Hash32State) : List Nat :=
  hashifLowBytes (hashifHash32Sum32 state) 4

theorem hashif_hash32_sum32_lt (state : Hash32State) :
    hashifHash32Sum32 state < 2 ^ 32 := by
  unfold hashifHash32Sum32
  change (hashifDigest state.data &&& (2 ^ 32 - 1)) < 2 ^ 32
  rw [Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem hashif_hash32_sum_length (state : Hash32State) :
    (hashifHash32Sum state).length = 4 := by
  unfold hashifHash32Sum
  rw [hashif_low_bytes_length]

theorem hashif_hash32_sum_lt (state : Hash32State) (b : Nat)
    (hb : b ∈ hashifHash32Sum state) : b < 256 := by
  unfold hashifHash32Sum at hb
  exact hashif_low_bytes_lt _ 4 b hb

theorem hashif_hash32_sum_empty :
    hashifHash32Sum { data := [], block_size := 64, size := 4 } =
      [0x25, 0x23, 0x22, 0x84] := by decide

def hashifHash64BlockSize (state : Hash64State) : Int := state.block_size

theorem hashif_hash64_block_size_spec (state : Hash64State) :
    hashifHash64BlockSize state = state.block_size := rfl

def hashifHash64Size (state : Hash64State) : Int := state.size

theorem hashif_hash64_size_spec (state : Hash64State) :
    hashifHash64Size state = state.size := rfl

def hashifHash64Reset (state : Hash64State) : Hash64State :=
  { state with data := [] }

theorem hashif_hash64_reset_data (state : Hash64State) :
    (hashifHash64Reset state).data = [] := rfl

theorem hashif_hash64_reset_preserves (state : Hash64State) :
    (hashifHash64Reset state).block_size = state.block_size ∧
    (hashifHash64Reset state).size = state.size := by
  constructor <;> rfl

def hashifHash64Write (state : Hash64State) (data : List Nat) :
    Hash64State × Nat :=
  ({ state with data := state.data ++ data }, data.length)

theorem hashif_hash64_write_data (state : Hash64State) (data : List Nat) :
    (hashifHash64Write state data).1.data = state.data ++ data := rfl

theorem hashif_hash64_write_length (state : Hash64State) (data : List Nat) :
    (hashifHash64Write state data).2 = data.length := rfl

def hashifHash64Sum64 (state : Hash64State) : Nat :=
  hashifDigest state.data

def hashifHash64Sum (state : Hash64State) : List Nat :=
  hashifLowBytes (hashifHash64Sum64 state) 8

theorem hashif_hash64_sum64_lt (state : Hash64State) :
    hashifHash64Sum64 state < 2 ^ 64 := by
  unfold hashifHash64Sum64
  exact hashif_digest_lt state.data

theorem hashif_hash64_sum_length (state : Hash64State) :
    (hashifHash64Sum state).length = 8 := by
  unfold hashifHash64Sum
  rw [hashif_low_bytes_length]

theorem hashif_hash64_sum_lt (state : Hash64State) (b : Nat)
    (hb : b ∈ hashifHash64Sum state) : b < 256 := by
  unfold hashifHash64Sum at hb
  exact hashif_low_bytes_lt _ 8 b hb

theorem hashif_hash64_sum_empty :
    hashifHash64Sum { data := [], block_size := 64, size := 8 } =
      [0x25, 0x23, 0x22, 0x84, 0xe4, 0x9c, 0xf2, 0xcb] := by decide

def hashifXofWrite (state : XofState) (data : List Nat) : XofState × Nat :=
  ({ state with data := state.data ++ data }, data.length)

theorem hashif_xof_write_data (state : XofState) (data : List Nat) :
    (hashifXofWrite state data).1.data = state.data ++ data := rfl

theorem hashif_xof_write_length (state : XofState) (data : List Nat) :
    (hashifXofWrite state data).2 = data.length := rfl

theorem hashif_xof_write_preserves (state : XofState) (data : List Nat) :
    (hashifXofWrite state data).1.block_size = state.block_size ∧
    (hashifXofWrite state data).1.read_pos = state.read_pos := by
  constructor <;> rfl

/-- Fixed XOF read: stream position is derived from `read_pos mod 8`
    (normalized to `[0, 8)`), and bytes wrap modulo the 8-byte digest. -/
def hashifXofOffset (readPos : Int) : Nat :=
  let rem := readPos.tmod 8
  (if rem < 0 then rem + 8 else rem).toNat

def hashifXofFillAt (digest : Nat) (offset : Nat) : Nat → List Nat → List Nat
  | 0, out => out
  | n + 1, out =>
      hashifXofFillAt digest offset n
        (listSet out n ((digest / 256 ^ ((offset + n) % 8)) % 256))

theorem hashif_xof_fill_length (digest : Nat) (offset n : Nat) :
    ∀ out : List Nat,
      (hashifXofFillAt digest offset n out).length = out.length := by
  induction n with
  | zero => intro out; rfl
  | succ n ih =>
      intro out
      simp only [hashifXofFillAt]
      rw [ih, listSet_length]

structure HashifXofReadResult where
  count : Nat
  state : XofState
  out : List Nat
  deriving DecidableEq

/-- `hashif_xof_read`: digest is recomputed from `state.data` each call,
    writes `count = min(out.length, 8)` bytes starting at the normalized
    `read_pos mod 8`, and increments `read_pos` by `count`. -/
def hashifXofRead (state : XofState) (out : List Nat) :
    HashifXofReadResult :=
  let digest := hashifDigest state.data
  let count := min out.length 8
  let offset := hashifXofOffset state.read_pos
  { count := count,
    state := { state with read_pos := state.read_pos + (count : Int) },
    out := hashifXofFillAt digest offset count out }

theorem hashif_xof_read_count_eq_min (state : XofState) (out : List Nat) :
    (hashifXofRead state out).count = min out.length 8 := rfl

theorem hashif_xof_read_count_le_eight (state : XofState) (out : List Nat) :
    (hashifXofRead state out).count ≤ 8 := by
  rw [hashif_xof_read_count_eq_min]
  exact Nat.min_le_right _ _

theorem hashif_xof_read_count_le_length (state : XofState) (out : List Nat) :
    (hashifXofRead state out).count ≤ out.length := by
  rw [hashif_xof_read_count_eq_min]
  exact Nat.min_le_left _ _

theorem hashif_xof_read_count_empty (state : XofState) :
    (hashifXofRead state []).count = 0 := by
  simp [hashifXofRead]

theorem hashif_xof_read_count_large (state : XofState) (out : List Nat)
    (h : 8 ≤ out.length) :
    (hashifXofRead state out).count = 8 := by
  rw [hashif_xof_read_count_eq_min]
  omega

theorem hashif_xof_read_out_length (state : XofState) (out : List Nat) :
    (hashifXofRead state out).out.length = out.length := by
  unfold hashifXofRead
  exact hashif_xof_fill_length _ _ _ out

theorem hashif_xof_read_advances (state : XofState) (out : List Nat) :
    (hashifXofRead state out).state.read_pos =
      state.read_pos + ((hashifXofRead state out).count : Int) := rfl

theorem hashif_xof_read_preserves_data (state : XofState) (out : List Nat) :
    (hashifXofRead state out).state.data = state.data ∧
    (hashifXofRead state out).state.block_size = state.block_size := by
  constructor <;> rfl

theorem hashif_xof_read_uses_offset (state : XofState) (rp : Int) (out : List Nat) :
    (hashifXofRead { state with read_pos := rp } out).out =
      hashifXofFillAt (hashifDigest state.data) (hashifXofOffset rp)
        (min out.length 8) out := rfl

theorem hashif_xof_read_sequential_high_bytes :
    (hashifXofRead { data := [], block_size := 64, read_pos := 0 }
      [0, 0, 0, 0]).out = [0x25, 0x23, 0x22, 0x84] ∧
    (hashifXofRead
      (hashifXofRead { data := [], block_size := 64, read_pos := 0 }
        [0, 0, 0, 0]).state [0, 0, 0, 0]).out =
      [0xe4, 0x9c, 0xf2, 0xcb] := by decide

theorem hashif_xof_read_examples :
    (hashifXofRead { data := [], block_size := 64, read_pos := 0 } [0, 0]).out =
      [0x25, 0x23] ∧
    (hashifXofRead { data := [], block_size := 64, read_pos := 0 } [0, 0]).state.read_pos = 2 ∧
    (hashifXofRead
      (hashifXofRead { data := [], block_size := 64, read_pos := 0 } [0, 0]).state
      [0, 0]).out = [0x22, 0x84] ∧
    (hashifXofRead
      (hashifXofRead { data := [], block_size := 64, read_pos := 0 } [0, 0]).state
      [0, 0]).state.read_pos = 4 ∧
    (hashifXofRead { data := [], block_size := 64, read_pos := 8 }
      [0, 0, 0, 0]).out = [0x25, 0x23, 0x22, 0x84] ∧
    (hashifXofRead { data := [], block_size := 64, read_pos := 4 }
      [0, 0, 0, 0]).out = [0xe4, 0x9c, 0xf2, 0xcb] ∧
    (hashifXofRead { data := [], block_size := 64, read_pos := -2 }
      [0, 0]).out = [0xf2, 0xcb] := by decide

def hashifClonerClone (cloner : Cloner) : HashState :=
  { data := cloner.source.data,
    block_size := cloner.source.block_size,
    size := cloner.source.size }

theorem hashif_cloner_clone_eq (cloner : Cloner) :
    hashifClonerClone cloner = cloner.source := by
  cases cloner
  rfl

theorem hashif_cloner_clone_fields (cloner : Cloner) :
    (hashifClonerClone cloner).data = cloner.source.data ∧
    (hashifClonerClone cloner).block_size = cloner.source.block_size ∧
    (hashifClonerClone cloner).size = cloner.source.size := by
  simp [hashifClonerClone]

def hashifClonerBlockSize (cloner : Cloner) : Int :=
  cloner.source.block_size

def hashifClonerSize (cloner : Cloner) : Int :=
  cloner.source.size

theorem hashif_cloner_accessors (cloner : Cloner) :
    hashifClonerBlockSize cloner = cloner.source.block_size ∧
    hashifClonerSize cloner = cloner.source.size := by
  constructor <;> rfl

def hashifClonerReset (cloner : Cloner) : Cloner :=
  { source := { cloner.source with data := [] } }

theorem hashif_cloner_reset_data (cloner : Cloner) :
    (hashifClonerReset cloner).source.data = [] := rfl

theorem hashif_cloner_reset_preserves (cloner : Cloner) :
    (hashifClonerReset cloner).source.block_size = cloner.source.block_size ∧
    (hashifClonerReset cloner).source.size = cloner.source.size ∧
    hashifClonerBlockSize (hashifClonerReset cloner) = cloner.source.block_size ∧
    hashifClonerSize (hashifClonerReset cloner) = cloner.source.size := by
  constructor
  · rfl
  constructor
  · rfl
  constructor <;> rfl

def hashifClonerWrite (cloner : Cloner) (data : List Nat) : Cloner × Nat :=
  let w := hashifHashWrite cloner.source data
  ({ source := w.1 }, w.2)

theorem hashif_cloner_write_data (cloner : Cloner) (data : List Nat) :
    (hashifClonerWrite cloner data).1.source.data =
      cloner.source.data ++ data := rfl

theorem hashif_cloner_write_length (cloner : Cloner) (data : List Nat) :
    (hashifClonerWrite cloner data).2 = data.length := rfl

theorem hashif_cloner_write_preserves (cloner : Cloner) (data : List Nat) :
    (hashifClonerWrite cloner data).1.source.block_size =
      cloner.source.block_size ∧
    (hashifClonerWrite cloner data).1.source.size = cloner.source.size := by
  constructor <;> rfl

def hashifClonerSum (cloner : Cloner) : List Nat :=
  hashifHashSum cloner.source

theorem hashif_cloner_sum_spec (cloner : Cloner) :
    hashifClonerSum cloner = hashifHashSum cloner.source := rfl

def hashifNewHash : HashState :=
  { data := [], block_size := 64, size := 8 }

def hashifNewHash32 : Hash32State :=
  { data := [], block_size := 64, size := 4 }

def hashifNewHash64 : Hash64State :=
  { data := [], block_size := 64, size := 8 }

def hashifNewXof : XofState :=
  { data := [], block_size := 64, read_pos := 0 }

def hashifNewCloner (state : HashState) : Cloner :=
  { source := state }

theorem hashif_new_fields :
    hashifNewHash.data = [] ∧ hashifNewHash.block_size = 64 ∧
    hashifNewHash.size = 8 ∧
    hashifNewHash32.data = [] ∧ hashifNewHash32.block_size = 64 ∧
    hashifNewHash32.size = 4 ∧
    hashifNewHash64.data = [] ∧ hashifNewHash64.block_size = 64 ∧
    hashifNewHash64.size = 8 ∧
    hashifNewXof.data = [] ∧ hashifNewXof.block_size = 64 ∧
    hashifNewXof.read_pos = 0 := by decide

theorem hashif_new_cloner_roundtrip (state : HashState) :
    hashifClonerClone (hashifNewCloner state) = state := by
  rfl


/-! ## `jsonio.x` — JSON helper surface: whitespace, compact, indent, escape, tokens -/

theorem list_takeWhile_length_le {α : Type} (p : α → Bool) :
    ∀ l : List α, (l.takeWhile p).length ≤ l.length
  | [] => by simp
  | a :: as => by
      unfold List.takeWhile
      by_cases hp : p a = true
      · simp only [hp, if_true]
        have ih := list_takeWhile_length_le p as
        simp only [List.length_cons]
        omega
      · simp [hp]

theorem list_takeWhile_nil_of_all_false {α : Type} (p : α → Bool) :
    ∀ l : List α, (∀ x ∈ l, p x = false) → l.takeWhile p = []
  | [], _ => rfl
  | a :: as, h => by
      have ha : p a = false := h a (by simp)
      simp [List.takeWhile, ha]

structure JsonSyntaxError where
  offset : Int
  message : List Char
  deriving DecidableEq

structure JsonDecodeState where
  text : List Char
  length : Nat
  pos : Nat
  offset : Nat
  deriving DecidableEq

structure JsonStreamToken where
  kind : Int
  text : List Char
  offset : Int
  deriving DecidableEq

def JSONIO_DELIM_LEFT : Int := 1
def JSONIO_DELIM_RIGHT : Int := 2
def JSONIO_TOKEN_STRING : Int := 3
def JSONIO_TOKEN_NUMBER : Int := 4
def JSONIO_TOKEN_BOOL : Int := 5
def JSONIO_TOKEN_NULL : Int := 6

theorem jsonio_constants_distinct :
    JSONIO_DELIM_LEFT = 1 ∧ JSONIO_DELIM_RIGHT = 2 ∧
    JSONIO_TOKEN_STRING = 3 ∧ JSONIO_TOKEN_NUMBER = 4 ∧
    JSONIO_TOKEN_BOOL = 5 ∧ JSONIO_TOKEN_NULL = 6 := by decide

def jsonioIsSpace (c : Char) : Bool :=
  decide (c = ' ' ∨ c = '\t' ∨ c = '\n' ∨ c = '\r')

theorem jsonio_is_space_iff (c : Char) :
    jsonioIsSpace c = true ↔
      c = ' ' ∨ c = '\t' ∨ c = '\n' ∨ c = '\r' := by
  unfold jsonioIsSpace
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem jsonio_is_space_examples :
    jsonioIsSpace ' ' = true ∧ jsonioIsSpace '\t' = true ∧
    jsonioIsSpace '\n' = true ∧ jsonioIsSpace '\r' = true ∧
    jsonioIsSpace 'a' = false ∧ jsonioIsSpace '"' = false := by decide

def jsonioIsDigit (c : Char) : Bool :=
  decide ('0'.toNat ≤ c.toNat ∧ c.toNat ≤ '9'.toNat)

theorem jsonio_is_digit_iff (c : Char) :
    jsonioIsDigit c = true ↔ '0'.toNat ≤ c.toNat ∧ c.toNat ≤ '9'.toNat := by
  unfold jsonioIsDigit
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem jsonio_is_digit_examples :
    jsonioIsDigit '0' = true ∧ jsonioIsDigit '9' = true ∧
    jsonioIsDigit '5' = true ∧ jsonioIsDigit 'a' = false ∧
    jsonioIsDigit '-' = false ∧ jsonioIsDigit '.' = false := by decide

/-- Source slice `text[from start until p]`. -/
def jsonioSlice (s : List Char) (start p : Nat) : List Char :=
  (s.drop start).take (p - start)

theorem jsonio_slice_length_le (s : List Char) (start p : Nat) :
    (jsonioSlice s start p).length ≤ p - start := by
  unfold jsonioSlice
  rw [List.length_take]
  exact Nat.min_le_left _ _

theorem jsonio_slice_length_le_source (s : List Char) (start p : Nat) :
    (jsonioSlice s start p).length ≤ s.length := by
  unfold jsonioSlice
  have h : ((s.drop start).take (p - start)).length ≤ (s.drop start).length := by
    rw [List.length_take]
    exact Nat.min_le_right _ _
  rw [List.length_drop] at h
  omega

theorem jsonio_slice_examples :
    jsonioSlice ['a', 'b', 'c', 'd'] 1 3 = ['b', 'c'] ∧
    jsonioSlice ['a', 'b', 'c'] 0 3 = ['a', 'b', 'c'] ∧
    jsonioSlice ['a', 'b'] 2 2 = [] := by decide

/-- Character lookup respecting the record's declared `length`. -/
def jsonioAt (state : JsonDecodeState) (i : Nat) : Option Char :=
  if i < state.length then state.text[i]? else none

theorem jsonio_at_eq_if (state : JsonDecodeState) (i : Nat) :
    jsonioAt state i =
      (if i < state.length then state.text[i]? else none) := rfl

/-- Whitespace skipping loop; implemented with `takeWhile` on the declared
    length prefix, stopping at whitespace only. -/
def jsonioSkipSpaceFrom (text : List Char) (length pos : Nat) : Nat :=
  pos + (((text.take length).drop pos).takeWhile jsonioIsSpace).length

def jsonioSkipSpace (state : JsonDecodeState) : Nat :=
  jsonioSkipSpaceFrom state.text state.length state.pos

theorem jsonio_skip_space_from_ge (text : List Char) (length pos : Nat) :
    pos ≤ jsonioSkipSpaceFrom text length pos := by
  unfold jsonioSkipSpaceFrom
  omega

theorem jsonio_skip_space_ge (state : JsonDecodeState) :
    state.pos ≤ jsonioSkipSpace state :=
  jsonio_skip_space_from_ge state.text state.length state.pos

theorem jsonio_skip_space_from_ge_length (text : List Char) (length pos : Nat)
    (h : length ≤ pos) :
    jsonioSkipSpaceFrom text length pos = pos := by
  unfold jsonioSkipSpaceFrom
  have hlen : (text.take length).length ≤ pos := by
    rw [List.length_take]
    omega
  have hnil : (text.take length).drop pos = [] := List.drop_eq_nil_of_le hlen
  simp [hnil]

theorem jsonio_skip_space_from_le_length (text : List Char) (length pos : Nat)
    (hpos : pos ≤ length) :
    jsonioSkipSpaceFrom text length pos ≤ length := by
  unfold jsonioSkipSpaceFrom
  have hlt := list_takeWhile_length_le jsonioIsSpace
    ((text.take length).drop pos)
  rw [List.length_drop] at hlt
  have htake : (text.take length).length ≤ length := by
    rw [List.length_take]
    omega
  omega

theorem jsonio_skip_space_le_length (state : JsonDecodeState)
    (h : state.pos ≤ state.length) :
    jsonioSkipSpace state ≤ state.length :=
  jsonio_skip_space_from_le_length state.text state.length state.pos h

theorem jsonio_skip_space_from_no_space (text : List Char) (length pos : Nat)
    (h : ∀ c ∈ (text.take length).drop pos, jsonioIsSpace c = false) :
    jsonioSkipSpaceFrom text length pos = pos := by
  unfold jsonioSkipSpaceFrom
  have hnil : ((text.take length).drop pos).takeWhile jsonioIsSpace = [] :=
    list_takeWhile_nil_of_all_false jsonioIsSpace _ h
  simp [hnil]

theorem jsonio_skip_space_examples :
    jsonioSkipSpaceFrom [' ', '\t', 'x'] 3 0 = 2 ∧
    jsonioSkipSpaceFrom (docStr "  xy") 4 0 = 2 ∧
    jsonioSkipSpaceFrom [' ', '\n'] 2 0 = 2 ∧
    jsonioSkipSpaceFrom ['a', 'b'] 2 0 = 0 ∧
    jsonioSkipSpaceFrom [' ', 'x'] 2 5 = 5 := by decide

/-- `jsonio_next_nonspace_index`: starting at `startAt`, skip JSON
    whitespace and return the first non-space index (clamped at text end). -/
def jsonioNextNonspaceIndex (text : List Char) (startAt : Nat) : Nat :=
  startAt + ((text.drop startAt).takeWhile jsonioIsSpace).length

theorem jsonio_next_nonspace_index_ge (text : List Char) (startAt : Nat) :
    startAt ≤ jsonioNextNonspaceIndex text startAt := by
  unfold jsonioNextNonspaceIndex
  omega

theorem jsonio_next_nonspace_index_le (text : List Char) (startAt : Nat)
    (h : startAt ≤ text.length) :
    jsonioNextNonspaceIndex text startAt ≤ text.length := by
  unfold jsonioNextNonspaceIndex
  have hle := list_takeWhile_length_le jsonioIsSpace (text.drop startAt)
  rw [List.length_drop] at hle
  omega

theorem jsonio_next_nonspace_index_eq_skip_space (text : List Char)
    (startAt : Nat) :
    jsonioSkipSpaceFrom text text.length startAt =
      jsonioNextNonspaceIndex text startAt := by
  unfold jsonioSkipSpaceFrom jsonioNextNonspaceIndex
  rw [List.take_length]

theorem jsonio_next_nonspace_index_no_space (text : List Char) (startAt : Nat)
    (h : ∀ c ∈ text.drop startAt, jsonioIsSpace c = false) :
    jsonioNextNonspaceIndex text startAt = startAt := by
  unfold jsonioNextNonspaceIndex
  have hnil : (text.drop startAt).takeWhile jsonioIsSpace = [] :=
    list_takeWhile_nil_of_all_false jsonioIsSpace _ h
  simp [hnil]

theorem jsonio_next_nonspace_index_examples :
    jsonioNextNonspaceIndex (docStr "  x") 0 = 2 ∧
    jsonioNextNonspaceIndex (docStr "  x") 1 = 2 ∧
    jsonioNextNonspaceIndex (docStr "  x") 3 = 3 ∧
    jsonioNextNonspaceIndex (docStr "  x") 5 = 5 ∧
    jsonioNextNonspaceIndex (docStr " \t\n\r{}") 0 = 4 := by decide

/-! ### `jsonio_compact` — compact state machine (appends destination prefix) -/

def jsonioCompactNextIn (inStr esc : Bool) (c : Char) : Bool :=
  if inStr then
    if esc then true
    else if c = '\\' then true
    else if c = '"' then false
    else true
  else c = '"'

def jsonioCompactNextEsc (inStr esc : Bool) (c : Char) : Bool :=
  if inStr then
    if esc then false
    else c = '\\'
  else false

def jsonioCompactGo (inStr esc : Bool) : List Char → List Char
  | [] => []
  | c :: cs =>
      if inStr then
        c :: jsonioCompactGo (jsonioCompactNextIn inStr esc c)
          (jsonioCompactNextEsc inStr esc c) cs
      else if c = '"' then
        c :: jsonioCompactGo true false cs
      else if jsonioIsSpace c then
        jsonioCompactGo false false cs
      else
        c :: jsonioCompactGo false false cs

def jsonioStripWs (src : List Char) : List Char :=
  jsonioCompactGo false false src

theorem jsonio_compact_go_inside_cons (esc : Bool) (c : Char) (cs : List Char) :
    jsonioCompactGo true esc (c :: cs) =
      c :: jsonioCompactGo (jsonioCompactNextIn true esc c)
        (jsonioCompactNextEsc true esc c) cs := by
  simp [jsonioCompactGo]

theorem jsonio_compact_go_outside_space (esc : Bool) (c : Char) (cs : List Char)
    (hspace : jsonioIsSpace c = true) :
    jsonioCompactGo false esc (c :: cs) = jsonioCompactGo false false cs := by
  have hq : c ≠ '"' := by
    intro hc
    subst hc
    simp [jsonioIsSpace] at hspace
  simp [jsonioCompactGo, hq, hspace]

theorem jsonio_compact_go_length_le (inStr esc : Bool) :
    ∀ src : List Char, (jsonioCompactGo inStr esc src).length ≤ src.length := by
  intro src
  induction src generalizing inStr esc with
  | nil => simp [jsonioCompactGo]
  | cons c cs ih =>
      cases inStr with
      | true =>
          have hrec := ih (jsonioCompactNextIn true esc c)
            (jsonioCompactNextEsc true esc c)
          simp [jsonioCompactGo]
          omega
      | false =>
          by_cases hq : c = '"'
          · subst hq
            have hrec := ih true false
            simp [jsonioCompactGo]
            omega
          · by_cases hs : jsonioIsSpace c = true
            · have hrec := ih false false
              simp [jsonioCompactGo, hq, hs]
              omega
            · have hrec := ih false false
              simp [jsonioCompactGo, hq, hs]
              omega

theorem jsonio_strip_ws_length_le (src : List Char) :
    (jsonioStripWs src).length ≤ src.length :=
  jsonio_compact_go_length_le false false src

theorem jsonio_compact_go_no_space (inStr esc : Bool) :
    ∀ src : List Char,
      (∀ c ∈ src, jsonioIsSpace c = false) →
      jsonioCompactGo inStr esc src = src := by
  intro src
  induction src generalizing inStr esc with
  | nil => simp [jsonioCompactGo]
  | cons c cs ih =>
      intro h
      have hc : jsonioIsSpace c = false := h c (by simp)
      have hcs : ∀ x ∈ cs, jsonioIsSpace x = false := by
        intro x hx
        exact h x (by simp [hx])
      cases inStr with
      | true =>
          have hrec := ih (jsonioCompactNextIn true esc c)
            (jsonioCompactNextEsc true esc c) hcs
          simp [jsonioCompactGo, hrec]
      | false =>
          by_cases hq : c = '"'
          · subst hq
            have hrec := ih true false hcs
            simp [jsonioCompactGo, hrec]
          · have hrec := ih false false hcs
            simp [jsonioCompactGo, hq, hc, hrec]

theorem jsonio_strip_ws_no_space (src : List Char)
    (h : ∀ c ∈ src, jsonioIsSpace c = false) :
    jsonioStripWs src = src :=
  jsonio_compact_go_no_space false false src h

def JSONIO_INVALID_JSON : List Char := docStr "json: invalid JSON text"

/-- `jsonio_compact` wrapper: `valid` abstracts `jsonio_valid src` (which
    delegates to the full `json.parse`).  The fixed source appends compacted
    output to `dst` rather than discarding it. -/
def jsonioCompact (valid : Bool) (dst : List Char) (src : List Char) :
    Except (List Char) (List Char) :=
  if valid then .ok (dst ++ jsonioStripWs src)
  else .error JSONIO_INVALID_JSON

theorem jsonio_compact_invalid (dst src : List Char) :
    jsonioCompact false dst src = .error JSONIO_INVALID_JSON := by
  simp [jsonioCompact]

theorem jsonio_compact_valid (dst src : List Char) :
    jsonioCompact true dst src = .ok (dst ++ jsonioStripWs src) := by
  simp [jsonioCompact]

theorem jsonio_compact_dst_prefix (valid : Bool) (dst src : List Char) :
    jsonioCompact valid dst src =
      match jsonioCompact valid [] src with
      | .ok body => .ok (dst ++ body)
      | .error e => .error e := by
  cases valid <;> simp [jsonioCompact]

theorem jsonio_compact_dst_example :
    jsonioCompact true (docStr "P") (docStr " { \"a\" : 1 } ") =
      .ok (docStr "P{\"a\":1}") := by
  rw [jsonio_compact_valid]
  exact congrArg Except.ok (by decide)

theorem jsonio_strip_ws_examples :
    jsonioStripWs (docStr " { \"a b\" : 1 } ") = docStr "{\"a b\":1}" ∧
    jsonioStripWs (docStr "\"a\\\" b\"") = docStr "\"a\\\" b\"" ∧
    jsonioStripWs (docStr "a\tb\nc") = docStr "abc" := by decide


/-! ### `jsonio_indent` — pretty-print indentation state machine -/

def jsonioRepeat (s : List Char) : Nat → List Char
  | 0 => []
  | n + 1 => s ++ jsonioRepeat s n

theorem jsonio_repeat_length (s : List Char) (n : Nat) :
    (jsonioRepeat s n).length = s.length * n := by
  induction n with
  | zero => simp [jsonioRepeat]
  | succ n ih =>
      simp only [jsonioRepeat, List.length_append, ih, Nat.mul_succ]
      omega

theorem jsonio_repeat_examples :
    jsonioRepeat ['-'] 3 = ['-', '-', '-'] ∧
    jsonioRepeat ['a', 'b'] 2 = ['a', 'b', 'a', 'b'] ∧
    jsonioRepeat ['x'] 0 = [] := by decide

def jsonioIndentRepeatPositive (indent : List Char) (depth : Int) : List Char :=
  if depth > 0 then jsonioRepeat indent depth.toNat else []

theorem jsonio_indent_repeat_nonpos (indent : List Char) (depth : Int)
    (h : depth ≤ 0) :
    jsonioIndentRepeatPositive indent depth = [] := by
  unfold jsonioIndentRepeatPositive
  have hn : ¬ depth > 0 := by omega
  simp [hn]

theorem jsonio_indent_repeat_pos (indent : List Char) (depth : Int)
    (h : depth > 0) :
    jsonioIndentRepeatPositive indent depth =
      jsonioRepeat indent depth.toNat := by
  unfold jsonioIndentRepeatPositive
  simp [h]

theorem jsonio_indent_repeat_examples :
    jsonioIndentRepeatPositive ['-'] 2 = ['-', '-'] ∧
    jsonioIndentRepeatPositive ['-'] 0 = [] ∧
    jsonioIndentRepeatPositive ['-'] (-1) = [] := by decide

def jsonioDropSpaces : List Char → List Char
  | [] => []
  | c :: cs => if jsonioIsSpace c = true then jsonioDropSpaces cs else c :: cs

def jsonioIsEmptyContainer (c : Char) (cs : List Char) : Bool :=
  match jsonioDropSpaces cs with
  | close :: _ => decide ((c = '{' ∧ close = '}') ∨ (c = '[' ∧ close = ']'))
  | [] => false

/-- Indentation loop: `depth` is the current nesting depth, string/escape
    flags follow the same transitions as `jsonio_compact`.  `pending` carries
    an empty opener across skipped whitespace so `{}` / `[]` emit no interior
    newline. -/
def jsonioIndentGoAux (pre indent : List Char) (depth : Int)
    (inStr esc pending : Bool) : List Char → List Char
  | [] => []
  | c :: cs =>
      if inStr then
        c :: jsonioIndentGoAux pre indent depth
          (jsonioCompactNextIn inStr esc c)
          (jsonioCompactNextEsc inStr esc c) false cs
      else if c = '"' then
        c :: jsonioIndentGoAux pre indent depth true false false cs
      else if jsonioIsSpace c then
        jsonioIndentGoAux pre indent depth false false pending cs
      else if c = '{' ∨ c = '[' then
        let d := depth + 1
        if jsonioIsEmptyContainer c cs then
          c :: jsonioIndentGoAux pre indent d false false true cs
        else
          c :: ('\n' :: (pre ++ (jsonioIndentRepeatPositive indent d ++
            jsonioIndentGoAux pre indent d false false false cs)))
      else if c = '}' ∨ c = ']' then
        let d := depth - 1
        if pending then
          c :: jsonioIndentGoAux pre indent d false false false cs
        else
          '\n' :: (pre ++ (jsonioIndentRepeatPositive indent d ++
            (c :: jsonioIndentGoAux pre indent d false false false cs)))
      else if c = ',' then
        c :: ('\n' :: (pre ++ (jsonioIndentRepeatPositive indent depth ++
          jsonioIndentGoAux pre indent depth false false false cs)))
      else if c = ':' then
        ':' :: (' ' :: jsonioIndentGoAux pre indent depth false false false cs)
      else
        c :: jsonioIndentGoAux pre indent depth false false false cs

def jsonioIndentGo (pre indent : List Char) (depth : Int)
    (inStr esc : Bool) (cs : List Char) : List Char :=
  jsonioIndentGoAux pre indent depth inStr esc false cs

/-- `jsonio_indent` wrapper: validates `src` first (`valid` abstracts
    `jsonio_valid`), appends to `dst`, prepends `pre` once, then runs the
    indentation loop from depth 0 outside any string. -/
def jsonioIndentResult (valid : Bool) (dst : List Char)
    (pre indent src : List Char) : Except (List Char) (List Char) :=
  if valid then
    .ok (dst ++ pre ++ jsonioIndentGo pre indent 0 false false src)
  else .error JSONIO_INVALID_JSON

theorem jsonio_indent_invalid (dst pre indent src : List Char) :
    jsonioIndentResult false dst pre indent src =
      .error JSONIO_INVALID_JSON := by
  simp [jsonioIndentResult]

theorem jsonio_indent_valid (dst pre indent src : List Char) :
    jsonioIndentResult true dst pre indent src =
      .ok (dst ++ pre ++ jsonioIndentGo pre indent 0 false false src) := by
  simp [jsonioIndentResult]

theorem jsonio_indent_dst_prefix (valid : Bool) (dst pre indent src :
    List Char) :
    jsonioIndentResult valid dst pre indent src =
      match jsonioIndentResult valid [] pre indent src with
      | .ok body => .ok (dst ++ body)
      | .error e => .error e := by
  cases valid <;> simp [jsonioIndentResult]

theorem jsonio_indent_dst_example :
    jsonioIndentResult true (docStr "D") [] (docStr " ") (docStr "[1]") =
      .ok (docStr "D[\n 1\n]") := by
  rw [jsonio_indent_valid]
  exact congrArg Except.ok (by decide)

theorem jsonio_indent_go_inside_cons (pre indent : List Char) (depth : Int)
    (esc : Bool) (c : Char) (cs : List Char) :
    jsonioIndentGo pre indent depth true esc (c :: cs) =
      c :: jsonioIndentGo pre indent depth
        (jsonioCompactNextIn true esc c)
        (jsonioCompactNextEsc true esc c) cs := by
  simp [jsonioIndentGo, jsonioIndentGoAux]

theorem jsonio_indent_go_outside_space (pre indent : List Char) (depth : Int)
    (esc : Bool) (c : Char) (cs : List Char)
    (hspace : jsonioIsSpace c = true) :
    jsonioIndentGo pre indent depth false esc (c :: cs) =
      jsonioIndentGo pre indent depth false false cs := by
  have hq : c ≠ '"' := by
    intro hc
    subst hc
    simp [jsonioIsSpace] at hspace
  have hnotopen : ¬ (c = '{' ∨ c = '[') := by
    intro h
    rcases h with h | h <;> subst h <;> simp [jsonioIsSpace] at hspace
  have hnotclose : ¬ (c = '}' ∨ c = ']') := by
    intro h
    rcases h with h | h <;> subst h <;> simp [jsonioIsSpace] at hspace
  have hnotcomma : c ≠ ',' := by
    intro h; subst h; simp [jsonioIsSpace] at hspace
  have hnotcolon : c ≠ ':' := by
    intro h; subst h; simp [jsonioIsSpace] at hspace
  simp [jsonioIndentGo, jsonioIndentGoAux, hq, hspace]

theorem jsonio_indent_empty_object_example :
    jsonioIndentGo [] (docStr "  ") 0 false false (docStr "{}") =
      docStr "{}" := by decide

theorem jsonio_indent_empty_array_example :
    jsonioIndentGo [] (docStr "  ") 0 false false (docStr "[ ]") =
      docStr "[]" := by decide

theorem jsonio_indent_nested_empty_example :
    jsonioIndentResult true [] [] (docStr " ") (docStr "{\"a\":{}}") =
      .ok (docStr "{\n \"a\": {}\n}") := by
  rw [jsonio_indent_valid]
  exact congrArg Except.ok (by decide)

theorem jsonio_indent_object_example :
    jsonioIndentResult true [] (docStr ">") (docStr " ") (docStr "{\"a\":1}") =
      .ok (docStr ">{\n> \"a\": 1\n>}") := by
  rw [jsonio_indent_valid]
  exact congrArg Except.ok (by decide)

theorem jsonio_indent_array_example :
    jsonioIndentResult true [] [] (docStr " ") (docStr "[1,2]") =
      .ok (docStr "[\n 1,\n 2\n]") := by
  rw [jsonio_indent_valid]
  exact congrArg Except.ok (by decide)

theorem jsonio_indent_string_example :
    jsonioIndentResult true [] (docStr ">") [] (docStr "\"a b\"") =
      .ok (docStr ">\"a b\"") := by
  rw [jsonio_indent_valid]
  exact congrArg Except.ok (by decide)

/-! ### `jsonio_html_escape` — escape `<`, `>` and `&` as `\u003c` etc. -/

def jsonioHtmlLt : List Char := ['\\', 'u', '0', '0', '3', 'c']
def jsonioHtmlGt : List Char := ['\\', 'u', '0', '0', '3', 'e']
def jsonioHtmlAmp : List Char := ['\\', 'u', '0', '0', '2', '6']

def jsonioEscapeHtml : List Char → List Char
  | [] => []
  | c :: cs =>
      if c = '<' then jsonioHtmlLt ++ jsonioEscapeHtml cs
      else if c = '>' then jsonioHtmlGt ++ jsonioEscapeHtml cs
      else if c = '&' then jsonioHtmlAmp ++ jsonioEscapeHtml cs
      else c :: jsonioEscapeHtml cs

theorem jsonio_escape_html_append (a b : List Char) :
    jsonioEscapeHtml (a ++ b) =
      jsonioEscapeHtml a ++ jsonioEscapeHtml b := by
  induction a with
  | nil => simp [jsonioEscapeHtml]
  | cons c cs ih =>
      by_cases h1 : c = '<'
      · subst h1
        simp [jsonioEscapeHtml, ih, List.append_assoc]
      · by_cases h2 : c = '>'
        · subst h2
          simp [jsonioEscapeHtml, h1, ih, List.append_assoc]
        · by_cases h3 : c = '&'
          · subst h3
            simp [jsonioEscapeHtml, h1, h2, ih, List.append_assoc]
          · simp [jsonioEscapeHtml, h1, h2, h3, ih, List.append_assoc]

theorem jsonio_html_replacement_no_special (c : Char) (h : c ∈ jsonioHtmlLt) :
    c ≠ '<' ∧ c ≠ '>' ∧ c ≠ '&' := by
  simp [jsonioHtmlLt] at h
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem jsonio_html_gt_replacement_no_special (c : Char)
    (h : c ∈ jsonioHtmlGt) : c ≠ '<' ∧ c ≠ '>' ∧ c ≠ '&' := by
  simp [jsonioHtmlGt] at h
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem jsonio_html_amp_replacement_no_special (c : Char)
    (h : c ∈ jsonioHtmlAmp) : c ≠ '<' ∧ c ≠ '>' ∧ c ≠ '&' := by
  simp [jsonioHtmlAmp] at h
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem jsonio_escape_html_no_raw_special (src : List Char) :
    ∀ c ∈ jsonioEscapeHtml src, c ≠ '<' ∧ c ≠ '>' ∧ c ≠ '&' := by
  induction src with
  | nil => simp [jsonioEscapeHtml]
  | cons d ds ih =>
      intro c hc
      by_cases h1 : d = '<'
      · subst h1
        simp only [jsonioEscapeHtml, if_pos rfl] at hc
        rcases List.mem_append.mp hc with hm | hm
        · exact jsonio_html_replacement_no_special c hm
        · exact ih c hm
      · by_cases h2 : d = '>'
        · subst h2
          simp only [jsonioEscapeHtml, if_neg h1, if_pos rfl] at hc
          rcases List.mem_append.mp hc with hm | hm
          · exact jsonio_html_gt_replacement_no_special c hm
          · exact ih c hm
        · by_cases h3 : d = '&'
          · subst h3
            simp only [jsonioEscapeHtml, if_neg h1, if_neg h2, if_pos rfl] at hc
            rcases List.mem_append.mp hc with hm | hm
            · exact jsonio_html_amp_replacement_no_special c hm
            · exact ih c hm
          · simp only [jsonioEscapeHtml, if_neg h1, if_neg h2, if_neg h3] at hc
            rcases List.mem_cons.mp hc with rfl | hm
            · exact ⟨h1, h2, h3⟩
            · exact ih c hm

theorem jsonio_escape_html_eq_self_of_no_special (src : List Char)
    (h : ∀ c ∈ src, c ≠ '<' ∧ c ≠ '>' ∧ c ≠ '&') :
    jsonioEscapeHtml src = src := by
  induction src with
  | nil => rfl
  | cons d ds ih =>
      have hd := h d (by simp)
      have hds : ∀ c ∈ ds, c ≠ '<' ∧ c ≠ '>' ∧ c ≠ '&' := by
        intro c hc
        exact h c (by simp [hc])
      simp [jsonioEscapeHtml, hd.1, hd.2.1, hd.2.2, ih hds]

theorem jsonio_escape_html_idempotent (src : List Char) :
    jsonioEscapeHtml (jsonioEscapeHtml src) = jsonioEscapeHtml src :=
  jsonio_escape_html_eq_self_of_no_special _
    (jsonio_escape_html_no_raw_special src)

theorem jsonio_escape_html_length_ge (src : List Char) :
    src.length ≤ (jsonioEscapeHtml src).length := by
  induction src with
  | nil => simp [jsonioEscapeHtml]
  | cons d ds ih =>
      by_cases h1 : d = '<'
      · subst h1
        simp only [jsonioEscapeHtml, if_pos rfl, List.length_append, jsonioHtmlLt]
        simp
        omega
      · by_cases h2 : d = '>'
        · subst h2
          simp only [jsonioEscapeHtml, if_neg h1, if_pos rfl, List.length_append,
            jsonioHtmlGt]
          simp
          omega
        · by_cases h3 : d = '&'
          · subst h3
            simp only [jsonioEscapeHtml, if_neg h1, if_neg h2, if_pos rfl,
              List.length_append, jsonioHtmlAmp]
            simp
            omega
          · simp only [jsonioEscapeHtml, if_neg h1, if_neg h2, if_neg h3,
              List.length_cons]
            omega

theorem jsonio_escape_html_examples :
    jsonioEscapeHtml ['<', 'a', '>', '&'] =
      jsonioHtmlLt ++ ['a'] ++ jsonioHtmlGt ++ jsonioHtmlAmp ∧
    jsonioEscapeHtml (docStr "plain") = docStr "plain" ∧
    jsonioEscapeHtml [] = [] := by decide


/-! ### `jsonio_next_token` — string/number scanning and token outcome model -/

def jsonioNewDecodeState (text : List Char) : JsonDecodeState :=
  { text := text, length := text.length, pos := 0, offset := 0 }

theorem jsonio_new_decode_state_fields (text : List Char) :
    (jsonioNewDecodeState text).text = text ∧
    (jsonioNewDecodeState text).length = text.length ∧
    (jsonioNewDecodeState text).pos = 0 ∧
    (jsonioNewDecodeState text).offset = 0 := by
  simp [jsonioNewDecodeState]

def jsonioIsHexChar (c : Char) : Bool :=
  decide ((48 ≤ c.toNat ∧ c.toNat ≤ 57) ∨
    (97 ≤ c.toNat ∧ c.toNat ≤ 102) ∨
    (65 ≤ c.toNat ∧ c.toNat ≤ 70))

/-- String scan starting at the character after the opening quote,
    returning the index one past the unescaped closing quote.  Rejects raw
    control characters (< 0x20) and validates escapes including \uXXXX. -/
def jsonioScanStringAuxGo (hexLeft : Nat) (escaped : Bool) (idx : Nat) :
    List Char → Option Nat
  | [] => none
  | c :: rest =>
      if hexLeft > 0 then
        if jsonioIsHexChar c = true then
          jsonioScanStringAuxGo (hexLeft - 1) false (idx + 1) rest
        else none
      else if escaped then
        if c = 'u' then
          jsonioScanStringAuxGo 4 false (idx + 1) rest
        else if c = '"' ∨ c = '\\' ∨ c = '/' ∨ c = 'b' ∨ c = 'f' ∨
                c = 'n' ∨ c = 'r' ∨ c = 't' then
          jsonioScanStringAuxGo 0 false (idx + 1) rest
        else none
      else if c = '\\' then
        jsonioScanStringAuxGo 0 true (idx + 1) rest
      else if c = '"' then
        some (idx + 1)
      else if c.toNat < 32 then none
      else jsonioScanStringAuxGo 0 false (idx + 1) rest

def jsonioScanStringAux (chars : List Char) (escaped : Bool) (idx : Nat) :
    Option Nat :=
  jsonioScanStringAuxGo 0 escaped idx chars

theorem jsonio_scan_string_aux_nil (escaped : Bool) (idx : Nat) :
    jsonioScanStringAux [] escaped idx = none := rfl

theorem jsonio_scan_string_aux_hex_progress (hexLeft : Nat) (escaped : Bool)
    (idx : Nat) (chars : List Char) (e : Nat)
    (h : jsonioScanStringAuxGo hexLeft escaped idx chars = some e) :
    idx < e ∧ e ≤ idx + chars.length := by
  induction chars generalizing hexLeft escaped idx e with
  | nil =>
      simp [jsonioScanStringAuxGo] at h
  | cons c rest ih =>
      unfold jsonioScanStringAuxGo at h
      by_cases hhex : hexLeft > 0
      · simp only [hhex, ↓reduceIte] at h
        by_cases hc : jsonioIsHexChar c = true
        · simp only [hc, ↓reduceIte] at h
          have hb := ih (hexLeft - 1) false (idx + 1) e h
          simp only [List.length_cons]
          omega
        · simp [hc] at h
      · simp only [hhex, ↓reduceIte] at h
        cases escaped with
        | true =>
            by_cases hu : c = 'u'
            · simp [hu] at h
              have hb := ih 4 false (idx + 1) e h
              simp only [List.length_cons]
              omega
            · by_cases hv : c = '"' ∨ c = '\\' ∨ c = '/' ∨ c = 'b' ∨ c = 'f' ∨
                  c = 'n' ∨ c = 'r' ∨ c = 't'
              · simp [hu, hv] at h
                have hb := ih 0 false (idx + 1) e h
                simp only [List.length_cons]
                omega
              · simp [hu, hv] at h
        | false =>
            by_cases hbs : c = '\\'
            · simp [hbs] at h
              have hb := ih 0 true (idx + 1) e h
              simp only [List.length_cons]
              omega
            · by_cases hq : c = '"'
              · simp [hbs, hq] at h
                simp only [List.length_cons]
                omega
              · by_cases hctl : c.toNat < 32
                · simp [hbs, hq, hctl] at h
                · simp [hbs, hq, hctl] at h
                  have hb := ih 0 false (idx + 1) e h
                  simp only [List.length_cons]
                  omega

theorem jsonio_scan_string_aux_bounds (chars : List Char) :
    ∀ (escaped : Bool) (idx e : Nat),
      jsonioScanStringAux chars escaped idx = some e →
      idx < e ∧ e ≤ idx + chars.length := by
  intro escaped idx e h
  exact jsonio_scan_string_aux_hex_progress 0 escaped idx chars e h

theorem jsonio_scan_string_aux_examples :
    jsonioScanStringAux (docStr "abc\"") false 1 = some 5 ∧
    jsonioScanStringAux ['a', '\\', '"', 'b', '"'] false 1 = some 6 ∧
    jsonioScanStringAux (docStr "abc") false 1 = none ∧
    jsonioScanStringAux (docStr "\"") false 1 = some 2 ∧
    jsonioScanStringAux ['q', '\\', 'u', '0', '0', '4', '1', '"'] false 1 = some 9 ∧
    jsonioScanStringAux ['q', '\\', 'x', '"'] false 1 = none ∧
    jsonioScanStringAux ['q', '\\', 'u', '1', '2', '"'] false 1 = none ∧
    jsonioScanStringAux ['q', '\n', '"'] false 1 = none ∧
    jsonioScanStringAux ['q', '\\'] false 1 = none := by decide

def jsonioDigitsEnd : List Char → Nat → Nat
  | [], idx => idx
  | c :: rest, idx =>
      if jsonioIsDigit c then jsonioDigitsEnd rest (idx + 1)
      else idx

theorem jsonio_digits_end_bounds (chars : List Char) :
    ∀ idx : Nat,
      idx ≤ jsonioDigitsEnd chars idx ∧
      jsonioDigitsEnd chars idx ≤ idx + chars.length := by
  induction chars with
  | nil => intro idx; simp [jsonioDigitsEnd]
  | cons c rest ih =>
      intro idx
      by_cases hd : jsonioIsDigit c = true
      · simp [jsonioDigitsEnd, hd]
        have hb := ih (idx + 1)
        omega
      · have hf : jsonioIsDigit c = false := by
          cases hv : jsonioIsDigit c <;> simp_all
        simp [jsonioDigitsEnd, hf]

theorem jsonio_digits_end_examples :
    jsonioDigitsEnd (docStr "123x") 0 = 3 ∧
    jsonioDigitsEnd (docStr "x123") 0 = 0 ∧
    jsonioDigitsEnd (docStr "") 5 = 5 := by decide

def jsonioIsTokenBoundaryChar (c : Char) : Bool :=
  decide (jsonioIsSpace c = true ∨ c = ',' ∨ c = ':' ∨ c = '}' ∨ c = ']')

theorem jsonio_is_token_boundary_char_iff (c : Char) :
    jsonioIsTokenBoundaryChar c = true ↔
      jsonioIsSpace c = true ∨ c = ',' ∨ c = ':' ∨ c = '}' ∨ c = ']' := by
  unfold jsonioIsTokenBoundaryChar
  exact ⟨of_decide_eq_true, decide_eq_true⟩

def jsonioTokenBoundary (state : JsonDecodeState) (idx : Nat) : Bool :=
  match jsonioAt state idx with
  | none => true
  | some c => jsonioIsTokenBoundaryChar c

/-- Fixed strict number scanner: optional `-`, then either `0` (not followed
    by another digit) or a nonzero-leading digit run, optional `.` with at
    least one digit, optional exponent with at least one digit, and finally a
    token boundary. -/
def jsonioScanNumberExponent (capped : List Char) (p : Nat) : Option Nat :=
  if capped[p]? = some 'e' ∨ capped[p]? = some 'E' then
    let q := p + 1
    let q' :=
      if capped[q]? = some '+' ∨ capped[q]? = some '-' then q + 1 else q
    match capped[q']? with
    | some c => if jsonioIsDigit c = true then
        some (jsonioDigitsEnd (capped.drop (q' + 1)) (q' + 1))
      else none
    | none => none
  else some p

def jsonioScanNumberFraction (capped : List Char) (p : Nat) : Option Nat :=
  if capped[p]? = some '.' then
    let q := p + 1
    match capped[q]? with
    | some c => if jsonioIsDigit c = true then
        let p1 := jsonioDigitsEnd (capped.drop (q + 1)) (q + 1)
        jsonioScanNumberExponent capped p1
      else none
    | none => none
  else jsonioScanNumberExponent capped p

def jsonioFinishNumber (state : JsonDecodeState) (capped : List Char)
    (p : Nat) : Option Nat :=
  match jsonioScanNumberFraction capped p with
  | none => none
  | some endPos =>
      if jsonioTokenBoundary state endPos = true then some endPos else none

def jsonioScanNumber (state : JsonDecodeState) (start : Nat) : Option Nat :=
  let capped := state.text.take state.length
  let afterSign :=
    if capped[start]? = some '-' then start + 1 else start
  match capped[afterSign]? with
  | none => none
  | some d =>
      if jsonioIsDigit d = true then
        if d = '0' then
          let p := afterSign + 1
          match capped[p]? with
          | some c =>
              if jsonioIsDigit c = true then none
              else jsonioFinishNumber state capped p
          | none => jsonioFinishNumber state capped p
        else
          let p := jsonioDigitsEnd (capped.drop (afterSign + 1)) (afterSign + 1)
          jsonioFinishNumber state capped p
      else none

theorem jsonio_scan_number_examples :
    jsonioScanNumber (jsonioNewDecodeState (docStr "123")) 0 = some 3 ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "1.")) 0 = none ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "1e")) 0 = none ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "1e+")) 0 = none ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "-12.5e+3")) 0 = some 8 ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "01")) 0 = none ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "0")) 0 = some 1 ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "-0.5")) 0 = some 4 ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "1e01")) 0 = some 4 ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "1x")) 0 = none ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "1,")) 0 = some 1 ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "x")) 0 = none ∧
    jsonioScanNumber (jsonioNewDecodeState (docStr "-")) 0 = none := by decide

def jsonioKeywordAt (state : JsonDecodeState) (start : Nat) (kw : List Char) :
    Bool :=
  decide (start + kw.length ≤ state.length ∧
    jsonioSlice state.text start (start + kw.length) = kw ∧
    jsonioTokenBoundary state (start + kw.length) = true)

theorem jsonio_keyword_at_iff (state : JsonDecodeState) (start : Nat)
    (kw : List Char) :
    jsonioKeywordAt state start kw = true ↔
      start + kw.length ≤ state.length ∧
      jsonioSlice state.text start (start + kw.length) = kw ∧
      jsonioTokenBoundary state (start + kw.length) = true := by
  unfold jsonioKeywordAt
  exact ⟨of_decide_eq_true, decide_eq_true⟩

def jsonioEofMessage : List Char := docStr "json: EOF"
def jsonioUnterminatedStringMessage : List Char :=
  docStr "json: unterminated string"

def jsonioInvalidStringMessage (offset : Nat) : List Char :=
  docStr "json: invalid string at offset " ++ (toString offset).toList

def jsonioInvalidCharMessage (offset : Nat) : List Char :=
  docStr "json: invalid character at offset " ++ (toString offset).toList

def jsonioInvalidNumberMessage (offset : Nat) : List Char :=
  docStr "json: invalid number at offset " ++ (toString offset).toList

def jsonioStreamToken (kind : Int) (text : List Char) (offset : Int) :
    JsonStreamToken :=
  { kind := kind, text := text, offset := offset }

def jsonioToken (kind : Int) (text : List Char) (start : Nat) :
    JsonStreamToken :=
  jsonioStreamToken kind text ((start : Int) + 1)

theorem jsonio_token_offset (kind : Int) (text : List Char) (start : Nat) :
    (jsonioToken kind text start).offset = (start : Int) + 1 := rfl

inductive JsonTokenResult where
  | ok (token : JsonStreamToken)
  | error (message : List Char)
  deriving DecidableEq

structure JsonTokenOutcome where
  result : JsonTokenResult
  state : JsonDecodeState
  deriving DecidableEq

def jsonioSkipSeparatorsAux : Nat → List Char → Nat → Nat → Nat
  | 0, _, _, p => p
  | fuel + 1, text, length, p =>
      let q := jsonioSkipSpaceFrom text length p
      if q < length then
        match (text.take length)[q]? with
        | some ':' => jsonioSkipSeparatorsAux fuel text length (q + 1)
        | some ',' => jsonioSkipSeparatorsAux fuel text length (q + 1)
        | _ => q
      else q

def jsonioSkipSeparators (state : JsonDecodeState) : Nat :=
  jsonioSkipSeparatorsAux (state.length + 1) state.text state.length state.pos

def jsonioNextTokenFrom (fuel : Nat) (state : JsonDecodeState) :
    JsonTokenOutcome :=
  match fuel with
  | 0 => { result := .error jsonioEofMessage, state := state }
  | fuel + 1 =>
      let p := jsonioSkipSeparators state
      let s0 := { state with pos := p }
      match jsonioAt state p with
      | none => { result := .error jsonioEofMessage, state := s0 }
      | some ch =>
          if ch = '{' ∨ ch = '[' then
            { result := .ok (jsonioToken JSONIO_DELIM_LEFT [ch] p),
              state := { state with pos := p + 1, offset := p + 1 } }
          else if ch = '}' ∨ ch = ']' then
            { result := .ok (jsonioToken JSONIO_DELIM_RIGHT [ch] p),
              state := { state with pos := p + 1, offset := p + 1 } }
          else if ch = '"' then
            match jsonioScanStringAux
                ((state.text.take state.length).drop (p + 1)) false (p + 1) with
            | none =>
                { result := .error (jsonioInvalidStringMessage (p + 1)),
                  state := s0 }
            | some endPos =>
                { result := .ok (jsonioToken JSONIO_TOKEN_STRING
                    (jsonioSlice state.text p endPos) p),
                  state := { state with pos := endPos, offset := endPos } }
          else if ch = 't' ∧
              jsonioKeywordAt state p (docStr "true") = true then
            { result := .ok (jsonioToken JSONIO_TOKEN_BOOL (docStr "true") p),
              state := { state with pos := p + 4, offset := p + 4 } }
          else if ch = 'f' ∧
              jsonioKeywordAt state p (docStr "false") = true then
            { result := .ok (jsonioToken JSONIO_TOKEN_BOOL (docStr "false") p),
              state := { state with pos := p + 5, offset := p + 5 } }
          else if ch = 'n' ∧
              jsonioKeywordAt state p (docStr "null") = true then
            { result := .ok (jsonioToken JSONIO_TOKEN_NULL (docStr "null") p),
              state := { state with pos := p + 4, offset := p + 4 } }
          else if ch = 't' ∨ ch = 'f' ∨ ch = 'n' then
            { result := .error (jsonioInvalidCharMessage (p + 1)),
              state := s0 }
          else if ch = '-' ∨ jsonioIsDigit ch = true then
            match jsonioScanNumber state p with
            | none =>
                { result := .error (jsonioInvalidNumberMessage (p + 1)),
                  state := s0 }
            | some endPos =>
                { result := .ok (jsonioToken JSONIO_TOKEN_NUMBER
                    (jsonioSlice state.text p endPos) p),
                  state := { state with pos := endPos, offset := endPos } }
          else
            { result := .error (jsonioInvalidCharMessage (p + 1)),
              state := s0 }

def jsonioNextToken (state : JsonDecodeState) : JsonTokenOutcome :=
  jsonioNextTokenFrom (state.length + 1) state

theorem jsonio_next_token_eof (state : JsonDecodeState)
    (h : state.length ≤ state.pos) :
    (jsonioNextToken state).result = .error jsonioEofMessage ∧
    (jsonioNextToken state).state = state := by
  have hskip : jsonioSkipSpace state = state.pos :=
    jsonio_skip_space_from_ge_length state.text state.length state.pos h
  have hfor : jsonioSkipSpaceFrom state.text state.length state.pos = state.pos := hskip
  have hsep : jsonioSkipSeparators state = state.pos := by
    unfold jsonioSkipSeparators
    simp [jsonioSkipSeparatorsAux, hfor, Nat.not_lt.mpr h]
  have hat : jsonioAt state state.pos = none := by
    unfold jsonioAt
    simp [Nat.not_lt.mpr h]
  unfold jsonioNextToken
  simp only [jsonioNextTokenFrom, hsep, hat]
  exact ⟨trivial, trivial⟩

theorem jsonio_next_token_examples_eof :
    (jsonioNextToken (jsonioNewDecodeState [])).result =
      .error jsonioEofMessage ∧
    (jsonioNextToken (jsonioNewDecodeState [])).state =
      jsonioNewDecodeState [] ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "   "))).result =
      .error jsonioEofMessage ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "   "))).state.pos = 3 := by
  decide

theorem jsonio_next_token_examples_delims :
    (jsonioNextToken (jsonioNewDecodeState (docStr ","))).result =
      .error jsonioEofMessage ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr ","))).state.pos = 1 ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "{}"))).result =
      .ok (jsonioStreamToken JSONIO_DELIM_LEFT (docStr "{") 1) ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "{}"))).state).result =
      .ok (jsonioStreamToken JSONIO_DELIM_RIGHT (docStr "}") 2) := by
  decide

theorem jsonio_next_token_examples_separators :
    (jsonioNextToken (jsonioNewDecodeState (docStr ":true"))).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_BOOL (docStr "true") 2) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr ":true"))).state.pos = 5 ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "[,]"))).result =
      .ok (jsonioStreamToken JSONIO_DELIM_LEFT (docStr "[") 1) ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "[,]"))).state).result =
      .ok (jsonioStreamToken JSONIO_DELIM_RIGHT (docStr "]") 3) ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "[,]"))).state).state.pos = 3 := by
  decide

theorem jsonio_next_token_examples_strings :
    (jsonioNextToken (jsonioNewDecodeState (docStr "\"hi\""))).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_STRING (docStr "\"hi\"") 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "\"hi\""))).state.pos = 4 ∧
    (jsonioNextToken
      (jsonioNewDecodeState ['"', 'a', '\\', '"', 'b', '"'])).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_STRING
        ['"', 'a', '\\', '"', 'b', '"'] 1) ∧
    (jsonioNextToken
      (jsonioNewDecodeState ['"', 'a', '\\', '"', 'b', '"'])).state.pos = 6 ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "\"abc"))).result =
      .error (jsonioInvalidStringMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "\"abc"))).state.pos = 0 ∧
    (jsonioNextToken (jsonioNewDecodeState ['"', 'a', '\n', 'b', '"'])).result =
      .error (jsonioInvalidStringMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState ['"', 'a', '\\', 'x', 'b', '"'])).result =
      .error (jsonioInvalidStringMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState ['"', '\\', 'u', '1', '2', '"'])).result =
      .error (jsonioInvalidStringMessage 1) := by
  decide

theorem jsonio_next_token_offset_examples :
    let s0 := jsonioNewDecodeState (docStr "{\"a\":1}")
    let o1 := jsonioNextToken s0
    let o2 := jsonioNextToken o1.state
    let o3 := jsonioNextToken o2.state
    let o4 := jsonioNextToken o3.state
    o1.state.offset = 1 ∧ o2.state.offset = 4 ∧
    o3.state.offset = 6 ∧ o4.state.offset = 7 := by
  decide

theorem jsonio_next_token_examples_numbers :
    (jsonioNextToken (jsonioNewDecodeState (docStr "123"))).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_NUMBER (docStr "123") 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "123"))).state.pos = 3 ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "1.5e-2"))).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_NUMBER (docStr "1.5e-2") 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "1.5e-2"))).state.pos = 6 ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "1."))).result =
      .error (jsonioInvalidNumberMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "1e+"))).result =
      .error (jsonioInvalidNumberMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "01"))).result =
      .error (jsonioInvalidNumberMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "-"))).result =
      .error (jsonioInvalidNumberMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "1x"))).result =
      .error (jsonioInvalidNumberMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "x"))).result =
      .error (jsonioInvalidCharMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "x"))).state.pos = 0 := by
  decide

theorem jsonio_next_token_examples_keyword_boundary :
    (jsonioNextToken (jsonioNewDecodeState (docStr "truex"))).result =
      .error (jsonioInvalidCharMessage 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "truex"))).state.pos = 0 ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "true,"))).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_BOOL (docStr "true") 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "true,"))).state.pos = 4 ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "true,false"))).state).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_BOOL (docStr "false") 6) ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "true,false"))).state).state.pos = 10 := by
  decide

theorem jsonio_next_token_examples_object_stream :
    (jsonioNextToken (jsonioNewDecodeState (docStr "{\"a\":1}"))).result =
      .ok (jsonioStreamToken JSONIO_DELIM_LEFT (docStr "{") 1) ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "{\"a\":1}"))).state).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_STRING (docStr "\"a\"") 2) ∧
    (jsonioNextToken
      (jsonioNextToken
        (jsonioNextToken (jsonioNewDecodeState (docStr "{\"a\":1}"))).state).state).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_NUMBER (docStr "1") 6) ∧
    (jsonioNextToken
      (jsonioNextToken
        (jsonioNextToken
          (jsonioNextToken (jsonioNewDecodeState (docStr "{\"a\":1}"))).state).state).state).result =
      .ok (jsonioStreamToken JSONIO_DELIM_RIGHT (docStr "}") 7) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "\"a\":"))).result =
      .ok (jsonioStreamToken JSONIO_TOKEN_STRING (docStr "\"a\"") 1) ∧
    (jsonioNextToken (jsonioNewDecodeState (docStr "\"a\":"))).state.pos = 3 ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "\"a\":"))).state).result =
      .error jsonioEofMessage ∧
    (jsonioNextToken
      (jsonioNextToken (jsonioNewDecodeState (docStr "\"a\":"))).state).state.pos = 4 := by
  decide


/-! ### `jsonio_valid`, syntax-error strings, unquote and token parse wrappers -/

/-- `jsonio_valid` dispatch over a `json.parse`-style `Result`: only
    `Result.ok` maps to `true`. -/
def jsonioValidResult {α : Type} : Except (List Char) α → Bool
  | .ok _ => true
  | .error _ => false

theorem jsonio_valid_result_ok {α : Type} (v : α) :
    jsonioValidResult (.ok v) = true := rfl

theorem jsonio_valid_result_error {α : Type} (message : List Char) :
    jsonioValidResult (.error message : Except (List Char) α) = false := rfl

theorem jsonio_valid_result_iff {α : Type} (r : Except (List Char) α) :
    jsonioValidResult r = true ↔ ∃ v, r = .ok v := by
  cases r with
  | ok v => simp [jsonioValidResult]
  | error message => simp [jsonioValidResult]

def jsonioSyntaxErrorString (e : JsonSyntaxError) : List Char :=
  docStr "invalid character at offset " ++ (toString e.offset).toList ++
    docStr ": " ++ e.message

theorem jsonio_syntax_error_string_spec (e : JsonSyntaxError) :
    jsonioSyntaxErrorString e =
      docStr "invalid character at offset " ++
        (toString e.offset).toList ++ docStr ": " ++ e.message := rfl

theorem jsonio_syntax_error_string_example :
    jsonioSyntaxErrorString { offset := 3, message := docStr "bad" } =
      docStr "invalid character at offset 3: bad" := by decide

inductive JsonStringResult where
  | ok (value : List Char)
  | error (message : List Char)
  deriving DecidableEq

def jsonioQuotedStringError : List Char :=
  docStr "json: invalid quoted string"

def jsonioInvalidEscapeError : List Char :=
  docStr "json: invalid escape"

def jsonioInvalidUnicodeEscapeError : List Char :=
  docStr "json: invalid \\u escape"

def jsonioHexVal (c : Char) : Option Nat :=
  let code := c.toNat
  if 48 ≤ code ∧ code ≤ 57 then some (code - 48)
  else if 97 ≤ code ∧ code ≤ 102 then some (code - 87)
  else if 65 ≤ code ∧ code ≤ 70 then some (code - 55)
  else none

theorem jsonio_hex_val_examples :
    jsonioHexVal '0' = some 0 ∧
    jsonioHexVal '9' = some 9 ∧
    jsonioHexVal 'a' = some 10 ∧
    jsonioHexVal 'f' = some 15 ∧
    jsonioHexVal 'A' = some 10 ∧
    jsonioHexVal 'F' = some 15 ∧
    jsonioHexVal 'g' = none ∧
    jsonioHexVal ':' = none := by decide

def jsonioHex4 (c0 c1 c2 c3 : Char) : Option Nat :=
  match jsonioHexVal c0 with
  | none => none
  | some a =>
      match jsonioHexVal c1 with
      | none => none
      | some b =>
          match jsonioHexVal c2 with
          | none => none
          | some c =>
              match jsonioHexVal c3 with
              | none => none
              | some d => some (a * 4096 + b * 256 + c * 16 + d)

theorem jsonio_hex4_examples :
    jsonioHex4 '0' '0' '4' '1' = some 65 ∧
    jsonioHex4 'D' '8' '3' 'D' = some 55357 ∧
    jsonioHex4 'd' 'e' '0' '0' = some 56832 ∧
    jsonioHex4 '0' '0' '4' 'G' = none := by decide

/-- `jsonio_hex_digit`: source integer-returning hex digit (-1 for invalid). -/
def jsonioHexDigit (c : Char) : Int :=
  match jsonioHexVal c with
  | some n => (n : Int)
  | none => -1

theorem jsonio_hex_digit_examples :
    jsonioHexDigit '0' = 0 ∧ jsonioHexDigit '9' = 9 ∧
    jsonioHexDigit 'a' = 10 ∧ jsonioHexDigit 'f' = 15 ∧
    jsonioHexDigit 'A' = 10 ∧ jsonioHexDigit 'F' = 15 ∧
    jsonioHexDigit 'g' = -1 ∧ jsonioHexDigit ':' = -1 := by decide

theorem jsonio_hex_digit_eq_hex_val (c : Char) :
    (∀ n, jsonioHexVal c = some n → jsonioHexDigit c = (n : Int)) ∧
    (jsonioHexVal c = none → jsonioHexDigit c = -1) := by
  unfold jsonioHexDigit
  cases h : jsonioHexVal c with
  | none => exact ⟨by intro n hn; simp [h] at hn, fun _ => rfl⟩
  | some n =>
      exact ⟨by intro m hm; simp [h] at hm; subst hm; rfl, by intro hn; simp [h] at hn⟩

theorem jsonio_hex_val_lt_16 (c : Char) (n : Nat)
    (h : jsonioHexVal c = some n) : n < 16 := by
  unfold jsonioHexVal at h
  dsimp only at h
  split at h
  · injection h with h'
    subst h'
    omega
  · split at h
    · injection h with h'
      subst h'
      omega
    · split at h
      · injection h with h'
        subst h'
        omega
      · simp at h

theorem jsonio_hex_digit_bounds (c : Char) :
    -1 ≤ jsonioHexDigit c ∧ jsonioHexDigit c ≤ 15 := by
  unfold jsonioHexDigit
  cases h : jsonioHexVal c with
  | none => simp
  | some n =>
      have hlt := jsonio_hex_val_lt_16 c n h
      simp
      omega

/-- `jsonio_parse_hex4`: parse exactly four hex chars at `pos`, returning -1
    on out-of-range or invalid digits. -/
def jsonioParseHex4 (text : List Char) (pos : Int) : Int :=
  if pos < 0 ∨ pos + 4 > (text.length : Int) then -1
  else
    match (text.drop pos.toNat).take 4 with
    | c0 :: c1 :: c2 :: c3 :: _ =>
        match jsonioHex4 c0 c1 c2 c3 with
        | some n => (n : Int)
        | none => -1
    | _ => -1

theorem jsonio_parse_hex4_neg (text : List Char) (pos : Int) (h : pos < 0) :
    jsonioParseHex4 text pos = -1 := by
  unfold jsonioParseHex4
  have hcond : pos < 0 ∨ pos + 4 > (text.length : Int) := Or.inl h
  simp [hcond]

theorem jsonio_parse_hex4_oob (text : List Char) (pos : Int)
    (h : pos + 4 > (text.length : Int)) :
    jsonioParseHex4 text pos = -1 := by
  unfold jsonioParseHex4
  have hcond : pos < 0 ∨ pos + 4 > (text.length : Int) := Or.inr h
  simp [hcond]

theorem jsonio_parse_hex4_examples :
    jsonioParseHex4 (docStr "0041") 0 = 65 ∧
    jsonioParseHex4 (docStr "D83D") 0 = 55357 ∧
    jsonioParseHex4 (docStr "de00") 0 = 56832 ∧
    jsonioParseHex4 (docStr "004G") 0 = -1 ∧
    jsonioParseHex4 (docStr "004") 0 = -1 ∧
    jsonioParseHex4 (docStr "x0041") 1 = 65 ∧
    jsonioParseHex4 (docStr "0041") (-1) = -1 := by decide

theorem jsonio_parse_hex4_hex4 (c0 c1 c2 c3 : Char) (rest : List Char) :
    jsonioParseHex4 (c0 :: c1 :: c2 :: c3 :: rest) 0 =
      match jsonioHex4 c0 c1 c2 c3 with
      | some n => (n : Int)
      | none => -1 := by
  unfold jsonioParseHex4
  have hlenNat : 4 ≤ (c0 :: c1 :: c2 :: c3 :: rest).length := by
    simp [List.length_cons]
  have hlen : (4 : Int) ≤ ((c0 :: c1 :: c2 :: c3 :: rest).length : Int) :=
    Int.ofNat_le.mpr hlenNat
  have hcond : ¬ ((0 : Int) < 0 ∨
      (0 : Int) + 4 > ((c0 :: c1 :: c2 :: c3 :: rest).length : Int)) := by
    intro h
    rcases h with h | h <;> omega
  rw [if_neg hcond]
  simp


def jsonioPrependResult (c : Char) : JsonStringResult → JsonStringResult
  | .ok xs => .ok (c :: xs)
  | .error e => .error e

/-- Fixed unescaper: known escapes decode (including `\b`/`\f`), `\uXXXX`
    decodes BMP scalars and surrogate pairs, and unknown/lone-surrogate
    escapes report errors instead of dropping the backslash or mis-decoding. -/
def jsonioUnquoteDecode : List Char → JsonStringResult
  | [] => .ok []
  | c :: rest =>
      if c = '\\' then
        match rest with
        | [] => .error jsonioInvalidEscapeError
        | esc :: tail =>
            if esc = 'n' then
              jsonioPrependResult '\n' (jsonioUnquoteDecode tail)
            else if esc = 't' then
              jsonioPrependResult '\t' (jsonioUnquoteDecode tail)
            else if esc = 'r' then
              jsonioPrependResult '\r' (jsonioUnquoteDecode tail)
            else if esc = 'b' then
              jsonioPrependResult (Char.ofNat 8) (jsonioUnquoteDecode tail)
            else if esc = 'f' then
              jsonioPrependResult (Char.ofNat 12) (jsonioUnquoteDecode tail)
            else if esc = '\\' then
              jsonioPrependResult '\\' (jsonioUnquoteDecode tail)
            else if esc = '"' then
              jsonioPrependResult '"' (jsonioUnquoteDecode tail)
            else if esc = '/' then
              jsonioPrependResult '/' (jsonioUnquoteDecode tail)
            else if esc = 'u' then
              match tail with
              | c0 :: c1 :: c2 :: c3 :: rest2 =>
                  match jsonioHex4 c0 c1 c2 c3 with
                  | none => .error jsonioInvalidUnicodeEscapeError
                  | some high =>
                      if 56320 ≤ high ∧ high ≤ 57343 then
                        .error jsonioInvalidUnicodeEscapeError
                      else if 55296 ≤ high ∧ high ≤ 56319 then
                        match rest2 with
                        | '\\' :: 'u' :: d0 :: d1 :: d2 :: d3 :: rest3 =>
                            match jsonioHex4 d0 d1 d2 d3 with
                            | none => .error jsonioInvalidUnicodeEscapeError
                            | some low =>
                                if 56320 ≤ low ∧ low ≤ 57343 then
                                  let cp := 65536 + (high - 55296) * 1024 + (low - 56320)
                                  jsonioPrependResult (Char.ofNat cp)
                                    (jsonioUnquoteDecode rest3)
                                else .error jsonioInvalidUnicodeEscapeError
                        | _ => .error jsonioInvalidUnicodeEscapeError
                      else
                        jsonioPrependResult (Char.ofNat high)
                          (jsonioUnquoteDecode rest2)
              | _ => .error jsonioInvalidUnicodeEscapeError
            else .error jsonioInvalidEscapeError
      else jsonioPrependResult c (jsonioUnquoteDecode rest)

def jsonioDropTrailingQuote : List Char → Option (List Char)
  | [] => none
  | ['"'] => some []
  | c :: rest =>
      match jsonioDropTrailingQuote rest with
      | some inner => some (c :: inner)
      | none => none

theorem jsonio_drop_trailing_quote_append (xs : List Char) :
    jsonioDropTrailingQuote (xs ++ ['"']) = some xs := by
  induction xs with
  | nil => rfl
  | cons c cs ih =>
      simp [jsonioDropTrailingQuote, ih]

def jsonioUnquoteInnerOf : List Char → Option (List Char)
  | [] => none
  | c :: rest =>
      if c = '"' then jsonioDropTrailingQuote rest else none

theorem jsonio_unquote_inner_of_quoted (xs : List Char) :
    jsonioUnquoteInnerOf ('"' :: (xs ++ ['"'])) = some xs := by
  simp [jsonioUnquoteInnerOf, jsonio_drop_trailing_quote_append]

theorem jsonio_unquote_decode_no_backslash (xs : List Char)
    (h : '\\' ∉ xs) : jsonioUnquoteDecode xs = .ok xs := by
  induction xs with
  | nil => rfl
  | cons c rest ih =>
      have hc : c ≠ '\\' := by
        intro hc
        subst hc
        exact h (by simp)
      have hrest : '\\' ∉ rest := by
        intro hm
        exact h (by simp [hm])
      unfold jsonioUnquoteDecode
      simp [hc, jsonioPrependResult, ih hrest]

def jsonioUnquoteString (text : List Char) : JsonStringResult :=
  match jsonioUnquoteInnerOf text with
  | some inner => jsonioUnquoteDecode inner
  | none => .error jsonioQuotedStringError

theorem jsonio_unquote_string_quoted (xs : List Char)
    (h : '\\' ∉ xs) :
    jsonioUnquoteString ('"' :: (xs ++ ['"'])) = .ok xs := by
  unfold jsonioUnquoteString
  rw [jsonio_unquote_inner_of_quoted]
  simp [jsonio_unquote_decode_no_backslash xs h]

theorem jsonio_unquote_string_invalid_examples :
    jsonioUnquoteString [] = .error jsonioQuotedStringError ∧
    jsonioUnquoteString ['"'] = .error jsonioQuotedStringError ∧
    jsonioUnquoteString ['"', 'a'] = .error jsonioQuotedStringError ∧
    jsonioUnquoteString ['a', '"'] = .error jsonioQuotedStringError := by
  decide

theorem jsonio_unquote_string_valid_examples :
    jsonioUnquoteString ['"', '"'] = .ok [] ∧
    jsonioUnquoteString ['"', 'a', 'b', '"'] = .ok ['a', 'b'] ∧
    jsonioUnquoteString ['"', '\\', 'n', '"'] = .ok ['\n'] ∧
    jsonioUnquoteString ['"', '\\', 't', '"'] = .ok ['\t'] ∧
    jsonioUnquoteString ['"', '\\', 'r', '"'] = .ok ['\r'] ∧
    jsonioUnquoteString ['"', '\\', 'b', '"'] = .ok [Char.ofNat 8] ∧
    jsonioUnquoteString ['"', '\\', 'f', '"'] = .ok [Char.ofNat 12] ∧
    jsonioUnquoteString ['"', '\\', '\\', '"'] = .ok ['\\'] ∧
    jsonioUnquoteString ['"', '\\', '"', '"'] = .ok ['"'] ∧
    jsonioUnquoteString ['"', '\\', '/', '"'] = .ok ['/'] ∧
    jsonioUnquoteString ['"', '\\', 'u', '0', '0', '4', '1', '"'] =
      .ok [Char.ofNat 65] ∧
    jsonioUnquoteString
        ['"', '\\', 'u', 'd', '8', '3', 'd', '\\', 'u', 'd', 'e', '0', '0', '"'] =
      .ok [Char.ofNat 128512] ∧
    jsonioUnquoteString
        ['"', '\\', 'u', 'D', '8', '3', 'D', '\\', 'u', 'D', 'E', '0', '0', '"'] =
      .ok [Char.ofNat 128512] := by
  decide

theorem jsonio_unquote_string_escape_errors :
    jsonioUnquoteString ['"', '\\', 'x', '"'] = .error jsonioInvalidEscapeError ∧
    jsonioUnquoteString ['"', '\\', '"'] = .error jsonioInvalidEscapeError ∧
    jsonioUnquoteString ['"', '\\', 'u', '0', '0', '4', 'G', '"'] =
      .error jsonioInvalidUnicodeEscapeError ∧
    jsonioUnquoteString ['"', '\\', 'u', '0', '0', '4', '"'] =
      .error jsonioInvalidUnicodeEscapeError ∧
    jsonioUnquoteString ['"', '\\', 'u', 'D', '8', '0', '0', '"'] =
      .error jsonioInvalidUnicodeEscapeError ∧
    jsonioUnquoteString ['"', '\\', 'u', 'D', 'C', '0', '0', '"'] =
      .error jsonioInvalidUnicodeEscapeError ∧
    jsonioUnquoteString
        ['"', '\\', 'u', 'D', '8', '3', 'D', '\\', 'u', '0', '0', '4', '1', '"'] =
      .error jsonioInvalidUnicodeEscapeError ∧
    jsonioUnquoteString ['"', '\\', 'u', 'D', '8', '3', 'D', 'x', '"'] =
      .error jsonioInvalidUnicodeEscapeError := by
  decide

def jsonioParseIntToken (text : List Char) : ParseRes :=
  parseIntModel text 10 false

theorem jsonio_parse_int_token_spec (text : List Char) :
    jsonioParseIntToken text = parseIntModel text 10 false := rfl

theorem jsonio_parse_int_token_examples :
    jsonioParseIntToken ['4', '2'] = .ok 42 ∧
    jsonioParseIntToken ['-', '7'] = .ok (-7) ∧
    jsonioParseIntToken ['+', '0'] = .ok 0 ∧
    jsonioParseIntToken [' ', '4', '2'] = .err .invalidInput ∧
    jsonioParseIntToken ['0', 'x', '1'] = .err .invalidInput ∧
    jsonioParseIntToken [] = .err .invalidInput ∧
    jsonioParseIntToken ['x'] = .err .invalidInput := by decide

def jsonioParseFloatStatus (status : Int) (value : Float) :
    Except ParseErr Float :=
  if status = 0 then .ok value
  else if status = 2 then .error .outOfRange
  else .error .invalidInput

theorem jsonio_parse_float_status_ok (value : Float) :
    jsonioParseFloatStatus 0 value = .ok value := by
  simp [jsonioParseFloatStatus]

theorem jsonio_parse_float_status_out_of_range (value : Float) :
    jsonioParseFloatStatus 2 value = .error .outOfRange := by
  simp [jsonioParseFloatStatus]

theorem jsonio_parse_float_status_invalid (status : Int) (value : Float)
    (h0 : status ≠ 0) (h2 : status ≠ 2) :
    jsonioParseFloatStatus status value = .error .invalidInput := by
  unfold jsonioParseFloatStatus
  simp [h0, h2]

def jsonioParseFloatToken (runtime : List Char → Int × Float)
    (text : List Char) : Except ParseErr Float :=
  let r := runtime text
  jsonioParseFloatStatus r.1 r.2

theorem jsonio_parse_float_token_delegates
    (runtime : List Char → Int × Float) (text : List Char) :
    jsonioParseFloatToken runtime text =
      jsonioParseFloatStatus (runtime text).1 (runtime text).2 := rfl

theorem jsonio_parse_float_token_ok
    (runtime : List Char → Int × Float) (text : List Char) (value : Float)
    (h : runtime text = (0, value)) :
    jsonioParseFloatToken runtime text = .ok value := by
  unfold jsonioParseFloatToken
  rw [h]
  simp [jsonioParseFloatStatus]

theorem jsonio_parse_float_token_out_of_range
    (runtime : List Char → Int × Float) (text : List Char) (value : Float)
    (h : runtime text = (2, value)) :
    jsonioParseFloatToken runtime text = .error .outOfRange := by
  unfold jsonioParseFloatToken
  rw [h]
  simp [jsonioParseFloatStatus]

theorem jsonio_parse_float_token_invalid
    (runtime : List Char → Int × Float) (text : List Char)
    (status : Int) (value : Float)
    (h : runtime text = (status, value)) (h0 : status ≠ 0) (h2 : status ≠ 2) :
    jsonioParseFloatToken runtime text = .error .invalidInput := by
  unfold jsonioParseFloatToken
  rw [h]
  simp [jsonioParseFloatStatus, h0, h2]


/-! ## Wave-6 deepening — compat-c pure helpers and core-lang additions

Additive models and laws closing gaps documented after wave 5: comparison
wrappers and `ilogb` sentinels in `cmath`, formatting helpers in `cstdio`,
width/classifier helpers in `cwchar`, environment state and flag capture in
`fenv`, safe allocation/search helpers in `cstdlib`, family collapse in
`cinttypes`, mutex/once contracts in `cthreads`, sentinel/longjmp/fence
contracts in `csetjmp`/`csignal`/`catomic`, and core-lang helpers in
`parse`, `cmp`, `doccomment`, `doclink`, `miscx`, `panicx`, `ptrx`,
`testing_ext` and `hashif`.
-/

/-! ### `cmath.x` — comparison wrappers and `ilogb` sentinels -/

/-- Abstract ordered float shape: NaN is unordered with everything (including
    itself); `lt`/`gt` are the ordinary float comparisons for non-NaN values. -/
structure CFloatOrd where
  isNaN : Bool
  lt : Bool
  gt : Bool
  deriving DecidableEq

def cmathIsGreater (x y : CFloatOrd) : Bool :=
  if x.isNaN || y.isNaN then false else x.gt

def cmathIsGreaterEqual (x y : CFloatOrd) : Bool :=
  if x.isNaN || y.isNaN then false else x.gt || !x.lt

def cmathIsLess (x y : CFloatOrd) : Bool :=
  if x.isNaN || y.isNaN then false else x.lt

def cmathIsLessEqual (x y : CFloatOrd) : Bool :=
  if x.isNaN || y.isNaN then false else x.lt || !x.gt

def cmathIsLessGreater (x y : CFloatOrd) : Bool :=
  if x.isNaN || y.isNaN then false else x.lt || x.gt

def cmathIsUnordered (x : CFloatOrd) (yNaN : Bool) : Bool :=
  x.isNaN || yNaN

theorem cmathIsGreater_examples :
    cmathIsGreater ⟨false, false, true⟩ ⟨false, true, false⟩ = true ∧
    cmathIsGreater ⟨false, true, false⟩ ⟨false, false, true⟩ = false ∧
    cmathIsGreater ⟨true, false, false⟩ ⟨false, true, false⟩ = false := by decide

theorem cmathIsGreater_nan_left (x : CFloatOrd) (h : x.isNaN = true) (y : CFloatOrd) :
    cmathIsGreater x y = false := by simp [cmathIsGreater, h]

theorem cmathIsGreater_nan_right (x y : CFloatOrd) (h : y.isNaN = true) :
    cmathIsGreater x y = false := by simp [cmathIsGreater, h]

theorem cmathIsLess_examples :
    cmathIsLess ⟨false, true, false⟩ ⟨false, false, true⟩ = true ∧
    cmathIsLess ⟨false, false, true⟩ ⟨false, true, false⟩ = false ∧
    cmathIsLess ⟨false, false, false⟩ ⟨true, false, false⟩ = false := by decide

theorem cmathIsLessGreater_iff (x y : CFloatOrd)
    (h : x.isNaN = false ∧ y.isNaN = false) :
    cmathIsLessGreater x y = true ↔ x.lt = true ∨ x.gt = true := by
  simp [cmathIsLessGreater, h.1, h.2]

theorem cmathIsLessGreater_nan (x y : CFloatOrd) (h : x.isNaN = true ∨ y.isNaN = true) :
    cmathIsLessGreater x y = false := by
  unfold cmathIsLessGreater
  rcases h with h | h <;> simp [h]

theorem cmathIsUnordered_iff (x : CFloatOrd) (yNaN : Bool) :
    cmathIsUnordered x yNaN = true ↔ x.isNaN = true ∨ yNaN = true := by
  simp [cmathIsUnordered]

theorem cmathIsGreaterEqual_eq (x y : CFloatOrd)
    (h : x.isNaN = false ∧ y.isNaN = false) :
    cmathIsGreaterEqual x y = (x.gt || !x.lt) := by
  simp [cmathIsGreaterEqual, h.1, h.2]

theorem cmathIsLessEqual_eq (x y : CFloatOrd)
    (h : x.isNaN = false ∧ y.isNaN = false) :
    cmathIsLessEqual x y = (x.lt || !x.gt) := by
  simp [cmathIsLessEqual, h.1, h.2]

theorem cmathIsGreaterEqual_nan (x y : CFloatOrd)
    (h : x.isNaN = true ∨ y.isNaN = true) :
    cmathIsGreaterEqual x y = false := by
  unfold cmathIsGreaterEqual
  rcases h with h | h <;> simp [h]

theorem cmathIsLessEqual_nan (x y : CFloatOrd)
    (h : x.isNaN = true ∨ y.isNaN = true) :
    cmathIsLessEqual x y = false := by
  unfold cmathIsLessEqual
  rcases h with h | h <;> simp [h]

/-- For a non-NaN ordering, exactly one of greater / less / both-or-equal. -/
theorem cmathCompare_trichotomy (x y : CFloatOrd)
    (h : x.isNaN = false ∧ y.isNaN = false)
    (hord : x.gt = true ∨ x.lt = true ∨ x.gt = false ∧ x.lt = false) :
    cmathIsGreater x y = true ∨ cmathIsLess x y = true ∨
      (cmathIsGreaterEqual x y = true ∧ cmathIsLessEqual x y = true) := by
  rcases hord with hg | hl | ⟨hg, hl⟩
  · left; simp [cmathIsGreater, h, hg]
  · right; left; simp [cmathIsLess, h, hl]
  · right; right
    simp [cmathIsGreaterEqual, cmathIsLessEqual, h, hg, hl]

/-- `cmath_ilogb_zero` / `_nan` / `_infinite` delegate to `math.ilogb` with
    the C sentinels `INT_MIN` (zero) and `INT_MAX` (NaN/infinite). -/
inductive IlogbClass | zero | nan | infinite | finite
  deriving DecidableEq

def cmathIlogbSentinel : IlogbClass → Int
  | .zero => LIMITS_INTEGER_MIN
  | .nan => LIMITS_INTEGER_MAX
  | .infinite => LIMITS_INTEGER_MAX
  | .finite => 0

theorem cmathIlogbSentinel_examples :
    cmathIlogbSentinel .zero = -9223372036854775808 ∧
    cmathIlogbSentinel .nan = 9223372036854775807 ∧
    cmathIlogbSentinel .infinite = 9223372036854775807 := by decide

theorem cmathIlogbSentinel_finite_zero :
    cmathIlogbSentinel .finite = 0 := rfl

theorem cmathIlogbSentinel_nan_eq_inf :
    cmathIlogbSentinel .nan = cmathIlogbSentinel .infinite := rfl

theorem cmathIlogbSentinel_zero_ne_max :
    cmathIlogbSentinel .zero ≠ cmathIlogbSentinel .nan := by decide

/-! ### `cstdio.x` — sign prefix, integer magnitude, float specials, scan float -/

/-- `cstdio_sign_prefix`: negative dominates, then `+`, then space. -/
def cstdioSignPrefix (flags : List Char) (negative : Bool) : List Char :=
  if negative then ['-']
  else if cstdioHasFlag flags '+' then ['+']
  else if cstdioHasFlag flags ' ' then [' ']
  else []

theorem cstdioSignPrefix_negative (flags : List Char) :
    cstdioSignPrefix flags true = ['-'] := rfl

theorem cstdioSignPrefix_plus_wins (flags : List Char)
    (h : cstdioHasFlag flags '+' = true) :
    cstdioSignPrefix flags false = ['+'] := by
  simp [cstdioSignPrefix, h]

theorem cstdioSignPrefix_space (flags : List Char)
    (hplus : cstdioHasFlag flags '+' = false)
    (hspace : cstdioHasFlag flags ' ' = true) :
    cstdioSignPrefix flags false = [' '] := by
  simp [cstdioSignPrefix, hplus, hspace]

theorem cstdioSignPrefix_none (flags : List Char)
    (hplus : cstdioHasFlag flags '+' = false)
    (hspace : cstdioHasFlag flags ' ' = false) :
    cstdioSignPrefix flags false = [] := by
  simp [cstdioSignPrefix, hplus, hspace]

theorem cstdioSignPrefix_length_le_one (flags : List Char) (neg : Bool) :
    (cstdioSignPrefix flags neg).length ≤ 1 := by
  unfold cstdioSignPrefix
  split
  · simp
  · split
    · simp
    · split <;> simp

/-- Pure decimal magnitude rendering for signed `d`/`i` conversions (fueled). -/
def cstdioIntMagnitudeGo (fuel : Nat) (n : Nat) (acc : List Char) : List Char :=
  match fuel with
  | 0 => acc
  | f + 1 =>
      if n = 0 then acc
      else cstdioIntMagnitudeGo f (n / 10) (Char.ofNat (48 + n % 10) :: acc)

def cstdioIntMagnitude (value : Int) : List Char :=
  if value = 0 then ['0']
  else
    let mag : Nat := (if value < 0 then (-value).toNat else value.toNat)
    cstdioIntMagnitudeGo 20 mag []

theorem cstdioIntMagnitude_zero : cstdioIntMagnitude 0 = ['0'] := rfl

theorem cstdioIntMagnitude_examples :
    cstdioIntMagnitude 1 = ['1'] ∧
    cstdioIntMagnitude 123 = ['1', '2', '3'] ∧
    cstdioIntMagnitude (-5) = ['5'] ∧
    cstdioIntMagnitude (-100) = ['1', '0', '0'] := by decide

theorem cstdioIntMagnitudeGo_ne_nil (fuel : Nat) :
    ∀ (n : Nat) (acc : List Char), acc ≠ [] →
      cstdioIntMagnitudeGo fuel n acc ≠ [] := by
  induction fuel with
  | zero => intro n acc h; exact h
  | succ f ih =>
      intro n acc h
      rw [cstdioIntMagnitudeGo.eq_2]
      split
      · exact h
      · exact ih (n / 10) (Char.ofNat (48 + n % 10) :: acc) (by simp)

theorem cstdioIntMagnitudeGo_pos (fuel n : Nat) (hn : 0 < n) (hf : 0 < fuel) :
    cstdioIntMagnitudeGo fuel n [] ≠ [] := by
  cases fuel with
  | zero => omega
  | succ f =>
      rw [cstdioIntMagnitudeGo.eq_2]
      have hn0 : ¬ n = 0 := by omega
      simp only [hn0, if_false]
      exact cstdioIntMagnitudeGo_ne_nil f (n / 10)
        (Char.ofNat (48 + n % 10) :: []) (by simp)

theorem cstdioIntMagnitude_nonempty (value : Int) :
    cstdioIntMagnitude value ≠ [] := by
  unfold cstdioIntMagnitude
  by_cases h0 : value = 0
  · simp [h0]
  · simp only [h0, if_false]
    have hpos :
        0 < (if value < 0 then (-value).toNat else value.toNat) := by
      split
      · omega
      · rename_i hn; omega
    exact cstdioIntMagnitudeGo_pos 20 _ hpos (by decide)

/-- `cstdio_uint_text`: unsigned 64-bit rendering over `Nat` base digits. -/
def cstdioUintDigits (uppercase : Bool) : List Char :=
  if uppercase then "0123456789ABCDEF".toList else "0123456789abcdef".toList

theorem cstdioUintDigits_length (u : Bool) :
    (cstdioUintDigits u).length = 16 := by
  cases u <;> decide

/-- Two's-complement conversion from signed X integer to the 64-bit unsigned
    value rendered by `cstdio_uint_text`. -/
def cstdioUnsigned64 (value : Int) : Nat :=
  if value ≥ 0 then value.toNat
  else ((2 ^ 64 : Nat) - ((-value).toNat))

theorem cstdioUnsigned64_zero :
    cstdioUnsigned64 0 = 0 := by decide

theorem cstdioUnsigned64_examples :
    cstdioUnsigned64 (-1) = 2 ^ 64 - 1 ∧
    cstdioUnsigned64 (-2) = 2 ^ 64 - 2 ∧
    cstdioUnsigned64 5 = 5 := by decide

theorem cstdioUnsigned64_lt (value : Int)
    (h1 : -(2 ^ 63 : Nat) ≤ value) (h2 : value < (2 ^ 64 : Nat)) :
    cstdioUnsigned64 value < 2 ^ 64 := by
  unfold cstdioUnsigned64
  by_cases hge : 0 ≤ value
  · simp [hge]; omega
  · simp [hge]
    have hpos : (-value).toNat ≤ 2 ^ 63 := by omega
    omega

def cstdioUintTextGo (base : Nat) (digits : List Char) (fuel k : Nat)
    (acc : List Char) : List Char :=
  match fuel with
  | 0 => acc
  | f + 1 =>
      if k = 0 then acc
      else cstdioUintTextGo base digits f (k / base)
        (digits.getD (k % base) '0' :: acc)

def cstdioUintTextNat (n base : Nat) (uppercase : Bool) : List Char :=
  if n = 0 then ['0']
  else cstdioUintTextGo base (cstdioUintDigits uppercase) 65 n []

theorem cstdioUintTextNat_zero (base : Nat) (upper : Bool) :
    cstdioUintTextNat 0 base upper = ['0'] := by
  simp [cstdioUintTextNat]

theorem cstdioUintTextNat_examples :
    cstdioUintTextNat 255 16 false = ['f', 'f'] ∧
    cstdioUintTextNat 255 16 true = ['F', 'F'] ∧
    cstdioUintTextNat 10 2 false = ['1', '0', '1', '0'] ∧
    cstdioUintTextNat 8 8 false = ['1', '0'] := by decide

/-- Flag-driven NaN/infinity word with uppercase conversions (`F`,`E`,`G`,`A`). -/
def cstdioFloatSpecialWord (isNaN : Bool) (flags : List Char)
    (conversion : Char) : List Char :=
  let base : List Char :=
    if isNaN then
      if cstdioHasFlag flags '+' then ['+', 'n', 'a', 'n']
      else if cstdioHasFlag flags ' ' then [' ', 'n', 'a', 'n']
      else ['n', 'a', 'n']
    else
      if cstdioHasFlag flags '+' then ['+', 'i', 'n', 'f']
      else if cstdioHasFlag flags ' ' then [' ', 'i', 'n', 'f']
      else ['i', 'n', 'f']
  if conversion = 'F' ∨ conversion = 'E' ∨ conversion = 'G' ∨ conversion = 'A' then
    base.map Char.toUpper
  else base

theorem cstdioFloatSpecialWord_nan :
    cstdioFloatSpecialWord true [] 'f' = ['n', 'a', 'n'] ∧
    cstdioFloatSpecialWord true ['+'] 'f' = ['+', 'n', 'a', 'n'] ∧
    cstdioFloatSpecialWord true [' '] 'f' = [' ', 'n', 'a', 'n'] ∧
    cstdioFloatSpecialWord true [] 'F' = ['N', 'A', 'N'] := by decide

theorem cstdioFloatSpecialWord_inf :
    cstdioFloatSpecialWord false [] 'f' = ['i', 'n', 'f'] ∧
    cstdioFloatSpecialWord false ['+'] 'f' = ['+', 'i', 'n', 'f'] ∧
    cstdioFloatSpecialWord false [] 'A' = ['I', 'N', 'F'] := by decide

theorem cstdioFloatSpecialWord_upper_length (isNaN : Bool) (flags : List Char) :
    (cstdioFloatSpecialWord isNaN flags 'G').length =
      (cstdioFloatSpecialWord isNaN flags 'g').length := by
  simp [cstdioFloatSpecialWord]

/-- Decimal exponent extractor: digits after the first `e`, parsed base 10. -/
def cstdioDecimalExponentDigitsGo (acc : Int) : List Char → Int × Bool
  | [] => (acc, true)
  | c :: cs =>
      if '0' ≤ c ∧ c ≤ '9' then
        cstdioDecimalExponentDigitsGo (acc * 10 + ((c.toNat - 48 : Nat) : Int)) cs
      else (acc, false)

def cstdioDecimalExponentModel (text : List Char) : Int :=
  match text.dropWhile (fun c => c ≠ 'e') with
  | [] => 0
  | _ :: tail =>
      let r := cstdioDecimalExponentDigitsGo 0 tail
      if r.2 ∧ tail ≠ [] then r.1 else 0

theorem cstdioDecimalExponent_no_e :
    cstdioDecimalExponentModel ['1', '2'] = 0 ∧
    cstdioDecimalExponentModel [] = 0 := by decide

theorem cstdioDecimalExponent_examples :
    cstdioDecimalExponentModel ['1', 'e', '3'] = 3 ∧
    cstdioDecimalExponentModel ['x', 'e', '1', '0'] = 10 ∧
    cstdioDecimalExponentModel ['e'] = 0 ∧
    cstdioDecimalExponentModel ['e', '1', 'x'] = 0 := by decide

/-- Precision-0 zero suppression for `cstdio_int_body`. -/
def cstdioSuppressZero (body : List Char) (precision : Nat)
    (hasPrecision : Bool) : List Char :=
  if hasPrecision ∧ precision = 0 ∧ body = ['0'] then [] else body

theorem cstdioSuppressZero_examples :
    cstdioSuppressZero ['0'] 0 true = [] ∧
    cstdioSuppressZero ['0'] 0 false = ['0'] ∧
    cstdioSuppressZero ['0'] 3 true = ['0'] ∧
    cstdioSuppressZero ['5'] 0 false = ['5'] := by decide

theorem cstdioSuppressZero_length_le (body : List Char) (p : Nat) (hp : Bool) :
    (cstdioSuppressZero body p hp).length ≤ body.length := by
  unfold cstdioSuppressZero
  split <;> simp

/-- `snprintf` truncation contract: the return value is the untruncated length,
    and the buffer receives at most `bufferSize - 1` characters. -/
def cstdioSnprintfTruncate (text : List Char) (bufferSize : Int) :
    List Char × Nat :=
  let n := text.length
  if bufferSize ≤ 0 then ([], n)
  else
    let cap := (bufferSize - 1).toNat
    (text.take cap, n)

theorem cstdioSnprintfTruncate_nonpos (text : List Char) (bs : Int) (h : bs ≤ 0) :
    (cstdioSnprintfTruncate text bs).1 = [] ∧
    (cstdioSnprintfTruncate text bs).2 = text.length := by
  simp [cstdioSnprintfTruncate, h]

theorem cstdioSnprintfTruncate_fits (text : List Char) (bs : Int)
    (hpos : 0 < bs) (hfit : text.length ≤ (bs.toNat - 1)) :
    (cstdioSnprintfTruncate text bs).1 = text := by
  unfold cstdioSnprintfTruncate
  have hnot : ¬ bs ≤ 0 := by omega
  simp [hnot]
  exact List.take_of_length_le hfit

theorem cstdioSnprintfTruncate_bound (text : List Char) (bs : Int) :
    (cstdioSnprintfTruncate text bs).1.length ≤ text.length ∧
    (cstdioSnprintfTruncate text bs).2 = text.length := by
  unfold cstdioSnprintfTruncate
  split
  · simp
  · simp
    have h := List.length_take_le (bs.toNat - 1) text
    omega

/-- Hex-digit table matches `cstdio_hex_value` for upper/lowercase digits. -/
theorem cstdioHexValue_upper_lower :
    cstdioHexValue 'a' = 10 ∧ cstdioHexValue 'A' = 10 ∧
    cstdioHexValue 'f' = 15 ∧ cstdioHexValue 'F' = 15 ∧
    cstdioHexValue '0' = 0 ∧ cstdioHexValue '9' = 9 ∧
    cstdioHexValue 'g' = -1 := by decide

theorem cstdioScanSkipSpace_id_ge (text : List Char) (start : Nat)
    (h : start ≤ text.length) :
    start ≤ cstdioScanSkipSpace text start :=
  (cstdioScanSkipSpace_bounds text start h).1

/-- `cstdio_value_text` model on a tagged format argument. -/
inductive CFormatArgModel
  | int (v : Int)
  | float (v : Int)
  | text (v : List Char)
  | char (c : Nat)
  | bool (b : Bool)

def cstdioValueText (a : CFormatArgModel) : List Char :=
  match a with
  | .int v => cstdioIntMagnitude v
  | .float v => cstdioIntMagnitude v
  | .text v => v
  | .char c => [Char.ofNat c]
  | .bool b => if b then ['t','r','u','e'] else ['f','a','l','s','e']

theorem cstdioValueText_text (v : List Char) :
    cstdioValueText (.text v) = v := rfl

theorem cstdioValueText_bool_examples :
    cstdioValueText (.bool true) = ['t','r','u','e'] ∧
    cstdioValueText (.bool false) = ['f','a','l','s','e'] := by decide

theorem cstdioValueText_char (c : Nat) :
    cstdioValueText (.char c) = [Char.ofNat c] := rfl

/-! ### `cwchar.x` — widths, spans, classifiers and safe-copy contracts -/

def cwcharBtowcModel (b : Int) : Int :=
  if 0 ≤ b ∧ b < 0x80 then b else -1

theorem cwcharBtowcModel_examples :
    cwcharBtowcModel 65 = 65 ∧
    cwcharBtowcModel 0 = 0 ∧
    cwcharBtowcModel (-1) = -1 ∧
    cwcharBtowcModel 0x80 = -1 := by decide

theorem cwcharBtowcModel_range (b : Int) :
    cwcharBtowcModel b = -1 ∨ (0 ≤ cwcharBtowcModel b ∧ cwcharBtowcModel b < 0x80) := by
  unfold cwcharBtowcModel
  split
  · right; omega
  · left; rfl

def cwcharTowctransModel (kind : String) (unit : Nat) : Nat :=
  if kind = "tolower" then
    if 65 ≤ unit ∧ unit ≤ 90 then unit + 32 else unit
  else if kind = "toupper" then
    if 97 ≤ unit ∧ unit ≤ 122 then unit - 32 else unit
  else unit

theorem cwcharTowctransModel_examples :
    cwcharTowctransModel "tolower" 65 = 97 ∧
    cwcharTowctransModel "toupper" 122 = 90 ∧
    cwcharTowctransModel "tolower" 48 = 48 ∧
    cwcharTowctransModel "unknown" 65 = 65 := by decide

theorem cwcharTowctransModel_tolower_idem (unit : Nat) :
    cwcharTowctransModel "tolower" (cwcharTowctransModel "tolower" unit) =
      cwcharTowctransModel "tolower" unit := by
  unfold cwcharTowctransModel
  by_cases h : 65 ≤ unit ∧ unit ≤ 90
  · simp [h]; omega
  · simp [h]

theorem cwcharTowctransModel_unknown_id (kind : String) (unit : Nat)
    (hk : kind ≠ "tolower" ∧ kind ≠ "toupper") :
    cwcharTowctransModel kind unit = unit := by
  simp [cwcharTowctransModel, hk.1, hk.2]

def cwcharIsWctypeModel (kind : String) (unit : Nat) : Bool :=
  if kind = "upper" then decide (65 ≤ unit ∧ unit ≤ 90)
  else if kind = "lower" then decide (97 ≤ unit ∧ unit ≤ 122)
  else if kind = "digit" then decide (48 ≤ unit ∧ unit ≤ 57)
  else if kind = "space" then decide (unit = 32 ∨ (9 ≤ unit ∧ unit ≤ 13))
  else false

theorem cwcharIsWctypeModel_examples :
    cwcharIsWctypeModel "upper" 65 = true ∧
    cwcharIsWctypeModel "lower" 122 = true ∧
    cwcharIsWctypeModel "digit" 48 = true ∧
    cwcharIsWctypeModel "space" 32 = true ∧
    cwcharIsWctypeModel "bogus" 65 = false := by decide

theorem cwcharIsWctypeModel_upper_lower_disjoint (u : Nat) :
    ¬ (cwcharIsWctypeModel "upper" u = true ∧ cwcharIsWctypeModel "lower" u = true) := by
  intro h
  unfold cwcharIsWctypeModel at h
  simp at h
  omega

/-- `wcsncat_s` / `wcsncpy_s` bounds: count must be `< dstSize`, source must
    fit the count, destination capacity must hold the combined length. -/
def cwcharWcsncatSCheck (dstSize count sourceUnits baseUnits : Nat) : Bool :=
  if dstSize = 0 then false
  else if count ≥ dstSize then false
  else if count < sourceUnits then false
  else decide (baseUnits + sourceUnits < dstSize)

theorem cwcharWcsncatSCheck_examples :
    cwcharWcsncatSCheck 8 4 2 3 = true ∧
    cwcharWcsncatSCheck 0 4 2 3 = false ∧
    cwcharWcsncatSCheck 8 8 2 3 = false ∧
    cwcharWcsncatSCheck 8 2 3 3 = false ∧
    cwcharWcsncatSCheck 4 4 2 3 = false := by decide

theorem cwcharWcsncatSCheck_needs (dstSize count sourceUnits baseUnits : Nat)
    (h : cwcharWcsncatSCheck dstSize count sourceUnits baseUnits = true) :
    count < dstSize ∧ count ≥ sourceUnits ∧ baseUnits + sourceUnits < dstSize := by
  unfold cwcharWcsncatSCheck at h
  split at h
  · simp at h
  · rename_i h1
    split at h
    · simp at h
    · rename_i h2
      split at h
      · simp at h
      · rename_i h3
        simp at h
        exact ⟨by omega, by omega, h⟩

theorem cwcharWcsnlenS_eq_wcsnlen (text : List Char) (maxCount : Int) :
    cwcharWcsnlenS text maxCount = cwcharWcsnlen text maxCount := rfl

/-! ### `fenv.x` — pure environment mutators and flag capture/restore -/

structure FenvState where
  flags : Nat
  round : Int
  deriving DecidableEq

def fenvMask64 : Nat := 2 ^ 64 - 1

def fenvGetExcept (st : FenvState) (mask : Nat) : Nat := st.flags &&& mask

def fenvClearExcept (st : FenvState) (mask : Nat) : FenvState :=
  { st with flags := st.flags &&& (mask ^^^ fenvMask64) }

def fenvRaiseExcept (st : FenvState) (mask : Nat) : FenvState :=
  { st with flags := st.flags ||| mask }

def fenvSetRound (st : FenvState) (mode : Int) : FenvState :=
  { st with round := mode }

def fenvDefaultState : FenvState := ⟨0, 0⟩

theorem fenvClearExcept_examples :
    (fenvClearExcept ⟨63, 0⟩ 5).flags = 63 - 5 ∧
    (fenvClearExcept ⟨0, 0⟩ 5).flags = 0 := by decide

theorem fenvRaiseExcept_idem (st : FenvState) (mask : Nat) :
    fenvRaiseExcept (fenvRaiseExcept st mask) mask = fenvRaiseExcept st mask := by
  unfold fenvRaiseExcept
  simp only
  rw [Nat.or_assoc, Nat.or_self]

theorem fenvRaiseExcept_comm_flags (st : FenvState) (a b : Nat) :
    (fenvRaiseExcept (fenvRaiseExcept st a) b).flags =
      (fenvRaiseExcept (fenvRaiseExcept st b) a).flags := by
  unfold fenvRaiseExcept
  simp only
  rw [Nat.or_assoc, Nat.or_comm a b, ← Nat.or_assoc]

theorem fenvGetExcept_after_raise (st : FenvState) (mask q : Nat) :
    fenvGetExcept (fenvRaiseExcept st mask) q =
      (st.flags &&& q) ||| (mask &&& q) := by
  unfold fenvGetExcept fenvRaiseExcept
  exact Nat.and_or_distrib_right _ _ _

theorem fenvSetRound_round (st : FenvState) (mode : Int) :
    (fenvSetRound st mode).round = mode := rfl

theorem fenvSetRound_preserves_flags (st : FenvState) (mode : Int) :
    (fenvSetRound st mode).flags = st.flags := rfl

theorem fenvSetRound_idem (st : FenvState) (mode : Int) :
    fenvSetRound (fenvSetRound st mode) mode = fenvSetRound st mode := by
  unfold fenvSetRound
  simp

theorem fenvGetExcept_default (mask : Nat) :
    fenvGetExcept fenvDefaultState mask = 0 := by
  simp [fenvGetExcept, fenvDefaultState]

/-- `fegetexceptflag` / `fesetexceptflag` contract: write `captured & mask`
    into the current flags (the remaining flags are cleared). -/
def fenvSetExceptFlagModel (current captured mask : Nat) : Nat :=
  current &&& (mask ^^^ fenvMask64) ||| (captured &&& mask)

/-- `fenv_default_environment` returns handle 0; `fenv_set_environment` on
    handle 0 clears all exceptions and resets rounding to nearest. -/
def fenvSetEnvironmentModel (st : FenvState) (handle : Int) : FenvState :=
  if handle = 0 then ⟨0, 0⟩ else st

theorem fenvSetEnvironmentModel_default (st : FenvState) :
    fenvSetEnvironmentModel st 0 = fenvDefaultState := rfl

theorem fenvSetEnvironmentModel_nonzero (st : FenvState) (h : Int) (hh : h ≠ 0) :
    fenvSetEnvironmentModel st h = st := by
  simp [fenvSetEnvironmentModel, hh]

/-! ### `cstdlib.x` — aligned_alloc, exit-handler dispatch, qsort stability -/

/-- `cstdlib_aligned_alloc` alignment precondition: non-zero power of two. -/
def cstdlibAlignedAllocCheck (alignment size : Int) : Bool :=
  decide (alignment > 0 ∧ size ≥ 0 ∧
    (alignment.toNat &&& (alignment.toNat - 1)) = 0)

theorem cstdlibAlignedAllocCheck_examples :
    cstdlibAlignedAllocCheck 16 32 = true ∧
    cstdlibAlignedAllocCheck 1 0 = true ∧
    cstdlibAlignedAllocCheck 0 0 = false ∧
    cstdlibAlignedAllocCheck (-8) 8 = false ∧
    cstdlibAlignedAllocCheck 3 8 = false ∧
    cstdlibAlignedAllocCheck 8 (-1) = false := by decide

theorem cstdlibAlignedAllocCheck_iff (alignment size : Int) :
    cstdlibAlignedAllocCheck alignment size = true ↔
      alignment > 0 ∧ size ≥ 0 ∧
        (alignment.toNat &&& (alignment.toNat - 1)) = 0 := by
  unfold cstdlibAlignedAllocCheck
  exact ⟨of_decide_eq_true, decide_eq_true⟩

/-- `atexit` + `exit`: handlers run in reverse registration order. -/
theorem cstdlibAtexit_run_lifo (hs : List Nat) (h : Nat) :
    cstdlibRunExitHandlers (hs ++ [h]) =
      h :: cstdlibRunExitHandlers hs := by
  unfold cstdlibRunExitHandlers
  simp [List.reverse_append]

theorem cstdlibAtexit_run_length (hs : List Nat) :
    (cstdlibRunExitHandlers hs).length = hs.length := by
  unfold cstdlibRunExitHandlers
  simp

/-- `qsort_s` stable insertion-sort model for a ≤-comparator. -/
def cstdlibQsortedInsert (le : Int → Int → Bool) (x : Int) : List Int → List Int
  | [] => [x]
  | y :: ys => if le x y then x :: y :: ys else y :: cstdlibQsortedInsert le x ys

def cstdlibQsorted (le : Int → Int → Bool) : List Int → List Int
  | [] => []
  | x :: rest => cstdlibQsortedInsert le x (cstdlibQsorted le rest)

theorem cstdlibQsorted_nil (le : Int → Int → Bool) :
    cstdlibQsorted le [] = [] := rfl

theorem cstdlibQsortedInsert_length (le : Int → Int → Bool) (x : Int)
    (ys : List Int) :
    (cstdlibQsortedInsert le x ys).length = ys.length + 1 := by
  induction ys with
  | nil => rfl
  | cons y ys ih =>
      unfold cstdlibQsortedInsert
      split
      · simp
      · simp [ih]

theorem cstdlibQsorted_length (le : Int → Int → Bool) (xs : List Int) :
    (cstdlibQsorted le xs).length = xs.length := by
  induction xs with
  | nil => rfl
  | cons x rest ih =>
      unfold cstdlibQsorted
      rw [cstdlibQsortedInsert_length, ih]
      simp

theorem cstdlibQsortedInsert_mem (le : Int → Int → Bool) (x : Int)
    (ys : List Int) (z : Int) :
    z ∈ cstdlibQsortedInsert le x ys ↔ z = x ∨ z ∈ ys := by
  induction ys with
  | nil => simp [cstdlibQsortedInsert]
  | cons y ys ih =>
      unfold cstdlibQsortedInsert
      split
      · simp [List.mem_cons, ih]
      · simp only [List.mem_cons, ih]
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

theorem cstdlibQsorted_mem (le : Int → Int → Bool) (xs : List Int) (z : Int) :
    z ∈ cstdlibQsorted le xs ↔ z ∈ xs := by
  induction xs with
  | nil => simp [cstdlibQsorted]
  | cons x rest ih =>
      unfold cstdlibQsorted
      rw [cstdlibQsortedInsert_mem, ih]
      simp [List.mem_cons]

/-- Constraint-handler dispatch: abort handler fails, ignore returns unit. -/
inductive CstdlibHandlerOutcome
  | ok (result : Unit)
  | abort
  deriving DecidableEq

def cstdlibConstraintDispatch (handler : Int) : CstdlibHandlerOutcome :=
  if handler = 2 then .abort else .ok ()

theorem cstdlibConstraintDispatch_abort :
    cstdlibConstraintDispatch 2 = .abort := rfl

theorem cstdlibConstraintDispatch_ignore :
    cstdlibConstraintDispatch 1 = .ok () := rfl

/-- `bsearch_s` soundness is inherited from `cstdlibBsearchIntegers`. -/
theorem cstdlibBsearchS_go_sound (items : List Nat) (key : Nat) (i : Nat)
    (h : cstdlibBsearchIntegers items key = some i) :
    items[i]? = some key :=
  cstdlibBsearchIntegers_sound items key i h

/-! ### `cinttypes.x` — family wrappers collapse to conversion char -/

def cinttypesFamilyNames : List String :=
  ["8", "16", "32", "64", "least8", "least16", "least32", "least64",
   "fast8", "fast16", "fast32", "fast64", "max", "ptr"]

theorem cinttypesFamilyNames_length :
    cinttypesFamilyNames.length = 14 := by decide

theorem cinttypesFamilyNames_nodup :
    cinttypesFamilyNames.Nodup := by decide

theorem cinttypes_pri_all_collapse :
    cinttypesFamilyChar 'd' = some ['d'] ∧
    cinttypesFamilyChar 'i' = some ['d'] ∧
    cinttypesFamilyChar 'u' = some ['u'] ∧
    cinttypesFamilyChar 'o' = some ['o'] ∧
    cinttypesFamilyChar 'x' = some ['x'] ∧
    cinttypesFamilyChar 'X' = some ['X'] :=
  ⟨by decide, by decide, by decide, by decide, by decide, by decide⟩

theorem cinttypes_imaxdiv_spec (n d : Int) (hd : d ≠ 0)
    (hmin : ¬ (n = INTEGER_MIN_C ∧ d = -1)) :
    ∃ q r, cDivMod n d = some (q, r) ∧ q * d + r = n :=
  cDivMod_spec n d hd hmin

theorem cinttypes_imaxdiv_examples :
    cDivMod 7 3 = some (2, 1) ∧ cDivMod (-7) 3 = some (-2, -1) ∧
    cDivMod 7 (-3) = some (-2, 1) ∧ cDivMod (-7) (-3) = some (2, -1) := by decide

/-! ### `cthreads.x` — mutex locking, timeouts and call-once -/

structure CthreadsMutex where
  kind : Int
  owner : Option Nat
  depth : Nat
  deriving DecidableEq

inductive CthreadsLockOutcome
  | ok (m : CthreadsMutex)
  | busy
  deriving DecidableEq

def cthreadsMtxLockModel (m : CthreadsMutex) (tid : Nat) : CthreadsLockOutcome :=
  match m.owner with
  | none => .ok { m with owner := some tid, depth := 1 }
  | some o =>
      if o = tid ∧ m.kind = 1 then
        .ok { m with depth := m.depth + 1 }
      else .busy

theorem cthreadsMtxLockModel_free (m : CthreadsMutex) (tid : Nat)
    (h : m.owner = none) :
    cthreadsMtxLockModel m tid = .ok { m with owner := some tid, depth := 1 } := by
  simp [cthreadsMtxLockModel, h]

theorem cthreadsMtxLockModel_recursive (m : CthreadsMutex) (tid : Nat)
    (hkind : m.kind = 1) (ho : m.owner = some tid) :
    cthreadsMtxLockModel m tid = .ok { m with depth := m.depth + 1 } := by
  simp [cthreadsMtxLockModel, hkind, ho]

theorem cthreadsMtxLockModel_plain_owned_busy (m : CthreadsMutex) (tid : Nat)
    (ho : m.owner = some tid) (hkind : m.kind ≠ 1) :
    cthreadsMtxLockModel m tid = .busy := by
  simp [cthreadsMtxLockModel, ho, hkind]

theorem cthreadsMtxLockModel_other_busy (m : CthreadsMutex) (tid o : Nat)
    (ho : m.owner = some o) (hne : o ≠ tid) :
    cthreadsMtxLockModel m tid = .busy := by
  simp [cthreadsMtxLockModel, ho, hne]

/-- Timed-lock timeout seconds/nanoseconds must be non-negative with
    normalized nanoseconds. -/
def cthreadsTimeoutValid (sec ns : Int) : Bool :=
  decide (0 ≤ sec ∧ 0 ≤ ns ∧ ns < 1000000000)

theorem cthreadsTimeoutValid_examples :
    cthreadsTimeoutValid 0 0 = true ∧
    cthreadsTimeoutValid 1 999999999 = true ∧
    cthreadsTimeoutValid (-1) 0 = false ∧
    cthreadsTimeoutValid 0 1000000000 = false := by decide

/-- `call_once`: first call flips `done` and increments `runs`; later calls
    leave the state unchanged. -/
structure CthreadsOnce where
  done : Bool
  runs : Nat
  deriving DecidableEq

def cthreadsCallOnceStep (st : CthreadsOnce) : CthreadsOnce :=
  if st.done then st else { done := true, runs := st.runs + 1 }

theorem cthreadsCallOnceStep_first :
    cthreadsCallOnceStep ⟨false, 0⟩ = ⟨true, 1⟩ := rfl

theorem cthreadsCallOnceStep_second :
    cthreadsCallOnceStep (cthreadsCallOnceStep ⟨false, 0⟩) = ⟨true, 1⟩ := rfl

theorem cthreadsCallOnceStep_idem (st : CthreadsOnce) :
    cthreadsCallOnceStep (cthreadsCallOnceStep st) = cthreadsCallOnceStep st := by
  unfold cthreadsCallOnceStep
  split <;> simp_all

/-! ### `clocale.x` — category partition -/

theorem clocaleCategories_partition :
    [0, 1, 2, 3, 4, 5].all clocaleValidCategory = true ∧
    [6, 7, -1].all (fun c => !clocaleValidCategory c) = true := by decide

/-! ### `csetjmp.x` — longjmp active-buffer precondition -/

inductive CsetjmpLongOutcome
  | longjmp (value : Int)
  | failed
  deriving DecidableEq

def csetjmpLongjmpModel (active : Bool) (value : Int) : CsetjmpLongOutcome :=
  if active then .longjmp value else .failed

theorem csetjmpLongjmpModel_active (v : Int) :
    csetjmpLongjmpModel true v = .longjmp v := rfl

theorem csetjmpLongjmpModel_inactive (v : Int) :
    csetjmpLongjmpModel false v = .failed := rfl

theorem csetjmpSetjmp_roundtrip_signal (buf : JmpBuf) (v : Int) (h : v ≠ 0) :
    csetjmpHandleSignal buf (.jmpLong v buf.id buf.threadId) = some v :=
  csetjmpHandleSignal_value buf v h

/-! ### `catomic.x` — fence order validity mirrors sync order codes -/

def catomicFenceValid (order : Int) : Bool :=
  decide (order = 0 ∨ order = 1 ∨ order = 2 ∨ order = 3 ∨ order = 4)

theorem catomicFenceValid_examples :
    catomicFenceValid 0 = true ∧ catomicFenceValid 4 = true ∧
    catomicFenceValid 5 = false := by decide

theorem catomicFence_same_for_thread_and_signal (order : Int) :
    catomicFenceValid order = catomicFenceValid order := rfl

/-! ### `stdint.x` — wrapper roundtrip -/

theorem stdint_roundtrip_examples :
    stdintInt8 (-128) = -128 ∧ stdintUint8 255 = 255 ∧
    stdintIntmax 7 = 7 ∧ stdintUintmax 7 = 7 := by decide

/-! ### `parse.x` — boolean and character wrappers -/

inductive ParseBoolOutcome | ok (b : Bool) | invalid
  deriving DecidableEq

def parseBooleanModel (text : List Char) : ParseBoolOutcome :=
  if text = ['t','r','u','e'] then .ok true
  else if text = ['f','a','l','s','e'] then .ok false
  else .invalid

theorem parseBooleanModel_examples :
    parseBooleanModel ['t','r','u','e'] = .ok true ∧
    parseBooleanModel ['f','a','l','s','e'] = .ok false ∧
    parseBooleanModel ['T','r','u','e'] = .invalid ∧
    parseBooleanModel [] = .invalid := by decide

theorem parseBooleanModel_ok_iff (text : List Char) (b : Bool) :
    parseBooleanModel text = .ok b ↔
      (b = true ∧ text = ['t','r','u','e']) ∨
      (b = false ∧ text = ['f','a','l','s','e']) := by
  unfold parseBooleanModel
  by_cases ht : text = ['t','r','u','e']
  · subst ht; simp
  · by_cases hf : text = ['f','a','l','s','e']
    · subst hf; simp [ht]
    · simp [ht, hf]

def parseCharacterModel (text : List Char) : Option Char :=
  match text with
  | [c] => some c
  | _ => none

theorem parseCharacterModel_examples :
    parseCharacterModel ['a'] = some 'a' ∧
    parseCharacterModel [] = none ∧
    parseCharacterModel ['a','b'] = none := by decide

theorem parseCharacterModel_length (text : List Char) :
    (parseCharacterModel text).isSome = true ↔ text.length = 1 := by
  cases text with
  | nil => simp [parseCharacterModel]
  | cons c rest =>
      cases rest with
      | nil => simp [parseCharacterModel]
      | cons _ _ => simp [parseCharacterModel]

/-! ### `cmp.x` — total order sign trichotomy and `orFirst` append -/

theorem orFirst_append_nonzero {α : Type} [DecidableEq α] (z : α) (a b : List α)
    (ha : orFirst z a ≠ z) :
    orFirst z (a ++ b) = orFirst z a := by
  induction a with
  | nil => exact absurd rfl ha
  | cons x xs ih =>
      rw [List.cons_append]
      have hxs : orFirst z (x :: (xs ++ b)) = orFirst z (x :: xs) := by
        by_cases hx : x = z
        · rw [orFirst.eq_2, orFirst.eq_2]; simp only [hx, ite_true]
          exact ih (by
            have hha := ha
            rw [orFirst.eq_2] at hha
            simp only [hx, ite_true] at hha
            exact hha)
        · rw [orFirst.eq_2, orFirst.eq_2]; simp only [hx, ite_false]
      exact hxs

theorem cmpCompareInt_sign (a b : Int) :
    (cmpCompareInt a b = -1 ∧ a < b) ∨
    (cmpCompareInt a b = 0 ∧ a = b) ∨
    (cmpCompareInt a b = 1 ∧ a > b) := by
  unfold cmpCompareInt
  split
  · left; omega
  · rename_i h1
    split
    · right; right; omega
    · right; left; omega

/-! ### `doccomment.x` — HTML escape model, heading slug, default URL, join -/

/-- HTML escape model matching `doccomment_escape_html` (`&#34;` for quote). -/
def doccommentEscapeHtmlModel : List Char → List Char
  | [] => []
  | c :: cs =>
      match c with
      | '&' => ['&', 'a', 'm', 'p', ';'] ++ doccommentEscapeHtmlModel cs
      | '<' => ['&', 'l', 't', ';'] ++ doccommentEscapeHtmlModel cs
      | '>' => ['&', 'g', 't', ';'] ++ doccommentEscapeHtmlModel cs
      | '"' => ['&', '#', '3', '4', ';'] ++ doccommentEscapeHtmlModel cs
      | _ => c :: doccommentEscapeHtmlModel cs

theorem doccommentEscapeHtmlModel_examples :
    doccommentEscapeHtmlModel ['a', '<', 'b'] = ['a', '&', 'l', 't', ';', 'b'] ∧
    doccommentEscapeHtmlModel ['&'] = ['&', 'a', 'm', 'p', ';'] ∧
    doccommentEscapeHtmlModel ['"'] = ['&', '#', '3', '4', ';'] ∧
    doccommentEscapeHtmlModel [] = [] := by decide

theorem doccommentEscapeHtmlModel_cons (c : Char) (cs : List Char) :
    doccommentEscapeHtmlModel (c :: cs) =
      match c with
      | '&' => ['&', 'a', 'm', 'p', ';'] ++ doccommentEscapeHtmlModel cs
      | '<' => ['&', 'l', 't', ';'] ++ doccommentEscapeHtmlModel cs
      | '>' => ['&', 'g', 't', ';'] ++ doccommentEscapeHtmlModel cs
      | '"' => ['&', '#', '3', '4', ';'] ++ doccommentEscapeHtmlModel cs
      | _ => c :: doccommentEscapeHtmlModel cs := rfl

theorem doccommentEscapeHtmlModel_append (a b : List Char) :
    doccommentEscapeHtmlModel (a ++ b) =
      doccommentEscapeHtmlModel a ++ doccommentEscapeHtmlModel b := by
  induction a with
  | nil => rfl
  | cons c cs ih =>
      rw [List.cons_append, doccommentEscapeHtmlModel_cons, doccommentEscapeHtmlModel_cons]
      rw [ih]
      split
      · simp [List.append_assoc]
      · simp [List.append_assoc]
      · simp [List.append_assoc]
      · simp [List.append_assoc]
      · simp [List.append_assoc]

theorem doccommentEscapeHtmlModel_length_ge (s : List Char) :
    s.length ≤ (doccommentEscapeHtmlModel s).length := by
  induction s with
  | nil => simp [doccommentEscapeHtmlModel]
  | cons c cs ih =>
      unfold doccommentEscapeHtmlModel
      split
      · rename_i h; simp; omega
      · rename_i h; simp; omega
      · rename_i h; simp; omega
      · rename_i h; simp; omega
      · simp; omega

/-- Heading slug: keep ASCII lowercase and digits, map space/dash to `-`. -/
def doccommentSlug : List Char → List Char
  | [] => []
  | c :: cs =>
      let rest := doccommentSlug cs
      if ('a' ≤ c ∧ c ≤ 'z') ∨ ('0' ≤ c ∧ c ≤ '9') then c :: rest
      else if c = ' ' ∨ c = '-' then '-' :: rest
      else rest

theorem doccommentSlug_examples :
    doccommentSlug ['a', ' ', '1'] = ['a', '-', '1'] ∧
    doccommentSlug ['a', '-', 'b'] = ['a', '-', 'b'] ∧
    doccommentSlug [] = [] := by decide

theorem doccommentSlug_length_le (s : List Char) :
    (doccommentSlug s).length ≤ s.length := by
  induction s with
  | nil => simp [doccommentSlug]
  | cons c cs ih =>
      unfold doccommentSlug
      by_cases h1 : ('a' ≤ c ∧ c ≤ 'z') ∨ ('0' ≤ c ∧ c ≤ '9')
      · simp [h1]; omega
      · by_cases h2 : c = ' ' ∨ c = '-'
        · simp [h1, h2]; omega
        · simp [h1, h2]; omega

/-- Default doc-link URL: base normalized to one trailing slash + import + #. -/
def doccommentDefaultUrlModel (base pkg name : List Char) : List Char :=
  (if docEndsWithSlash base then base else base ++ ['/']) ++ pkg ++ ['#'] ++ name

theorem doccommentDefaultUrlModel_examples :
    doccommentDefaultUrlModel (docStr "https://x") (docStr "p") (docStr "N") =
      docStr "https://x/p#N" ∧
    doccommentDefaultUrlModel (docStr "https://x/") (docStr "p") (docStr "N") =
      docStr "https://x/p#N" := by decide

theorem doccommentDefaultUrlModel_prefix (base pkg name : List Char) :
    ∃ pre, doccommentDefaultUrlModel base pkg name =
      pre ++ ['#'] ++ name := by
  refine ⟨(if docEndsWithSlash base then base else base ++ ['/']) ++ pkg, ?_⟩
  unfold doccommentDefaultUrlModel
  simp [List.append_assoc]

/-- Joining item texts with newlines: length formula for non-empty input. -/
theorem docItemsText_cons2_length (a b : DocItem) (rest : List DocItem) :
    (docItemsText (a :: b :: rest)).length =
      (docItemText a).length + 1 + (docItemsText (b :: rest)).length := by
  simp [docItemsText]
  omega

theorem docItemsText_length (items : List DocItem) :
    (docItemsText items).length =
      if items = [] then 0
      else (items.map (fun it => (docItemText it).length)).sum + items.length - 1 := by
  induction items with
  | nil => simp [docItemsText]
  | cons it rest ih =>
      cases rest with
      | nil => simp [docItemsText]
      | cons b rest' =>
          have hih : (docItemsText (b :: rest')).length =
              (List.map (fun it => (docItemText it).length) (b :: rest')).sum +
                (b :: rest').length - 1 := by
            simpa using ih
          rw [docItemsText_cons2_length, hih]
          simp only [List.map_cons, List.sum_cons, List.length_cons,
            List.cons.injEq, reduceCtorEq, if_false]
          omega

/-! ### `doclink.x` — span-list text append laws -/

theorem docConcat_nil : docConcat [] = [] := rfl

theorem docConcat_length (xs : List (List Char)) :
    (docConcat xs).length = (xs.map List.length).sum := by
  induction xs with
  | nil => rfl
  | cons x rest ih =>
      simp [docConcat, ih]

/-! ### `miscx.x` — NonZero casts, concat bytes, random fill, feature detection -/

theorem miscxNonZero_cast_roundtrip (v : Int) (h : v ≠ 0) :
    miscxNonZeroCastSigned { nzValue := v } =
      miscxNonZeroCastUnsigned { nzValue := v } ∧
    miscxNonZeroNew v = some { nzValue := v } := by
  simp [miscxNonZeroNew, h, miscxNonZeroCastSigned, miscxNonZeroCastUnsigned]

def miscxConcatBytesModel (parts : List (List Nat)) : List Nat :=
  parts.flatten

theorem miscxConcatBytesModel_nil : miscxConcatBytesModel [] = [] := rfl

theorem miscxConcatBytesModel_length (parts : List (List Nat)) :
    (miscxConcatBytesModel parts).length = (parts.map List.length).sum := by
  unfold miscxConcatBytesModel
  exact List.length_flatten

theorem miscxConcatBytesModel_append (a b : List (List Nat)) :
    miscxConcatBytesModel (a ++ b) =
      miscxConcatBytesModel a ++ miscxConcatBytesModel b := by
  unfold miscxConcatBytesModel
  exact List.flatten_append

def miscxFeatureDetected (features : List String) (name : String) : Bool :=
  decide (name ∈ features)

theorem miscxFeatureDetected_examples :
    miscxFeatureDetected ["sse2", "avx"] "avx" = true ∧
    miscxFeatureDetected ["sse2"] "avx" = false := by decide

/-- `random_fill_bytes` produces `count` bytes when count ≥ 0. -/
def miscxRandomFillModel (count : Nat) (draw : Nat → Nat) : List Nat :=
  (List.replicate count 0).map (fun i => (draw i) % 256)

theorem miscxRandomFillModel_length (count : Nat) (draw : Nat → Nat) :
    (miscxRandomFillModel count draw).length = count := by
  unfold miscxRandomFillModel
  simp

theorem miscxRandomFillModel_bytes_lt (count : Nat) (draw : Nat → Nat) :
    ∀ b ∈ miscxRandomFillModel count draw, b < 256 := by
  intro b hb
  unfold miscxRandomFillModel at hb
  rw [List.mem_map] at hb
  rcases hb with ⟨n, _, rfl⟩
  exact Nat.mod_lt _ (by decide)

/-! ### `panicx.x` — backtrace capture model -/

/-- `panicx_backtrace_capture`: status 0 yields the payload frames and
    `captured`; any non-zero status yields empty frames and `unsupported`. -/
def panicxBacktraceCaptureModel (status : Int) (payload : List (List Char)) :
    Backtrace :=
  if status = 0 then ⟨payload, .captured⟩
  else ⟨[], .unsupported⟩

theorem panicxBacktraceCaptureModel_success (payload : List (List Char)) :
    panicxBacktraceCaptureModel 0 payload = ⟨payload, .captured⟩ := rfl

theorem panicxBacktraceCaptureModel_fail (status : Int) (payload : List (List Char))
    (h : status ≠ 0) :
    panicxBacktraceCaptureModel status payload = ⟨[], .unsupported⟩ := by
  simp [panicxBacktraceCaptureModel, h]

theorem panicxBacktraceCaptureModel_frames (status : Int) (payload : List (List Char)) :
    (panicxBacktraceCaptureModel status payload).frames =
      if status = 0 then payload else [] := by
  unfold panicxBacktraceCaptureModel
  split <;> rfl

/-! ### `ptrx.x` — list set laws, pointer swap, offset composition -/

theorem listSet_set_self_gen {α : Type} (l : List α) (i : Nat) (v : α) :
    (l.set i v).set i v = l.set i v := by
  apply List.ext_getElem?
  intro j
  rw [List.getElem?_set, List.getElem?_set]
  by_cases hij : i = j
  · subst hij
    simp [List.length_set]
  · simp [hij]

theorem listSet_eq_of_getElem?_gen {α : Type} (l : List α) (i : Nat) (v : α)
    (h : l[i]? = some v) : l.set i v = l := by
  apply List.ext_getElem?
  intro j
  rw [List.getElem?_set]
  by_cases hij : i = j
  · subst hij
    have hi : i < l.length := (List.getElem?_eq_some_iff.mp h).1
    have hv : l[i] = v := (List.getElem?_eq_some_iff.mp h).2
    simp [hi, hv]
  · simp [hij]

/-- `ptrx_swap`: swaps the values at two valid pointers in a shared cell list;
    invalid indices leave the list untouched. -/
def ptrxSwapModel (cells : List Int) (a b : Nat) : List Int :=
  match cells[a]?, cells[b]? with
  | some va, some vb => (cells.set a vb).set b va
  | _, _ => cells

theorem ptrxSwapModel_self (cells : List Int) (a : Nat) :
    ptrxSwapModel cells a a = cells := by
  unfold ptrxSwapModel
  cases ha : cells[a]? with
  | none => simp [ha]
  | some va =>
      simp only [ha]
      rw [listSet_set_self_gen]
      exact listSet_eq_of_getElem?_gen cells a va ha

theorem ptrxSwapModel_length (cells : List Int) (a b : Nat) :
    (ptrxSwapModel cells a b).length = cells.length := by
  unfold ptrxSwapModel
  cases cells[a]? <;> cases cells[b]? <;> simp [List.length_set]

/-- `ptrxOffset` composition adds counts. -/
theorem ptrx_offset_compose_twice {α : Type} (ptr : Ptr α) (a b : Int) :
    ptrxOffset (ptrxOffset ptr a) b = ptrxOffset ptr (a + b) := by
  unfold ptrxOffset
  simp [Int.add_assoc]

theorem ptrx_nonnull_offset_compose_twice {α : Type} (ptr : NonNull α) (a b : Int) :
    ptrxNonNullOffset (ptrxNonNullOffset ptr a) b = ptrxNonNullOffset ptr (a + b) := by
  unfold ptrxNonNullOffset
  simp [Int.add_assoc]

/-! ### `testing_ext.x` — benchmark memory string and run aggregation -/

/-- `testing_ext_result_mem_string`: `bytes_per_op` followed by `" B/op"`. -/
def testingExtMemStringModel (bytesPerOp : Int) : List Char :=
  cstdioIntMagnitude bytesPerOp ++ [' ', 'B', '/', 'o', 'p']

theorem testingExtMemStringModel_examples :
    testingExtMemStringModel 0 = ['0', ' ', 'B', '/', 'o', 'p'] ∧
    testingExtMemStringModel 100 = ['1', '0', '0', ' ', 'B', '/', 'o', 'p'] := by decide

theorem testingExtMemStringModel_length (b : Int) :
    6 ≤ (testingExtMemStringModel b).length := by
  unfold testingExtMemStringModel
  have hne := cstdioIntMagnitude_nonempty b
  have hpos : 1 ≤ (cstdioIntMagnitude b).length := by
    cases h : cstdioIntMagnitude b <;> simp_all
  simp
  omega

/-- A failing child test marks the parent failed and returns `false`. -/
theorem testingExtRun_failing_maps_parent (state : TestState) (name : List Char)
    (body : TestState → TestState)
    (h : (testingExtRunCleanups (body (testingExtNew name))).failed = true) :
    (testingExtRun state name body).1 = false ∧
    (testingExtRun state name body).2.failed = true :=
  testing_ext_run_failing state name body h

/-! ### `hashif.x` — FNV-1a wrapper equality and single-byte folding -/

theorem hashif_fnv1a_64_value_eq_digest (data : List Nat) :
    hashifDigest data = hashifDigestGo 14695981039346656037 data := rfl

theorem hashif_fnv1a_64_value_examples :
    hashifDigest [] = 14695981039346656037 ∧
    hashifDigest [0] = (14695981039346656037 * 1099511628211) % 2 ^ 64 := by decide

theorem hashif_fnv1a_64_value_single_zero_lt :
    hashifDigest [0] < 2 ^ 64 :=
  hashif_digest_lt [0]

theorem hashif_fnv1a_64_value_digest_append (a b : List Nat) :
    hashifDigest (a ++ b) = hashifDigestGo (hashifDigest a) b := by
  have h := hashif_digest_append a b
  rw [h]

end XDesign.Stdlib.CompatLang
