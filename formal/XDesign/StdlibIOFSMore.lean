/-
  XDesign.Stdlib.IOFSMore
  -----------------------
  Additional Lean models and machine-checked laws for pure helpers and data
  contracts in the stage0-closure modules

  * `stdlib/platform/io/io.x`
  * `stdlib/platform/fs/filesystem.x`

  The existing modules `XDesign.Stdlib.IO2` and
  `XDesign.Stdlib.PlatformFS` already cover the transfer helpers, open-mode
  selection, and insertion-sort membership/length contracts.  This file adds
  previously unmodelled contracts:

  * generic runtime-status -> `Result` error-kind mapping and text-result
    propagation;
  * `io_buffered_read_line` trailing-newline trimming, buffered reader/writer
    constructors, `io_read_lines`, `io_buffered_read_all`,
    `io_buffered_read_exact`, and the chunked `io_read_limited` loop;
  * `filesystem_open` validation/status/runtime composition, metadata and
    directory-entry field contracts, `filesystem_is_file` /
    `filesystem_is_directory`, the `filesystem_dir_entry_info` mode quirk,
    sortedness and invariant contracts for `filesystem_sort_strings`,
    recursive `filesystem_remove_all` control flow, `filesystem_copy`,
    `filesystem_is_empty_directory`, and `filesystem_file_size`.

  Strings and bytes are `List Nat`; runtime effects are abstract status or
  callback outcomes as documented in `formal/ProofLedgerIOFSMore.md`.
-/
import XDesign.StdlibPlatformFS
import XDesign.StdlibIO2

namespace XDesign.Stdlib.IOFSMore

open XDesign.Stdlib.PlatformFS

/-! ## Shared runtime-status and Result helpers -/

/-- `errors.from_runtime` failure-status mapping over the existing
`runtimeErrKind`: status `0` yields `ok` of the mapped payload, any non-zero
status yields the mapped error kind with the message abstracted to `[]`. -/
def statusResult (α : Type) (status : Int) (payload : Nat)
    (value : Nat → α) : Res α :=
  if status = 0 then Res.ok (value payload)
  else Res.err (runtimeErrKind status) []

theorem runtimeErrKind_pos (status : Int) (h : 1 ≤ status) :
    runtimeErrKind status = (status - 1).toNat := by
  unfold runtimeErrKind
  have hgt : status > 0 := by omega
  simp [hgt]

theorem runtimeErrKind_nonpos (status : Int) (h : status ≤ 0) :
    runtimeErrKind status = ekOther := by
  unfold runtimeErrKind
  have hnot : ¬ status > 0 := by omega
  simp [hnot]

theorem statusResult_ok_iff (α : Type) (status : Int) (payload : Nat)
    (value : Nat → α) :
    (∃ x : α, statusResult α status payload value = Res.ok x) ↔ status = 0 := by
  unfold statusResult
  by_cases h : status = 0
  · subst h
    simp [eq_comm]
  · simp [h]

theorem statusResult_error_kind (α : Type) (status : Int) (payload : Nat)
    (value : Nat → α) (h : status ≠ 0) :
    statusResult α status payload value =
      Res.err (runtimeErrKind status) [] := by
  unfold statusResult
  simp [h]

/-- Propagate a read result into a text conversion step
(`bytes.to_string`, modelled as an abstract callback `conv`). -/
def textResultModel (conv : List Nat → Res Str) : Res (List Nat) → Res Str
  | Res.ok data => conv data
  | Res.err k m => Res.err k m

theorem textResultModel_ok_iff (conv : List Nat → Res Str)
    (r : Res (List Nat)) (text : Str) :
    textResultModel conv r = Res.ok text ↔
      ∃ data : List Nat, r = Res.ok data ∧ conv data = Res.ok text := by
  cases r with
  | ok data => simp [textResultModel]
  | err k m => simp [textResultModel]

/-! ## `stdlib/platform/io/io.x` — line trimming, constructors and loops -/

/-- Strip one trailing CR, if present. -/
def dropTrailingCR (xs : List Nat) : List Nat :=
  match xs.reverse with
  | 13 :: rest => rest.reverse
  | _ => xs

/-- The trailing-newline trimming performed by `io_buffered_read_line`
(`io.x:254-265`): an empty line buffer yields `none`; otherwise one trailing
LF is removed and, only when that LF was removed, one preceding CR is removed.
An unterminated trailing CR is kept. -/
def ioTrimLineBytes (line : List Nat) : Option (List Nat) :=
  match line.reverse with
  | [] => none
  | 10 :: rest => some (dropTrailingCR rest.reverse)
  | _ => some line

theorem ioTrimLineBytes_nil : ioTrimLineBytes [] = none := rfl

theorem ioTrimLineBytes_append_nonl (pref : List Nat) (b : Nat)
    (hb : b ≠ 10) :
    ioTrimLineBytes (pref ++ [b]) = some (pref ++ [b]) := by
  unfold ioTrimLineBytes
  rw [List.reverse_append]
  simp [hb]

theorem ioTrimLineBytes_append_lf (pref : List Nat) :
    ioTrimLineBytes (pref ++ [10]) = some (dropTrailingCR pref) := by
  unfold ioTrimLineBytes
  rw [List.reverse_append]
  simp

/-- Record state produced by `io_buffered_reader` (`io.x:190-199`). -/
structure MoreBufReader where
  handle : Int
  capacity : Nat
  buffer : List Nat
  position : Nat
deriving DecidableEq, Repr

/-- `io_buffered_reader`: reject a non-positive capacity (runtime failure),
otherwise create a reader with an empty buffer at position 0. -/
def ioBufferedReaderCtor (handle : Int) (capacity : Int) :
    Option MoreBufReader :=
  if capacity ≤ 0 then none
  else
    some { handle := handle, capacity := capacity.toNat,
           buffer := [], position := 0 }

theorem ioBufferedReaderCtor_laws (handle capacity : Int) :
    (capacity ≤ 0 → ioBufferedReaderCtor handle capacity = none) ∧
    (0 < capacity →
      ioBufferedReaderCtor handle capacity =
        some { handle := handle, capacity := capacity.toNat,
               buffer := [], position := 0 }) := by
  constructor
  · intro h
    unfold ioBufferedReaderCtor
    simp [h]
  · intro h
    have hnot : ¬ capacity ≤ 0 := by omega
    unfold ioBufferedReaderCtor
    simp [hnot]

