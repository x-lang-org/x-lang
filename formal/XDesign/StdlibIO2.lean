/-
  XDesign.Stdlib.IO2
  ------------------
  Lean model and proofs for the pure algorithmic core of X's I/O standard
  library:

  * `stdlib/ext/compat-rust/iobuf.x` (slice views and advancing)
  * `stdlib/platform/io/bufio.x` (scanner modes, peek/unread helpers)
  * `stdlib/platform/io/io.x` (buffered reader/writer, exact/limited reads)
  * `stdlib/platform/io/ioext.x` (transfer limits, timestamps, alignment)
  * `stdlib/platform/io/iofs.x` (path validation, glob root, mode formatting)
  * `stdlib/platform/io/iopt.x` (pipe, limited/section readers, read-at-least)
  * `stdlib/platform/io/iotest.x` (reader/writer policy wrappers)
  * `stdlib/ext/compat-zig/zigio2.x` and `zigio3.x` (pure adapters:
    addresses, host names, capacity/buffer state, batch/select/group machines)

  Strings are `List Nat` character/byte codes. `Option` models `Result`
  success/failure where the error payload is irrelevant. Syscalls and runtime
  primitives are modelled as contracts stated in the accompanying ledger
  (`formal/ProofLedgerIO2.md`), not as executable effects.
-/
import Init

namespace XDesign.Stdlib.IO2

/-! ## Generic byte-list helpers -/

/-- Split on a single byte, mirroring `strings.split` for one-character
separators: the result always has at least one part and is never empty. -/
def splitAux (sep : Nat) : List Nat → List Nat → List (List Nat)
  | cur, [] => [cur.reverse]
  | cur, c :: cs =>
      if c = sep then cur.reverse :: splitAux sep [] cs
      else splitAux sep (c :: cur) cs

def splitByte (sep : Nat) (s : List Nat) : List (List Nat) :=
  splitAux sep [] s

def joinByte (sep : Nat) : List (List Nat) → List Nat
  | [] => []
  | [x] => x
  | x :: rest => x ++ sep :: joinByte sep rest

theorem splitAux_nonempty (sep : Nat) (cur xs : List Nat) :
    splitAux sep cur xs ≠ [] := by
  induction xs generalizing cur with
  | nil => simp [splitAux]
  | cons c cs ih =>
    by_cases hc : c = sep <;> simp [splitAux, hc, ih]

theorem joinByte_splitAux (sep : Nat) (cur : List Nat) (xs : List Nat) :
    joinByte sep (splitAux sep cur xs) = cur.reverse ++ xs := by
  induction xs generalizing cur with
  | nil => simp [splitAux, joinByte]
  | cons c cs ih =>
    by_cases hc : c = sep
    · subst hc
      have h1 : splitAux c cur (c :: cs) = cur.reverse :: splitAux c [] cs := by
        simp [splitAux]
      rw [h1]
      cases hrest : splitAux c [] cs with
      | nil => exact absurd hrest (splitAux_nonempty c [] cs)
      | cons y ys =>
        have hj : joinByte c (cur.reverse :: y :: ys) =
            cur.reverse ++ c :: joinByte c (y :: ys) := rfl
        rw [hj]
        have hih0 := ih []
        rw [hrest] at hih0
        have hih : joinByte c (y :: ys) = cs := by
          simpa using hih0
        rw [hih]
    · simp [splitAux, hc, ih, List.reverse_cons, List.append_assoc]

theorem joinByte_splitByte (sep : Nat) (s : List Nat) :
    joinByte sep (splitByte sep s) = s := by
  simpa [splitByte] using joinByte_splitAux sep [] s

theorem splitByte_nonempty (sep : Nat) (s : List Nat) :
    splitByte sep s ≠ [] := splitAux_nonempty sep [] s

theorem drop_append_le (a b : List α) (n : Nat) (h : a.length ≤ n) :
    (a ++ b).drop n = b.drop (n - a.length) := by
  induction a generalizing n with
  | nil => simp
  | cons x xs ih =>
    cases n with
    | zero => simp at h
    | succ n =>
      simp only [List.cons_append, List.drop_succ_cons]
      have h' : xs.length ≤ n := by
        simp only [List.length_cons] at h
        omega
      have hsub : n + 1 - (x :: xs).length = n - xs.length := by
        simp only [List.length_cons]
        omega
      rw [hsub]
      exact ih n h'

theorem drop_append_ge (a b : List α) (n : Nat) (h : n ≤ a.length) :
    (a ++ b).drop n = a.drop n ++ b := by
  induction a generalizing n with
  | nil =>
    cases n with
    | zero => simp
    | succ n => simp at h
  | cons x xs ih =>
    cases n with
    | zero => simp
    | succ n =>
      simp only [List.cons_append, List.drop_succ_cons]
      apply ih
      simp only [List.length_cons] at h
      omega

/-! ## `stdlib/ext/compat-rust/iobuf.x` — slice views -/

/-- `iobuf_new`, `iobuf_as_slice`, `iobuf_as_mut_slice`,
`iobuf_into_slice` all copy the bytes (`iobuf.x:17-31`). -/
def iobufCopyView (data : List Nat) : List Nat := data

/-- `iobuf_advance` (`iobuf.x:33-39`): `bytes.slice(data, count, size)`. -/
def iobufAdvance (data : List Nat) (count : Nat) : List Nat := data.drop count

/-- Exact control flow of `iobuf_advance_slices` (`iobuf.x:41-62`).
The boolean part of the result records whether `remaining` is still positive
(which triggers `_runtime_fail` in the source). Empty slices are always dropped
because `remaining >= size` holds for `size = 0`. -/
def iobufAdvanceSlicesAux : List (List Nat) → Nat → List (List Nat) × Nat
  | [], r => ([], r)
  | s :: ss, r =>
      if r ≥ s.length then
        iobufAdvanceSlicesAux ss (r - s.length)
      else if r > 0 then
        let p := iobufAdvanceSlicesAux ss 0
        (s.drop r :: p.1, p.2)
      else
        let p := iobufAdvanceSlicesAux ss 0
        (s :: p.1, p.2)

def iobufAdvanceSlices (slices : List (List Nat)) (count : Nat) :
    Option (List (List Nat)) :=
  let p := iobufAdvanceSlicesAux slices count
  if p.2 = 0 then some p.1 else none

theorem iobuf_copy_view_id (data : List Nat) :
    iobufCopyView data = data := rfl

theorem iobuf_advance_zero (data : List Nat) :
    iobufAdvance data 0 = data := by simp [iobufAdvance]

theorem iobuf_advance_length (data : List Nat) (count : Nat) :
    (iobufAdvance data count).length = data.length - count := by
  unfold iobufAdvance
  exact List.length_drop

theorem iobuf_advance_append (a b : List Nat) :
    iobufAdvance (a ++ b) a.length = b := by
  simp [iobufAdvance]

theorem iobuf_advance_drop_cons (x : Nat) (xs : List Nat) (count : Nat) :
    iobufAdvance (x :: xs) (count + 1) = iobufAdvance xs count := by
  simp [iobufAdvance]

theorem iobufAdvanceSlicesAux_flatten (xs : List (List Nat)) (r : Nat) :
    (iobufAdvanceSlicesAux xs r).1.flatten = xs.flatten.drop r := by
  induction xs generalizing r with
  | nil => simp [iobufAdvanceSlicesAux]
  | cons s ss ih =>
    unfold iobufAdvanceSlicesAux
    by_cases hge : r ≥ s.length
    · simp only [if_pos hge]
      rw [ih (r - s.length)]
      simp only [List.flatten_cons]
      exact (drop_append_le s ss.flatten r hge).symm
    · have hlt : r < s.length := Nat.lt_of_not_ge hge
      by_cases hpos : r > 0
      · simp only [if_neg hge, if_pos hpos, List.flatten_cons]
        rw [ih 0]
        simp only [List.drop_zero, List.length_cons]
        exact (drop_append_ge s ss.flatten r (Nat.le_of_lt hlt)).symm
      · have hr0 : r = 0 := by omega
        subst hr0
        simp only [if_neg hge, if_neg hpos, List.flatten_cons]
        rw [ih 0]
        simp only [List.drop_zero]

theorem iobufAdvanceSlicesAux_leftover (xs : List (List Nat)) (r : Nat) :
    (iobufAdvanceSlicesAux xs r).2 =
      if r ≤ xs.flatten.length then 0 else r - xs.flatten.length := by
  induction xs generalizing r with
  | nil =>
    simp only [iobufAdvanceSlicesAux, List.flatten_nil, List.length_nil]
    by_cases hr : r = 0
    · subst hr; simp
    · have hpos : r > 0 := by omega
      have hnot : ¬ r ≤ 0 := by omega
      rw [if_neg hnot]
      simp
  | cons s ss ih =>
    unfold iobufAdvanceSlicesAux
    have hlen : (s :: ss).flatten.length = s.length + ss.flatten.length := by
      simp only [List.flatten_cons, List.length_append]
    by_cases hge : r ≥ s.length
    · simp only [if_pos hge]
      rw [ih (r - s.length)]
      by_cases h1 : r - s.length ≤ ss.flatten.length
      · rw [if_pos h1]
        have h2 : r ≤ (s :: ss).flatten.length := by omega
        rw [if_pos h2]
      · rw [if_neg h1]
        have h2 : ¬ r ≤ (s :: ss).flatten.length := by omega
        rw [if_neg h2]
        omega
    · have hlt : r < s.length := Nat.lt_of_not_ge hge
      have h2 : r ≤ (s :: ss).flatten.length := by omega
      by_cases hpos : r > 0
      · simp only [if_neg hge, if_pos hpos]
        rw [ih 0]
        simp only [Nat.zero_le, if_pos]
        rw [if_pos h2]
      · simp only [if_neg hge, if_neg hpos]
        rw [ih 0]
        simp only [Nat.zero_le, if_pos]
        rw [if_pos h2]

theorem iobufAdvanceSlices_some_of_le (xs : List (List Nat)) (c : Nat)
    (h : c ≤ xs.flatten.length) :
    ∃ out, iobufAdvanceSlices xs c = some out ∧
      out.flatten = xs.flatten.drop c := by
  have hleft := iobufAdvanceSlicesAux_leftover xs c
  have hzero : (iobufAdvanceSlicesAux xs c).2 = 0 := by
    rw [hleft]
    exact if_pos h
  refine ⟨(iobufAdvanceSlicesAux xs c).1, ?_, ?_⟩
  · simp [iobufAdvanceSlices, hzero]
  · exact iobufAdvanceSlicesAux_flatten xs c

theorem iobufAdvanceSlices_none_of_gt (xs : List (List Nat)) (c : Nat)
    (h : xs.flatten.length < c) :
    iobufAdvanceSlices xs c = none := by
  have hleft := iobufAdvanceSlicesAux_leftover xs c
  have hnot : ¬ c ≤ xs.flatten.length := by omega
  have hpos : (iobufAdvanceSlicesAux xs c).2 ≠ 0 := by
    rw [hleft, if_neg hnot]
    omega
  simp [iobufAdvanceSlices, hpos]

theorem iobufAdvanceSlices_length (xs : List (List Nat)) (c : Nat)
    (out : List (List Nat)) (h : iobufAdvanceSlices xs c = some out) :
    out.flatten.length = xs.flatten.length - c := by
  have hle : c ≤ xs.flatten.length := by
    by_cases hc : c ≤ xs.flatten.length
    · exact hc
    · have hlt : xs.flatten.length < c := by omega
      rw [iobufAdvanceSlices_none_of_gt xs c hlt] at h
      cases h
  obtain ⟨out', hsome, hflat⟩ := iobufAdvanceSlices_some_of_le xs c hle
  rw [hsome] at h
  simp only [Option.some.injEq] at h
  subst h
  rw [hflat]
  simp [List.length_drop]

theorem iobufAdvanceSlices_singleton_lt (d : List Nat) (c : Nat)
    (h : c < d.length) :
    iobufAdvanceSlices [d] c = some [iobufAdvance d c] := by
  have hge : ¬ c ≥ d.length := by omega
  by_cases hpos : c > 0
  · simp [iobufAdvanceSlices, iobufAdvanceSlicesAux, hge, hpos, iobufAdvance]
  · have hc0 : c = 0 := by omega
    subst hc0
    have hnotpos : ¬ 0 > 0 := by omega
    have hcall : iobufAdvanceSlicesAux [] 0 = ([], 0) := rfl
    simp only [iobufAdvanceSlices, iobufAdvanceSlicesAux, if_neg hge, if_neg hnotpos,
      hcall, iobufAdvance, Option.some.injEq]
    rfl

theorem iobufAdvanceSlices_singleton_eq (d : List Nat) :
    iobufAdvanceSlices [d] d.length = some [] := by
  simp [iobufAdvanceSlices, iobufAdvanceSlicesAux]

theorem iobufAdvanceSlicesAux_zero (xs : List (List Nat)) :
    iobufAdvanceSlicesAux xs 0 =
      (xs.filter (fun s => decide (0 < s.length)), 0) := by
  induction xs with
  | nil => rfl
  | cons s ss ih =>
    by_cases hs : s.length = 0
    · have hge : 0 ≥ s.length := by omega
      have hfalse : decide (0 < s.length) = false := by simp [hs]
      have hfilter : List.filter (fun s => decide (0 < s.length)) (s :: ss) =
          List.filter (fun s => decide (0 < s.length)) ss := by
        simp [List.filter, hfalse]
      have hsub : 0 - s.length = 0 := by omega
      simp only [iobufAdvanceSlicesAux, if_pos hge, hsub]
      rw [ih, hfilter]
    · have hge : ¬ 0 ≥ s.length := by omega
      have hnotpos : ¬ 0 > 0 := by omega
      have hpos : 0 < s.length := by omega
      have htrue : decide (0 < s.length) = true := by simp [hpos]
      have hfilter : List.filter (fun s => decide (0 < s.length)) (s :: ss) =
          s :: List.filter (fun s => decide (0 < s.length)) ss := by
        simp [List.filter, htrue]
      simp only [iobufAdvanceSlicesAux, if_neg hge, if_neg hnotpos]
      rw [ih, hfilter]

theorem iobufAdvanceSlices_zero (xs : List (List Nat)) :
    iobufAdvanceSlices xs 0 = some (xs.filter (fun s => decide (0 < s.length))) := by
  simp [iobufAdvanceSlices, iobufAdvanceSlicesAux_zero]

/-! ## Decimal parsing/formatting helpers -/

/-- Left-to-right decimal parser used by `zigio2_parse_decimal`. In the source
non-digits return `-1`; here that is `none`. The empty string parses as `0`,
matching the source loop. -/
def parseDecAux (acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then parseDecAux (acc * 10 + (c - 48)) cs
      else none

def parseDec (s : List Nat) : Option Nat := parseDecAux 0 s

/-- Least-significant-digit-first decimal digits of `n`. -/
def decDigitsAux : Nat → List Nat
  | 0 => []
  | n + 1 => (48 + (n + 1) % 10) :: decDigitsAux ((n + 1) / 10)
termination_by n => n
decreasing_by
  exact Nat.div_lt_self (by omega : 0 < n + 1) (by decide : 1 < 10)

def decDigits (n : Nat) : List Nat :=
  if n = 0 then [48] else (decDigitsAux n).reverse

theorem parseDec_nil : parseDec [] = some 0 := rfl

theorem parseDec_single_digit (c : Nat) (h : 48 ≤ c ∧ c ≤ 57) :
    parseDec [c] = some (c - 48) := by
  simp [parseDec, parseDecAux, h]

theorem parseDec_invalid_first (c : Nat) (cs : List Nat)
    (h : ¬ (48 ≤ c ∧ c ≤ 57)) :
    parseDec (c :: cs) = none := by
  simp [parseDec, parseDecAux, h]

theorem parseDecAux_snoc (acc : Nat) (xs : List Nat) (c : Nat) :
    parseDecAux acc (xs ++ [c]) =
      match parseDecAux acc xs with
      | none => none
      | some v =>
          if 48 ≤ c ∧ c ≤ 57 then some (v * 10 + (c - 48)) else none := by
  induction xs generalizing acc with
  | nil => simp [parseDecAux]
  | cons x xs ih =>
    simp only [List.cons_append, parseDecAux]
    by_cases hx : 48 ≤ x ∧ x ≤ 57
    · simp only [if_pos hx]
      exact ih (acc * 10 + (x - 48))
    · simp only [if_neg hx]

theorem parseDec_snoc_digit (xs : List Nat) (c : Nat) (v : Nat)
    (hxs : parseDec xs = some v) (hc : 48 ≤ c ∧ c ≤ 57) :
    parseDec (xs ++ [c]) = some (v * 10 + (c - 48)) := by
  unfold parseDec at hxs ⊢
  rw [parseDecAux_snoc]
  simp only [hxs, hc, if_pos, Option.some.injEq]
  rfl

theorem decDigitsAux_zero : decDigitsAux 0 = [] := by simp [decDigitsAux]

theorem parseDec_snoc_invalid (xs : List Nat) (c : Nat) (v : Nat)
    (hxs : parseDec xs = some v) (hc : ¬ (48 ≤ c ∧ c ≤ 57)) :
    parseDec (xs ++ [c]) = none := by
  unfold parseDec at hxs ⊢
  rw [parseDecAux_snoc]
  simp [hxs, hc]

theorem parseDecAux_decDigitsAux_rev (n : Nat) :
    parseDecAux 0 (decDigitsAux n).reverse = some n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    cases n with
    | zero =>
      rw [decDigitsAux_zero]
      rfl
    | succ m =>
      have hlt : (m + 1) / 10 < m + 1 :=
        Nat.div_lt_self (by omega : 0 < m + 1) (by decide : 1 < 10)
      have hrec := ih ((m + 1) / 10) hlt
      have hunfold : decDigitsAux (m + 1) =
          (48 + (m + 1) % 10) :: decDigitsAux ((m + 1) / 10) := by
        simp [decDigitsAux]
      rw [hunfold, List.reverse_cons, parseDecAux_snoc]
      simp only [hrec]
      have hd : 48 ≤ 48 + (m + 1) % 10 ∧ 48 + (m + 1) % 10 ≤ 57 := by
        have hmod := Nat.mod_lt (m + 1) (by decide : 0 < 10)
        omega
      rw [if_pos hd]
      congr 1
      have hsub : 48 + (m + 1) % 10 - 48 = (m + 1) % 10 := by omega
      rw [hsub]
      have hdm := Nat.div_add_mod (m + 1) 10
      omega

theorem parseDec_decDigits (n : Nat) :
    parseDec (decDigits n) = some n := by
  unfold decDigits
  by_cases h : n = 0
  · subst h
    simpa using parseDec_single_digit 48 (by decide)
  · simp only [if_neg h]
    exact parseDecAux_decDigitsAux_rev n

theorem parseDec_decDigits_injective (n m : Nat)
    (h : parseDec (decDigits n) = parseDec (decDigits m)) : n = m := by
  rw [parseDec_decDigits n, parseDec_decDigits m] at h
  exact Option.some.inj h

theorem decDigits_zero : decDigits 0 = [48] := rfl

theorem parseDec_example_10 : parseDec [49, 48] = some 10 := by
  simp [parseDec, parseDecAux]

theorem decDigits_nonempty (n : Nat) : decDigits n ≠ [] := by
  cases n with
  | zero => simp [decDigits]
  | succ m =>
    have hunfold : decDigitsAux (m + 1) =
        (48 + (m + 1) % 10) :: decDigitsAux ((m + 1) / 10) := by
      simp [decDigitsAux]
    unfold decDigits
    have hif : ¬ (m + 1 = 0) := by omega
    simp only [if_neg hif]
    rw [hunfold]
    simp

theorem decDigitsAux_digit (n : Nat) :
    ∀ c ∈ decDigitsAux n, 48 ≤ c ∧ c ≤ 57 := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    cases n with
    | zero => simp [decDigitsAux]
    | succ m =>
      have hlt : (m + 1) / 10 < m + 1 :=
        Nat.div_lt_self (by omega : 0 < m + 1) (by decide : 1 < 10)
      have hunfold : decDigitsAux (m + 1) =
          (48 + (m + 1) % 10) :: decDigitsAux ((m + 1) / 10) := by
        simp [decDigitsAux]
      rw [hunfold]
      intro c hc
      simp only [List.mem_cons] at hc
      rcases hc with rfl | hc
      · have hmod := Nat.mod_lt (m + 1) (by decide : 0 < 10)
        omega
      · exact ih ((m + 1) / 10) hlt c hc

theorem decDigits_digit (n : Nat) :
    ∀ c ∈ decDigits n, 48 ≤ c ∧ c ≤ 57 := by
  unfold decDigits
  by_cases h : n = 0
  · subst h; simp
  · simp only [if_neg h]
    intro c hc
    exact decDigitsAux_digit n c (List.mem_reverse.mp hc)

theorem decDigits_no_low_byte (n b : Nat) (hb : b < 48) :
    b ∉ decDigits n := by
  intro hmem
  have hd := decDigits_digit n b hmem
  omega

/-! ## `stdlib/platform/io/iopt.x` — pipes, LimitedReader, SectionReader -/

/-- Error kinds used by the pure `iopt` model (messages are omitted). -/
inductive IoptError
  | invalidInput
  | invalidState
  | ioFailure
  | eof
  | timeout
  | invalidData
deriving DecidableEq

/-- Success/error result with the error payload abstracted to a kind. -/
inductive Res (α : Type)
  | ok (value : α)
  | err (error : IoptError)
deriving DecidableEq

/-- Byte slice model: `data[start:stop]`. -/
def bslice (data : List Nat) (start stop : Nat) : List Nat :=
  (data.drop start).take (stop - start)

structure PipeState where
  buffer : List Nat
  readPos : Nat
  closedRead : Bool
  closedWrite : Bool
  readError : List Nat
  writeError : List Nat
deriving DecidableEq, Repr

def pipeInit : PipeState :=
  { buffer := [], readPos := 0, closedRead := false, closedWrite := false,
    readError := [], writeError := [] }

/-- `iopt_pipe_read` (`iopt.x:65-94`). -/
def pipeRead (p : PipeState) (maxBytes : Nat) : Res (List Nat × PipeState) :=
  if p.readError.length > 0 then
    Res.err IoptError.ioFailure
  else
    let available := p.buffer.length - p.readPos
    if available = 0 then
      Res.ok ([], p)
    else
      let take := if maxBytes > available then available else maxBytes
      let data := (p.buffer.drop p.readPos).take take
      let pos' := p.readPos + take
      if pos' ≥ p.buffer.length then
        Res.ok (data, { p with buffer := [], readPos := 0 })
      else
        Res.ok (data, { p with readPos := pos' })

/-- Signed guard of `iopt_pipe_read` (`max_bytes < 0`). -/
def pipeReadChecked (p : PipeState) (maxBytes : Int) : Res (List Nat × PipeState) :=
  if maxBytes < 0 then Res.err IoptError.invalidInput
  else pipeRead p maxBytes.toNat

/-- `iopt_pipe_write` (`iopt.x:96-114`). -/
def pipeWrite (p : PipeState) (data : List Nat) : Res (Nat × PipeState) :=
  if p.writeError.length > 0 then
    Res.err IoptError.ioFailure
  else if p.closedRead then
    Res.err IoptError.invalidState
  else if p.closedWrite then
    Res.err IoptError.invalidState
  else
    Res.ok (data.length, { p with buffer := p.buffer ++ data })

def pipeCloseRead (p : PipeState) : PipeState := { p with closedRead := true }

def pipeCloseReadError (p : PipeState) (msg : List Nat) : PipeState :=
  { p with closedRead := true, readError := msg }

def pipeCloseWrite (p : PipeState) : PipeState := { p with closedWrite := true }

def pipeCloseWriteError (p : PipeState) (msg : List Nat) : PipeState :=
  { p with closedWrite := true, writeError := msg }

theorem pipe_init_fields :
    pipeInit.buffer = [] ∧ pipeInit.readPos = 0 ∧
      pipeInit.closedRead = false ∧ pipeInit.closedWrite = false ∧
      pipeInit.readError = [] ∧ pipeInit.writeError = [] := by
  simp [pipeInit]

theorem pipe_read_negative_rejected (p : PipeState) (m : Int) (h : m < 0) :
    pipeReadChecked p m = Res.err IoptError.invalidInput := by
  simp [pipeReadChecked, h]

theorem pipe_write_ok (p : PipeState) (data : List Nat)
    (hwe : p.writeError = []) (hcr : p.closedRead = false)
    (hcw : p.closedWrite = false) :
    pipeWrite p data = Res.ok (data.length, { p with buffer := p.buffer ++ data }) := by
  simp [pipeWrite, hwe, hcr, hcw]

theorem if_gt_le_left (m a : Nat) : (if m > a then a else m) ≤ m := by
  by_cases h : m > a <;> simp [h] <;> omega

theorem if_gt_le_right (m a : Nat) : (if m > a then a else m) ≤ a := by
  by_cases h : m > a <;> simp [h] <;> omega

theorem length_take_le (xs : List Nat) (n : Nat) : (xs.take n).length ≤ n := by
  simp only [List.length_take]
  exact Nat.min_le_left _ _

theorem pipe_write_returns_length (p : PipeState) (data : List Nat)
    (n : Nat) (p' : PipeState) (h : pipeWrite p data = Res.ok (n, p')) :
    n = data.length ∧ p'.buffer = p.buffer ++ data := by
  unfold pipeWrite at h
  by_cases hwe : p.writeError.length > 0
  · simp [hwe] at h
  · have hwe0 : p.writeError = [] := by
      cases hw : p.writeError <;> simp_all
    by_cases hcr : p.closedRead = true
    · simp [hwe0, hcr] at h
    · have hcrf : p.closedRead = false := by
        cases hb : p.closedRead
        · rfl
        · exact absurd hb hcr
      by_cases hcw : p.closedWrite = true
      · simp [hwe0, hcrf, hcw] at h
      · have hcwf : p.closedWrite = false := by
          cases hb : p.closedWrite
          · rfl
          · exact absurd hb hcw
        simp [hwe0, hcrf, hcwf] at h
        rcases h with ⟨hn, hp⟩
        exact ⟨hn.symm, by rw [← hp]⟩

theorem pipe_write_error (p : PipeState) (data : List Nat)
    (h : p.writeError.length > 0) :
    pipeWrite p data = Res.err IoptError.ioFailure := by
  simp [pipeWrite, h]

theorem pipe_write_closed_read (p : PipeState) (data : List Nat)
    (hwe : p.writeError = []) (h : p.closedRead = true) :
    pipeWrite p data = Res.err IoptError.invalidState := by
  simp [pipeWrite, hwe, h]

theorem pipe_write_closed_write (p : PipeState) (data : List Nat)
    (hwe : p.writeError = []) (hcr : p.closedRead = false)
    (h : p.closedWrite = true) :
    pipeWrite p data = Res.err IoptError.invalidState := by
  simp [pipeWrite, hwe, hcr, h]

theorem pipe_read_error (p : PipeState) (m : Nat) (h : p.readError.length > 0) :
    pipeRead p m = Res.err IoptError.ioFailure := by
  simp [pipeRead, h]

theorem pipe_read_at_eof (p : PipeState) (m : Nat)
    (hre : p.readError = []) (havail : p.buffer.length - p.readPos = 0) :
    pipeRead p m = Res.ok ([], p) := by
  simp [pipeRead, hre, havail]

theorem pipe_read_length_le_max (p : PipeState) (m : Nat) (data : List Nat)
    (p' : PipeState) (h : pipeRead p m = Res.ok (data, p')) :
    data.length ≤ m := by
  unfold pipeRead at h
  by_cases hre : p.readError.length > 0
  · simp [hre] at h
  · by_cases hav : p.buffer.length - p.readPos = 0
    · simp only [hre, if_false, hav, if_true, Res.ok.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, _⟩
      simp
    · simp only [hre, if_false, hav, if_false] at h
      by_cases hreset : p.readPos +
          (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m) ≥
          p.buffer.length
      · rw [if_pos hreset] at h
        simp only [Res.ok.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, _⟩
        have h1 := length_take_le (p.buffer.drop p.readPos)
            (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m)
        have h2 := if_gt_le_left m (p.buffer.length - p.readPos)
        omega
      · rw [if_neg hreset] at h
        simp only [Res.ok.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, _⟩
        have h1 := length_take_le (p.buffer.drop p.readPos)
            (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m)
        have h2 := if_gt_le_left m (p.buffer.length - p.readPos)
        omega

theorem pipeRead_take_le_max (p : PipeState) (m : Nat) (data : List Nat)
    (p' : PipeState) (h : pipeRead p m = Res.ok (data, p')) :
    data.length ≤ m := pipe_read_length_le_max p m data p' h

theorem pipe_read_partial_advances (p : PipeState) (m : Nat)
    (hre : p.readError = [])
    (hav : 0 < p.buffer.length - p.readPos)
    (hpartial : p.readPos + (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m)
        < p.buffer.length) :
    let take := if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m
    pipeRead p m = Res.ok ((p.buffer.drop p.readPos).take take, { p with readPos := p.readPos + take }) := by
  have hnot : ¬ p.readError.length > 0 := by simp [hre]
  have hne : p.buffer.length - p.readPos ≠ 0 := by omega
  have hnotreset : ¬ p.readPos +
      (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m) ≥
      p.buffer.length := by omega
  unfold pipeRead
  rw [if_neg hnot, if_neg hne, if_neg hnotreset]

theorem pipe_read_consumes_resets (p : PipeState) (m : Nat)
    (hre : p.readError = [])
    (hav : 0 < p.buffer.length - p.readPos)
    (m_ge : m ≥ p.buffer.length - p.readPos) :
    pipeRead p m =
      Res.ok ((p.buffer.drop p.readPos).take (p.buffer.length - p.readPos),
        { p with buffer := [], readPos := 0 }) := by
  have hnot : ¬ p.readError.length > 0 := by simp [hre]
  have hne : p.buffer.length - p.readPos ≠ 0 := by omega
  have htake : (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m)
      = p.buffer.length - p.readPos := by
    by_cases h : m > p.buffer.length - p.readPos <;> simp [h] <;> omega
  have hreset : p.readPos +
      (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m) ≥
      p.buffer.length := by omega
  unfold pipeRead
  rw [if_neg hnot, if_neg hne, if_pos hreset, htake]

theorem pipe_read_take_prefix (p : PipeState) (m : Nat) (data : List Nat)
    (p' : PipeState) (h : pipeRead p m = Res.ok (data, p'))
    (hre : p.readError = []) :
    ∃ take, take ≤ m ∧
      data = (p.buffer.drop p.readPos).take take ∧
      (p' = { p with readPos := p.readPos + take } ∨
       p' = { p with buffer := [], readPos := 0 }) := by
  unfold pipeRead at h
  have hnot : ¬ p.readError.length > 0 := by simp [hre]
  by_cases hav : p.buffer.length - p.readPos = 0
  · simp only [hnot, if_false, hav, if_true, Res.ok.injEq, Prod.mk.injEq] at h
    rcases h with ⟨hd, hp'⟩
    subst hd
    exact ⟨0, by omega, by simp, Or.inl (by subst hp'; simp)⟩
  · simp only [hnot, if_false, hav, if_false] at h
    by_cases hreset : p.readPos +
        (if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m) ≥
        p.buffer.length
    · rw [if_pos hreset] at h
      simp only [Res.ok.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hd, hp'⟩
      subst hd
      refine ⟨if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m,
        if_gt_le_left m (p.buffer.length - p.readPos), rfl, Or.inr ?_⟩
      subst hp'; rfl
    · rw [if_neg hreset] at h
      simp only [Res.ok.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hd, hp'⟩
      subst hd
      refine ⟨if m > p.buffer.length - p.readPos then p.buffer.length - p.readPos else m,
        if_gt_le_left m (p.buffer.length - p.readPos), rfl, Or.inl ?_⟩
      subst hp'; rfl

theorem pipe_write_read_roundtrip (data : List Nat) (m : Nat)
    (hm : m ≥ data.length) :
    ∃ p1, pipeWrite pipeInit data = Res.ok (data.length, p1) ∧
      pipeRead p1 m =
        Res.ok (data, { pipeInit with buffer := [], readPos := 0 }) := by
  have hw0 := pipe_write_ok pipeInit data rfl rfl rfl
  have hw : pipeWrite pipeInit data =
      Res.ok (data.length, { pipeInit with buffer := data }) := by
    simpa [pipeInit] using hw0
  refine ⟨{ pipeInit with buffer := data }, hw, ?_⟩
  by_cases hd : data = []
  · subst hd
    have hstep : pipeRead { pipeInit with buffer := [] } m =
        Res.ok ([], { pipeInit with buffer := [] }) := by
      apply pipe_read_at_eof
      · rfl
      · simp [pipeInit]
    simpa [pipeInit] using hstep
  · have hlen : data.length > 0 := by
      cases data with
      | nil => contradiction
      | cons x xs => simp
    have hre : ({ pipeInit with buffer := data } : PipeState).readError = [] := rfl
    have hav : 0 < ({ pipeInit with buffer := data } : PipeState).buffer.length -
        ({ pipeInit with buffer := data } : PipeState).readPos := by
      simp [pipeInit]
      omega
    have hm' : m ≥ ({ pipeInit with buffer := data } : PipeState).buffer.length -
        ({ pipeInit with buffer := data } : PipeState).readPos := by
      simp [pipeInit]
      omega
    have hstep := pipe_read_consumes_resets
      ({ pipeInit with buffer := data } : PipeState) m hre hav hm'
    simpa [pipeInit] using hstep

theorem pipe_close_write_error_fields (p : PipeState) (msg : List Nat) :
    (pipeCloseWriteError p msg).closedWrite = true ∧
      (pipeCloseWriteError p msg).writeError = msg ∧
      (pipeCloseWriteError p msg).readError = p.readError ∧
      (pipeCloseWriteError p msg).buffer = p.buffer ∧
      (pipeCloseWriteError p msg).readPos = p.readPos := by
  simp [pipeCloseWriteError]

theorem pipe_close_write_fields (p : PipeState) :
    (pipeCloseWrite p).closedWrite = true ∧
      (pipeCloseWrite p).readError = p.readError ∧
      (pipeCloseWrite p).buffer = p.buffer := by
  simp [pipeCloseWrite]

/-- `iopt_limited_reader_read` (`iopt.x:389-407`) over a concrete source. -/
def limitedRead (remaining : Nat) (maxBytes : Nat) (src : List Nat) :
    List Nat × List Nat × Nat :=
  if remaining = 0 then
    ([], src, remaining)
  else
    let request := if maxBytes > remaining then remaining else maxBytes
    let data := src.take request
    (data, src.drop request, remaining - data.length)

theorem limitedRead_zero_remaining (maxBytes : Nat) (src : List Nat) :
    limitedRead 0 maxBytes src = ([], src, 0) := by
  simp [limitedRead]

theorem limitedRead_data_length_le_remaining (remaining maxBytes : Nat) (src : List Nat) :
    (limitedRead remaining maxBytes src).1.length ≤ remaining := by
  unfold limitedRead
  by_cases h : remaining = 0
  · simp [h]
  · simp only [h, if_false]
    have hreq := if_gt_le_right maxBytes remaining
    have htake := length_take_le src (if maxBytes > remaining then remaining else maxBytes)
    omega

theorem limitedRead_data_length_le_max (remaining maxBytes : Nat) (src : List Nat) :
    (limitedRead remaining maxBytes src).1.length ≤ maxBytes := by
  unfold limitedRead
  by_cases h : remaining = 0
  · simp [h]
  · simp only [h, if_false]
    have hreq := if_gt_le_left maxBytes remaining
    have htake := length_take_le src (if maxBytes > remaining then remaining else maxBytes)
    omega

theorem limitedRead_prefix (remaining maxBytes : Nat) (src : List Nat) :
    (limitedRead remaining maxBytes src).1 =
      src.take (if maxBytes > remaining then remaining else maxBytes) ∨
      remaining = 0 := by
  unfold limitedRead
  by_cases h : remaining = 0
  · exact Or.inr h
  · simp [h]

theorem limitedRead_remaining_add (remaining maxBytes : Nat) (src : List Nat) :
    (limitedRead remaining maxBytes src).1.length + (limitedRead remaining maxBytes src).2.2 =
      remaining := by
  unfold limitedRead
  by_cases h : remaining = 0
  · simp [h]
  · simp only [h, if_false]
    have htake := length_take_le src (if maxBytes > remaining then remaining else maxBytes)
    have hreq := if_gt_le_right maxBytes remaining
    omega

theorem limitedRead_remaining_le (remaining maxBytes : Nat) (src : List Nat) :
    (limitedRead remaining maxBytes src).2.2 ≤ remaining := by
  have h := limitedRead_remaining_add remaining maxBytes src
  omega

theorem limitedRead_source_rest (remaining maxBytes : Nat) (src : List Nat) :
    (limitedRead remaining maxBytes src).2.1 =
      src.drop (if maxBytes > remaining then remaining else maxBytes) ∨ remaining = 0 := by
  unfold limitedRead
  by_cases h : remaining = 0
  · exact Or.inr h
  · simp [h]

theorem limitedRead_remaining_step (remaining maxBytes : Nat) (src : List Nat)
    (h : remaining ≠ 0) :
    (limitedRead remaining maxBytes src).2.2 =
      remaining - (limitedRead remaining maxBytes src).1.length := by
  simp [limitedRead, h]

/-- `iopt_section_reader_read` (`iopt.x:251-278`) over a concrete backing
buffer. -/
structure SectionState where
  base : Nat
  limit : Nat
  offset : Nat
deriving DecidableEq, Repr

def sectionRead (backing : List Nat) (s : SectionState) (maxBytes : Nat) :
    List Nat × SectionState :=
  if s.offset ≥ s.limit then
    ([], s)
  else
    let remaining := s.limit - s.offset
    let count := if maxBytes > remaining then remaining else maxBytes
    if count = 0 then
      ([], s)
    else
      let chunk := (backing.drop (s.base + s.offset)).take count
      (chunk, { s with offset := s.offset + chunk.length })

theorem sectionRead_at_limit (backing : List Nat) (s : SectionState) (m : Nat)
    (h : s.offset ≥ s.limit) :
    sectionRead backing s m = ([], s) := by
  simp [sectionRead, h]

theorem sectionRead_empty_request (backing : List Nat) (s : SectionState)
    (h : s.offset < s.limit) :
    sectionRead backing s 0 = ([], s) := by
  simp [sectionRead, h]

theorem sectionRead_prefix (backing : List Nat) (s : SectionState) (m : Nat) :
    (sectionRead backing s m).1 =
      if s.offset ≥ s.limit then []
      else if (if m > s.limit - s.offset then s.limit - s.offset else m) = 0 then []
      else (backing.drop (s.base + s.offset)).take
        (if m > s.limit - s.offset then s.limit - s.offset else m) := by
  unfold sectionRead
  by_cases hge : s.offset ≥ s.limit
  · simp [hge]
  · simp only [hge, if_false]
    by_cases hc : (if m > s.limit - s.offset then s.limit - s.offset else m) = 0
    · simp [hc]
    · simp [hc]

theorem sectionRead_length_le_max (backing : List Nat) (s : SectionState) (m : Nat) :
    (sectionRead backing s m).1.length ≤ m := by
  unfold sectionRead
  by_cases h : s.offset ≥ s.limit
  · simp [h]
  · simp only [h, if_false]
    by_cases hc : (if m > s.limit - s.offset then s.limit - s.offset else m) = 0
    · simp [hc]
    · simp only [hc, if_false]
      have htake := length_take_le (backing.drop (s.base + s.offset))
        (if m > s.limit - s.offset then s.limit - s.offset else m)
      have hreq : (if m > s.limit - s.offset then s.limit - s.offset else m) ≤ m :=
        if_gt_le_left m (s.limit - s.offset)
      omega

theorem sectionRead_length_le_remaining (backing : List Nat) (s : SectionState) (m : Nat) :
    (sectionRead backing s m).1.length ≤ s.limit - s.offset := by
  unfold sectionRead
  by_cases h : s.offset ≥ s.limit
  · simp [h]
  · simp only [h, if_false]
    by_cases hc : (if m > s.limit - s.offset then s.limit - s.offset else m) = 0
    · simp [hc]
    · simp only [hc, if_false]
      have htake := length_take_le (backing.drop (s.base + s.offset))
        (if m > s.limit - s.offset then s.limit - s.offset else m)
      have hreq : (if m > s.limit - s.offset then s.limit - s.offset else m) ≤ s.limit - s.offset :=
        if_gt_le_right m (s.limit - s.offset)
      omega

theorem sectionRead_offset_le_limit (backing : List Nat) (s : SectionState) (m : Nat)
    (hs : s.offset ≤ s.limit) :
    (sectionRead backing s m).2.offset ≤ s.limit := by
  unfold sectionRead
  by_cases h : s.offset ≥ s.limit
  · rw [if_pos h]
    change s.offset ≤ s.limit
    exact hs
  · rw [if_neg h]
    by_cases hc : (if m > s.limit - s.offset then s.limit - s.offset else m) = 0
    · rw [if_pos hc]
      change s.offset ≤ s.limit
      exact hs
    · rw [if_neg hc]
      dsimp only
      have htake := length_take_le (backing.drop (s.base + s.offset))
        (if m > s.limit - s.offset then s.limit - s.offset else m)
      have hreq : (if m > s.limit - s.offset then s.limit - s.offset else m) ≤ s.limit - s.offset :=
        if_gt_le_right m (s.limit - s.offset)
      omega

theorem sectionRead_offset_monotone (backing : List Nat) (s : SectionState) (m : Nat) :
    s.offset ≤ (sectionRead backing s m).2.offset := by
  unfold sectionRead
  by_cases h : s.offset ≥ s.limit
  · simp [h]
  · simp only [h, if_false]
    by_cases hc : (if m > s.limit - s.offset then s.limit - s.offset else m) = 0
    · simp [hc]
    · simp [hc]

theorem sectionRead_advances_by_length (backing : List Nat) (s : SectionState) (m : Nat) :
    (sectionRead backing s m).2.offset =
      if s.offset ≥ s.limit then s.offset
      else if (if m > s.limit - s.offset then s.limit - s.offset else m) = 0 then s.offset
      else s.offset + (sectionRead backing s m).1.length := by
  unfold sectionRead
  by_cases h : s.offset ≥ s.limit
  · simp [h]
  · simp only [h, if_false]
    by_cases hc : (if m > s.limit - s.offset then s.limit - s.offset else m) = 0
    · simp [hc]
    · simp [hc]

theorem sectionRead_contract_full (backing : List Nat) (s : SectionState) (m : Nat)
    (hlt : s.offset < s.limit)
    (hback : s.base + s.offset +
      (if m > s.limit - s.offset then s.limit - s.offset else m) ≤ backing.length) :
    (sectionRead backing s m).1.length =
        (if m > s.limit - s.offset then s.limit - s.offset else m) ∧
      (sectionRead backing s m).2.offset = s.offset +
        (if m > s.limit - s.offset then s.limit - s.offset else m) := by
  have hnotge : ¬ s.offset ≥ s.limit := by omega
  unfold sectionRead
  rw [if_neg hnotge]
  by_cases hc : (if m > s.limit - s.offset then s.limit - s.offset else m) = 0
  · simp [hc]
  · rw [if_neg hc]
    have htakeLen : ((backing.drop (s.base + s.offset)).take
        (if m > s.limit - s.offset then s.limit - s.offset else m)).length =
        (if m > s.limit - s.offset then s.limit - s.offset else m) := by
      have hlen : (if m > s.limit - s.offset then s.limit - s.offset else m) ≤
          (backing.drop (s.base + s.offset)).length := by
        rw [List.length_drop]
        omega
      rw [List.length_take]
      exact Nat.min_eq_left hlen
    simp [htakeLen]

/-- Seek target arithmetic of `iopt_section_reader_seek`
(`iopt.x:295-315`): whence 0 = start, 1 = current, 2 = limit. -/
def seekTarget (limit current : Nat) (offset : Int) (whence : Nat) : Option Int :=
  match whence with
  | 0 => if offset < 0 then none else some offset
  | 1 =>
      let t := (current : Int) + offset
      if t < 0 then none else some t
  | 2 =>
      let t := (limit : Int) + offset
      if t < 0 then none else some t
  | _ => none

def sectionSeek (s : SectionState) (offset : Int) (whence : Nat) :
    Res (Int × SectionState) :=
  match seekTarget s.limit s.offset offset whence with
  | none => Res.err IoptError.invalidInput
  | some t => Res.ok (t, { s with offset := t.toNat })

theorem seekTarget_whence0_nonneg (limit current : Nat) (offset : Int)
    (h : ¬ offset < 0) :
    seekTarget limit current offset 0 = some offset := by
  simp [seekTarget, h]

theorem seekTarget_whence0_neg (limit current : Nat) (offset : Int)
    (h : offset < 0) :
    seekTarget limit current offset 0 = none := by
  simp [seekTarget, h]

theorem seekTarget_whence1_nonneg (limit current : Nat) (offset : Int)
    (h : ¬ ((current : Int) + offset) < 0) :
    seekTarget limit current offset 1 = some ((current : Int) + offset) := by
  simp [seekTarget, h]

theorem seekTarget_whence1_neg (limit current : Nat) (offset : Int)
    (h : ((current : Int) + offset) < 0) :
    seekTarget limit current offset 1 = none := by
  simp [seekTarget, h]

theorem seekTarget_whence2_nonneg (limit current : Nat) (offset : Int)
    (h : ¬ ((limit : Int) + offset) < 0) :
    seekTarget limit current offset 2 = some ((limit : Int) + offset) := by
  simp [seekTarget, h]

theorem seekTarget_whence2_neg (limit current : Nat) (offset : Int)
    (h : ((limit : Int) + offset) < 0) :
    seekTarget limit current offset 2 = none := by
  simp [seekTarget, h]

theorem seekTarget_invalid_whence (limit current : Nat) (offset : Int) (w : Nat)
    (h0 : w ≠ 0) (h1 : w ≠ 1) (h2 : w ≠ 2) :
    seekTarget limit current offset w = none := by
  match w with
  | 0 => exact absurd rfl h0
  | 1 => exact absurd rfl h1
  | 2 => exact absurd rfl h2
  | _ + 3 => simp [seekTarget]

theorem sectionSeek_whence0_ok (s : SectionState) (n : Nat) :
    sectionSeek s (Int.ofNat n) 0 =
      Res.ok (Int.ofNat n, { s with offset := n }) := by
  have hnot : ¬ (Int.ofNat n) < 0 := by simp
  unfold sectionSeek
  rw [seekTarget_whence0_nonneg _ _ _ hnot]
  simp

theorem sectionSeek_negative_rejected (s : SectionState) (offset : Int) (w : Nat)
    (hnegoff : w = 0 ∧ offset < 0) :
    sectionSeek s offset w = Res.err IoptError.invalidInput := by
  rcases hnegoff with ⟨rfl, h⟩
  simp [sectionSeek, seekTarget_whence0_neg _ _ _ h]

theorem sectionSeek_whence1_negative_target (s : SectionState) (offset : Int)
    (h : ((s.offset : Int) + offset) < 0) :
    sectionSeek s offset 1 = Res.err IoptError.invalidInput := by
  simp [sectionSeek, seekTarget_whence1_neg _ _ _ h]

theorem sectionSeek_whence2_negative_target (s : SectionState) (offset : Int)
    (h : ((s.limit : Int) + offset) < 0) :
    sectionSeek s offset 2 = Res.err IoptError.invalidInput := by
  simp [sectionSeek, seekTarget_whence2_neg _ _ _ h]

/-- `iopt_read_at_least` (`iopt.x:208-233`) against a concrete source. -/
def readAtLeast (minimum : Nat) (src : List Nat) : Option (List Nat) :=
  if src.length < minimum then none else some (src.take minimum)

theorem readAtLeast_zero (src : List Nat) :
    readAtLeast 0 src = some [] := by
  simp [readAtLeast]

theorem readAtLeast_short_none (minimum : Nat) (src : List Nat)
    (h : src.length < minimum) :
    readAtLeast minimum src = none := by
  simp [readAtLeast, h]

theorem readAtLeast_prefix (minimum : Nat) (src : List Nat)
    (h : minimum ≤ src.length) :
    readAtLeast minimum src = some (src.take minimum) := by
  simp [readAtLeast, h]

theorem readAtLeast_length (minimum : Nat) (src out : List Nat)
    (h : readAtLeast minimum src = some out) :
    out.length = minimum := by
  unfold readAtLeast at h
  by_cases hs : src.length < minimum
  · simp [hs] at h
  · simp only [hs, if_false, Option.some.injEq] at h
    subst h
    rw [List.length_take]
    exact Nat.min_eq_left (by omega)

theorem readAtLeast_only_if_enough (minimum : Nat) (src out : List Nat)
    (h : readAtLeast minimum src = some out) :
    minimum ≤ src.length ∧ out = src.take minimum := by
  unfold readAtLeast at h
  by_cases hs : src.length < minimum
  · simp [hs] at h
  · simp only [hs, if_false, Option.some.injEq] at h
    subst h
    exact ⟨by omega, rfl⟩


/-! ## `stdlib/platform/io/bufio.x` — scanners, peek/unread, writer helpers -/

def bufioIsSpace (b : Nat) : Bool :=
  decide (b = 32 ∨ b = 9 ∨ b = 10 ∨ b = 11 ∨ b = 12 ∨ b = 13)

theorem bufioIsSpace_iff (b : Nat) :
    bufioIsSpace b = true ↔
      b = 32 ∨ b = 9 ∨ b = 10 ∨ b = 11 ∨ b = 12 ∨ b = 13 := by
  simp [bufioIsSpace]

theorem bufioIsSpace_examples :
    bufioIsSpace 32 = true ∧ bufioIsSpace 9 = true ∧
      bufioIsSpace 10 = true ∧ bufioIsSpace 11 = true ∧
      bufioIsSpace 12 = true ∧ bufioIsSpace 13 = true ∧
      bufioIsSpace 65 = false ∧ bufioIsSpace 0 = false ∧
      bufioIsSpace 31 = false ∧ bufioIsSpace 127 = false := by
  decide

theorem bufioIsSpace_le_32 (b : Nat) (h : bufioIsSpace b = true) : b ≤ 32 := by
  rw [bufioIsSpace_iff] at h
  omega

/-- Recursive scan of `pending` for the first `\n`, mirroring
`bufio_scanner_scan_lines` (`bufio.x:105-138`) at end-of-input. A `\r`
immediately before `\n` is stripped; an unterminated trailing `\r` is kept. -/
def bufioTrimCR (acc : List Nat) : List Nat :=
  match acc with
  | a :: prev => if a = 13 then prev.reverse else (a :: prev).reverse
  | [] => []

def bufioScanLineAux (acc : List Nat) : List Nat → Option (List Nat × List Nat)
  | [] => if acc.isEmpty then none else some (acc.reverse, [])
  | c :: rest =>
      if c = 10 then some (bufioTrimCR acc, rest)
      else bufioScanLineAux (c :: acc) rest

def bufioScanLine (pending : List Nat) : Option (List Nat × List Nat) :=
  bufioScanLineAux [] pending

theorem bufioScanLine_nil : bufioScanLine [] = none := rfl

theorem bufioScanLine_lf_example :
    bufioScanLine [97, 98, 99, 10, 120] = some ([97, 98, 99], [120]) := by decide

theorem bufioScanLine_crlf_example :
    bufioScanLine [97, 13, 10, 98] = some ([97], [98]) := by decide

theorem bufioScanLine_unterminated_cr_example :
    bufioScanLine [97, 13] = some ([97, 13], []) := by decide

theorem bufioScanLine_empty_line_example :
    bufioScanLine [10, 97] = some ([], [97]) := by decide

theorem bufioScanLine_cr_only_line_example :
    bufioScanLine [13, 10] = some ([], []) := by decide

theorem bufioTrimCR_no_newline (acc : List Nat) (h : 10 ∉ acc) :
    10 ∉ bufioTrimCR acc := by
  cases acc with
  | nil => simp [bufioTrimCR]
  | cons a prev =>
    by_cases ha : a = 13
    · subst ha
      intro hm
      simp [bufioTrimCR] at hm
      exact h (by simp [hm])
    · intro hm
      simp [bufioTrimCR, ha] at hm
      exact h (by
        rw [List.mem_cons]
        rcases hm with hm | rfl
        · exact Or.inr hm
        · exact Or.inl rfl)

theorem bufioScanLineAux_token_no_newline : ∀ (xs acc t r : List Nat),
    10 ∉ acc →
      bufioScanLineAux acc xs = some (t, r) → 10 ∉ t := by
  intro xs
  induction xs with
  | nil =>
    intro acc t r hacc h
    by_cases hemp : acc.isEmpty = true
    · simp [bufioScanLineAux, hemp] at h
    · simp only [bufioScanLineAux, hemp, if_false] at h
      cases h
      intro hm
      simp only [List.mem_reverse] at hm
      exact hacc hm
  | cons c rest ih =>
    intro acc t r hacc h
    by_cases hc : c = 10
    · subst hc
      simp only [bufioScanLineAux, if_pos rfl] at h
      cases h
      exact bufioTrimCR_no_newline acc hacc
    · simp only [bufioScanLineAux, if_neg hc] at h
      apply ih (c :: acc) t r _ h
      intro hm
      simp only [List.mem_cons] at hm
      rcases hm with rfl | hm
      · exact hc rfl
      · exact hacc hm

theorem bufioScanLine_token_no_newline (pending t r : List Nat)
    (h : bufioScanLine pending = some (t, r)) : 10 ∉ t :=
  bufioScanLineAux_token_no_newline pending [] t r (by simp) h

/-- `spanWhile p xs` returns `(prefix, rest)` where `prefix` satisfies `p`
until the first failure (which starts `rest`). -/
def spanWhile (p : Nat → Bool) : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
      if p c then
        let r := spanWhile p cs
        (c :: r.1, r.2)
      else ([], c :: cs)

theorem spanWhile_append (p : Nat → Bool) (xs : List Nat) :
    let r := spanWhile p xs
    r.1 ++ r.2 = xs := by
  induction xs with
  | nil => simp [spanWhile]
  | cons c cs ih =>
    cases hpc : p c with
    | true =>
      simp [spanWhile, hpc, ih]
    | false =>
      simp [spanWhile, hpc]

theorem spanWhile_taken (p : Nat → Bool) (xs : List Nat) (x : Nat)
    (hx : x ∈ (spanWhile p xs).1) : p x = true := by
  induction xs with
  | nil => simp [spanWhile] at hx
  | cons c cs ih =>
    cases hpc : p c with
    | true =>
      simp only [spanWhile, hpc, if_true, List.mem_cons] at hx
      rcases hx with rfl | hx
      · exact hpc
      · exact ih hx
    | false =>
      simp [spanWhile, hpc] at hx

theorem spanWhile_rest_head (p : Nat → Bool) (xs : List Nat) (c : Nat)
    (cs : List Nat) (h : (spanWhile p xs).2 = c :: cs) : p c = false := by
  induction xs with
  | nil => simp [spanWhile] at h
  | cons x xs ih =>
    cases hpx : p x with
    | true =>
      simp only [spanWhile, hpx, if_true] at h
      exact ih h
    | false =>
      simp only [spanWhile, hpx, if_false] at h
      cases h
      exact hpx

/-- `bufio_scanner_scan_words` (`bufio.x:140-175`) at end-of-input. -/
def bufioScanWord (pending : List Nat) : Option (List Nat × List Nat) :=
  let rest := (spanWhile bufioIsSpace pending).2
  let r := spanWhile (fun b => !bufioIsSpace b) rest
  if r.1.isEmpty then none else some (r.1, r.2)

theorem bufioScanWord_none_all_space (xs : List Nat)
    (h : ∀ b ∈ xs, bufioIsSpace b = true) :
    bufioScanWord xs = none := by
  have hspace : (spanWhile bufioIsSpace xs).2 = [] := by
    induction xs with
    | nil => rfl
    | cons c cs ih =>
      have hc := h c (by simp)
      have hcs : ∀ b ∈ cs, bufioIsSpace b = true := by
        intro b hb; exact h b (by simp [hb])
      simp [spanWhile, hc, ih hcs]
  simp [bufioScanWord, hspace, spanWhile]

theorem bufioScanWord_empty : bufioScanWord [] = none := rfl

theorem bufioScanWord_example :
    bufioScanWord [32, 97, 98, 32, 99] = some ([97, 98], [32, 99]) := by decide

theorem bufioScanWord_no_delimiter_example :
    bufioScanWord [97, 98] = some ([97, 98], []) := by decide

theorem bufioScanWord_nonempty_token (pending t r : List Nat)
    (h : bufioScanWord pending = some (t, r)) : t ≠ [] := by
  unfold bufioScanWord at h
  dsimp only at h
  by_cases hemp : ((spanWhile (fun b => !bufioIsSpace b)
      (spanWhile bufioIsSpace pending).2).1.isEmpty = true)
  · simp [hemp] at h
  · simp only [hemp, if_false] at h
    cases h
    intro ht
    apply hemp
    simp [ht]

theorem bufioScanWord_token_no_space (pending t r : List Nat)
    (h : bufioScanWord pending = some (t, r)) :
    ∀ b ∈ t, bufioIsSpace b = false := by
  unfold bufioScanWord at h
  dsimp only at h
  by_cases hemp : ((spanWhile (fun x => !bufioIsSpace x)
      (spanWhile bufioIsSpace pending).2).1.isEmpty = true)
  · simp [hemp] at h
  · simp only [hemp, if_false] at h
    cases h
    intro b hb
    have hpred : (!bufioIsSpace b) = true := by
      apply spanWhile_taken (fun x => !bufioIsSpace x) _ b hb
    simpa using hpred

theorem bufioScanWord_decomposition (pending t r spaces : List Nat)
    (hspans : (spanWhile bufioIsSpace pending).1 = spaces)
    (h : bufioScanWord pending = some (t, r)) :
    spaces ++ t ++ r = pending := by
  have h1 : (spanWhile bufioIsSpace pending).1 ++
      (spanWhile bufioIsSpace pending).2 = pending := by
    simpa using spanWhile_append bufioIsSpace pending
  have h2 : (spanWhile (fun b => !bufioIsSpace b)
      (spanWhile bufioIsSpace pending).2).1 ++
      (spanWhile (fun b => !bufioIsSpace b)
        (spanWhile bufioIsSpace pending).2).2 =
      (spanWhile bufioIsSpace pending).2 := by
    simpa using spanWhile_append (fun b => !bufioIsSpace b)
      (spanWhile bufioIsSpace pending).2
  unfold bufioScanWord at h
  dsimp only at h
  by_cases hemp : ((spanWhile (fun b => !bufioIsSpace b)
      (spanWhile bufioIsSpace pending).2).1.isEmpty = true)
  · simp [hemp] at h
  · simp only [hemp, if_false] at h
    cases h
    rw [List.append_assoc, h2, ← hspans]
    exact h1

/-- `bufio_scanner_scan_bytes` (`bufio.x:177-187`) after a fill. -/
def bufioScanByte : List Nat → Option (List Nat × List Nat)
  | [] => none
  | b :: bs => some ([b], bs)

theorem bufioScanByte_nil : bufioScanByte [] = none := rfl

theorem bufioScanByte_cons (b : Nat) (bs : List Nat) :
    bufioScanByte (b :: bs) = some ([b], bs) := rfl

theorem bufioScanByte_some_progress (pending t r : List Nat)
    (h : bufioScanByte pending = some (t, r)) :
    t.length = 1 ∧ t.length + r.length = pending.length ∧ r.length < pending.length := by
  cases pending with
  | nil => simp [bufioScanByte] at h
  | cons b bs =>
    simp only [bufioScanByte, Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨rfl, rfl⟩
    refine ⟨rfl, ?_, ?_⟩
    · simp
      omega
    · simp

/-- First-byte width classification shared by `bufio_scanner_scan_runes`
and `bufio_reader_read_rune` (`bufio.x:196-204, 305-322`). Both now use 194
(0xC2) as the smallest valid two-byte lead (0xC0/0xC1 consume one byte). -/
def bufioRuneNeed (first : Nat) : Nat :=
  if first ≥ 240 then 4
  else if first ≥ 224 then 3
  else if first ≥ 194 then 2
  else 1

theorem bufioRuneNeed_bounds (b : Nat) : 1 ≤ bufioRuneNeed b ∧ bufioRuneNeed b ≤ 4 := by
  unfold bufioRuneNeed
  by_cases h1 : b ≥ 240
  · simp [h1]
  · by_cases h2 : b ≥ 224
    · simp [h1, h2]
    · by_cases h3 : b ≥ 194
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem bufioRuneNeed_ascii (b : Nat) (h : b < 194) : bufioRuneNeed b = 1 := by
  unfold bufioRuneNeed
  have h1 : ¬ b ≥ 240 := by omega
  have h2 : ¬ b ≥ 224 := by omega
  have h3 : ¬ b ≥ 194 := by omega
  simp [h1, h2, h3]

theorem bufioRuneNeed_two (b : Nat) (h1 : 194 ≤ b) (h2 : b < 224) :
    bufioRuneNeed b = 2 := by
  unfold bufioRuneNeed
  have h3 : ¬ b ≥ 240 := by omega
  have h4 : ¬ b ≥ 224 := by omega
  simp [h1, h3, h4]

theorem bufioRuneNeed_three (b : Nat) (h1 : 224 ≤ b) (h2 : b < 240) :
    bufioRuneNeed b = 3 := by
  unfold bufioRuneNeed
  have h3 : ¬ b ≥ 240 := by omega
  have h4 : b ≥ 224 := h1
  simp [h3, h4]

theorem bufioRuneNeed_four (b : Nat) (h : 240 ≤ b) : bufioRuneNeed b = 4 := by
  unfold bufioRuneNeed
  simp [h]

theorem bufioRuneNeed_invalid_overlong_lead :
    bufioRuneNeed 192 = 1 ∧ bufioRuneNeed 193 = 1 ∧ bufioRuneNeed 194 = 2 := by
  decide

/-- Simplified UTF-8 scalar width model used by the rune scanner: valid
leading/continuation shape yields width 2/3/4, anything else falls back to
width 1 like `utf8.decode_scalar` errors in the source. Overlong/surrogate
detail is left to the `StdlibUtf8` model (listed as a gap). -/
def bufioContByte (b : Nat) : Bool := 128 ≤ b && b < 192

def bufioRuneWidth : List Nat → Nat
  | [] => 1
  | b0 :: rest =>
      if b0 < 128 then 1
      else if b0 < 194 then 1
      else if b0 < 224 then
        match rest with
        | c :: _ => if bufioContByte c then 2 else 1
        | [] => 1
      else if b0 < 240 then
        match rest with
        | c1 :: c2 :: _ => if bufioContByte c1 && bufioContByte c2 then 3 else 1
        | _ => 1
      else if b0 < 245 then
        match rest with
        | c1 :: c2 :: c3 :: _ =>
            if bufioContByte c1 && bufioContByte c2 && bufioContByte c3 then 4 else 1
        | _ => 1
      else 1

def bufioScanRune (pending : List Nat) : Option (List Nat × List Nat) :=
  match pending with
  | [] => none
  | _ :: _ =>
      let w := bufioRuneWidth pending
      some (pending.take w, pending.drop w)

theorem bufioRuneWidth_bounds (xs : List Nat) (h : xs ≠ []) :
    1 ≤ bufioRuneWidth xs ∧ bufioRuneWidth xs ≤ 4 := by
  cases xs with
  | nil => contradiction
  | cons b0 rest =>
    unfold bufioRuneWidth
    by_cases h1 : b0 < 128
    · simp [h1]
    · by_cases h2 : b0 < 194
      · simp [h1, h2]
      · by_cases h3 : b0 < 224
        · simp only [h1, h2, h3, if_true]
          cases rest with
          | nil => simp
          | cons c cs => by_cases hc : bufioContByte c <;> simp [hc]
        · by_cases h4 : b0 < 240
          · simp only [h1, h2, h3, h4, if_true]
            cases rest with
            | nil => simp
            | cons c1 r1 =>
              cases r1 with
              | nil => simp
              | cons c2 r2 => by_cases hc : bufioContByte c1 && bufioContByte c2 <;> simp [hc]
          · by_cases h5 : b0 < 245
            · simp only [h1, h2, h3, h4, h5, if_true]
              cases rest with
              | nil => simp
              | cons c1 r1 =>
                cases r1 with
                | nil => simp
                | cons c2 r2 =>
                  cases r2 with
                  | nil => simp
                  | cons c3 r3 =>
                    by_cases hc : bufioContByte c1 && bufioContByte c2 && bufioContByte c3 <;> simp [hc]
            · simp [h1, h2, h3, h4, h5]

theorem bufioRuneWidth_le_length (xs : List Nat) (h : xs ≠ []) :
    bufioRuneWidth xs ≤ xs.length := by
  cases xs with
  | nil => contradiction
  | cons b0 rest =>
    unfold bufioRuneWidth
    by_cases h1 : b0 < 128
    · simp [h1]
    · by_cases h2 : b0 < 194
      · simp [h1, h2]
      · by_cases h3 : b0 < 224
        · simp only [h1, h2, h3, if_true]
          cases rest with
          | nil => simp
          | cons c cs => by_cases hc : bufioContByte c <;> simp [hc]
        · by_cases h4 : b0 < 240
          · simp only [h1, h2, h3, h4, if_true]
            cases rest with
            | nil => simp
            | cons c1 r1 =>
              cases r1 with
              | nil => simp
              | cons c2 r2 => by_cases hc : bufioContByte c1 && bufioContByte c2 <;> simp [hc]
          · by_cases h5 : b0 < 245
            · simp only [h1, h2, h3, h4, h5, if_true]
              cases rest with
              | nil => simp
              | cons c1 r1 =>
                cases r1 with
                | nil => simp
                | cons c2 r2 =>
                  cases r2 with
                  | nil => simp
                  | cons c3 r3 =>
                    by_cases hc : bufioContByte c1 && bufioContByte c2 && bufioContByte c3 <;> simp [hc]
            · simp [h1, h2, h3, h4, h5]

theorem bufioScanRune_nil : bufioScanRune [] = none := rfl

theorem bufioScanRune_progress (pending t r : List Nat)
    (h : bufioScanRune pending = some (t, r)) :
    1 ≤ t.length ∧ t.length + r.length = pending.length ∧ r.length < pending.length := by
  cases pending with
  | nil => simp [bufioScanRune] at h
  | cons b bs =>
    simp only [bufioScanRune, Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨rfl, rfl⟩
    have hw := bufioRuneWidth_bounds (b :: bs) (by simp)
    have hle := bufioRuneWidth_le_length (b :: bs) (by simp)
    have htlen : ((b :: bs).take (bufioRuneWidth (b :: bs))).length =
        bufioRuneWidth (b :: bs) := by
      rw [List.length_take]
      exact Nat.min_eq_left hle
    constructor
    · omega
    constructor
    · rw [htlen, List.length_drop]
      omega
    · rw [List.length_drop]
      omega

theorem bufioScanRune_examples :
    bufioScanRune [65, 66] = some ([65], [66]) ∧
    bufioScanRune [194, 169, 66] = some ([194, 169], [66]) ∧
    bufioScanRune [194, 65] = some ([194], [65]) ∧
    bufioScanRune [226, 130] = some ([226], [130]) := by
  decide

theorem bufioScanRune_token_nonempty (pending t r : List Nat)
    (h : bufioScanRune pending = some (t, r)) : t ≠ [] := by
  have hp := bufioScanRune_progress pending t r h
  intro ht
  have : t.length = 0 := by simp [ht]
  omega

/-- `bufio_reader_buffered` (`bufio.x:279-285`). -/
def bufioReaderBuffered (bufLen pos : Nat) : Nat :=
  let available := bufLen - pos
  if available < 0 then 0 else available

theorem bufioReaderBuffered_eq (bufLen pos : Nat) :
    bufioReaderBuffered bufLen pos = bufLen - pos := by
  simp [bufioReaderBuffered]

theorem bufioReaderBuffered_zero_of_ge (bufLen pos : Nat) (h : bufLen ≤ pos) :
    bufioReaderBuffered bufLen pos = 0 := by
  simp [bufioReaderBuffered]
  omega

theorem bufioReaderBuffered_add_pos (bufLen pos : Nat) (h : pos ≤ bufLen) :
    pos + bufioReaderBuffered bufLen pos = bufLen := by
  simp [bufioReaderBuffered]
  omega

theorem bufioReaderBuffered_after_advance (bufLen pos k : Nat)
    (h : pos + k ≤ bufLen) :
    bufioReaderBuffered bufLen (pos + k) = bufioReaderBuffered bufLen pos - k := by
  simp [bufioReaderBuffered]
  omega

/-- `bufio_reader_unread_byte` (`bufio.x:287-295`) on nonnegative position. -/
def bufioUnreadByte (pos : Nat) : Res Nat :=
  if pos = 0 then Res.err IoptError.invalidState else Res.ok (pos - 1)

theorem bufioUnreadByte_zero_rejected :
    bufioUnreadByte 0 = Res.err IoptError.invalidState := rfl

theorem bufioUnreadByte_succ (pos : Nat) :
    bufioUnreadByte (pos + 1) = Res.ok pos := by
  simp [bufioUnreadByte]

theorem bufioUnreadByte_restores_buffered (bufLen pos : Nat)
    (h : 0 < pos) (hle : pos ≤ bufLen) :
    bufioReaderBuffered bufLen (pos - 1) = bufioReaderBuffered bufLen pos + 1 := by
  simp [bufioReaderBuffered]
  omega

/-- `bufio_reader_reset` capacity fallback (`bufio.x:297-303`). -/
def bufioResetCapacity (capacity : Nat) : Nat :=
  if capacity = 0 then 4096 else capacity

theorem bufioResetCapacity_positive (capacity : Nat) :
    0 < bufioResetCapacity capacity := by
  unfold bufioResetCapacity
  by_cases h : capacity = 0
  · simp [h]
  · simp [h]
    omega

theorem bufioResetCapacity_default_zero :
    bufioResetCapacity 0 = 4096 := by simp [bufioResetCapacity]

/-- Compacted peek model matching `bufio_reader_peek` (`bufio.x:250-277`):
the buffer is compacted to `buffer[position:]`, then either already holds
`count` bytes or a refill `extra` is appended. -/
def bufioPeekModel (buf : List Nat) (pos cap count : Nat) (extra : List Nat) :
    Res (List Nat × List Nat × Nat) :=
  if count > cap then
    Res.err IoptError.invalidInput
  else
    let compact := buf.drop pos
    if compact.length ≥ count then
      Res.ok (compact.take count, compact, 0)
    else
      let filled := compact ++ extra
      if filled.length < count then
        Res.err IoptError.eof
      else
        Res.ok (filled.take count, filled, 0)

theorem bufioPeek_count_exceeds_capacity (buf : List Nat) (pos cap count : Nat)
    (extra : List Nat) (h : count > cap) :
    bufioPeekModel buf pos cap count extra = Res.err IoptError.invalidInput := by
  unfold bufioPeekModel
  dsimp only
  rw [if_pos h]

theorem bufioPeek_already_buffered (buf : List Nat) (pos cap count : Nat)
    (extra : List Nat) (hcap : count ≤ cap)
    (henough : count ≤ (buf.drop pos).length) :
    bufioPeekModel buf pos cap count extra =
      Res.ok (((buf.drop pos).take count), buf.drop pos, 0) := by
  have hnot : ¬ count > cap := by omega
  unfold bufioPeekModel
  dsimp only
  rw [if_neg hnot, if_pos henough]

theorem bufioPeek_result_length (buf : List Nat) (pos cap count : Nat)
    (extra : List Nat) (res : List Nat × List Nat × Nat)
    (h : bufioPeekModel buf pos cap count extra = Res.ok res) :
    res.1.length = count ∧ res.2.2 = 0 := by
  unfold bufioPeekModel at h
  dsimp only at h
  by_cases hcap : count > cap
  · rw [if_pos hcap] at h
    cases h
  · rw [if_neg hcap] at h
    by_cases henough : (buf.drop pos).length ≥ count
    · rw [if_pos henough] at h
      cases h
      constructor
      · rw [List.length_take]
        exact Nat.min_eq_left henough
      · rfl
    · rw [if_neg henough] at h
      by_cases hfill : (buf.drop pos ++ extra).length < count
      · rw [if_pos hfill] at h
        cases h
      · rw [if_neg hfill] at h
        cases h
        have hge : count ≤ (buf.drop pos ++ extra).length := by omega
        constructor
        · rw [List.length_take]
          exact Nat.min_eq_left hge
        · rfl

theorem bufioPeek_insufficient_eof (buf : List Nat) (pos cap count : Nat)
    (extra : List Nat) (hcap : count ≤ cap)
    (hshort : (buf.drop pos).length < count)
    (hfill : (buf.drop pos ++ extra).length < count) :
    bufioPeekModel buf pos cap count extra = Res.err IoptError.eof := by
  have hnot : ¬ count > cap := by omega
  have hnotge : ¬ (buf.drop pos).length ≥ count := by omega
  unfold bufioPeekModel
  dsimp only
  rw [if_neg hnot, if_neg hnotge, if_pos hfill]

theorem bufioPeek_refill_prefix (buf : List Nat) (pos cap count : Nat)
    (extra : List Nat) (hcap : count ≤ cap)
    (hshort : (buf.drop pos).length < count)
    (hok : count ≤ (buf.drop pos ++ extra).length) :
    bufioPeekModel buf pos cap count extra =
      Res.ok (((buf.drop pos ++ extra).take count), buf.drop pos ++ extra, 0) := by
  have hnot : ¬ count > cap := by omega
  have hnotge : ¬ (buf.drop pos).length ≥ count := by omega
  have hnotshort : ¬ (buf.drop pos ++ extra).length < count := by omega
  unfold bufioPeekModel
  dsimp only
  rw [if_neg hnot, if_neg hnotge, if_neg hnotshort]

/-- Backward rune scan of `bufio_reader_unread_rune` (`bufio.x:349-363`):
starting one byte before `position`, walk back over at most three UTF-8
continuation bytes. -/
def bufioByteAt (buf : List Nat) (i : Nat) : Option Nat :=
  match buf.drop i with
  | b :: _ => some b
  | [] => none

def bufioUnreadAux (buf : List Nat) : Nat → Nat → Nat
  | 0, p => p
  | steps + 1, p =>
      if p = 0 then p
      else
        match bufioByteAt buf p with
        | some b =>
            if 128 ≤ b ∧ b < 192 then bufioUnreadAux buf steps (p - 1) else p
        | none => p

def bufioUnreadPosition (buf : List Nat) (position : Nat) : Nat :=
  if position = 0 then 0 else bufioUnreadAux buf 3 (position - 1)

def bufioUnreadRune (buf : List Nat) (position : Nat) : Res Nat :=
  if position = 0 then Res.err IoptError.invalidState
  else Res.ok (bufioUnreadPosition buf position)

theorem bufioUnreadAux_le (buf : List Nat) (steps p : Nat) :
    bufioUnreadAux buf steps p ≤ p := by
  induction steps generalizing p with
  | zero => simp [bufioUnreadAux]
  | succ steps ih =>
    unfold bufioUnreadAux
    by_cases hp : p = 0
    · simp [hp]
    · simp only [hp, if_false]
      split
      · rename_i b hb
        by_cases hc : 128 ≤ b ∧ b < 192
        · rw [if_pos hc]
          have h := ih (p - 1)
          omega
        · rw [if_neg hc]
          omega
      · simp

theorem bufioUnreadAux_bound (buf : List Nat) (steps p : Nat) :
    p - steps ≤ bufioUnreadAux buf steps p := by
  induction steps generalizing p with
  | zero => simp [bufioUnreadAux]
  | succ steps ih =>
    unfold bufioUnreadAux
    by_cases hp : p = 0
    · subst hp; simp
    · simp only [hp, if_false]
      split
      · rename_i b hb
        by_cases hc : 128 ≤ b ∧ b < 192
        · rw [if_pos hc]
          have h := ih (p - 1)
          omega
        · rw [if_neg hc]
          omega
      · simp

theorem bufioUnreadAux_zero (buf : List Nat) (steps : Nat) :
    bufioUnreadAux buf steps 0 = 0 := by
  cases steps <;> simp [bufioUnreadAux]

theorem bufioUnreadAux_noncont (buf : List Nat) (steps p b : Nat)
    (hsteps : 0 < steps) (hb : bufioByteAt buf p = some b)
    (hnc : ¬ (128 ≤ b ∧ b < 192)) :
    bufioUnreadAux buf steps p = p := by
  cases steps with
  | zero => omega
  | succ steps =>
    by_cases hp : p = 0
    · subst hp; simp [bufioUnreadAux]
    · simp [bufioUnreadAux, hp, hb, hnc]

theorem bufioUnreadRune_zero_rejected (buf : List Nat) :
    bufioUnreadRune buf 0 = Res.err IoptError.invalidState := rfl

theorem bufioUnreadRune_bounds (buf : List Nat) (position : Nat)
    (out : Nat) (h : bufioUnreadRune buf position = Res.ok out) :
    out ≤ position ∧ (position > 0 → out < position) ∧
      (position > 0 → position - out ≤ 4) := by
  unfold bufioUnreadRune at h
  by_cases hp : position = 0
  · simp [hp] at h
  · simp only [hp, if_false, Res.ok.injEq] at h
    have hposdef : bufioUnreadPosition buf position =
        bufioUnreadAux buf 3 (position - 1) := by
      unfold bufioUnreadPosition
      rw [if_neg hp]
    rw [hposdef] at h
    subst h
    have hle := bufioUnreadAux_le buf 3 (position - 1)
    have hbound := bufioUnreadAux_bound buf 3 (position - 1)
    refine ⟨by omega, ?_, ?_⟩
    · intro _; omega
    · intro _; omega

theorem bufioUnreadRune_walks_continuations (buf : List Nat) (position : Nat) :
    bufioUnreadPosition buf position =
      if position = 0 then 0 else bufioUnreadAux buf 3 (position - 1) := rfl

theorem bufioUnreadAux_example :
    bufioUnreadAux [65, 128, 128, 128, 128] 3 4 = 1 := by decide

/-- `bufio_writer_buffered` / `bufio_writer_available`
(`bufio.x:365-375`). -/
def bufioWriterBuffered (bufLen : Nat) : Nat := bufLen

def bufioWriterAvailable (cap bufLen : Nat) : Nat :=
  let available := cap - bufLen
  if available < 0 then 0 else available

theorem bufioWriterBuffered_eq (bufLen : Nat) :
    bufioWriterBuffered bufLen = bufLen := rfl

theorem bufioWriterAvailable_eq (cap bufLen : Nat) :
    bufioWriterAvailable cap bufLen = cap - bufLen := by
  simp [bufioWriterAvailable]

theorem bufioWriterAvailable_le_cap (cap bufLen : Nat) :
    bufioWriterAvailable cap bufLen ≤ cap := by
  simp [bufioWriterAvailable]

theorem bufioWriterAvailable_add_buffered (cap bufLen : Nat) (h : bufLen ≤ cap) :
    bufioWriterAvailable cap bufLen + bufioWriterBuffered bufLen = cap := by
  simp [bufioWriterAvailable, bufioWriterBuffered]
  omega

theorem bufioWriterAvailable_zero_when_full (cap bufLen : Nat) (h : cap ≤ bufLen) :
    bufioWriterAvailable cap bufLen = 0 := by
  simp [bufioWriterAvailable]
  omega

/-- `bufio_writer_available_buffer` (`bufio.x:409-415`): `bytes.new(available)`
is an empty byte sequence with the given reserved capacity (see
`stdlib/core/data/bytes.x:11`). We model `(content, reservedCapacity)`. -/
def bufioWriterAvailableBuffer (cap bufLen : Nat) : List Nat × Nat :=
  let available := cap - bufLen
  if available < 0 then ([], 0) else ([], available)

theorem bufioWriterAvailableBuffer_empty (cap bufLen : Nat) :
    (bufioWriterAvailableBuffer cap bufLen).1 = [] := by
  unfold bufioWriterAvailableBuffer
  dsimp only
  have hnot : ¬ (cap - bufLen < 0) := by omega
  rw [if_neg hnot]

theorem bufioWriterAvailableBuffer_capacity (cap bufLen : Nat) :
    (bufioWriterAvailableBuffer cap bufLen).2 = cap - bufLen := by
  unfold bufioWriterAvailableBuffer
  dsimp only
  have hnot : ¬ (cap - bufLen < 0) := by omega
  rw [if_neg hnot]

theorem bufioScannerCapacity_guard_zero : ¬ (0 < (0 : Int)) := by omega

theorem bufioScannerCapacity_guard_negative (cap : Int) (h : cap < 0) :
    ¬ (0 < cap) := by omega

/-- `bufio_scanner_buffer` (`bufio.x:57-66`): nonpositive capacity is rejected,
positive capacity is stored. -/
def bufioScannerBufferCapacity (cap : Int) : Res Nat :=
  if cap ≤ 0 then Res.err IoptError.invalidInput else Res.ok cap.toNat

theorem bufioScannerBufferCapacity_zero :
    bufioScannerBufferCapacity 0 = Res.err IoptError.invalidInput := by
  simp [bufioScannerBufferCapacity]

theorem bufioScannerBufferCapacity_negative (cap : Int) (h : cap < 0) :
    bufioScannerBufferCapacity cap = Res.err IoptError.invalidInput := by
  simp [bufioScannerBufferCapacity]
  omega

theorem bufioScannerBufferCapacity_positive (cap : Int) (h : 0 < cap) :
    bufioScannerBufferCapacity cap = Res.ok cap.toNat := by
  unfold bufioScannerBufferCapacity
  have hnot : ¬ cap ≤ 0 := by omega
  rw [if_neg hnot]

/-- `bufio_scanner_scan` (`bufio.x:230-242`) clears the token whenever the
scan fails. -/
def bufioScanOutcomeToken (result : Bool) (token : List Nat) : List Nat :=
  if result then token else []

theorem bufioScanOutcomeToken_success (token : List Nat) :
    bufioScanOutcomeToken true token = token := rfl

theorem bufioScanOutcomeToken_failure (token : List Nat) :
    bufioScanOutcomeToken false token = [] := rfl



/-! ## `stdlib/platform/io/io.x` — unbuffered/buffered transfers -/

/-- `io_min_integer` (`io.x:27-32`) on natural model inputs. -/
def ioMinInt (a b : Nat) : Nat := if a < b then a else b

theorem ioMinInt_le_left (a b : Nat) : ioMinInt a b ≤ a := by
  unfold ioMinInt; by_cases h : a < b <;> simp [h] <;> omega

theorem ioMinInt_le_right (a b : Nat) : ioMinInt a b ≤ b := by
  unfold ioMinInt; by_cases h : a < b <;> simp [h] <;> omega

theorem ioMinInt_eq_left (a b : Nat) (h : a ≤ b) : ioMinInt a b = a := by
  unfold ioMinInt
  by_cases hlt : a < b
  · simp [hlt]
  · have heq : a = b := by omega
    simp [hlt, heq]

theorem ioMinInt_eq_right (a b : Nat) (h : b ≤ a) : ioMinInt a b = b := by
  unfold ioMinInt
  by_cases hlt : a < b
  · omega
  · simp [hlt]

/-- `io_write_all` (`io.x:62-83`) modelled by a running total and per-call
positive write counts. Returns `some written` once `written ≥ total`; a zero
write makes no progress and fails; exhausting the supplied step list while
incomplete also fails. -/
def ioWriteAllAux (total : Nat) : Nat → List Nat → Option Nat
  | written, [] => if written ≥ total then some written else none
  | written, c :: cs =>
      if written ≥ total then some written
      else if c = 0 then none
      else ioWriteAllAux total (written + c) cs

theorem ioWriteAllAux_done (total written : Nat) (cs : List Nat)
    (h : written ≥ total) :
    ioWriteAllAux total written cs = some written := by
  cases cs with
  | nil => simp [ioWriteAllAux, h]
  | cons c cs => simp [ioWriteAllAux, h]

theorem ioWriteAllAux_no_progress (total written : Nat) (cs : List Nat)
    (h : written < total) :
    ioWriteAllAux total written (0 :: cs) = none := by
  have hnot : ¬ written ≥ total := by omega
  simp [ioWriteAllAux, hnot]

theorem ioWriteAllAux_step (total written c : Nat) (cs : List Nat)
    (hw : written < total) (hc : 0 < c) :
    ioWriteAllAux total written (c :: cs) = ioWriteAllAux total (written + c) cs := by
  have hnot : ¬ written ≥ total := by omega
  have hc0 : c ≠ 0 := by omega
  simp [ioWriteAllAux, hnot, hc0]

theorem ioWriteAllAux_progress_strict (total written c : Nat) (cs : List Nat)
    (hw : written < total) (hc : 0 < c) :
    written < written + c := by omega

theorem ioWriteAllAux_some_ge (total : Nat) :
    ∀ (written : Nat) (cs : List Nat) (out : Nat),
      ioWriteAllAux total written cs = some out → total ≤ out := by
  intro written cs
  induction cs generalizing written with
  | nil =>
    intro out h
    unfold ioWriteAllAux at h
    by_cases hge : written ≥ total
    · simp only [hge, if_true, Option.some.injEq] at h
      omega
    · simp [hge] at h
  | cons c cs ih =>
    intro out h
    unfold ioWriteAllAux at h
    by_cases hge : written ≥ total
    · simp only [hge, if_true, Option.some.injEq] at h
      omega
    · by_cases hc : c = 0
      · simp [hge, hc] at h
      · simp only [hge, hc, if_false] at h
        exact ih (written + c) out h

theorem ioWriteAllAux_example :
    ioWriteAllAux 5 0 [2, 3] = some 5 ∧
    ioWriteAllAux 2 0 [1, 1, 1] = some 2 ∧
    ioWriteAllAux 4 0 [1, 0, 3] = none := by decide

/-- `io_read_all` (`io.x:109-128`) over a fixed sequence of nonempty chunks:
the result is their concatenation in order. -/
def ioReadAllChunks (chunks : List (List Nat)) : List Nat := chunks.flatten

theorem ioReadAllChunks_nil : ioReadAllChunks [] = [] := rfl

theorem ioReadAllChunks_cons (c : List Nat) (cs : List (List Nat)) :
    ioReadAllChunks (c :: cs) = c ++ ioReadAllChunks cs := by
  simp [ioReadAllChunks]

theorem ioReadAllChunks_length (chunks : List (List Nat)) :
    (ioReadAllChunks chunks).length =
      (chunks.map List.length).sum := by
  induction chunks with
  | nil => simp [ioReadAllChunks]
  | cons c cs ih =>
    simp [ioReadAllChunks, ih, Nat.add_comm]

theorem ioReadAllChunks_empty_chunks (c : List Nat) (cs : List (List Nat))
    (hc : c = []) :
    ioReadAllChunks (c :: cs) = ioReadAllChunks cs := by
  subst hc; simp [ioReadAllChunks]

/-- `io_copy` (`io.x:161-188`) over chunks: every byte read is written into the
output; the returned total equals the output length. -/
def ioCopyModel (chunks : List (List Nat)) : List Nat × Nat :=
  (ioReadAllChunks chunks, (ioReadAllChunks chunks).length)

theorem ioCopyModel_total_eq_output (chunks : List (List Nat)) :
    (ioCopyModel chunks).2 = (ioCopyModel chunks).1.length := rfl

theorem ioCopyModel_append_chunks (a b : List (List Nat)) :
    (ioCopyModel (a ++ b)).1 = ioReadAllChunks a ++ ioReadAllChunks b := by
  simp [ioCopyModel, ioReadAllChunks, List.flatten_append]

/-- `io_read_exact` (`io.x:321-348`) over a concrete source. -/
def ioReadExact (count : Nat) (src : List Nat) : Res (List Nat) :=
  if src.length < count then Res.err IoptError.eof
  else Res.ok (src.take count)

theorem ioReadExact_zero (src : List Nat) :
    ioReadExact 0 src = Res.ok [] := by
  simp [ioReadExact]

theorem ioReadExact_short (count : Nat) (src : List Nat)
    (h : src.length < count) :
    ioReadExact count src = Res.err IoptError.eof := by
  simp [ioReadExact, h]

theorem ioReadExact_length (count : Nat) (src out : List Nat)
    (h : ioReadExact count src = Res.ok out) :
    out.length = count := by
  unfold ioReadExact at h
  by_cases hs : src.length < count
  · simp [hs] at h
  · simp only [hs, if_false, Res.ok.injEq] at h
    subst h
    rw [List.length_take]
    exact Nat.min_eq_left (by omega)

theorem ioReadExact_prefix (count : Nat) (src out : List Nat)
    (h : ioReadExact count src = Res.ok out) :
    out = src.take count := by
  unfold ioReadExact at h
  by_cases hs : src.length < count
  · simp [hs] at h
  · simp only [hs, if_false, Res.ok.injEq] at h
    exact h.symm

/-- `io_read_limited` (`io.x:397-429`) over a concrete source: the prefix of
at most `limit` bytes. -/
def ioReadLimited (limit : Nat) (src : List Nat) : List Nat := src.take limit

theorem ioReadLimited_length_le (limit : Nat) (src : List Nat) :
    (ioReadLimited limit src).length ≤ limit := by
  unfold ioReadLimited
  simp only [List.length_take]
  exact Nat.min_le_left _ _

theorem ioReadLimited_prefix (limit : Nat) (src : List Nat) :
    ioReadLimited limit src = src.take limit := rfl

theorem ioReadLimited_zero (src : List Nat) :
    ioReadLimited 0 src = [] := by simp [ioReadLimited]

theorem ioReadLimited_ge_source (limit : Nat) (src : List Nat)
    (h : src.length ≤ limit) :
    ioReadLimited limit src = src := by
  unfold ioReadLimited
  rw [List.take_of_length_le h]

theorem ioReadLimited_negative_rejected (limit : Int) (h : limit < 0) :
    (if limit < 0 then Res.err IoptError.invalidInput else Res.ok ()) =
      Res.err IoptError.invalidInput := by
  simp [h]

/-- `io_copy_limited` (`io.x:431-466`) over a concrete source: writes and
returns the byte count of the limited prefix. -/
def ioCopyLimited (limit : Nat) (src : List Nat) : Res (List Nat × Nat) :=
  let out := src.take limit
  Res.ok (out, out.length)

theorem ioCopyLimited_total_le (limit : Nat) (src : List Nat) (out : List Nat)
    (n : Nat) (h : ioCopyLimited limit src = Res.ok (out, n)) :
    n ≤ limit ∧ out.length = n := by
  unfold ioCopyLimited at h
  simp only [Res.ok.injEq, Prod.mk.injEq] at h
  rcases h with ⟨rfl, rfl⟩
  constructor
  · simp only [List.length_take]
    exact Nat.min_le_left _ _
  · rfl

theorem ioCopyLimited_prefix (limit : Nat) (src : List Nat) (out : List Nat)
    (n : Nat) (h : ioCopyLimited limit src = Res.ok (out, n)) :
    out = src.take limit := by
  unfold ioCopyLimited at h
  simp only [Res.ok.injEq, Prod.mk.injEq] at h
  exact h.1.symm

/-- Buffered reader single-step transition (`io_buffered_read`, `io.x:201-230`).
When `position < buffer.length` bytes come from the buffer without touching the
refill; otherwise the refill replaces the buffer and up to `maxBytes` are
returned from position 0. -/
structure BufReaderState where
  buffer : List Nat
  position : Nat
deriving DecidableEq, Repr

def ioBufferedRead (st : BufReaderState) (maxBytes : Nat) (refill : List Nat) :
    List Nat × BufReaderState :=
  if st.position < st.buffer.length then
    let available := st.buffer.length - st.position
    let take := if maxBytes > available then available else maxBytes
    let data := (st.buffer.drop st.position).take take
    (data, { st with position := st.position + take })
  else
    let data := refill
    let take := if maxBytes > data.length then data.length else maxBytes
    let out := data.take take
    (out, { buffer := data, position := take })

theorem ioBufferedRead_buffered_prefix (st : BufReaderState) (m : Nat)
    (refill : List Nat) (h : st.position < st.buffer.length) :
    let available := st.buffer.length - st.position
    let take := if m > available then available else m
    (ioBufferedRead st m refill).1 = (st.buffer.drop st.position).take take ∧
      (ioBufferedRead st m refill).2 =
        { st with position := st.position + take } ∧
      take ≤ m ∧ (ioBufferedRead st m refill).1.length ≤ m := by
  unfold ioBufferedRead
  rw [if_pos h]
  dsimp only
  refine ⟨rfl, rfl, if_gt_le_left m (st.buffer.length - st.position), ?_⟩
  have htake := length_take_le (st.buffer.drop st.position)
    (if m > st.buffer.length - st.position then st.buffer.length - st.position else m)
  have hle := if_gt_le_left m (st.buffer.length - st.position)
  omega

theorem ioBufferedRead_position_bound (st : BufReaderState) (m : Nat)
    (refill : List Nat) (hpos : st.position ≤ st.buffer.length) :
    (ioBufferedRead st m refill).2.position ≤
      (ioBufferedRead st m refill).2.buffer.length := by
  unfold ioBufferedRead
  by_cases hlt : st.position < st.buffer.length
  · rw [if_pos hlt]
    dsimp only
    have hav : st.buffer.length - st.position > 0 := by omega
    have htake_le := if_gt_le_right m (st.buffer.length - st.position)
    have htake_nonneg : 0 ≤ (if m > st.buffer.length - st.position then
        st.buffer.length - st.position else m) := Nat.zero_le _
    omega
  · rw [if_neg hlt]
    dsimp only
    have hlen : (if m > refill.length then refill.length else m) ≤ refill.length :=
      if_gt_le_right m refill.length
    exact hlen

theorem ioBufferedRead_refill_empty (st : BufReaderState) (m : Nat)
    (h : ¬ st.position < st.buffer.length) :
    ioBufferedRead st m [] = ([], { buffer := [], position := 0 }) := by
  unfold ioBufferedRead
  rw [if_neg h]
  dsimp only
  have htake0 : (if m > ([] : List Nat).length then ([] : List Nat).length else m) = 0 := by
    simp only [List.length_nil]
    by_cases hm : m > 0
    · simp [hm]
    · simp [hm]
      omega
  simp [htake0]

theorem ioBufferedRead_refill_prefix (st : BufReaderState) (m : Nat) (data : List Nat)
    (h : ¬ st.position < st.buffer.length) :
    let take := if m > data.length then data.length else m
    (ioBufferedRead st m data).1 = data.take take ∧
      (ioBufferedRead st m data).2 = { buffer := data, position := take } ∧
      (ioBufferedRead st m data).1.length = take ∧ take ≤ m ∧ take ≤ data.length := by
  unfold ioBufferedRead
  rw [if_neg h]
  dsimp only
  refine ⟨rfl, rfl, ?_, if_gt_le_left m data.length, if_gt_le_right m data.length⟩
  exact (by
    rw [List.length_take]
    exact Nat.min_eq_left (if_gt_le_right m data.length))

theorem ioBufferedRead_advances_position (st : BufReaderState) (m : Nat)
    (refill : List Nat) (h : st.position < st.buffer.length) :
    st.position ≤ (ioBufferedRead st m refill).2.position ∧
      st.buffer = (ioBufferedRead st m refill).2.buffer := by
  unfold ioBufferedRead
  rw [if_pos h]
  dsimp only
  exact ⟨by omega, rfl⟩

/-- `io_buffered_write` (`io.x:286-300`) with abstract flush success/failure.
Returns `(result, storedBuffer)` where `result` carries `(newBuffer, emitted)`.
On flush failure the appended buffer is retained (source does not clear). -/
def ioBufferedWriteModel (buffer : List Nat) (cap : Nat) (data : List Nat)
    (flushOk : Bool) : Res (List Nat × List Nat) × List Nat :=
  let appended := buffer ++ data
  if appended.length ≥ cap then
    if flushOk then
      (Res.ok ([], appended), [])
    else
      (Res.err IoptError.ioFailure, appended)
  else
    (Res.ok (appended, []), appended)

theorem ioBufferedWrite_below_capacity (buffer : List Nat) (cap : Nat)
    (data : List Nat) (flushOk : Bool)
    (h : (buffer ++ data).length < cap) :
    ioBufferedWriteModel buffer cap data flushOk =
      (Res.ok (buffer ++ data, []), buffer ++ data) := by
  unfold ioBufferedWriteModel
  dsimp only
  have hnot : ¬ (buffer ++ data).length ≥ cap := by omega
  rw [if_neg hnot]

theorem ioBufferedWrite_flush_success (buffer : List Nat) (cap : Nat)
    (data : List Nat) (h : (buffer ++ data).length ≥ cap) :
    ioBufferedWriteModel buffer cap data true =
      (Res.ok ([], buffer ++ data), []) := by
  unfold ioBufferedWriteModel
  dsimp only
  rw [if_pos h]
  simp

theorem ioBufferedWrite_flush_failure_retains (buffer : List Nat) (cap : Nat)
    (data : List Nat) (h : (buffer ++ data).length ≥ cap) :
    ioBufferedWriteModel buffer cap data false =
      (Res.err IoptError.ioFailure, buffer ++ data) := by
  unfold ioBufferedWriteModel
  dsimp only
  rw [if_pos h]
  simp

theorem ioBufferedWrite_conserves_bytes (buffer : List Nat) (cap : Nat)
    (data : List Nat) (flushOk : Bool) (newBuf emitted : List Nat)
    (h : (ioBufferedWriteModel buffer cap data flushOk).1 =
      Res.ok (newBuf, emitted)) :
    newBuf ++ emitted = buffer ++ data := by
  unfold ioBufferedWriteModel at h
  dsimp only at h
  by_cases hge : (buffer ++ data).length ≥ cap
  · rw [if_pos hge] at h
    by_cases hf : flushOk = true
    · rw [if_pos hf] at h
      simp only [Res.ok.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      simp
    · have hff : flushOk = false := by cases flushOk <;> simp_all
      rw [if_neg hf] at h
      simp at h
  · rw [if_neg hge] at h
    simp only [Res.ok.injEq, Prod.mk.injEq] at h
    rcases h with ⟨rfl, rfl⟩
    simp

/-- `io_buffered_flush` (`io.x:306-331`): empty buffer skips writing; buffered
bytes are cleared only after both `io_write_all` and the final handle flush
succeed, so a final flush failure retains the buffer. -/
def ioBufferedFlushModel (buffer : List Nat) (writeOk flushOk : Bool) :
    Res (List Nat × List Nat) × List Nat :=
  if buffer.isEmpty then
    (if flushOk then Res.ok ([], []) else Res.err IoptError.ioFailure, buffer)
  else
    if writeOk then
      if flushOk then (Res.ok ([], buffer), [])
      else (Res.err IoptError.ioFailure, buffer)
    else
      (Res.err IoptError.ioFailure, buffer)

theorem ioBufferedFlush_empty_no_write (buffer : List Nat) (writeOk flushOk : Bool)
    (h : buffer.isEmpty = true) :
    (ioBufferedFlushModel buffer writeOk flushOk).1 =
      if flushOk then Res.ok ([], []) else Res.err IoptError.ioFailure := by
  unfold ioBufferedFlushModel
  simp [h]

theorem ioBufferedFlush_write_error_retains (buffer : List Nat) (flushOk : Bool)
    (h : buffer.isEmpty = false) :
    ioBufferedFlushModel buffer false flushOk =
      (Res.err IoptError.ioFailure, buffer) := by
  unfold ioBufferedFlushModel
  simp [h]

theorem ioBufferedFlush_success_clears (buffer : List Nat) (h : buffer.isEmpty = false) :
    ioBufferedFlushModel buffer true true = (Res.ok ([], buffer), []) := by
  unfold ioBufferedFlushModel
  simp [h]

theorem ioBufferedFlush_flush_error_retains (buffer : List Nat)
    (h : buffer.isEmpty = false) :
    ioBufferedFlushModel buffer true false =
      (Res.err IoptError.ioFailure, buffer) := by
  unfold ioBufferedFlushModel
  simp [h]

/-- `io_buffered_read_line` (`io.x:232-274`) byte-level splitting: a final
unterminated line is returned as-is; `\n` and `\r\n` endings are stripped. The
model reuses `bufioScanLine`. -/
def ioBufferedReadLineBytes (pending : List Nat) : Option (List Nat × List Nat) :=
  bufioScanLine pending

theorem ioBufferedReadLine_empty : ioBufferedReadLineBytes [] = none := rfl

theorem ioBufferedReadLine_lf_example :
    ioBufferedReadLineBytes [104, 105, 10, 120] = some ([104, 105], [120]) := by
  decide

theorem ioBufferedReadLine_crlf_example :
    ioBufferedReadLineBytes [104, 105, 13, 10] = some ([104, 105], []) := by
  decide

theorem ioBufferedReadLine_unterminated_example :
    ioBufferedReadLineBytes [104, 105] = some ([104, 105], []) := by
  decide

/-- `io_read_byte` (`io.x:350-360`) on the returned one-byte chunk. -/
def ioReadByteChunk : List Nat → Option Nat
  | [] => none
  | b :: _ => some b

theorem ioReadByteChunk_nil : ioReadByteChunk [] = none := rfl

theorem ioReadByteChunk_cons (b : Nat) (bs : List Nat) :
    ioReadByteChunk (b :: bs) = some b := rfl

/-- `io_write_byte` range check (`io.x:362-371`). -/
def ioWriteByteModel (value : Nat) : Res (List Nat) :=
  if value ≤ 255 then Res.ok [value] else Res.err IoptError.invalidInput

theorem ioWriteByteModel_range (value : Nat) :
    ioWriteByteModel value =
      if value ≤ 255 then Res.ok [value] else Res.err IoptError.invalidInput := rfl

theorem ioWriteByteModel_rejects_256 :
    ioWriteByteModel 256 = Res.err IoptError.invalidInput := by decide

theorem ioWriteByteModel_accepts_bounds :
    ioWriteByteModel 0 = Res.ok [0] ∧ ioWriteByteModel 255 = Res.ok [255] := by decide



/-! ## `stdlib/platform/io/ioext.x` — transfer limits and conversions -/

/-- `ioext_limit_limited` / `ioext_limit_limited64` (`ioext.x:61-73`). -/
def ioextLimitLimited (count : Int) : Int := if count < 0 then 0 else count

theorem ioextLimitLimited_neg (count : Int) (h : count < 0) :
    ioextLimitLimited count = 0 := by simp [ioextLimitLimited, h]

theorem ioextLimitLimited_nonneg (count : Int) (h : 0 ≤ count) :
    ioextLimitLimited count = count := by
  unfold ioextLimitLimited
  have hnot : ¬ count < 0 := by omega
  simp [hnot]

theorem ioextLimitLimited_range (count : Int) : 0 ≤ ioextLimitLimited count := by
  unfold ioextLimitLimited
  by_cases h : count < 0
  · simp [h]
  · simp [h]
    omega

/-- `ioext_limit_min` (`ioext.x:85-96`): `-1` (any negative) is the unlimited
sentinel; otherwise the smaller bound. -/
def ioextLimitMin (a b : Int) : Int :=
  if a < 0 then b
  else if b < 0 then a
  else if a < b then a else b

/-- `ioext_limit_max` (`ioext.x:98-106`). -/
def ioextLimitMax (a b : Int) : Int :=
  if a < 0 ∨ b < 0 then -1
  else if a > b then a else b

theorem ioextLimitMin_unlimited_left (a b : Int) (h : a < 0) :
    ioextLimitMin a b = b := by simp [ioextLimitMin, h]

theorem ioextLimitMin_unlimited_right (a b : Int) (ha : 0 ≤ a) (h : b < 0) :
    ioextLimitMin a b = a := by
  unfold ioextLimitMin
  have h1 : ¬ a < 0 := by omega
  simp [h1, h]

theorem ioextLimitMin_comm (a b : Int) (ha : -1 ≤ a) (hb : -1 ≤ b) :
    ioextLimitMin a b = ioextLimitMin b a := by
  unfold ioextLimitMin
  by_cases h1 : a < 0 <;> by_cases h2 : b < 0 <;> by_cases h3 : a < b <;>
    by_cases h4 : b < a <;> simp_all <;> omega

theorem ioextLimitMin_idem (a : Int) : ioextLimitMin a a = a := by
  unfold ioextLimitMin
  by_cases h : a < 0 <;> simp [h]

theorem ioextLimitMin_nat_le_left (a b : Int) (ha : 0 ≤ a) (hb : 0 ≤ b) :
    ioextLimitMin a b ≤ a := by
  unfold ioextLimitMin
  have h1 : ¬ a < 0 := by omega
  have h2 : ¬ b < 0 := by omega
  simp only [h1, h2, if_false]
  by_cases h : a < b
  · rw [if_pos h]; omega
  · rw [if_neg h]; omega

theorem ioextLimitMin_nat_le_right (a b : Int) (ha : 0 ≤ a) (hb : 0 ≤ b) :
    ioextLimitMin a b ≤ b := by
  unfold ioextLimitMin
  have h1 : ¬ a < 0 := by omega
  have h2 : ¬ b < 0 := by omega
  simp only [h1, h2, if_false]
  by_cases h : a < b
  · rw [if_pos h]; omega
  · rw [if_neg h]; omega

theorem ioextLimitMax_unlimited (a b : Int) (h : a < 0 ∨ b < 0) :
    ioextLimitMax a b = -1 := by
  unfold ioextLimitMax
  simp [h]

theorem ioextLimitMax_unlimited_left (a b : Int) (h : a < 0) :
    ioextLimitMax a b = -1 := ioextLimitMax_unlimited a b (Or.inl h)

theorem ioextLimitMax_unlimited_right (a b : Int) (h : b < 0) :
    ioextLimitMax a b = -1 := ioextLimitMax_unlimited a b (Or.inr h)

theorem ioextLimitMax_nat_bounds (a b : Int) (ha : 0 ≤ a) (hb : 0 ≤ b) :
    a ≤ ioextLimitMax a b ∧ b ≤ ioextLimitMax a b := by
  unfold ioextLimitMax
  have h1 : ¬ (a < 0 ∨ b < 0) := by omega
  simp only [h1, if_false]
  by_cases h : a > b
  · simp [h]; omega
  · simp [h]; omega

theorem ioextLimitMax_idem (a : Int) (ha : 0 ≤ a) :
    ioextLimitMax a a = a := by
  unfold ioextLimitMax
  have h1 : ¬ (a < 0 ∨ a < 0) := by omega
  have h2 : ¬ a > a := by omega
  rw [if_neg h1, if_neg h2]

/-- `ioext_limit_min_int` (`ioext.x:108-116`). -/
def ioextLimitMinInt (limit count : Int) : Int :=
  if limit < 0 then count
  else if count < limit then count else limit

theorem ioextLimitMinInt_unlimited (limit count : Int) (h : limit < 0) :
    ioextLimitMinInt limit count = count := by simp [ioextLimitMinInt, h]

theorem ioextLimitMinInt_le_count (limit count : Int) :
    ioextLimitMinInt limit count ≤ count := by
  unfold ioextLimitMinInt
  by_cases h1 : limit < 0
  · simp [h1]
  · simp only [h1, if_false]
    by_cases h2 : count < limit
    · rw [if_pos h2]; omega
    · rw [if_neg h2]; omega

theorem ioextLimitMinInt_le_limit (limit count : Int) (hl : 0 ≤ limit) :
    ioextLimitMinInt limit count ≤ limit := by
  unfold ioextLimitMinInt
  have h1 : ¬ limit < 0 := by omega
  simp only [h1, if_false]
  by_cases h2 : count < limit
  · simp [h2]; omega
  · simp [h2]

theorem ioextLimitMinInt_nat_eq (limit count : Int) (hl : 0 ≤ limit) (hc : 0 ≤ count) :
    ioextLimitMinInt limit count = ioextLimitMin limit count := by
  unfold ioextLimitMinInt ioextLimitMin
  have h1 : ¬ limit < 0 := by omega
  have h2 : ¬ count < 0 := by omega
  simp only [h1, h2, if_false]
  by_cases h : count < limit <;> simp [h] <;> omega

/-- `ioext_limit_to_int` (`ioext.x:155-160`). -/
def ioextLimitToInt (limit : Int) : Option Int :=
  if limit < 0 then none else some limit

theorem ioextLimitToInt_none_iff (limit : Int) :
    ioextLimitToInt limit = none ↔ limit < 0 := by
  unfold ioextLimitToInt
  by_cases h : limit < 0 <;> simp [h]

theorem ioextLimitToInt_some_iff (limit : Int) (v : Int) :
    ioextLimitToInt limit = some v ↔ 0 ≤ limit ∧ v = limit := by
  unfold ioextLimitToInt
  by_cases h : limit < 0
  · simp [h]; omega
  · simp [h]; omega

/-- `ioext_limit_nonzero` (`ioext.x:166-171`). -/
def ioextLimitNonzero (limit : Int) : Bool :=
  if limit < 0 then true else decide (limit > 0)

theorem ioextLimitNonzero_iff (limit : Int) :
    ioextLimitNonzero limit = true ↔ limit < 0 ∨ 0 < limit := by
  unfold ioextLimitNonzero
  by_cases h : limit < 0
  · simp [h]
  · simp [h]

/-- `ioext_limit_subtract` (`ioext.x:173-181`). -/
def ioextLimitSubtract (limit amount : Int) : Option Int :=
  if limit < 0 then some (-1)
  else if amount < 0 ∨ amount > limit then none
  else some (limit - amount)

theorem ioextLimitSubtract_unlimited (limit amount : Int) (h : limit < 0) :
    ioextLimitSubtract limit amount = some (-1) := by
  simp [ioextLimitSubtract, h]

theorem ioextLimitSubtract_none_neg (limit amount : Int) (hl : 0 ≤ limit)
    (ha : amount < 0) :
    ioextLimitSubtract limit amount = none := by
  unfold ioextLimitSubtract
  have h1 : ¬ limit < 0 := by omega
  have h2 : amount < 0 ∨ amount > limit := Or.inl ha
  simp [h1, h2]

theorem ioextLimitSubtract_none_gt (limit amount : Int) (hl : 0 ≤ limit)
    (ha : amount > limit) :
    ioextLimitSubtract limit amount = none := by
  unfold ioextLimitSubtract
  have h1 : ¬ limit < 0 := by omega
  have h2 : amount < 0 ∨ amount > limit := Or.inr ha
  simp [h1, h2]

theorem ioextLimitSubtract_some (limit amount : Int) (hl : 0 ≤ limit)
    (ha0 : 0 ≤ amount) (hale : amount ≤ limit) :
    ioextLimitSubtract limit amount = some (limit - amount) := by
  unfold ioextLimitSubtract
  have h1 : ¬ limit < 0 := by omega
  have h2 : ¬ (amount < 0 ∨ amount > limit) := by omega
  simp [h1, h2]

theorem ioextLimitSubtract_bounds (limit amount v : Int) (hl : 0 ≤ limit)
    (h : ioextLimitSubtract limit amount = some v) :
    v = limit - amount ∧ 0 ≤ v ∧ v ≤ limit := by
  unfold ioextLimitSubtract at h
  have h1 : ¬ limit < 0 := by omega
  simp only [h1, if_false] at h
  by_cases h2 : amount < 0 ∨ amount > limit
  · simp [h2] at h
  · simp only [h2, if_false, Option.some.injEq] at h
    subst h
    omega

theorem ioextLimitSubtract_zero (limit : Int) (hl : 0 ≤ limit) :
    ioextLimitSubtract limit 0 = some limit := by
  have h := ioextLimitSubtract_some limit 0 hl (by omega) (by omega)
  simpa using h

theorem ioextLimitSubtract_self (limit : Int) (hl : 0 ≤ limit) :
    ioextLimitSubtract limit limit = some 0 := by
  have h := ioextLimitSubtract_some limit limit hl (by omega) (by omega)
  simpa using h

/-- `ioext_limit_count_vec` (`ioext.x:75-83`). -/
def ioextCountVec (data : List (List Nat)) : Nat :=
  (data.map List.length).sum

theorem ioextCountVec_nil : ioextCountVec [] = 0 := rfl

theorem ioextCountVec_cons (x : List Nat) (xs : List (List Nat)) :
    ioextCountVec (x :: xs) = x.length + ioextCountVec xs := by
  simp [ioextCountVec, Nat.add_comm]

/-- `ioext_limit_slice` (`ioext.x:122-131`) and `ioext_limit_slice1`
(`ioext.x:137-153`) on natural limits. -/
def ioextLimitSlice (limit : Int) (xs : List Nat) : List Nat :=
  if limit < 0 then xs else xs.take limit.toNat

theorem ioextLimitSlice_unlimited (limit : Int) (xs : List Nat) (h : limit < 0) :
    ioextLimitSlice limit xs = xs := by simp [ioextLimitSlice, h]

theorem ioextLimitSlice_zero (xs : List Nat) :
    ioextLimitSlice 0 xs = [] := by simp [ioextLimitSlice]

theorem ioextLimitSlice_length_le (limit : Int) (xs : List Nat) :
    (ioextLimitSlice limit xs).length ≤ xs.length := by
  unfold ioextLimitSlice
  by_cases h : limit < 0
  · simp [h]
  · simp only [h, if_false]
    simp only [List.length_take]
    exact Nat.min_le_right _ _

theorem ioextLimitSlice_ge_len (limit : Int) (xs : List Nat) (hl : 0 ≤ limit)
    (h : xs.length ≤ limit.toNat) :
    ioextLimitSlice limit xs = xs := by
  unfold ioextLimitSlice
  have hnot : ¬ limit < 0 := by omega
  rw [if_neg hnot]
  exact List.take_of_length_le h

def ioextLimitSlice1 (limit : Nat) (xs : List Nat) : List Nat :=
  let total := xs.length
  let take := if limit < total then limit + 1 else total
  xs.take take

theorem ioextLimitSlice1_ge_len (limit : Nat) (xs : List Nat)
    (h : xs.length ≤ limit) :
    ioextLimitSlice1 limit xs = xs := by
  unfold ioextLimitSlice1
  dsimp only
  have hnot : ¬ limit < xs.length := by omega
  rw [if_neg hnot]
  simp

theorem ioextLimitSlice1_lt_len_length (limit : Nat) (xs : List Nat)
    (h : limit < xs.length) :
    (ioextLimitSlice1 limit xs).length = limit + 1 := by
  unfold ioextLimitSlice1
  dsimp only
  rw [if_pos h]
  rw [List.length_take]
  exact Nat.min_eq_left (by omega)

theorem ioextLimitSlice1_length_le (limit : Nat) (xs : List Nat) :
    (ioextLimitSlice1 limit xs).length ≤ limit + 1 ∧
      (ioextLimitSlice1 limit xs).length ≤ xs.length := by
  unfold ioextLimitSlice1
  dsimp only
  by_cases h : limit < xs.length
  · rw [if_pos h]
    rw [List.length_take]
    constructor
    · exact Nat.min_le_left _ _
    · exact Nat.min_le_right _ _
  · rw [if_neg h]
    have hle : xs.length ≤ limit := by omega
    simp only [List.take_length]
    constructor <;> omega

/-- Timestamp helpers (`ioext.x:350-384`) on nonnegative nanoseconds. -/
def ioextToMicro (ns : Nat) : Nat := ns / 1000
def ioextToMilli (ns : Nat) : Nat := ns / 1000000
def ioextToSeconds (ns : Nat) : Nat := ns / 1000000000
def ioextFromMicro (us : Nat) : Nat := us * 1000

theorem ioextTimestamp_examples :
    ioextToMicro 1234567890 = 1234567 ∧
    ioextToMilli 1234567890 = 1234 ∧
    ioextToSeconds 1234567890 = 1 ∧
    ioextFromMicro 1500 = 1500000 := by decide

theorem ioextFromMicro_toMicro (us : Nat) :
    ioextToMicro (ioextFromMicro us) = us := by
  unfold ioextToMicro ioextFromMicro
  simpa using Nat.mul_div_cancel us (by decide : 0 < 1000)

theorem ioextToMicro_zero : ioextToMicro 0 = 0 := rfl

/-- `ioext_semaphore` initial clamp (`ioext.x:236-242`). -/
def ioextSemaphoreInitial (initial : Int) : Int :=
  if initial < 0 then 0 else initial

theorem ioextSemaphoreInitial_nonneg (initial : Int) :
    0 ≤ ioextSemaphoreInitial initial := by
  unfold ioextSemaphoreInitial
  by_cases h : initial < 0 <;> simp [h] <;> omega



/-! ## `stdlib/platform/io/iofs.x` — path policy, glob root, mode/format helpers -/

def chDot : Nat := 46
def chSlash : Nat := 47
def chBackslash : Nat := 92

def iofsMetaChar (ch : Nat) : Bool :=
  decide (ch = 42 ∨ ch = 63 ∨ ch = 91)

theorem iofsMetaChar_iff (ch : Nat) :
    iofsMetaChar ch = true ↔ ch = 42 ∨ ch = 63 ∨ ch = 91 := by
  simp [iofsMetaChar]

theorem iofsMetaChar_examples :
    iofsMetaChar 42 = true ∧ iofsMetaChar 63 = true ∧
      iofsMetaChar 91 = true ∧ iofsMetaChar 93 = false ∧
      iofsMetaChar 97 = false := by decide

def iofsHasMeta : List Nat → Bool
  | [] => false
  | c :: cs => iofsMetaChar c || iofsHasMeta cs

theorem iofsHasMeta_nil : iofsHasMeta [] = false := rfl

theorem iofsHasMeta_cons (c : Nat) (cs : List Nat) :
    iofsHasMeta (c :: cs) = (iofsMetaChar c || iofsHasMeta cs) := rfl

theorem iofsHasMeta_true_iff (xs : List Nat) :
    iofsHasMeta xs = true ↔ ∃ c, c ∈ xs ∧ iofsMetaChar c = true := by
  induction xs with
  | nil => simp [iofsHasMeta]
  | cons c cs ih =>
    rw [iofsHasMeta_cons, Bool.or_eq_true]
    constructor
    · rintro (hc | hcs)
      · exact ⟨c, by simp, hc⟩
      · rcases ih.mp hcs with ⟨x, hx, hm⟩
        exact ⟨x, by simp [hx], hm⟩
    · rintro ⟨x, hx, hm⟩
      simp only [List.mem_cons] at hx
      rcases hx with rfl | hx
      · exact Or.inl hm
      · exact Or.inr (ih.mpr ⟨x, hx, hm⟩)

theorem iofsHasMeta_examples :
    iofsHasMeta [42] = true ∧ iofsHasMeta [97, 63, 98] = true ∧
      iofsHasMeta [97, 98] = false ∧ iofsHasMeta [97, 91] = true := by decide

/-- `splitByte sep s = [s]` when `sep` does not occur in `s`. -/
theorem splitAux_no_sep (sep : Nat) (cur xs : List Nat) (h : sep ∉ xs) :
    splitAux sep cur xs = [cur.reverse ++ xs] := by
  induction xs generalizing cur with
  | nil => simp [splitAux]
  | cons c cs ih =>
    have hc : c ≠ sep := by
      intro hc; apply h; simp [hc]
    have hcs : sep ∉ cs := by
      intro hm; apply h; simp [hm]
    simp only [splitAux, hc, if_false]
    rw [ih (c :: cur) hcs]
    simp [List.reverse_cons, List.append_assoc]

theorem splitByte_no_sep (sep : Nat) (s : List Nat) (h : sep ∉ s) :
    splitByte sep s = [s] := by
  have h := splitAux_no_sep sep [] s h
  simpa [splitByte] using h

/-- `iofs_valid_path` (`iofs.x:26-46`). -/
def iofsValidPart (p : List Nat) : Bool :=
  !p.isEmpty && decide (p ≠ [46]) && decide (p ≠ [46, 46])

def iofsValidPath (s : List Nat) : Bool :=
  if s.isEmpty then false
  else if s = [46] then true
  else if decide (s.head? = some 47) || decide (s.reverse.head? = some 47) then false
  else
    (splitByte 47 s).all iofsValidPart

theorem iofsValidPath_empty : iofsValidPath [] = false := rfl

theorem iofsValidPath_dot : iofsValidPath [46] = true := rfl

theorem iofsValidPath_leading_slash (rest : List Nat) :
    iofsValidPath (47 :: rest) = false := by
  unfold iofsValidPath
  have hne : (47 :: rest) ≠ [46] := by simp
  simp [hne]

theorem iofsValidPath_accepts :
    iofsValidPath [97] = true ∧
    iofsValidPath [97, 47, 98] = true ∧
    iofsValidPath [97, 47, 98, 47, 99] = true ∧
    iofsValidPath [97, 46, 98] = true := by decide

theorem iofsValidPath_rejects :
    iofsValidPath [] = false ∧
    iofsValidPath [97, 47] = false ∧
    iofsValidPath [47, 97] = false ∧
    iofsValidPath [97, 47, 47, 98] = false ∧
    iofsValidPath [97, 47, 46, 47, 98] = false ∧
    iofsValidPath [97, 47, 46, 46, 47, 98] = false ∧
    iofsValidPath [46, 46] = false := by decide

theorem iofsValidPart_dot_false :
    iofsValidPart [46] = false ∧ iofsValidPart [46, 46] = false ∧
      iofsValidPart [] = false ∧ iofsValidPart [97] = true := by decide

/-- `iofs_normalize_slashes` (`iofs.x:63-65`) replaces every backslash by a
slash (the source uses single-character `strings.replace`). -/
def iofsNormSlashes (text : List Nat) : List Nat :=
  text.map (fun c => if c = 92 then 47 else c)

theorem iofsNormSlashes_length (text : List Nat) :
    (iofsNormSlashes text).length = text.length := by
  simp [iofsNormSlashes]

theorem iofsNormSlashes_idempotent (text : List Nat) :
    iofsNormSlashes (iofsNormSlashes text) = iofsNormSlashes text := by
  induction text with
  | nil => rfl
  | cons c cs ih =>
    unfold iofsNormSlashes at ih ⊢
    simp only [List.map_cons, List.cons.injEq]
    constructor
    · by_cases hc : c = 92 <;> simp [hc]
    · exact ih

theorem iofsNormSlashes_no_backslash (text : List Nat) :
    ∀ c ∈ iofsNormSlashes text, c ≠ 92 := by
  induction text with
  | nil => simp [iofsNormSlashes]
  | cons c cs ih =>
    intro x hx
    simp only [iofsNormSlashes, List.map_cons, List.mem_cons] at hx
    rcases hx with rfl | hx
    · by_cases hc : c = 92 <;> simp [hc]
    · exact ih x hx

theorem iofsNormSlashes_example :
    iofsNormSlashes [97, 92, 98, 92] = [97, 47, 98, 47] := by decide

/-- `iofs_glob_root` (`iofs.x:67-98`) on the slash-split pattern: stop at the
first meta prefix part, ignore the final part, preserve a leading `/` as an
absolute root, and skip empty components (collapsing `//`). -/
def iofsGlobRootFinish (root : List Nat) (absolute : Bool) : List Nat :=
  if absolute then
    if root.isEmpty then [47] else 47 :: root
  else
    if root.isEmpty then [46] else root

def iofsGlobRootAux : List (List Nat) → List Nat → Bool → Bool → List Nat
  | [], root, absolute, _ => iofsGlobRootFinish root absolute
  | [_], root, absolute, _ => iofsGlobRootFinish root absolute
  | p :: q :: rest, root, absolute, first =>
      if iofsHasMeta p then
        iofsGlobRootFinish root absolute
      else
        if p.isEmpty then
          let absolute1 := if first then true else absolute
          iofsGlobRootAux (q :: rest) root absolute1 false
        else
          let root1 := if root.isEmpty then p else root ++ [47] ++ p
          iofsGlobRootAux (q :: rest) root1 absolute false

def iofsGlobRoot (pattern : List Nat) : List Nat :=
  iofsGlobRootAux (splitByte 47 pattern) [] false true

theorem iofsGlobRoot_single_no_slash (p : List Nat) (h : 47 ∉ p) :
    iofsGlobRoot p = [46] := by
  unfold iofsGlobRoot
  rw [splitByte_no_sep 47 p h]
  simp [iofsGlobRootAux, iofsGlobRootFinish]

theorem iofsGlobRoot_first_part_meta (p q : List Nat) (rest : List (List Nat))
    (hm : iofsHasMeta p = true) :
    iofsGlobRootAux (p :: q :: rest) [] false true = [46] := by
  simp [iofsGlobRootAux, iofsGlobRootFinish, hm]

theorem iofsGlobRoot_nonmeta_then_meta (p q : List Nat) (rest : List (List Nat))
    (hne : p ≠ []) (hnm : iofsHasMeta p = false) (hm : iofsHasMeta q = true) :
    iofsGlobRootAux (p :: q :: rest) [] false true = p := by
  have hp_empty : p.isEmpty = false := by simp [hne]
  cases rest with
  | nil => simp [iofsGlobRootAux, iofsGlobRootFinish, hnm, hp_empty]
  | cons r rs => simp [iofsGlobRootAux, iofsGlobRootFinish, hnm, hp_empty, hm]

theorem iofsGlobRoot_empty_pattern : iofsGlobRoot [] = [46] := by decide

theorem iofsGlobRoot_examples :
    iofsGlobRoot [100, 105, 114, 47, 42, 46, 120] = [100, 105, 114] ∧
    iofsGlobRoot [100, 105, 114, 47, 115, 117, 98, 47, 42, 46, 120] =
      [100, 105, 114, 47, 115, 117, 98] ∧
    iofsGlobRoot [42, 47, 97] = [46] ∧
    iofsGlobRoot [47, 97, 47, 98] = [47, 97] ∧
    iofsGlobRoot [47, 97, 47, 98, 47, 42, 46, 120] = [47, 97, 47, 98] ∧
    iofsGlobRoot [47, 42, 46, 120] = [47] ∧
    iofsGlobRoot [100, 105, 114, 47, 47, 115, 117, 98, 47, 42, 46, 120] =
      [100, 105, 114, 47, 115, 117, 98] ∧
    iofsGlobRoot [47, 97, 47, 47, 98, 47, 42, 46, 120] = [47, 97, 47, 98] ∧
    iofsGlobRoot [] = [46] := by decide

/-- `iofs_format_file_info` / `iofs_format_dir_entry` / path error formatting
(`iofs.x:132-146`, `iofs.x:309-311`). -/
def iofsFormatFileInfo (isDir : Bool) (size : Nat) : List Nat :=
  (if isDir then [100] else [45]) ++ [32, 115, 105, 122, 101, 61] ++ decDigits size

theorem iofsFormatFileInfo_length (isDir : Bool) (size : Nat) :
    (iofsFormatFileInfo isDir size).length = 7 + (decDigits size).length := by
  cases isDir <;> simp [iofsFormatFileInfo] <;> omega

theorem iofsFormatFileInfo_dir_prefix (size : Nat) :
    ∃ rest, iofsFormatFileInfo true size = 100 :: rest := by
  refine ⟨[32, 115, 105, 122, 101, 61] ++ decDigits size, ?_⟩
  simp [iofsFormatFileInfo]

theorem iofsFormatFileInfo_file_prefix (size : Nat) :
    ∃ rest, iofsFormatFileInfo false size = 45 :: rest := by
  refine ⟨[32, 115, 105, 122, 101, 61] ++ decDigits size, ?_⟩
  simp [iofsFormatFileInfo]

theorem iofsFormatFileInfo_example_dir_0 :
    iofsFormatFileInfo true 0 = [100, 32, 115, 105, 122, 101, 61, 48] := by decide

def iofsFormatDirEntry (name : List Nat) (isDir : Bool) : List Nat :=
  name ++ (if isDir then [47] else [])

theorem iofsFormatDirEntry_file (name : List Nat) :
    iofsFormatDirEntry name false = name := by simp [iofsFormatDirEntry]

theorem iofsFormatDirEntry_dir (name : List Nat) :
    iofsFormatDirEntry name true = name ++ [47] := by simp [iofsFormatDirEntry]

theorem iofsFormatDirEntry_dir_length (name : List Nat) :
    (iofsFormatDirEntry name true).length = name.length + 1 := by
  simp [iofsFormatDirEntry]

theorem iofsFormatDirEntry_prefix (name : List Nat) (isDir : Bool) :
    (iofsFormatDirEntry name isDir).take name.length = name := by
  unfold iofsFormatDirEntry
  by_cases h : isDir
  · subst h; simp
  · simp [h]

def iofsFormatPathError (op path msg : List Nat) : List Nat :=
  op ++ [32] ++ path ++ [58, 32] ++ msg

theorem iofsFormatPathError_length (op path msg : List Nat) :
    (iofsFormatPathError op path msg).length =
      op.length + path.length + msg.length + 3 := by
  simp [iofsFormatPathError]
  omega

theorem iofsFormatPathError_example :
    iofsFormatPathError [111, 112] [97] [101] = [111, 112, 32, 97, 58, 32, 101] := by
  decide

/-- File mode bit predicates (`iofs.x:318-338`, `iofs_file_mode_string`). -/
def iofsFileModeIsDir (mode : Nat) : Bool :=
  decide ((mode &&& 2147483648) ≠ 0)

def iofsFileModeIsRegular (mode : Nat) : Bool :=
  decide ((mode &&& 2181038080) = 0)

def iofsFileModePerm (mode : Nat) : Nat := mode &&& 511

def iofsFileModeType (mode : Nat) : Nat := mode &&& 2181038080

theorem iofsFileModePerm_le_511 (mode : Nat) : iofsFileModePerm mode ≤ 511 := by
  unfold iofsFileModePerm
  exact Nat.and_le_right

theorem iofsFileModeType_le (mode : Nat) : iofsFileModeType mode ≤ 2181038080 := by
  unfold iofsFileModeType
  exact Nat.and_le_right

theorem iofsFileMode_regular_iff (mode : Nat) :
    iofsFileModeIsRegular mode = true ↔ (mode &&& 2181038080) = 0 := by
  simp [iofsFileModeIsRegular]

theorem iofsFileMode_examples :
    iofsFileModeIsDir 2147483648 = true ∧
    iofsFileModeIsDir 493 = false ∧
    iofsFileModeIsRegular 493 = true ∧
    iofsFileModeIsRegular 2147484141 = false ∧
    iofsFileModePerm 493 = 493 ∧
    iofsFileModeType 2147483648 = 2147483648 := by decide

def iofsFlagLoop (mode : Nat) (flags : List Nat) : Nat → Nat → List Nat
  | _, 0 => []
  | i, n + 1 =>
      (if decide ((mode &&& (1 <<< (31 - i))) ≠ 0) then [flags.getD i 45] else []) ++
        iofsFlagLoop mode flags (i + 1) n

def iofsRwxLoop (mode : Nat) (chars : List Nat) : Nat → Nat → List Nat
  | _, 0 => []
  | j, n + 1 =>
      (if decide ((mode &&& (1 <<< (8 - j))) ≠ 0) then [chars.getD j 45] else [45]) ++
        iofsRwxLoop mode chars (j + 1) n

def iofsFileModeString (mode : Nat) : List Nat :=
  let flags := iofsFlagLoop mode [100, 97, 108, 84, 76, 68, 112, 83, 117, 103, 99, 116, 63] 0 13
  let typePart := if flags.isEmpty then [45] else flags
  typePart ++ iofsRwxLoop mode [114, 119, 120, 114, 119, 120, 114, 119, 120] 0 9

theorem iofsFileModeString_examples :
    iofsFileModeString 0 = [45, 45, 45, 45, 45, 45, 45, 45, 45, 45] ∧
    iofsFileModeString 493 =
      [45, 114, 119, 120, 114, 45, 120, 114, 45, 120] ∧
    iofsFileModeString 2147484141 =
      [100, 114, 119, 120, 114, 45, 120, 114, 45, 120] := by decide

/-- `iofs_resolve` / `iofs_sub` validation (`iofs.x:155-178`). -/
def iofsResolveModel (base name : List Nat) : Option (List Nat) :=
  if iofsValidPath name = false then none
  else if name = [46] then some base
  else some (base ++ [47] ++ name)

theorem iofsResolveModel_invalid (base name : List Nat) (h : iofsValidPath name = false) :
    iofsResolveModel base name = none := by
  simp [iofsResolveModel, h]

theorem iofsResolveModel_dot (base : List Nat) :
    iofsResolveModel base [46] = some base := by
  simp [iofsResolveModel, iofsValidPath_dot]

theorem iofsResolveModel_named (base name : List Nat)
    (hv : iofsValidPath name = true) (hne : name ≠ [46]) :
    iofsResolveModel base name = some (base ++ [47] ++ name) := by
  unfold iofsResolveModel
  simp [hv, hne]

def iofsSubAccepts (dir : List Nat) : Bool :=
  dir.isEmpty || decide (dir = [46]) || iofsValidPath dir

theorem iofsSubAccepts_empty : iofsSubAccepts [] = true := rfl
theorem iofsSubAccepts_dot : iofsSubAccepts [46] = true := rfl

theorem iofsSubAccepts_rejects (dir : List Nat)
    (hne : dir ≠ []) (hdot : dir ≠ [46]) (hinv : iofsValidPath dir = false) :
    iofsSubAccepts dir = false := by
  unfold iofsSubAccepts
  simp [hne, hdot, hinv]



/-! ## `stdlib/platform/io/iotest.x` — testing reader/writer policies -/

inductive IotestReadMode
  | oneByte
  | half
  | dataErr
  | failing
  | timeoutAfterFirst
  | readLogger
deriving DecidableEq

inductive IotestWriteMode
  | plain
  | writeLogger
  | truncating
deriving DecidableEq

/-- Read request size (`iotest.x:143-157`) for nonnegative `maxBytes`:
`max_bytes <= 0` becomes 1; `one_byte` forces 1; `half` halves and clamps to
at least 1. -/
def iotestReadRequest (mode : IotestReadMode) (maxBytes : Nat) : Nat :=
  match mode with
  | IotestReadMode.oneByte => 1
  | IotestReadMode.half =>
      let r := maxBytes / 2
      if r < 1 then 1 else r
  | _ => if maxBytes = 0 then 1 else maxBytes

theorem iotestReadRequest_one_byte (maxBytes : Nat) :
    iotestReadRequest IotestReadMode.oneByte maxBytes = 1 := rfl

theorem iotestReadRequest_positive (mode : IotestReadMode) (maxBytes : Nat) :
    1 ≤ iotestReadRequest mode maxBytes := by
  unfold iotestReadRequest
  cases mode <;> dsimp only
  · omega
  · by_cases h : maxBytes / 2 < 1
    · simp [h]
    · simp [h]
      omega
  all_goals by_cases h : maxBytes = 0 <;> simp [h] <;> omega

theorem iotestReadRequest_half_ge_two (maxBytes : Nat) (h : 2 ≤ maxBytes) :
    iotestReadRequest IotestReadMode.half maxBytes = maxBytes / 2 := by
  unfold iotestReadRequest
  have hn : ¬ maxBytes / 2 < 1 := by
    have : 1 ≤ maxBytes / 2 := by omega
    omega
  simp [hn]

theorem iotestReadRequest_half_lt (maxBytes : Nat) (h : 2 ≤ maxBytes) :
    iotestReadRequest IotestReadMode.half maxBytes < maxBytes := by
  rw [iotestReadRequest_half_ge_two maxBytes h]
  omega

theorem iotestReadRequest_half_small :
    iotestReadRequest IotestReadMode.half 0 = 1 ∧
    iotestReadRequest IotestReadMode.half 1 = 1 := by decide

theorem iotestReadRequest_default_zero_guard (mode : IotestReadMode)
    (hm : mode ≠ IotestReadMode.oneByte ∧ mode ≠ IotestReadMode.half) :
    iotestReadRequest mode 0 = 1 := by
  unfold iotestReadRequest
  cases mode <;> simp_all

theorem iotestReadRequest_default_pos (mode : IotestReadMode) (m : Nat)
    (hm : mode ≠ IotestReadMode.oneByte ∧ mode ≠ IotestReadMode.half) (h : m ≠ 0) :
    iotestReadRequest mode m = m := by
  unfold iotestReadRequest
  cases mode <;> simp_all

/-- `IotestReadMode.failing` (`iotest.x:106-114`): always returns no bytes and
the configured failure, or a generated `io_failure`. -/
def iotestFailingRead (failure : Option IoptError) :
    List Nat × Option IoptError :=
  match failure with
  | some e => ([], some e)
  | none => ([], some IoptError.ioFailure)

theorem iotestFailingRead_empty (failure : Option IoptError) :
    (iotestFailingRead failure).1 = [] := by cases failure <;> rfl

theorem iotestFailingRead_some (e : IoptError) :
    iotestFailingRead (some e) = ([], some e) := rfl

theorem iotestFailingRead_none :
    iotestFailingRead none = ([], some IoptError.ioFailure) := rfl

/-- `IotestReadMode.data_err` (`iotest.x:116-131`): delivers the bulk data
together with EOF on the first read, then only EOF. -/
def iotestDataErrRead (delivered : Bool) (data : List Nat) (readOk : Bool)
    (err : IoptError) : List Nat × Option IoptError × Bool :=
  if delivered then
    ([], some IoptError.eof, true)
  else if readOk then
    (data, some IoptError.eof, true)
  else
    ([], some err, true)

theorem iotestDataErrRead_first_ok (data : List Nat) :
    iotestDataErrRead false data true IoptError.ioFailure =
      (data, some IoptError.eof, true) := by simp [iotestDataErrRead]

theorem iotestDataErrRead_first_err (data : List Nat) (err : IoptError) :
    iotestDataErrRead false data false err =
      ([], some err, true) := by simp [iotestDataErrRead]

theorem iotestDataErrRead_already_delivered (data : List Nat) (ok : Bool)
    (err : IoptError) :
    iotestDataErrRead true data ok err =
      ([], some IoptError.eof, true) := by simp [iotestDataErrRead]

theorem iotestDataErrRead_always_marks_delivered (delivered : Bool)
    (data : List Nat) (ok : Bool) (err : IoptError) :
    (iotestDataErrRead delivered data ok err).2.2 = true := by
  unfold iotestDataErrRead
  by_cases hd : delivered = true
  · simp [hd]
  · simp only [hd, if_false]
    by_cases ho : ok = true <;> simp [ho]

/-- `IotestReadMode.timeout_after_first` (`iotest.x:132-138`): the first read
passes through (incrementing `reads`); every later read returns empty +
timeout and increments `reads`. -/
def iotestTimeoutRead (reads : Nat) (data : List Nat)
    (underlyingErr : Option IoptError) :
    List Nat × Option IoptError × Nat :=
  if reads ≥ 1 then
    ([], some IoptError.timeout, reads + 1)
  else
    let failure := if data.isEmpty then some IoptError.eof else underlyingErr
    (data, failure, reads + 1)

theorem iotestTimeoutRead_after_first (reads : Nat) (data : List Nat)
    (err : Option IoptError) (h : reads ≥ 1) :
    iotestTimeoutRead reads data err =
      ([], some IoptError.timeout, reads + 1) := by
  simp [iotestTimeoutRead, h]

theorem iotestTimeoutRead_first (data : List Nat) (err : Option IoptError) :
    iotestTimeoutRead 0 data err =
      (data, if data.isEmpty then some IoptError.eof else err, 1) := by
  simp [iotestTimeoutRead]

theorem iotestTimeoutRead_first_nonempty (b : Nat) (bs : List Nat)
    (err : Option IoptError) :
    iotestTimeoutRead 0 (b :: bs) err = (b :: bs, err, 1) := by
  simp [iotestTimeoutRead]

theorem iotestTimeoutRead_increments (reads : Nat) (data : List Nat)
    (err : Option IoptError) :
    (iotestTimeoutRead reads data err).2.2 = reads + 1 := by
  unfold iotestTimeoutRead
  by_cases h : reads ≥ 1 <;> simp [h]

/-- Result mapping for the ordinary reader branch (`iotest.x:158-171`):
empty data becomes EOF failure; errors return no data. -/
def iotestFinishRead (readOk : Bool) (data : List Nat) (err : IoptError) :
    List Nat × Option IoptError :=
  if readOk then
    (data, if data.isEmpty then some IoptError.eof else none)
  else
    ([], some err)

theorem iotestFinishRead_ok_nonempty (b : Nat) (bs : List Nat) :
    iotestFinishRead true (b :: bs) IoptError.ioFailure = (b :: bs, none) := by
  simp [iotestFinishRead]

theorem iotestFinishRead_ok_empty :
    iotestFinishRead true [] IoptError.ioFailure = ([], some IoptError.eof) := by
  simp [iotestFinishRead]

theorem iotestFinishRead_error (data : List Nat) (err : IoptError) :
    iotestFinishRead false data err = ([], some err) := by
  simp [iotestFinishRead]

/-- Read-logger message (`iotest.x:173-180`). -/
def iotestReadLogMessage (pref : List Nat) (n : Nat) : List Nat :=
  pref ++ [58, 32, 114, 101, 97, 100, 32] ++ decDigits n ++ [32, 98, 121, 116, 101, 115]

theorem iotestReadLogMessage_prefix (pref : List Nat) (n : Nat) :
    ∃ rest, iotestReadLogMessage pref n = pref ++ rest := by
  refine ⟨[58, 32, 114, 101, 97, 100, 32] ++ decDigits n ++ [32, 98, 121, 116, 101, 115], ?_⟩
  simp [iotestReadLogMessage, List.append_assoc]

theorem iotestReadLogMessage_length (pref : List Nat) (n : Nat) :
    (iotestReadLogMessage pref n).length =
      pref.length + 7 + (decDigits n).length + 6 := by
  simp [iotestReadLogMessage]
  omega

/-- `IotestWriteMode.truncating` (`iotest.x:193-213`) aligned with Go
`testing/iotest.TruncateWriter`: returns `(reportedCount, failure, remaining',
writtenBytes)`. A successful write reports the original input length (even
when truncated), decrements `remaining` only by the underlying written count,
and a failed write leaves `remaining` unchanged. `remaining = 0` reports the
input length without writing. -/
def iotestTruncatingWrite (remaining : Nat) (data : List Nat)
    (writeOk : Bool) (underlyingCount : Nat) :
    Nat × Option IoptError × Nat × List Nat :=
  if remaining = 0 then
    (data.length, none, remaining, [])
  else if data.length ≤ remaining then
    if writeOk then
      (data.length, none, remaining - underlyingCount, data)
    else
      (0, some IoptError.ioFailure, remaining, [])
  else
    if writeOk then
      (data.length, none, remaining - underlyingCount, data.take remaining)
    else
      (0, some IoptError.ioFailure, remaining, [])

theorem iotestTruncatingWrite_zero_remaining (data : List Nat)
    (writeOk : Bool) (count : Nat) :
    iotestTruncatingWrite 0 data writeOk count =
      (data.length, none, 0, []) := by
  simp [iotestTruncatingWrite]

theorem iotestTruncatingWrite_fits_ok (remaining : Nat) (data : List Nat)
    (count : Nat) (hr : remaining ≠ 0) (h : data.length ≤ remaining) :
    iotestTruncatingWrite remaining data true count =
      (data.length, none, remaining - count, data) := by
  unfold iotestTruncatingWrite
  simp only [hr, if_false, h, if_true]

theorem iotestTruncatingWrite_fits_error_preserves_budget (remaining : Nat)
    (data : List Nat) (count : Nat) (hr : remaining ≠ 0)
    (h : data.length ≤ remaining) :
    iotestTruncatingWrite remaining data false count =
      (0, some IoptError.ioFailure, remaining, []) := by
  unfold iotestTruncatingWrite
  simp [hr, h]

theorem iotestTruncatingWrite_partial_ok (remaining : Nat) (data : List Nat)
    (count : Nat) (h : remaining < data.length) :
    iotestTruncatingWrite remaining data true count =
      (data.length, none, remaining - count, data.take remaining) := by
  unfold iotestTruncatingWrite
  by_cases hr : remaining = 0
  · subst hr
    simp
  · have hnot : ¬ data.length ≤ remaining := by omega
    simp [hr, hnot]

theorem iotestTruncatingWrite_partial_reports_total (remaining : Nat)
    (data : List Nat) (count : Nat) (h : remaining < data.length)
    (reported : Nat) (failure : Option IoptError) (rem' : Nat) (written : List Nat)
    (res : iotestTruncatingWrite remaining data true count =
      (reported, failure, rem', written)) :
    reported = data.length ∧ written.length ≤ reported := by
  rw [iotestTruncatingWrite_partial_ok remaining data count h] at res
  simp only [Prod.mk.injEq] at res
  rcases res with ⟨rfl, _, _, rfl⟩
  constructor
  · rfl
  · simp only [List.length_take]
    exact Nat.min_le_right _ _

theorem iotestTruncatingWrite_partial_error (remaining : Nat) (data : List Nat)
    (count : Nat) (hr : remaining ≠ 0) (h : remaining < data.length) :
    iotestTruncatingWrite remaining data false count =
      (0, some IoptError.ioFailure, remaining, []) := by
  have hnot : ¬ data.length ≤ remaining := by omega
  unfold iotestTruncatingWrite
  simp [hr, hnot]

/-- Plain / logging writer forwarding (`iotest.x:214-228`). -/
def iotestPlainWrite (writeOk : Bool) (count : Nat) :
    Nat × Option IoptError :=
  if writeOk then (count, none) else (0, some IoptError.ioFailure)

theorem iotestPlainWrite_ok (count : Nat) :
    iotestPlainWrite true count = (count, none) := rfl

theorem iotestPlainWrite_error (count : Nat) :
    iotestPlainWrite false count = (0, some IoptError.ioFailure) := rfl

def iotestWriteLogMessage (pref : List Nat) (n : Nat) : List Nat :=
  pref ++ [58, 32, 119, 114, 105, 116, 101, 32] ++ decDigits n ++ [32, 98, 121, 116, 101, 115]

theorem iotestWriteLogMessage_prefix (pref : List Nat) (n : Nat) :
    ∃ rest, iotestWriteLogMessage pref n = pref ++ rest := by
  refine ⟨[58, 32, 119, 114, 105, 116, 101, 32] ++ decDigits n ++ [32, 98, 121, 116, 101, 115], ?_⟩
  simp [iotestWriteLogMessage, List.append_assoc]

/-- `iotest_test_reader` (`iotest.x:231-244`). -/
def iotestTestReaderResult (readOk : Bool) (data content : List Nat) : Res Unit :=
  if !readOk then Res.err IoptError.eof
  else if data = content then Res.ok ()
  else Res.err IoptError.invalidData

theorem iotestTestReaderResult_accepts (data : List Nat) :
    iotestTestReaderResult true data data = Res.ok () := by
  simp [iotestTestReaderResult]

theorem iotestTestReaderResult_rejects_mismatch (data content : List Nat)
    (h : data ≠ content) :
    iotestTestReaderResult true data content = Res.err IoptError.invalidData := by
  simp [iotestTestReaderResult, h]

theorem iotestTestReaderResult_propagates_error (data content : List Nat) :
    iotestTestReaderResult false data content = Res.err IoptError.eof := by
  simp [iotestTestReaderResult]

theorem iotestTestReaderResult_ok_iff (data content : List Nat) :
    iotestTestReaderResult true data content = Res.ok () ↔ data = content := by
  unfold iotestTestReaderResult
  by_cases h : data = content <;> simp [h]



/-! ## Remaining `iopt.x` helpers: MultiReader/Writer, TeeReader, OffsetWriter -/

/-- Index of the first nonempty stream at or after `idx`
(`iopt_multi_reader_read`, `iopt.x:142-156`): empty reads advance the index and
a nonempty read is returned without advancing. -/
def ioptFindNonemptyAux : Nat → List (List Nat) → Nat
  | idx, [] => idx
  | idx, s :: rest => if s.isEmpty then ioptFindNonemptyAux (idx + 1) rest else idx

def ioptFindNonempty (streams : List (List Nat)) (idx : Nat) : Nat :=
  ioptFindNonemptyAux idx (streams.drop idx)

def ioptMultiReadResult (streams : List (List Nat)) (idx maxBytes : Nat) :
    List Nat × Nat :=
  let j := ioptFindNonempty streams idx
  match streams.drop j with
  | [] => ([], j)
  | s :: _ => (s.take maxBytes, j)

theorem ioptFindNonemptyAux_bounds (idx : Nat) (rest : List (List Nat)) :
    idx ≤ ioptFindNonemptyAux idx rest ∧
      ioptFindNonemptyAux idx rest ≤ idx + rest.length := by
  induction rest generalizing idx with
  | nil => simp [ioptFindNonemptyAux]
  | cons s rest ih =>
    unfold ioptFindNonemptyAux
    by_cases hs : s.isEmpty = true
    · simp only [hs, if_true]
      have h := ih (idx + 1)
      simp only [List.length_cons]
      omega
    · simp [hs]

theorem ioptFindNonempty_bounds (streams : List (List Nat)) (idx : Nat)
    (hi : idx ≤ streams.length) :
    idx ≤ ioptFindNonempty streams idx ∧
      ioptFindNonempty streams idx ≤ streams.length := by
  unfold ioptFindNonempty
  have h := ioptFindNonemptyAux_bounds idx (streams.drop idx)
  rw [List.length_drop] at h
  omega

theorem ioptFindNonempty_at_nonempty (streams : List (List Nat)) (idx : Nat)
    (s : List Nat) (rest : List (List Nat))
    (h : streams.drop idx = s :: rest) (hne : s ≠ []) :
    ioptFindNonempty streams idx = idx := by
  unfold ioptFindNonempty
  rw [h, ioptFindNonemptyAux]
  have hemp : s.isEmpty = false := by simp [hne]
  simp [hemp]

theorem ioptFindNonemptyAux_skips_all (idx : Nat) (rest : List (List Nat))
    (h : ∀ s ∈ rest, s.isEmpty = true) :
    ioptFindNonemptyAux idx rest = idx + rest.length := by
  induction rest generalizing idx with
  | nil => simp [ioptFindNonemptyAux]
  | cons s rest ih =>
    have hs := h s (by simp)
    have hrest : ∀ x ∈ rest, x.isEmpty = true := by
      intro x hx; exact h x (by simp [hx])
    simp [ioptFindNonemptyAux, hs, ih (idx + 1) hrest]
    omega

theorem ioptFindNonempty_all_empty (streams : List (List Nat)) (idx : Nat)
    (h : ∀ s ∈ streams.drop idx, s.isEmpty = true)
    (hi : idx ≤ streams.length) :
    ioptFindNonempty streams idx = streams.length := by
  unfold ioptFindNonempty
  rw [ioptFindNonemptyAux_skips_all idx (streams.drop idx) h, List.length_drop]
  omega

theorem ioptMultiReadResult_length_le (streams : List (List Nat)) (idx maxBytes : Nat) :
    (ioptMultiReadResult streams idx maxBytes).1.length ≤ maxBytes := by
  unfold ioptMultiReadResult
  dsimp only
  cases h : streams.drop (ioptFindNonempty streams idx) with
  | nil => simp
  | cons s rest =>
    simp only [List.length_take]
    exact Nat.min_le_left _ _

theorem ioptMultiReadResult_all_empty (streams : List (List Nat)) (idx maxBytes : Nat)
    (h : ∀ s ∈ streams.drop idx, s.isEmpty = true) (hi : idx ≤ streams.length) :
    ioptMultiReadResult streams idx maxBytes = ([], streams.length) := by
  unfold ioptMultiReadResult
  dsimp only
  rw [ioptFindNonempty_all_empty streams idx h hi]
  have hdrop : streams.drop streams.length = [] := List.drop_length
  simp [hdrop]

theorem ioptMultiReadResult_first_nonempty (streams : List (List Nat)) (idx maxBytes : Nat)
    (s : List Nat) (rest : List (List Nat))
    (h : streams.drop idx = s :: rest) (hne : s ≠ []) :
    ioptMultiReadResult streams idx maxBytes = (s.take maxBytes, idx) := by
  unfold ioptMultiReadResult
  dsimp only
  rw [ioptFindNonempty_at_nonempty streams idx s rest h hne]
  rw [h]

theorem ioptMultiReadResult_example :
    ioptMultiReadResult [[], [1, 2], [3]] 0 1 = ([1], 1) := by decide

/-- `iopt_multi_writer_write` (`iopt.x:162-173`): all handles must accept the
write; the reported count is `data.length` on success. -/
def ioptMultiWriteResults (results : List Bool) (n : Nat) : Option Nat :=
  if results.all (fun b => b) then some n else none

theorem ioptMultiWriteResults_all_ok (n : Nat) (results : List Bool)
    (h : ∀ b ∈ results, b = true) :
    ioptMultiWriteResults results n = some n := by
  unfold ioptMultiWriteResults
  have hall : results.all (fun b => b) = true := by
    induction results with
    | nil => rfl
    | cons b bs ih =>
      have hb := h b (by simp)
      have hbs : ∀ x ∈ bs, x = true := by intro x hx; exact h x (by simp [hx])
      simp [List.all, hb, ih hbs]
  simp [hall]

theorem list_all_id_false_of_mem_false : ∀ (bs : List Bool),
    false ∈ bs → bs.all (fun b => b) = false := by
  intro bs
  induction bs with
  | nil => simp
  | cons b bs ih =>
    intro h
    simp only [List.mem_cons] at h
    rcases h with rfl | h
    · simp
    · simp [ih h]

theorem ioptMultiWriteResults_failure (n : Nat) (results : List Bool)
    (h : false ∈ results) :
    ioptMultiWriteResults results n = none := by
  have hnotall := list_all_id_false_of_mem_false results h
  simp [ioptMultiWriteResults, hnotall]

theorem ioptMultiWriteResults_cons_true (n : Nat) (bs : List Bool) :
    ioptMultiWriteResults (true :: bs) n = ioptMultiWriteResults bs n := by
  unfold ioptMultiWriteResults
  simp [List.all]

/-- `iopt_tee_reader_read` (`iopt.x:179-194`). -/
def ioptTeeStep (readOk : Bool) (chunk : List Nat) (writeOk : Bool) :
    Res (List Nat) :=
  if !readOk then Res.err IoptError.ioFailure
  else if chunk.isEmpty then Res.ok []
  else if writeOk then Res.ok chunk else Res.err IoptError.ioFailure

theorem ioptTeeStep_read_error (chunk : List Nat) (writeOk : Bool) :
    ioptTeeStep false chunk writeOk = Res.err IoptError.ioFailure := by
  simp [ioptTeeStep]

theorem ioptTeeStep_empty_chunk (writeOk : Bool) :
    ioptTeeStep true [] writeOk = Res.ok [] := by
  simp [ioptTeeStep]

theorem ioptTeeStep_nonempty_ok (b : Nat) (bs : List Nat) :
    ioptTeeStep true (b :: bs) true = Res.ok (b :: bs) := by
  simp [ioptTeeStep]

theorem ioptTeeStep_sink_error (b : Nat) (bs : List Nat) :
    ioptTeeStep true (b :: bs) false = Res.err IoptError.ioFailure := by
  simp [ioptTeeStep]

theorem ioptTeeStep_output_eq_input (ok : Bool) (chunk : List Nat) (writeOk : Bool)
    (out : List Nat) (h : ioptTeeStep ok chunk writeOk = Res.ok out) :
    out = if !ok then [] else chunk := by
  unfold ioptTeeStep at h
  by_cases hok : ok = true
  · subst hok
    cases writeOk <;> cases chunk <;> simp_all [ioptTeeStep]
  · have hokf : ok = false := by cases ok <;> simp_all
    subst hokf
    simp [ioptTeeStep] at h

/-- `iopt_offset_writer_write` (`iopt.x:329-344`): a successful write advances
the logical offset by the data length and reports it; failure leaves the state
unchanged. -/
def ioptOffsetWriteStep (offset : Nat) (dataLen : Nat) (writeOk : Bool) :
    Option Nat × Nat :=
  if writeOk then (some dataLen, offset + dataLen) else (none, offset)

theorem ioptOffsetWriteStep_ok (offset dataLen : Nat) :
    ioptOffsetWriteStep offset dataLen true = (some dataLen, offset + dataLen) := rfl

theorem ioptOffsetWriteStep_error (offset dataLen : Nat) :
    ioptOffsetWriteStep offset dataLen false = (none, offset) := rfl

theorem ioptOffsetWriteStep_advances (offset dataLen : Nat)
    (n : Nat) (offset' : Nat)
    (h : ioptOffsetWriteStep offset dataLen true = (some n, offset')) :
    n = dataLen ∧ offset' = offset + dataLen := by
  simp [ioptOffsetWriteStep] at h
  exact ⟨h.1.symm, h.2.symm⟩

/-- Sequential successful writes add their lengths cumulatively. -/
def ioptOffsetWriteMany (offset : Nat) (lens : List Nat) : Nat :=
  offset + lens.sum

theorem ioptOffsetWriteMany_nil (offset : Nat) :
    ioptOffsetWriteMany offset [] = offset := by simp [ioptOffsetWriteMany]

theorem ioptOffsetWriteMany_cons (offset : Nat) (l : Nat) (ls : List Nat) :
    ioptOffsetWriteMany offset (l :: ls) =
      ioptOffsetWriteMany (offset + l) ls := by
  simp [ioptOffsetWriteMany, Nat.add_assoc, Nat.add_comm, Nat.add_left_comm]

/-- `iopt_offset_writer_write_at` (`iopt.x:346-358`) does not advance the
stored offset. -/
def ioptOffsetWriteAtStep (offset dataLen : Nat) (writeOk : Bool) :
    Option Nat × Nat :=
  (if writeOk then some dataLen else none, offset)

theorem ioptOffsetWriteAtStep_keeps_offset (offset dataLen : Nat) (writeOk : Bool)
    (out : Option Nat) (offset' : Nat)
    (h : ioptOffsetWriteAtStep offset dataLen writeOk = (out, offset')) :
    offset' = offset := by
  simp [ioptOffsetWriteAtStep] at h
  exact h.2.symm

/-- `iopt_offset_writer_seek` (`iopt.x:360-378`): whence 0 = start, 1 =
current; other whence values are rejected. -/
def ioptOffsetSeekTarget (current : Nat) (offset : Int) (whence : Nat) : Option Int :=
  match whence with
  | 0 => if offset < 0 then none else some offset
  | 1 =>
      let t := (current : Int) + offset
      if t < 0 then none else some t
  | _ => none

theorem ioptOffsetSeekTarget_whence0 (current : Nat) (offset : Int)
    (h : ¬ offset < 0) :
    ioptOffsetSeekTarget current offset 0 = some offset := by
  simp [ioptOffsetSeekTarget, h]

theorem ioptOffsetSeekTarget_whence0_neg (current : Nat) (offset : Int)
    (h : offset < 0) :
    ioptOffsetSeekTarget current offset 0 = none := by
  simp [ioptOffsetSeekTarget, h]

theorem ioptOffsetSeekTarget_whence1 (current : Nat) (offset : Int)
    (h : ¬ ((current : Int) + offset) < 0) :
    ioptOffsetSeekTarget current offset 1 = some ((current : Int) + offset) := by
  simp [ioptOffsetSeekTarget, h]

theorem ioptOffsetSeekTarget_unsupported (current : Nat) (offset : Int)
    (w : Nat) (h0 : w ≠ 0) (h1 : w ≠ 1) :
    ioptOffsetSeekTarget current offset w = none := by
  match w with
  | 0 => exact absurd rfl h0
  | 1 => exact absurd rfl h1
  | _ + 2 => simp [ioptOffsetSeekTarget]

/-! ## `stdlib/ext/compat-zig/zigio2.x` — pure helpers -/

/-! ### Decimal parsing and last-colon split (`zigio2.x:243-264, 220-236`) -/

def zigio2ParseDecimal (text : List Nat) : Option Nat := parseDec text

theorem zigio2ParseDecimal_eq_parseDec (text : List Nat) :
    zigio2ParseDecimal text = parseDec text := rfl

theorem zigio2ParseDecimal_empty : zigio2ParseDecimal [] = some 0 := rfl

theorem zigio2ParseDecimal_example_8080 :
    zigio2ParseDecimal [56, 48, 56, 48] = some 8080 := by decide

theorem zigio2ParseDecimal_rejects_non_digit (c : Nat) (cs : List Nat)
    (h : ¬ (48 ≤ c ∧ c ≤ 57)) :
    zigio2ParseDecimal (c :: cs) = none := by
  simpa [zigio2ParseDecimal] using parseDec_invalid_first c cs h

/-- Last occurrence of `sep` in a byte list (`strings.last_index_char`). -/
def lastIndexAux (sep : Nat) : List Nat → Option Nat
  | [] => none
  | c :: cs =>
      match lastIndexAux sep cs with
      | some i => some (i + 1)
      | none => if c = sep then some 0 else none

theorem lastIndexAux_none_of_not_mem (sep : Nat) (xs : List Nat)
    (h : sep ∉ xs) : lastIndexAux sep xs = none := by
  induction xs with
  | nil => rfl
  | cons c cs ih =>
    have hc : c ≠ sep := by
      intro hc
      exact h (by simp [hc])
    have hcs : sep ∉ cs := by
      intro hmem
      exact h (by simp [hmem])
    have ih' := ih hcs
    simp [lastIndexAux, ih', hc]

theorem lastIndexAux_some_drop (sep : Nat) (xs : List Nat) (i : Nat)
    (h : lastIndexAux sep xs = some i) :
    ∃ rest, xs.drop i = sep :: rest := by
  induction xs generalizing i with
  | nil => simp [lastIndexAux] at h
  | cons c cs ih =>
    unfold lastIndexAux at h
    cases hcs : lastIndexAux sep cs with
    | none =>
      simp only [hcs] at h
      by_cases hc : c = sep
      · simp only [hc] at h
        have hi : i = 0 := (Option.some.inj h).symm
        subst i
        rw [hc]
        exact ⟨cs, rfl⟩
      · simp [hc] at h
    | some j =>
      simp only [hcs] at h
      have hi : i = j + 1 := (Option.some.inj h).symm
      subst i
      have ⟨rest, hdrop⟩ := ih j hcs
      refine ⟨rest, ?_⟩
      simpa using hdrop

theorem lastIndexAux_some_lt (sep : Nat) (xs : List Nat) (i : Nat)
    (h : lastIndexAux sep xs = some i) : i < xs.length := by
  have ⟨rest, hdrop⟩ := lastIndexAux_some_drop sep xs i h
  have hlen := congrArg List.length hdrop
  simp only [List.length_drop, List.length_cons] at hlen
  omega

/-- `zigio2_split_port` (`zigio2.x:220-236`): split at the last colon and
parse the suffix as a decimal port; an invalid suffix maps to `-1`. -/
def zigio2SplitPort (text : List Nat) : List Nat × Int :=
  match lastIndexAux 58 text with
  | none => (text, 0)
  | some i =>
      let port := match parseDec (text.drop (i + 1)) with
        | some n => Int.ofNat n
        | none => -1
      (text.take i, port)

theorem zigio2SplitPort_no_colon (text : List Nat) (h : 58 ∉ text) :
    zigio2SplitPort text = (text, 0) := by
  simp [zigio2SplitPort, lastIndexAux_none_of_not_mem 58 text h]

theorem zigio2SplitPort_example :
    zigio2SplitPort [49, 50, 55, 46, 48, 46, 48, 46, 49, 58, 56, 48, 56, 48] =
      ([49, 50, 55, 46, 48, 46, 48, 46, 49], 8080) := by decide

theorem zigio2SplitPort_no_port_example :
    zigio2SplitPort [49, 50, 55, 46, 48, 46, 48, 46, 49] =
      ([49, 50, 55, 46, 48, 46, 48, 46, 49], 0) := by decide

theorem zigio2SplitPort_colon_decomp (text : List Nat) (i : Nat)
    (hli : lastIndexAux 58 text = some i) :
    (zigio2SplitPort text).1 ++ text.drop i = text := by
  unfold zigio2SplitPort
  rw [hli]
  simp only
  exact List.take_append_drop i text

theorem zigio2SplitPort_invalid_suffix (text : List Nat) (i : Nat) (rest : List Nat)
    (hli : lastIndexAux 58 text = some i)
    (hdrop : text.drop (i + 1) = 47 :: rest) :
    (zigio2SplitPort text).2 = -1 := by
  unfold zigio2SplitPort
  rw [hli]
  simp only
  rw [show parseDec (text.drop (i + 1)) = none by
      rw [hdrop]
      exact parseDec_invalid_first 47 rest (by decide)]

/-! ### Permissions and file modes (`zigio2.x:228-246, 922-931`) -/

def zigio2PermissionsHasExecutableBit (mode : Nat) : Bool :=
  (mode &&& 73) != 0

def zigio2PermissionsHasWriteBit (mode : Nat) : Bool :=
  (mode &&& 146) != 0

/-- `set_read_only` masks with the read bits (`292 = 0o444`), clearing both
write and execute bits. -/
def zigio2PermissionsSetReadOnly (mode : Nat) : Nat := mode &&& 292

theorem zigio2PermissionsSetReadOnly_clears_exec (mode : Nat) :
    zigio2PermissionsHasExecutableBit (zigio2PermissionsSetReadOnly mode) = false := by
  unfold zigio2PermissionsHasExecutableBit zigio2PermissionsSetReadOnly
  rw [Nat.and_assoc]
  have h : 292 &&& 73 = 0 := by decide
  rw [h, Nat.and_zero]
  simp

theorem zigio2PermissionsSetReadOnly_clears_write (mode : Nat) :
    zigio2PermissionsHasWriteBit (zigio2PermissionsSetReadOnly mode) = false := by
  unfold zigio2PermissionsHasWriteBit zigio2PermissionsSetReadOnly
  rw [Nat.and_assoc]
  have h : 292 &&& 146 = 0 := by decide
  rw [h, Nat.and_zero]
  simp

theorem zigio2PermissionsSetReadOnly_idempotent (mode : Nat) :
    zigio2PermissionsSetReadOnly (zigio2PermissionsSetReadOnly mode) =
      zigio2PermissionsSetReadOnly mode := by
  unfold zigio2PermissionsSetReadOnly
  rw [Nat.and_assoc]
  have h : 292 &&& 292 = 292 := by decide
  rw [h]

theorem zigio2Permissions_read_only_no_exec :
    zigio2PermissionsHasExecutableBit 292 = false := by decide

theorem zigio2Permissions_default_dir_has_exec :
    zigio2PermissionsHasExecutableBit 493 = true := by decide

theorem zigio2Permissions_set_read_only_example :
    zigio2PermissionsSetReadOnly 493 = 292 := by decide

theorem zigio2Permissions_set_read_only_default_dir :
    zigio2PermissionsSetReadOnly 493 = 292 ∧
      zigio2PermissionsHasExecutableBit
        (zigio2PermissionsSetReadOnly 493) = false := by
  decide

/-- Enum image of the three strings returned by `zigio2_file_from_mode`
(`zigio2.x:922-926`). Classification uses read (`292 = 0o444`) and write
(`146 = 0o222`) bits, not the execute mask. -/
inductive Zigio2FileMode
  | readWrite
  | readOnly
  | writeOnly
deriving DecidableEq, Repr

def zigio2FileFromMode (mode : Nat) : Zigio2FileMode :=
  let hasRead := (mode &&& 292) != 0
  let hasWrite := (mode &&& 146) != 0
  if hasRead && hasWrite then .readWrite
  else if hasRead then .readOnly
  else .writeOnly

/-- `zigio2_file_to_mode` (`zigio2.x:927-931`); the source default arm
(`"read_write"` or anything else) maps to `438`. -/
def zigio2FileToMode : Zigio2FileMode → Nat
  | .readOnly => 292
  | .writeOnly => 146
  | .readWrite => 438

theorem zigio2FileToMode_readOnly : zigio2FileToMode .readOnly = 292 := rfl
theorem zigio2FileToMode_writeOnly : zigio2FileToMode .writeOnly = 146 := rfl
theorem zigio2FileToMode_readWrite : zigio2FileToMode .readWrite = 438 := rfl

theorem zigio2FileFromMode_readOnly_roundtrip :
    zigio2FileFromMode (zigio2FileToMode .readOnly) = .readOnly := by decide

theorem zigio2FileFromMode_writeOnly_roundtrip :
    zigio2FileFromMode (zigio2FileToMode .writeOnly) = .writeOnly := by decide

theorem zigio2FileFromMode_readWrite_roundtrip :
    zigio2FileFromMode (zigio2FileToMode .readWrite) = .readWrite := by decide

theorem zigio2FileFromMode_examples :
    zigio2FileFromMode 292 = .readOnly ∧
    zigio2FileFromMode 146 = .writeOnly ∧
    zigio2FileFromMode 438 = .readWrite ∧
    zigio2FileFromMode 73 = .writeOnly := by decide

/-! ### Hex digits and four-digit IPv6 groups (`zigio2.x:336-365`) -/

def zigio2HexValue (c : Nat) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then Int.ofNat (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then Int.ofNat (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then Int.ofNat (c - 55)
  else -1

theorem zigio2HexValue_digit_0 : zigio2HexValue 48 = 0 := by decide
theorem zigio2HexValue_digit_9 : zigio2HexValue 57 = 9 := by decide
theorem zigio2HexValue_a : zigio2HexValue 97 = 10 := by decide
theorem zigio2HexValue_f : zigio2HexValue 102 = 15 := by decide
theorem zigio2HexValue_A : zigio2HexValue 65 = 10 := by decide
theorem zigio2HexValue_F : zigio2HexValue 70 = 15 := by decide
theorem zigio2HexValue_invalid_slash : zigio2HexValue 47 = -1 := by decide
theorem zigio2HexValue_invalid_g : zigio2HexValue 103 = -1 := by decide

theorem zigio2HexValue_range (c : Nat) :
    zigio2HexValue c = -1 ∨ 0 ≤ zigio2HexValue c ∧ zigio2HexValue c ≤ 15 := by
  unfold zigio2HexValue
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · right
    rw [if_pos h1]
    constructor
    · exact Int.natCast_nonneg _
    · exact Int.ofNat_le.mpr (show c - 48 ≤ 15 by omega)
  · rw [if_neg h1]
    by_cases h2 : 97 ≤ c ∧ c ≤ 102
    · right
      rw [if_pos h2]
      constructor
      · exact Int.natCast_nonneg _
      · exact Int.ofNat_le.mpr (show c - 87 ≤ 15 by omega)
    · rw [if_neg h2]
      by_cases h3 : 65 ≤ c ∧ c ≤ 70
      · right
        rw [if_pos h3]
        constructor
        · exact Int.natCast_nonneg _
        · exact Int.ofNat_le.mpr (show c - 55 ≤ 15 by omega)
      · left
        rw [if_neg h3]

def zigio2ParseHexGroupAux : Nat → List Nat → Int
  | acc, [] => Int.ofNat acc
  | acc, c :: cs =>
      let v := zigio2HexValue c
      if v < 0 then -1
      else zigio2ParseHexGroupAux (acc * 16 + v.toNat) cs

/-- `zigio2_parse_hex_group` (`zigio2.x:351-364`): rejects empty strings and
strings longer than four characters. -/
def zigio2ParseHexGroup (text : List Nat) : Int :=
  if text.length = 0 ∨ text.length > 4 then -1
  else zigio2ParseHexGroupAux 0 text

theorem zigio2ParseHexGroup_empty : zigio2ParseHexGroup [] = -1 := by decide
theorem zigio2ParseHexGroup_too_long :
    zigio2ParseHexGroup [49, 50, 51, 52, 53] = -1 := by decide
theorem zigio2ParseHexGroup_example_1af :
    zigio2ParseHexGroup [49, 97, 70] = 431 := by decide
theorem zigio2ParseHexGroup_example_ffff :
    zigio2ParseHexGroup [70, 70, 70, 70] = 65535 := by decide
theorem zigio2ParseHexGroup_invalid_digit :
    zigio2ParseHexGroup [49, 103] = -1 := by decide

theorem zigio2ParseHexGroupAux_nonneg (acc : Nat) (cs : List Nat)
    (h : ∀ c ∈ cs, 0 ≤ zigio2HexValue c) :
    0 ≤ zigio2ParseHexGroupAux acc cs := by
  induction cs generalizing acc with
  | nil => simp [zigio2ParseHexGroupAux]
  | cons c cs ih =>
    unfold zigio2ParseHexGroupAux
    have hc := h c (by simp)
    by_cases hneg : zigio2HexValue c < 0
    · omega
    · have hrest : ∀ x ∈ cs, 0 ≤ zigio2HexValue x := by
        intro x hx
        exact h x (by simp [hx])
      rw [if_neg hneg]
      exact ih (acc * 16 + (zigio2HexValue c).toNat) hrest

theorem zigio2ParseHexGroup_nonneg (text : List Nat)
    (hpos : text.length ≠ 0) (hlen : text.length ≤ 4)
    (h : ∀ c ∈ text, 0 ≤ zigio2HexValue c) :
    0 ≤ zigio2ParseHexGroup text := by
  unfold zigio2ParseHexGroup
  have hnot : ¬ (text.length = 0 ∨ text.length > 4) := by omega
  rw [if_neg hnot]
  exact zigio2ParseHexGroupAux_nonneg 0 text h

/-! ### IPv4 parsing/formatting/equality (`zigio2.x:266-334`) -/

structure Zigio2Ip4Address where
  bytes : List Nat
  port : Int
deriving DecidableEq, Repr

def zigio2ParseOctet (part : List Nat) : Option Nat :=
  if part.length = 0 ∨ part.length > 3 then none
  else
    match parseDec part with
    | none => none
    | some v => if v ≤ 255 then some v else none

def zigio2ParseOctets : List (List Nat) → Option (List Nat)
  | [] => some []
  | p :: ps =>
      match zigio2ParseOctet p, zigio2ParseOctets ps with
      | some v, some vs => some (v :: vs)
      | _, _ => none

/-- `zigio2_ip4_parse` (`zigio2.x:266-287`). -/
def zigio2Ip4Parse (text : List Nat) (port : Int) : Option Zigio2Ip4Address :=
  if port < 0 ∨ port > 65535 then none
  else
    let parts := splitByte 46 text
    if parts.length ≠ 4 then none
    else
      match zigio2ParseOctets parts with
      | some octets => some { bytes := octets, port := port }
      | none => none

theorem zigio2ParseOctet_empty : zigio2ParseOctet [] = none := by decide

theorem zigio2ParseOctet_example :
    zigio2ParseOctet [50, 53, 53] = some 255 := by decide

theorem zigio2ParseOctet_256_none :
    zigio2ParseOctet [50, 53, 54] = none := by decide

theorem zigio2ParseOctet_length_four_none :
    zigio2ParseOctet [49, 50, 51, 52] = none := by decide

theorem zigio2ParseOctet_some_le (part : List Nat) (v : Nat)
    (h : zigio2ParseOctet part = some v) : v ≤ 255 := by
  unfold zigio2ParseOctet at h
  by_cases hlen : part.length = 0 ∨ part.length > 3
  · rw [if_pos hlen] at h
    simp at h
  · rw [if_neg hlen] at h
    cases hd : parseDec part with
    | none =>
      rw [hd] at h
      simp at h
    | some w =>
      simp only [hd] at h
      by_cases hle : w ≤ 255
      · rw [if_pos hle] at h
        have hwv : w = v := Option.some.inj h
        omega
      · rw [if_neg hle] at h
        simp at h

theorem zigio2ParseOctets_length (parts : List (List Nat)) (vs : List Nat)
    (h : zigio2ParseOctets parts = some vs) :
    vs.length = parts.length ∧ ∀ v ∈ vs, v ≤ 255 := by
  induction parts generalizing vs with
  | nil =>
    simp [zigio2ParseOctets] at h
    subst vs
    simp
  | cons p ps ih =>
    unfold zigio2ParseOctets at h
    cases hp : zigio2ParseOctet p with
    | none =>
      rw [hp] at h
      simp at h
    | some v =>
      cases hps : zigio2ParseOctets ps with
      | none =>
        rw [hp, hps] at h
        simp at h
      | some rest =>
        rw [hp, hps] at h
        simp only [Option.some.injEq] at h
        have hvs : vs = v :: rest := h.symm
        subst vs
        have ⟨hlen, hall⟩ := ih rest hps
        refine ⟨?_, ?_⟩
        · simp [hlen]
        · intro x hx
          rcases List.mem_cons.mp hx with rfl | hx
          · exact zigio2ParseOctet_some_le p x hp
          · exact hall x hx

theorem zigio2Ip4Parse_negative_port (text : List Nat) (port : Int)
    (h : port < 0) : zigio2Ip4Parse text port = none := by
  simp [zigio2Ip4Parse, h]

theorem zigio2Ip4Parse_large_port (text : List Nat) (port : Int)
    (h : port > 65535) : zigio2Ip4Parse text port = none := by
  simp [zigio2Ip4Parse, h]

theorem zigio2Ip4Parse_wrong_parts (text : List Nat) (port : Int)
    (hport0 : ¬ port < 0) (hport1 : ¬ port > 65535)
    (hparts : (splitByte 46 text).length ≠ 4) :
    zigio2Ip4Parse text port = none := by
  simp [zigio2Ip4Parse, hport0, hport1, hparts]

theorem zigio2Ip4Parse_example_loopback :
    zigio2Ip4Parse [49, 50, 55, 46, 48, 46, 48, 46, 49] 80 =
      some { bytes := [127, 0, 0, 1], port := 80 } := by decide

theorem zigio2Ip4Parse_example_four_digits :
    zigio2Ip4Parse [49, 50, 51, 52, 46, 49, 46, 49, 46, 49] 1 = none := by decide

theorem zigio2Ip4Parse_example_256 :
    zigio2Ip4Parse [50, 53, 54, 46, 49, 46, 49, 46, 49] 1 = none := by decide

theorem zigio2Ip4Parse_ok_bounds (text : List Nat) (port : Int)
    (addr : Zigio2Ip4Address)
    (h : zigio2Ip4Parse text port = some addr) :
    addr.port = port ∧ ¬ port < 0 ∧ port ≤ 65535 ∧
      addr.bytes.length = 4 ∧ ∀ v ∈ addr.bytes, v ≤ 255 := by
  unfold zigio2Ip4Parse at h
  by_cases hp : port < 0 ∨ port > 65535
  · rw [if_pos hp] at h
    simp at h
  · rw [if_neg hp] at h
    by_cases hparts : (splitByte 46 text).length = 4
    · have hnot : ¬ ((splitByte 46 text).length ≠ 4) := by simp [hparts]
      rw [if_neg hnot] at h
      cases ho : zigio2ParseOctets (splitByte 46 text) with
      | none =>
        rw [ho] at h
        simp at h
      | some octets =>
        rw [ho] at h
        have haddr : addr = { bytes := octets, port := port } :=
          (Option.some.inj h).symm
        subst addr
        have ⟨hlen, hall⟩ := zigio2ParseOctets_length (splitByte 46 text) octets ho
        refine ⟨rfl, ?_, ?_, ?_, hall⟩
        · intro hneg; exact hp (Or.inl hneg)
        · have hgt : ¬ port > 65535 := fun hgt => hp (Or.inr hgt)
          omega
        · rw [hlen, hparts]
    · have hne : (splitByte 46 text).length ≠ 4 := by omega
      rw [if_pos hne] at h
      simp at h

def zigio2Ip4FormatBytes (bs : List Nat) : List Nat :=
  match bs with
  | [a, b, c, d] =>
      joinByte 46 [decDigits a, decDigits b, decDigits c, decDigits d]
  | _ => []

theorem zigio2Ip4FormatBytes_example :
    zigio2Ip4FormatBytes [127, 0, 0, 1] =
      [49, 50, 55, 46, 48, 46, 48, 46, 49] := by
  simp [zigio2Ip4FormatBytes, decDigits, decDigitsAux, joinByte]

theorem zigio2Ip4Parse_format_example :
    zigio2Ip4Parse (zigio2Ip4FormatBytes [127, 0, 0, 1]) 80 =
      some { bytes := [127, 0, 0, 1], port := 80 } := by
  rw [zigio2Ip4FormatBytes_example]
  decide

theorem zigio2Ip4FormatBytes_malformed (bs : List Nat)
    (h : bs.length ≠ 4) : zigio2Ip4FormatBytes bs = [] := by
  match bs with
  | [] => rfl
  | [a] => rfl
  | [a, b] => rfl
  | [a, b, c] => rfl
  | a :: b :: c :: d :: rest =>
    cases rest with
    | nil => exact absurd rfl h
    | cons x xs => rfl

def zigio2Ip4Eql (a b : Zigio2Ip4Address) : Bool :=
  a.bytes.take 4 == b.bytes.take 4 && a.port == b.port

theorem zigio2Ip4Eql_refl (a : Zigio2Ip4Address) :
    zigio2Ip4Eql a a = true := by
  simp [zigio2Ip4Eql]

theorem zigio2Ip4Eql_example_same :
    zigio2Ip4Eql { bytes := [127, 0, 0, 1], port := 80 }
      { bytes := [127, 0, 0, 1], port := 80 } = true := by decide

theorem zigio2Ip4Eql_example_port_diff :
    zigio2Ip4Eql { bytes := [127, 0, 0, 1], port := 80 }
      { bytes := [127, 0, 0, 1], port := 81 } = false := by decide

theorem zigio2Ip4Eql_example_byte_diff :
    zigio2Ip4Eql { bytes := [127, 0, 0, 1], port := 80 }
      { bytes := [127, 0, 0, 2], port := 80 } = false := by decide

/-! ### IPv6 byte projections, scope classification, equality, mapped IPv4 -/

structure Zigio2Ip6Address where
  bytes : List Nat
  port : Int
  flow : Nat
  interfaceIndex : Nat
deriving DecidableEq, Repr

def zigio2Ip6Byte0 (bs : List Nat) : Nat := bs.getD 0 0
def zigio2Ip6Byte1 (bs : List Nat) : Nat := bs.getD 1 0

def zigio2Ip6IsLinkLocal (bs : List Nat) : Bool :=
  zigio2Ip6Byte0 bs == 254 && (zigio2Ip6Byte1 bs &&& 192) == 128

def zigio2Ip6IsMulticast (bs : List Nat) : Bool :=
  zigio2Ip6Byte0 bs == 255

def zigio2Ip6IsSiteLocal (bs : List Nat) : Bool :=
  zigio2Ip6Byte0 bs == 254 && (zigio2Ip6Byte1 bs &&& 192) == 192

/-- `zigio2_ip6_scope` (`zigio2.x:469-474`): link-local 2, site-local 5,
multicast low nibble, otherwise 0. -/
def zigio2Ip6Scope (bs : List Nat) : Nat :=
  if zigio2Ip6IsLinkLocal bs then 2
  else if zigio2Ip6IsSiteLocal bs then 5
  else if zigio2Ip6IsMulticast bs then zigio2Ip6Byte1 bs &&& 15
  else 0

theorem zigio2Ip6Scope_link_local (bs : List Nat)
    (h : zigio2Ip6IsLinkLocal bs = true) : zigio2Ip6Scope bs = 2 := by
  simp [zigio2Ip6Scope, h]

theorem zigio2Ip6Scope_site_local (bs : List Nat)
    (h : zigio2Ip6IsSiteLocal bs = true) : zigio2Ip6Scope bs = 5 := by
  have hb0 : zigio2Ip6Byte0 bs = 254 := by
    unfold zigio2Ip6IsSiteLocal at h
    simp [zigio2Ip6Byte0] at h
    exact h.1
  have hb1 : (zigio2Ip6Byte1 bs &&& 192) = 192 := by
    unfold zigio2Ip6IsSiteLocal at h
    simp [zigio2Ip6Byte0] at h
    exact h.2
  have hlink : zigio2Ip6IsLinkLocal bs = false := by
    unfold zigio2Ip6IsLinkLocal
    simp [hb0, hb1]
  simp [zigio2Ip6Scope, hlink, h]

theorem zigio2Ip6Scope_multicast (bs : List Nat)
    (h : zigio2Ip6IsMulticast bs = true) :
    zigio2Ip6Scope bs = (zigio2Ip6Byte1 bs &&& 15) := by
  have hb0 : zigio2Ip6Byte0 bs = 255 := by
    unfold zigio2Ip6IsMulticast at h
    simpa [zigio2Ip6Byte0] using h
  have hlink : zigio2Ip6IsLinkLocal bs = false := by
    unfold zigio2Ip6IsLinkLocal
    simp [hb0]
  have hsite : zigio2Ip6IsSiteLocal bs = false := by
    unfold zigio2Ip6IsSiteLocal
    simp [hb0]
  simp [zigio2Ip6Scope, hlink, hsite, h]

theorem zigio2Ip6Scope_unclassified (bs : List Nat)
    (h0 : zigio2Ip6Byte0 bs ≠ 254) (h1 : zigio2Ip6Byte0 bs ≠ 255) :
    zigio2Ip6Scope bs = 0 := by
  have hlink : zigio2Ip6IsLinkLocal bs = false := by
    unfold zigio2Ip6IsLinkLocal
    have hne : (zigio2Ip6Byte0 bs == 254) = false := by
      simp [h0]
    simp [hne]
  have hsite : zigio2Ip6IsSiteLocal bs = false := by
    unfold zigio2Ip6IsSiteLocal
    have hne : (zigio2Ip6Byte0 bs == 254) = false := by
      simp [h0]
    simp [hne]
  have hmulti : zigio2Ip6IsMulticast bs = false := by
    unfold zigio2Ip6IsMulticast
    simp [h1]
  simp [zigio2Ip6Scope, hlink, hsite, hmulti]

theorem zigio2Ip6Scope_examples :
    zigio2Ip6Scope [254, 128, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1] = 2 ∧
    zigio2Ip6Scope [254, 192, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1] = 5 ∧
    zigio2Ip6Scope [255, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1] = 2 ∧
    zigio2Ip6Scope [32, 1, 13, 184, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1] = 0 := by
  decide

def zigio2BytesEql : List Nat → List Nat → Bool
  | [], [] => true
  | a :: as, b :: bs => if a == b then zigio2BytesEql as bs else false
  | _, _ => false

theorem zigio2BytesEql_refl (xs : List Nat) :
    zigio2BytesEql xs xs = true := by
  induction xs with
  | nil => rfl
  | cons x xs ih => simp [zigio2BytesEql, ih]

def zigio2Ip6Eql (a b : Zigio2Ip6Address) : Bool :=
  zigio2BytesEql (a.bytes.take 16) (b.bytes.take 16) && a.port == b.port

theorem zigio2Ip6Eql_refl (a : Zigio2Ip6Address) :
    zigio2Ip6Eql a a = true := by
  simp [zigio2Ip6Eql, zigio2BytesEql_refl]

theorem zigio2Ip6Eql_example_port_diff :
    zigio2Ip6Eql
      { bytes := [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1], port := 80, flow := 0, interfaceIndex := 0 }
      { bytes := [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1], port := 81, flow := 0, interfaceIndex := 0 } = false := by
  decide

def zigio2Ip6FromIp4Bytes (a b c d : Nat) : List Nat :=
  List.replicate 10 0 ++ [255, 255, a, b, c, d]

/-- `zigio2_ip4_from_ip6` (`zigio2.x:306-317`): requires 10 zero bytes,
then `0xff 0xff`, then the four IPv4 bytes. -/
def zigio2Ip4FromIp6 (bs : List Nat) (port : Int) : Option Zigio2Ip4Address :=
  if bs.length = 16 ∧ (bs.take 10).all (fun b => b == 0) then
    match bs.drop 10 with
    | 255 :: 255 :: rest => some { bytes := rest, port := port }
    | _ => none
  else none

theorem zigio2Ip6FromIp4Bytes_length (a b c d : Nat) :
    (zigio2Ip6FromIp4Bytes a b c d).length = 16 := by
  simp [zigio2Ip6FromIp4Bytes]

theorem zigio2Ip4FromIp6_fromIp4 (a b c d : Nat) (port : Int) :
    zigio2Ip4FromIp6 (zigio2Ip6FromIp4Bytes a b c d) port =
      some { bytes := [a, b, c, d], port := port } := by
  simp [zigio2Ip4FromIp6, zigio2Ip6FromIp4Bytes]

theorem zigio2Ip4FromIp6_rejects_prefix (bs : List Nat) (port : Int)
    (h : ¬ (bs.length = 16 ∧ (bs.take 10).all (fun b => b == 0))) :
    zigio2Ip4FromIp6 bs port = none := by
  unfold zigio2Ip4FromIp6
  rw [if_neg h]

theorem zigio2Ip4FromIp6_example_nonzero (port : Int) :
    zigio2Ip4FromIp6 (zigio2Ip6FromIp4Bytes 1 2 3 4) port =
      some { bytes := [1, 2, 3, 4], port := port } := by
  simpa using zigio2Ip4FromIp6_fromIp4 1 2 3 4 port

/-! ### Interface names, unix addresses, host names, path join (`zigio2.x:569-650, 682-725`) -/

def zigio2InterfaceNone : Nat := 0
def zigio2InterfaceIsNone (index : Nat) : Bool := index == 0
theorem zigio2InterfaceNone_is_none : zigio2InterfaceIsNone zigio2InterfaceNone = true := by decide
theorem zigio2InterfaceIsNone_nonzero (index : Nat) (h : index ≠ 0) :
    zigio2InterfaceIsNone index = false := by
  simp [zigio2InterfaceIsNone, h]

def zigio2InterfaceNameNone : List Nat := []
def zigio2InterfaceNameToSlice (name : List Nat) : List Nat := name
def zigio2InterfaceNameFromSlice (text : List Nat) : Option (List Nat) :=
  if text.length > 15 then none else some text

theorem zigio2InterfaceNameNone_toSlice :
    zigio2InterfaceNameToSlice zigio2InterfaceNameNone = [] := rfl

theorem zigio2InterfaceNameFromSlice_too_long (text : List Nat)
    (h : text.length > 15) : zigio2InterfaceNameFromSlice text = none := by
  simp [zigio2InterfaceNameFromSlice, h]

theorem zigio2InterfaceNameFromSlice_accepts (text : List Nat)
    (h : ¬ text.length > 15) :
    zigio2InterfaceNameFromSlice text = some text := by
  simp [zigio2InterfaceNameFromSlice, h]

theorem zigio2InterfaceNameFromSlice_max_len :
    zigio2InterfaceNameFromSlice (List.replicate 15 97) = some (List.replicate 15 97) := by
  simp [zigio2InterfaceNameFromSlice]

theorem zigio2InterfaceNameFromSlice_sixteen_rejected :
    zigio2InterfaceNameFromSlice (List.replicate 16 97) = none := by
  simp [zigio2InterfaceNameFromSlice]

def zigio2UnixAddressInit (path : List Nat) : Option (List Nat × Bool) :=
  if path.length = 0 ∨ path.length > 107 then none else some (path, false)

def zigio2UnixAddressIsAbstract (abstract : Bool) (path : List Nat) : Bool :=
  abstract || (match path with | [] => false | c :: _ => c == 0)

def zigio2UnixAddressMaxLen : Nat := 107

theorem zigio2UnixAddressInit_empty :
    zigio2UnixAddressInit [] = none := by decide

theorem zigio2UnixAddressInit_too_long (path : List Nat) (h : path.length > 107) :
    zigio2UnixAddressInit path = none := by
  simp [zigio2UnixAddressInit, h]

theorem zigio2UnixAddressInit_accepts (path : List Nat)
    (h0 : path.length ≠ 0) (h1 : ¬ path.length > 107) :
    zigio2UnixAddressInit path = some (path, false) := by
  simp [zigio2UnixAddressInit, h0, h1]

theorem zigio2UnixAddressInit_example :
    zigio2UnixAddressInit [47, 116, 109, 112, 47, 115] =
      some ([47, 116, 109, 112, 47, 115], false) := by decide

theorem zigio2UnixAddressIsAbstract_flag :
    zigio2UnixAddressIsAbstract true [] = true := by decide

theorem zigio2UnixAddressIsAbstract_leading_zero (c : Nat) (cs : List Nat) :
    zigio2UnixAddressIsAbstract false (0 :: c :: cs) = true := by
  simp [zigio2UnixAddressIsAbstract]

theorem zigio2UnixAddressIsAbstract_nonempty (c : Nat) (cs : List Nat)
    (h : c ≠ 0) :
    zigio2UnixAddressIsAbstract false (c :: cs) = false := by
  simp [zigio2UnixAddressIsAbstract, h]

theorem zigio2UnixAddressIsAbstract_empty :
    zigio2UnixAddressIsAbstract false [] = false := by decide

theorem zigio2UnixAddressMaxLen_value : zigio2UnixAddressMaxLen = 107 := rfl

/-- `zigio2_host_name_validate` (`zigio2.x:599-628`): total length 1..253,
labels separated by `.`, each label 1..63 characters from `[A-Za-z0-9_-]`.
Note that `-` and `_` are accepted in any position. -/
def zigio2IsHostChar (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57) || decide (65 ≤ c ∧ c ≤ 90) ||
    decide (97 ≤ c ∧ c ≤ 122) || c == 45 || c == 95

def zigio2HostNameScan : List Nat → Nat → Bool
  | [], labelLen => labelLen > 0
  | c :: cs, labelLen =>
      if c = 46 then
        if labelLen = 0 ∨ labelLen > 63 then false
        else zigio2HostNameScan cs 0
      else if zigio2IsHostChar c then
        if labelLen + 1 > 63 then false
        else zigio2HostNameScan cs (labelLen + 1)
      else false

def zigio2HostNameValidate (text : List Nat) : Bool :=
  if text.length = 0 ∨ text.length > 253 then false
  else zigio2HostNameScan text 0

theorem zigio2HostNameValidate_empty : zigio2HostNameValidate [] = false := by decide

theorem zigio2HostNameValidate_too_long (text : List Nat) (h : text.length > 253) :
    zigio2HostNameValidate text = false := by
  simp [zigio2HostNameValidate, h]

theorem zigio2HostNameValidate_localhost : zigio2HostNameValidate [108, 111, 99, 97, 108, 104, 111, 115, 116] = true := by decide
theorem zigio2HostNameValidate_example_com : zigio2HostNameValidate [101, 120, 97, 109, 112, 108, 101, 46, 99, 111, 109] = true := by decide
theorem zigio2HostNameValidate_leading_dot : zigio2HostNameValidate [46, 97] = false := by decide
theorem zigio2HostNameValidate_trailing_dot : zigio2HostNameValidate [97, 46] = false := by decide
theorem zigio2HostNameValidate_double_dot : zigio2HostNameValidate [97, 46, 46, 98] = false := by decide
theorem zigio2HostNameValidate_label_64 :
    zigio2HostNameValidate (List.replicate 64 97) = false := by decide
theorem zigio2HostNameValidate_label_63 :
    zigio2HostNameValidate (List.replicate 63 97) = true := by decide

theorem zigio2HostNameValidate_length (text : List Nat)
    (h : zigio2HostNameValidate text = true) :
    text.length ≠ 0 ∧ text.length ≤ 253 := by
  unfold zigio2HostNameValidate at h
  by_cases hbad : text.length = 0 ∨ text.length > 253
  · rw [if_pos hbad] at h
    simp at h
  · constructor
    · omega
    · omega

theorem zigio2HostNameScan_good (cs : List Nat) (labelLen : Nat)
    (h : zigio2HostNameScan cs labelLen = true) :
    ∀ c ∈ cs, c = 46 ∨ zigio2IsHostChar c = true := by
  induction cs generalizing labelLen with
  | nil => intro c hc; simp at hc
  | cons c cs ih =>
    intro x hx
    unfold zigio2HostNameScan at h
    by_cases hc : c = 46
    · simp only [hc, if_pos] at h
      by_cases hbad : labelLen = 0 ∨ labelLen > 63
      · simp [hbad] at h
      · simp only [if_neg hbad] at h
        have hx' := ih 0 h x
        rcases List.mem_cons.mp hx with rfl | hxmem
        · left; exact hc
        · exact hx' hxmem
    · simp only [hc, if_neg] at h
      by_cases hchar : zigio2IsHostChar c = true
      · simp only [hchar, if_pos] at h
        by_cases hlong : labelLen + 1 > 63
        · simp [hlong] at h
        · simp only [if_neg hlong] at h
          have hx' := ih (labelLen + 1) h x
          rcases List.mem_cons.mp hx with rfl | hxmem
          · right; exact hchar
          · exact hx' hxmem
      · simp [hchar] at h

theorem zigio2HostNameValidate_good (text : List Nat)
    (h : zigio2HostNameValidate text = true) :
    ∀ c ∈ text, c = 46 ∨ zigio2IsHostChar c = true := by
  unfold zigio2HostNameValidate at h
  by_cases hbad : text.length = 0 ∨ text.length > 253
  · rw [if_pos hbad] at h
    simp at h
  · rw [if_neg hbad] at h
    exact zigio2HostNameScan_good text 0 h

def zigio2HostNameInit (text : List Nat) : Option (List Nat) :=
  if zigio2HostNameValidate text then some text else none

theorem zigio2HostNameInit_ok (text : List Nat)
    (h : zigio2HostNameValidate text = true) :
    zigio2HostNameInit text = some text := by
  simp [zigio2HostNameInit, h]

theorem zigio2HostNameInit_error (text : List Nat)
    (h : zigio2HostNameValidate text = false) :
    zigio2HostNameInit text = none := by
  simp [zigio2HostNameInit, h]

def zigio2HostNameExpand (text : List Nat) : List Nat :=
  if text = [] then [108, 111, 99, 97, 108, 104, 111, 115, 116] else text

theorem zigio2HostNameExpand_empty :
    zigio2HostNameExpand [] = [108, 111, 99, 97, 108, 104, 111, 115, 116] := by simp [zigio2HostNameExpand]

theorem zigio2HostNameExpand_nonempty (text : List Nat) (h : text ≠ []) :
    zigio2HostNameExpand text = text := by
  simp [zigio2HostNameExpand, h]

def zigio2PathLetter (c : Nat) : Bool :=
  (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122)

/-- Absolute/drive test shared with `zigio3_join`: leading `/` or an ASCII
letter followed by `:`. Non-letter `x:` prefixes are ordinary components. -/
def zigio2SubAbsolute (sub : List Nat) : Bool :=
  match sub with
  | [] => false
  | c :: rest =>
      if c = 47 then true
      else
        match rest with
        | c1 :: _ => if c1 = 58 then zigio2PathLetter c else false
        | [] => false

/-- `zigio2_join_path` (`zigio2.x:690-701`): an empty `sub` keeps `base`
(including `.`), empty/`.` bases disappear for a nonempty `sub`, and absolute
or drive-prefixed `sub` replaces `base`; otherwise `/` is inserted. -/
def zigio2JoinPath (base sub : List Nat) : List Nat :=
  if sub = [] then base
  else if base = [] ∨ base = [46] then sub
  else if zigio2SubAbsolute sub then sub
  else base ++ [47] ++ sub

theorem zigio2JoinPath_empty_sub (base : List Nat) :
    zigio2JoinPath base [] = base := by simp [zigio2JoinPath]

theorem zigio2JoinPath_dot_base (sub : List Nat) (h : sub ≠ []) :
    zigio2JoinPath [46] sub = sub := by simp [zigio2JoinPath, h]

theorem zigio2JoinPath_empty_base (sub : List Nat) (h : sub ≠ []) :
    zigio2JoinPath [] sub = sub := by simp [zigio2JoinPath, h]

theorem zigio2JoinPath_dot_empty_sub :
    zigio2JoinPath [46] [] = [46] := by decide

theorem zigio2JoinPath_join (base sub : List Nat)
    (h0 : base ≠ []) (h1 : base ≠ [46]) (h2 : sub ≠ [])
    (hsp : zigio2SubAbsolute sub = false) :
    zigio2JoinPath base sub = base ++ [47] ++ sub := by
  simp [zigio2JoinPath, h0, h1, h2, hsp]

theorem zigio2JoinPath_slash_is_absolute :
    zigio2JoinPath [97] [47, 98] = [47, 98] := by decide

theorem zigio2JoinPath_drive_is_absolute :
    zigio2JoinPath [97] [67, 58, 47, 98] = [67, 58, 47, 98] := by decide

theorem zigio2JoinPath_nonletter_colon_is_plain :
    zigio2JoinPath [97] [49, 58, 98] = [97, 47, 49, 58, 98] := by decide

/-! ### Reader mode conversion and writer counting (`zigio2.x:704-720`) -/

def zigio2Positional : List Nat := [112, 111, 115, 105, 116, 105, 111, 110, 97, 108]
def zigio2PositionalSimple : List Nat := [112, 111, 115, 105, 116, 105, 111, 110, 97, 108, 95, 115, 105, 109, 112, 108, 101]
def zigio2Streaming : List Nat := [115, 116, 114, 101, 97, 109, 105, 110, 103]
def zigio2StreamingSimple : List Nat := [115, 116, 114, 101, 97, 109, 105, 110, 103, 95, 115, 105, 109, 112, 108, 101]

def zigio2ReaderModeToSimple (mode : List Nat) : List Nat :=
  if mode = zigio2Positional ∨ mode = zigio2PositionalSimple then zigio2PositionalSimple
  else if mode = zigio2Streaming ∨ mode = zigio2StreamingSimple then zigio2StreamingSimple
  else mode

def zigio2ReaderModeToStreaming (mode : List Nat) : List Nat :=
  if mode = zigio2Positional ∨ mode = zigio2Streaming then zigio2Streaming
  else if mode = zigio2PositionalSimple ∨ mode = zigio2StreamingSimple then
    zigio2StreamingSimple
  else mode

theorem zigio2ReaderModeToSimple_positional :
    zigio2ReaderModeToSimple zigio2Positional = zigio2PositionalSimple := by decide

theorem zigio2ReaderModeToSimple_positional_simple :
    zigio2ReaderModeToSimple zigio2PositionalSimple = zigio2PositionalSimple := by decide

theorem zigio2ReaderModeToSimple_streaming :
    zigio2ReaderModeToSimple zigio2Streaming = zigio2StreamingSimple := by decide

theorem zigio2ReaderModeToSimple_streaming_simple :
    zigio2ReaderModeToSimple zigio2StreamingSimple = zigio2StreamingSimple := by decide

theorem zigio2ReaderModeToSimple_unknown (mode : List Nat)
    (h : mode ≠ zigio2Positional) (h2 : mode ≠ zigio2PositionalSimple)
    (h3 : mode ≠ zigio2Streaming) (h4 : mode ≠ zigio2StreamingSimple) :
    zigio2ReaderModeToSimple mode = mode := by
  simp [zigio2ReaderModeToSimple, h, h2, h3, h4]

theorem zigio2ReaderModeToSimple_idempotent (mode : List Nat) :
    zigio2ReaderModeToSimple (zigio2ReaderModeToSimple mode) =
      zigio2ReaderModeToSimple mode := by
  unfold zigio2ReaderModeToSimple
  by_cases h1 : mode = zigio2Positional ∨ mode = zigio2PositionalSimple
  · rw [if_pos h1]; decide
  · rw [if_neg h1]
    by_cases h2 : mode = zigio2Streaming ∨ mode = zigio2StreamingSimple
    · rw [if_pos h2]; decide
    · rw [if_neg h2]
      have hn1 : ¬ (mode = zigio2Positional ∨ mode = zigio2PositionalSimple) := h1
      have hn2 : ¬ (mode = zigio2Streaming ∨ mode = zigio2StreamingSimple) := h2
      simp [hn1, hn2]

theorem zigio2ReaderModeToStreaming_positional :
    zigio2ReaderModeToStreaming zigio2Positional = zigio2Streaming := by decide

theorem zigio2ReaderModeToStreaming_positional_simple :
    zigio2ReaderModeToStreaming zigio2PositionalSimple = zigio2StreamingSimple := by decide

theorem zigio2ReaderModeToStreaming_streaming :
    zigio2ReaderModeToStreaming zigio2Streaming = zigio2Streaming := by decide

theorem zigio2ReaderModeToStreaming_streaming_simple :
    zigio2ReaderModeToStreaming zigio2StreamingSimple = zigio2StreamingSimple := by decide

theorem zigio2ReaderModeToStreaming_idempotent (mode : List Nat) :
    zigio2ReaderModeToStreaming (zigio2ReaderModeToStreaming mode) =
      zigio2ReaderModeToStreaming mode := by
  unfold zigio2ReaderModeToStreaming
  by_cases h1 : mode = zigio2Positional ∨ mode = zigio2Streaming
  · rw [if_pos h1]; decide
  · rw [if_neg h1]
    by_cases h2 : mode = zigio2PositionalSimple ∨ mode = zigio2StreamingSimple
    · rw [if_pos h2]; decide
    · rw [if_neg h2]; simp [h1, h2]

structure Zigio2FileWriter where
  handle : Int
  mode : List Nat
  position : Nat
deriving DecidableEq, Repr

def zigio2WriterInit (handle : Int) (mode : List Nat) : Zigio2FileWriter :=
  { handle := handle, mode := mode, position := 0 }

def zigio2WriterWrite (w : Zigio2FileWriter) (text : List Nat) : Nat :=
  if w.handle < 0 then 0
  else if text.length = 0 then 0
  else text.length

theorem zigio2WriterInit_position (handle : Int) (mode : List Nat) :
    (zigio2WriterInit handle mode).position = 0 := rfl

theorem zigio2WriterWrite_bad_handle (w : Zigio2FileWriter) (text : List Nat)
    (h : w.handle < 0) : zigio2WriterWrite w text = 0 := by
  simp [zigio2WriterWrite, h]

theorem zigio2WriterWrite_empty (w : Zigio2FileWriter) (hhandle : ¬ w.handle < 0) :
    zigio2WriterWrite w [] = 0 := by
  simp [zigio2WriterWrite, hhandle]

theorem zigio2WriterWrite_nonempty (w : Zigio2FileWriter) (c : Nat) (cs : List Nat)
    (h : ¬ w.handle < 0) :
    zigio2WriterWrite w (c :: cs) = (c :: cs).length := by
  simp [zigio2WriterWrite, h]

/-! ### Allocating writer capacity growth (`zigio2.x:726-766`) -/

structure Zigio2WriterAllocating where
  data : List Nat
  length : Nat
deriving DecidableEq, Repr

def zigio2AllocatingInitOwned (data : List Nat) : Zigio2WriterAllocating :=
  { data := data, length := data.length }

/-- `bytes.new(64)` has length zero (its argument is reserved capacity only),
so the initial writer's modeled data and length are both empty/zero. -/
def zigio2AllocatingInitEmpty : Zigio2WriterAllocating :=
  { data := [], length := 0 }

def zigio2AllocatingGrow (data : List Nat) (length capacity : Nat) :
    Zigio2WriterAllocating :=
  if capacity ≤ data.length then
    { data := data, length := length }
  else
    let copyLen := min length data.length
    { data := data.take copyLen ++ List.replicate (capacity - copyLen) 0,
      length := length }

theorem zigio2AllocatingGrow_noop (data : List Nat) (length capacity : Nat)
    (h : capacity ≤ data.length) :
    zigio2AllocatingGrow data length capacity = { data := data, length := length } := by
  simp [zigio2AllocatingGrow, h]

theorem zigio2AllocatingGrow_realloc (data : List Nat) (length capacity : Nat)
    (h : ¬ capacity ≤ data.length) :
    zigio2AllocatingGrow data length capacity =
      { data := data.take (min length data.length) ++
          List.replicate (capacity - min length data.length) 0,
        length := length } := by
  simp [zigio2AllocatingGrow, h]

theorem zigio2AllocatingGrow_length_field (data : List Nat) (length capacity : Nat) :
    (zigio2AllocatingGrow data length capacity).length = length := by
  unfold zigio2AllocatingGrow
  by_cases h : capacity ≤ data.length <;> simp [h]

/-- In the reallocation branch, existing bytes are copied and the new buffer
is padded with zero bytes until its length equals the requested capacity. -/
theorem zigio2AllocatingGrow_realloc_data_length (data : List Nat)
    (length capacity : Nat) (h : ¬ capacity ≤ data.length) :
    (zigio2AllocatingGrow data length capacity).data.length = capacity := by
  unfold zigio2AllocatingGrow
  rw [if_neg h]
  simp only [List.length_append, List.length_take, List.length_replicate]
  have hcopy_le : min length data.length ≤ data.length := Nat.min_le_right _ _
  rw [Nat.min_eq_left hcopy_le]
  have hle : min length data.length ≤ capacity := by omega
  omega

theorem zigio2AllocatingGrow_data_length_ge_capacity (data : List Nat)
    (length capacity : Nat) :
    capacity ≤ (zigio2AllocatingGrow data length capacity).data.length := by
  unfold zigio2AllocatingGrow
  by_cases h : capacity ≤ data.length
  · rw [if_pos h]
    exact h
  · rw [if_neg h]
    dsimp only
    simp only [List.length_append, List.length_take, List.length_replicate]
    have hcopy_le : min length data.length ≤ data.length := Nat.min_le_right _ _
    rw [Nat.min_eq_left hcopy_le]
    have hle : min length data.length ≤ capacity := by omega
    omega

def zigio2AllocatingEnsureTotalCapacity (w : Zigio2WriterAllocating)
    (capacity : Nat) : Zigio2WriterAllocating :=
  if capacity ≤ w.data.length then w
  else zigio2AllocatingGrow w.data w.length capacity

theorem zigio2AllocatingEnsureTotalCapacity_noop (w : Zigio2WriterAllocating)
    (capacity : Nat) (h : capacity ≤ w.data.length) :
    zigio2AllocatingEnsureTotalCapacity w capacity = w := by
  simp [zigio2AllocatingEnsureTotalCapacity, h]

/-- `ensure_total_capacity` guarantees the allocated byte length reaches at
least the requested capacity. -/
theorem zigio2AllocatingEnsureTotalCapacity_data_length_ge
    (w : Zigio2WriterAllocating) (capacity : Nat) :
    capacity ≤ (zigio2AllocatingEnsureTotalCapacity w capacity).data.length := by
  unfold zigio2AllocatingEnsureTotalCapacity
  by_cases h : capacity ≤ w.data.length
  · rw [if_pos h]
    exact h
  · rw [if_neg h]
    exact zigio2AllocatingGrow_data_length_ge_capacity w.data w.length capacity

theorem zigio2AllocatingEnsureTotalCapacity_length (w : Zigio2WriterAllocating)
    (capacity : Nat) :
    (zigio2AllocatingEnsureTotalCapacity w capacity).length = w.length := by
  unfold zigio2AllocatingEnsureTotalCapacity
  by_cases h : capacity ≤ w.data.length
  · rw [if_pos h]
  · rw [if_neg h]
    exact zigio2AllocatingGrow_length_field w.data w.length capacity

def zigio2AllocatingEnsureUnusedCapacity (w : Zigio2WriterAllocating)
    (additional : Nat) : Zigio2WriterAllocating :=
  if additional = 0 then w
  else zigio2AllocatingEnsureTotalCapacity w (w.length + additional)

theorem zigio2AllocatingEnsureUnusedCapacity_zero (w : Zigio2WriterAllocating) :
    zigio2AllocatingEnsureUnusedCapacity w 0 = w := by
  simp [zigio2AllocatingEnsureUnusedCapacity]

theorem zigio2AllocatingEnsureUnusedCapacity_data_length_ge
    (w : Zigio2WriterAllocating) (additional : Nat) (hpos : 0 < additional) :
    w.length + additional ≤
      (zigio2AllocatingEnsureUnusedCapacity w additional).data.length := by
  unfold zigio2AllocatingEnsureUnusedCapacity
  have hne : additional ≠ 0 := by omega
  rw [if_neg hne]
  exact zigio2AllocatingEnsureTotalCapacity_data_length_ge w (w.length + additional)

theorem zigio2AllocatingEnsureUnusedCapacity_length (w : Zigio2WriterAllocating)
    (additional : Nat) :
    (zigio2AllocatingEnsureUnusedCapacity w additional).length = w.length := by
  unfold zigio2AllocatingEnsureUnusedCapacity
  by_cases h : additional = 0
  · simp [h]
  · rw [if_neg h]
    exact zigio2AllocatingEnsureTotalCapacity_length w (w.length + additional)

def zigio2AllocatingToOwnedSlice (w : Zigio2WriterAllocating) : List Nat :=
  w.data.take w.length

theorem zigio2AllocatingToOwnedSlice_length (w : Zigio2WriterAllocating) :
    (zigio2AllocatingToOwnedSlice w).length = min w.length w.data.length := by
  unfold zigio2AllocatingToOwnedSlice
  rw [List.length_take]

theorem zigio2AllocatingToOwnedSlice_owned (data : List Nat) :
    zigio2AllocatingToOwnedSlice (zigio2AllocatingInitOwned data) = data := by
  simp [zigio2AllocatingToOwnedSlice, zigio2AllocatingInitOwned]

theorem zigio2AllocatingToOwnedSlice_empty :
    zigio2AllocatingToOwnedSlice zigio2AllocatingInitEmpty = [] := by decide

theorem zigio2AllocatingToOwnedSlice_sentinel (w : Zigio2WriterAllocating)
    (sentinel : Nat) :
    w.data.take w.length = zigio2AllocatingToOwnedSlice w := rfl

def zigio2AllocatingDeinit (w : Zigio2WriterAllocating) : Zigio2WriterAllocating :=
  { w with data := [] }

theorem zigio2AllocatingDeinit_data (w : Zigio2WriterAllocating) :
    (zigio2AllocatingDeinit w).data = [] := rfl

theorem zigio2AllocatingDeinit_length (w : Zigio2WriterAllocating) :
    (zigio2AllocatingDeinit w).length = w.length := rfl

/-! ### MultiReader accounting (`zigio2.x:768-799, 868-878`) -/

def zigio2SumLengths : List (List Nat) → Nat
  | [] => 0
  | c :: cs => c.length + zigio2SumLengths cs

theorem zigio2SumLengths_eq_flatten_length (chunks : List (List Nat)) :
    chunks.flatten.length = zigio2SumLengths chunks := by
  induction chunks with
  | nil => simp [zigio2SumLengths]
  | cons c cs ih => simp [zigio2SumLengths, ih]

/-- `zigio2_multi_reader_fill` (`zigio2.x:771-785`): returns zero at/past the
end, otherwise the remaining suffix byte count minus `offset`, clamped at zero
(Nat subtraction) so the result is never negative. -/
def zigio2MultiReaderFill (chunks : List (List Nat)) (index offset : Nat) : Int :=
  Int.ofNat (zigio2SumLengths (chunks.drop index) - offset)

theorem zigio2MultiReaderFill_init (chunks : List (List Nat)) :
    zigio2MultiReaderFill chunks 0 0 = Int.ofNat (zigio2SumLengths chunks) := by
  simp [zigio2MultiReaderFill]

theorem zigio2MultiReaderFill_at_end (chunks : List (List Nat)) (offset : Nat) :
    zigio2MultiReaderFill chunks chunks.length offset = 0 := by
  unfold zigio2MultiReaderFill
  have hdrop : chunks.drop chunks.length = [] := List.drop_eq_nil_of_le (Nat.le_refl _)
  rw [hdrop]
  simp [zigio2SumLengths]

theorem zigio2MultiReaderFill_at_end_nonnegative (chunks : List (List Nat))
    (offset : Nat) :
    0 ≤ zigio2MultiReaderFill chunks chunks.length offset := by
  rw [zigio2MultiReaderFill_at_end]
  simp

theorem zigio2MultiReaderFill_nonnegative (chunks : List (List Nat))
    (index offset : Nat) :
    0 ≤ zigio2MultiReaderFill chunks index offset := by
  unfold zigio2MultiReaderFill
  exact Int.natCast_nonneg _

/-- Error check mirroring `zigio2_multi_reader_check_any_error`
(`zigio2.x:871-878`). -/
def zigio2MultiReaderCheckAnyError (chunks : List (List Nat)) (index offset : Int) : Bool :=
  if index < 0 ∨ index > Int.ofNat chunks.length then true
  else if offset < 0 then true
  else if index < Int.ofNat chunks.length then
    match chunks.drop index.toNat with
    | c :: _ => if offset > Int.ofNat c.length then true else false
    | [] => false
  else if offset = 0 then false else true

theorem zigio2MultiReaderCheckAnyError_negative_index (chunks : List (List Nat))
    (index offset : Int) (h : index < 0) :
    zigio2MultiReaderCheckAnyError chunks index offset = true := by
  unfold zigio2MultiReaderCheckAnyError
  rw [if_pos (Or.inl h)]

theorem zigio2MultiReaderCheckAnyError_index_too_large (chunks : List (List Nat))
    (index offset : Int) (h : index > Int.ofNat chunks.length) :
    zigio2MultiReaderCheckAnyError chunks index offset = true := by
  unfold zigio2MultiReaderCheckAnyError
  rw [if_pos (Or.inr h)]

theorem zigio2MultiReaderCheckAnyError_negative_offset (chunks : List (List Nat))
    (index offset : Int)
    (hi0 : ¬ index < 0) (hi1 : ¬ index > Int.ofNat chunks.length)
    (hoff : offset < 0) :
    zigio2MultiReaderCheckAnyError chunks index offset = true := by
  unfold zigio2MultiReaderCheckAnyError
  have hfirst : ¬ (index < 0 ∨ index > Int.ofNat chunks.length) := by
    intro h; rcases h with h | h; exact hi0 h; exact hi1 h
  rw [if_neg hfirst, if_pos hoff]

theorem zigio2MultiReaderCheckAnyError_offset_past_chunk
    (chunks : List (List Nat)) (index offset : Int) (c : List Nat)
    (cs : List (List Nat))
    (hdrop : chunks.drop index.toNat = c :: cs)
    (hi0 : ¬ index < 0) (hi1 : ¬ index > Int.ofNat chunks.length)
    (hoff0 : ¬ offset < 0) (hlt : index < Int.ofNat chunks.length)
    (hgt : offset > Int.ofNat c.length) :
    zigio2MultiReaderCheckAnyError chunks index offset = true := by
  unfold zigio2MultiReaderCheckAnyError
  have hfirst : ¬ (index < 0 ∨ index > Int.ofNat chunks.length) := by
    intro h; rcases h with h | h; exact hi0 h; exact hi1 h
  rw [if_neg hfirst, if_neg hoff0, if_pos hlt, hdrop]
  dsimp only
  rw [if_pos hgt]

theorem zigio2MultiReaderCheckAnyError_within_chunk
    (chunks : List (List Nat)) (index offset : Int) (c : List Nat)
    (cs : List (List Nat))
    (hdrop : chunks.drop index.toNat = c :: cs)
    (hi0 : ¬ index < 0) (hi1 : ¬ index > Int.ofNat chunks.length)
    (hoff0 : ¬ offset < 0) (hlt : index < Int.ofNat chunks.length)
    (hle : ¬ offset > Int.ofNat c.length) :
    zigio2MultiReaderCheckAnyError chunks index offset = false := by
  unfold zigio2MultiReaderCheckAnyError
  have hfirst : ¬ (index < 0 ∨ index > Int.ofNat chunks.length) := by
    intro h; rcases h with h | h; exact hi0 h; exact hi1 h
  rw [if_neg hfirst, if_neg hoff0, if_pos hlt, hdrop]
  dsimp only
  rw [if_neg hle]

theorem zigio2MultiReaderCheckAnyError_end_positive_offset
    (chunks : List (List Nat)) (offset : Nat) (hpos : 0 < offset) :
    zigio2MultiReaderCheckAnyError chunks (Int.ofNat chunks.length)
      (Int.ofNat offset) = true := by
  unfold zigio2MultiReaderCheckAnyError
  have h1 : ¬ (Int.ofNat chunks.length < 0 ∨
      Int.ofNat chunks.length > Int.ofNat chunks.length) := by simp
  have h2 : ¬ (Int.ofNat offset < 0) := by simp
  have h3 : ¬ (Int.ofNat chunks.length < Int.ofNat chunks.length) := by simp
  have h4 : ¬ (Int.ofNat offset = 0) := by
    intro hzero
    have hz : offset = 0 := Int.ofNat.inj hzero
    omega
  rw [if_neg h1, if_neg h2, if_neg h3, if_neg h4]

theorem zigio2MultiReaderCheckAnyError_end_zero_offset
    (chunks : List (List Nat)) :
    zigio2MultiReaderCheckAnyError chunks (Int.ofNat chunks.length) 0 = false := by
  unfold zigio2MultiReaderCheckAnyError
  have h1 : ¬ (Int.ofNat chunks.length < 0 ∨
      Int.ofNat chunks.length > Int.ofNat chunks.length) := by simp
  have h2 : ¬ ((0 : Int) < 0) := by decide
  have h3 : ¬ (Int.ofNat chunks.length < Int.ofNat chunks.length) := by simp
  rw [if_neg h1, if_neg h2, if_neg h3]
  simp

/-- Fixed end-state consistency: at `index == chunks.length`, fill returns 0
for every offset and `check_any_error` is true exactly for nonzero offsets. -/
theorem zigio2MultiReader_end_consistent (chunks : List (List Nat))
    (offset : Nat) (hpos : 0 < offset) :
    zigio2MultiReaderFill chunks chunks.length offset = 0 ∧
      zigio2MultiReaderCheckAnyError chunks (Int.ofNat chunks.length)
        (Int.ofNat offset) = true := by
  constructor
  · exact zigio2MultiReaderFill_at_end chunks offset
  · exact zigio2MultiReaderCheckAnyError_end_positive_offset chunks offset hpos

theorem zigio2MultiReader_end_zero_consistent (chunks : List (List Nat)) :
    zigio2MultiReaderFill chunks chunks.length 0 = 0 ∧
      zigio2MultiReaderCheckAnyError chunks (Int.ofNat chunks.length) 0 = false := by
  constructor
  · exact zigio2MultiReaderFill_at_end chunks 0
  · exact zigio2MultiReaderCheckAnyError_end_zero_offset chunks

def zigio2MultiReaderToOwnedSlice (chunks : List (List Nat))
    (index offset : Nat) : List Nat :=
  match chunks.drop index with
  | [] => []
  | c :: cs => c.drop offset ++ cs.flatten

theorem zigio2MultiReaderToOwnedSlice_init (chunks : List (List Nat)) :
    zigio2MultiReaderToOwnedSlice chunks 0 0 = chunks.flatten := by
  cases chunks with
  | nil => rfl
  | cons c cs => simp [zigio2MultiReaderToOwnedSlice]

theorem zigio2MultiReaderToOwnedSlice_at_end (chunks : List (List Nat))
    (offset : Nat) :
    zigio2MultiReaderToOwnedSlice chunks chunks.length offset = [] := by
  unfold zigio2MultiReaderToOwnedSlice
  have hdrop : chunks.drop chunks.length = [] :=
    List.drop_eq_nil_of_le (Nat.le_refl chunks.length)
  rw [hdrop]

theorem zigio2MultiReaderToOwnedSlice_length (chunks : List (List Nat))
    (index offset : Nat) (c : List Nat) (cs : List (List Nat))
    (hdrop : chunks.drop index = c :: cs) (hoff : offset ≤ c.length) :
    (zigio2MultiReaderToOwnedSlice chunks index offset).length =
      zigio2SumLengths (chunks.drop index) - offset := by
  unfold zigio2MultiReaderToOwnedSlice
  rw [hdrop]
  simp only [List.length_append, List.length_drop]
  rw [zigio2SumLengths_eq_flatten_length]
  simp [zigio2SumLengths]
  omega

theorem zigio2MultiReaderToOwnedSlice_example :
    zigio2MultiReaderToOwnedSlice [[1, 2], [3, 4]] 0 1 = [2, 3, 4] := by decide

/-! ### Control-message alignment and helpers (`zigio2.x:803-820`, `zigio3.x:810-819`) -/

/-- `zigio2_cmsg_align` (`zigio2.x:809`): `(length + 7) & -8`, modeled on
nonnegative lengths as rounding up to a multiple of 8. -/
def zigio2CmsgAlign (length : Nat) : Nat := ((length + 7) / 8) * 8

def zigio2CmsgLen (length : Nat) : Nat := 16 + length
def zigio2CmsgSpace (length : Nat) : Nat := zigio2CmsgAlign (zigio2CmsgLen length)

/-- `zigio3_cmsg_align` (`zigio3.x:812-816`): remainder-based rounding. -/
def zigio3CmsgAlign (length : Nat) : Nat :=
  let rem := length % 8
  if rem = 0 then length else length + (8 - rem)

def zigio3CmsgLen (dataLen : Nat) : Nat := dataLen + 16
def zigio3CmsgSpace (dataLen : Nat) : Nat := 16 + zigio3CmsgAlign dataLen

def zigio3CmsgData (ignored : Nat) : Nat := zigio3CmsgAlign 16

theorem zigio2CmsgAlign_eq_zigio3 (length : Nat) :
    zigio2CmsgAlign length = zigio3CmsgAlign length := by
  unfold zigio2CmsgAlign zigio3CmsgAlign
  have hmod := Nat.mod_lt length (by decide : 0 < 8)
  by_cases h : length % 8 = 0
  · rw [if_pos h]
    have hd := Nat.div_add_mod length 8
    omega
  · rw [if_neg h]
    omega

theorem zigio2CmsgAlign_ge (length : Nat) : length ≤ zigio2CmsgAlign length := by
  unfold zigio2CmsgAlign
  have hmod := Nat.mod_lt length (by decide : 0 < 8)
  omega

theorem zigio2CmsgAlign_mod_eight (length : Nat) :
    zigio2CmsgAlign length % 8 = 0 := by
  unfold zigio2CmsgAlign
  have hmod := Nat.mod_lt length (by decide : 0 < 8)
  omega

theorem zigio3CmsgAlign_eq_self_of_mod (n : Nat) (h : n % 8 = 0) :
    zigio3CmsgAlign n = n := by
  unfold zigio3CmsgAlign
  simp [h]

theorem zigio2CmsgAlign_idempotent (length : Nat) :
    zigio2CmsgAlign (zigio2CmsgAlign length) = zigio2CmsgAlign length := by
  have hmod3 : zigio3CmsgAlign length % 8 = 0 := by
    rw [← zigio2CmsgAlign_eq_zigio3]
    exact zigio2CmsgAlign_mod_eight length
  rw [show zigio2CmsgAlign (zigio2CmsgAlign length) =
      zigio3CmsgAlign (zigio2CmsgAlign length) from zigio2CmsgAlign_eq_zigio3 _]
  rw [show zigio2CmsgAlign length = zigio3CmsgAlign length from
      zigio2CmsgAlign_eq_zigio3 length]
  exact zigio3CmsgAlign_eq_self_of_mod _ hmod3

theorem zigio2CmsgAlign_shift16 (length : Nat) :
    zigio2CmsgAlign (16 + length) = 16 + zigio2CmsgAlign length := by
  unfold zigio2CmsgAlign
  have hmod := Nat.mod_lt length (by decide : 0 < 8)
  omega

theorem zigio2CmsgSpace_eq_zigio3 (length : Nat) :
    zigio2CmsgSpace length = zigio3CmsgSpace length := by
  unfold zigio2CmsgSpace zigio2CmsgLen zigio3CmsgSpace
  rw [zigio2CmsgAlign_shift16, zigio2CmsgAlign_eq_zigio3]

theorem zigio2CmsgSpace_length (length : Nat) :
    length + 16 ≤ zigio2CmsgSpace length := by
  unfold zigio2CmsgSpace zigio2CmsgLen
  have h := zigio2CmsgAlign_ge (16 + length)
  omega

theorem zigio2CmsgSpace_mod_eight (length : Nat) :
    zigio2CmsgSpace length % 8 = 0 := by
  unfold zigio2CmsgSpace zigio2CmsgLen
  exact zigio2CmsgAlign_mod_eight (16 + length)

theorem zigio2CmsgLen_example : zigio2CmsgLen 5 = 21 := by decide
theorem zigio2CmsgSpace_example : zigio2CmsgSpace 5 = 24 := by decide
theorem zigio3CmsgSpace_example : zigio3CmsgSpace 5 = 24 := by decide
theorem zigio3CmsgData_value : zigio3CmsgData 999 = 16 := by decide
theorem zigio3CmsgLen_example : zigio3CmsgLen 5 = 21 := by decide

def zigio2CmsgData (space : List Nat) : List Nat :=
  if space.length ≤ 16 then [] else space.drop 16

theorem zigio2CmsgData_short (space : List Nat) (h : space.length ≤ 16) :
    zigio2CmsgData space = [] := by
  simp [zigio2CmsgData, h]

theorem zigio2CmsgData_long (space : List Nat) (h : ¬ space.length ≤ 16) :
    zigio2CmsgData space = space.drop 16 := by
  simp [zigio2CmsgData, h]

theorem zigio2CmsgData_length_le (space : List Nat) :
    (zigio2CmsgData space).length ≤ space.length := by
  unfold zigio2CmsgData
  by_cases h : space.length ≤ 16
  · simp [h]
  · rw [if_neg h]
    exact Nat.le_trans (by rw [List.length_drop]; exact Nat.sub_le _ _) (Nat.le_refl _)

def zigio2CmsgIteratorNext (index count : Int) : Int :=
  if index + 1 ≥ count then -1 else index + 1

theorem zigio2CmsgIteratorNext_not_last (index count : Int)
    (h : ¬ index + 1 ≥ count) :
    zigio2CmsgIteratorNext index count = index + 1 := by
  simp [zigio2CmsgIteratorNext, h]

theorem zigio2CmsgIteratorNext_last (index count : Int)
    (h : index + 1 ≥ count) :
    zigio2CmsgIteratorNext index count = -1 := by
  simp [zigio2CmsgIteratorNext, h]

theorem zigio2CmsgIteratorNext_example :
    zigio2CmsgIteratorNext 0 1 = -1 ∧
    zigio2CmsgIteratorNext 0 2 = 1 ∧
    zigio2CmsgIteratorNext 3 2 = -1 := by decide

/-! ### Progress nodes and discarding writer (`zigio2.x:822-848, 890-920`) -/

structure Zigio2ProgressNode where
  index : Nat
  done : Bool
  ipcFile : Int
  ipcIndex : Int
  hasIpcIndex : Bool
deriving DecidableEq, Repr

def zigio2ProgressNodeSetIpcFile (node : Zigio2ProgressNode) (file : Int) :
    Zigio2ProgressNode :=
  { node with ipcFile := file }

def zigio2ProgressNodeSetIpcIndex (node : Zigio2ProgressNode) (index : Int) :
    Zigio2ProgressNode :=
  { node with ipcIndex := index, hasIpcIndex := true }

def zigio2ProgressNodeTakeIpcIndex (node : Zigio2ProgressNode) : Int :=
  if node.hasIpcIndex then node.ipcIndex else -1

def zigio2ProgressNodeClear (node : Zigio2ProgressNode) : Zigio2ProgressNode :=
  { node with done := true, hasIpcIndex := false }

theorem zigio2ProgressNodeSetIpcFile_fields (node : Zigio2ProgressNode) (file : Int) :
    (zigio2ProgressNodeSetIpcFile node file).ipcFile = file ∧
    (zigio2ProgressNodeSetIpcFile node file).index = node.index ∧
    (zigio2ProgressNodeSetIpcFile node file).ipcIndex = node.ipcIndex ∧
    (zigio2ProgressNodeSetIpcFile node file).done = node.done := by
  simp [zigio2ProgressNodeSetIpcFile]

theorem zigio2ProgressNodeSetIpcIndex_take (node : Zigio2ProgressNode) (index : Int) :
    zigio2ProgressNodeTakeIpcIndex (zigio2ProgressNodeSetIpcIndex node index) = index := by
  simp [zigio2ProgressNodeTakeIpcIndex, zigio2ProgressNodeSetIpcIndex]

theorem zigio2ProgressNodeSetIpcIndex_fields (node : Zigio2ProgressNode) (index : Int) :
    (zigio2ProgressNodeSetIpcIndex node index).hasIpcIndex = true ∧
    (zigio2ProgressNodeSetIpcIndex node index).ipcIndex = index ∧
    (zigio2ProgressNodeSetIpcIndex node index).ipcFile = node.ipcFile := by
  simp [zigio2ProgressNodeSetIpcIndex]

theorem zigio2ProgressNodeTake_not_set (node : Zigio2ProgressNode)
    (h : node.hasIpcIndex = false) :
    zigio2ProgressNodeTakeIpcIndex node = -1 := by
  simp [zigio2ProgressNodeTakeIpcIndex, h]

theorem zigio2ProgressNodeClear_take (node : Zigio2ProgressNode) :
    zigio2ProgressNodeTakeIpcIndex (zigio2ProgressNodeClear node) = -1 := by
  simp [zigio2ProgressNodeTakeIpcIndex, zigio2ProgressNodeClear]

theorem zigio2ProgressNodeClear_fields (node : Zigio2ProgressNode) :
    (zigio2ProgressNodeClear node).done = true ∧
    (zigio2ProgressNodeClear node).hasIpcIndex = false ∧
    (zigio2ProgressNodeClear node).index = node.index ∧
    (zigio2ProgressNodeClear node).ipcFile = node.ipcFile := by
  simp [zigio2ProgressNodeClear]

theorem zigio2ProgressNodeClear_idempotent (node : Zigio2ProgressNode) :
    zigio2ProgressNodeClear (zigio2ProgressNodeClear node) =
      zigio2ProgressNodeClear node := by
  cases node
  simp [zigio2ProgressNodeClear]

structure Zigio2Discarding where
  count : Nat
deriving DecidableEq, Repr

def zigio2DiscardingInit : Zigio2Discarding := { count := 0 }

def zigio2DiscardingDrain (d : Zigio2Discarding) (data : List Nat) :
    Nat × Zigio2Discarding :=
  (data.length, { count := d.count + data.length })

def zigio2DiscardingSendFile (d : Zigio2Discarding) (size : Int) :
    Nat × Zigio2Discarding :=
  if size < 0 then (0, d)
  else (size.toNat, { count := d.count + size.toNat })

theorem zigio2DiscardingInit_count : zigio2DiscardingInit.count = 0 := rfl

theorem zigio2DiscardingDrain_count (d : Zigio2Discarding) (data : List Nat) :
    (zigio2DiscardingDrain d data).2.count = d.count + data.length ∧
      (zigio2DiscardingDrain d data).1 = data.length := by
  simp [zigio2DiscardingDrain]

theorem zigio2DiscardingDrain_additive (d : Zigio2Discarding)
    (a b : List Nat) :
    (zigio2DiscardingDrain (zigio2DiscardingDrain d a).2 b).2.count =
      d.count + a.length + b.length := by
  simp [zigio2DiscardingDrain, Nat.add_assoc]

theorem zigio2DiscardingSendFile_negative (d : Zigio2Discarding) (size : Int)
    (h : size < 0) :
    zigio2DiscardingSendFile d size = (0, d) := by
  simp [zigio2DiscardingSendFile, h]

theorem zigio2DiscardingSendFile_nonnegative (d : Zigio2Discarding) (size : Int)
    (h : ¬ size < 0) :
    zigio2DiscardingSendFile d size =
      (size.toNat, { count := d.count + size.toNat }) := by
  simp [zigio2DiscardingSendFile, h]

theorem zigio2DiscardingSendFile_adds (d : Zigio2Discarding) (size : Int)
    (h : 0 ≤ size) :
    (zigio2DiscardingSendFile d size).2.count = d.count + size.toNat ∧
      (zigio2DiscardingSendFile d size).1 = size.toNat := by
  have hnot : ¬ size < 0 := by omega
  simp [zigio2DiscardingSendFile, hnot]

/-! ### Small zigio2 file/mode helpers (`zigio2.x:225-240, 421-431, 660-695, 916-952`) -/

def zigio2DirDefault : List Nat := [46]

def zigio2DirOpenFilePath (dirPath sub : List Nat) : List Nat :=
  zigio2JoinPath dirPath sub

theorem zigio2DirOpenFilePath_default :
    zigio2DirOpenFilePath [46] [97, 98] = [97, 98] := by decide

theorem zigio2DirOpenFilePath_join (base sub : List Nat)
    (h0 : base ≠ []) (h1 : base ≠ [46]) (h2 : sub ≠ [])
    (hsp : zigio2SubAbsolute sub = false) :
    zigio2DirOpenFilePath base sub = base ++ [47] ++ sub := by
  exact zigio2JoinPath_join base sub h0 h1 h2 hsp

def zigio2TimeoutToDuration (nanoseconds : Int) : Int := nanoseconds
theorem zigio2TimeoutToDuration_id (nanoseconds : Int) :
    zigio2TimeoutToDuration nanoseconds = nanoseconds := rfl

def zigio2MakeFileUrlModel (text : List Nat) : Option (List Nat) := some text
theorem zigio2MakeFileUrlModel_ok (text : List Nat) :
    zigio2MakeFileUrlModel text = some text := rfl

def zigio2ReadOnlyString : List Nat := [114, 101, 97, 100, 95, 111, 110, 108, 121]
def zigio2WriteOnlyString : List Nat := [119, 114, 105, 116, 101, 95, 111, 110, 108, 121]
def zigio2ReadWriteString : List Nat := [114, 101, 97, 100, 95, 119, 114, 105, 116, 101]

def zigio2OpenFileOptionsIsRead (mode : List Nat) : Bool :=
  mode == zigio2ReadOnlyString || mode == zigio2ReadWriteString || mode == []

def zigio2OpenFileOptionsIsWrite (mode : List Nat) : Bool :=
  mode == zigio2WriteOnlyString || mode == zigio2ReadWriteString

theorem zigio2OpenFileOptions_read_only :
    zigio2OpenFileOptionsIsRead zigio2ReadOnlyString = true ∧
      zigio2OpenFileOptionsIsWrite zigio2ReadOnlyString = false := by decide

theorem zigio2OpenFileOptions_write_only :
    zigio2OpenFileOptionsIsRead zigio2WriteOnlyString = false ∧
      zigio2OpenFileOptionsIsWrite zigio2WriteOnlyString = true := by decide

theorem zigio2OpenFileOptions_read_write :
    zigio2OpenFileOptionsIsRead zigio2ReadWriteString = true ∧
      zigio2OpenFileOptionsIsWrite zigio2ReadWriteString = true := by decide

theorem zigio2OpenFileOptions_empty_is_read :
    zigio2OpenFileOptionsIsRead [] = true ∧
      zigio2OpenFileOptionsIsWrite [] = false := by decide

theorem zigio2Constants_examples :
    zigio2UnixAddressMaxLen = 107 ∧
    zigio2UnixAddressMaxLen = 107 ∧
    zigio2PermissionsHasExecutableBit 493 = true ∧
    zigio2HostNameValidate (List.replicate 15 97) = true := by decide

/-! ## `stdlib/ext/compat-zig/zigio3.x` — pure helpers and state machines -/

inductive Zigio3Error
  | invalidInput
  | unsupported
  | ioFailure
deriving DecidableEq, Repr

inductive Zigio3Res (α : Type)
  | ok (value : α)
  | err (error : Zigio3Error)
deriving DecidableEq, Repr

/-! ### Path join (`zigio3.x:144-158`) -/

/-- Absolute/drive detection: leading `/` or ASCII letter followed by `:`.
Matches the fixed `zigio2SubAbsolute` policy (no arbitrary second-colon
prefixes). -/
def zigio3SubSpecial (sub : List Nat) : Bool :=
  match sub with
  | [] => false
  | c0 :: rest =>
      c0 == 47 ||
        (match rest with
         | c1 :: _ => c1 == 58 && zigio2PathLetter c0
         | [] => false)

def zigio3Join (base sub : List Nat) : List Nat :=
  if sub = [] then base
  else if base = [] ∨ base = [46] then sub
  else if zigio3SubSpecial sub then sub
  else base ++ [47] ++ sub

theorem zigio3Join_empty_sub (base : List Nat) :
    zigio3Join base [] = base := by simp [zigio3Join]

theorem zigio3Join_dot_empty_sub :
    zigio3Join [46] [] = [46] := by decide

theorem zigio3Join_empty_or_dot_base (base sub : List Nat)
    (h : base = [] ∨ base = [46]) (hsub : sub ≠ []) :
    zigio3Join base sub = sub := by
  simp [zigio3Join, h, hsub]

theorem zigio3Join_dot_base (sub : List Nat) (h : sub ≠ []) :
    zigio3Join [46] sub = sub := by simp [zigio3Join, h]

theorem zigio3Join_empty_base (sub : List Nat) (h : sub ≠ []) :
    zigio3Join [] sub = sub := by simp [zigio3Join, h]

theorem zigio3Join_absolute_sub (base : List Nat) (rest : List Nat) :
    zigio3Join base (47 :: rest) = 47 :: rest := by
  unfold zigio3Join
  by_cases hb : base = [] ∨ base = [46]
  · simp [hb]
  · simp [hb, zigio3SubSpecial]

theorem zigio3Join_drive_sub_letter (base : List Nat) (c : Nat)
    (rest : List Nat) (hl : zigio2PathLetter c = true) :
    zigio3Join base (c :: 58 :: rest) = c :: 58 :: rest := by
  have hsp : zigio3SubSpecial (c :: 58 :: rest) = true := by
    unfold zigio3SubSpecial
    simp [hl]
  unfold zigio3Join
  by_cases hb : base = [] ∨ base = [46]
  · simp [hb]
  · simp [hb, hsp]

theorem zigio3Join_plain (base sub : List Nat)
    (h0 : base ≠ []) (h1 : base ≠ [46]) (h2 : sub ≠ [])
    (hsp : zigio3SubSpecial sub = false) :
    zigio3Join base sub = base ++ [47] ++ sub := by
  simp [zigio3Join, h0, h1, h2, hsp]

theorem zigio3Join_example_plain :
    zigio3Join [97] [98] = [97, 47, 98] := by decide

/-- Both join helpers now treat a leading slash as absolute. -/
theorem zigio2JoinPath_zigio3Join_absolute_agree :
    zigio3Join [97] [47, 98] = [47, 98] ∧
      zigio2JoinPath [97] [47, 98] = [47, 98] := by decide

/-- Both helpers treat empty `sub` consistently (including `.` base). -/
theorem zigio2JoinPath_zigio3Join_dot_empty_agree :
    zigio2JoinPath [46] [] = [46] ∧
      zigio3Join [46] [] = [46] := by decide

theorem zigio3Join_drive_letter_is_special :
    zigio3Join [97] [98, 58, 99] = [98, 58, 99] := by decide

/-- Non-letter prefixes before `:` are ordinary path components, matching
`zigio2_join_path`. -/
theorem zigio3Join_nonletter_colon_is_plain :
    zigio3Join [97] [49, 58, 99] = [97, 47, 49, 58, 99] := by decide

theorem zigio2JoinPath_zigio3Join_nonletter_colon_agree :
    zigio2JoinPath [97] [49, 58, 99] = [97, 47, 49, 58, 99] ∧
      zigio3Join [97] [49, 58, 99] = [97, 47, 49, 58, 99] := by decide

/-! ### Batch / Select / Group / Future (`zigio3.x:153-315`) -/

structure Zigio3OpItem where
  kind : Nat
  arg : Int
  done : Bool
deriving DecidableEq, Repr

structure Zigio3Batch where
  capacity : Nat
  items : List Zigio3OpItem
  completed : List Nat
  nextIndex : Nat
deriving DecidableEq, Repr

def zigio3BatchInit (capacity : Nat) : Zigio3Batch :=
  { capacity := capacity, items := [], completed := [], nextIndex := 0 }

theorem zigio3BatchInit_fields (capacity : Nat) :
    (zigio3BatchInit capacity).capacity = capacity ∧
    (zigio3BatchInit capacity).items = [] ∧
    (zigio3BatchInit capacity).completed = [] ∧
    (zigio3BatchInit capacity).nextIndex = 0 := by
  simp [zigio3BatchInit]

def zigio3BatchAdd (b : Zigio3Batch) (kind : Nat) (arg : Int) :
    Option (Nat × Zigio3Batch) :=
  if b.items.length ≥ b.capacity then none
  else
    let index := b.nextIndex
    some (index, { b with
      items := b.items ++ [{ kind := kind, arg := arg, done := false }],
      nextIndex := index + 1 })

theorem zigio3BatchAdd_full (b : Zigio3Batch) (kind : Nat) (arg : Int)
    (h : b.items.length ≥ b.capacity) :
    zigio3BatchAdd b kind arg = none := by
  simp [zigio3BatchAdd, h]

theorem zigio3BatchAdd_ok (b : Zigio3Batch) (kind : Nat) (arg : Int)
    (h : ¬ b.items.length ≥ b.capacity) :
    zigio3BatchAdd b kind arg =
      some (b.nextIndex, { b with
        items := b.items ++ [{ kind := kind, arg := arg, done := false }],
        nextIndex := b.nextIndex + 1 }) := by
  simp [zigio3BatchAdd, h]

theorem zigio3BatchAdd_ok_index (b : Zigio3Batch) (kind : Nat) (arg : Int)
    (h : ¬ b.items.length ≥ b.capacity) :
    ∃ b', zigio3BatchAdd b kind arg = some (b.nextIndex, b') ∧
      b'.nextIndex = b.nextIndex + 1 ∧
      b'.items.length = b.items.length + 1 ∧
      b'.capacity = b.capacity ∧ b'.completed = b.completed := by
  have hok := zigio3BatchAdd_ok b kind arg h
  refine ⟨_, hok, ?_, ?_, ?_, ?_⟩ <;> simp

def zigio3EmptyItem : Zigio3OpItem := { kind := 0, arg := 0, done := true }

def zigio3PadItems (items : List Zigio3OpItem) (index : Nat) :
    List Zigio3OpItem :=
  if items.length > index then items
  else items ++ List.replicate (index + 1 - items.length) zigio3EmptyItem

theorem zigio3PadItems_length_ge (items : List Zigio3OpItem) (index : Nat) :
    index + 1 ≤ (zigio3PadItems items index).length ∧
      items.length ≤ (zigio3PadItems items index).length := by
  unfold zigio3PadItems
  by_cases h : items.length > index
  · simp only [if_pos h]
    constructor <;> omega
  · simp only [if_neg h, List.length_append, List.length_replicate]
    omega

def zigio3SetAt (xs : List Zigio3OpItem) (i : Nat) (x : Zigio3OpItem) :
    List Zigio3OpItem :=
  xs.take i ++ x :: xs.drop (i + 1)

theorem zigio3SetAt_length (xs : List Zigio3OpItem) (i : Nat) (x : Zigio3OpItem)
    (h : i < xs.length) :
    (zigio3SetAt xs i x).length = xs.length := by
  unfold zigio3SetAt
  simp only [List.length_append, List.length_cons, List.length_take, List.length_drop]
  omega

def zigio3BatchAddAt (b : Zigio3Batch) (index : Nat) (kind : Nat) (arg : Int) :
    Option Zigio3Batch :=
  if index ≥ b.capacity then none
  else
    let padded := zigio3PadItems b.items index
    let items := zigio3SetAt padded index
      { kind := kind, arg := arg, done := false }
    let nextIndex := if index ≥ b.nextIndex then index + 1 else b.nextIndex
    some { b with items := items, nextIndex := nextIndex }

theorem zigio3BatchAddAt_out_of_range (b : Zigio3Batch) (index : Nat)
    (kind : Nat) (arg : Int) (h : index ≥ b.capacity) :
    zigio3BatchAddAt b index kind arg = none := by
  simp [zigio3BatchAddAt, h]

theorem zigio3BatchAddAt_ok (b : Zigio3Batch) (index : Nat) (kind : Nat) (arg : Int)
    (h : ¬ index ≥ b.capacity) :
    ∃ b', zigio3BatchAddAt b index kind arg = some b' ∧
      b'.items.length = (zigio3PadItems b.items index).length ∧
      index + 1 ≤ b'.items.length ∧
      b'.nextIndex ≥ index + 1 ∧
      b'.nextIndex ≥ b.nextIndex ∧
      b'.capacity = b.capacity ∧ b'.completed = b.completed := by
  unfold zigio3BatchAddAt
  rw [if_neg h]
  refine ⟨_, rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · dsimp only
    exact zigio3SetAt_length _ _ _ (by
      have hge := (zigio3PadItems_length_ge b.items index).1
      omega)
  · have hge := (zigio3PadItems_length_ge b.items index).1
    have hlen := zigio3SetAt_length (zigio3PadItems b.items index) index
      { kind := kind, arg := arg, done := false } (by omega)
    change index + 1 ≤ (zigio3SetAt (zigio3PadItems b.items index) index
      { kind := kind, arg := arg, done := false }).length
    omega
  · dsimp only
    by_cases hge : index ≥ b.nextIndex <;> simp [hge] <;> omega
  · dsimp only
    by_cases hge : index ≥ b.nextIndex <;> simp [hge] <;> omega
  · simp
  · simp

def zigio3AwaitItems : List Zigio3OpItem → Nat → List Zigio3OpItem × List Nat
  | [], _ => ([], [])
  | it :: rest, i =>
      let p := zigio3AwaitItems rest (i + 1)
      if it.done then (it :: p.1, p.2)
      else ({ it with done := true } :: p.1, i :: p.2)

theorem zigio3AwaitItems_all_done (items : List Zigio3OpItem) (i : Nat) :
    ∀ x ∈ (zigio3AwaitItems items i).1, x.done = true := by
  induction items generalizing i with
  | nil => simp [zigio3AwaitItems]
  | cons it rest ih =>
    intro x hx
    unfold zigio3AwaitItems at hx
    dsimp only at hx
    by_cases hd : it.done = true
    · simp only [hd, if_pos] at hx
      rcases List.mem_cons.mp hx with rfl | hx
      · exact hd
      · exact ih (i + 1) x hx
    · simp only [hd, if_neg] at hx
      rcases List.mem_cons.mp hx with rfl | hx
      · simp
      · exact ih (i + 1) x hx

theorem zigio3AwaitItems_all_done_input (items : List Zigio3OpItem) (i : Nat)
    (h : ∀ x ∈ items, x.done = true) :
    zigio3AwaitItems items i = (items, []) := by
  induction items generalizing i with
  | nil => rfl
  | cons it rest ih =>
    have hd : it.done = true := h it (by simp)
    have hrest : ∀ x ∈ rest, x.done = true := by
      intro x hx; exact h x (by simp [hx])
    simp [zigio3AwaitItems, hd, ih (i + 1) hrest]

theorem zigio3AwaitItems_twice (items : List Zigio3OpItem) (i : Nat) :
    zigio3AwaitItems (zigio3AwaitItems items i).1 0 =
      ((zigio3AwaitItems items i).1, []) :=
  zigio3AwaitItems_all_done_input _ 0 (zigio3AwaitItems_all_done items i)

def zigio3CountUndone : List Zigio3OpItem → Nat
  | [] => 0
  | it :: rest => (if it.done then 0 else 1) + zigio3CountUndone rest

theorem zigio3AwaitItems_count (items : List Zigio3OpItem) (i : Nat) :
    (zigio3AwaitItems items i).2.length = zigio3CountUndone items := by
  induction items generalizing i with
  | nil => simp [zigio3AwaitItems, zigio3CountUndone]
  | cons it rest ih =>
    unfold zigio3AwaitItems
    by_cases hd : it.done = true
    · simp [hd, zigio3CountUndone, ih (i + 1)]
    · simp [hd, zigio3CountUndone, ih (i + 1)]
      omega

theorem zigio3AwaitItems_indices_bounds (items : List Zigio3OpItem) (i : Nat) :
    ∀ j ∈ (zigio3AwaitItems items i).2, i ≤ j ∧ j < i + items.length := by
  induction items generalizing i with
  | nil => simp [zigio3AwaitItems]
  | cons it rest ih =>
    intro j hj
    unfold zigio3AwaitItems at hj
    by_cases hd : it.done = true
    · simp only [hd, if_pos] at hj
      have ⟨h1,h2⟩ := ih (i+1) j hj
      simp only [List.length_cons]; omega
    · simp only [hd, if_neg] at hj
      rcases List.mem_cons.mp hj with rfl | hj
      · simp only [List.length_cons]; omega
      · have ⟨h1,h2⟩ := ih (i+1) j hj
        simp only [List.length_cons]; omega

def zigio3BatchAwaitAsync (b : Zigio3Batch) : Nat × Zigio3Batch :=
  let p := zigio3AwaitItems b.items 0
  (p.2.length, { b with items := p.1, completed := b.completed ++ p.2 })

theorem zigio3BatchAwaitAsync_items_done (b : Zigio3Batch) :
    ∀ x ∈ (zigio3BatchAwaitAsync b).2.items, x.done = true := by
  unfold zigio3BatchAwaitAsync
  dsimp only
  exact zigio3AwaitItems_all_done b.items 0

theorem zigio3BatchAwaitAsync_count (b : Zigio3Batch) :
    (zigio3BatchAwaitAsync b).1 = zigio3CountUndone b.items := by
  unfold zigio3BatchAwaitAsync
  dsimp only
  exact zigio3AwaitItems_count b.items 0

theorem zigio3BatchAwaitAsync_completed (b : Zigio3Batch) :
    (zigio3BatchAwaitAsync b).2.completed =
      b.completed ++ (zigio3AwaitItems b.items 0).2 := by
  simp [zigio3BatchAwaitAsync]

theorem zigio3BatchAwaitAsync_idempotent_count (b : Zigio3Batch) :
    (zigio3BatchAwaitAsync (zigio3BatchAwaitAsync b).2).1 = 0 := by
  unfold zigio3BatchAwaitAsync
  dsimp only
  rw [zigio3AwaitItems_twice b.items 0]
  simp

theorem zigio3BatchAwaitAsync_idempotent_state (b : Zigio3Batch) :
    (zigio3BatchAwaitAsync (zigio3BatchAwaitAsync b).2).2 =
      (zigio3BatchAwaitAsync b).2 := by
  unfold zigio3BatchAwaitAsync
  dsimp only
  rw [zigio3AwaitItems_twice b.items 0]
  simp

def zigio3BatchNext (b : Zigio3Batch) : Option (Nat × Zigio3Batch) :=
  match b.completed with
  | [] => none
  | i :: rest => some (i, { b with completed := rest })

theorem zigio3BatchNext_empty (b : Zigio3Batch) (h : b.completed = []) :
    zigio3BatchNext b = none := by
  simp [zigio3BatchNext, h]

theorem zigio3BatchNext_cons (b : Zigio3Batch) (i : Nat) (rest : List Nat)
    (h : b.completed = i :: rest) :
    zigio3BatchNext b = some (i, { b with completed := rest }) := by
  simp [zigio3BatchNext, h]

def zigio3BatchCancel (b : Zigio3Batch) : Nat × Zigio3Batch :=
  (b.items.length, { b with items := [], completed := [], nextIndex := 0 })

theorem zigio3BatchCancel_result (b : Zigio3Batch) :
    (zigio3BatchCancel b).1 = b.items.length ∧
    (zigio3BatchCancel b).2.items = [] ∧
    (zigio3BatchCancel b).2.completed = [] ∧
    (zigio3BatchCancel b).2.nextIndex = 0 ∧
    (zigio3BatchCancel b).2.capacity = b.capacity := by
  simp [zigio3BatchCancel]

theorem zigio3BatchCancel_twice (b : Zigio3Batch) :
    (zigio3BatchCancel (zigio3BatchCancel b).2).1 = 0 ∧
    (zigio3BatchCancel (zigio3BatchCancel b).2).2 =
      (zigio3BatchCancel b).2 := by
  simp [zigio3BatchCancel]

structure Zigio3Select where
  capacity : Nat
  items : List Zigio3OpItem
  completed : List Nat
deriving DecidableEq, Repr

def zigio3SelectInit (capacity : Nat) : Zigio3Select :=
  { capacity := capacity, items := [], completed := [] }

theorem zigio3SelectInit_fields (capacity : Nat) :
    (zigio3SelectInit capacity).capacity = capacity ∧
    (zigio3SelectInit capacity).items = [] ∧
    (zigio3SelectInit capacity).completed = [] := by
  simp [zigio3SelectInit]

def zigio3SelectAsync (sel : Zigio3Select) (kind : Nat) (arg : Int) :
    Option (Nat × Zigio3Select) :=
  if sel.items.length ≥ sel.capacity then none
  else
    let index := sel.items.length
    some (index, { sel with
      items := sel.items ++ [{ kind := kind, arg := arg, done := false }] })

theorem zigio3SelectAsync_full (sel : Zigio3Select) (kind : Nat) (arg : Int)
    (h : sel.items.length ≥ sel.capacity) :
    zigio3SelectAsync sel kind arg = none := by
  simp [zigio3SelectAsync, h]

theorem zigio3SelectAsync_ok (sel : Zigio3Select) (kind : Nat) (arg : Int)
    (h : ¬ sel.items.length ≥ sel.capacity) :
    zigio3SelectAsync sel kind arg =
      some (sel.items.length, { sel with
        items := sel.items ++ [{ kind := kind, arg := arg, done := false }] }) := by
  simp [zigio3SelectAsync, h]

def zigio3SelectAwait (sel : Zigio3Select) : Nat × Zigio3Select :=
  let p := zigio3AwaitItems sel.items 0
  let completed := sel.completed ++ p.2
  (completed.length, { sel with items := p.1, completed := completed })

theorem zigio3SelectAwait_items_done (sel : Zigio3Select) :
    ∀ x ∈ (zigio3SelectAwait sel).2.items, x.done = true := by
  unfold zigio3SelectAwait
  dsimp only
  exact zigio3AwaitItems_all_done sel.items 0

theorem zigio3SelectAwait_count_eq_completed_len (sel : Zigio3Select) :
    (zigio3SelectAwait sel).1 = (zigio3SelectAwait sel).2.completed.length := by
  simp [zigio3SelectAwait]

theorem zigio3SelectAwait_idempotent_count (sel : Zigio3Select) :
    (zigio3SelectAwait (zigio3SelectAwait sel).2).1 =
      (zigio3SelectAwait sel).1 := by
  unfold zigio3SelectAwait
  dsimp only
  rw [zigio3AwaitItems_twice sel.items 0]
  simp

theorem zigio3SelectAwait_idempotent_state (sel : Zigio3Select) :
    (zigio3SelectAwait (zigio3SelectAwait sel).2).2 =
      (zigio3SelectAwait sel).2 := by
  unfold zigio3SelectAwait
  dsimp only
  rw [zigio3AwaitItems_twice sel.items 0]
  simp

def zigio3SelectAwaitMany (sel : Zigio3Select) (count : Nat) :
    Nat × Zigio3Select :=
  let r := zigio3SelectAwait sel
  (if count < r.1 then count else r.1, r.2)

theorem zigio3SelectAwaitMany_clamp (sel : Zigio3Select) (count : Nat) :
    (zigio3SelectAwaitMany sel count).1 =
      min count (zigio3SelectAwait sel).1 := by
  unfold zigio3SelectAwaitMany
  dsimp only
  by_cases h : count < (zigio3SelectAwait sel).1
  · rw [if_pos h, Nat.min_eq_left (Nat.le_of_lt h)]
  · have hle : (zigio3SelectAwait sel).1 ≤ count := by omega
    rw [if_neg h, Nat.min_eq_right hle]

theorem zigio3SelectAwaitMany_state (sel : Zigio3Select) (count : Nat) :
    (zigio3SelectAwaitMany sel count).2 = (zigio3SelectAwait sel).2 := by
  simp [zigio3SelectAwaitMany]

def zigio3SelectCancel (sel : Zigio3Select) : Nat × Zigio3Select :=
  (sel.items.length, { sel with items := [], completed := [] })

theorem zigio3SelectCancel_result (sel : Zigio3Select) :
    (zigio3SelectCancel sel).1 = sel.items.length ∧
    (zigio3SelectCancel sel).2.items = [] ∧
    (zigio3SelectCancel sel).2.completed = [] ∧
    (zigio3SelectCancel sel).2.capacity = sel.capacity := by
  simp [zigio3SelectCancel]

theorem zigio3SelectCancel_twice (sel : Zigio3Select) :
    (zigio3SelectCancel (zigio3SelectCancel sel).2).1 = 0 ∧
    (zigio3SelectCancel (zigio3SelectCancel sel).2).2 =
      (zigio3SelectCancel sel).2 := by
  simp [zigio3SelectCancel]

structure Zigio3Group where
  tasks : List Nat
  canceled : Bool
deriving DecidableEq, Repr

def zigio3GroupInit : Zigio3Group := { tasks := [], canceled := false }

def zigio3GroupAsync (g : Zigio3Group) (task : Nat) : Zigio3Group :=
  if g.canceled then g
  else { g with tasks := g.tasks ++ [task] }

def zigio3GroupConcurrent (g : Zigio3Group) (task : Nat) :
    Option Zigio3Group :=
  if g.canceled then none
  else some { g with tasks := g.tasks ++ [task] }

def zigio3GroupAwait (g : Zigio3Group) : Nat × Zigio3Group :=
  let completed := g.tasks.length
  let cleared := { tasks := [], canceled := false }
  if g.canceled then (completed, cleared)
  else (completed, cleared)

def zigio3GroupCancel (g : Zigio3Group) : Nat × Zigio3Group :=
  (g.tasks.length, { tasks := [], canceled := true })

theorem zigio3GroupInit_fields :
    zigio3GroupInit.tasks = [] ∧ zigio3GroupInit.canceled = false := by
  simp [zigio3GroupInit]

theorem zigio3GroupAsync_appends (g : Zigio3Group) (task : Nat)
    (h : g.canceled = false) :
    (zigio3GroupAsync g task).tasks = g.tasks ++ [task] ∧
      (zigio3GroupAsync g task).canceled = g.canceled := by
  simp [zigio3GroupAsync, h]

theorem zigio3GroupAsync_canceled (g : Zigio3Group) (task : Nat)
    (h : g.canceled = true) :
    zigio3GroupAsync g task = g := by
  simp [zigio3GroupAsync, h]

theorem zigio3GroupConcurrent_canceled (g : Zigio3Group) (task : Nat)
    (h : g.canceled = true) :
    zigio3GroupConcurrent g task = none := by
  simp [zigio3GroupConcurrent, h]

theorem zigio3GroupConcurrent_ok (g : Zigio3Group) (task : Nat)
    (h : g.canceled = false) :
    zigio3GroupConcurrent g task =
      some { g with tasks := g.tasks ++ [task] } := by
  simp [zigio3GroupConcurrent, h]

theorem zigio3GroupAwait_result (g : Zigio3Group) :
    (zigio3GroupAwait g).1 = g.tasks.length ∧
    (zigio3GroupAwait g).2.tasks = [] ∧
    (zigio3GroupAwait g).2.canceled = false := by
  unfold zigio3GroupAwait
  dsimp only
  by_cases h : g.canceled = true <;> simp [h]

theorem zigio3GroupAwait_idempotent (g : Zigio3Group) :
    (zigio3GroupAwait (zigio3GroupAwait g).2).1 = 0 ∧
    (zigio3GroupAwait (zigio3GroupAwait g).2).2 =
      (zigio3GroupAwait g).2 := by
  have h := zigio3GroupAwait_result g
  simp [zigio3GroupAwait, h.2.1, h.2.2]

theorem zigio3GroupCancel_result (g : Zigio3Group) :
    (zigio3GroupCancel g).1 = g.tasks.length ∧
    (zigio3GroupCancel g).2.tasks = [] ∧
    (zigio3GroupCancel g).2.canceled = true := by
  simp [zigio3GroupCancel]

/-- Fixed cancellation behavior: `group_async` is a no-op after cancel, just
like `group_concurrent` rejects new work while canceled. -/
theorem zigio3Group_async_respects_cancel (g : Zigio3Group) (task : Nat)
    (h : g.canceled = true) :
    (zigio3GroupAsync g task).tasks = g.tasks ∧
      (zigio3GroupAsync g task).canceled = true ∧
      zigio3GroupConcurrent g task = none := by
  simp [zigio3GroupAsync, zigio3GroupConcurrent, h]

theorem zigio3Group_async_canceled_no_task (g : Zigio3Group) (task : Nat)
    (h : g.canceled = true) (htasks : g.tasks = []) :
    zigio3GroupAsync g task = g ∧
      (zigio3GroupAwait (zigio3GroupAsync g task)).1 = 0 := by
  constructor
  · simp [zigio3GroupAsync, h]
  · simp [zigio3GroupAsync, zigio3GroupAwait, h, htasks]

structure Zigio3Future where
  value : Int
  ready : Bool
  canceled : Bool
deriving DecidableEq, Repr

def zigio3FutureAwait (f : Zigio3Future) : Option Int :=
  if f.canceled || !f.ready then none else some f.value

def zigio3FutureCancel (f : Zigio3Future) : Bool :=
  if f.ready then false else true

theorem zigio3FutureAwait_ready (value : Int) :
    zigio3FutureAwait { value := value, ready := true, canceled := false } =
      some value := by simp [zigio3FutureAwait]

theorem zigio3FutureAwait_canceled (f : Zigio3Future)
    (h : f.canceled = true) : zigio3FutureAwait f = none := by
  simp [zigio3FutureAwait, h]

theorem zigio3FutureAwait_not_ready (f : Zigio3Future)
    (h : f.ready = false) : zigio3FutureAwait f = none := by
  simp [zigio3FutureAwait, h]

theorem zigio3FutureCancel_ready (f : Zigio3Future) (h : f.ready = true) :
    zigio3FutureCancel f = false := by
  simp [zigio3FutureCancel, h]

theorem zigio3FutureCancel_not_ready (f : Zigio3Future) (h : f.ready = false) :
    zigio3FutureCancel f = true := by
  simp [zigio3FutureCancel, h]

/-! ### Dispatch, engines, fibers (`zigio3.x:322-383`) -/

structure Zigio3Dispatch where
  name : List Nat
  initialized : Bool
deriving DecidableEq, Repr

def zigio3DispatchInit (name : List Nat) : Zigio3Dispatch :=
  { name := name, initialized := true }

def zigio3DispatchDeinit (s : Zigio3Dispatch) : Zigio3Dispatch :=
  { name := s.name, initialized := false }

def zigio3DispatchIo (s : Zigio3Dispatch) : Nat :=
  if s.initialized then 1 else 0

theorem zigio3DispatchIo_init (name : List Nat) :
    zigio3DispatchIo (zigio3DispatchInit name) = 1 := by
  simp [zigio3DispatchIo, zigio3DispatchInit]

theorem zigio3DispatchIo_deinit (s : Zigio3Dispatch) :
    zigio3DispatchIo (zigio3DispatchDeinit s) = 0 := by
  simp [zigio3DispatchIo, zigio3DispatchDeinit]

theorem zigio3DispatchDeinit_preserves_name (s : Zigio3Dispatch) :
    (zigio3DispatchDeinit s).name = s.name ∧
      (zigio3DispatchDeinit s).initialized = false := by
  simp [zigio3DispatchDeinit]

structure Zigio3Engine where
  name : List Nat
  initialized : Bool
  supported : Bool
  capacity : Nat
deriving DecidableEq, Repr

def zigio3UringName : List Nat := [117, 114, 105, 110, 103]
def zigio3KqueueName : List Nat := [107, 113, 117, 101, 117, 101]

def zigio3UringInit (capacity : Nat) (supported : Bool) : Zigio3Engine :=
  { name := zigio3UringName, initialized := true, supported := supported,
    capacity := capacity }

def zigio3UringDeinit (e : Zigio3Engine) : Zigio3Engine :=
  { name := e.name, initialized := false, supported := e.supported,
    capacity := e.capacity }

def zigio3UringIo (e : Zigio3Engine) : Zigio3Res Nat :=
  if !e.supported then .err .unsupported
  else if !e.initialized then .err .invalidInput
  else .ok e.capacity

theorem zigio3UringIo_unsupported (e : Zigio3Engine) (h : e.supported = false) :
    zigio3UringIo e = .err .unsupported := by
  simp [zigio3UringIo, h]

theorem zigio3UringIo_uninitialized (e : Zigio3Engine)
    (hs : e.supported = true) (hi : e.initialized = false) :
    zigio3UringIo e = .err .invalidInput := by
  simp [zigio3UringIo, hs, hi]

theorem zigio3UringIo_ok (e : Zigio3Engine)
    (hs : e.supported = true) (hi : e.initialized = true) :
    zigio3UringIo e = .ok e.capacity := by
  simp [zigio3UringIo, hs, hi]

def zigio3UringDup2 (e : Zigio3Engine) (oldFd newFd : Int) : Zigio3Res Int :=
  if !e.supported then .err .unsupported
  else if oldFd < 0 ∨ newFd < 0 then .err .invalidInput
  else .ok newFd

theorem zigio3UringDup2_checks_order (e : Zigio3Engine) (oldFd newFd : Int)
    (h : e.supported = false) :
    zigio3UringDup2 e oldFd (-1) = .err .unsupported := by
  simp [zigio3UringDup2, h]

theorem zigio3UringDup2_negative_fd (e : Zigio3Engine) (oldFd newFd : Int)
    (hs : e.supported = true) (hneg : oldFd < 0 ∨ newFd < 0) :
    zigio3UringDup2 e oldFd newFd = .err .invalidInput := by
  simp [zigio3UringDup2, hs, hneg]

theorem zigio3UringDup2_ok (e : Zigio3Engine) (oldFd newFd : Int)
    (hs : e.supported = true) (h0 : ¬ oldFd < 0) (h1 : ¬ newFd < 0) :
    zigio3UringDup2 e oldFd newFd = .ok newFd := by
  simp [zigio3UringDup2, hs, h0, h1]

def zigio3UringPipe2 (e : Zigio3Engine) : Zigio3Res (List Int) :=
  if !e.supported then .err .unsupported
  else .ok [-1, -1]

theorem zigio3UringPipe2_unsupported (e : Zigio3Engine) (h : e.supported = false) :
    zigio3UringPipe2 e = .err .unsupported := by
  simp [zigio3UringPipe2, h]

theorem zigio3UringPipe2_ok (e : Zigio3Engine) (h : e.supported = true) :
    zigio3UringPipe2 e = .ok [-1, -1] := by
  simp [zigio3UringPipe2, h]

def zigio3KqueueInit (supported : Bool) : Zigio3Engine :=
  { name := zigio3KqueueName, initialized := true, supported := supported,
    capacity := 64 }

def zigio3KqueueDeinit (e : Zigio3Engine) : Zigio3Engine :=
  { name := e.name, initialized := false, supported := e.supported,
    capacity := e.capacity }

theorem zigio3KqueueInit_fields (supported : Bool) :
    (zigio3KqueueInit supported).name = zigio3KqueueName ∧
    (zigio3KqueueInit supported).initialized = true ∧
    (zigio3KqueueInit supported).supported = supported ∧
    (zigio3KqueueInit supported).capacity = 64 := by
  simp [zigio3KqueueInit]

def zigio3KqueueIo (e : Zigio3Engine) : Zigio3Res Nat :=
  if !e.supported then .err .unsupported
  else if !e.initialized then .err .invalidInput
  else .ok e.capacity

theorem zigio3KqueueIo_ok (e : Zigio3Engine)
    (hs : e.supported = true) (hi : e.initialized = true) :
    zigio3KqueueIo e = .ok e.capacity := by
  simp [zigio3KqueueIo, hs, hi]

theorem zigio3KqueueIo_uninitialized (e : Zigio3Engine)
    (hs : e.supported = true) (hi : e.initialized = false) :
    zigio3KqueueIo e = .err .invalidInput := by
  simp [zigio3KqueueIo, hs, hi]

def zigio3KqueueCreateFd (e : Zigio3Engine) : Zigio3Res Int :=
  if !e.supported then .err .unsupported
  else .ok (-1)

theorem zigio3KqueueCreateFd_ok (e : Zigio3Engine) (h : e.supported = true) :
    zigio3KqueueCreateFd e = .ok (-1) := by
  simp [zigio3KqueueCreateFd, h]

def zigio3KqueueKevent (e : Zigio3Engine) (timeoutMs : Int) : Zigio3Res Nat :=
  if !e.supported then .err .unsupported
  else .ok 0

theorem zigio3KqueueKevent_ok (e : Zigio3Engine) (timeoutMs : Int)
    (h : e.supported = true) :
    zigio3KqueueKevent e timeoutMs = .ok 0 := by
  simp [zigio3KqueueKevent, h]

def zigio3FiberSupported : Bool := false
theorem zigio3FiberSupported_false : zigio3FiberSupported = false := rfl

def zigio3FiberContextSwitch (entry : Int) : Zigio3Res Int :=
  .err .unsupported
theorem zigio3FiberContextSwitch_unsupported (entry : Int) :
    zigio3FiberContextSwitch entry = .err .unsupported := rfl

/-! ### `zigio3_dirname` (`zigio3.x:473-486`) -/

def lastPathSepAux : List Nat → Option Nat
  | [] => none
  | c :: cs =>
      match lastPathSepAux cs with
      | some i => some (i + 1)
      | none => if c = 47 ∨ c = 92 then some 0 else none

theorem lastPathSepAux_none_of_no_sep (path : List Nat)
    (h47 : 47 ∉ path) (h92 : 92 ∉ path) :
    lastPathSepAux path = none := by
  induction path with
  | nil => rfl
  | cons c cs ih =>
    have hc47 : c ≠ 47 := fun h => h47 (by simp [h])
    have hc92 : c ≠ 92 := fun h => h92 (by simp [h])
    have hcs47 : 47 ∉ cs := fun h => h47 (by simp [h])
    have hcs92 : 92 ∉ cs := fun h => h92 (by simp [h])
    have ih' := ih hcs47 hcs92
    unfold lastPathSepAux
    cases hrec : lastPathSepAux cs with
    | none => simp [hc47, hc92]
    | some i =>
      rw [hrec] at ih'
      simp at ih'

def zigio3Dirname (path : List Nat) : List Nat :=
  match lastPathSepAux path with
  | none => [46]
  | some 0 => path.take 1
  | some i => path.take i

theorem zigio3Dirname_no_sep (path : List Nat)
    (h47 : 47 ∉ path) (h92 : 92 ∉ path) :
    zigio3Dirname path = [46] := by
  simp [zigio3Dirname, lastPathSepAux_none_of_no_sep path h47 h92]

theorem zigio3Dirname_examples :
    zigio3Dirname [] = [46] ∧
    zigio3Dirname [97, 98, 99] = [46] ∧
    zigio3Dirname [97, 47, 98] = [97] ∧
    zigio3Dirname [47, 97] = [47] ∧
    zigio3Dirname [97, 92, 98] = [97] ∧
    zigio3Dirname [97, 47, 98, 47, 99] = [97, 47, 98] ∧
    zigio3Dirname [97, 98, 99, 47] = [97, 98, 99] := by
  decide

/-! ### Threaded status formatting and small helpers (`zigio3.x:889-930`) -/

def zigio3ExitedString : List Nat := [101, 120, 105, 116, 101, 100]
def zigio3SignalString : List Nat := [115, 105, 103, 110, 97, 108]

def zigio3ThreadedStatusToTerm (code : Int) : List Nat :=
  if code = 0 then zigio3ExitedString
  else if code > 0 then zigio3ExitedString ++ [58] ++ decDigits code.toNat
  else zigio3SignalString ++ [58] ++ decDigits (-code).toNat

theorem zigio3ThreadedStatusToTerm_zero :
    zigio3ThreadedStatusToTerm 0 = zigio3ExitedString := by
  simp [zigio3ThreadedStatusToTerm]

theorem zigio3ThreadedStatusToTerm_positive (code : Int) (h : code > 0) :
    zigio3ThreadedStatusToTerm code =
      zigio3ExitedString ++ [58] ++ decDigits code.toNat := by
  have hne : code ≠ 0 := by omega
  simp [zigio3ThreadedStatusToTerm, hne, h]

theorem zigio3ThreadedStatusToTerm_negative (code : Int) (h : code < 0) :
    zigio3ThreadedStatusToTerm code =
      zigio3SignalString ++ [58] ++ decDigits (-code).toNat := by
  have hne : code ≠ 0 := by omega
  have hnot : ¬ code > 0 := by omega
  simp [zigio3ThreadedStatusToTerm, hne, hnot]

theorem zigio3ThreadedStatusToTerm_example_pos :
    zigio3ThreadedStatusToTerm 137 =
      zigio3ExitedString ++ [58] ++ [49, 51, 55] := by
  simp [zigio3ThreadedStatusToTerm, decDigits, decDigitsAux]

theorem zigio3ThreadedStatusToTerm_example_neg :
    zigio3ThreadedStatusToTerm (-9) =
      zigio3SignalString ++ [58] ++ [57] := by
  simp [zigio3ThreadedStatusToTerm, decDigits, decDigitsAux]

/-! ### Writer and reader states (`zigio3.x:581-674`) -/

structure Zigio3WriterState where
  data : List Nat
  pos : Nat
  failed : Bool
  algorithm : List Nat
  digest : List Nat
deriving DecidableEq, Repr

structure Zigio3ReaderState where
  data : List Nat
  pos : Nat
  failing : Bool
  hashing : Bool
deriving DecidableEq, Repr

def zigio3WriterStateInit (algorithm : List Nat) : Zigio3WriterState :=
  { data := [], pos := 0, failed := false, algorithm := algorithm, digest := [] }

def zigio3WriterWrite (w : Zigio3WriterState) (data : List Nat) :
    Zigio3WriterState :=
  { w with data := w.data ++ data, pos := w.pos + data.length }

def zigio3WriterFailing : Zigio3WriterState :=
  { data := [], pos := 0, failed := true, algorithm := [], digest := [] }

def zigio3WriterFailingDrain (w : Zigio3WriterState) (data : List Nat) :
    Zigio3Res Nat :=
  .err .unsupported

def zigio3WriterHashedModel (hash : List Nat → List Nat)
    (w : Zigio3WriterState) : Zigio3WriterState :=
  { w with algorithm := [115, 104, 97, 50, 53, 54], digest := hash w.data }

def zigio3WriterHashedInit (w : Zigio3WriterState) (algorithm : List Nat) :
    Zigio3WriterState :=
  { w with algorithm := algorithm }

def zigio3WriterHashedInitHasher (w : Zigio3WriterState) (hasher : List Nat) :
    Zigio3WriterState :=
  zigio3WriterHashedInit w hasher

def zigio3WriterHashingInit (w : Zigio3WriterState) : Zigio3WriterState :=
  zigio3WriterHashedInit w [115, 104, 97, 50, 53, 54]

def zigio3WriterHashingInitHasher (w : Zigio3WriterState) (hasher : List Nat) :
    Zigio3WriterState :=
  zigio3WriterHashedInit w hasher

def zigio3WriterDefaultRebase (w : Zigio3WriterState) (capacity : Nat) :
    Zigio3WriterState :=
  if capacity ≥ w.data.length then w
  else
    let cut := w.data.length - capacity
    { w with data := w.data.drop cut, pos := 0 }

def zigio3WriterFixedDrain (w : Zigio3WriterState) (unusedCapacity : Int) :
    Zigio3Res Int :=
  if unusedCapacity < 0 then .err .invalidInput else .ok unusedCapacity

def zigio3WriterAvailable (w : Zigio3WriterState) : Int :=
  Int.ofNat w.data.length - Int.ofNat w.pos

/-- `zigio3_writer_ensure_unused_capacity` (`zigio3.x:621-632`): if the
available tail (`data.length - pos`) is smaller than `capacity`, zero bytes are
appended to grow the buffer by the missing amount. Returns the resulting
available capacity (always `≥ capacity`). -/
def zigio3WriterEnsureUnusedCapacityModel (w : Zigio3WriterState)
    (capacity : Int) : Int × Zigio3WriterState :=
  let available := zigio3WriterAvailable w
  if available ≥ capacity then (available, w)
  else
    let missing := (capacity - available).toNat
    (capacity, { w with data := w.data ++ List.replicate missing 0 })

def zigio3WriterEnsureUnusedCapacity (w : Zigio3WriterState)
    (capacity : Int) : Int :=
  (zigio3WriterEnsureUnusedCapacityModel w capacity).1

def zigio3WriterWritableSlice (w : Zigio3WriterState) (max : Nat) : List Nat :=
  let available := w.data.length - w.pos
  let n := if max < available then max else available
  (w.data.drop w.pos).take n

def zigio3WriterWritableSliceGreedy (w : Zigio3WriterState) (max : Nat) : List Nat :=
  zigio3WriterWritableSlice w max

def zigio3WriterWritableSliceGreedyPreserve (w : Zigio3WriterState) (max : Nat) :
    List Nat :=
  zigio3WriterWritableSlice w max

def zigio3WriterWritableSlicePreserve (w : Zigio3WriterState) (max : Nat) : List Nat :=
  zigio3WriterWritableSlice w max

def zigio3WriterWritableArray (w : Zigio3WriterState) (count : Nat) : List Nat :=
  zigio3WriterWritableSlice w count

def zigio3WriterDrain (w : Zigio3WriterState) (data : List Nat) :
    Zigio3Res Unit :=
  if w.failed then .err .unsupported else .ok ()

def zigio3WriterEnd (w : Zigio3WriterState) : Zigio3Res Unit :=
  zigio3WriterDrain w w.data

def zigio3WriterMoveToReader (w : Zigio3WriterState) : Zigio3ReaderState :=
  { data := w.data, pos := 0, failing := w.failed,
    hashing := decide (w.algorithm.length > 0) }

def zigio3WriterSendFileModel (w : Zigio3WriterState)
    (fileData : Option (List Nat)) : Zigio3Res (Nat × Zigio3WriterState) :=
  match fileData with
  | none => .err .ioFailure
  | some data =>
      .ok (data.length, { w with data := w.data ++ data, pos := w.pos + data.length })

def zigio3ReaderFailing : Zigio3ReaderState :=
  { data := [], pos := 0, failing := true, hashing := false }

def zigio3ReaderHashedModel (hash : List Nat → List Nat)
    (r : Zigio3ReaderState) : Zigio3ReaderState :=
  { data := hash r.data, pos := 0, failing := r.failing, hashing := true }

theorem zigio3WriterStateInit_fields (algorithm : List Nat) :
    (zigio3WriterStateInit algorithm).data = [] ∧
    (zigio3WriterStateInit algorithm).pos = 0 ∧
    (zigio3WriterStateInit algorithm).failed = false ∧
    (zigio3WriterStateInit algorithm).algorithm = algorithm ∧
    (zigio3WriterStateInit algorithm).digest = [] := by
  simp [zigio3WriterStateInit]

theorem zigio3WriterWrite_fields (w : Zigio3WriterState) (data : List Nat) :
    (zigio3WriterWrite w data).data = w.data ++ data ∧
    (zigio3WriterWrite w data).pos = w.pos + data.length ∧
    (zigio3WriterWrite w data).failed = w.failed ∧
    (zigio3WriterWrite w data).algorithm = w.algorithm ∧
    (zigio3WriterWrite w data).digest = w.digest := by
  simp [zigio3WriterWrite]

theorem zigio3WriterWrite_append (w : Zigio3WriterState) (a b : List Nat) :
    (zigio3WriterWrite (zigio3WriterWrite w a) b).data =
      w.data ++ a ++ b ∧
    (zigio3WriterWrite (zigio3WriterWrite w a) b).pos =
      w.pos + a.length + b.length := by
  simp [zigio3WriterWrite, List.append_assoc, Nat.add_assoc]

theorem zigio3WriterWrite_empty (w : Zigio3WriterState) :
    zigio3WriterWrite w [] = w := by
  cases w
  simp [zigio3WriterWrite]

theorem zigio3WriterWrite_available (w : Zigio3WriterState) (data : List Nat)
    (hpos : w.pos ≤ w.data.length) :
    (zigio3WriterWrite w data).data.length - (zigio3WriterWrite w data).pos =
      w.data.length - w.pos := by
  simp [zigio3WriterWrite]
  omega

theorem zigio3WriterHashedModel_fields (hash : List Nat → List Nat)
    (w : Zigio3WriterState) :
    (zigio3WriterHashedModel hash w).data = w.data ∧
    (zigio3WriterHashedModel hash w).pos = w.pos ∧
    (zigio3WriterHashedModel hash w).failed = w.failed ∧
    (zigio3WriterHashedModel hash w).algorithm = [115, 104, 97, 50, 53, 54] ∧
    (zigio3WriterHashedModel hash w).digest = hash w.data := by
  simp [zigio3WriterHashedModel]

theorem zigio3WriterHashedInit_fields (w : Zigio3WriterState) (algorithm : List Nat) :
    (zigio3WriterHashedInit w algorithm).data = w.data ∧
    (zigio3WriterHashedInit w algorithm).pos = w.pos ∧
    (zigio3WriterHashedInit w algorithm).failed = w.failed ∧
    (zigio3WriterHashedInit w algorithm).algorithm = algorithm ∧
    (zigio3WriterHashedInit w algorithm).digest = w.digest := by
  simp [zigio3WriterHashedInit]

theorem zigio3WriterHashingInit_algorithm (w : Zigio3WriterState) :
    (zigio3WriterHashingInit w).algorithm = [115, 104, 97, 50, 53, 54] := by
  simp [zigio3WriterHashingInit, zigio3WriterHashedInit]

theorem zigio3WriterHashedInitHasher_eq (w : Zigio3WriterState)
    (hasher : List Nat) :
    zigio3WriterHashedInitHasher w hasher = zigio3WriterHashedInit w hasher := rfl

theorem zigio3WriterHashingInitHasher_eq (w : Zigio3WriterState)
    (hasher : List Nat) :
    zigio3WriterHashingInitHasher w hasher = zigio3WriterHashedInit w hasher := rfl

theorem zigio3WriterDefaultRebase_noop (w : Zigio3WriterState) (capacity : Nat)
    (h : capacity ≥ w.data.length) :
    zigio3WriterDefaultRebase w capacity = w := by
  simp [zigio3WriterDefaultRebase, h]

theorem zigio3WriterDefaultRebase_cut_fields (w : Zigio3WriterState)
    (capacity : Nat) (h : ¬ capacity ≥ w.data.length) :
    (zigio3WriterDefaultRebase w capacity).data =
      w.data.drop (w.data.length - capacity) ∧
    (zigio3WriterDefaultRebase w capacity).pos = 0 ∧
    (zigio3WriterDefaultRebase w capacity).data.length = capacity ∧
    (zigio3WriterDefaultRebase w capacity).failed = w.failed ∧
    (zigio3WriterDefaultRebase w capacity).algorithm = w.algorithm ∧
    (zigio3WriterDefaultRebase w capacity).digest = w.digest := by
  unfold zigio3WriterDefaultRebase
  rw [if_neg h]
  refine ⟨rfl, rfl, ?_, rfl, rfl, rfl⟩
  rw [List.length_drop]
  omega

theorem zigio3WriterDefaultRebase_idempotent (w : Zigio3WriterState)
    (capacity : Nat) :
    zigio3WriterDefaultRebase (zigio3WriterDefaultRebase w capacity) capacity =
      zigio3WriterDefaultRebase w capacity := by
  by_cases h : capacity ≥ w.data.length
  · simp [zigio3WriterDefaultRebase, h]
  · have hr : zigio3WriterDefaultRebase w capacity =
        { w with data := w.data.drop (w.data.length - capacity), pos := 0 } := by
      simp [zigio3WriterDefaultRebase, h]
    have hlen : (w.data.drop (w.data.length - capacity)).length = capacity := by
      rw [List.length_drop]
      omega
    have hge : capacity ≥ (w.data.drop (w.data.length - capacity)).length := by
      omega
    have hinner : zigio3WriterDefaultRebase
        { w with data := w.data.drop (w.data.length - capacity), pos := 0 }
        capacity =
        { w with data := w.data.drop (w.data.length - capacity), pos := 0 } := by
      unfold zigio3WriterDefaultRebase
      dsimp only
      rw [if_pos hge]
    calc
      zigio3WriterDefaultRebase (zigio3WriterDefaultRebase w capacity) capacity
          = zigio3WriterDefaultRebase
              { w with data := w.data.drop (w.data.length - capacity), pos := 0 }
              capacity := by rw [hr]
      _ = { w with data := w.data.drop (w.data.length - capacity), pos := 0 } := hinner
      _ = zigio3WriterDefaultRebase w capacity := hr.symm

theorem zigio3WriterDefaultRebase_zero_length (w : Zigio3WriterState) :
    (zigio3WriterDefaultRebase w 0).data.length = 0 := by
  unfold zigio3WriterDefaultRebase
  by_cases h : 0 ≥ w.data.length
  · have hlen0 : w.data.length = 0 := by omega
    simp [h, hlen0]
  · rw [if_neg h]
    simp only
    rw [List.length_drop]
    omega

theorem zigio3WriterFixedDrain_negative (w : Zigio3WriterState)
    (unused : Int) (h : unused < 0) :
    zigio3WriterFixedDrain w unused = .err .invalidInput := by
  simp [zigio3WriterFixedDrain, h]

theorem zigio3WriterFixedDrain_nonnegative (w : Zigio3WriterState)
    (unused : Int) (h : ¬ unused < 0) :
    zigio3WriterFixedDrain w unused = .ok unused := by
  simp [zigio3WriterFixedDrain, h]

theorem zigio3WriterEnsureUnusedCapacityModel_no_grow
    (w : Zigio3WriterState) (capacity : Int)
    (h : zigio3WriterAvailable w ≥ capacity) :
    zigio3WriterEnsureUnusedCapacityModel w capacity =
      (zigio3WriterAvailable w, w) := by
  simp [zigio3WriterEnsureUnusedCapacityModel, h]

theorem zigio3WriterEnsureUnusedCapacityModel_grows
    (w : Zigio3WriterState) (capacity : Int)
    (h : ¬ zigio3WriterAvailable w ≥ capacity) :
    zigio3WriterEnsureUnusedCapacityModel w capacity =
      (capacity, { w with data := w.data ++ List.replicate (capacity - zigio3WriterAvailable w).toNat 0 }) := by
  simp [zigio3WriterEnsureUnusedCapacityModel, h]

theorem zigio3WriterEnsureUnusedCapacity_meets_capacity
    (w : Zigio3WriterState) (capacity : Int) :
    capacity ≤ zigio3WriterEnsureUnusedCapacity w capacity := by
  unfold zigio3WriterEnsureUnusedCapacity zigio3WriterEnsureUnusedCapacityModel
  dsimp only
  by_cases h : zigio3WriterAvailable w ≥ capacity
  · simp [h, h]
  · simp [h]

theorem zigio3WriterEnsureUnusedCapacity_grows_data
    (w : Zigio3WriterState) (capacity : Int)
    (h : ¬ zigio3WriterAvailable w ≥ capacity) :
    (zigio3WriterEnsureUnusedCapacityModel w capacity).2.data.length =
      w.data.length + (capacity - zigio3WriterAvailable w).toNat ∧
    (zigio3WriterEnsureUnusedCapacityModel w capacity).1 = capacity := by
  simp [zigio3WriterEnsureUnusedCapacityModel, h]

theorem zigio3WriterEnsureUnusedCapacity_empty_example :
    zigio3WriterEnsureUnusedCapacity (zigio3WriterStateInit []) 8 = 8 ∧
    (zigio3WriterEnsureUnusedCapacityModel (zigio3WriterStateInit []) 8).2.data.length = 8 := by
  decide

theorem zigio3WriterWritableSlice_length (w : Zigio3WriterState) (max : Nat)
    (hpos : w.pos ≤ w.data.length) :
    (zigio3WriterWritableSlice w max).length =
      min max (w.data.length - w.pos) := by
  unfold zigio3WriterWritableSlice
  dsimp only
  by_cases h : max < w.data.length - w.pos
  · have hle : max ≤ (w.data.drop w.pos).length := by
      rw [List.length_drop]; omega
    rw [if_pos h]
    rw [List.length_take, Nat.min_eq_left hle]
    rw [Nat.min_eq_left (Nat.le_of_lt h)]
  · have hge : (w.data.length - w.pos) ≤ max := by omega
    have hle : w.data.length - w.pos ≤ (w.data.drop w.pos).length := by
      rw [List.length_drop]
      omega
    rw [if_neg h]
    rw [List.length_take, Nat.min_eq_left hle]
    rw [Nat.min_eq_right hge]

theorem zigio3WriterWritableSlice_prefix (w : Zigio3WriterState) (max : Nat) :
    zigio3WriterWritableSlice w max =
      (w.data.drop w.pos).take
        (if max < w.data.length - w.pos then max else w.data.length - w.pos) := rfl

theorem zigio3WriterWritableSlice_length_le_max (w : Zigio3WriterState) (max : Nat)
    (hpos : w.pos ≤ w.data.length) :
    (zigio3WriterWritableSlice w max).length ≤ max := by
  rw [zigio3WriterWritableSlice_length w max hpos]
  exact Nat.min_le_left _ _

theorem zigio3WriterWritableSlice_length_le_available (w : Zigio3WriterState)
    (max : Nat) (hpos : w.pos ≤ w.data.length) :
    (zigio3WriterWritableSlice w max).length ≤ w.data.length - w.pos := by
  rw [zigio3WriterWritableSlice_length w max hpos]
  exact Nat.min_le_right _ _

theorem zigio3WriterWritableSliceGreedy_eq (w : Zigio3WriterState) (max : Nat) :
    zigio3WriterWritableSliceGreedy w max =
      zigio3WriterWritableSlice w max := rfl

theorem zigio3WriterWritableSliceGreedyPreserve_eq (w : Zigio3WriterState)
    (max : Nat) :
    zigio3WriterWritableSliceGreedyPreserve w max =
      zigio3WriterWritableSlice w max := rfl

theorem zigio3WriterWritableSlicePreserve_eq (w : Zigio3WriterState) (max : Nat) :
    zigio3WriterWritableSlicePreserve w max =
      zigio3WriterWritableSlice w max := rfl

theorem zigio3WriterWritableArray_eq (w : Zigio3WriterState) (count : Nat) :
    zigio3WriterWritableArray w count = zigio3WriterWritableSlice w count := rfl

theorem zigio3WriterDrain_failed (w : Zigio3WriterState) (data : List Nat)
    (h : w.failed = true) : zigio3WriterDrain w data = .err .unsupported := by
  simp [zigio3WriterDrain, h]

theorem zigio3WriterDrain_ok (w : Zigio3WriterState) (data : List Nat)
    (h : w.failed = false) : zigio3WriterDrain w data = .ok () := by
  simp [zigio3WriterDrain, h]

theorem zigio3WriterEnd_failed (w : Zigio3WriterState) (h : w.failed = true) :
    zigio3WriterEnd w = .err .unsupported := by
  simp [zigio3WriterEnd, zigio3WriterDrain, h]

theorem zigio3WriterEnd_ok (w : Zigio3WriterState) (h : w.failed = false) :
    zigio3WriterEnd w = .ok () := by
  simp [zigio3WriterEnd, zigio3WriterDrain, h]

theorem zigio3WriterMoveToReader_fields (w : Zigio3WriterState) :
    (zigio3WriterMoveToReader w).data = w.data ∧
    (zigio3WriterMoveToReader w).pos = 0 ∧
    (zigio3WriterMoveToReader w).failing = w.failed ∧
    ((zigio3WriterMoveToReader w).hashing = true ↔ w.algorithm.length > 0) := by
  unfold zigio3WriterMoveToReader
  simp

/-- The writer's `failed` flag is preserved by `move_to_reader`. -/
theorem zigio3WriterMoveToReader_preserves_failed (w : Zigio3WriterState) :
    (zigio3WriterMoveToReader w).failing = w.failed := by
  simp [zigio3WriterMoveToReader]

theorem zigio3WriterMoveToReader_failed_iff (w : Zigio3WriterState) :
    (zigio3WriterMoveToReader w).failing = true ↔ w.failed = true := by
  simp [zigio3WriterMoveToReader]

theorem zigio3WriterSendFileModel_error (w : Zigio3WriterState) :
    zigio3WriterSendFileModel w none = .err .ioFailure := rfl

theorem zigio3WriterSendFileModel_ok (w : Zigio3WriterState) (data : List Nat) :
    zigio3WriterSendFileModel w (some data) =
      .ok (data.length, { w with data := w.data ++ data, pos := w.pos + data.length }) := rfl

/-- `writer_send_file` advances `pos` by the appended byte count. -/
theorem zigio3WriterSendFileModel_pos_advanced (w : Zigio3WriterState)
    (data : List Nat) (n : Nat) (w' : Zigio3WriterState)
    (h : zigio3WriterSendFileModel w (some data) = .ok (n, w')) :
    n = data.length ∧ w'.pos = w.pos + data.length ∧
      w'.data = w.data ++ data := by
  simp [zigio3WriterSendFileModel] at h
  rcases h with ⟨rfl, rfl⟩
  simp

theorem zigio3WriterFailing_fields :
    zigio3WriterFailing.data = [] ∧ zigio3WriterFailing.pos = 0 ∧
      zigio3WriterFailing.failed = true ∧
      zigio3WriterFailing.algorithm = [] ∧ zigio3WriterFailing.digest = [] := by
  simp [zigio3WriterFailing]

theorem zigio3WriterFailingDrain_error (w : Zigio3WriterState) (data : List Nat) :
    zigio3WriterFailingDrain w data = .err .unsupported := rfl

theorem zigio3ReaderFailing_fields :
    zigio3ReaderFailing.data = [] ∧ zigio3ReaderFailing.pos = 0 ∧
      zigio3ReaderFailing.failing = true ∧ zigio3ReaderFailing.hashing = false := by
  simp [zigio3ReaderFailing]

theorem zigio3ReaderHashedModel_fields (hash : List Nat → List Nat)
    (r : Zigio3ReaderState) :
    (zigio3ReaderHashedModel hash r).data = hash r.data ∧
    (zigio3ReaderHashedModel hash r).pos = 0 ∧
    (zigio3ReaderHashedModel hash r).failing = r.failing ∧
    (zigio3ReaderHashedModel hash r).hashing = true := by
  simp [zigio3ReaderHashedModel]

/-! ### `zigio3_multireader_buffer_to_streams` and path concatenation -/

structure Zigio3MultiStreams where
  streams : List (List Nat)
  storage : List (List Nat)
  contexts : List Nat
deriving DecidableEq, Repr

def zigio3StreamPrefix : List Nat := [115, 116, 114, 101, 97, 109]

def zigio3StreamLabel (i : Nat) : List Nat :=
  zigio3StreamPrefix ++ decDigits i

def zigio3StreamLabelsAux : Nat → Nat → List (List Nat)
  | _, 0 => []
  | i, n + 1 => zigio3StreamLabel i :: zigio3StreamLabelsAux (i + 1) n

theorem zigio3StreamLabelsAux_length (i n : Nat) :
    (zigio3StreamLabelsAux i n).length = n := by
  induction n generalizing i with
  | zero => rfl
  | succ n ih => simp [zigio3StreamLabelsAux, ih]

def zigio3MultiReaderBufferToStreams (buffers : List (List Nat)) :
    Zigio3MultiStreams :=
  { streams := zigio3StreamLabelsAux 0 buffers.length,
    storage := buffers, contexts := [] }

theorem zigio3MultiReaderBufferToStreams_fields (buffers : List (List Nat)) :
    (zigio3MultiReaderBufferToStreams buffers).streams.length = buffers.length ∧
    (zigio3MultiReaderBufferToStreams buffers).storage = buffers ∧
    (zigio3MultiReaderBufferToStreams buffers).contexts = [] := by
  simp [zigio3MultiReaderBufferToStreams, zigio3StreamLabelsAux_length]

theorem zigio3MultiReaderBufferToStreams_first_label :
    (zigio3MultiReaderBufferToStreams [[1], [2]]).streams =
      [[115, 116, 114, 101, 97, 109, 48], [115, 116, 114, 101, 97, 109, 49]] := by
  simp [zigio3MultiReaderBufferToStreams, zigio3StreamLabelsAux, zigio3StreamLabel,
    zigio3StreamPrefix, decDigits, decDigitsAux]

theorem zigio3MultiReaderStreamsContexts_storage (buffers : List (List Nat)) :
    (zigio3MultiReaderBufferToStreams buffers).contexts = [] ∧
      (zigio3MultiReaderBufferToStreams buffers).storage = buffers := by
  simp [zigio3MultiReaderBufferToStreams]

def zigio3ReadPathsAux : List (Option (List Nat)) → Zigio3Res (List Nat)
  | [] => .ok []
  | none :: _ => .err .ioFailure
  | some d :: rest =>
      match zigio3ReadPathsAux rest with
      | .err e => .err e
      | .ok tail => .ok (d ++ tail)

theorem zigio3ReadPathsAux_empty : zigio3ReadPathsAux [] = .ok [] := rfl

theorem zigio3ReadPathsAux_head_error (rest : List (Option (List Nat))) :
    zigio3ReadPathsAux (none :: rest) = .err .ioFailure := rfl

theorem zigio3ReadPathsAux_all_some (ds : List (List Nat)) :
    zigio3ReadPathsAux (ds.map some) = .ok ds.flatten := by
  induction ds with
  | nil => rfl
  | cons d ds ih =>
    simp [zigio3ReadPathsAux, ih, List.flatten]

theorem zigio3ReadPathsAux_error_propagates (rest : List (Option (List Nat)))
    (h : ∀ out, zigio3ReadPathsAux rest ≠ .ok out) (d : List Nat) :
    ∃ e, zigio3ReadPathsAux (some d :: rest) = .err e := by
  unfold zigio3ReadPathsAux
  cases hrec : zigio3ReadPathsAux rest with
  | err e => exact ⟨e, by simp⟩
  | ok out => exact absurd hrec (h out)

theorem zigio3InterfaceNameResolve_empty (name : List Nat) (h : name = []) :
    (if (zigio2InterfaceNameToSlice name).length = 0 then
        (Option.none : Option (List Nat))
      else some (zigio2InterfaceNameToSlice name)) = none := by
  simp [zigio2InterfaceNameToSlice, h]

theorem zigio3InterfaceNameResolve_nonempty (name : List Nat)
    (h : name ≠ []) :
    (if (zigio2InterfaceNameToSlice name).length = 0 then
        (Option.none : Option (List Nat))
      else some (zigio2InterfaceNameToSlice name)) = some name := by
  simp [zigio2InterfaceNameToSlice, h]

/-! ### `zigio3_socket_send_many` accounting -/

def zigio3SendManyAux : List (Option Nat) → Zigio3Res Nat
  | [] => .ok 0
  | none :: _ => .err .ioFailure
  | some n :: rest =>
      match zigio3SendManyAux rest with
      | .err e => .err e
      | .ok total => .ok (n + total)

theorem zigio3SendManyAux_empty : zigio3SendManyAux [] = .ok 0 := rfl

theorem zigio3SendManyAux_head_error (rest : List (Option Nat)) :
    zigio3SendManyAux (none :: rest) = .err .ioFailure := rfl

theorem zigio3SendManyAux_all_some (counts : List Nat) :
    zigio3SendManyAux (counts.map some) = .ok counts.sum := by
  induction counts with
  | nil => rfl
  | cons n ns ih =>
    simp [zigio3SendManyAux, ih, List.sum_cons]

theorem zigio3SendManyAux_example :
    zigio3SendManyAux [some 3, some 4, some 5] = .ok 12 := by decide

theorem zigio3SendManyAux_error_after_prefix (n : Nat) (rest : List (Option Nat))
    (h : ∀ out, zigio3SendManyAux rest ≠ .ok out) :
    ∃ e, zigio3SendManyAux (some n :: rest) = .err e := by
  unfold zigio3SendManyAux
  cases hrec : zigio3SendManyAux rest with
  | err e => exact ⟨e, by simp⟩
  | ok out => exact absurd hrec (h out)

/-! ### Incoming messages, DNS responses, resolv.conf and socket checks -/

structure Zigio3IncomingMessage where
  flags : Int
  bytes : Int
deriving DecidableEq, Repr

def zigio3IncomingMessageInit (flags byteCount : Int) : Zigio3IncomingMessage :=
  { flags := flags, bytes := byteCount }

def zigio3IncomingMessageBytes (msg : Zigio3IncomingMessage) : Int := msg.bytes

theorem zigio3IncomingMessageInit_fields (flags byteCount : Int) :
    (zigio3IncomingMessageInit flags byteCount).flags = flags ∧
    (zigio3IncomingMessageInit flags byteCount).bytes = byteCount ∧
    zigio3IncomingMessageBytes (zigio3IncomingMessageInit flags byteCount) = byteCount := by
  simp [zigio3IncomingMessageInit, zigio3IncomingMessageBytes]

structure Zigio3DnsResponse where
  addresses : List (List Nat)
  index : Nat
deriving DecidableEq, Repr

def zigio3DnsResponseInit (addresses : List (List Nat)) : Zigio3DnsResponse :=
  { addresses := addresses, index := 0 }

def zigio3DnsResponseNext (r : Zigio3DnsResponse) : Option (List Nat) :=
  if r.index ≥ r.addresses.length then none
  else some (r.addresses.getD r.index [])

theorem zigio3DnsResponseInit_fields (addresses : List (List Nat)) :
    (zigio3DnsResponseInit addresses).addresses = addresses ∧
    (zigio3DnsResponseInit addresses).index = 0 := by
  simp [zigio3DnsResponseInit]

theorem zigio3DnsResponseNext_at_end (r : Zigio3DnsResponse)
    (h : r.index ≥ r.addresses.length) :
    zigio3DnsResponseNext r = none := by
  simp [zigio3DnsResponseNext, h]

theorem zigio3DnsResponseNext_example :
    zigio3DnsResponseNext { addresses := [[49], [50]], index := 0 } = some [49] ∧
    zigio3DnsResponseNext { addresses := [[49], [50]], index := 1 } = some [50] ∧
    zigio3DnsResponseNext { addresses := [[49], [50]], index := 2 } = none := by
  decide

def zigio3IsSpace (c : Nat) : Bool :=
  decide (c = 32 ∨ (9 ≤ c ∧ c ≤ 13) ∨ c = 133 ∨ c = 160 ∨ c = 5760 ∨
    (8192 ≤ c ∧ c ≤ 8202) ∨ c = 8232 ∨ c = 8233 ∨ c = 8239 ∨ c = 8287 ∨
    c = 12288)

def zigio3TrimStart : List Nat → List Nat
  | [] => []
  | c :: cs => if zigio3IsSpace c then zigio3TrimStart cs else c :: cs

def zigio3TrimEnd (s : List Nat) : List Nat :=
  (zigio3TrimStart s.reverse).reverse

def zigio3Trim (s : List Nat) : List Nat :=
  zigio3TrimEnd (zigio3TrimStart s)

def zigio3StartsWith : List Nat → List Nat → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => if a == b then zigio3StartsWith as bs else false

def zigio3NameserverPrefix : List Nat :=
  [110, 97, 109, 101, 115, 101, 114, 118, 101, 114]

def zigio3ResolvConfMaxNameservers : Nat := 3

/-- Parse at most `limit` `nameserver` entries, matching the source parser's
`servers.length() < zigio3_resolv_conf_max_nameservers()` guard. -/
def zigio3ResolvLinesLimited : Nat → List (List Nat) → List (List Nat)
  | _, [] => []
  | limit, line :: lines =>
      let t := zigio3Trim line
      if zigio3StartsWith zigio3NameserverPrefix t then
        let rest := zigio3Trim (t.drop zigio3NameserverPrefix.length)
        if rest = [] then zigio3ResolvLinesLimited limit lines
        else if limit = 0 then []
        else rest :: zigio3ResolvLinesLimited (limit - 1) lines
      else zigio3ResolvLinesLimited limit lines

def zigio3ResolvLines (lines : List (List Nat)) : List (List Nat) :=
  zigio3ResolvLinesLimited zigio3ResolvConfMaxNameservers lines

structure Zigio3ResolvConf where
  nameservers : List (List Nat)
deriving DecidableEq, Repr

def zigio3ResolvConfInit (nameservers : List (List Nat)) : Zigio3ResolvConf :=
  { nameservers := nameservers }

def zigio3ResolvConfNameservers (conf : Zigio3ResolvConf) : List (List Nat) :=
  conf.nameservers

def zigio3ResolvConfParse (content : List Nat) : Zigio3ResolvConf :=
  { nameservers := zigio3ResolvLines (splitByte 10 content) }

theorem zigio3ResolvConfInit_fields (nameservers : List (List Nat)) :
    zigio3ResolvConfNameservers (zigio3ResolvConfInit nameservers) = nameservers := rfl

theorem zigio3ResolvConfMaxNameservers_value :
    zigio3ResolvConfMaxNameservers = 3 := rfl

theorem zigio3ResolvConfParse_empty :
    zigio3ResolvConfParse [] = { nameservers := [] } := by
  decide

theorem zigio3ResolvConfParse_example_one :
    zigio3ResolvConfParse [110, 97, 109, 101, 115, 101, 114, 118, 101, 114, 32, 49, 46, 49, 46, 49, 46, 49, 10] =
      { nameservers := [[49, 46, 49, 46, 49, 46, 49]] } := by
  decide

theorem zigio3ResolvConfParse_example_comments :
    zigio3ResolvConfParse [10, 32, 32, 35, 32, 99, 111, 109, 109, 101, 110, 116, 10, 110, 97, 109, 101, 115, 101, 114, 118, 101, 114, 32, 56, 46, 56, 46, 56, 46, 56, 10] =
      { nameservers := [[56, 46, 56, 46, 56, 46, 56]] } := by
  decide

/-- `resolv_conf_parse` enforces `resolv_conf_max_nameservers()` (3): four
`nameserver` lines keep the first three entries. -/
theorem zigio3ResolvConfParse_capped :
    (zigio3ResolvConfParse [110, 97, 109, 101, 115, 101, 114, 118, 101, 114, 32, 97, 10, 110, 97, 109, 101, 115, 101, 114, 118, 101, 114, 32, 98, 10, 110, 97, 109, 101, 115, 101, 114, 118, 101, 114, 32, 99, 10, 110, 97, 109, 101, 115, 101, 114, 118, 101, 114, 32, 100, 10]).nameservers =
        [[97], [98], [99]] ∧
      zigio3ResolvConfMaxNameservers = 3 := by
  constructor
  · decide
  · rfl

def zigio3UnixAddressListenModel (path : List Nat) (backlog : Int) :
    Zigio3Res Unit :=
  if path.length = 0 then .err .invalidInput
  else if backlog ≤ 0 then .err .invalidInput
  else .err .unsupported

def zigio3UnixAddressConnectModel (path : List Nat) : Zigio3Res Unit :=
  .err .unsupported

theorem zigio3UnixAddressConnectModel_unsupported (path : List Nat) :
    zigio3UnixAddressConnectModel path = .err .unsupported := rfl

theorem zigio3UnixAddressListenModel_empty_path (backlog : Int) :
    zigio3UnixAddressListenModel [] backlog = .err .invalidInput := by
  simp [zigio3UnixAddressListenModel]

theorem zigio3UnixAddressListenModel_bad_backlog (path : List Nat) (backlog : Int)
    (hpath : path.length ≠ 0) (hbacklog : backlog ≤ 0) :
    zigio3UnixAddressListenModel path backlog = .err .invalidInput := by
  simp [zigio3UnixAddressListenModel, hpath, hbacklog]

theorem zigio3UnixAddressListenModel_valid_shape (path : List Nat) (backlog : Int)
    (hpath : path.length ≠ 0) (hbacklog : ¬ backlog ≤ 0) :
    zigio3UnixAddressListenModel path backlog = .err .unsupported := by
  simp [zigio3UnixAddressListenModel, hpath, hbacklog]

def zigio3SocketCreatePairModel : Zigio3Res (List Int) :=
  .err .unsupported
theorem zigio3SocketCreatePairModel_unsupported :
    zigio3SocketCreatePairModel = .err .unsupported := rfl

def zigio3ThreadedDup2Model (oldFd newFd : Int) : Zigio3Res Int :=
  if oldFd < 0 ∨ newFd < 0 then .err .invalidInput
  else .err .unsupported

theorem zigio3ThreadedDup2Model_negative (oldFd newFd : Int)
    (h : oldFd < 0 ∨ newFd < 0) :
    zigio3ThreadedDup2Model oldFd newFd = .err .invalidInput := by
  simp [zigio3ThreadedDup2Model, h]

theorem zigio3ThreadedDup2Model_valid_shape (oldFd newFd : Int)
    (h0 : ¬ oldFd < 0) (h1 : ¬ newFd < 0) :
    zigio3ThreadedDup2Model oldFd newFd = .err .unsupported := by
  simp [zigio3ThreadedDup2Model, h0, h1]

def zigio3ThreadedFchdirModel (fd : Int) : Zigio3Res Unit :=
  if fd < 0 then .err .invalidInput else .err .unsupported

theorem zigio3ThreadedFchdirModel_negative (fd : Int) (h : fd < 0) :
    zigio3ThreadedFchdirModel fd = .err .invalidInput := by
  simp [zigio3ThreadedFchdirModel, h]

theorem zigio3ThreadedFchdirModel_nonnegative (fd : Int) (h : ¬ fd < 0) :
    zigio3ThreadedFchdirModel fd = .err .unsupported := by
  simp [zigio3ThreadedFchdirModel, h]

def zigio3ThreadedExecveatModel (fd : Int) (path : List Nat) : Zigio3Res Int :=
  if path = [] then .err .invalidInput else .err .unsupported

theorem zigio3ThreadedExecveatModel_empty (fd : Int) :
    zigio3ThreadedExecveatModel fd [] = .err .invalidInput := by
  simp [zigio3ThreadedExecveatModel]

theorem zigio3ThreadedExecveatModel_nonempty (fd : Int) (path : List Nat)
    (h : path ≠ []) :
    zigio3ThreadedExecveatModel fd path = .err .unsupported := by
  simp [zigio3ThreadedExecveatModel, h]

def zigio3ThreadedPipe2Model : Zigio3Res (List Int) := .err .unsupported
theorem zigio3ThreadedPipe2Model_unsupported :
    zigio3ThreadedPipe2Model = .err .unsupported := rfl

def zigio3ThreadedWindowsCreatePipeModel : Zigio3Res (List Int) := .err .unsupported
theorem zigio3ThreadedWindowsCreatePipeModel_unsupported :
    zigio3ThreadedWindowsCreatePipeModel = .err .unsupported := rfl

/-! ### Directory reader reset and walkers (`zigio3.x:993-1025`) -/

structure Zigio3DirReader where
  path : List Nat
  position : Nat
deriving DecidableEq, Repr

def zigio3DirIteratorReaderBufferLen : Nat := 4096

def zigio3DirReaderReset (r : Zigio3DirReader) : Zigio3DirReader :=
  { path := r.path, position := 0 }

theorem zigio3DirIteratorReaderBufferLen_value :
    zigio3DirIteratorReaderBufferLen = 4096 := rfl

theorem zigio3DirReaderReset_fields (r : Zigio3DirReader) :
    (zigio3DirReaderReset r).path = r.path ∧
    (zigio3DirReaderReset r).position = 0 := by
  simp [zigio3DirReaderReset]

theorem zigio3DirReaderReset_idempotent (r : Zigio3DirReader) :
    zigio3DirReaderReset (zigio3DirReaderReset r) =
      zigio3DirReaderReset r := by
  cases r; simp [zigio3DirReaderReset]

structure Zigio3Walker where
  paths : List (List Nat)
  index : Nat
  depth : Nat
deriving DecidableEq, Repr

def zigio3WalkerEntryDepth (w : Zigio3Walker) : Nat := w.depth

def zigio3WalkerDeinit (_w : Zigio3Walker) : Zigio3Walker :=
  { paths := [], index := 0, depth := 0 }

def zigio3WalkerLeave (w : Zigio3Walker) : Zigio3Walker :=
  { paths := w.paths, index := w.index, depth := w.depth - 1 }

def zigio3SelectiveWalkerEnter (w : Zigio3Walker) (path : List Nat) :
    Zigio3Walker :=
  { paths := w.paths ++ [path], index := w.index, depth := w.depth + 1 }

def zigio3SelectiveWalkerLeave (w : Zigio3Walker) : Zigio3Walker :=
  zigio3WalkerLeave w

def zigio3SelectiveWalkerDeinit (_w : Zigio3Walker) : Zigio3Walker :=
  zigio3WalkerDeinit _w

theorem zigio3WalkerEntryDepth_value (w : Zigio3Walker) :
    zigio3WalkerEntryDepth w = w.depth := rfl

theorem zigio3WalkerDeinit_fields (w : Zigio3Walker) :
    (zigio3WalkerDeinit w).paths = [] ∧
    (zigio3WalkerDeinit w).index = 0 ∧
    (zigio3WalkerDeinit w).depth = 0 := by
  simp [zigio3WalkerDeinit]

theorem zigio3WalkerLeave_zero (w : Zigio3Walker) (h : w.depth = 0) :
    (zigio3WalkerLeave w).depth = 0 := by
  simp [zigio3WalkerLeave, h]

theorem zigio3WalkerLeave_positive (w : Zigio3Walker) (h : 0 < w.depth) :
    (zigio3WalkerLeave w).depth = w.depth - 1 ∧
    (zigio3WalkerLeave w).paths = w.paths ∧
    (zigio3WalkerLeave w).index = w.index := by
  simp [zigio3WalkerLeave]

theorem zigio3SelectiveWalkerEnter_fields (w : Zigio3Walker) (path : List Nat) :
    (zigio3SelectiveWalkerEnter w path).paths = w.paths ++ [path] ∧
    (zigio3SelectiveWalkerEnter w path).depth = w.depth + 1 ∧
    (zigio3SelectiveWalkerEnter w path).index = w.index := by
  simp [zigio3SelectiveWalkerEnter]

theorem zigio3SelectiveWalker_enter_leave_depth (w : Zigio3Walker) (path : List Nat) :
    (zigio3SelectiveWalkerLeave (zigio3SelectiveWalkerEnter w path)).depth =
      w.depth := by
  simp [zigio3SelectiveWalkerLeave, zigio3WalkerLeave, zigio3SelectiveWalkerEnter]

theorem zigio3SelectiveWalker_enter_leave_paths (w : Zigio3Walker) (path : List Nat) :
    (zigio3SelectiveWalkerLeave (zigio3SelectiveWalkerEnter w path)).paths =
      w.paths ++ [path] := by
  simp [zigio3SelectiveWalkerLeave, zigio3WalkerLeave, zigio3SelectiveWalkerEnter]

theorem zigio3SelectiveWalkerDeinit_fields (w : Zigio3Walker) :
    (zigio3SelectiveWalkerDeinit w).paths = [] ∧
    (zigio3SelectiveWalkerDeinit w).depth = 0 := by
  simp [zigio3SelectiveWalkerDeinit, zigio3WalkerDeinit]

/-! ### Threaded options, environment helpers, path prefixes, stat kinds and POSIX addresses -/

structure Zigio3ThreadedOptions where
  path : List Nat
  asyncLimit : Int
  copyFileRange : Bool
  fchmodat2 : Bool
  fcopyfile : Bool
  sendfile : Bool
  irqLock : Bool
deriving DecidableEq, Repr

def zigio3ThreadedDefaultModel (path : List Nat) : Zigio3ThreadedOptions :=
  { path := path, asyncLimit := 0, copyFileRange := true, fchmodat2 := true,
     fcopyfile := true, sendfile := true, irqLock := true }

def zigio3ThreadedEmpty : Zigio3ThreadedOptions :=
  { path := [], asyncLimit := 0, copyFileRange := false, fchmodat2 := false,
     fcopyfile := false, sendfile := false, irqLock := false }

structure Zigio3ThreadedState where
  options : Zigio3ThreadedOptions
  initialized : Bool
  csprngSeeded : Bool
  ioIndex : Nat
deriving DecidableEq, Repr

def zigio3ThreadedInit (options : Zigio3ThreadedOptions) : Zigio3ThreadedState :=
  { options := options, initialized := true, csprngSeeded := true, ioIndex := 1 }

def zigio3ThreadedDeinit (state : Zigio3ThreadedState) : Zigio3ThreadedState :=
  { options := state.options, initialized := false, csprngSeeded := false, ioIndex := 0 }

def zigio3ThreadedIo (state : Zigio3ThreadedState) : Zigio3Res Nat :=
  if state.initialized then .ok state.ioIndex else .err .invalidInput

def zigio3ThreadedSetAsyncLimit (state : Zigio3ThreadedState) (limit : Int) :
    Zigio3ThreadedState :=
  { state with options := { state.options with asyncLimit := limit } }

def zigio3ThreadedCsprngIsInitialized (state : Zigio3ThreadedState) : Bool :=
  state.csprngSeeded

def zigio3ThreadedDefaultPathModel : List Nat := []

theorem zigio3ThreadedDefaultModel_fields (path : List Nat) :
    (zigio3ThreadedDefaultModel path).path = path ∧
    (zigio3ThreadedDefaultModel path).asyncLimit = 0 ∧
    (zigio3ThreadedDefaultModel path).copyFileRange = true ∧
    (zigio3ThreadedDefaultModel path).fchmodat2 = true ∧
    (zigio3ThreadedDefaultModel path).fcopyfile = true ∧
    (zigio3ThreadedDefaultModel path).sendfile = true ∧
    (zigio3ThreadedDefaultModel path).irqLock = true := by
  simp [zigio3ThreadedDefaultModel]

theorem zigio3ThreadedEmpty_fields :
    zigio3ThreadedEmpty.path = [] ∧ zigio3ThreadedEmpty.asyncLimit = 0 ∧
    zigio3ThreadedEmpty.copyFileRange = false ∧ zigio3ThreadedEmpty.fchmodat2 = false ∧
    zigio3ThreadedEmpty.fcopyfile = false ∧ zigio3ThreadedEmpty.sendfile = false ∧
    zigio3ThreadedEmpty.irqLock = false := by
  simp [zigio3ThreadedEmpty]

theorem zigio3ThreadedInit_fields (options : Zigio3ThreadedOptions) :
    (zigio3ThreadedInit options).options = options ∧
    (zigio3ThreadedInit options).initialized = true ∧
    (zigio3ThreadedInit options).csprngSeeded = true ∧
    (zigio3ThreadedInit options).ioIndex = 1 := by
  simp [zigio3ThreadedInit]

theorem zigio3ThreadedDeinit_fields (state : Zigio3ThreadedState) :
    (zigio3ThreadedDeinit state).options = state.options ∧
    (zigio3ThreadedDeinit state).initialized = false ∧
    (zigio3ThreadedDeinit state).csprngSeeded = false ∧
    (zigio3ThreadedDeinit state).ioIndex = 0 := by
  simp [zigio3ThreadedDeinit]

theorem zigio3ThreadedIo_init (options : Zigio3ThreadedOptions) :
    zigio3ThreadedIo (zigio3ThreadedInit options) = .ok 1 := by
  simp [zigio3ThreadedIo, zigio3ThreadedInit]

theorem zigio3ThreadedIo_deinit (state : Zigio3ThreadedState) :
    zigio3ThreadedIo (zigio3ThreadedDeinit state) = .err .invalidInput := by
  simp [zigio3ThreadedIo, zigio3ThreadedDeinit]

theorem zigio3ThreadedIo_uninitialized (state : Zigio3ThreadedState)
    (h : state.initialized = false) :
    zigio3ThreadedIo state = .err .invalidInput := by
  simp [zigio3ThreadedIo, h]

theorem zigio3ThreadedIo_initialized (state : Zigio3ThreadedState)
    (h : state.initialized = true) :
    zigio3ThreadedIo state = .ok state.ioIndex := by
  simp [zigio3ThreadedIo, h]

theorem zigio3ThreadedSetAsyncLimit_fields (state : Zigio3ThreadedState)
    (limit : Int) :
    (zigio3ThreadedSetAsyncLimit state limit).options.asyncLimit = limit ∧
    (zigio3ThreadedSetAsyncLimit state limit).options.path = state.options.path ∧
    (zigio3ThreadedSetAsyncLimit state limit).options.copyFileRange =
      state.options.copyFileRange ∧
    (zigio3ThreadedSetAsyncLimit state limit).options.fchmodat2 =
      state.options.fchmodat2 ∧
    (zigio3ThreadedSetAsyncLimit state limit).options.fcopyfile =
      state.options.fcopyfile ∧
    (zigio3ThreadedSetAsyncLimit state limit).options.sendfile =
      state.options.sendfile ∧
    (zigio3ThreadedSetAsyncLimit state limit).options.irqLock =
      state.options.irqLock ∧
    (zigio3ThreadedSetAsyncLimit state limit).initialized = state.initialized ∧
    (zigio3ThreadedSetAsyncLimit state limit).csprngSeeded = state.csprngSeeded ∧
    (zigio3ThreadedSetAsyncLimit state limit).ioIndex = state.ioIndex := by
  simp [zigio3ThreadedSetAsyncLimit]

theorem zigio3ThreadedSetAsyncLimit_idempotent (state : Zigio3ThreadedState)
    (limit : Int) :
    zigio3ThreadedSetAsyncLimit (zigio3ThreadedSetAsyncLimit state limit) limit =
      zigio3ThreadedSetAsyncLimit state limit := by
  cases state
  simp [zigio3ThreadedSetAsyncLimit]

theorem zigio3ThreadedCsprng_is_initialized (state : Zigio3ThreadedState) :
    zigio3ThreadedCsprngIsInitialized state = state.csprngSeeded := rfl

def zigio3CountPresent (present : List Nat → Bool) : List (List Nat) → Nat
  | [] => 0
  | name :: rest => (if present name then 1 else 0) + zigio3CountPresent present rest

structure Zigio3ThreadedEnviron where
  count : Nat
deriving DecidableEq, Repr

def zigio3ThreadedEnvironEmpty : Zigio3ThreadedEnviron := { count := 0 }

def zigio3ThreadedEnvironScan (present : List Nat → Bool)
    (names : List (List Nat)) : Zigio3ThreadedEnviron :=
  { count := zigio3CountPresent present names }

theorem zigio3CountPresent_le_length (present : List Nat → Bool)
    (names : List (List Nat)) :
    zigio3CountPresent present names ≤ names.length := by
  induction names with
  | nil => simp [zigio3CountPresent]
  | cons name rest ih =>
    unfold zigio3CountPresent
    by_cases h : present name = true <;> simp [h] <;> omega

theorem zigio3CountPresent_all (present : List Nat → Bool)
    (names : List (List Nat))
    (h : ∀ n ∈ names, present n = true) :
    zigio3CountPresent present names = names.length := by
  induction names with
  | nil => simp [zigio3CountPresent]
  | cons name rest ih =>
    have hname : present name = true := h name (by simp)
    have hrest : ∀ n ∈ rest, present n = true := by
      intro n hn; exact h n (by simp [hn])
    simp [zigio3CountPresent, hname, ih hrest]
    omega

theorem zigio3CountPresent_none (present : List Nat → Bool)
    (names : List (List Nat))
    (h : ∀ n ∈ names, present n = false) :
    zigio3CountPresent present names = 0 := by
  induction names with
  | nil => simp [zigio3CountPresent]
  | cons name rest ih =>
    have hname : present name = false := h name (by simp)
    have hrest : ∀ n ∈ rest, present n = false := by
      intro n hn; exact h n (by simp [hn])
    simp [zigio3CountPresent, hname, ih hrest]

theorem zigio3ThreadedEnvironScan_le (present : List Nat → Bool)
    (names : List (List Nat)) :
    (zigio3ThreadedEnvironScan present names).count ≤ names.length :=
  zigio3CountPresent_le_length present names

theorem zigio3ThreadedEnvironEmpty_count :
    zigio3ThreadedEnvironEmpty.count = 0 := rfl

def zigio3ReplaceByte (from_ to : Nat) : List Nat → List Nat
  | [] => []
  | c :: cs =>
      if c = from_ then to :: zigio3ReplaceByte from_ to cs
      else c :: zigio3ReplaceByte from_ to cs

theorem zigio3ReplaceByte_length (from_ to : Nat) (xs : List Nat) :
    (zigio3ReplaceByte from_ to xs).length = xs.length := by
  induction xs with
  | nil => rfl
  | cons c cs ih =>
    unfold zigio3ReplaceByte
    by_cases h : c = from_ <;> simp [h, ih]

theorem zigio3ReplaceByte_no_from (from_ to : Nat) (xs : List Nat)
    (h : from_ ∉ xs) :
    zigio3ReplaceByte from_ to xs = xs := by
  induction xs with
  | nil => rfl
  | cons c cs ih =>
    have hc : c ≠ from_ := fun hc => h (by simp [hc])
    have hcs : from_ ∉ cs := fun hm => h (by simp [hm])
    simp [zigio3ReplaceByte, hc, ih hcs]

theorem zigio3ReplaceByte_eliminates (from_ to : Nat) (xs : List Nat)
    (hne : from_ ≠ to) :
    from_ ∉ zigio3ReplaceByte from_ to xs := by
  induction xs with
  | nil => simp [zigio3ReplaceByte]
  | cons c cs ih =>
    unfold zigio3ReplaceByte
    by_cases h : c = from_
    · simp only [h, if_pos]
      simp [hne, ih]
    · simp only [if_neg h]
      have hnc : from_ ≠ c := by intro hc; exact h hc.symm
      simp [hnc, ih]

theorem zigio3ReplaceByte_idempotent (from_ to : Nat) (xs : List Nat)
    (hne : from_ ≠ to) :
    zigio3ReplaceByte from_ to (zigio3ReplaceByte from_ to xs) =
      zigio3ReplaceByte from_ to xs := by
  exact zigio3ReplaceByte_no_from from_ to _ (zigio3ReplaceByte_eliminates from_ to xs hne)

def zigio3ThreadedPathToPosix (path : List Nat) : List Nat :=
  zigio3ReplaceByte 92 47 path

theorem zigio3ThreadedPathToPosix_length (path : List Nat) :
    (zigio3ThreadedPathToPosix path).length = path.length :=
  zigio3ReplaceByte_length 92 47 path

theorem zigio3ThreadedPathToPosix_no_backslash (path : List Nat) :
    92 ∉ zigio3ThreadedPathToPosix path :=
  zigio3ReplaceByte_eliminates 92 47 path (by decide)

theorem zigio3ThreadedPathToPosix_no_change (path : List Nat) (h : 92 ∉ path) :
    zigio3ThreadedPathToPosix path = path :=
  zigio3ReplaceByte_no_from 92 47 path h

theorem zigio3ThreadedPathToPosix_example :
    zigio3ThreadedPathToPosix [97, 92, 98, 92, 99] = [97, 47, 98, 47, 99] := by
  decide

def zigio3PrefixedFilePrefix : List Nat := [92, 92, 63, 92]

def zigio3ThreadedSliceToPrefixedFileWModel (path : List Nat) : List Nat :=
  zigio3PrefixedFilePrefix ++ zigio3ThreadedPathToPosix path

def zigio3ThreadedWToPrefixedFileWModel (path : List Nat) : List Nat :=
  zigio3ThreadedSliceToPrefixedFileWModel path

theorem zigio3StartsWith_append_self : ∀ (pref rest : List Nat),
    zigio3StartsWith pref (pref ++ rest) = true
  | [], _ => rfl
  | a :: as, rest => by
      simp [zigio3StartsWith, zigio3StartsWith_append_self as rest]

theorem zigio3ThreadedSliceToPrefixedFileWModel_length (path : List Nat) :
    (zigio3ThreadedSliceToPrefixedFileWModel path).length = 4 + path.length := by
  simp [zigio3ThreadedSliceToPrefixedFileWModel, zigio3PrefixedFilePrefix,
    zigio3ThreadedPathToPosix_length]
  omega

theorem zigio3ThreadedSliceToPrefixedFileWModel_starts_with (path : List Nat) :
    zigio3StartsWith zigio3PrefixedFilePrefix
      (zigio3ThreadedSliceToPrefixedFileWModel path) = true := by
  unfold zigio3ThreadedSliceToPrefixedFileWModel
  exact zigio3StartsWith_append_self zigio3PrefixedFilePrefix _

theorem zigio3ThreadedWToPrefixedFileWModel_eq (path : List Nat) :
    zigio3ThreadedWToPrefixedFileWModel path =
      zigio3ThreadedSliceToPrefixedFileWModel path := rfl

/-! ### statx kinds, file stats, POSIX address helpers -/

def zigio3DirectoryString : List Nat := [100, 105, 114, 101, 99, 116, 111, 114, 121]
def zigio3FileString : List Nat := [102, 105, 108, 101]
def zigio3SymLinkString : List Nat := [115, 121, 109, 95, 108, 105, 110, 107]
def zigio3CharDeviceString : List Nat := [99, 104, 97, 114, 97, 99, 116, 101, 114, 95, 100, 101, 118, 105, 99, 101]
def zigio3BlockDeviceString : List Nat := [98, 108, 111, 99, 107, 95, 100, 101, 118, 105, 99, 101]
def zigio3NamedPipeString : List Nat := [110, 97, 109, 101, 100, 95, 112, 105, 112, 101]
def zigio3UnixSocketString : List Nat := [117, 110, 105, 120, 95, 100, 111, 109, 97, 105, 110, 95, 115, 111, 99, 107, 101, 116]
def zigio3UnknownString : List Nat := [117, 110, 107, 110, 111, 119, 110]

def zigio3StatxKind (mode : Nat) : List Nat :=
  let kindBits := mode &&& 61440
  if kindBits = 16384 then zigio3DirectoryString
  else if kindBits = 32768 then zigio3FileString
  else if kindBits = 40960 then zigio3SymLinkString
  else if kindBits = 8192 then zigio3CharDeviceString
  else if kindBits = 24576 then zigio3BlockDeviceString
  else if kindBits = 4096 then zigio3NamedPipeString
  else if kindBits = 49152 then zigio3UnixSocketString
  else zigio3UnknownString

theorem zigio3StatxKind_examples :
    zigio3StatxKind 16384 = zigio3DirectoryString ∧
    zigio3StatxKind 32768 = zigio3FileString ∧
    zigio3StatxKind 40960 = zigio3SymLinkString ∧
    zigio3StatxKind 8192 = zigio3CharDeviceString ∧
    zigio3StatxKind 24576 = zigio3BlockDeviceString ∧
    zigio3StatxKind 4096 = zigio3NamedPipeString ∧
    zigio3StatxKind 49152 = zigio3UnixSocketString ∧
    zigio3StatxKind 0 = zigio3UnknownString := by
  decide

theorem zigio3StatxKind_directory (mode : Nat) (h : mode &&& 61440 = 16384) :
    zigio3StatxKind mode = zigio3DirectoryString := by
  simp [zigio3StatxKind, h]

theorem zigio3StatxKind_file (mode : Nat) (h : mode &&& 61440 = 32768) :
    zigio3StatxKind mode = zigio3FileString := by
  simp [zigio3StatxKind, h]

structure Zigio3FileStat where
  inode : Nat
  nlink : Nat
  size : Int
  permissions : Nat
  kind : List Nat
  hasAtime : Bool
  atime : Int
  mtime : Int
  ctime : Int
  blockSize : Nat
deriving DecidableEq, Repr

def zigio3ThreadedStatFromLinux (size : Int) (mode : Nat) (mtimeNs : Int) :
    Zigio3FileStat :=
  { inode := 0, nlink := 1, size := size, permissions := mode,
     kind := zigio3StatxKind mode, hasAtime := false, atime := 0,
     mtime := mtimeNs, ctime := 0, blockSize := 4096 }

def zigio3ThreadedStatFromPosix (size : Int) (mode : Nat) (mtimeNs : Int) :
    Zigio3FileStat :=
  zigio3ThreadedStatFromLinux size mode mtimeNs

theorem zigio3ThreadedStatFromLinux_fields (size : Int) (mode : Nat) (mtimeNs : Int) :
    (zigio3ThreadedStatFromLinux size mode mtimeNs).inode = 0 ∧
    (zigio3ThreadedStatFromLinux size mode mtimeNs).nlink = 1 ∧
    (zigio3ThreadedStatFromLinux size mode mtimeNs).size = size ∧
    (zigio3ThreadedStatFromLinux size mode mtimeNs).permissions = mode ∧
    (zigio3ThreadedStatFromLinux size mode mtimeNs).kind = zigio3StatxKind mode ∧
    (zigio3ThreadedStatFromLinux size mode mtimeNs).hasAtime = false ∧
    (zigio3ThreadedStatFromLinux size mode mtimeNs).mtime = mtimeNs ∧
    (zigio3ThreadedStatFromLinux size mode mtimeNs).blockSize = 4096 := by
  simp [zigio3ThreadedStatFromLinux]

theorem zigio3ThreadedStatFromPosix_eq (size : Int) (mode : Nat) (mtimeNs : Int) :
    zigio3ThreadedStatFromPosix size mode mtimeNs =
      zigio3ThreadedStatFromLinux size mode mtimeNs := rfl

def zigio3ThreadedLinuxStatxCheck (kind : List Nat) : Bool :=
  kind == zigio3FileString || kind == zigio3DirectoryString ||
    kind == zigio3SymLinkString

theorem zigio3ThreadedLinuxStatxCheck_values :
    zigio3ThreadedLinuxStatxCheck zigio3FileString = true ∧
    zigio3ThreadedLinuxStatxCheck zigio3DirectoryString = true ∧
    zigio3ThreadedLinuxStatxCheck zigio3SymLinkString = true ∧
    zigio3ThreadedLinuxStatxCheck zigio3NamedPipeString = false ∧
    zigio3ThreadedLinuxStatxCheck zigio3UnknownString = false := by
  decide

def zigio3ThreadedLinuxStatxRequest (size : Int) : Int :=
  if size < 0 then 0 else size

theorem zigio3ThreadedLinuxStatxRequest_negative (size : Int) (h : size < 0) :
    zigio3ThreadedLinuxStatxRequest size = 0 := by
  simp [zigio3ThreadedLinuxStatxRequest, h]

theorem zigio3ThreadedLinuxStatxRequest_nonnegative (size : Int) (h : ¬ size < 0) :
    zigio3ThreadedLinuxStatxRequest size = size := by
  simp [zigio3ThreadedLinuxStatxRequest, h]

def zigio3ThreadedPosixAddressFamily (isV6 : Bool) : Int :=
  if isV6 then 10 else 2

theorem zigio3ThreadedPosixAddressFamily_v6 :
    zigio3ThreadedPosixAddressFamily true = 10 := by decide
theorem zigio3ThreadedPosixAddressFamily_v4 :
    zigio3ThreadedPosixAddressFamily false = 2 := by decide

def zigio3ThreadedPosixSocketModeProtocol (stream : Bool) : Nat × Nat :=
  if stream then (1, 6) else (2, 17)

theorem zigio3ThreadedPosixSocketModeProtocol_values :
    zigio3ThreadedPosixSocketModeProtocol true = (1, 6) ∧
    zigio3ThreadedPosixSocketModeProtocol false = (2, 17) := by
  decide

structure Zigio2IpAddress where
  isV6 : Bool
  ip4 : Zigio2Ip4Address
  ip6 : Zigio2Ip6Address
deriving DecidableEq, Repr

def zigio3ThreadedPadTo16 (bs : List Nat) : List Nat :=
  bs ++ List.replicate (16 - bs.length) 0

theorem zigio3ThreadedPadTo16_length (bs : List Nat) :
    bs.length ≤ (zigio3ThreadedPadTo16 bs).length ∧
      16 ≤ (zigio3ThreadedPadTo16 bs).length := by
  unfold zigio3ThreadedPadTo16
  simp only [List.length_append, List.length_replicate]
  constructor <;> omega

def zigio3ThreadedAddressFromPosix : List Nat → Int → Zigio2IpAddress
  | [a, b, c, d], port =>
      { isV6 := false,
         ip4 := { bytes := [a, b, c, d], port := port },
         ip6 := { bytes := zigio2Ip6FromIp4Bytes a b c d, port := port,
                   flow := 0, interfaceIndex := 0 } }
  | bs, port =>
      { isV6 := true,
         ip4 := { bytes := [0, 0, 0, 0], port := port },
         ip6 := { bytes := zigio3ThreadedPadTo16 bs, port := port,
                   flow := 0, interfaceIndex := 0 } }

def zigio3ThreadedAddressToPosix (addr : Zigio2IpAddress) : List Nat × Int :=
  if addr.isV6 then (addr.ip6.bytes, addr.ip6.port)
  else (addr.ip4.bytes, addr.ip4.port)

theorem zigio3ThreadedAddressToPosix_v6 (addr : Zigio2IpAddress)
    (h : addr.isV6 = true) :
    zigio3ThreadedAddressToPosix addr = (addr.ip6.bytes, addr.ip6.port) := by
  simp [zigio3ThreadedAddressToPosix, h]

theorem zigio3ThreadedAddressToPosix_v4 (addr : Zigio2IpAddress)
    (h : addr.isV6 = false) :
    zigio3ThreadedAddressToPosix addr = (addr.ip4.bytes, addr.ip4.port) := by
  simp [zigio3ThreadedAddressToPosix, h]

theorem zigio3ThreadedAddressFromPosix_four (a b c d : Nat) (port : Int) :
    let addr := zigio3ThreadedAddressFromPosix [a, b, c, d] port
    addr.isV6 = false ∧
    addr.ip4.bytes = [a, b, c, d] ∧
    addr.ip4.port = port ∧
    addr.ip6.bytes = zigio2Ip6FromIp4Bytes a b c d ∧
    zigio3ThreadedAddressToPosix addr = ([a, b, c, d], port) := by
  simp [zigio3ThreadedAddressFromPosix, zigio3ThreadedAddressToPosix]

theorem zigio3ThreadedAddressFromPosix_pads (bs : List Nat) (port : Int)
    (h : bs.length ≠ 4) :
    let addr := zigio3ThreadedAddressFromPosix bs port
    addr.isV6 = true ∧
    addr.ip6.bytes = zigio3ThreadedPadTo16 bs ∧
    addr.ip4.bytes = [0, 0, 0, 0] ∧
    zigio3ThreadedAddressToPosix addr = (zigio3ThreadedPadTo16 bs, port) := by
  -- `bs.length ≠ 4` rules out the four-element pattern; split by list shape.
  match bs with
  | [] =>
      simp [zigio3ThreadedAddressFromPosix, zigio3ThreadedAddressToPosix]
  | [a] =>
      simp [zigio3ThreadedAddressFromPosix, zigio3ThreadedAddressToPosix]
  | [a, b] =>
      simp [zigio3ThreadedAddressFromPosix, zigio3ThreadedAddressToPosix]
  | [a, b, c] =>
      simp [zigio3ThreadedAddressFromPosix, zigio3ThreadedAddressToPosix]
  | a :: b :: c :: d :: rest =>
      cases rest with
      | nil => exact absurd rfl h
      | cons x xs =>
          simp [zigio3ThreadedAddressFromPosix, zigio3ThreadedAddressToPosix]

def zigio3ThreadedNanosecondsFromPosix (seconds nanoseconds : Nat) : Nat :=
  seconds * 1000000000 + nanoseconds

structure Zigio3Timestamp where
  nanoseconds : Nat
  clock : List Nat
deriving DecidableEq, Repr

def zigio3RealtimeClock : List Nat := [114, 101, 97, 108, 116, 105, 109, 101]

def zigio3ThreadedTimestampFromPosix (seconds nanoseconds : Nat) : Zigio3Timestamp :=
  { nanoseconds := zigio3ThreadedNanosecondsFromPosix seconds nanoseconds,
     clock := zigio3RealtimeClock }

def zigio3ThreadedSetTimestampToPosix (timestamp : Zigio3Timestamp) : Nat × Nat :=
  (timestamp.nanoseconds / 1000000000, timestamp.nanoseconds % 1000000000)

theorem zigio3ThreadedTimestampFromPosix_fields (seconds nanoseconds : Nat) :
    (zigio3ThreadedTimestampFromPosix seconds nanoseconds).nanoseconds =
      seconds * 1000000000 + nanoseconds ∧
    (zigio3ThreadedTimestampFromPosix seconds nanoseconds).clock =
      zigio3RealtimeClock := by
  simp [zigio3ThreadedTimestampFromPosix, zigio3ThreadedNanosecondsFromPosix]

theorem zigio3ThreadedSetTimestampToPosix_reconstruct (timestamp : Zigio3Timestamp) :
    (zigio3ThreadedSetTimestampToPosix timestamp).1 * 1000000000 +
        (zigio3ThreadedSetTimestampToPosix timestamp).2 =
      timestamp.nanoseconds := by
  unfold zigio3ThreadedSetTimestampToPosix
  dsimp only
  have h := Nat.div_add_mod timestamp.nanoseconds 1000000000
  rw [Nat.mul_comm] at h
  exact h

def zigio3MonotonicClock : List Nat := [109, 111, 110, 111, 116, 111, 110, 105, 99]
def zigio3BoottimeClock : List Nat := [98, 111, 111, 116, 116, 105, 109, 101]

def zigio3ThreadedClockToPosix (clock : List Nat) : Int :=
  if clock = zigio3MonotonicClock then 1
  else if clock = zigio3BoottimeClock then 7
  else 0

theorem zigio3ThreadedClockToPosix_values :
    zigio3ThreadedClockToPosix zigio3MonotonicClock = 1 ∧
    zigio3ThreadedClockToPosix zigio3BoottimeClock = 7 ∧
    zigio3ThreadedClockToPosix zigio3RealtimeClock = 0 := by
  decide

theorem zigio3ThreadedClockToPosix_other (clock : List Nat)
    (h1 : clock ≠ zigio3MonotonicClock) (h2 : clock ≠ zigio3BoottimeClock) :
    zigio3ThreadedClockToPosix clock = 0 := by
  simp [zigio3ThreadedClockToPosix, h1, h2]

def zigio3ThreadedWaitForApcOrAlert (timeoutMs : Int) : Bool := false
theorem zigio3ThreadedWaitForApcOrAlert_false (timeoutMs : Int) :
    zigio3ThreadedWaitForApcOrAlert timeoutMs = false := rfl

def zigio3ThreadedRecoverableOsBugDetected (code : Int) : Bool :=
  code == 11 || code == 4

theorem zigio3ThreadedRecoverableOsBugDetected_values :
    zigio3ThreadedRecoverableOsBugDetected 11 = true ∧
    zigio3ThreadedRecoverableOsBugDetected 4 = true ∧
    zigio3ThreadedRecoverableOsBugDetected 0 = false ∧
    zigio3ThreadedRecoverableOsBugDetected 22 = false := by
  decide

def zigio3ThreadedSocketFlagsUnsupported (flags : Nat) : Bool :=
  (flags &&& 16) != 0

theorem zigio3ThreadedSocketFlagsUnsupported_examples :
    zigio3ThreadedSocketFlagsUnsupported 16 = true ∧
    zigio3ThreadedSocketFlagsUnsupported 15 = false ∧
    zigio3ThreadedSocketFlagsUnsupported 17 = true := by
  decide

def zigio3ThreadedApcAlign (value : Nat) : Nat := ((value + 16 - 1) / 16) * 16

theorem zigio3ThreadedApcAlign_ge (value : Nat) :
    value ≤ zigio3ThreadedApcAlign value := by
  unfold zigio3ThreadedApcAlign
  have hmod := Nat.mod_lt value (by decide : 0 < 16)
  omega

theorem zigio3ThreadedApcAlign_mod_sixteen (value : Nat) :
    zigio3ThreadedApcAlign value % 16 = 0 := by
  unfold zigio3ThreadedApcAlign
  have hmod := Nat.mod_lt value (by decide : 0 < 16)
  omega

theorem zigio3ThreadedApcAlign_idempotent (value : Nat) :
    zigio3ThreadedApcAlign (zigio3ThreadedApcAlign value) =
      zigio3ThreadedApcAlign value := by
  unfold zigio3ThreadedApcAlign
  have hmod := Nat.mod_lt value (by decide : 0 < 16)
  omega

def zigio3ThreadedMaxIovecsLen : Nat := 1024
def zigio3ThreadedSplatBufferSize : Nat := 4096
def zigio3ThreadedCsprngSeedLen : Nat := 32
def zigio3ThreadedCsprngUninitialized : Bool := false
def zigio3ThreadedGlobalSingleThreaded_value : Bool := false
def zigio3ThreadedUseCopyFileRangeDefault : Bool := true
def zigio3ThreadedUseFchmodat2Default : Bool := true
def zigio3ThreadedUseFcopyfileDefault : Bool := true
def zigio3ThreadedUseSendfileDefault : Bool := true

theorem zigio3ThreadedConstants_values :
    zigio3ThreadedMaxIovecsLen = 1024 ∧
    zigio3ThreadedSplatBufferSize = 4096 ∧
    zigio3ThreadedCsprngSeedLen = 32 ∧
    zigio3ThreadedCsprngUninitialized = false ∧
    zigio3ThreadedGlobalSingleThreaded_value = false ∧
    zigio3ThreadedUseCopyFileRangeDefault = true ∧
    zigio3ThreadedUseFchmodat2Default = true ∧
    zigio3ThreadedUseFcopyfileDefault = true ∧
    zigio3ThreadedUseSendfileDefault = true := by
  decide

def zigio3NetCmsgLen (dataLen : Nat) : Nat := zigio3CmsgLen dataLen
theorem zigio3NetCmsgLen_eq (dataLen : Nat) :
    zigio3NetCmsgLen dataLen = zigio3CmsgLen dataLen := rfl

def zigio3LockedStderrClear : List Nat := [27, 91, 50, 75, 27, 91, 49, 71]
theorem zigio3LockedStderrClear_value :
    zigio3LockedStderrClear = [27, 91, 50, 75, 27, 91, 49, 71] := rfl

def zigio3LockedStderrTerminal (isWindows : Bool) : List Nat :=
  if isWindows then [119, 105, 110, 100, 111, 119, 115] else [112, 111, 115, 105, 120]

def zigio3TerminalModeDetect (isWindows : Bool) : List Nat :=
  if isWindows then [119, 105, 110, 100, 111, 119, 115] else [97, 110, 115, 105]

theorem zigio3LockedStderrTerminal_branches :
    zigio3LockedStderrTerminal true = [119, 105, 110, 100, 111, 119, 115] ∧
    zigio3LockedStderrTerminal false = [112, 111, 115, 105, 120] := by decide

theorem zigio3TerminalModeDetect_branches :
    zigio3TerminalModeDetect true = [119, 105, 110, 100, 111, 119, 115] ∧
    zigio3TerminalModeDetect false = [97, 110, 115, 105] := by decide

def zigio3TerminalSetColor (red green blue : Nat) : List Nat :=
  [27, 91, 51, 56, 59, 50, 59] ++ decDigits red ++ [59] ++
    decDigits green ++ [59] ++ decDigits blue ++ [109]

theorem zigio3TerminalSetColor_example :
    zigio3TerminalSetColor 1 2 3 =
      [27, 91, 51, 56, 59, 50, 59, 49, 59, 50, 59, 51, 109] := by
  simp [zigio3TerminalSetColor, decDigits, decDigitsAux]

def zigio3TimestampFormatNumber (value : Nat) : List Nat := decDigits value

def zigio3TimestampWithClock (nanoseconds : Nat) (clock : List Nat) : List Nat :=
  clock ++ [58] ++ decDigits nanoseconds

theorem zigio3TimestampFormatNumber_zero :
    zigio3TimestampFormatNumber 0 = [48] := rfl

theorem zigio3TimestampFormatNumber_example :
    zigio3TimestampFormatNumber 42 = [52, 50] := by
  simp [zigio3TimestampFormatNumber, decDigits, decDigitsAux]

theorem zigio3TimestampWithClock_prefix (nanoseconds : Nat) (clock : List Nat) :
    zigio3TimestampWithClock nanoseconds clock =
      clock ++ [58] ++ decDigits nanoseconds := rfl

theorem zigio3TimestampWithClock_example :
    zigio3TimestampWithClock 42 zigio3MonotonicClock =
      zigio3MonotonicClock ++ [58, 52, 50] := by
  simp [zigio3TimestampWithClock, decDigits, decDigitsAux]






/-! ## W6: io buffered reader refill loop -/

structure W6BufReadResult where
  output : List Nat
  state : BufReaderState
  chunks : List (List Nat)
deriving DecidableEq, Repr

theorem w6IoBufferedRead_length_le (st : BufReaderState) (m : Nat)
    (refill : List Nat) :
    (ioBufferedRead st m refill).1.length ≤ m := by
  unfold ioBufferedRead
  by_cases h : st.position < st.buffer.length
  · rw [if_pos h]
    dsimp only
    have h1 := length_take_le (st.buffer.drop st.position)
      (if m > st.buffer.length - st.position then st.buffer.length - st.position else m)
    have h2 := if_gt_le_left m (st.buffer.length - st.position)
    omega
  · rw [if_neg h]
    dsimp only
    have h1 := length_take_le refill (if m > refill.length then refill.length else m)
    have h2 := if_gt_le_left m refill.length
    omega

theorem w6IoBufferedRead_buffered_conserves (st : BufReaderState) (m : Nat)
    (refill : List Nat) (h : st.position < st.buffer.length) :
    (ioBufferedRead st m refill).1 ++
        (ioBufferedRead st m refill).2.buffer.drop
          (ioBufferedRead st m refill).2.position =
      st.buffer.drop st.position := by
  unfold ioBufferedRead
  rw [if_pos h]
  dsimp only
  let take := if m > st.buffer.length - st.position then
    st.buffer.length - st.position else m
  change (st.buffer.drop st.position).take take ++
      st.buffer.drop (st.position + take) = st.buffer.drop st.position
  rw [← List.drop_drop (i := take) (j := st.position)]
  exact List.take_append_drop take (st.buffer.drop st.position)

theorem w6IoBufferedRead_refill_conserves (st : BufReaderState) (m : Nat)
    (data : List Nat) (h : ¬ st.position < st.buffer.length) :
    (ioBufferedRead st m data).1 ++
        (ioBufferedRead st m data).2.buffer.drop
          (ioBufferedRead st m data).2.position = data := by
  unfold ioBufferedRead
  rw [if_neg h]
  dsimp only
  exact List.take_append_drop (if m > data.length then data.length else m) data

theorem w6IoBufferedRead_refill_output_nil (st : BufReaderState) (m : Nat)
    (data : List Nat) (hm : m ≠ 0) (h : ¬ st.position < st.buffer.length)
    (hout : (ioBufferedRead st m data).1 = []) : data = [] := by
  cases data with
  | nil => rfl
  | cons b bs =>
      exfalso
      have hstep := ioBufferedRead_refill_prefix st m (b :: bs) h
      have hlen0 : (if m > (b :: bs).length then (b :: bs).length else m) = 0 := by
        have ho := hstep.2.2.1
        rw [hout] at ho
        simp only [List.length_nil] at ho
        omega
      by_cases hgt : m > (b :: bs).length
      · rw [if_pos hgt] at hlen0
        simp at hlen0
      · rw [if_neg hgt] at hlen0
        exact absurd hlen0 hm

def w6BufReaderLoop (fuel maxBytes : Nat) (st : BufReaderState)
    (chunks : List (List Nat)) : W6BufReadResult :=
  match fuel with
  | 0 => { output := [], state := st, chunks := chunks }
  | f + 1 =>
      if maxBytes = 0 then { output := [], state := st, chunks := chunks }
      else if st.position < st.buffer.length then
        let r := ioBufferedRead st maxBytes []
        let rest := w6BufReaderLoop f (maxBytes - r.1.length) r.2 chunks
        { output := r.1 ++ rest.output, state := rest.state, chunks := rest.chunks }
      else
        match chunks with
        | [] => { output := [], state := st, chunks := [] }
        | c :: cs =>
            let r := ioBufferedRead st maxBytes c
            if r.1 = [] then
              w6BufReaderLoop f maxBytes r.2 cs
            else
              let rest := w6BufReaderLoop f (maxBytes - r.1.length) r.2 cs
              { output := r.1 ++ rest.output, state := rest.state,
                chunks := rest.chunks }

theorem w6BufReaderLoop_output_length_le (fuel maxBytes : Nat)
    (st : BufReaderState) (chunks : List (List Nat)) :
    (w6BufReaderLoop fuel maxBytes st chunks).output.length ≤ maxBytes := by
  induction fuel generalizing maxBytes st chunks with
  | zero => simp [w6BufReaderLoop]
  | succ f ih =>
      unfold w6BufReaderLoop
      by_cases hm : maxBytes = 0
      · simp [hm]
      · rw [if_neg hm]
        by_cases hpos : st.position < st.buffer.length
        · rw [if_pos hpos]
          dsimp only
          have hlen := w6IoBufferedRead_length_le st maxBytes []
          have hrec := ih (maxBytes - (ioBufferedRead st maxBytes []).1.length)
            (ioBufferedRead st maxBytes []).2 chunks
          simp only [List.length_append]
          omega
        · rw [if_neg hpos]
          cases chunks with
          | nil => simp
          | cons c cs =>
              dsimp only
              by_cases hempty : (ioBufferedRead st maxBytes c).1 = []
              · rw [if_pos hempty]
                exact ih maxBytes (ioBufferedRead st maxBytes c).2 cs
              · rw [if_neg hempty]
                have hlen := w6IoBufferedRead_length_le st maxBytes c
                have hrec := ih
                  (maxBytes - (ioBufferedRead st maxBytes c).1.length)
                  (ioBufferedRead st maxBytes c).2 cs
                simp only [List.length_append]
                omega

theorem w6BufReaderLoop_position_le (fuel maxBytes : Nat)
    (st : BufReaderState) (chunks : List (List Nat))
    (hpos : st.position ≤ st.buffer.length) :
    (w6BufReaderLoop fuel maxBytes st chunks).state.position ≤
      (w6BufReaderLoop fuel maxBytes st chunks).state.buffer.length := by
  induction fuel generalizing maxBytes st chunks with
  | zero => simpa [w6BufReaderLoop] using hpos
  | succ f ih =>
      unfold w6BufReaderLoop
      by_cases hm : maxBytes = 0
      · simp [hm, hpos]
      · rw [if_neg hm]
        by_cases hlt : st.position < st.buffer.length
        · rw [if_pos hlt]
          dsimp only
          exact ih (maxBytes - (ioBufferedRead st maxBytes []).1.length)
            (ioBufferedRead st maxBytes []).2 chunks
            (ioBufferedRead_position_bound st maxBytes [] hpos)
        · rw [if_neg hlt]
          cases chunks with
          | nil => simp [hpos]
          | cons c cs =>
              dsimp only
              by_cases hempty : (ioBufferedRead st maxBytes c).1 = []
              · rw [if_pos hempty]
                exact ih maxBytes (ioBufferedRead st maxBytes c).2 cs
                  (ioBufferedRead_position_bound st maxBytes c hpos)
              · rw [if_neg hempty]
                exact ih (maxBytes - (ioBufferedRead st maxBytes c).1.length)
                  (ioBufferedRead st maxBytes c).2 cs
                  (ioBufferedRead_position_bound st maxBytes c hpos)

theorem w6BufReaderLoop_conserves (fuel maxBytes : Nat)
    (st : BufReaderState) (chunks : List (List Nat))
    (hpos : st.position ≤ st.buffer.length) :
    (w6BufReaderLoop fuel maxBytes st chunks).output.length +
        ((w6BufReaderLoop fuel maxBytes st chunks).state.buffer.length -
          (w6BufReaderLoop fuel maxBytes st chunks).state.position) +
        (w6BufReaderLoop fuel maxBytes st chunks).chunks.flatten.length =
      (st.buffer.length - st.position) + chunks.flatten.length := by
  induction fuel generalizing maxBytes st chunks with
  | zero => simp [w6BufReaderLoop]
  | succ f ih =>
      unfold w6BufReaderLoop
      by_cases hm : maxBytes = 0
      · simp [hm]
      · rw [if_neg hm]
        by_cases hlt : st.position < st.buffer.length
        · rw [if_pos hlt]
          dsimp only
          let r := ioBufferedRead st maxBytes []
          have hcons := w6IoBufferedRead_buffered_conserves st maxBytes [] hlt
          have hlen : r.1.length + (r.2.buffer.length - r.2.position) =
              st.buffer.length - st.position := by
            have hl := congrArg List.length hcons
            dsimp only [r] at hl ⊢
            simp only [List.length_append, List.length_drop] at hl
            omega
          have hrec := ih (maxBytes - r.1.length) r.2 chunks
            (ioBufferedRead_position_bound st maxBytes [] hpos)
          dsimp only [r] at hlen hrec ⊢
          simp only [List.length_append]
          omega
        · rw [if_neg hlt]
          cases chunks with
          | nil => simp [hpos]
          | cons c cs =>
              dsimp only
              by_cases hempty : (ioBufferedRead st maxBytes c).1 = []
              · rw [if_pos hempty]
                have hrec := ih maxBytes (ioBufferedRead st maxBytes c).2 cs
                  (ioBufferedRead_position_bound st maxBytes c hpos)
                have hcons := w6IoBufferedRead_refill_conserves st maxBytes c hlt
                have hcnil : c = [] :=
                  w6IoBufferedRead_refill_output_nil st maxBytes c hm hlt hempty
                have hrem : (ioBufferedRead st maxBytes c).2.buffer.length -
                    (ioBufferedRead st maxBytes c).2.position = 0 := by
                  have hc := congrArg List.length hcons
                  rw [hempty, hcnil] at hc
                  simp only [List.length_append, List.length_drop,
                    List.length_nil] at hc
                  have hb := ioBufferedRead_position_bound st maxBytes [] hpos
                  rw [hcnil]
                  omega
                have hinit : st.buffer.length - st.position = 0 := by omega
                rw [hrem] at hrec
                rw [hcnil] at hrec ⊢
                rw [hinit]
                simp only [List.flatten_cons, List.length_append,
                  List.length_nil, Nat.add_zero, Nat.zero_add]
                simpa only [Nat.zero_add] using hrec
              · rw [if_neg hempty]
                let r := ioBufferedRead st maxBytes c
                have hcons := w6IoBufferedRead_refill_conserves st maxBytes c hlt
                have hlen : r.1.length + (r.2.buffer.length - r.2.position) =
                    c.length := by
                  have hl := congrArg List.length hcons
                  dsimp only [r] at hl ⊢
                  simp only [List.length_append, List.length_drop] at hl
                  omega
                have hrec := ih (maxBytes - r.1.length) r.2 cs
                  (ioBufferedRead_position_bound st maxBytes c hpos)
                have hinit : st.buffer.length - st.position = 0 := by omega
                dsimp only [r] at hlen hrec ⊢
                simp only [List.flatten_cons, List.length_append] at hrec ⊢
                omega

theorem w6BufReaderLoop_example :
    (w6BufReaderLoop 10 10 ⟨[97, 98], 1⟩ [[99, 100], [101]]).output =
      [98, 99, 100, 101] := by decide

/-! ## W6: buffered writer batching loop -/

structure W6BufWriterState where
  buffer : List Nat
  flushed : List Nat
deriving DecidableEq, Repr

def w6BufWriterInit : W6BufWriterState := { buffer := [], flushed := [] }

def w6BufWriterWrite (cap : Nat) (s : W6BufWriterState) (data : List Nat) :
    W6BufWriterState :=
  let appended := s.buffer ++ data
  if appended.length ≥ cap then
    { buffer := [], flushed := s.flushed ++ appended }
  else
    { buffer := appended, flushed := s.flushed }

def w6BufWriterWriteAll (cap : Nat) (s : W6BufWriterState)
    (chunks : List (List Nat)) : W6BufWriterState :=
  chunks.foldl (w6BufWriterWrite cap) s

def w6BufWriterFlush (s : W6BufWriterState) : W6BufWriterState :=
  { buffer := [], flushed := s.flushed ++ s.buffer }

theorem w6BufWriterWrite_conserves (cap : Nat) (s : W6BufWriterState)
    (data : List Nat) :
    (w6BufWriterWrite cap s data).flushed ++
        (w6BufWriterWrite cap s data).buffer = s.flushed ++ s.buffer ++ data := by
  unfold w6BufWriterWrite
  dsimp only
  by_cases h : (s.buffer ++ data).length ≥ cap
  · rw [if_pos h]
    simp [List.append_assoc]
  · rw [if_neg h]
    simp [List.append_assoc]

theorem w6BufWriterWriteAll_cons (cap : Nat) (s : W6BufWriterState)
    (c : List Nat) (cs : List (List Nat)) :
    w6BufWriterWriteAll cap s (c :: cs) =
      w6BufWriterWriteAll cap (w6BufWriterWrite cap s c) cs := rfl

theorem w6BufWriterWriteAll_conserves (cap : Nat) (s : W6BufWriterState)
    (chunks : List (List Nat)) :
    (w6BufWriterWriteAll cap s chunks).flushed ++
        (w6BufWriterWriteAll cap s chunks).buffer =
      s.flushed ++ s.buffer ++ chunks.flatten := by
  induction chunks generalizing s with
  | nil => simp [w6BufWriterWriteAll]
  | cons c cs ih =>
      rw [w6BufWriterWriteAll_cons]
      rw [ih (w6BufWriterWrite cap s c)]
      rw [w6BufWriterWrite_conserves]
      simp [List.append_assoc]

theorem w6BufWriterWriteAll_length_conserves (cap : Nat) (s : W6BufWriterState)
    (chunks : List (List Nat)) :
    (w6BufWriterWriteAll cap s chunks).flushed.length +
        (w6BufWriterWriteAll cap s chunks).buffer.length =
      s.flushed.length + s.buffer.length + chunks.flatten.length := by
  have h := congrArg List.length (w6BufWriterWriteAll_conserves cap s chunks)
  simp only [List.length_append] at h
  omega

theorem w6BufWriterWrite_threshold (cap : Nat) (s : W6BufWriterState)
    (data : List Nat) (h : (s.buffer ++ data).length ≥ cap) :
    w6BufWriterWrite cap s data =
      { buffer := [], flushed := s.flushed ++ s.buffer ++ data } := by
  unfold w6BufWriterWrite
  dsimp only
  rw [if_pos h]
  simp [List.append_assoc]

theorem w6BufWriterWrite_below (cap : Nat) (s : W6BufWriterState)
    (data : List Nat) (h : ¬ (s.buffer ++ data).length ≥ cap) :
    w6BufWriterWrite cap s data =
      { buffer := s.buffer ++ data, flushed := s.flushed } := by
  unfold w6BufWriterWrite
  dsimp only
  rw [if_neg h]

theorem w6BufWriterFlush_output (cap : Nat) (s : W6BufWriterState)
    (chunks : List (List Nat)) :
    (w6BufWriterFlush (w6BufWriterWriteAll cap s chunks)).flushed =
      s.flushed ++ s.buffer ++ chunks.flatten ∧
    (w6BufWriterFlush (w6BufWriterWriteAll cap s chunks)).buffer = [] := by
  unfold w6BufWriterFlush
  have hcons := w6BufWriterWriteAll_conserves cap s chunks
  constructor
  · rw [← hcons]
  · rfl

theorem w6BufWriterFlush_idem (s : W6BufWriterState) :
    w6BufWriterFlush (w6BufWriterFlush s) = w6BufWriterFlush s := by
  simp [w6BufWriterFlush]

theorem w6BufWriterWriteAll_init_flush_example :
    (w6BufWriterFlush
      (w6BufWriterWriteAll 3 w6BufWriterInit [[97, 98], [99], [100, 101]])).flushed =
      [97, 98, 99, 100, 101] := by decide



/-! ## W6: line scanner refill loop -/

theorem w6BufioTrimCR_length_le (acc : List Nat) :
    (bufioTrimCR acc).length ≤ acc.length := by
  cases acc with
  | nil => simp [bufioTrimCR]
  | cons a prev =>
      by_cases ha : a = 13
      · simp [bufioTrimCR, ha]
      · simp [bufioTrimCR, ha]

theorem w6BufioScanLineAux_some_of_nonempty (acc xs : List Nat)
    (h : acc ≠ [] ∨ xs ≠ []) :
    ∃ t r, bufioScanLineAux acc xs = some (t, r) := by
  induction xs generalizing acc with
  | nil =>
      rcases h with hacc | hxs
      · cases acc with
        | nil => exact (hacc rfl).elim
        | cons a as =>
            exact ⟨(a :: as).reverse, [], by simp [bufioScanLineAux]⟩
      · exact (hxs rfl).elim
  | cons c cs ih =>
      unfold bufioScanLineAux
      by_cases hc : c = 10
      · rw [if_pos hc]
        exact ⟨bufioTrimCR acc, cs, rfl⟩
      · rw [if_neg hc]
        exact ih (c :: acc) (Or.inl (by simp))

theorem bufioScanLine_some_of_ne_nil (pending : List Nat)
    (h : pending ≠ []) : ∃ t r, bufioScanLine pending = some (t, r) :=
  w6BufioScanLineAux_some_of_nonempty [] pending (Or.inr h)

theorem bufioScanLine_none_of_nil (pending : List Nat)
    (h : bufioScanLine pending = none) : pending = [] := by
  by_cases hnil : pending = []
  · exact hnil
  · obtain ⟨t, r, hs⟩ := bufioScanLine_some_of_ne_nil pending hnil
    rw [hs] at h
    simp at h

theorem w6BufioScanLineAux_token_length_le (acc xs t r : List Nat)
    (h : bufioScanLineAux acc xs = some (t, r)) :
    t.length ≤ acc.length + xs.length := by
  induction xs generalizing acc with
  | nil =>
      unfold bufioScanLineAux at h
      by_cases hemp : acc.isEmpty = true
      · simp [hemp] at h
      · simp only [hemp, if_false, Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, rfl⟩
        simp
  | cons c cs ih =>
      unfold bufioScanLineAux at h
      by_cases hc : c = 10
      · rw [if_pos hc] at h
        injection h with hpair
        injection hpair with ht hr
        subst ht; subst hr
        have hle := w6BufioTrimCR_length_le acc
        simp only [List.length_cons]
        omega
      · rw [if_neg hc] at h
        have hrec := ih (c :: acc) h
        simpa only [List.length_cons, Nat.add_assoc, Nat.add_comm,
          Nat.add_left_comm] using hrec

theorem w6BufioScanLineAux_rest_length_le (acc xs t r : List Nat)
    (h : bufioScanLineAux acc xs = some (t, r)) :
    r.length ≤ acc.length + xs.length := by
  induction xs generalizing acc with
  | nil =>
      unfold bufioScanLineAux at h
      by_cases hemp : acc.isEmpty = true
      · simp [hemp] at h
      · simp only [hemp, if_false, Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, rfl⟩
        simp
  | cons c cs ih =>
      unfold bufioScanLineAux at h
      by_cases hc : c = 10
      · rw [if_pos hc] at h
        injection h with hpair
        injection hpair with ht hr
        subst hr
        simp only [List.length_cons]
        omega
      · rw [if_neg hc] at h
        have hrec := ih (c :: acc) h
        simpa only [List.length_cons, Nat.add_assoc, Nat.add_comm,
          Nat.add_left_comm] using hrec

theorem bufioScanLine_token_length_le (pending t r : List Nat)
    (h : bufioScanLine pending = some (t, r)) :
    t.length ≤ pending.length := by
  have hrec := w6BufioScanLineAux_token_length_le [] pending t r h
  simpa using hrec

theorem bufioScanLine_rest_length_le (pending t r : List Nat)
    (h : bufioScanLine pending = some (t, r)) :
    r.length ≤ pending.length := by
  have hrec := w6BufioScanLineAux_rest_length_le [] pending t r h
  simpa using hrec

def w6FindLFAux (acc : List Nat) : List Nat → Option (List Nat × List Nat)
  | [] => none
  | c :: cs => if c = 10 then some (bufioTrimCR acc, cs)
               else w6FindLFAux (c :: acc) cs

def w6FindLF (xs : List Nat) : Option (List Nat × List Nat) :=
  w6FindLFAux [] xs

theorem w6FindLFAux_none_no_lf (acc xs : List Nat)
    (h : w6FindLFAux acc xs = none) : 10 ∉ xs := by
  induction xs generalizing acc with
  | nil => simp
  | cons c cs ih =>
      unfold w6FindLFAux at h
      by_cases hc : c = 10
      · rw [if_pos hc] at h
        simp at h
      · rw [if_neg hc] at h
        have hcs := ih (c :: acc) h
        intro hmem
        simp only [List.mem_cons] at hmem
        rcases hmem with hhead | htail
        · exact hc hhead.symm
        · exact hcs htail

theorem w6FindLFAux_token_length_le (acc xs t r : List Nat)
    (h : w6FindLFAux acc xs = some (t, r)) :
    t.length ≤ acc.length + xs.length := by
  induction xs generalizing acc with
  | nil => simp [w6FindLFAux] at h
  | cons c cs ih =>
      unfold w6FindLFAux at h
      by_cases hc : c = 10
      · rw [if_pos hc] at h
        injection h with hpair
        injection hpair with ht hr
        subst ht; subst hr
        have hle := w6BufioTrimCR_length_le acc
        simp only [List.length_cons]
        omega
      · rw [if_neg hc] at h
        have hrec := ih (c :: acc) h
        simp only [List.length_cons] at hrec ⊢
        omega

theorem w6FindLFAux_rest_length_le (acc xs t r : List Nat)
    (h : w6FindLFAux acc xs = some (t, r)) :
    r.length ≤ acc.length + xs.length := by
  induction xs generalizing acc with
  | nil => simp [w6FindLFAux] at h
  | cons c cs ih =>
      unfold w6FindLFAux at h
      by_cases hc : c = 10
      · rw [if_pos hc] at h
        injection h with hpair
        injection hpair with ht hr
        subst hr
        simp only [List.length_cons]
        omega
      · rw [if_neg hc] at h
        have hrec := ih (c :: acc) h
        simp only [List.length_cons] at hrec ⊢
        omega

theorem w6FindLFAux_token_rest_le (acc xs t r : List Nat)
    (h : w6FindLFAux acc xs = some (t, r)) :
    t.length + r.length ≤ acc.length + xs.length := by
  induction xs generalizing acc with
  | nil => simp [w6FindLFAux] at h
  | cons c cs ih =>
      unfold w6FindLFAux at h
      by_cases hc : c = 10
      · rw [if_pos hc] at h
        injection h with hpair
        injection hpair with ht hr
        subst ht; subst hr
        have hle := w6BufioTrimCR_length_le acc
        simp only [List.length_cons]
        omega
      · rw [if_neg hc] at h
        have hrec := ih (c :: acc) h
        simp only [List.length_cons] at hrec ⊢
        omega

theorem w6FindLF_token_length_le (xs t r : List Nat)
    (h : w6FindLF xs = some (t, r)) :
    t.length ≤ xs.length := by
  have hrec := w6FindLFAux_token_length_le [] xs t r h
  simpa using hrec

theorem w6FindLF_rest_length_le (xs t r : List Nat)
    (h : w6FindLF xs = some (t, r)) :
    r.length ≤ xs.length := by
  have hrec := w6FindLFAux_rest_length_le [] xs t r h
  simpa using hrec

def w6ScanLineChunks (pending : List Nat) :
    List (List Nat) → Option (List Nat × List Nat)
  | [] => if pending.isEmpty then none else some (pending, [])
  | c :: cs =>
      match w6FindLF (pending ++ c) with
      | some (t, r) => some (t, r ++ cs.flatten)
      | none => w6ScanLineChunks (pending ++ c) cs

theorem w6ScanLineChunks_nil_nil :
    w6ScanLineChunks [] [] = none := rfl

theorem w6ScanLineChunks_nil_ne (pending : List Nat) (h : pending ≠ []) :
    w6ScanLineChunks pending [] = some (pending, []) := by
  simp [w6ScanLineChunks, h]

theorem w6ScanLineChunks_cons_some (pending c : List Nat)
    (cs : List (List Nat)) (t r : List Nat)
    (h : w6FindLF (pending ++ c) = some (t, r)) :
    w6ScanLineChunks pending (c :: cs) = some (t, r ++ cs.flatten) := by
  simp [w6ScanLineChunks, h]

theorem w6ScanLineChunks_cons_none (pending c : List Nat)
    (cs : List (List Nat))
    (h : w6FindLF (pending ++ c) = none) :
    w6ScanLineChunks pending (c :: cs) =
      w6ScanLineChunks (pending ++ c) cs := by
  simp [w6ScanLineChunks, h]

theorem w6ScanLineChunks_token_length_le (pending : List Nat)
    (chunks : List (List Nat)) (t r : List Nat)
    (h : w6ScanLineChunks pending chunks = some (t, r)) :
    t.length ≤ pending.length + chunks.flatten.length := by
  induction chunks generalizing pending with
  | nil =>
      unfold w6ScanLineChunks at h
      split at h
      · simp at h
      · rename_i hemp
        injection h with hpair
        injection hpair with ht hr
        subst ht
        simp
  | cons c cs ih =>
      cases hb : w6FindLF (pending ++ c) with
      | none =>
          rw [w6ScanLineChunks_cons_none pending c cs hb] at h
          have hrec := ih (pending ++ c) h
          simp only [List.flatten_cons, List.length_append] at hrec ⊢
          omega
      | some p =>
          rcases p with ⟨t', r'⟩
          rw [w6ScanLineChunks_cons_some pending c cs t' r' hb] at h
          injection h with hpair
          injection hpair with ht hr
          subst ht
          have hble := w6FindLF_token_length_le (pending ++ c) t' r' hb
          simp only [List.length_append] at hble
          simp only [List.flatten_cons, List.length_append]
          omega

theorem w6ScanLineChunks_rest_length_le (pending : List Nat)
    (chunks : List (List Nat)) (t r : List Nat)
    (h : w6ScanLineChunks pending chunks = some (t, r)) :
    r.length ≤ pending.length + chunks.flatten.length := by
  induction chunks generalizing pending with
  | nil =>
      unfold w6ScanLineChunks at h
      split at h
      · simp at h
      · rename_i hemp
        injection h with hpair
        injection hpair with ht hr
        subst hr
        simp
  | cons c cs ih =>
      cases hb : w6FindLF (pending ++ c) with
      | none =>
          rw [w6ScanLineChunks_cons_none pending c cs hb] at h
          have hrec := ih (pending ++ c) h
          simp only [List.flatten_cons, List.length_append] at hrec ⊢
          omega
      | some p =>
          rcases p with ⟨t', r'⟩
          rw [w6ScanLineChunks_cons_some pending c cs t' r' hb] at h
          injection h with hpair
          injection hpair with ht hr
          subst hr
          have hble := w6FindLF_rest_length_le (pending ++ c) t' r' hb
          simp only [List.length_append] at hble
          simp only [List.flatten_cons, List.length_append]
          omega

theorem w6ScanLineChunks_some_of_nonempty (pending : List Nat)
    (chunks : List (List Nat))
    (h : pending.length + chunks.flatten.length > 0) :
    ∃ t r, w6ScanLineChunks pending chunks = some (t, r) := by
  induction chunks generalizing pending with
  | nil =>
      have hp : pending ≠ [] := by
        intro hp
        subst hp
        simp at h
      exact ⟨pending, [], w6ScanLineChunks_nil_ne pending hp⟩
  | cons c cs ih =>
      cases hb : w6FindLF (pending ++ c) with
      | none =>
          rw [w6ScanLineChunks_cons_none pending c cs hb]
          apply ih (pending ++ c)
          simp only [List.flatten_cons, List.length_append] at h ⊢
          omega
      | some p =>
          rcases p with ⟨t, r⟩
          exact ⟨t, r ++ cs.flatten,
            w6ScanLineChunks_cons_some pending c cs t r hb⟩

theorem w6ScanLineChunks_none_iff (pending : List Nat)
    (chunks : List (List Nat)) :
    w6ScanLineChunks pending chunks = none ↔
      pending = [] ∧ chunks.flatten = [] := by
  constructor
  · intro hnone
    by_cases hne : pending = [] ∧ chunks.flatten = []
    · exact hne
    · have hpos : pending.length + chunks.flatten.length > 0 := by
        by_cases hp : pending = []
        · have hf : chunks.flatten ≠ [] := by
            intro hf
            exact hne ⟨hp, hf⟩
          have hlen : chunks.flatten.length > 0 := by
            by_cases hz : chunks.flatten.length = 0
            · exact absurd (List.length_eq_zero_iff.mp hz) hf
            · omega
          omega
        · have hlen : pending.length > 0 := by
            by_cases hz : pending.length = 0
            · exact absurd (List.length_eq_zero_iff.mp hz) hp
            · omega
          omega
      obtain ⟨t, r, hsome⟩ :=
        w6ScanLineChunks_some_of_nonempty pending chunks hpos
      rw [hsome] at hnone
      simp at hnone
  · rintro ⟨hp, hf⟩
    induction chunks generalizing pending with
    | nil => simp [w6ScanLineChunks, hp]
    | cons c cs ih =>
        have hcflat : c ++ cs.flatten = [] := by
          simpa [List.flatten_cons] using hf
        have hc : c = [] := (List.append_eq_nil_iff.mp hcflat).1
        have hcs : cs.flatten = [] := (List.append_eq_nil_iff.mp hcflat).2
        subst hc
        rw [w6ScanLineChunks_cons_none pending [] cs]
        · exact ih (pending ++ []) (by simpa using hp) hcs
        · subst hp
          rfl

theorem w6ScanLineChunks_example :
    w6ScanLineChunks [] [[97, 98], [99, 10], [100]] =
      some ([97, 98, 99], [100]) := by decide

theorem w6ScanLineChunks_crlf_spanning_chunks :
    w6ScanLineChunks [] [[97, 13], [10, 98]] = some ([97], [98]) := by
  decide

theorem w6ScanLineChunks_unterminated_spanning_chunks :
    w6ScanLineChunks [] [[97], [98]] = some ([97, 98], []) := by
  decide

theorem w6ScanLineChunks_token_plus_rest_le (pending : List Nat)
    (chunks : List (List Nat)) (t r : List Nat)
    (h : w6ScanLineChunks pending chunks = some (t, r)) :
    t.length + r.length ≤ pending.length + chunks.flatten.length := by
  induction chunks generalizing pending with
  | nil =>
      unfold w6ScanLineChunks at h
      split at h
      · simp at h
      · rename_i hemp
        injection h with hpair
        injection hpair with ht hr
        subst ht; subst hr
        simp
  | cons c cs ih =>
      cases hb : w6FindLF (pending ++ c) with
      | none =>
          rw [w6ScanLineChunks_cons_none pending c cs hb] at h
          have hrec := ih (pending ++ c) h
          simp only [List.flatten_cons, List.length_append] at hrec ⊢
          omega
      | some p =>
          rcases p with ⟨t', r'⟩
          rw [w6ScanLineChunks_cons_some pending c cs t' r' hb] at h
          injection h with hpair
          injection hpair with ht hr
          subst ht; subst hr
          have hble := w6FindLFAux_token_rest_le []
            (pending ++ c) t' r' hb
          simp only [List.length_nil, Nat.zero_add, List.length_append] at hble
          simp only [List.flatten_cons, List.length_append, List.length_append]
          omega



/-! ## W6: iobuf slice-advance composition -/

theorem w6IobufAdvanceSlices_flatten (xs : List (List Nat)) (c : Nat)
    (out : List (List Nat)) (h : iobufAdvanceSlices xs c = some out) :
    out.flatten = xs.flatten.drop c := by
  unfold iobufAdvanceSlices at h
  by_cases hz : (iobufAdvanceSlicesAux xs c).2 = 0
  · rw [if_pos hz] at h
    injection h with hout
    subst hout
    exact iobufAdvanceSlicesAux_flatten xs c
  · rw [if_neg hz] at h
    simp at h

theorem w6IobufAdvanceSlices_le_of_some (xs : List (List Nat)) (c : Nat)
    (out : List (List Nat)) (h : iobufAdvanceSlices xs c = some out) :
    c ≤ xs.flatten.length := by
  by_cases hle : c ≤ xs.flatten.length
  · exact hle
  · have hlt : xs.flatten.length < c := by omega
    rw [iobufAdvanceSlices_none_of_gt xs c hlt] at h
    simp at h

theorem w6IobufAdvanceSlices_compose (xs : List (List Nat)) (c d : Nat)
    (out1 out2 : List (List Nat))
    (h1 : iobufAdvanceSlices xs c = some out1)
    (h2 : iobufAdvanceSlices out1 d = some out2) :
    ∃ out3, iobufAdvanceSlices xs (c + d) = some out3 ∧
      out3.flatten = out2.flatten := by
  have hc := w6IobufAdvanceSlices_le_of_some xs c out1 h1
  have hf1 := w6IobufAdvanceSlices_flatten xs c out1 h1
  have hd := w6IobufAdvanceSlices_le_of_some out1 d out2 h2
  have hf2 := w6IobufAdvanceSlices_flatten out1 d out2 h2
  have hdlen : d ≤ xs.flatten.length - c := by
    rw [hf1] at hd
    simpa using hd
  have hle : c + d ≤ xs.flatten.length := by omega
  obtain ⟨out3, h3, hf3⟩ := iobufAdvanceSlices_some_of_le xs (c + d) hle
  refine ⟨out3, h3, ?_⟩
  rw [hf3, hf2, hf1, List.drop_drop]

/-! ## W6: semaphore wait/post state machine -/

structure W6SemaphoreState where
  available : Nat
  waiting : Nat
deriving DecidableEq, Repr

def w6SemaphoreWait (s : W6SemaphoreState) : W6SemaphoreState :=
  if 0 < s.available then
    { s with available := s.available - 1 }
  else
    { s with waiting := s.waiting + 1 }

def w6SemaphorePost (s : W6SemaphoreState) : W6SemaphoreState :=
  if 0 < s.waiting then
    { s with waiting := s.waiting - 1 }
  else
    { s with available := s.available + 1 }

theorem w6SemaphoreWait_available (s : W6SemaphoreState) (h : 0 < s.available) :
    (w6SemaphoreWait s).available = s.available - 1 ∧
    (w6SemaphoreWait s).waiting = s.waiting := by
  simp [w6SemaphoreWait, h]

theorem w6SemaphoreWait_blocks (s : W6SemaphoreState) (h : s.available = 0) :
    (w6SemaphoreWait s).available = 0 ∧
    (w6SemaphoreWait s).waiting = s.waiting + 1 := by
  simp [w6SemaphoreWait, h]

theorem w6SemaphorePost_wakes (s : W6SemaphoreState) (h : 0 < s.waiting) :
    (w6SemaphorePost s).waiting = s.waiting - 1 ∧
    (w6SemaphorePost s).available = s.available := by
  simp [w6SemaphorePost, h]

theorem w6SemaphorePost_releases (s : W6SemaphoreState) (h : s.waiting = 0) :
    (w6SemaphorePost s).available = s.available + 1 ∧
    (w6SemaphorePost s).waiting = 0 := by
  simp [w6SemaphorePost, h]

theorem w6SemaphorePost_wait_unblocked (s : W6SemaphoreState)
    (hav : 0 < s.available) (hw : s.waiting = 0) :
    w6SemaphorePost (w6SemaphoreWait s) = s := by
  cases s with
  | mk av wt =>
      subst hw
      have hav' : 0 < av := by simpa using hav
      simp only [w6SemaphoreWait, w6SemaphorePost]
      rw [if_pos hav']
      dsimp only
      rw [if_neg (by omega : ¬ (0 < (0 : Nat)))]
      simp
      omega

theorem w6SemaphorePost_wait_blocked (s : W6SemaphoreState)
    (hav : s.available = 0) (hw : 0 < s.waiting) :
    w6SemaphoreWait (w6SemaphorePost s) = s := by
  cases s with
  | mk av wt =>
      subst hav
      have hw' : 0 < wt := by simpa using hw
      simp only [w6SemaphoreWait, w6SemaphorePost]
      rw [if_pos hw']
      dsimp only
      rw [if_neg (by omega : ¬ (0 < (0 : Nat)))]
      simp
      omega

theorem w6SemaphoreWait_reduces_budget (s : W6SemaphoreState)
    (h : 0 < s.available) :
    (w6SemaphoreWait s).available + (w6SemaphoreWait s).waiting + 1 =
      s.available + s.waiting := by
  simp [w6SemaphoreWait, h]
  omega

theorem w6SemaphorePost_increases_budget (s : W6SemaphoreState)
    (h : s.waiting = 0) :
    (w6SemaphorePost s).available + (w6SemaphorePost s).waiting =
      s.available + s.waiting + 1 := by
  simp [w6SemaphorePost, h]

theorem w6SemaphoreWaitPost_example :
    w6SemaphorePost (w6SemaphoreWait ⟨1, 0⟩) = ⟨1, 0⟩ ∧
    w6SemaphoreWait (w6SemaphorePost ⟨0, 2⟩) = ⟨0, 2⟩ ∧
    w6SemaphoreWait (w6SemaphoreWait ⟨0, 0⟩) = ⟨0, 2⟩ := by decide

/-! ## W6: iofs resolve composition and glob root examples -/

theorem iofsResolveModel_nested (base a b : List Nat)
    (ha : iofsValidPath a = true) (hane : a ≠ [46])
    (hb : iofsValidPath b = true) (hbne : b ≠ [46]) :
    iofsResolveModel (base ++ [47] ++ a) b =
      some (base ++ [47] ++ a ++ [47] ++ b) := by
  rw [iofsResolveModel_named (base ++ [47] ++ a) b hb hbne]

theorem iofsResolveModel_dot_nested (base a : List Nat)
    (ha : iofsValidPath a = true) (hane : a ≠ [46]) :
    ∃ p, iofsResolveModel base a = some p ∧
      iofsResolveModel p [46] = some p := by
  rw [iofsResolveModel_named base a ha hane]
  exact ⟨base ++ [47] ++ a, rfl,
    iofsResolveModel_dot (base ++ [47] ++ a)⟩

theorem iofsResolveModel_nested_length (base a b : List Nat)
    (ha : iofsValidPath a = true) (hane : a ≠ [46])
    (hb : iofsValidPath b = true) (hbne : b ≠ [46]) :
    (base ++ [47] ++ a ++ [47] ++ b).length =
      base.length + a.length + b.length + 2 := by
  simp
  omega

theorem iofsGlobRoot_absolute_meta_example :
    iofsGlobRoot [47, 42, 46, 120] = [47] := by decide
theorem iofsGlobRoot_double_slash_example :
    iofsGlobRoot [97, 47, 47, 98] = [97] := by decide
theorem iofsGlobRoot_two_parts_meta_example :
    iofsGlobRoot [97, 47, 98, 47, 42] = [97, 47, 98] := by decide

/-! ## W6: iotest truncating writer budget loop -/

def w6IotestTruncatingWrites : Nat → List (List Nat) → Nat × Nat
  | remaining, [] => (remaining, 0)
  | remaining, c :: cs =>
      if remaining = 0 then (0, 0)
      else
        let w := if c.length ≤ remaining then c.length else remaining
        let rest := w6IotestTruncatingWrites (remaining - w) cs
        (rest.1, w + rest.2)

theorem w6IotestTruncatingWrites_budget (initial : Nat)
    (chunks : List (List Nat)) :
    (w6IotestTruncatingWrites initial chunks).1 +
        (w6IotestTruncatingWrites initial chunks).2 = initial := by
  induction chunks generalizing initial with
  | nil => simp [w6IotestTruncatingWrites]
  | cons c cs ih =>
      unfold w6IotestTruncatingWrites
      by_cases hz : initial = 0
      · simp [hz]
      · simp only [hz, if_false]
        let w := if c.length ≤ initial then c.length else initial
        have hwle : w ≤ initial := by
          dsimp only [w]
          by_cases h : c.length ≤ initial
          · simpa [if_pos h] using h
          · rw [if_neg h]
            omega
        have hrec := ih (initial - w)
        dsimp only [w] at hrec ⊢
        omega

theorem w6IotestTruncatingWrites_accepted_le (initial : Nat)
    (chunks : List (List Nat)) :
    (w6IotestTruncatingWrites initial chunks).2 ≤ initial := by
  have hbudget := w6IotestTruncatingWrites_budget initial chunks
  omega

theorem w6IotestTruncatingWrites_remaining_le (initial : Nat)
    (chunks : List (List Nat)) :
    (w6IotestTruncatingWrites initial chunks).1 ≤ initial := by
  have hbudget := w6IotestTruncatingWrites_budget initial chunks
  omega

theorem w6IotestTruncatingWrites_fits (initial : Nat)
    (chunks : List (List Nat))
    (hfit : chunks.flatten.length ≤ initial) :
    w6IotestTruncatingWrites initial chunks =
      (initial - chunks.flatten.length, chunks.flatten.length) := by
  induction chunks generalizing initial with
  | nil => simp [w6IotestTruncatingWrites]
  | cons c cs ih =>
      unfold w6IotestTruncatingWrites
      by_cases hzero : initial = 0
      · subst hzero
        have htotal0 : (c :: cs).flatten.length = 0 := by
          simp only [List.flatten_cons, List.length_append] at hfit ⊢
          omega
        have hsum : c.length + (List.map List.length cs).sum = 0 := by
          have h := htotal0
          rw [List.length_flatten, List.map_cons, List.sum_cons] at h
          exact h
        simp [w6IotestTruncatingWrites, htotal0, hsum]
      · have hc_le : c.length ≤ initial := by
          have hlen : c.length ≤ (c :: cs).flatten.length := by
            simp only [List.flatten_cons, List.length_append]
            omega
          omega
        simp only [hzero, if_false]
        rw [if_pos hc_le]
        have hcsfit : cs.flatten.length ≤ initial - c.length := by
          simp only [List.flatten_cons, List.length_append] at hfit
          omega
        have hrec := ih (initial - c.length) hcsfit
        rw [hrec]
        simp only [Prod.fst, Prod.snd, Prod.mk.injEq]
        constructor
        · simp only [List.flatten_cons, List.length_append] at hfit ⊢
          omega
        · simp only [List.flatten_cons, List.length_append]

theorem w6IotestTruncatingWrites_zero (chunks : List (List Nat)) :
    w6IotestTruncatingWrites 0 chunks = (0, 0) := by
  cases chunks with
  | nil => simp [w6IotestTruncatingWrites]
  | cons c cs => simp [w6IotestTruncatingWrites]

theorem w6IotestTruncatingWrites_example :
    w6IotestTruncatingWrites 5 [[1, 2], [3, 4, 5], [6, 7]] = (0, 5) := by
  decide

/-! ## W6: zigio2 writer position state machine -/

def w6Zigio2WriterStep (w : Zigio2FileWriter) (text : List Nat) :
    Nat × Zigio2FileWriter :=
  if w.handle < 0 then (0, w)
  else if text.length = 0 then (0, w)
  else (text.length, { w with position := w.position + text.length })

def w6Zigio2WriterWriteAll (w : Zigio2FileWriter)
    (chunks : List (List Nat)) : Zigio2FileWriter :=
  chunks.foldl (fun w c => (w6Zigio2WriterStep w c).2) w

theorem w6Zigio2WriterStep_count (w : Zigio2FileWriter) (text : List Nat) :
    (w6Zigio2WriterStep w text).1 = zigio2WriterWrite w text := by
  unfold w6Zigio2WriterStep zigio2WriterWrite
  by_cases hbad : w.handle < 0
  · simp [hbad]
  · by_cases hemp : text.length = 0
    · simp [hbad, hemp]
    · simp [hbad, hemp]

theorem w6Zigio2WriterStep_bad_handle (w : Zigio2FileWriter) (text : List Nat)
    (h : w.handle < 0) : w6Zigio2WriterStep w text = (0, w) := by
  simp [w6Zigio2WriterStep, h]

theorem w6Zigio2WriterStep_empty (w : Zigio2FileWriter) (h : ¬ w.handle < 0) :
    w6Zigio2WriterStep w [] = (0, w) := by
  simp [w6Zigio2WriterStep, h]

theorem w6Zigio2WriterStep_nonempty (w : Zigio2FileWriter) (c : Nat)
    (cs : List Nat) (h : ¬ w.handle < 0) :
    w6Zigio2WriterStep w (c :: cs) =
      ((c :: cs).length, { w with position := w.position + (c :: cs).length }) := by
  simp [w6Zigio2WriterStep, h]

theorem w6Zigio2WriterStep_handle (w : Zigio2FileWriter) (text : List Nat) :
    (w6Zigio2WriterStep w text).2.handle = w.handle ∧
    (w6Zigio2WriterStep w text).2.mode = w.mode := by
  unfold w6Zigio2WriterStep
  by_cases hbad : w.handle < 0
  · simp [hbad]
  · by_cases hemp : text.length = 0
    · simp [hbad, hemp]
    · simp [hbad, hemp]

theorem w6Zigio2WriterWriteAll_cons (w : Zigio2FileWriter) (c : List Nat)
    (cs : List (List Nat)) :
    w6Zigio2WriterWriteAll w (c :: cs) =
      w6Zigio2WriterWriteAll (w6Zigio2WriterStep w c).2 cs := rfl

theorem w6Zigio2WriterWriteAll_bad_handle (w : Zigio2FileWriter)
    (chunks : List (List Nat)) (h : w.handle < 0) :
    w6Zigio2WriterWriteAll w chunks = w := by
  induction chunks generalizing w with
  | nil => rfl
  | cons c cs ih =>
      rw [w6Zigio2WriterWriteAll_cons]
      have hstep := w6Zigio2WriterStep_bad_handle w c h
      rw [hstep]
      exact ih w h

theorem w6Zigio2WriterWriteAll_handle (w : Zigio2FileWriter)
    (chunks : List (List Nat)) :
    (w6Zigio2WriterWriteAll w chunks).handle = w.handle ∧
    (w6Zigio2WriterWriteAll w chunks).mode = w.mode := by
  induction chunks generalizing w with
  | nil => simp [w6Zigio2WriterWriteAll]
  | cons c cs ih =>
      rw [w6Zigio2WriterWriteAll_cons]
      have hstep := w6Zigio2WriterStep_handle w c
      rcases ih (w6Zigio2WriterStep w c).2 with ⟨hh, hm⟩
      refine ⟨?_, ?_⟩
      · rw [hh]; exact hstep.1
      · rw [hm]; exact hstep.2

theorem w6Zigio2WriterWriteAll_position (w : Zigio2FileWriter)
    (chunks : List (List Nat)) :
    (w6Zigio2WriterWriteAll w chunks).position =
      if w.handle < 0 then w.position else w.position + chunks.flatten.length := by
  by_cases hbad : w.handle < 0
  · rw [w6Zigio2WriterWriteAll_bad_handle w chunks hbad]
    simp [hbad]
  · induction chunks generalizing w with
    | nil => simp [w6Zigio2WriterWriteAll, hbad]
    | cons c cs ih =>
        rw [w6Zigio2WriterWriteAll_cons]
        cases c with
        | nil =>
            have hstep0 := w6Zigio2WriterStep_empty w hbad
            rw [hstep0]
            have ih' := ih w hbad
            simpa [w6Zigio2WriterWriteAll, List.flatten_cons] using ih'
        | cons b bs =>
            have hstep1 := w6Zigio2WriterStep_nonempty w b bs hbad
            rw [hstep1]
            have hhandle : ¬ ({ w with position := w.position + (b :: bs).length } : Zigio2FileWriter).handle < 0 := by
              simpa using hbad
            have ih' := ih { w with position := w.position + (b :: bs).length } hhandle
            rw [ih']
            simp [List.flatten_cons, List.length_append, hhandle]
            omega

theorem w6Zigio2WriterWriteAll_example :
    (w6Zigio2WriterWriteAll (zigio2WriterInit 3 [115, 116]) [[1, 2], [3]]).position = 3 := by
  decide

/-! ## W6: zigio3 writer write-all loop -/

def w6Zigio3WriterWriteAll (w : Zigio3WriterState)
    (chunks : List (List Nat)) : Zigio3WriterState :=
  chunks.foldl zigio3WriterWrite w

theorem w6Zigio3WriterWriteAll_cons (w : Zigio3WriterState) (c : List Nat)
    (cs : List (List Nat)) :
    w6Zigio3WriterWriteAll w (c :: cs) =
      w6Zigio3WriterWriteAll (zigio3WriterWrite w c) cs := rfl

theorem w6Zigio3WriterWriteAll_data (w : Zigio3WriterState)
    (chunks : List (List Nat)) :
    (w6Zigio3WriterWriteAll w chunks).data =
      w.data ++ chunks.flatten := by
  induction chunks generalizing w with
  | nil => simp [w6Zigio3WriterWriteAll]
  | cons c cs ih =>
      rw [w6Zigio3WriterWriteAll_cons]
      rw [ih (zigio3WriterWrite w c)]
      simp [zigio3WriterWrite, List.append_assoc]

theorem w6Zigio3WriterWriteAll_pos (w : Zigio3WriterState)
    (chunks : List (List Nat)) :
    (w6Zigio3WriterWriteAll w chunks).pos =
      w.pos + chunks.flatten.length := by
  induction chunks generalizing w with
  | nil => simp [w6Zigio3WriterWriteAll]
  | cons c cs ih =>
      rw [w6Zigio3WriterWriteAll_cons]
      rw [ih (zigio3WriterWrite w c)]
      simp [zigio3WriterWrite, List.flatten_cons, List.length_append]
      omega

theorem w6Zigio3WriterWriteAll_failed (w : Zigio3WriterState)
    (chunks : List (List Nat)) :
    (w6Zigio3WriterWriteAll w chunks).failed = w.failed ∧
    (w6Zigio3WriterWriteAll w chunks).algorithm = w.algorithm ∧
    (w6Zigio3WriterWriteAll w chunks).digest = w.digest := by
  induction chunks generalizing w with
  | nil => simp [w6Zigio3WriterWriteAll]
  | cons c cs ih =>
      rw [w6Zigio3WriterWriteAll_cons]
      rcases ih (zigio3WriterWrite w c) with ⟨hf, ha, hd⟩
      refine ⟨?_, ?_, ?_⟩
      · rw [hf]; simp [zigio3WriterWrite]
      · rw [ha]; simp [zigio3WriterWrite]
      · rw [hd]; simp [zigio3WriterWrite]

theorem w6Zigio3WriterMoveToReader_data (w : Zigio3WriterState)
    (chunks : List (List Nat)) :
    (zigio3WriterMoveToReader (w6Zigio3WriterWriteAll w chunks)).data =
      w.data ++ chunks.flatten ∧
    (zigio3WriterMoveToReader (w6Zigio3WriterWriteAll w chunks)).pos = 0 := by
  rw [zigio3WriterMoveToReader]
  exact ⟨w6Zigio3WriterWriteAll_data w chunks, rfl⟩



/-! ## W6: pipe write-all then read state machine -/

def w6PipeWriteMany (p : PipeState) (chunks : List (List Nat)) : PipeState :=
  chunks.foldl (fun p c =>
    match pipeWrite p c with
    | Res.ok (_, p') => p'
    | Res.err _ => p) p

theorem w6PipeWriteMany_cons (p : PipeState) (c : List Nat)
    (cs : List (List Nat)) :
    w6PipeWriteMany p (c :: cs) =
      w6PipeWriteMany
        (match pipeWrite p c with
         | Res.ok (_, p') => p'
         | Res.err _ => p) cs := rfl

theorem w6PipeWriteMany_fields (p : PipeState) (chunks : List (List Nat))
    (hwe : p.writeError = []) (hcr : p.closedRead = false)
    (hcw : p.closedWrite = false) :
    (w6PipeWriteMany p chunks).buffer = p.buffer ++ chunks.flatten ∧
    (w6PipeWriteMany p chunks).readPos = p.readPos ∧
    (w6PipeWriteMany p chunks).closedRead = p.closedRead ∧
    (w6PipeWriteMany p chunks).closedWrite = p.closedWrite ∧
    (w6PipeWriteMany p chunks).readError = p.readError ∧
    (w6PipeWriteMany p chunks).writeError = p.writeError := by
  induction chunks generalizing p with
  | nil => simp [w6PipeWriteMany]
  | cons c cs ih =>
      rw [w6PipeWriteMany_cons]
      have hok := pipe_write_ok p c hwe hcr hcw
      rw [hok]
      have hrec := ih { p with buffer := p.buffer ++ c }
        (by simpa using hwe) (by simpa using hcr) (by simpa using hcw)
      rcases hrec with ⟨hb, hp, hcr', hcw', hre, hwe'⟩
      refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;>
        simp [hb, hp, hcr', hcw', hre, hwe', List.flatten_cons,
          List.append_assoc]

theorem w6PipeWriteMany_init_buffer (chunks : List (List Nat)) :
    (w6PipeWriteMany pipeInit chunks).buffer = chunks.flatten ∧
    (w6PipeWriteMany pipeInit chunks).readPos = 0 ∧
    (w6PipeWriteMany pipeInit chunks).closedRead = false ∧
    (w6PipeWriteMany pipeInit chunks).closedWrite = false ∧
    (w6PipeWriteMany pipeInit chunks).readError = [] ∧
    (w6PipeWriteMany pipeInit chunks).writeError = [] := by
  have hfields := w6PipeWriteMany_fields pipeInit chunks
    (by simp [pipeInit]) (by simp [pipeInit]) (by simp [pipeInit])
  rcases hfields with ⟨hb, hp, hcr, hcw, hre, hwe⟩
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · rw [hb]; simp [pipeInit]
  · rw [hp]; simp [pipeInit]
  · rw [hcr]; simp [pipeInit]
  · rw [hcw]; simp [pipeInit]
  · rw [hre]; simp [pipeInit]
  · rw [hwe]; simp [pipeInit]

theorem w6PipeWriteThenRead (chunks : List (List Nat)) (maxBytes : Nat)
    (hmax : chunks.flatten.length ≤ maxBytes) :
    ∃ data p', pipeRead (w6PipeWriteMany pipeInit chunks) maxBytes =
        Res.ok (data, p') ∧
      data = chunks.flatten ∧ p'.buffer = [] ∧ p'.readPos = 0 := by
  rcases w6PipeWriteMany_init_buffer chunks with
    ⟨hb, hp, hcr, hcw, hre, hwe⟩
  by_cases hemp : chunks.flatten = []
  · have hbuffer : (w6PipeWriteMany pipeInit chunks).buffer = [] := by
      rw [hb, hemp]
    have hread := pipe_read_at_eof (w6PipeWriteMany pipeInit chunks) maxBytes
      hre (by simp [hbuffer, hp])
    exact ⟨[], w6PipeWriteMany pipeInit chunks, hread, hemp.symm, hbuffer, hp⟩
  · have hlen : 0 < (w6PipeWriteMany pipeInit chunks).buffer.length := by
      rw [hb]
      by_cases hz : chunks.flatten.length = 0
      · exact absurd (List.length_eq_zero_iff.mp hz) hemp
      · omega
    have hposlt : 0 < (w6PipeWriteMany pipeInit chunks).buffer.length -
        (w6PipeWriteMany pipeInit chunks).readPos := by
      rw [hp]
      omega
    have hmge : maxBytes ≥ (w6PipeWriteMany pipeInit chunks).buffer.length -
        (w6PipeWriteMany pipeInit chunks).readPos := by
      rw [hb, hp]
      simpa using hmax
    have hread := pipe_read_consumes_resets (w6PipeWriteMany pipeInit chunks)
      maxBytes hre hposlt hmge
    have hdata : ((w6PipeWriteMany pipeInit chunks).buffer.drop
        (w6PipeWriteMany pipeInit chunks).readPos).take
          ((w6PipeWriteMany pipeInit chunks).buffer.length -
            (w6PipeWriteMany pipeInit chunks).readPos) = chunks.flatten := by
      rw [hb, hp, Nat.sub_zero, List.drop_zero, List.take_length]
    rw [hdata] at hread
    exact ⟨chunks.flatten, { w6PipeWriteMany pipeInit chunks with
      buffer := [], readPos := 0 }, hread, rfl, rfl, rfl⟩

theorem w6PipeWriteThenRead_example :
    ∃ data p', pipeRead (w6PipeWriteMany pipeInit [[1, 2], [3]]) 3 =
        Res.ok (data, p') ∧ data = [1, 2, 3] := by
  obtain ⟨data, p', hread, hdata, _, _⟩ :=
    w6PipeWriteThenRead [[1, 2], [3]] 3 (by decide)
  exact ⟨data, p', hread, hdata⟩

end XDesign.Stdlib.IO2
