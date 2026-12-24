/-
  XDesign.Stdlib.CompatCIntrMore
  ------------------------------
  Complementary Lean 4 contract models and machine-checked theorems for
  pure helpers in the C-compatibility layer (`stdlib/ext/compat-c/`) and
  two core modules that had little or no prior Lean coverage:

  * `cstdio.x`   — stream constants, setvbuf/setbuf validation, fopen mode
                    parsing, CFormatValue -> integer conversion
  * `cwchar.x`   — `fwide` orientation state, `wcsncpy` capacity contract,
                    `mbrtowc` empty/success/error contract
  * `cstdlib.x`  — memalignment partition, calloc overflow/zero count,
                    aligned_alloc alignment/size outcomes
  * `cthreads.x` — join/detach precondition state machines, recursive mutex
                    unlock, absolute-deadline conversion for timed waits
  * `fenv.x`     — platform-kind selection, exception-flag capture/restore,
                    default-environment update
  * `cstdver.x`  — all C23 header version constants/functions, native endian
  * `cerrno.x`   — full errno code table and distinctness
  * `stdint.x`   — 28 fixed-width aliases and wrapper involution
  * `cinttypes.x`— 84 PRI + 70 SCN wrapper table completeness, generic vs
                    explicit fragment nuance (`cinttypes_pri("i") = "d"` while
                    `cinttypes_prii8()` returns `"i"`)
  * `intrinsics.x` — select same-value idempotence, raw_eq symmetry/false,
                    generic prefetch/static-known constants
  * `simdx.x`    — iota/repeat/zeros, extract, join, interlace/deinterlace,
                    mask counts/first-true, reverse, rotate left/right,
                    element shifts, prefix scan, merge shift, vector-length
                    suggestion

  Only Lean core (`Init`) is imported; no Mathlib.  All proofs are
  constructive kernel-checked terms.  Conditional reasoning uses `by_cases`
  with `ite_eq_left`/`ite_eq_right` and `omega`.  Source runtime/IO/thread/FPU
  effects are abstracted as described in
  `formal/ProofLedgerCompatCIntrMore.md`.
-/
import Init

namespace XDesign.Stdlib.CompatCIntrMore

/-! ## `cstdio.x` — stream constants, vbuf, mode parsing, value conversion -/
def CSTDIO_IOFBF : Int := 0
def CSTDIO_IOLBF : Int := 1
def CSTDIO_IONBF : Int := 2
def CSTDIO_BUFSIZ : Int := 8192
def CSTDIO_EOF : Int := -1
def CSTDIO_FOPEN_MAX : Int := 20
def CSTDIO_FILENAME_MAX : Int := 260
def CSTDIO_L_TMPNAM : Int := 20
def CSTDIO_TMP_MAX : Int := 238328
def CSTDIO_SEEK_SET : Int := 0
def CSTDIO_SEEK_CUR : Int := 1
def CSTDIO_SEEK_END : Int := 2
def CSTDIO_L_TMPNAM_S : Int := 20
def CSTDIO_TMP_MAX_S : Int := 238328
def CSTDIO_PRINTF_NAN_LEN_MAX : Int := 26
def CSTDIO_FPOS_TYPE : String := "integer"

theorem cstdio_stream_constants :
    CSTDIO_IOFBF = 0 ∧ CSTDIO_IOLBF = 1 ∧ CSTDIO_IONBF = 2 ∧
    CSTDIO_BUFSIZ = 8192 ∧ CSTDIO_EOF = -1 ∧ CSTDIO_FOPEN_MAX = 20 ∧
    CSTDIO_FILENAME_MAX = 260 ∧ CSTDIO_L_TMPNAM = 20 ∧
    CSTDIO_TMP_MAX = 238328 ∧ CSTDIO_SEEK_SET = 0 ∧
    CSTDIO_SEEK_CUR = 1 ∧ CSTDIO_SEEK_END = 2 ∧
    CSTDIO_L_TMPNAM_S = 20 ∧ CSTDIO_TMP_MAX_S = 238328 ∧
    CSTDIO_PRINTF_NAN_LEN_MAX = 26 ∧ CSTDIO_FPOS_TYPE = "integer" ∧
    CSTDIO_IOFBF ≠ CSTDIO_IOLBF ∧ CSTDIO_IOLBF ≠ CSTDIO_IONBF ∧
    CSTDIO_SEEK_SET ≠ CSTDIO_SEEK_CUR ∧ CSTDIO_SEEK_CUR ≠ CSTDIO_SEEK_END ∧
    CSTDIO_BUFSIZ = 2 * 4096 ∧ CSTDIO_TMP_MAX = 62 * 62 * 62 ∧
    CSTDIO_EOF + 1 = 0 := by
  decide

inductive CstdioVbufResult
  | ok (value : Int)
  | invalidInput
  deriving DecidableEq

def cstdioVbufModel (mode handle : Int) : CstdioVbufResult :=
  if mode ≠ 0 ∧ mode ≠ 1 ∧ mode ≠ 2 then .invalidInput
  else if handle ≤ 0 then .invalidInput
  else .ok 0

theorem cstdioVbufModel_ok_iff (mode handle : Int) :
    cstdioVbufModel mode handle = .ok 0 ↔
      (mode = 0 ∨ mode = 1 ∨ mode = 2) ∧ 0 < handle := by
  unfold cstdioVbufModel
  by_cases hm : mode = 0 ∨ mode = 1 ∨ mode = 2
  · have hnot : ¬ (mode ≠ 0 ∧ mode ≠ 1 ∧ mode ≠ 2) := by
      intro h
      rcases h with ⟨h1, h2, h3⟩
      rcases hm with h | h | h <;> contradiction
    rw [ite_eq_right hnot]
    by_cases hh : handle ≤ 0
    · have hpos : ¬ 0 < handle := by omega
      rw [ite_eq_left hh]
      simp [hm, hpos]
    · have hpos : 0 < handle := by omega
      rw [ite_eq_right hh]
      simp [hm, hpos]
  · have hcond : mode ≠ 0 ∧ mode ≠ 1 ∧ mode ≠ 2 := by
      refine ⟨?_, ?_, ?_⟩
      · intro h; exact hm (Or.inl h)
      · intro h; exact hm (Or.inr (Or.inl h))
      · intro h; exact hm (Or.inr (Or.inr h))
    rw [ite_eq_left hcond]
    simp [hm]

inductive CstdioUnitResult
  | ok
  | invalidInput
  deriving DecidableEq

def cstdioSetbufModel (handle : Int) : CstdioUnitResult :=
  if handle ≤ 0 then .invalidInput else .ok

theorem cstdioSetbufModel_ok_iff (handle : Int) :
    cstdioSetbufModel handle = .ok ↔ 0 < handle := by
  unfold cstdioSetbufModel
  by_cases h : handle ≤ 0
  · have hpos : ¬ 0 < handle := by omega
    rw [ite_eq_left h]
    simp [hpos]
  · have hpos : 0 < handle := by omega
    rw [ite_eq_right h]
    simp [hpos]

structure CstdioMode where
  wantRead : Bool
  wantWrite : Bool
  wantAppend : Bool
  wantTruncate : Bool
  wantCreate : Bool
  deriving DecidableEq

def cstdioModeRest (hasPlus : Bool) : List Char → Option Bool
  | [] => some hasPlus
  | '+' :: rest => if hasPlus then none else cstdioModeRest true rest
  | 'b' :: rest => cstdioModeRest hasPlus rest
  | 'x' :: rest => cstdioModeRest hasPlus rest
  | _ => none

def cstdioModeParse : List Char → Option CstdioMode
  | [] => none
  | first :: rest =>
      match cstdioModeRest false rest with
      | none => none
      | some plus =>
          if first = 'r' then some ⟨true, plus, false, false, false⟩
          else if first = 'w' then some ⟨plus, true, false, true, true⟩
          else if first = 'a' then some ⟨plus, true, true, false, true⟩
          else none

theorem cstdioModeParse_invalid :
    cstdioModeParse [] = none ∧
    cstdioModeParse ['q'] = none ∧
    cstdioModeParse ['r', '+', '+'] = none ∧
    cstdioModeParse ['r', 'z'] = none ∧
    cstdioModeParse ['w', '+', '+'] = none ∧
    cstdioModeParse ['a', 'q'] = none ∧
    cstdioModeParse ['w'] = cstdioModeParse ['w', 'b'] := by
  decide

theorem cstdioModeParse_valid :
    cstdioModeParse ['r'] = some ⟨true, false, false, false, false⟩ ∧
    cstdioModeParse ['r', '+'] = some ⟨true, true, false, false, false⟩ ∧
    cstdioModeParse ['w'] = some ⟨false, true, false, true, true⟩ ∧
    cstdioModeParse ['w', '+'] = some ⟨true, true, false, true, true⟩ ∧
    cstdioModeParse ['a'] = some ⟨false, true, true, false, true⟩ ∧
    cstdioModeParse ['a', '+'] = some ⟨true, true, true, false, true⟩ ∧
    cstdioModeParse ['r', 'b', 'x'] = some ⟨true, false, false, false, false⟩ ∧
    cstdioModeParse ['r', '+', 'b'] = some ⟨true, true, false, false, false⟩ ∧
    cstdioModeParse ['w', 'x', 'b', '+'] = some ⟨true, true, false, true, true⟩ ∧
    cstdioModeParse ['a', 'b', '+', 'x'] = some ⟨true, true, true, false, true⟩ := by
  decide