/-- Record state produced by `io_buffered_writer` (`io.x:276-284`). -/
structure MoreBufWriter where
  handle : Int
  capacity : Nat
  buffer : List Nat
deriving DecidableEq, Repr

/-- `io_buffered_writer`: reject a non-positive capacity, otherwise create a
writer with an empty buffer. -/
def ioBufferedWriterCtor (handle : Int) (capacity : Int) :
    Option MoreBufWriter :=
  if capacity ≤ 0 then none
  else
    some { handle := handle, capacity := capacity.toNat, buffer := [] }

theorem ioBufferedWriterCtor_laws (handle capacity : Int) :
    (capacity ≤ 0 → ioBufferedWriterCtor handle capacity = none) ∧
    (0 < capacity →
      ioBufferedWriterCtor handle capacity =
        some { handle := handle, capacity := capacity.toNat, buffer := [] }) := by
  constructor
  · intro h
    unfold ioBufferedWriterCtor
    simp [h]
  · intro h
    have hnot : ¬ capacity ≤ 0 := by omega
    unfold ioBufferedWriterCtor
    simp [hnot]

/-- Successful `some` line steps preceding a terminating `Option.none` or an
error. -/
def someLineSteps : List Str → List (Res (Option Str))
  | [] => []
  | x :: xs => Res.ok (some x) :: someLineSteps xs

/-- `io_read_lines` (`io.x:386-404`) over an abstract sequence of
`io_read_line` results: collect every successful line until `Option.none`
(EOF) or the first error. -/
def ioReadLinesModel : List (Res (Option Str)) → Res (List Str)
  | [] => Res.ok []
  | Res.err k m :: _ => Res.err k m
  | Res.ok none :: _ => Res.ok []
  | Res.ok (some line) :: rest =>
      match ioReadLinesModel rest with
      | Res.ok lines => Res.ok (line :: lines)
      | Res.err k m => Res.err k m

theorem ioReadLinesModel_nil : ioReadLinesModel [] = Res.ok [] := rfl

theorem ioReadLinesModel_prefix (pref : List Str)
    (rest : List (Res (Option Str))) (k : Nat) (m : Str) :
    ioReadLinesModel (someLineSteps pref ++ (Res.ok none :: rest)) =
        Res.ok pref ∧
    ioReadLinesModel (someLineSteps pref ++ (Res.err k m :: rest)) =
        Res.err k m := by
  induction pref with
  | nil =>
      constructor
      · simp [someLineSteps, ioReadLinesModel]
      · simp [someLineSteps, ioReadLinesModel]
  | cons a as ih =>
      constructor
      · simp only [someLineSteps, List.cons_append]
        unfold ioReadLinesModel
        rw [ih.1]
      · simp only [someLineSteps, List.cons_append]
        unfold ioReadLinesModel
        rw [ih.2]

/-- `io_buffered_read_all` (`io.x:477-496`) over an abstract sequence of
buffered-read chunks: append non-empty successful chunks until an empty chunk,
propagating the first error. -/
def ioBufferedReadAllModel : List (Res (List Nat)) → Res (List Nat)
  | [] => Res.ok []
  | Res.err k m :: _ => Res.err k m
  | Res.ok data :: rest =>
      if data.isEmpty then Res.ok []
      else
        match ioBufferedReadAllModel rest with
        | Res.ok out => Res.ok (data ++ out)
        | Res.err k m => Res.err k m

theorem ioBufferedReadAllModel_nil :
    ioBufferedReadAllModel [] = Res.ok [] := rfl

theorem ioBufferedReadAllModel_branches
    (rest : List (Res (List Nat))) (k : Nat) (m : Str) :
    ioBufferedReadAllModel (Res.err k m :: rest) = Res.err k m ∧
    ioBufferedReadAllModel (Res.ok [] :: rest) = Res.ok [] ∧
    (∀ (b : Nat) (bs : List Nat),
      ioBufferedReadAllModel (Res.ok (b :: bs) :: rest) =
        match ioBufferedReadAllModel rest with
        | Res.ok out => Res.ok ((b :: bs) ++ out)
        | Res.err k m => Res.err k m) := by
  refine ⟨rfl, ?_, ?_⟩
  · rw [ioBufferedReadAllModel]
    simp
  · intro b bs
    rw [ioBufferedReadAllModel]
    simp

/-- `io_buffered_read_exact` (`io.x:498-525`) loop over abstract buffered-read
steps.  `remaining` is natural; when a step overshoots the request the
natural subtraction clamps to 0 and the loop stops, matching the source's
`remaining > 0` loop condition after the integer becomes negative. -/
def ioBufferedReadExactLoop : Nat → List Nat → List (Res (List Nat)) →
    Res (List Nat)
  | 0, out, _ => Res.ok out
  | Nat.succ _, _, [] => Res.err ekInvalidData []
  | Nat.succ _, _, Res.err k m :: _ => Res.err k m
  | Nat.succ remaining, out, Res.ok data :: rest =>
      if data.isEmpty then Res.err ekInvalidData []
      else
        ioBufferedReadExactLoop (Nat.succ remaining - data.length)
          (out ++ data) rest

/-- `io_buffered_read_exact`: reject a negative count, otherwise run the loop
from an empty accumulator. -/
def ioBufferedReadExactModel (count : Int)
    (steps : List (Res (List Nat))) : Res (List Nat) :=
  if count < 0 then Res.err ekInvalidInput []
  else ioBufferedReadExactLoop count.toNat [] steps

theorem ioBufferedReadExactModel_negative (count : Int) (h : count < 0)
    (steps : List (Res (List Nat))) :
    ioBufferedReadExactModel count steps =
      Res.err ekInvalidInput [] := by
  unfold ioBufferedReadExactModel
  simp [h]

theorem ioBufferedReadExactModel_rejects (count : Int) (h : 0 < count)
    (rest : List (Res (List Nat))) (k : Nat) (m : Str) :
    ioBufferedReadExactModel count (Res.ok [] :: rest) =
        Res.err ekInvalidData [] ∧
    ioBufferedReadExactModel count (Res.err k m :: rest) =
        Res.err k m := by
  have hnot : ¬ count < 0 := by omega
  have hpos : count.toNat ≠ 0 := by
    intro hz
    have hle : count ≤ 0 := Int.toNat_eq_zero.mp hz
    omega
  obtain ⟨n, hn⟩ : ∃ n : Nat, count.toNat = Nat.succ n := by
    cases h : count.toNat with
    | zero => exact absurd h hpos
    | succ n => exact ⟨n, rfl⟩
  constructor
  · unfold ioBufferedReadExactModel
    rw [ite_eq_right hnot]
    rw [hn]
    rw [ioBufferedReadExactLoop]
    simp
  · unfold ioBufferedReadExactModel
    rw [ite_eq_right hnot]
    rw [hn]
    rw [ioBufferedReadExactLoop]