inductive CstdioArg
  | fmtInt (v : Int)
  | fmtFloat (v : Int)
  | fmtText (v : List Char)
  | fmtChar (c : Nat)
  | fmtBool (b : Bool)
  deriving DecidableEq

def cstdioParseIntOrZero (parse : List Char → Option Int) (text : List Char) : Int :=
  match parse text with
  | some v => v
  | none => 0

def cstdioValueInt (parse : List Char → Option Int) (floor : Int → Int) : CstdioArg → Int
  | .fmtInt v => v
  | .fmtFloat v => floor v
  | .fmtText t => cstdioParseIntOrZero parse t
  | .fmtChar c => Int.ofNat c
  | .fmtBool true => 1
  | .fmtBool false => 0

theorem cstdioParseIntOrZero_spec (parse : List Char → Option Int) (text : List Char)
    (v : Int) :
    (parse text = some v → cstdioParseIntOrZero parse text = v) ∧
    (parse text = none → cstdioParseIntOrZero parse text = 0) := by
  constructor
  · intro h; simp [cstdioParseIntOrZero, h]
  · intro h; simp [cstdioParseIntOrZero, h]

theorem cstdioValueInt_spec (parse : List Char → Option Int) (floor : Int → Int) :
    cstdioValueInt parse floor (.fmtInt 42) = 42 ∧
    cstdioValueInt parse floor (.fmtFloat 7) = floor 7 ∧
    cstdioValueInt parse floor (.fmtChar 65) = 65 ∧
    cstdioValueInt parse floor (.fmtBool true) = 1 ∧
    cstdioValueInt parse floor (.fmtBool false) = 0 ∧
    cstdioValueInt parse floor (.fmtInt 0) = 0 := by
  simp [cstdioValueInt]

/-! ## `cwchar.x` — fwide orientation, wcsncpy capacity, mbrtowc contract -/
inductive CmoreErr
  | outOfRange
  | invalidData
  deriving DecidableEq

inductive CmoreResult (α : Type) where
  | ok (value : α)
  | error (err : CmoreErr)
  deriving DecidableEq

def cwcharFwideLookup (handle : Int) : List (Int × Int) → Option Int
  | [] => none
  | (h, o) :: rest =>
      if h = handle then
        match cwcharFwideLookup handle rest with
        | some o' => some o'
        | none => some o
      else cwcharFwideLookup handle rest

theorem cwcharFwideLookup_append_self :
    ∀ (state : List (Int × Int)) (handle orientation : Int),
      cwcharFwideLookup handle (state ++ [(handle, orientation)]) = some orientation := by
  intro state
  induction state with
  | nil =>
      intro handle orientation
      simp [cwcharFwideLookup]
  | cons e rest ih =>
      intro handle orientation
      rcases e with ⟨h, o⟩
      simp only [List.cons_append]
      unfold cwcharFwideLookup
      by_cases hh : h = handle
      · have hrec := ih handle orientation
        simp [hh, hrec]
      · have hrec := ih handle orientation
        simp [hh, hrec]

def cwcharFwideModel (state : List (Int × Int)) (handle mode : Int) :
    Int × List (Int × Int) :=
  match cwcharFwideLookup handle state with
  | some o => (o, state)
  | none =>
      if mode = 0 then (0, state)
      else
        let orientation : Int := if mode > 0 then 1 else -1
        (orientation, state ++ [(handle, orientation)])

theorem cwcharFwideModel_existing (state : List (Int × Int)) (handle mode o : Int)
    (h : cwcharFwideLookup handle state = some o) :
    cwcharFwideModel state handle mode = (o, state) := by
  simp [cwcharFwideModel, h]

theorem cwcharFwideModel_absent (state : List (Int × Int)) (handle mode : Int)
    (h : cwcharFwideLookup handle state = none) :
    cwcharFwideModel state handle mode =
      if mode = 0 then (0, state)
      else
        let orientation : Int := if mode > 0 then 1 else -1
        (orientation, state ++ [(handle, orientation)]) := by
  simp [cwcharFwideModel, h]