/-- Pointwise fit premise for `io_buffered_read_exact`: each consumed
non-empty chunk fits within the current remaining request.  This is the
contract `io_buffered_read` guarantees because it is called with
`max_bytes = remaining`. -/
def ioBufferedReadExactFits : Nat → List (Res (List Nat)) → Prop
  | _, [] => True
  | 0, _ => True
  | Nat.succ _, Res.err _ _ :: _ => True
  | Nat.succ _, Res.ok [] :: _ => True
  | Nat.succ remaining, Res.ok data :: rest =>
      data.length ≤ Nat.succ remaining ∧
        ioBufferedReadExactFits (Nat.succ remaining - data.length) rest

/-- Combined loop contract for `io_buffered_read_exact`: (a) any successful
result has at least the requested number of bytes, and (b) when each consumed
chunk fits within the current remaining request, the result has exactly that
number of bytes. -/
theorem ioBufferedReadExactLoop_spec (steps : List (Res (List Nat))) :
    (∀ (remaining : Nat) (acc out' : List Nat),
      ioBufferedReadExactLoop remaining acc steps = Res.ok out' →
      acc.length + remaining ≤ out'.length) ∧
    (∀ (remaining : Nat) (acc out' : List Nat),
      ioBufferedReadExactLoop remaining acc steps = Res.ok out' →
      ioBufferedReadExactFits remaining steps →
      out'.length = acc.length + remaining) := by
  induction steps with
  | nil =>
      constructor
      · intro remaining acc out' hloop
        cases remaining with
        | zero =>
            rw [ioBufferedReadExactLoop] at hloop
            simp only [Res.ok.injEq] at hloop
            subst hloop
            omega
        | succ n =>
            rw [ioBufferedReadExactLoop] at hloop
            simp at hloop
      · intro remaining acc out' hloop _
        cases remaining with
        | zero =>
            rw [ioBufferedReadExactLoop] at hloop
            simp only [Res.ok.injEq] at hloop
            subst hloop
            simp
        | succ n =>
            rw [ioBufferedReadExactLoop] at hloop
            simp at hloop
  | cons step rest ih =>
      constructor
      · intro remaining acc out' hloop
        cases remaining with
        | zero =>
            rw [ioBufferedReadExactLoop] at hloop
            simp only [Res.ok.injEq] at hloop
            subst hloop
            omega
        | succ n =>
            cases step with
            | err k m =>
                rw [ioBufferedReadExactLoop] at hloop
                simp at hloop
            | ok data =>
                cases data with
                | nil =>
                    rw [ioBufferedReadExactLoop] at hloop
                    simp at hloop
                | cons b bs =>
                    rw [ioBufferedReadExactLoop] at hloop
                    have hemp : List.isEmpty (b :: bs) = false := rfl
                    -- unfold the non-empty branch without touching rest call
                    simp only [hemp, Bool.false_eq_true, ite_false] at hloop
                    have hrec := ih.1 (Nat.succ n - (b :: bs).length)
                      (acc ++ (b :: bs)) out' hloop
                    rw [List.length_append] at hrec
                    omega
      · intro remaining acc out' hloop hfit
        cases remaining with
        | zero =>
            rw [ioBufferedReadExactLoop] at hloop
            simp only [Res.ok.injEq] at hloop
            subst hloop
            simp
        | succ n =>
            cases step with
            | err k m =>
                rw [ioBufferedReadExactLoop] at hloop
                simp at hloop
            | ok data =>
                cases data with
                | nil =>
                    rw [ioBufferedReadExactLoop] at hloop
                    simp at hloop
                | cons b bs =>
                    rw [ioBufferedReadExactLoop] at hloop
                    change (b :: bs).length ≤ Nat.succ n ∧
                      ioBufferedReadExactFits (Nat.succ n - (b :: bs).length)
                        rest at hfit
                    have hemp : List.isEmpty (b :: bs) = false := rfl
                    simp only [hemp, Bool.false_eq_true, ite_false] at hloop
                    have hrec := ih.2 (Nat.succ n - (b :: bs).length)
                      (acc ++ (b :: bs)) out' hloop hfit.2
                    rw [List.length_append] at hrec
                    rw [hrec]
                    have hle : (b :: bs).length ≤ Nat.succ n := hfit.1
                    omega

/-- Successful results of `io_buffered_read_exact` have at least `count`
bytes, and, under the per-step fit contract, exactly `count` bytes. -/
theorem ioBufferedReadExactModel_lengths (count : Int)
    (h : 0 ≤ count) (steps : List (Res (List Nat))) (out : List Nat)
    (hres : ioBufferedReadExactModel count steps = Res.ok out) :
    count.toNat ≤ out.length ∧
    (ioBufferedReadExactFits count.toNat steps →
      out.length = count.toNat) := by
  have hnot : ¬ count < 0 := by omega
  unfold ioBufferedReadExactModel at hres
  rw [ite_eq_right hnot] at hres
  have hspec := ioBufferedReadExactLoop_spec steps
  constructor
  · have hge := hspec.1 count.toNat [] out hres
    simpa using hge
  · intro hfit
    have heq := hspec.2 count.toNat [] out hres hfit
    simpa using heq

/-- The `io_min_integer(got, remaining)` request clamp used by
`io_read_limited`. -/
def ioLimitedTake (data : List Nat) (remaining : Nat) : Nat :=
  XDesign.Stdlib.IO2.ioMinInt data.length remaining

/-- Chunked loop for `io_read_limited` (`io.x:406-438`) over an abstract
stream of read results.  `[]` represents reaching EOF: the loop stops with
remaining 0. -/
def ioReadLimitedLoop (remaining : Nat) (out : List Nat) :
    List (Res (List Nat)) → Res (List Nat × Nat)
  | [] => Res.ok (out, 0)
  | Res.err k m :: _ =>
      if remaining = 0 then Res.ok (out, 0) else Res.err k m
  | Res.ok data :: rest =>
      if remaining = 0 then Res.ok (out, 0)
      else if data = [] then Res.ok (out, 0)
      else
        let take := ioLimitedTake data remaining
        let out' := out ++ data.take take
        let rem' := remaining - take
        if rem' = 0 then Res.ok (out', rem')
        else ioReadLimitedLoop rem' out' rest

theorem ioReadLimitedLoop_stopped_and_error (out : List Nat)
    (steps : List (Res (List Nat))) (k : Nat) (m : Str) :
    ioReadLimitedLoop 0 out steps = Res.ok (out, 0) ∧
    (∀ remaining : Nat, 0 < remaining →
      ioReadLimitedLoop remaining out (Res.err k m :: steps) =
        Res.err k m) := by
  constructor
  · cases steps with
    | nil => rfl
    | cons step rest =>
        cases step with
        | err k0 m0 =>
            rw [ioReadLimitedLoop]
            rw [ite_eq_left rfl]
        | ok data =>
            rw [ioReadLimitedLoop]
            rw [ite_eq_left rfl]
  · intro remaining hrem
    have hne : remaining ≠ 0 := by omega
    rw [ioReadLimitedLoop]
    rw [ite_eq_right hne]

theorem ioReadLimitedLoop_conservation (steps : List (Res (List Nat))) :
    ∀ (remaining : Nat) (out out' : List Nat) (rem' : Nat),
      ioReadLimitedLoop remaining out steps = Res.ok (out', rem') →
      out'.length + rem' ≤ out.length + remaining := by
  induction steps with
  | nil =>
      intro remaining out out' rem' h
      rw [ioReadLimitedLoop] at h
      simp only [Res.ok.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      omega
  | cons step rest ih =>
      intro remaining out out' rem' h
      cases step with
      | err k m =>
          by_cases hrem : remaining = 0
          · subst remaining
            rw [ioReadLimitedLoop] at h
            rw [ite_eq_left rfl] at h
            simp only [Res.ok.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, rfl⟩
            omega
          · rw [ioReadLimitedLoop] at h
            rw [ite_eq_right hrem] at h
            simp at h
      | ok data =>
          by_cases hrem : remaining = 0
          · subst remaining
            rw [ioReadLimitedLoop] at h
            rw [ite_eq_left rfl] at h
            simp only [Res.ok.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, rfl⟩
            omega
          · rw [ioReadLimitedLoop] at h
            rw [ite_eq_right hrem] at h
            by_cases hemp : data = []
            · subst data
              rw [ite_eq_left rfl] at h
              simp only [Res.ok.injEq, Prod.mk.injEq] at h
              rcases h with ⟨rfl, rfl⟩
              omega
            · rw [ite_eq_right hemp] at h
              have htake_le_rem :
                  ioLimitedTake data remaining ≤ remaining := by
                unfold ioLimitedTake
                exact XDesign.Stdlib.IO2.ioMinInt_le_right data.length remaining
              have htake_le_len :
                  ioLimitedTake data remaining ≤ data.length := by
                unfold ioLimitedTake
                exact XDesign.Stdlib.IO2.ioMinInt_le_left data.length remaining
              have hlen_take :
                  (data.take (ioLimitedTake data remaining)).length =
                    ioLimitedTake data remaining := by
                rw [List.length_take]
                exact Nat.min_eq_left htake_le_len
              have hout_len :
                  (out ++ data.take (ioLimitedTake data remaining)).length =
                    out.length + ioLimitedTake data remaining := by
                rw [List.length_append, hlen_take]
              by_cases hrem2 : remaining - ioLimitedTake data remaining = 0
              · rw [ite_eq_left hrem2] at h
                simp only [Res.ok.injEq, Prod.mk.injEq] at h
                rcases h with ⟨rfl, rfl⟩
                rw [hout_len]
                omega
              · rw [ite_eq_right hrem2] at h
                have hrec := ih (remaining - ioLimitedTake data remaining)
                  (out ++ data.take (ioLimitedTake data remaining)) out' rem' h
                rw [hout_len] at hrec
                omega

/-- Over an all-success chunk stream, the accumulated limited-read output is
a prefix of the flattened chunks (`out' = out ++ chunks.flatten.take k` for
some `k`). -/
theorem ioReadLimitedLoop_all_ok_output (chunks : List (List Nat)) :
    ∀ (remaining : Nat) (out out' : List Nat) (rem' : Nat),
      ioReadLimitedLoop remaining out
          (chunks.map (fun c => Res.ok c)) = Res.ok (out', rem') →
      ∃ k : Nat, out' = out ++ chunks.flatten.take k := by
  induction chunks with
  | nil =>
      intro remaining out out' rem' h
      rw [List.map_nil, ioReadLimitedLoop] at h
      simp only [Res.ok.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, _⟩
      exact ⟨0, by simp⟩
  | cons c cs ih =>
      intro remaining out out' rem' h
      rw [List.map_cons] at h
      by_cases hrem : remaining = 0
      · subst remaining
        rw [ioReadLimitedLoop] at h
        rw [ite_eq_left rfl] at h
        simp only [Res.ok.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, _⟩
        exact ⟨0, by simp⟩
      · rw [ioReadLimitedLoop] at h
        rw [ite_eq_right hrem] at h
        by_cases hemp : c = []
        · subst c
          rw [ite_eq_left rfl] at h
          simp only [Res.ok.injEq, Prod.mk.injEq] at h
          rcases h with ⟨rfl, _⟩
          exact ⟨0, by simp⟩
        · rw [ite_eq_right hemp] at h
          have htake_le_rem :
              ioLimitedTake c remaining ≤ remaining := by
            unfold ioLimitedTake
            exact XDesign.Stdlib.IO2.ioMinInt_le_right c.length remaining
          have htake_le_len :
              ioLimitedTake c remaining ≤ c.length := by
            unfold ioLimitedTake
            exact XDesign.Stdlib.IO2.ioMinInt_le_left c.length remaining
          by_cases hrem2 : remaining - ioLimitedTake c remaining = 0
          · rw [ite_eq_left hrem2] at h
            simp only [Res.ok.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, _⟩
            refine ⟨ioLimitedTake c remaining, ?_⟩
            simp only [List.flatten_cons]
            rw [List.take_append_of_le_length htake_le_len]
          · rw [ite_eq_right hrem2] at h
            have htake_eq_len : ioLimitedTake c remaining = c.length := by
              by_cases hlt : c.length < remaining
              · unfold ioLimitedTake
                unfold XDesign.Stdlib.IO2.ioMinInt
                simp [hlt]
              · exfalso
                have htake_rem : ioLimitedTake c remaining = remaining := by
                  unfold ioLimitedTake
                  unfold XDesign.Stdlib.IO2.ioMinInt
                  simp [hlt]
                have hsub : remaining - ioLimitedTake c remaining = 0 := by
                  rw [htake_rem, Nat.sub_self]
                exact hrem2 hsub
            have hrec := ih (remaining - ioLimitedTake c remaining)
              (out ++ c.take (ioLimitedTake c remaining)) out' rem' h
            obtain ⟨k, hk⟩ := hrec
            refine ⟨ioLimitedTake c remaining + k, ?_⟩
            rw [hk]
            have htake_full : c.take (ioLimitedTake c remaining) = c := by
              rw [htake_eq_len]
              exact List.take_of_length_le (Nat.le_refl c.length)
            rw [htake_full]
            rw [htake_eq_len]
            simp only [List.flatten_cons]
            rw [List.take_append]
            have hleft : List.take (c.length + k) c = c := by
              exact List.take_of_length_le (by omega)
            have hright :
                List.take (c.length + k - c.length) cs.flatten =
                  List.take k cs.flatten := by
              have hsub : c.length + k - c.length = k := by omega
              rw [hsub]
            rw [hleft, hright]
            simp [List.append_assoc]

/-! ## `stdlib/platform/fs/filesystem.x` — open, metadata, entries, sorting,
removal and file size -/

/-- `filesystem_open` (`filesystem.x:38-83`) result wrapper: validation and
mode selection via the existing `Filesystem.openMode`, then runtime status. -/
structure MoreFile where
  handle : Int
deriving DecidableEq, Repr

def filesystemOpenModel (read write append create truncate ex : Bool)
    (status : Int) (handle : Int) :
    Res (MoreFile × Filesystem.OpenMode) :=
  match Filesystem.openMode read write append create truncate ex with
  | Res.err k m => Res.err k m
  | Res.ok mode =>
      if status = 0 then Res.ok ({ handle := handle }, mode)
      else Res.err (runtimeErrKind status) []

theorem filesystemOpenModel_validation_error
    (read write append create truncate ex : Bool) (k : Nat) (m : Str)
    (status : Int) (handle : Int)
    (h : Filesystem.openMode read write append create truncate ex =
      Res.err k m) :
    filesystemOpenModel read write append create truncate ex status handle =
      Res.err k m := by
  unfold filesystemOpenModel
  rw [h]

theorem filesystemOpenModel_status
    (read write append create truncate ex : Bool) (mode : Filesystem.OpenMode)
    (h : Filesystem.openMode read write append create truncate ex =
      Res.ok mode) (handle : Int) :
    filesystemOpenModel read write append create truncate ex 0 handle =
        Res.ok ({ handle := handle }, mode) ∧
    (∀ status : Int, status ≠ 0 →
      filesystemOpenModel read write append create truncate ex status handle =
        Res.err (runtimeErrKind status) []) := by
  constructor
  · unfold filesystemOpenModel
    rw [h]
    dsimp only
    rw [ite_eq_left rfl]
  · intro status hs
    unfold filesystemOpenModel
    rw [h]
    dsimp only
    rw [ite_eq_right hs]

/-- `filesystem_file_info` / `filesystem_dir_entry_info` record fields.  The
instant conversion `time.instant_from_unix_nanoseconds` is represented by the
`modifiedNs` field. -/
structure MoreFileInfo where
  size : Nat
  isFile : Bool
  isDirectory : Bool
  modifiedNs : Int
  nameText : Str
  modeValue : Nat
  sysValue : Nat
deriving DecidableEq, Repr

/-- `filesystem_metadata` (`filesystem.x:229-243`) record construction from a
runtime status and `(size, is_file, is_directory, modified_ns)` payload. -/
def filesystemMetadataModel (status : Int) (size : Nat)
    (isFile isDirectory : Bool) (modifiedNs : Int) (path : Str) :
    Res MoreFileInfo :=
  if status = 0 then
    Res.ok { size := size, isFile := isFile, isDirectory := isDirectory,
             modifiedNs := modifiedNs, nameText := path,
             modeValue := 0, sysValue := 0 }
  else Res.err (runtimeErrKind status) []

theorem filesystemMetadataModel_failure (status : Int) (h : status ≠ 0)
    (size : Nat) (isFile isDirectory : Bool) (modifiedNs : Int) (path : Str) :
    filesystemMetadataModel status size isFile isDirectory modifiedNs path =
      Res.err (runtimeErrKind status) [] := by
  unfold filesystemMetadataModel
  rw [ite_eq_right h]

theorem filesystemMetadataModel_ok_iff (status : Int) (size : Nat)
    (isFile isDirectory : Bool) (modifiedNs : Int) (path : Str)
    (info : MoreFileInfo) :
    filesystemMetadataModel status size isFile isDirectory modifiedNs path =
        Res.ok info ↔
      status = 0 ∧
      info = { size := size, isFile := isFile,
               isDirectory := isDirectory, modifiedNs := modifiedNs,
               nameText := path, modeValue := 0, sysValue := 0 } := by
  unfold filesystemMetadataModel
  by_cases h : status = 0
  · subst h
    simp [eq_comm]
  · simp [h]

/-- `filesystem_is_file` (`filesystem.x:245-251`). -/
def filesystemIsFileModel (info : Res MoreFileInfo) : Bool :=
  match info with
  | Res.ok m => m.isFile
  | Res.err _ _ => false

/-- `filesystem_is_directory` (`filesystem.x:253-259`). -/
def filesystemIsDirectoryModel (info : Res MoreFileInfo) : Bool :=
  match info with
  | Res.ok m => m.isDirectory
  | Res.err _ _ => false

theorem filesystemIsFileDirectoryModel_metadata (status : Int) (size : Nat)
    (isFile isDirectory : Bool) (modifiedNs : Int) (path : Str) :
    filesystemIsFileModel
        (filesystemMetadataModel status size isFile isDirectory modifiedNs path) =
        (if status = 0 then isFile else false) ∧
    filesystemIsDirectoryModel
        (filesystemMetadataModel status size isFile isDirectory modifiedNs path) =
        (if status = 0 then isDirectory else false) := by
  constructor
  · unfold filesystemIsFileModel filesystemMetadataModel
    by_cases h : status = 0
    · simp [h]
    · simp [h]
  · unfold filesystemIsDirectoryModel filesystemMetadataModel
    by_cases h : status = 0
    · simp [h]
    · simp [h]

/-- Raw `(name, is_file, is_directory)` tuples returned by the runtime
directory listing primitive. -/
abbrev RawDirEntry := Str × Bool × Bool

/-- `DirEntry` record produced by `filesystem_list_directory`. -/
structure MoreDirEntry where
  name : Str
  isFile : Bool
  isDirectory : Bool
deriving DecidableEq, Repr

def dirEntryOfRaw (t : RawDirEntry) : MoreDirEntry :=
  { name := t.1, isFile := t.2.1, isDirectory := t.2.2 }

def listDirEntries : List RawDirEntry → List MoreDirEntry
  | [] => []
  | t :: ts => dirEntryOfRaw t :: listDirEntries ts

/-- `filesystem_list_directory` (`filesystem.x:261-274`) array conversion:
order and each tuple field are preserved. -/
theorem listDirEntries_spec (payload : List RawDirEntry) :
    (listDirEntries payload).length = payload.length ∧
    (∀ i : Nat, (listDirEntries payload)[i]? =
      (payload[i]?).map dirEntryOfRaw) := by
  constructor
  · induction payload with
    | nil => rfl
    | cons t ts ih => simp [listDirEntries, ih]
  · intro i
    induction payload generalizing i with
    | nil => simp [listDirEntries]
    | cons t ts ih =>
        cases i with
        | zero => simp [listDirEntries]
        | succ n => simp [listDirEntries, ih n]

def filesystemListDirectoryModel (status : Int)
    (payload : List RawDirEntry) : Res (List MoreDirEntry) :=
  if status = 0 then Res.ok (listDirEntries payload)
  else Res.err (runtimeErrKind status) []

theorem filesystemListDirectoryModel_contract (status : Int)
    (payload : List RawDirEntry) :
    (status = 0 →
      filesystemListDirectoryModel status payload =
        Res.ok (listDirEntries payload)) ∧
    (status ≠ 0 →
      filesystemListDirectoryModel status payload =
        Res.err (runtimeErrKind status) []) := by
  constructor
  · intro h
    unfold filesystemListDirectoryModel
    rw [ite_eq_left h]
  · intro h
    unfold filesystemListDirectoryModel
    rw [ite_eq_right h]

def fileInfoNameModel (info : MoreFileInfo) : Str := info.nameText

def fileInfoSysModel (info : MoreFileInfo) : Nat := info.sysValue

/-- `filesystem_dir_entry_info` (`filesystem.x:536-545`).  Note the source
hard-codes `mode_value: 2147483648` for every entry, including regular files. -/
def dirEntryInfoModel (entry : MoreDirEntry) (now : Int) : MoreFileInfo :=
  { size := 0, isFile := entry.isFile, isDirectory := entry.isDirectory,
    modifiedNs := now, nameText := entry.name,
    modeValue := 2147483648, sysValue := 0 }

theorem dirEntryInfoModel_contract (entry : MoreDirEntry) (now : Int) :
    dirEntryInfoModel entry now =
        { size := 0, isFile := entry.isFile,
          isDirectory := entry.isDirectory, modifiedNs := now,
          nameText := entry.name, modeValue := 2147483648,
          sysValue := 0 } ∧
    Filesystem.fileInfoMode entry.isDirectory 0 =
        (if entry.isDirectory then 2147483648 else 0) ∧
    (entry.isDirectory = false →
      Filesystem.fileInfoMode (dirEntryInfoModel entry now).isDirectory 0 = 0) := by
  refine ⟨rfl, ?_, ?_⟩
  · unfold Filesystem.fileInfoMode
    by_cases h : entry.isDirectory <;> simp [h]
  · intro h
    simp [Filesystem.fileInfoMode, dirEntryInfoModel, h]

theorem fileInfoAccessors_of_metadata (status : Int) (size : Nat)
    (isFile isDirectory : Bool) (modifiedNs : Int) (path : Str)
    (info : MoreFileInfo)
    (h : filesystemMetadataModel status size isFile isDirectory modifiedNs path =
      Res.ok info) :
    fileInfoNameModel info = path ∧ fileInfoSysModel info = 0 := by
  have hok :=
    (filesystemMetadataModel_ok_iff status size isFile isDirectory modifiedNs
      path info).mp h
  rcases hok with ⟨_, rfl⟩
  simp [fileInfoNameModel, fileInfoSysModel]

/-! ### `filesystem_sort_strings` — strict order and in-place insertion model -/

theorem strLt_irrefl (a : Str) : Filesystem.strLt a a = false := by
  have hself : Filesystem.strCompare a a = Ordering.eq := by
    induction a with
    | nil => rfl
    | cons x xs ih =>
        unfold Filesystem.strCompare
        simp [ih]
  unfold Filesystem.strLt
  rw [hself]
  rfl

theorem strLt_trans (a b c : Str)
    (hab : Filesystem.strLt a b = true)
    (hbc : Filesystem.strLt b c = true) :
    Filesystem.strLt a c = true := by
  unfold Filesystem.strLt at hab hbc ⊢
  rw [beq_iff_eq] at hab hbc ⊢
  induction a generalizing b c with
  | nil =>
      cases b with
      | nil => simp [Filesystem.strCompare] at hab
      | cons y ys =>
          cases c with
          | nil => simp [Filesystem.strCompare] at hbc
          | cons z zs =>
              unfold Filesystem.strCompare
              rfl
  | cons x xs ih =>
      cases b with
      | nil => simp [Filesystem.strCompare] at hab
      | cons y ys =>
          cases c with
          | nil => simp [Filesystem.strCompare] at hbc
          | cons z zs =>
              unfold Filesystem.strCompare at hab hbc ⊢
              by_cases hlt1 : x < y
              · simp only [hlt1, ite_true] at hab
                by_cases hlt2 : y < z
                · have hxz : x < z := by omega
                  simp [hxz]
                · by_cases hgt2 : y > z
                  · simp [hlt2, hgt2] at hbc
                  · have hyz : y = z := by omega
                    subst hyz
                    simp [hlt1]
              · by_cases hgt1 : x > y
                · simp [hlt1, hgt1] at hab
                · have hxy : x = y := by omega
                  subst hxy
                  simp only [hlt1, ite_false] at hab
                  by_cases hlt2 : x < z
                  · simp [hlt2]
                  · by_cases hgt2 : x > z
                    · simp [hlt2, hgt2] at hbc
                    · have hxz : x = z := by omega
                      subst hxz
                      simp only [hlt2, ite_false] at hbc
                      simp only [hlt2, ite_false]
                      exact ih ys zs hab hbc

/-- Sortedness used for `filesystem_sort_strings`: every later string is not
strictly smaller than an earlier one. -/
def SortedStrings : List Str → Prop
  | [] => True
  | x :: xs =>
      (∀ y ∈ xs, Filesystem.strLt y x = false) ∧ SortedStrings xs

theorem insertStr_sorted (x : Str) (l : List Str) (hs : SortedStrings l) :
    SortedStrings (Filesystem.insertStr x l) := by
  induction l with
  | nil =>
      rw [Filesystem.insertStr]
      simp [SortedStrings]
  | cons y ys ih =>
      rw [Filesystem.insertStr]
      by_cases hxy : Filesystem.strLt x y = true
      · rw [ite_eq_left hxy]
        unfold SortedStrings at hs ⊢
        refine ⟨?_, hs⟩
        intro z hz
        rcases List.mem_cons.mp hz with hzy_eq | hzys
        · rw [hzy_eq]
          by_cases hyx : Filesystem.strLt y x = true
          · have htrans := strLt_trans x y x hxy hyx
            rw [strLt_irrefl x] at htrans
            exact absurd htrans (by simp)
          · simpa using hyx
        · by_cases hzx : Filesystem.strLt z x = true
          · have hzy := strLt_trans z x y hzx hxy
            rw [hs.1 z hzys] at hzy
            exact absurd hzy (by simp)
          · simpa using hzx
      · rw [ite_eq_right hxy]
        unfold SortedStrings at hs ⊢
        refine ⟨?_, ?_⟩
        · intro z hz
          have hmem : z = x ∨ z ∈ ys :=
            (Filesystem.insertStr_mem x z ys).mp hz
          rcases hmem with rfl | hzys
          · simpa using hxy
          · exact hs.1 z hzys
        · exact ih hs.2

/-- Functional model of the outer loop of `filesystem_sort_strings`
(`filesystem.x:328-341`): starting from the sorted one-element prefix
`[items[0]]`, each next value is inserted into the sorted prefix. -/
def sortStringsLeftAux : List Str → List Str → List Str
  | acc, [] => acc
  | acc, x :: xs => sortStringsLeftAux (Filesystem.insertStr x acc) xs

def sortStringsLeft : List Str → List Str
  | [] => []
  | x :: xs => sortStringsLeftAux [x] xs

theorem sortStringsLeftAux_sorted (acc items : List Str)
    (hs : SortedStrings acc) :
    SortedStrings (sortStringsLeftAux acc items) := by
  induction items generalizing acc with
  | nil => exact hs
  | cons x xs ih =>
      rw [sortStringsLeftAux]
      exact ih (Filesystem.insertStr x acc) (insertStr_sorted x acc hs)

theorem sortStringsLeftAux_invariants (acc items : List Str) :
    (sortStringsLeftAux acc items).length = acc.length + items.length ∧
    (∀ y : Str,
      y ∈ sortStringsLeftAux acc items ↔ y ∈ acc ∨ y ∈ items) := by
  induction items generalizing acc with
  | nil =>
      simp [sortStringsLeftAux]
  | cons x xs ih =>
      rw [sortStringsLeftAux]
      have hinsLen : ∀ (x : Str) (l : List Str),
          (Filesystem.insertStr x l).length = l.length + 1 := by
        intro x l
        induction l with
        | nil => simp [Filesystem.insertStr]
        | cons y ys ih2 =>
            rw [Filesystem.insertStr]
            by_cases h : Filesystem.strLt x y = true
            · rw [ite_eq_left h]
              simp
            · rw [ite_eq_right h]
              simp [ih2]
      have hrec := ih (Filesystem.insertStr x acc)
      constructor
      · rw [hrec.1, hinsLen x acc]
        simp [Nat.add_comm, Nat.add_left_comm]
      · intro y
        rw [hrec.2, Filesystem.insertStr_mem]
        simp only [List.mem_cons]
        constructor
        · rintro ((h_yx | hacc) | hxs)
          · exact Or.inr (Or.inl h_yx)
          · exact Or.inl hacc
          · exact Or.inr (Or.inr hxs)
        · rintro (hacc | hrest)
          · exact Or.inl (Or.inr hacc)
          · rcases hrest with h_yx | hxs
            · exact Or.inl (Or.inl h_yx)
            · exact Or.inr hxs

theorem sortStringsLeft_contract (items : List Str) :
    SortedStrings (sortStringsLeft items) ∧
    (sortStringsLeft items).length = items.length ∧
    (∀ y : Str, y ∈ sortStringsLeft items ↔ y ∈ items) := by
  cases items with
  | nil => simp [sortStringsLeft, SortedStrings]
  | cons x xs =>
      rw [sortStringsLeft]
      have hs : SortedStrings [x] := by simp [SortedStrings]
      have hsort := sortStringsLeftAux_sorted [x] xs hs
      have hinv := sortStringsLeftAux_invariants [x] xs
      refine ⟨hsort, ?_, ?_⟩
      · simpa [Nat.add_comm] using hinv.1
      · intro y
        rw [hinv.2]
        simp

/-! ### `filesystem_remove_all`, `filesystem_copy`,
`filesystem_is_empty_directory`, `filesystem_file_size` -/

def removeAllChildren (recurse : Str → Res Unit)
    (removeDir : Str → Res Unit) (join : Str → Str → Str) (target : Str) :
    List MoreDirEntry → Res Unit
  | [] => removeDir target
  | e :: es =>
      match recurse (join target e.name) with
      | Res.err k m => Res.err k m
      | Res.ok _ => removeAllChildren recurse removeDir join target es

/-- One recursive step of `filesystem_remove_all` (`filesystem.x:343-379`).
`recurse` abstracts the recursive call on a child path. -/
def filesystemRemoveAllStep
    (metadata : Str → Res MoreFileInfo)
    (listDir : Str → Res (List MoreDirEntry))
    (removeFile removeDir : Str → Res Unit)
    (join : Str → Str → Str)
    (recurse : Str → Res Unit) (target : Str) : Res Unit :=
  match metadata target with
  | Res.err k m => if k = ekNotFound then Res.ok () else Res.err k m
  | Res.ok info =>
      if info.isDirectory then
        match listDir target with
        | Res.err k m => Res.err k m
        | Res.ok entries =>
            removeAllChildren recurse removeDir join target entries
      else removeFile target

theorem filesystemRemoveAllStep_metadata_error
    (metadata : Str → Res MoreFileInfo)
    (listDir : Str → Res (List MoreDirEntry))
    (removeFile removeDir : Str → Res Unit)
    (join : Str → Str → Str) (recurse : Str → Res Unit) (target : Str)
    (k : Nat) (m : Str) (h : metadata target = Res.err k m) :
    filesystemRemoveAllStep metadata listDir removeFile removeDir join recurse
        target =
      (if k = ekNotFound then Res.ok () else Res.err k m) := by
  unfold filesystemRemoveAllStep
  rw [h]

theorem filesystemRemoveAllStep_file_and_empty_dir
    (metadata : Str → Res MoreFileInfo)
    (listDir : Str → Res (List MoreDirEntry))
    (removeFile removeDir : Str → Res Unit)
    (join : Str → Str → Str) (recurse : Str → Res Unit) (target : Str)
    (info : MoreFileInfo)
    (hmeta : metadata target = Res.ok info)
    (hlist : listDir target = Res.ok []) :
    (info.isDirectory = false →
      filesystemRemoveAllStep metadata listDir removeFile removeDir join
          recurse target = removeFile target) ∧
    (info.isDirectory = true →
      filesystemRemoveAllStep metadata listDir removeFile removeDir join
          recurse target = removeDir target) := by
  constructor
  · intro hnd
    unfold filesystemRemoveAllStep
    rw [hmeta]
    dsimp only
    have hnot : ¬ (info.isDirectory = true) := by simp [hnd]
    rw [ite_eq_right hnot]
  · intro hd
    unfold filesystemRemoveAllStep
    rw [hmeta]
    dsimp only
    rw [ite_eq_left hd]
    rw [hlist]
    dsimp only
    rw [removeAllChildren]

theorem filesystemRemoveAllStep_dir_errors
    (metadata : Str → Res MoreFileInfo)
    (listDir : Str → Res (List MoreDirEntry))
    (removeFile removeDir : Str → Res Unit)
    (join : Str → Str → Str) (recurse : Str → Res Unit) (target : Str)
    (info : MoreFileInfo) (hmeta : metadata target = Res.ok info)
    (hd : info.isDirectory = true)
    (k : Nat) (m : Str) (e : MoreDirEntry) (es : List MoreDirEntry) :
    (listDir target = Res.err k m →
      filesystemRemoveAllStep metadata listDir removeFile removeDir join
          recurse target = Res.err k m) ∧
    (listDir target = Res.ok (e :: es) →
      recurse (join target e.name) = Res.err k m →
      filesystemRemoveAllStep metadata listDir removeFile removeDir join
          recurse target = Res.err k m) := by
  constructor
  · intro hlist
    unfold filesystemRemoveAllStep
    rw [hmeta]
    dsimp only
    rw [ite_eq_left hd]
    rw [hlist]
  · intro hlist hrec
    unfold filesystemRemoveAllStep
    rw [hmeta]
    dsimp only
    rw [ite_eq_left hd]
    rw [hlist]
    dsimp only
    rw [removeAllChildren]
    rw [hrec]

/-- `filesystem_copy` (`filesystem.x:316-326`): read the source, then write
the same bytes to the destination; read errors win and are propagated. -/
def filesystemCopyModel (read : Res (List Nat))
    (write : List Nat → Res Unit) : Res Unit :=
  match read with
  | Res.err k m => Res.err k m
  | Res.ok data => write data

theorem filesystemCopyModel_contract (read : Res (List Nat))
    (write : List Nat → Res Unit) :
    (∀ k m, read = Res.err k m →
      filesystemCopyModel read write = Res.err k m) ∧
    (∀ data, read = Res.ok data →
      filesystemCopyModel read write = write data) := by
  constructor
  · intro k m h
    unfold filesystemCopyModel
    rw [h]
  · intro data h
    unfold filesystemCopyModel
    rw [h]

/-- `filesystem_is_empty_directory` (`filesystem.x:416-426`). -/
def filesystemIsEmptyDirectoryModel (listed : Res (List MoreDirEntry)) :
    Res Bool :=
  match listed with
  | Res.ok entries => Res.ok (entries.length == 0)
  | Res.err k m => Res.err k m

theorem filesystemIsEmptyDirectoryModel_contract
    (entries : List MoreDirEntry) (k : Nat) (m : Str) (b : Bool) :
    (filesystemIsEmptyDirectoryModel (Res.ok entries) = Res.ok b ↔
      b = (entries.length == 0)) ∧
    filesystemIsEmptyDirectoryModel (Res.err k m) = Res.err k m := by
  constructor
  · unfold filesystemIsEmptyDirectoryModel
    simp [eq_comm]
  · rfl

/-- `filesystem_file_size` (`filesystem.x:133-159`): tell, seek to end,
restore the original position, and return the end position. -/
def filesystemFileSizeModel (tell : Res Nat) (seekEnd : Res Nat)
    (seekRestore : Nat → Res Unit) : Res Nat :=
  match tell with
  | Res.err k m => Res.err k m
  | Res.ok pos =>
      match seekEnd with
      | Res.err k m => Res.err k m
      | Res.ok size =>
          match seekRestore pos with
          | Res.err k m => Res.err k m
          | Res.ok _ => Res.ok size

theorem filesystemFileSizeModel_contract (pos size : Nat)
    (seekRestore : Nat → Res Unit) (k : Nat) (m : Str) :
    filesystemFileSizeModel (Res.err k m) (Res.ok size) seekRestore =
        Res.err k m ∧
    filesystemFileSizeModel (Res.ok pos) (Res.err k m) seekRestore =
        Res.err k m ∧
    (∀ (k2 : Nat) (m2 : Str), seekRestore pos = Res.err k2 m2 →
      filesystemFileSizeModel (Res.ok pos) (Res.ok size) seekRestore =
        Res.err k2 m2) ∧
    (seekRestore pos = Res.ok () →
      filesystemFileSizeModel (Res.ok pos) (Res.ok size) seekRestore =
        Res.ok size) := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · intro k2 m2 h
    unfold filesystemFileSizeModel
    dsimp only
    rw [h]
  · intro h
    unfold filesystemFileSizeModel
    dsimp only
    rw [h]

end XDesign.Stdlib.IOFSMore