theorem cwcharFwideModel_sticky (state : List (Int × Int)) (handle mode mode' : Int)
    (h : cwcharFwideLookup handle state = none) (hpos : 0 < mode) :
    cwcharFwideModel (cwcharFwideModel state handle mode).2 handle mode' =
      (1, (cwcharFwideModel state handle mode).2) := by
  have h0 : mode ≠ 0 := by omega
  have hfirst : cwcharFwideModel state handle mode =
      (1, state ++ [(handle, 1)]) := by
    rw [cwcharFwideModel_absent state handle mode h]
    rw [ite_eq_right h0]
    simp [hpos]
  rw [hfirst]
  exact cwcharFwideModel_existing (state ++ [(handle, 1)]) handle mode' 1
    (cwcharFwideLookup_append_self state handle 1)

def cwcharWcsncpyModel (count : Int) (dstBytes : Nat) : CmoreResult Nat :=
  if count ≤ 0 then .ok 0
  else if dstBytes < count.toNat * 2 then .error .outOfRange
  else .ok count.toNat

theorem cwcharWcsncpyModel_spec (count : Int) (dstBytes : Nat) :
    (count ≤ 0 → cwcharWcsncpyModel count dstBytes = .ok 0) ∧
    (0 < count → dstBytes < count.toNat * 2 →
      cwcharWcsncpyModel count dstBytes = .error .outOfRange) ∧
    (0 < count → count.toNat * 2 ≤ dstBytes →
      cwcharWcsncpyModel count dstBytes = .ok count.toNat) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; unfold cwcharWcsncpyModel; rw [ite_eq_left h]
  · intro hp hsmall; unfold cwcharWcsncpyModel
    have hnot : ¬ count ≤ 0 := by omega
    rw [ite_eq_right hnot, ite_eq_left hsmall]
  · intro hp hbig; unfold cwcharWcsncpyModel
    have hnot : ¬ count ≤ 0 := by omega
    have hnotsmall : ¬ dstBytes < count.toNat * 2 := by omega
    rw [ite_eq_right hnot, ite_eq_right hnotsmall]

def cwcharMbrtowcModel (inputLen : Nat) (decode : Option (Char × Int)) :
    CmoreResult (Char × Int) :=
  if inputLen = 0 then .ok (Char.ofNat 0, 0)
  else
    match decode with
    | some p => .ok p
    | none => .error .invalidData

theorem cwcharMbrtowcModel_spec (inputLen : Nat) (decode : Option (Char × Int)) :
    (inputLen = 0 → cwcharMbrtowcModel inputLen decode = .ok (Char.ofNat 0, 0)) ∧
    (inputLen ≠ 0 → ∀ (c : Char) (next : Int), decode = some (c, next) →
      cwcharMbrtowcModel inputLen decode = .ok (c, next)) ∧
    (inputLen ≠ 0 → decode = none →
      cwcharMbrtowcModel inputLen decode = .error .invalidData) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; unfold cwcharMbrtowcModel; rw [ite_eq_left h]
  · intro h c next hd; unfold cwcharMbrtowcModel
    rw [ite_eq_right h]; simp [hd]
  · intro h hd; unfold cwcharMbrtowcModel
    rw [ite_eq_right h]; simp [hd]

/-! ## `cstdlib.x` — memalignment, calloc overflow, aligned_alloc -/
def INTEGER_MAX_STDLIB : Int := 9223372036854775807

def cstdlibZeroBuffer (size : Int) : Option (List Nat) :=
  if size < 0 then none else some (List.replicate size.toNat 0)

def cstdlibCalloc (count size : Int) : Option (List Nat) :=
  if count < 0 ∨ size < 0 then none
  else if count ≠ 0 ∧ size > INTEGER_MAX_STDLIB / count then none
  else cstdlibZeroBuffer (count * size)

def cstdlibMemalignment (size : Int) : Int :=
  if size ≤ 0 then 0 else if size ≥ 16 then 16 else 8

theorem cstdlibMemalignment_partition (size : Int) :
    (cstdlibMemalignment size = 0 ↔ size ≤ 0) ∧
    (cstdlibMemalignment size = 16 ↔ 16 ≤ size) ∧
    (cstdlibMemalignment size = 8 ↔ 0 < size ∧ size < 16) := by
  unfold cstdlibMemalignment
  by_cases h0 : size ≤ 0
  · have h16 : ¬ 16 ≤ size := by omega
    have hmid : ¬ (0 < size ∧ size < 16) := by omega
    constructor
    · simp [h0]
    · constructor <;> simp [h0, h16, hmid]
  · by_cases h16 : 16 ≤ size
    · have hmid : ¬ (0 < size ∧ size < 16) := by omega
      constructor
      · simp [h0, h16]
      · constructor <;> simp [h0, h16, hmid]
    · have hmid : 0 < size ∧ size < 16 := by omega
      constructor
      · constructor <;> simp [h0, h16]
      · constructor <;> simp [h0, h16, hmid]

theorem cstdlibCalloc_overflow (count size : Int)
    (hc0 : 0 ≤ count) (hs0 : 0 ≤ size) (hcne : count ≠ 0)
    (hover : INTEGER_MAX_STDLIB / count < size) :
    cstdlibCalloc count size = none := by
  unfold cstdlibCalloc
  have hnotneg : ¬ (count < 0 ∨ size < 0) := by omega
  have hcond : count ≠ 0 ∧ size > INTEGER_MAX_STDLIB / count := ⟨hcne, hover⟩
  rw [ite_eq_right hnotneg, ite_eq_left hcond]

theorem cstdlibCalloc_zero_count (size : Int) (h : 0 ≤ size) :
    cstdlibCalloc 0 size = some [] := by
  unfold cstdlibCalloc cstdlibZeroBuffer
  simp
  exact h

inductive CstdlibAllocErr
  | invalidInput
  | outOfRange
  deriving DecidableEq

inductive CstdlibAllocResult
  | ok (size : Nat)
  | error (err : CstdlibAllocErr)
  deriving DecidableEq

def cstdlibAlignedAllocModel (alignment size : Int) : CstdlibAllocResult :=
  if alignment ≤ 0 ∨ (alignment.toNat &&& (alignment.toNat - 1)) ≠ 0 then
    .error .invalidInput
  else if size < 0 then .error .outOfRange
  else .ok size.toNat

theorem cstdlibAlignedAllocModel_spec (alignment size : Int) :
    (alignment ≤ 0 → cstdlibAlignedAllocModel alignment size = .error .invalidInput) ∧
    (0 < alignment → (alignment.toNat &&& (alignment.toNat - 1)) ≠ 0 →
        cstdlibAlignedAllocModel alignment size = .error .invalidInput) ∧
    (0 < alignment → (alignment.toNat &&& (alignment.toNat - 1)) = 0 → size < 0 →
        cstdlibAlignedAllocModel alignment size = .error .outOfRange) ∧
    (0 < alignment → (alignment.toNat &&& (alignment.toNat - 1)) = 0 → 0 ≤ size →
        cstdlibAlignedAllocModel alignment size = .ok size.toNat) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold cstdlibAlignedAllocModel
    rw [ite_eq_left (Or.inl h)]
  · intro hp hne
    unfold cstdlibAlignedAllocModel
    rw [ite_eq_left (Or.inr hne)]
  · intro hp hpow hneg
    unfold cstdlibAlignedAllocModel
    have hnot : ¬ (alignment ≤ 0 ∨ (alignment.toNat &&& (alignment.toNat - 1)) ≠ 0) := by
      intro h
      rcases h with h | h
      · omega
      · exact h hpow
    rw [ite_eq_right hnot, ite_eq_left hneg]
  · intro hp hpow hs
    unfold cstdlibAlignedAllocModel
    have hnot : ¬ (alignment ≤ 0 ∨ (alignment.toNat &&& (alignment.toNat - 1)) ≠ 0) := by
      intro h
      rcases h with h | h
      · omega
      · exact h hpow
    have hnotneg : ¬ size < 0 := by omega
    rw [ite_eq_right hnot, ite_eq_right hnotneg]

/-! ## `cthreads.x` — join/detach state, mutex unlock, timed-wait deadline -/
structure CthreadsThreadState where
  started : Bool
  detached : Bool
  joined : Bool
  hasHandle : Bool
  result : Option Int
  deriving DecidableEq

inductive CthreadsThreadErr
  | notStarted
  | alreadyDetached
  | detached
  | alreadyJoined
  | missingHandle
  | runtimeFailure
  deriving DecidableEq

inductive CthreadsThreadOutcome where
  | ok (value : Int)
  | error (err : CthreadsThreadErr)
  deriving DecidableEq

def cthreadsJoinModel (st : CthreadsThreadState) (joinSucceeds : Bool) :
    CthreadsThreadOutcome × CthreadsThreadState :=
  if ¬ st.started then (.error .notStarted, st)
  else if st.detached then (.error .detached, st)
  else if st.joined then (.error .alreadyJoined, st)
  else if ¬ st.hasHandle then (.error .missingHandle, st)
  else if joinSucceeds then
    (.ok (st.result.getD 0), { st with joined := true })
  else (.error .runtimeFailure, st)

theorem cthreadsJoinModel_preconditions (st : CthreadsThreadState)
    (joinSucceeds : Bool) :
    (st.started = false →
      cthreadsJoinModel st joinSucceeds = (.error .notStarted, st)) ∧
    (st.started = true → st.detached = true →
      cthreadsJoinModel st joinSucceeds = (.error .detached, st)) ∧
    (st.started = true → st.detached = false → st.joined = true →
      cthreadsJoinModel st joinSucceeds = (.error .alreadyJoined, st)) ∧
    (st.started = true → st.detached = false → st.joined = false →
      st.hasHandle = false →
      cthreadsJoinModel st joinSucceeds = (.error .missingHandle, st)) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; unfold cthreadsJoinModel; simp [h]
  · intro hs hd; unfold cthreadsJoinModel; simp [hs, hd]
  · intro hs hd hj; unfold cthreadsJoinModel; simp [hs, hd, hj]
  · intro hs hd hj hh; unfold cthreadsJoinModel; simp [hs, hd, hj, hh]

theorem cthreadsJoinModel_completion (st : CthreadsThreadState)
    (joinSucceeds : Bool)
    (hs : st.started = true) (hd : st.detached = false)
    (hj : st.joined = false) (hh : st.hasHandle = true) :
    cthreadsJoinModel st joinSucceeds =
      if joinSucceeds then
        (.ok (st.result.getD 0), { st with joined := true })
      else (.error .runtimeFailure, st) := by
  cases joinSucceeds with
  | true =>
      simp [cthreadsJoinModel, hs, hd, hj, hh]
  | false =>
      simp [cthreadsJoinModel, hs, hd, hj, hh]

def cthreadsDetachModel (st : CthreadsThreadState) (detachSucceeds : Bool) :
    CthreadsThreadOutcome × CthreadsThreadState :=
  if st.detached then (.error .alreadyDetached, st)
  else if st.joined then (.error .alreadyJoined, st)
  else if ¬ st.hasHandle then (.error .missingHandle, st)
  else if detachSucceeds then (.ok 0, { st with detached := true })
  else (.error .runtimeFailure, st)

theorem cthreadsDetachModel_spec (st : CthreadsThreadState)
    (detachSucceeds : Bool) :
    (st.detached = true →
      cthreadsDetachModel st detachSucceeds = (.error .alreadyDetached, st)) ∧
    (st.detached = false → st.joined = true →
      cthreadsDetachModel st detachSucceeds = (.error .alreadyJoined, st)) ∧
    (st.detached = false → st.joined = false → st.hasHandle = false →
      cthreadsDetachModel st detachSucceeds = (.error .missingHandle, st)) ∧
    (st.detached = false → st.joined = false → st.hasHandle = true →
      detachSucceeds = true →
      cthreadsDetachModel st detachSucceeds =
        (.ok 0, { st with detached := true })) ∧
    (st.detached = false → st.joined = false → st.hasHandle = true →
      detachSucceeds = false →
      cthreadsDetachModel st detachSucceeds = (.error .runtimeFailure, st)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h; unfold cthreadsDetachModel; simp [h]
  · intro hd hj; unfold cthreadsDetachModel; simp [hd, hj]
  · intro hd hj hh; unfold cthreadsDetachModel; simp [hd, hj, hh]
  · intro hd hj hh hs; unfold cthreadsDetachModel; simp [hd, hj, hh, hs]
  · intro hd hj hh hs; unfold cthreadsDetachModel; simp [hd, hj, hh, hs]

structure CthreadsMutexState where
  kind : Int
  owner : Option Nat
  depth : Nat
  deriving DecidableEq

def cthreadsMtxUnlockModel (m : CthreadsMutexState) (tid : Nat) :
    CthreadsMutexState × Bool :=
  if m.owner = some tid then
    if m.depth > 1 then ({ m with depth := m.depth - 1 }, false)
    else ({ m with owner := none, depth := 0 }, true)
  else (m, true)

theorem cthreadsMtxUnlockModel_spec (m : CthreadsMutexState) (tid : Nat) :
    (m.owner = some tid → 1 < m.depth →
      cthreadsMtxUnlockModel m tid =
        ({ m with depth := m.depth - 1 }, false)) ∧
    (m.owner = some tid → m.depth ≤ 1 →
      cthreadsMtxUnlockModel m tid =
        ({ m with owner := none, depth := 0 }, true)) ∧
    (m.owner ≠ some tid →
      cthreadsMtxUnlockModel m tid = (m, true)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro ho hgt
    unfold cthreadsMtxUnlockModel
    rw [ite_eq_left ho]
    have hgt' : m.depth > 1 := hgt
    rw [ite_eq_left hgt']
  · intro ho hle
    unfold cthreadsMtxUnlockModel
    rw [ite_eq_left ho]
    have hnot : ¬ m.depth > 1 := by omega
    rw [ite_eq_right hnot]
  · intro hne
    unfold cthreadsMtxUnlockModel
    rw [ite_eq_right hne]

def cthreadsTimedWaitDecision (timeoutSeconds timeoutNanoseconds nowNanoseconds : Int) :
    Option Int :=
  let remaining := timeoutSeconds * 1000000000 + timeoutNanoseconds - nowNanoseconds
  if remaining ≤ 0 then none else some remaining

theorem cthreadsTimedWaitDecision_spec (timeoutSeconds timeoutNanoseconds nowNanoseconds : Int) :
    (timeoutSeconds * 1000000000 + timeoutNanoseconds ≤ nowNanoseconds →
      cthreadsTimedWaitDecision timeoutSeconds timeoutNanoseconds nowNanoseconds = none) ∧
    (nowNanoseconds < timeoutSeconds * 1000000000 + timeoutNanoseconds →
      cthreadsTimedWaitDecision timeoutSeconds timeoutNanoseconds nowNanoseconds =
        some (timeoutSeconds * 1000000000 + timeoutNanoseconds - nowNanoseconds)) := by
  constructor
  · intro h
    unfold cthreadsTimedWaitDecision
    have hrem : timeoutSeconds * 1000000000 + timeoutNanoseconds - nowNanoseconds ≤ 0 := by
      omega
    rw [ite_eq_left hrem]
  · intro h
    unfold cthreadsTimedWaitDecision
    have hrem : ¬ (timeoutSeconds * 1000000000 + timeoutNanoseconds - nowNanoseconds ≤ 0) := by
      omega
    rw [ite_eq_right hrem]

/-! ## `fenv.x` — platform kind, exception flag mask, default update -/
structure FenvFlagSet where
  invalid : Bool
  divByZero : Bool
  overflow : Bool
  underflow : Bool
  inexact : Bool
  deriving DecidableEq

structure FenvFlagMask where
  invalid : Bool
  divByZero : Bool
  overflow : Bool
  underflow : Bool
  inexact : Bool
  deriving DecidableEq

def fenvApplyMask (mask : FenvFlagMask) (current captured : FenvFlagSet) : FenvFlagSet :=
  { invalid := if mask.invalid then captured.invalid else current.invalid
    divByZero := if mask.divByZero then captured.divByZero else current.divByZero
    overflow := if mask.overflow then captured.overflow else current.overflow
    underflow := if mask.underflow then captured.underflow else current.underflow
    inexact := if mask.inexact then captured.inexact else current.inexact }

theorem fenvApplyMask_spec (mask : FenvFlagMask) (current captured : FenvFlagSet) :
    (fenvApplyMask mask current captured).invalid =
        (if mask.invalid then captured.invalid else current.invalid) ∧
    (fenvApplyMask mask current captured).divByZero =
        (if mask.divByZero then captured.divByZero else current.divByZero) ∧
    (fenvApplyMask mask current captured).overflow =
        (if mask.overflow then captured.overflow else current.overflow) ∧
    (fenvApplyMask mask current captured).underflow =
        (if mask.underflow then captured.underflow else current.underflow) ∧
    (fenvApplyMask mask current captured).inexact =
        (if mask.inexact then captured.inexact else current.inexact) ∧
    fenvApplyMask mask (fenvApplyMask mask current captured) captured =
        fenvApplyMask mask current captured := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_⟩
  cases mask with
  | mk mi md mo mu mx =>
      cases mi <;> cases md <;> cases mo <;> cases mu <;> cases mx <;>
        simp [fenvApplyMask]

theorem fenvApplyMask_examples :
    fenvApplyMask ⟨true, true, true, true, true⟩
        ⟨true, false, true, false, true⟩ ⟨false, true, true, false, false⟩ =
      ⟨false, true, true, false, false⟩ ∧
    fenvApplyMask ⟨true, false, false, false, true⟩
        ⟨true, false, true, false, true⟩ ⟨false, true, true, false, false⟩ =
      ⟨false, false, true, false, false⟩ := by
  decide

structure FenvEnvState where
  flags : FenvFlagSet
  round : Int
  deriving DecidableEq

def fenvUpdateDefault (st : FenvEnvState) : FenvEnvState :=
  { st with round := 0 }

theorem fenvUpdateDefault_spec (st : FenvEnvState) :
    (fenvUpdateDefault st).flags = st.flags ∧
    (fenvUpdateDefault st).round = 0 := by
  constructor <;> rfl

def fenvPlatformKindModel (family arch : String) : String :=
  if family = "windows" then "windows"
  else if arch = "arm64" ∨ arch = "aarch64" then "unix_arm64"
  else "unix_x86"

theorem fenvPlatformKindModel_spec (family arch : String) :
    (family = "windows" → fenvPlatformKindModel family arch = "windows") ∧
    (family ≠ "windows" → (arch = "arm64" ∨ arch = "aarch64") →
      fenvPlatformKindModel family arch = "unix_arm64") ∧
    (family ≠ "windows" → arch ≠ "arm64" → arch ≠ "aarch64" →
      fenvPlatformKindModel family arch = "unix_x86") := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; unfold fenvPlatformKindModel; rw [ite_eq_left h]
  · intro hf ha; unfold fenvPlatformKindModel; rw [ite_eq_right hf, ite_eq_left ha]
  · intro hf ha1 ha2; unfold fenvPlatformKindModel
    have ha : ¬ (arch = "arm64" ∨ arch = "aarch64") := by
      intro h
      rcases h with h | h
      · exact ha1 h
      · exact ha2 h
    rw [ite_eq_right hf, ite_eq_right ha]

/-! ## `cstdver.x` — C23 header versions and native endian -/
def CSTDVER_COMPLEX : Int := 202311
def CSTDVER_LIMITS : Int := 202311
def CSTDVER_MATH : Int := 202311
def CSTDVER_STDARG : Int := 202311
def CSTDVER_STDATOMIC : Int := 202311
def CSTDVER_STDBIT : Int := 202311
def CSTDVER_STDCKDINT : Int := 202311
def CSTDVER_STDDEF : Int := 202311
def CSTDVER_STDINT : Int := 202311
def CSTDVER_STDIO : Int := 202311
def CSTDVER_STDLIB : Int := 202311
def CSTDVER_STRING : Int := 202311
def CSTDVER_TGMATH : Int := 202311
def CSTDVER_TIME : Int := 202311
def CSTDVER_UCHAR : Int := 202311

def cstdver_complex : Int := 202311
def cstdver_limits : Int := 202311
def cstdver_math : Int := 202311
def cstdver_stdarg : Int := 202311
def cstdver_stdatomic : Int := 202311
def cstdver_stdbit : Int := 202311
def cstdver_stdckdint : Int := 202311
def cstdver_stddef : Int := 202311
def cstdver_stdint : Int := 202311
def cstdver_stdio : Int := 202311
def cstdver_stdlib : Int := 202311
def cstdver_string : Int := 202311
def cstdver_tgmath : Int := 202311
def cstdver_time : Int := 202311
def cstdver_uchar : Int := 202311

theorem cstdver_header_versions :
    CSTDVER_COMPLEX = 202311 ∧ CSTDVER_LIMITS = 202311 ∧
    CSTDVER_MATH = 202311 ∧ CSTDVER_STDARG = 202311 ∧
    CSTDVER_STDATOMIC = 202311 ∧ CSTDVER_STDBIT = 202311 ∧
    CSTDVER_STDCKDINT = 202311 ∧ CSTDVER_STDDEF = 202311 ∧
    CSTDVER_STDINT = 202311 ∧ CSTDVER_STDIO = 202311 ∧
    CSTDVER_STDLIB = 202311 ∧ CSTDVER_STRING = 202311 ∧
    CSTDVER_TGMATH = 202311 ∧ CSTDVER_TIME = 202311 ∧
    CSTDVER_UCHAR = 202311 ∧
    cstdver_complex = 202311 ∧ cstdver_limits = 202311 ∧
    cstdver_math = 202311 ∧ cstdver_stdarg = 202311 ∧
    cstdver_stdatomic = 202311 ∧ cstdver_stdbit = 202311 ∧
    cstdver_stdckdint = 202311 ∧ cstdver_stddef = 202311 ∧
    cstdver_stdint = 202311 ∧ cstdver_stdio = 202311 ∧
    cstdver_stdlib = 202311 ∧ cstdver_string = 202311 ∧
    cstdver_tgmath = 202311 ∧ cstdver_time = 202311 ∧
    cstdver_uchar = 202311 := by
  decide

def cstdverEndianNativeModel (endian : String) : String :=
  if endian = "big" then "big" else "little"

theorem cstdverEndianNativeModel_spec (endian : String) :
    (endian = "big" → cstdverEndianNativeModel endian = "big") ∧
    (endian ≠ "big" → cstdverEndianNativeModel endian = "little") := by
  constructor
  · intro h; unfold cstdverEndianNativeModel; rw [ite_eq_left h]
  · intro h; unfold cstdverEndianNativeModel; rw [ite_eq_right h]

/-! ## `cerrno.x` — errno code table -/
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

theorem cerrno_codes_table_distinct :
    CERRNO_EOK = 0 ∧ CERRNO_EPERM = 1 ∧ CERRNO_ENOENT = 2 ∧
    CERRNO_EIO = 5 ∧ CERRNO_EBADF = 9 ∧ CERRNO_EAGAIN = 11 ∧
    CERRNO_ENOMEM = 12 ∧ CERRNO_EACCES = 13 ∧ CERRNO_EEXIST = 17 ∧
    CERRNO_EINVAL = 22 ∧ CERRNO_ENOSPC = 28 ∧ CERRNO_EPIPE = 32 ∧
    CERRNO_EDOM = 33 ∧ CERRNO_ERANGE = 34 ∧ CERRNO_EILSEQ = 84 ∧
    CERRNO_E2BIG = 7 ∧ CERRNO_EXDEV = 18 ∧ CERRNO_EOVERFLOW = 75 ∧
    List.Nodup [CERRNO_EPERM, CERRNO_ENOENT, CERRNO_EIO, CERRNO_EBADF,
      CERRNO_EAGAIN, CERRNO_ENOMEM, CERRNO_EACCES, CERRNO_EEXIST,
      CERRNO_EINVAL, CERRNO_ENOSPC, CERRNO_EPIPE, CERRNO_EDOM,
      CERRNO_ERANGE, CERRNO_EILSEQ, CERRNO_E2BIG, CERRNO_EXDEV,
      CERRNO_EOVERFLOW] := by
  decide

/-! ## `stdint.x` — alias names and wrapper involution -/
def stdintAliasNames : List String :=
  ["Int8", "Int16", "Int32", "Int64", "Uint8", "Uint16", "Uint32", "Uint64",
   "IntLeast8", "IntLeast16", "IntLeast32", "IntLeast64",
   "UintLeast8", "UintLeast16", "UintLeast32", "UintLeast64",
   "IntFast8", "IntFast16", "IntFast32", "IntFast64",
   "UintFast8", "UintFast16", "UintFast32", "UintFast64",
   "IntMax", "UintMax", "IntPtr", "UintPtr"]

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

theorem stdint_aliases_and_involutions (v : Int) :
    stdintAliasNames.length = 28 ∧
    stdintAliasNames.Nodup ∧
    stdintInt8 (stdintInt8 v) = v ∧
    stdintInt16 (stdintInt16 v) = v ∧
    stdintInt32 (stdintInt32 v) = v ∧
    stdintInt64 (stdintInt64 v) = v ∧
    stdintUint8 (stdintUint8 v) = v ∧
    stdintUint16 (stdintUint16 v) = v ∧
    stdintUint32 (stdintUint32 v) = v ∧
    stdintUint64 (stdintUint64 v) = v ∧
    stdintIntmax (stdintIntmax v) = v ∧
    stdintUintmax (stdintUintmax v) = v := by
  constructor
  · decide
  · constructor
    · decide
    · simp [stdintInt8, stdintInt16, stdintInt32, stdintInt64,
        stdintUint8, stdintUint16, stdintUint32, stdintUint64,
        stdintIntmax, stdintUintmax]

/-! ## `cinttypes.x` — PRI/SCN wrapper tables and fragment nuance -/
def cinttypesFamilySuffixes : List String :=
  ["8", "16", "32", "64", "least8", "least16", "least32", "least64",
   "fast8", "fast16", "fast32", "fast64", "max", "ptr"]

def cinttypesPriConversions : List String := ["d", "i", "o", "u", "x", "X"]
def cinttypesScnConversions : List String := ["d", "i", "o", "u", "x"]

def cinttypesPriWrapperNames : List String :=
  cinttypesPriConversions.flatMap (fun conv =>
    cinttypesFamilySuffixes.map (fun fam => "cinttypes_pri" ++ conv ++ fam))

def cinttypesScnWrapperNames : List String :=
  cinttypesScnConversions.flatMap (fun conv =>
    cinttypesFamilySuffixes.map (fun fam => "cinttypes_scn" ++ conv ++ fam))

theorem cinttypes_wrapper_tables_complete :
    cinttypesFamilySuffixes.length = 14 ∧
    cinttypesPriConversions.length = 6 ∧
    cinttypesScnConversions.length = 5 ∧
    cinttypesPriWrapperNames.length = 84 ∧
    cinttypesScnWrapperNames.length = 70 ∧
    cinttypesPriWrapperNames.Nodup ∧
    cinttypesScnWrapperNames.Nodup := by
  decide

def cinttypesPriGenericFrag (conv : String) : Option String :=
  if conv = "d" ∨ conv = "i" then some "d"
  else if conv = "u" then some "u"
  else if conv = "o" then some "o"
  else if conv = "x" then some "x"
  else if conv = "X" then some "X"
  else none

def cinttypesScnGenericFrag (conv : String) : Option String :=
  if conv = "d" ∨ conv = "i" then some "d"
  else if conv = "u" then some "u"
  else if conv = "o" then some "o"
  else if conv = "x" then some "x"
  else if conv = "X" then some "X"
  else none

def cinttypesExplicitFrag (conv : String) : String := conv

theorem cinttypes_generic_vs_explicit_fragments :
    cinttypesPriGenericFrag "i" = some "d" ∧
    cinttypesPriGenericFrag "d" = some "d" ∧
    cinttypesPriGenericFrag "u" = some "u" ∧
    cinttypesPriGenericFrag "o" = some "o" ∧
    cinttypesPriGenericFrag "x" = some "x" ∧
    cinttypesPriGenericFrag "X" = some "X" ∧
    cinttypesPriGenericFrag "q" = none ∧
    cinttypesScnGenericFrag "i" = some "d" ∧
    cinttypesScnGenericFrag "q" = none ∧
    cinttypesExplicitFrag "i" = "i" ∧
    cinttypesExplicitFrag "X" = "X" ∧
    cinttypesExplicitFrag "d" = "d" := by
  decide

/-! ## `intrinsics.x` — select, raw_eq, prefetch/static-known -/
def intrinsicsSelectMore {α : Type} (condition : Bool) (a b : α) : α :=
  if condition then a else b

theorem intrinsicsSelectMore_same {α : Type} (condition : Bool) (a : α) :
    intrinsicsSelectMore condition a a = a := by
  cases condition <;> rfl

def intrinsicsRawEqMore {α : Type} [DecidableEq α] (a b : α) : Bool :=
  decide (a = b)

theorem intrinsicsRawEqMore_symm_false {α : Type} [DecidableEq α] (a b : α) :
    intrinsicsRawEqMore a b = intrinsicsRawEqMore b a ∧
    (intrinsicsRawEqMore a b = false ↔ a ≠ b) := by
  constructor
  · unfold intrinsicsRawEqMore
    by_cases h : a = b
    · subst h; simp
    · have h' : b ≠ a := fun hb => h hb.symm
      simp [h, h']
  · unfold intrinsicsRawEqMore
    exact decide_eq_false_iff_not

def intrinsicsPrefetchReadDataMore {α : Type} (_value : α) : Unit := ()
def intrinsicsPrefetchReadInstructionMore {α : Type} (_value : α) : Unit := ()
def intrinsicsPrefetchWriteDataMore {α : Type} (_value : α) : Unit := ()
def intrinsicsPrefetchWriteInstructionMore {α : Type} (_value : α) : Unit := ()
def intrinsicsNontemporalStoreMore {α : Type} (_value : α) : Unit := ()
def intrinsicsIsValStaticallyKnownMore {α : Type} (_value : α) : Bool := false

theorem intrinsicsPrefetch_static_spec {α : Type} (value : α) :
    intrinsicsPrefetchReadDataMore value = () ∧
    intrinsicsPrefetchReadInstructionMore value = () ∧
    intrinsicsPrefetchWriteDataMore value = () ∧
    intrinsicsPrefetchWriteInstructionMore value = () ∧
    intrinsicsNontemporalStoreMore value = () ∧
    intrinsicsIsValStaticallyKnownMore value = false := by
  simp [intrinsicsPrefetchReadDataMore, intrinsicsPrefetchReadInstructionMore,
    intrinsicsPrefetchWriteDataMore, intrinsicsPrefetchWriteInstructionMore,
    intrinsicsNontemporalStoreMore, intrinsicsIsValStaticallyKnownMore]

/-! ## `simdx.x` — lane-wise SIMD helper contracts (lists as vectors) -/

def simdxIota (count : Int) : List Nat :=
  if count ≤ 0 then [] else List.range count.toNat

def simdxRepeat {α : Type} (value : α) (count : Int) : List α :=
  if count ≤ 0 then [] else List.replicate count.toNat value

def simdxZeros (count : Int) : List Nat := simdxRepeat 0 count

theorem simdxGenerators_spec :
    (∀ count : Int, (simdxIota count).length =
      (if count ≤ 0 then 0 else count.toNat)) ∧
    (simdxIota 4 = [0, 1, 2, 3] ∧ simdxIota 0 = [] ∧ simdxIota (-2) = []) ∧
    (∀ (α : Type) (v : α) (count : Int),
      (simdxRepeat v count).length = (if count ≤ 0 then 0 else count.toNat) ∧
      (∀ x ∈ simdxRepeat v count, x = v)) ∧
    (simdxRepeat 7 3 = [7, 7, 7] ∧ simdxRepeat 7 0 = [] ∧ simdxRepeat 7 (-1) = []) ∧
    (∀ count : Int, (simdxZeros count).length =
      (if count ≤ 0 then 0 else count.toNat) ∧
      (∀ x ∈ simdxZeros count, x = 0)) := by
  have hrep : ∀ (α : Type) (v : α) (count : Int),
      (simdxRepeat v count).length = (if count ≤ 0 then 0 else count.toNat) ∧
      (∀ x ∈ simdxRepeat v count, x = v) := by
    intro α v count
    constructor
    · unfold simdxRepeat
      by_cases h : count ≤ 0
      · simp [h]
      · simp [h, List.length_replicate]
    · intro x hx
      unfold simdxRepeat at hx
      by_cases h : count ≤ 0
      · simp [h] at hx
      · simp [h] at hx
        exact hx
  refine ⟨?_, ?_, hrep, ?_, ?_⟩
  · intro count
    unfold simdxIota
    by_cases h : count ≤ 0
    · simp [h]
    · simp [h, List.length_range]
  · decide
  · decide
  · intro count
    have h := hrep Nat 0 count
    refine ⟨h.1, ?_⟩
    intro x hx
    exact h.2 x hx

def simdxJoin {α : Type} (first second : List α) : List α := first ++ second

theorem simdxJoin_spec :
    (∀ (α : Type) (first second : List α),
      simdxJoin first second = first ++ second ∧
      (simdxJoin first second).length = first.length + second.length ∧
      (∀ x, x ∈ simdxJoin first second ↔ x ∈ first ∨ x ∈ second)) ∧
    (simdxJoin [1, 2] [3, 4] = [1, 2, 3, 4] ∧
     simdxJoin ([] : List Nat) [5] = [5] ∧
     simdxJoin [5] ([] : List Nat) = [5]) := by
  refine ⟨?_, ?_⟩
  · intro α first second
    refine ⟨rfl, ?_, ?_⟩
    · simp [simdxJoin]
    · intro x; simp [simdxJoin]
  · decide

def simdxDeinterlace {α : Type} : List α → List α × List α
  | [] => ([], [])
  | [a] => ([a], [])
  | a :: b :: rest =>
      let r := simdxDeinterlace rest
      (a :: r.1, b :: r.2)

theorem simdxDeinterlace_spec :
    (∀ (α : Type) (items : List α),
      let r := simdxDeinterlace items
      r.1.length + r.2.length = items.length ∧
      r.2.length ≤ r.1.length ∧
      r.1.length ≤ r.2.length + 1) ∧
    (simdxDeinterlace [1, 2, 3, 4] = ([1, 3], [2, 4]) ∧
     simdxDeinterlace [1, 2, 3] = ([1, 3], [2]) ∧
     simdxDeinterlace ([] : List Nat) = ([], []) ∧
     simdxDeinterlace [7] = ([7], [])) := by
  refine ⟨?_, ?_⟩
  · intro α items
    induction items using simdxDeinterlace.induct with
    | case1 => simp [simdxDeinterlace]
    | case2 a => simp [simdxDeinterlace]
    | case3 a b rest ih =>
        simp only [simdxDeinterlace]
        obtain ⟨hsum, hle1, hle2⟩ := ih
        simp only [List.length_cons]
        refine ⟨?_, ?_, ?_⟩ <;> omega
  · decide

def simdxReverseOrder {α : Type} (items : List α) : List α := items.reverse

theorem simdxReverseOrder_spec :
    (∀ (α : Type) (items : List α),
      (simdxReverseOrder items).length = items.length ∧
      simdxReverseOrder (simdxReverseOrder items) = items) ∧
    (simdxReverseOrder [1, 2, 3] = [3, 2, 1] ∧
     simdxReverseOrder ([] : List Nat) = []) := by
  refine ⟨?_, ?_⟩
  · intro α items
    constructor
    · simp [simdxReverseOrder]
    · simp [simdxReverseOrder]
  · decide

def simdxExtract {α : Type} (items : List α) (index : Int) : Option α :=
  if index < 0 ∨ (items.length : Int) ≤ index then none
  else items[index.toNat]?

theorem simdxExtract_spec :
    (∀ (α : Type) (items : List α) (index : Int),
      index < 0 → simdxExtract items index = none) ∧
    (∀ (α : Type) (items : List α) (index : Int),
      (items.length : Int) ≤ index → simdxExtract items index = none) ∧
    (∀ (α : Type) (items : List α) (index : Int),
      0 ≤ index → (hlt : index.toNat < items.length) →
        simdxExtract items index = some (items[index.toNat]'hlt)) ∧
    (simdxExtract [10, 20, 30] 1 = some 20 ∧
     simdxExtract [10, 20, 30] 0 = some 10 ∧
     simdxExtract [10, 20, 30] 3 = none ∧
     simdxExtract [10, 20, 30] (-1) = none ∧
     simdxExtract ([] : List Nat) 0 = none) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro α items index h
    unfold simdxExtract
    rw [ite_eq_left (Or.inl h)]
  · intro α items index h
    unfold simdxExtract
    rw [ite_eq_left (Or.inr h)]
  · intro α items index h0 hlt
    unfold simdxExtract
    have hle : ¬ (items.length : Int) ≤ index := by
      have hltInt : (index.toNat : Int) < (items.length : Int) :=
        Int.ofNat_lt.mpr hlt
      have hidx : (index.toNat : Int) = index := Int.toNat_of_nonneg h0
      omega
    have hcond : ¬ (index < 0 ∨ (items.length : Int) ≤ index) := by
      intro h
      rcases h with h | h
      · omega
      · exact hle h
    rw [ite_eq_right hcond]
    exact List.getElem?_eq_getElem hlt
  · decide

def simdxInterlace {α : Type} : List α → List α → List α
  | [], _ => []
  | _, [] => []
  | a :: as, b :: bs => a :: b :: simdxInterlace as bs

theorem simdxInterlace_spec :
    (∀ (α : Type) (first second : List α),
      (simdxInterlace first second).length = 2 * min first.length second.length ∧
      (∀ x, x ∈ simdxInterlace first second → x ∈ first ∨ x ∈ second)) ∧
    (simdxInterlace [1, 3] [2, 4, 6] = [1, 2, 3, 4] ∧
     simdxInterlace [1] [2] = [1, 2] ∧
     simdxInterlace ([] : List Nat) [9] = []) := by
  refine ⟨?_, ?_⟩
  · intro α first
    induction first with
    | nil => intro second; simp [simdxInterlace]
    | cons a as ih =>
        intro second
        cases second with
        | nil => simp [simdxInterlace]
        | cons b bs =>
            have hrec := ih bs
            constructor
            · simp only [simdxInterlace]
              simp only [List.length_cons]
              rw [hrec.1]
              have hmin : min (as.length + 1) (bs.length + 1) =
                  min as.length bs.length + 1 := by
                rw [show as.length + 1 = Nat.succ as.length from rfl,
                    show bs.length + 1 = Nat.succ bs.length from rfl,
                    Nat.succ_min_succ]
              rw [hmin]
              omega
            · intro x hx
              simp only [simdxInterlace] at hx
              rw [List.mem_cons, List.mem_cons] at hx
              rcases hx with rfl | rfl | hmem
              · exact Or.inl (List.mem_cons_self ..)
              · exact Or.inr (List.mem_cons_self ..)
              · have hsub := hrec.2 x hmem
                rcases hsub with h | h
                · exact Or.inl (List.mem_cons_of_mem a h)
                · exact Or.inr (List.mem_cons_of_mem b h)
  · decide

def simdxCountTrues : List Bool → Nat
  | [] => 0
  | true :: rest => simdxCountTrues rest + 1
  | false :: rest => simdxCountTrues rest

theorem simdxCountTrues_spec :
    (∀ mask : List Bool, simdxCountTrues mask ≤ mask.length) ∧
    (∀ mask : List Bool, simdxCountTrues mask = 0 ↔ ∀ b ∈ mask, b = false) ∧
    (simdxCountTrues [true, false, true] = 2 ∧
     simdxCountTrues [false, false] = 0 ∧
     simdxCountTrues [] = 0) := by
  refine ⟨?_, ?_, ?_⟩
  · intro mask
    induction mask with
    | nil => simp [simdxCountTrues]
    | cons b rest ih =>
        cases b with
        | true =>
            simp only [simdxCountTrues]
            simp only [List.length_cons]
            omega
        | false =>
            simp only [simdxCountTrues]
            simp only [List.length_cons]
            omega
  · intro mask
    induction mask with
    | nil => simp [simdxCountTrues]
    | cons b rest ih =>
        cases b with
        | true => simp [simdxCountTrues]
        | false =>
            simp only [simdxCountTrues]
            rw [ih]
            constructor
            · intro hall x hx
              rcases List.mem_cons.mp hx with rfl | hx'
              · rfl
              · exact hall x hx'
            · intro hall x hx
              exact hall x (List.mem_cons_of_mem false hx)
  · decide

def simdxFirstTrue : List Bool → Option Nat
  | [] => none
  | true :: _ => some 0
  | false :: rest =>
      match simdxFirstTrue rest with
      | none => none
      | some j => some (j + 1)

theorem simdxFirstTrue_spec :
    (∀ mask : List Bool, simdxFirstTrue mask = none ↔ ∀ b ∈ mask, b = false) ∧
    (∀ (mask : List Bool) (j : Nat), simdxFirstTrue mask = some j →
      j < mask.length ∧ mask[j]? = some true ∧
      (∀ k < j, mask[k]? = some false)) ∧
    (simdxFirstTrue [false, true, false] = some 1 ∧
     simdxFirstTrue [true] = some 0 ∧
     simdxFirstTrue [false, false] = none ∧
     simdxFirstTrue [] = none) := by
  refine ⟨?_, ?_, ?_⟩
  · intro mask
    induction mask with
    | nil => simp [simdxFirstTrue]
    | cons b rest ih =>
        cases b with
        | true => simp [simdxFirstTrue]
        | false =>
            cases h : simdxFirstTrue rest with
            | none =>
                have hall : ∀ x ∈ rest, x = false := ih.mp h
                have hft : simdxFirstTrue (false :: rest) = none := by
                  simp [simdxFirstTrue, h]
                rw [hft]
                constructor
                · intro _ x hx
                  rcases List.mem_cons.mp hx with rfl | hx'
                  · rfl
                  · exact hall x hx'
                · intro _; rfl
            | some j =>
                have hft : simdxFirstTrue (false :: rest) = some (j + 1) := by
                  simp [simdxFirstTrue, h]
                rw [hft]
                constructor
                · intro hneq; simp at hneq
                · intro hall
                  have htail : ∀ b ∈ rest, b = false := by
                    intro b hb
                    exact hall b (List.mem_cons_of_mem false hb)
                  have hnone : simdxFirstTrue rest = none := ih.mpr htail
                  rw [h] at hnone
                  simp at hnone
  · intro mask
    induction mask with
    | nil => intro j h; simp [simdxFirstTrue] at h
    | cons b rest ih =>
        intro j h
        cases b with
        | true =>
            simp only [simdxFirstTrue] at h
            injection h with hj
            subst hj
            refine ⟨?_, ?_, ?_⟩
            · simp
            · simp
            · intro k hk; omega
        | false =>
            simp only [simdxFirstTrue] at h
            cases hres : simdxFirstTrue rest with
            | none => simp [hres] at h
            | some k =>
                simp only [hres, Option.some.injEq] at h
                subst h
                have hrec := ih k hres
                refine ⟨?_, ?_, ?_⟩
                · simp only [List.length_cons]; omega
                · simp only [List.getElem?_cons_succ]
                  exact hrec.2.1
                · intro kk hkk
                  by_cases h0 : kk = 0
                  · subst h0; simp
                  · have hpos : 0 < kk := by omega
                    obtain ⟨m, hm⟩ : ∃ m, kk = m + 1 := ⟨kk - 1, by omega⟩
                    subst hm
                    simp only [List.getElem?_cons_succ]
                    have hmk : m < k := by omega
                    exact hrec.2.2 m hmk
  · decide

def simdxShiftNorm (len : Nat) (amount : Int) : Nat :=
  if len = 0 then 0
  else
    let r := amount.tmod (Int.ofNat len)
    if r < 0 then (r + Int.ofNat len).toNat else r.toNat

theorem simdxShiftNorm_lt (len : Nat) (amount : Int) (hlen : 0 < len) :
    simdxShiftNorm len amount < len := by
  unfold simdxShiftNorm
  have hlen0 : ¬ len = 0 := by omega
  rw [ite_eq_right hlen0]
  have hpos : (0 : Int) < Int.ofNat len := Int.natCast_pos.mpr hlen
  have hlo : -Int.ofNat len < amount.tmod (Int.ofNat len) :=
    Int.lt_tmod_of_pos amount hpos
  have hhi : amount.tmod (Int.ofNat len) < Int.ofNat len :=
    Int.tmod_lt_of_pos amount hpos
  by_cases hr : amount.tmod (Int.ofNat len) < 0
  · rw [ite_eq_left hr]
    have hpos' : 0 ≤ amount.tmod (Int.ofNat len) + Int.ofNat len := by omega
    have hlt' : amount.tmod (Int.ofNat len) + Int.ofNat len < Int.ofNat len := by omega
    rw [Int.toNat_lt hpos']
    exact hlt'
  · rw [ite_eq_right hr]
    have hpos' : 0 ≤ amount.tmod (Int.ofNat len) := by omega
    rw [Int.toNat_lt hpos']
    exact hhi

def simdxRotateLeft {α : Type} (items : List α) (amount : Int) : List α :=
  if items.length = 0 then []
  else
    let shift := simdxShiftNorm items.length amount
    items.drop shift ++ items.take shift

def simdxRotateRight {α : Type} (items : List α) (amount : Int) : List α :=
  if items.length = 0 then []
  else
    let shift := simdxShiftNorm items.length amount
    simdxRotateLeft items (Int.ofNat items.length - Int.ofNat shift)

theorem simdxRotate_spec :
    (∀ (α : Type) (items : List α) (amount : Int),
      (simdxRotateLeft items amount).length = items.length ∧
      (simdxRotateRight items amount).length = items.length) ∧
    (∀ (α : Type) (items : List α),
      simdxRotateLeft items 0 = items ∧
      simdxRotateRight items 0 = items) ∧
    (simdxRotateLeft [1, 2, 3, 4] 1 = [2, 3, 4, 1] ∧
     simdxRotateLeft [1, 2, 3, 4] 5 = [2, 3, 4, 1] ∧
     simdxRotateLeft [1, 2, 3, 4] (-1) = [4, 1, 2, 3] ∧
     simdxRotateLeft ([] : List Nat) 3 = [] ∧
     simdxRotateRight [1, 2, 3, 4] 1 = [4, 1, 2, 3] ∧
     simdxRotateRight [1, 2, 3, 4] (-1) = [2, 3, 4, 1] ∧
     simdxRotateRight ([] : List Nat) 3 = []) := by
  have hleftLen : ∀ (α : Type) (items : List α) (amount : Int),
      (simdxRotateLeft items amount).length = items.length := by
    intro α items amount
    unfold simdxRotateLeft
    by_cases h0 : items.length = 0
    · simp [h0]
    · have hpos : 0 < items.length := by omega
      rw [ite_eq_right h0]
      have hlt := simdxShiftNorm_lt items.length amount hpos
      simp only [List.length_append, List.length_drop, List.length_take]
      rw [Nat.min_eq_left (Nat.le_of_lt hlt)]
      omega
  have hleftAmt : ∀ (α : Type) (items : List α),
      simdxRotateLeft items (Int.ofNat items.length) = items := by
    intro α items
    unfold simdxRotateLeft
    by_cases h0 : items.length = 0
    · have hitems : items = [] := List.eq_nil_of_length_eq_zero h0
      subst hitems
      simp
    · rw [ite_eq_right h0]
      have hnorm : simdxShiftNorm items.length (Int.ofNat items.length) = 0 := by
        unfold simdxShiftNorm
        rw [ite_eq_right h0]
        simp
      rw [hnorm]
      simp
  have hleftZero : ∀ (α : Type) (items : List α),
      simdxRotateLeft items 0 = items := by
    intro α items
    unfold simdxRotateLeft
    by_cases h0 : items.length = 0
    · have hitems : items = [] := List.eq_nil_of_length_eq_zero h0
      subst hitems
      simp
    · rw [ite_eq_right h0]
      have hnorm : simdxShiftNorm items.length 0 = 0 := by
        unfold simdxShiftNorm
        rw [ite_eq_right h0]
        simp
      rw [hnorm]
      simp
  have hrightLen : ∀ (α : Type) (items : List α) (amount : Int),
      (simdxRotateRight items amount).length = items.length := by
    intro α items amount
    unfold simdxRotateRight
    by_cases h0 : items.length = 0
    · simp [h0]
    · rw [ite_eq_right h0]
      exact hleftLen α items _
  have hrightZero : ∀ (α : Type) (items : List α),
      simdxRotateRight items 0 = items := by
    intro α items
    unfold simdxRotateRight
    by_cases h0 : items.length = 0
    · have hitems : items = [] := List.eq_nil_of_length_eq_zero h0
      subst hitems
      simp
    · rw [ite_eq_right h0]
      have hnorm : simdxShiftNorm items.length 0 = 0 := by
        unfold simdxShiftNorm
        rw [ite_eq_right h0]
        simp
      rw [hnorm]
      simpa using hleftAmt α items
  refine ⟨?_, ?_, ?_⟩
  · intro α items amount
    exact ⟨hleftLen α items amount, hrightLen α items amount⟩
  · intro α items
    exact ⟨hleftZero α items, hrightZero α items⟩
  · decide

def simdxShiftElementsLeft (items : List Int) (amount : Int) : List Int :=
  let count := items.length
  if (count : Int) ≤ amount then List.replicate count 0
  else
    let shift : Nat := if amount < 0 then 0 else amount.toNat
    items.drop shift ++ List.replicate shift 0

def simdxShiftElementsRight (items : List Int) (amount : Int) : List Int :=
  let count := items.length
  let shift : Nat := if amount < 0 then 0 else amount.toNat
  if count ≤ shift then List.replicate count 0
  else List.replicate shift 0 ++ items.take (count - shift)

theorem simdxShiftElements_spec :
    (∀ (items : List Int) (amount : Int),
      (simdxShiftElementsLeft items amount).length = items.length ∧
      (simdxShiftElementsRight items amount).length = items.length) ∧
    (∀ (items : List Int),
      simdxShiftElementsLeft items 0 = items ∧
      simdxShiftElementsRight items 0 = items) ∧
    (∀ (items : List Int) (amount : Int),
      (items.length : Int) ≤ amount →
        simdxShiftElementsLeft items amount = List.replicate items.length 0) ∧
    (∀ (items : List Int) (amount : Int),
      (items.length : Int) ≤ amount →
        simdxShiftElementsRight items amount = List.replicate items.length 0) ∧
    (simdxShiftElementsLeft [1, 2, 3, 4] 1 = [2, 3, 4, 0] ∧
     simdxShiftElementsLeft [1, 2, 3, 4] (-1) = [1, 2, 3, 4] ∧
     simdxShiftElementsLeft [1, 2] 5 = [0, 0] ∧
     simdxShiftElementsRight [1, 2, 3, 4] 1 = [0, 1, 2, 3] ∧
     simdxShiftElementsRight [1, 2, 3, 4] (-1) = [1, 2, 3, 4] ∧
     simdxShiftElementsRight [1, 2] 5 = [0, 0] ∧
     simdxShiftElementsRight ([] : List Int) 0 = []) := by
  have hleftLen : ∀ (items : List Int) (amount : Int),
      (simdxShiftElementsLeft items amount).length = items.length := by
    intro items amount
    unfold simdxShiftElementsLeft
    by_cases hge : (items.length : Int) ≤ amount
    · rw [ite_eq_left hge]
      simp
    · rw [ite_eq_right hge]
      have hshiftLe : (if amount < 0 then 0 else amount.toNat) ≤ items.length := by
        by_cases hneg : amount < 0
        · simp [hneg]
        · have hpos : 0 ≤ amount := by omega
          have hltInt : amount < (items.length : Int) := by omega
          have hlt : amount.toNat < items.length := by
            rw [Int.toNat_lt hpos]
            exact hltInt
          simp [hneg]
          omega
      simp only [List.length_append, List.length_drop, List.length_replicate]
      omega
  have hrightLen : ∀ (items : List Int) (amount : Int),
      (simdxShiftElementsRight items amount).length = items.length := by
    intro items amount
    unfold simdxShiftElementsRight
    by_cases hge : items.length ≤ (if amount < 0 then 0 else amount.toNat)
    · rw [ite_eq_left hge]
      simp
    · rw [ite_eq_right hge]
      simp only [List.length_append, List.length_replicate, List.length_take]
      rw [Nat.min_eq_left (Nat.sub_le items.length _)]
      omega
  have hleftHigh : ∀ (items : List Int) (amount : Int),
      (items.length : Int) ≤ amount →
        simdxShiftElementsLeft items amount = List.replicate items.length 0 := by
    intro items amount h
    unfold simdxShiftElementsLeft
    rw [ite_eq_left h]
  have hrightHigh : ∀ (items : List Int) (amount : Int),
      (items.length : Int) ≤ amount →
        simdxShiftElementsRight items amount = List.replicate items.length 0 := by
    intro items amount h
    unfold simdxShiftElementsRight
    by_cases hlen0 : items.length = 0
    · have hcond : items.length ≤ (if amount < 0 then 0 else amount.toNat) := by
        simp [hlen0]
      rw [ite_eq_left hcond]
    · have hnonneg : 0 ≤ amount := by omega
      have hshift : (if amount < 0 then 0 else amount.toNat) = amount.toNat := by
        simp [show ¬ amount < 0 by omega]
      have hcast : ((items.length : Nat) : Int) ≤ (amount.toNat : Int) := by
        rw [Int.toNat_of_nonneg hnonneg]
        exact h
      have hgeNat : items.length ≤ amount.toNat := Int.ofNat_le.mp hcast
      have hcond : items.length ≤ (if amount < 0 then 0 else amount.toNat) := by
        rw [hshift]
        exact hgeNat
      rw [ite_eq_left hcond]
  refine ⟨?_, ?_, hleftHigh, hrightHigh, ?_⟩
  · intro items amount; exact ⟨hleftLen items amount, hrightLen items amount⟩
  · intro items
    constructor
    · unfold simdxShiftElementsLeft
      by_cases h0 : items.length = 0
      · have hitems : items = [] := List.eq_nil_of_length_eq_zero h0
        subst hitems
        simp
      · have hnot : ¬ (items.length : Int) ≤ 0 := by omega
        rw [ite_eq_right hnot]
        simp
    · unfold simdxShiftElementsRight
      by_cases h0 : items.length = 0
      · have hitems : items = [] := List.eq_nil_of_length_eq_zero h0
        subst hitems
        simp
      · have hshift0 : (if (0 : Int) < 0 then 0 else (0 : Int).toNat) = 0 := by simp
        have hnot : ¬ items.length ≤ (if (0 : Int) < 0 then 0 else (0 : Int).toNat) := by
          rw [hshift0]
          omega
        rw [ite_eq_right hnot]
        rw [hshift0]
        simp
  · decide

def simdxPrefixScanFrom (running : Int) : List Int → List Int
  | [] => []
  | x :: xs =>
      let next := running + x
      next :: simdxPrefixScanFrom next xs

def simdxPrefixScan (items : List Int) : List Int := simdxPrefixScanFrom 0 items

theorem simdxPrefixScan_spec :
    (∀ items : List Int, (simdxPrefixScan items).length = items.length) ∧
    (∀ (running : Int) (x : Int) (xs : List Int),
      (simdxPrefixScanFrom running (x :: xs)).head? = some (running + x)) ∧
    (simdxPrefixScan [1, 2, 3] = [1, 3, 6] ∧
     simdxPrefixScan [-1, 1, 5] = [-1, 0, 5] ∧
     simdxPrefixScan ([] : List Int) = []) := by
  have hlen : ∀ (running : Int) (items : List Int),
      (simdxPrefixScanFrom running items).length = items.length := by
    intro running items
    induction items generalizing running with
    | nil => simp [simdxPrefixScanFrom]
    | cons x xs ih =>
        simp [simdxPrefixScanFrom, ih (running + x)]
  refine ⟨?_, ?_, ?_⟩
  · intro items
    unfold simdxPrefixScan
    exact hlen 0 items
  · intro running x xs
    simp [simdxPrefixScanFrom]
  · decide

def simdxMergeShiftFrom (second : List Int) (shift : Int) (i : Nat) : List Int → List Int
  | [] => []
  | x :: xs =>
      let j : Int := Int.ofNat i + shift
      let value : Int :=
        if 0 ≤ j ∧ j < Int.ofNat second.length then
          second.getD j.toNat x
        else x
      value :: simdxMergeShiftFrom second shift (i + 1) xs

def simdxMergeShift (first second : List Int) (shift : Int) : List Int :=
  simdxMergeShiftFrom second shift 0 first

theorem simdxMergeShift_spec :
    (∀ (first second : List Int) (shift : Int),
      (simdxMergeShift first second shift).length = first.length) ∧
    (∀ (first : List Int) (shift : Int),
      simdxMergeShift first [] shift = first) ∧
    (simdxMergeShift [1, 2, 3, 4] [10, 20] 1 = [20, 2, 3, 4] ∧
     simdxMergeShift [1, 2, 3, 4] [10, 20] (-1) = [1, 10, 20, 4] ∧
     simdxMergeShift [1, 2] [] 0 = [1, 2] ∧
     simdxMergeShift ([] : List Int) [1] 0 = []) := by
  have hlen : ∀ (second : List Int) (shift : Int) (i : Nat) (first : List Int),
      (simdxMergeShiftFrom second shift i first).length = first.length := by
    intro second shift i first
    induction first generalizing i with
    | nil => simp [simdxMergeShiftFrom]
    | cons x xs ih =>
        simp [simdxMergeShiftFrom, ih (i + 1)]
  have hempty : ∀ (first : List Int) (shift : Int),
      simdxMergeShift first [] shift = first := by
    intro first shift
    unfold simdxMergeShift
    have hgo : ∀ (i : Nat) (xs : List Int),
        simdxMergeShiftFrom [] shift i xs = xs := by
      intro i xs
      induction xs generalizing i with
      | nil => simp [simdxMergeShiftFrom]
      | cons x rest ih =>
          simp [simdxMergeShiftFrom, ih (i + 1)]
    exact hgo 0 first
  refine ⟨?_, hempty, ?_⟩
  · intro first second shift
    unfold simdxMergeShift
    exact hlen second shift 0 first
  · decide

def simdxSuggestVectorLength (bitSize suggested : Int) : Int :=
  let width := if suggested ≤ 0 then 1 else suggested
  if width > bitSize then bitSize else width

theorem simdxSuggestVectorLength_spec :
    (∀ bitSize suggested : Int,
      0 < suggested → suggested ≤ bitSize →
        simdxSuggestVectorLength bitSize suggested = suggested) ∧
    (∀ bitSize suggested : Int,
      0 < suggested → bitSize < suggested →
        simdxSuggestVectorLength bitSize suggested = bitSize) ∧
    (∀ bitSize suggested : Int,
      suggested ≤ 0 → 1 ≤ bitSize →
        simdxSuggestVectorLength bitSize suggested = 1) ∧
    (∀ bitSize suggested : Int,
      suggested ≤ 0 → bitSize < 1 →
        simdxSuggestVectorLength bitSize suggested = bitSize) ∧
    (simdxSuggestVectorLength 128 64 = 64 ∧
     simdxSuggestVectorLength 128 0 = 1 ∧
     simdxSuggestVectorLength 128 (-5) = 1 ∧
     simdxSuggestVectorLength 128 256 = 128 ∧
     simdxSuggestVectorLength 0 5 = 0 ∧
     simdxSuggestVectorLength 0 0 = 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro b s hp hle
    unfold simdxSuggestVectorLength
    have h : ¬ s ≤ 0 := by omega
    simp only [h, ite_false]
    have hlt : ¬ b < s := by omega
    have hgt : ¬ s > b := by omega
    simp [hgt]
  · intro b s hp hlt
    unfold simdxSuggestVectorLength
    have h : ¬ s ≤ 0 := by omega
    simp only [h, ite_false]
    have hgt : s > b := hlt
    simp [hgt]
  · intro b s hs hb
    unfold simdxSuggestVectorLength
    simp only [hs, ite_true]
    have h : ¬ (1 : Int) > b := by omega
    simp [h]
  · intro b s hs hb
    unfold simdxSuggestVectorLength
    simp only [hs, ite_true]
    have : (1 : Int) > b := hb
    simp [this]
  · decide

end XDesign.Stdlib.CompatCIntrMore
