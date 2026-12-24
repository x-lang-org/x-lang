/-
  XDesign.Stdlib.CoreMore
  -----------------------
  Lean 4 core-only (`Init`) contract models for additional pure surfaces of
  the X standard library core modules:

  * `stdlib/core/data/jsontext.x`   — options, kind names, syntactic-error
                                      framing, token clone/uint helpers and
                                      encoder/decoder stack helpers.
  * `stdlib/core/lang/testing_ext.x` — benchmark result formatting, log line
                                      joining, run-tests aggregation, cleanup
                                      ordering and M-run status.
  * `stdlib/core/text/fmtx.x`       — FormattingOptions updates/getters,
                                      Formatter write/pad effects and the
                                      non-exhaustive DebugMap builder.
  * `stdlib/core/math/cdecimal.x`   — format bounds, constructors, predicates,
                                      negation and finite special formatting.
  * `stdlib/core/lang/panicx.x`     — const-panic message table, hook registry
                                      transitions and backtrace capture states.
  * `stdlib/core/lang/errorx.x`     — error matching/joining order laws and
                                      timeout message case-folding laws.
  * `stdlib/core/lang/intr3x.x`     — TypeId equality/field access, assertion
                                      guard messages, SVE tuples and va_list
                                      copy commutation.

  Complements the earlier `StdlibCompatLang` (errorx/intr3x/panicx/testing_ext),
  `StdlibData2` (jsontext pointer/kinds/options), `StdlibFormats`/`StdlibMath2`
  (fmtx padding/debug builders, cdecimal rounding/quantize) proofs and does not
  re-prove their laws.  See `formal/ProofLedgerCoreMore.md` for the full list
  and the honest gaps.  No Mathlib; runtime FFI and mutable aliasing are
  abstracted.
-/
import Init

namespace XDesign.Stdlib.CoreMore

/-- X `string` values are represented as lists of characters. -/
abbrev Str := List Char

/-- Convert a Lean string literal to a list of characters. -/
def sc (s : String) : Str := s.toList

/-- Signed decimal rendering of an `Int` matching `string(n)` for our model. -/
def intChars (n : Int) : Str :=
  if n < 0 then '-' :: Nat.toDigits 10 n.natAbs else Nat.toDigits 10 n.toNat

/-- `count` repeats of a fill character; negative counts yield the empty list. -/
def repeatChar (c : Char) (count : Nat) : Str := List.replicate count c

/-! ## 1. `jsontext.x` — options, kind names, syntax errors, token/stack helpers -/

namespace JsonText

/-- `record JsonTextOptions` (`jsontext.x:37-41`). -/
structure Options where
  flags : List Str
  indent : Str
  indentPrefix : Str
  deriving DecidableEq

/-- `jsontext_options()` (`jsontext.x:63-65`). -/
def optionsNew : Options :=
  { flags := [], indent := [], indentPrefix := [] }

/-- `jsontext_copy_options` (`jsontext.x:67-75`); the element copy loop has the
    same observable field values as the original record. -/
def copyOptions (o : Options) : Options :=
  { flags := o.flags, indent := o.indent, indentPrefix := o.indentPrefix }

/-- `jsontext_add_option` (`jsontext.x:77-81`): appends one flag. -/
def addOption (o : Options) (flag : Str) : Options :=
  { o with flags := o.flags ++ [flag] }

/-- `jsontext_with_indent` (`jsontext.x:101-105`). -/
def withIndent (o : Options) (indent : Str) : Options :=
  { o with indent := indent }

/-- `jsontext_with_indent_prefix` (`jsontext.x:106-110`). -/
def withIndentPrefix (o : Options) (pref : Str) : Options :=
  { o with indentPrefix := pref }

/-- `jsontext_kind_string` (`jsontext.x:111-125`), including the fallback to
    `"Invalid"` for any kind outside `0..9`. -/
def kindString (kind : Int) : Str :=
  if kind = 0 then sc "Invalid"
  else if kind = 1 then sc "Null"
  else if kind = 2 then sc "False"
  else if kind = 3 then sc "True"
  else if kind = 4 then sc "Number"
  else if kind = 5 then sc "String"
  else if kind = 6 then sc "BeginObject"
  else if kind = 7 then sc "EndObject"
  else if kind = 8 then sc "BeginArray"
  else if kind = 9 then sc "EndArray"
  else sc "Invalid"

/-- `jsontext_syntactic_error_string` (`jsontext.x:189-193`). -/
def syntacticErrorString (byteOffset : Int) (pointer message : Str) : Str :=
  sc "jsontext: syntax error at byte " ++ intChars byteOffset ++
    sc " (" ++ pointer ++ sc "): " ++ message

/-- `record JsonTextToken` (`jsontext.x:43-46`). -/
structure Token where
  kind : Int
  text : Str
  deriving DecidableEq

/-- `jsontext_token_clone` (`jsontext.x:183-185`). -/
def tokenClone (t : Token) : Token := { kind := t.kind, text := t.text }

/-- `jsontext_token_kind` (`jsontext.x:135-137`). -/
def tokenKind (t : Token) : Int := t.kind

/-- `jsontext_token_raw` (`jsontext.x:187-189`). -/
def tokenRaw (t : Token) : Str := t.text

/-- Pure control-flow tail of `jsontext_token_uint` (`jsontext.x:159-170`):
    a parsed integer is accepted iff it is non-negative. -/
def tokenUintCheck : Option Int → Option Int
  | none => none
  | some v => if v < 0 then none else some v

/-- `jsontext_encoder_stack_index` (`jsontext.x:547-550`): `-1` on an empty
    stack, otherwise the last element. -/
def stackIndex (xs : List Int) : Int := xs.getLast?.getD (-1)

/-- `jsontext_encoder_stack_pointer` (`jsontext.x:552-560`) over an integer
    stack: each element contributes `"/" + string(index)`. -/
def stackPointer : List Int → Str
  | [] => []
  | x :: xs => sc "/" ++ intChars x ++ stackPointer xs

/-- Options copy/update field preservation (`jsontext.x:37-110`). -/
theorem jt_options_contract (o : Options) (flag indent pref : Str) :
    (copyOptions o).flags = o.flags ∧
    (copyOptions o).indent = o.indent ∧
    (copyOptions o).indentPrefix = o.indentPrefix ∧
    optionsNew.flags = [] ∧
    optionsNew.indent = [] ∧
    optionsNew.indentPrefix = [] ∧
    (withIndent o indent).indent = indent ∧
    (withIndent o indent).flags = o.flags ∧
    (withIndent o indent).indentPrefix = o.indentPrefix ∧
    (withIndentPrefix o pref).indentPrefix = pref ∧
    (withIndentPrefix o pref).flags = o.flags ∧
    (withIndentPrefix o pref).indent = o.indent ∧
    (addOption o flag).flags = o.flags ++ [flag] ∧
    (addOption o flag).indent = o.indent ∧
    (addOption o flag).indentPrefix = o.indentPrefix ∧
    (addOption o flag).flags.length = o.flags.length + 1 := by
  simp [copyOptions, optionsNew, withIndent, withIndentPrefix, addOption]

/-- The complete `kindString` table for valid `JSONTEXT_KIND_*` values. -/
theorem jt_kind_string_table :
    kindString 0 = sc "Invalid" ∧ kindString 1 = sc "Null" ∧
    kindString 2 = sc "False" ∧ kindString 3 = sc "True" ∧
    kindString 4 = sc "Number" ∧ kindString 5 = sc "String" ∧
    kindString 6 = sc "BeginObject" ∧ kindString 7 = sc "EndObject" ∧
    kindString 8 = sc "BeginArray" ∧ kindString 9 = sc "EndArray" := by
  decide

/-- Any kind outside `0..9` falls through to `"Invalid"` (`jsontext.x:124`). -/
theorem jt_kind_string_fallback (kind : Int) (hlo : kind < 0 ∨ 9 < kind) :
    kindString kind = sc "Invalid" := by
  unfold kindString
  have h0 : ¬ (kind = 0) := by omega
  have h1 : ¬ (kind = 1) := by omega
  have h2 : ¬ (kind = 2) := by omega
  have h3 : ¬ (kind = 3) := by omega
  have h4 : ¬ (kind = 4) := by omega
  have h5 : ¬ (kind = 5) := by omega
  have h6 : ¬ (kind = 6) := by omega
  have h7 : ¬ (kind = 7) := by omega
  have h8 : ¬ (kind = 8) := by omega
  have h9 : ¬ (kind = 9) := by omega
  rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2, ite_eq_right h3,
    ite_eq_right h4, ite_eq_right h5, ite_eq_right h6, ite_eq_right h7,
    ite_eq_right h8, ite_eq_right h9]

/-- Syntactic error framing: the rendered message has the fixed byte-offset
    header and ends with the raw `message` (`jsontext.x:191-193`). -/
theorem jt_syntax_error_framing (off : Int) (pointer message : Str) :
    (∃ rest, syntacticErrorString off pointer message =
      sc "jsontext: syntax error at byte " ++ intChars off ++ sc " (" ++ rest) ∧
    (∃ pre, syntacticErrorString off pointer message = pre ++ message) := by
  constructor
  · refine ⟨pointer ++ sc "): " ++ message, ?_⟩
    simp only [syntacticErrorString, List.append_assoc]
  · refine ⟨sc "jsontext: syntax error at byte " ++ intChars off ++
      sc " (" ++ pointer ++ sc "): ", ?_⟩
    simp only [syntacticErrorString, List.append_assoc]

/-- Token accessors and clone preserve the observable kind/text fields
    (`jsontext.x:135-137,183-189`). -/
theorem jt_token_clone_fields (t : Token) :
    (tokenClone t).kind = t.kind ∧
    (tokenClone t).text = t.text ∧
    tokenKind (tokenClone t) = tokenKind t ∧
    tokenRaw (tokenClone t) = tokenRaw t := by
  simp [tokenClone, tokenKind, tokenRaw]

/-- `jsontext_token_uint` post-parse check: non-negative numbers are accepted,
    negative numbers are rejected, and the underlying parse result is
    forwarded unchanged otherwise (`jsontext.x:159-170`). -/
theorem jt_token_uint_check_contract (x : Option Int) (v : Int) :
    tokenUintCheck none = none ∧
    tokenUintCheck (some v) = (if v < 0 then none else some v) ∧
    (tokenUintCheck x = some v ↔ x = some v ∧ 0 ≤ v) := by
  refine ⟨rfl, ?_, ?_⟩
  · by_cases hv : v < 0 <;> simp [tokenUintCheck, hv]
  · constructor
    · cases x with
      | none => intro h; simp [tokenUintCheck] at h
      | some w =>
          by_cases hw : w < 0
          · simp [tokenUintCheck, hw]
          · simp [tokenUintCheck, hw]
            intro hwEq
            subst hwEq
            exact ⟨rfl, by omega⟩
    · rintro ⟨rfl, hv⟩
      have hnot : ¬ v < 0 := by omega
      simp [tokenUintCheck, hnot]

/-- Encoder/decoder stack helpers (`jsontext.x:543-560,630-647`): the pointer
    of an empty stack is empty, appending an index appends `"/<index>"`, and
    the stack index is `-1` for empty or the last element otherwise. -/
theorem jt_stack_contract (xs : List Int) (x : Int) :
    stackPointer [] = [] ∧
    stackPointer (xs ++ [x]) = stackPointer xs ++ sc "/" ++ intChars x ∧
    stackIndex [] = -1 ∧
    stackIndex (xs ++ [x]) = x := by
  refine ⟨rfl, ?_, rfl, ?_⟩
  · induction xs with
    | nil => simp [stackPointer]
    | cons y ys ih =>
        simp only [List.cons_append, stackPointer, ih]
        simp only [List.append_assoc]
  · simp [stackIndex]

end JsonText

/-! ## 2. `testing_ext.x` — result strings, logs, run aggregation, cleanup ordering -/

namespace TestingExt

/-- `record TestingBenchmarkResult` (`testing_ext.x:41-47`), with metric unit
    strings abstracted to `List Char`. -/
structure BenchResult where
  n : Int
  elapsedNs : Int
  bytesPerOp : Int
  allocsPerOp : Int
  deriving DecidableEq

/-- `testing_ext_result_ns_per_op` (`testing_ext.x:346-351`). -/
def resultNsPerOp (r : BenchResult) : Int :=
  if r.n ≤ 0 then 0 else r.elapsedNs.tdiv r.n

/-- `testing_ext_result_string` (`testing_ext.x:357-359`): `n`, a tab, the
    ns/op value, and the `" ns/op"` suffix. -/
def resultString (r : BenchResult) : Str :=
  intChars r.n ++ ['\t'] ++ intChars (resultNsPerOp r) ++ sc " ns/op"

/-- `strings.join(logs, "\n")` used by `testing_ext_output`
    (`testing_ext.x:97-99`). -/
def joinLines : List Str → Str
  | [] => []
  | [x] => x
  | x :: rest => x ++ ['\n'] ++ joinLines rest

/-- State wrapper for the `logs` field (`testing_ext.x:18-39,89-99`). -/
structure LogState where
  logs : List Str
  deriving DecidableEq

def logMessage (s : LogState) (message : Str) : LogState :=
  { s with logs := s.logs ++ [message] }

def logOutput (s : LogState) : Str := joinLines s.logs

/-- Source-order aggregation of `testing_ext_run_tests` (`testing_ext.x:256-270`):
    each case yields a pass/fail boolean and any failure makes the run fail. -/
def runTestsResults : List Bool → Bool
  | [] => true
  | b :: rest => if b then runTestsResults rest else false

/-- `testing_ext_run_cleanups` executes cleanups from the last registered to
    the first (`testing_ext.x:174-180`). -/
def cleanupOrder (actions : List Nat) : List Nat := actions.reverse

/-- `testing_ext_m_run` result status (`testing_ext.x:776-793`): `(failed, code)`. -/
def mRunResult (testsOk benchesOk examplesOk : Bool) : Bool × Int :=
  if testsOk ∧ benchesOk ∧ examplesOk then (false, 0) else (true, 1)

/-- Benchmark result-string decomposition and ns/op guard contract
    (`testing_ext.x:346-359`). -/
theorem test_ext_result_string_format (r : BenchResult) :
    resultString r =
      intChars r.n ++ ['\t'] ++ intChars (resultNsPerOp r) ++ sc " ns/op" ∧
    (r.n ≤ 0 → resultNsPerOp r = 0) ∧
    (0 < r.n → resultNsPerOp r = r.elapsedNs.tdiv r.n) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro h; unfold resultNsPerOp; rw [ite_eq_left h]
  · intro h; unfold resultNsPerOp
    have hnot : ¬ r.n ≤ 0 := by omega
    rw [ite_eq_right hnot]

/-- Concrete `testing_ext_result_string` examples (`testing_ext.x:357-359`). -/
theorem test_ext_result_string_examples :
    resultString ⟨4, 12, 0, 0⟩ = sc "4\t3 ns/op" ∧
    resultString ⟨0, 12, 0, 0⟩ = sc "0\t0 ns/op" := by
  decide

/-- Joining logs after appending one message (`testing_ext.x:89-99`). -/
theorem test_ext_join_lines_append (xs : List Str) (msg : Str) :
    joinLines (xs ++ [msg]) =
      if xs = [] then msg else joinLines xs ++ ['\n'] ++ msg := by
  have hcons : ∀ (x : Str) (rest : List Str), rest ≠ [] →
      joinLines (x :: rest) = x ++ ['\n'] ++ joinLines rest := by
    intro x rest hrest
    cases rest with
    | nil => contradiction
    | cons y ys => rfl
  induction xs with
  | nil => simp [joinLines]
  | cons x rest ih =>
      rw [ite_eq_right (by simp)]
      have hne : rest ++ [msg] ≠ [] := by simp
      have hlist : (x :: rest) ++ [msg] = x :: (rest ++ [msg]) := rfl
      rw [hlist, hcons x (rest ++ [msg]) hne]
      by_cases hrest : rest = []
      · subst hrest
        simp [joinLines]
      · have hih : joinLines (rest ++ [msg]) =
            joinLines rest ++ ['\n'] ++ msg := by
          have h := ih
          rw [ite_eq_right hrest] at h
          exact h
        rw [hih, hcons x rest hrest]
        simp only [List.append_assoc]

/-- Appending a log line appends it to the joined output after one newline
    (or yields the message alone when the log was empty). -/
theorem test_ext_log_output_contract (s : LogState) (msg : Str) :
    logOutput (logMessage s msg) =
      if s.logs = [] then msg else logOutput s ++ ['\n'] ++ msg := by
  unfold logOutput logMessage
  simp only
  exact test_ext_join_lines_append s.logs msg

/-- `testing_ext_run_tests` passes exactly when every case passes
    (`testing_ext.x:256-270`). -/
theorem test_ext_run_tests_pass_iff (bs : List Bool) :
    runTestsResults bs = true ↔ ∀ b ∈ bs, b = true := by
  induction bs with
  | nil => simp [runTestsResults]
  | cons b rest ih =>
      by_cases hb : b = true
      · subst hb
        simp [runTestsResults, ih]
      · have hbf : b = false := by cases b <;> simp_all
        simp [runTestsResults, hbf]

/-- Cleanup execution order is the exact reverse of registration, restores
    the original on a second reversal, and runs the last registered cleanup
    first (`testing_ext.x:174-180`). -/
theorem test_ext_cleanup_order_reverse (actions : List Nat) :
    (cleanupOrder actions).length = actions.length ∧
    cleanupOrder (cleanupOrder actions) = actions ∧
    (∀ a, actions.getLast? = some a → (cleanupOrder actions).head? = some a) := by
  refine ⟨by simp [cleanupOrder], by simp [cleanupOrder], ?_⟩
  intro a ha
  rw [List.getLast?_eq_some_iff] at ha
  obtain ⟨ys, rfl⟩ := ha
  simp [cleanupOrder]

/-- `testing_ext_m_run` status contract: code 0 iff tests, benchmarks and
    examples all pass; otherwise failed=true and code 1 (`testing_ext.x:776-793`). -/
theorem test_ext_m_run_contract (t b e : Bool) :
    ((mRunResult t b e).2 = 0 ↔ t = true ∧ b = true ∧ e = true) ∧
    ((mRunResult t b e).1 = false ↔ (mRunResult t b e).2 = 0) ∧
    ((mRunResult t b e).2 = 0 ∨ (mRunResult t b e).2 = 1) := by
  by_cases h : t = true ∧ b = true ∧ e = true
  · have ht : t = true := h.1
    have hb : b = true := h.2.1
    have he : e = true := h.2.2
    simp [mRunResult, ht, hb, he]
  · have hnot : ¬ (t = true ∧ b = true ∧ e = true) := h
    simp [mRunResult, hnot]

end TestingExt

/-! ## 3. `fmtx.x` — FormattingOptions, Formatter writes/padding, DebugMap -/

namespace Fmtx

/-- `choice Alignment` (`fmtx.x:13-18`). -/
inductive Alignment where
  | left
  | right
  | center
  | unknown
  deriving DecidableEq

/-- `choice DebugAsHex` (`fmtx.x:20-23`). -/
inductive DebugAsHex where
  | lower
  | upper
  deriving DecidableEq

/-- `record FormattingOptions` (`fmtx.x:25-35`). -/
structure Options where
  width : Int
  precision : Int
  align : Alignment
  fill : Char
  alternate : Bool
  signPlus : Bool
  signMinus : Bool
  zeroPad : Bool
  debugAsHex : DebugAsHex
  deriving DecidableEq

/-- `fmtx_options_new` (`fmtx.x:69-74`). -/
def optionsNew : Options :=
  { width := 0, precision := -1, align := Alignment.left, fill := ' ',
    alternate := false, signPlus := false, signMinus := false,
    zeroPad := false, debugAsHex := DebugAsHex.lower }

/-- `fmtx_options_width` (`fmtx.x:76-80`). -/
def optionsWidth (o : Options) (value : Int) : Options := { o with width := value }

/-- `fmtx_options_precision` (`fmtx.x:82-86`). -/
def optionsPrecision (o : Options) (value : Int) : Options :=
  { o with precision := value }

/-- `fmtx_options_align` (`fmtx.x:88-92`). -/
def optionsAlign (o : Options) (value : Alignment) : Options :=
  { o with align := value }

/-- `fmtx_options_fill` (`fmtx.x:94-98`). -/
def optionsFill (o : Options) (value : Char) : Options := { o with fill := value }

/-- `fmtx_options_alternate` (`fmtx.x:100-104`). -/
def optionsAlternate (o : Options) (value : Bool) : Options :=
  { o with alternate := value }

/-- `fmtx_options_sign_aware_zero_pad` (`fmtx.x:106-110`). -/
def optionsZeroPad (o : Options) (value : Bool) : Options :=
  { o with zeroPad := value }

/-- `fmtx_options_debug_as_hex` (`fmtx.x:112-116`). -/
def optionsDebugAsHex (o : Options) (value : DebugAsHex) : Options :=
  { o with debugAsHex := value }

/-- `fmtx_options_sign` (`fmtx.x:118-122`). -/
def optionsSign (o : Options) (plus minus : Bool) : Options :=
  { o with signPlus := plus, signMinus := minus }

def optionsGetWidth (o : Options) : Int := o.width
def optionsGetPrecision (o : Options) : Int := o.precision
def optionsGetAlign (o : Options) : Alignment := o.align
def optionsGetFill (o : Options) : Char := o.fill
def optionsGetAlternate (o : Options) : Bool := o.alternate
def optionsGetZeroPad (o : Options) : Bool := o.zeroPad
def optionsGetDebugAsHex (o : Options) : DebugAsHex := o.debugAsHex

/-- `fmtx_options_get_sign` (`fmtx.x:131-135`): `"+"` wins over `"-"`. -/
def optionsGetSign (o : Options) : Str :=
  if o.signPlus then sc "+"
  else if o.signMinus then sc "-"
  else []

/-- `record Formatter` (`fmtx.x:37-40`), reduced to its observable output
    buffer plus the options record (the single-element buffer is flattened). -/
structure Formatter where
  out : Str
  options : Options
  deriving DecidableEq

/-- `fmtx_formatter_new` / `fmtx_options_create_formatter` (`fmtx.x:137-144`). -/
def formatterNew : Formatter := { out := [], options := optionsNew }

/-- `fmtx_formatter_with_options` (`fmtx.x:150-152`). -/
def formatterWithOptions (o : Options) : Formatter := { out := [], options := o }

/-- `fmtx_formatter_contents` (`fmtx.x:164-166`). -/
def formatterContents (f : Formatter) : Str := f.out

/-- `fmtx_write_str` (`fmtx.x:168-171`) appends to the shared output buffer. -/
def formatterWriteStr (f : Formatter) (text : Str) : Formatter :=
  { f with out := f.out ++ text }

/-- `fmtx_write_fmt` (`fmtx.x:173-175`). -/
def formatterWriteFmt (f : Formatter) (text : Str) : Formatter :=
  formatterWriteStr f text

/-- `fmtx_pad_string` (`fmtx.x:177-207`), kept only for the formatter write
    effect; its padding geometry is already proved in `StdlibFormats`. -/
def padStringModel (text : Str) (width : Nat) (align : Alignment) (fill : Char) : Str :=
  if width ≤ text.length then text
  else
    let padCount := width - text.length
    let pad := repeatChar fill padCount
    match align with
    | Alignment.left => text ++ pad
    | Alignment.unknown => text ++ pad
    | Alignment.right => pad ++ text
    | Alignment.center =>
        let left := padCount / 2
        repeatChar fill left ++ text ++ repeatChar fill (padCount - left)

/-- `fmtx_pad` (`fmtx.x:209-211`). -/
def formatterPad (f : Formatter) (text : Str) (width : Nat) (align : Alignment)
    (fill : Char) : Formatter :=
  formatterWriteStr f (padStringModel text width align fill)

/-- `fmtx_debugmap_finish` pairs (`fmtx.x:403-411`). -/
def joinComma : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ sc ", " ++ joinComma xs

/-- Key/value pair strings truncated to the shorter list (`fmtx.x:403-411`). -/
def debugMapPairs : List Str → List Str → List Str
  | k :: ks, v :: vs => (k ++ sc ": " ++ v) :: debugMapPairs ks vs
  | _, _ => []

/-- `fmtx_debugmap_finish` body (`fmtx.x:403-411`). -/
def debugMapBody (pairs : List Str) : Str :=
  ['{'] ++ joinComma pairs ++ ['}']

/-- `fmtx_debugmap_finish_non_exhaustive` (`fmtx.x:413-417`): empty map gives
    `"{..}"`; otherwise the final `}` is replaced with `", ..}"` via `dropLast`. -/
def debugMapNE (pairs : List Str) : Str :=
  let body := debugMapBody pairs
  if body = sc "{}" then sc "{..}"
  else body.dropLast ++ sc ", ..}"

/-- All getters of `fmtx_options_new` (`fmtx.x:69-135`). -/
theorem fmtx_options_new_getters :
    optionsGetWidth optionsNew = 0 ∧
    optionsGetPrecision optionsNew = -1 ∧
    optionsGetAlign optionsNew = Alignment.left ∧
    optionsGetFill optionsNew = ' ' ∧
    optionsGetAlternate optionsNew = false ∧
    optionsGetZeroPad optionsNew = false ∧
    optionsGetDebugAsHex optionsNew = DebugAsHex.lower ∧
    optionsGetSign optionsNew = [] := by
  decide

/-- Width and precision updates read back and leave the other field intact
    (`fmtx.x:76-86,124-125`). -/
theorem fmtx_options_width_precision (o : Options) (w p : Int) :
    optionsGetWidth (optionsWidth o w) = w ∧
    optionsGetPrecision (optionsWidth o w) = o.precision ∧
    optionsGetPrecision (optionsPrecision o p) = p ∧
    optionsGetWidth (optionsPrecision o p) = o.width := by
  simp [optionsGetWidth, optionsGetPrecision, optionsWidth, optionsPrecision]

/-- Alignment, fill, alternate, zero-pad and hex-case updates read back and
    preserve unaffected fields (`fmtx.x:88-116,124-130`). -/
theorem fmtx_options_align_fill_flags (o : Options) (a : Alignment) (ch : Char)
    (alt zero : Bool) (hx : DebugAsHex) :
    optionsGetAlign (optionsAlign o a) = a ∧
    optionsGetFill (optionsFill o ch) = ch ∧
    optionsGetAlternate (optionsAlternate o alt) = alt ∧
    optionsGetZeroPad (optionsZeroPad o zero) = zero ∧
    optionsGetDebugAsHex (optionsDebugAsHex o hx) = hx ∧
    optionsGetWidth (optionsFill o ch) = o.width ∧
    optionsGetFill (optionsAlign o a) = o.fill := by
  simp [optionsGetAlign, optionsGetFill, optionsGetAlternate,
    optionsGetZeroPad, optionsGetDebugAsHex, optionsGetWidth,
    optionsAlign, optionsFill, optionsAlternate, optionsZeroPad,
    optionsDebugAsHex]

/-- Sign setter and sign-getter precedence (`fmtx.x:118-135`). -/
theorem fmtx_options_sign_laws (o : Options) (plus minus : Bool) :
    (optionsSign o plus minus).signPlus = plus ∧
    (optionsSign o plus minus).signMinus = minus ∧
    optionsGetSign (optionsSign o plus minus) =
      (if plus then sc "+" else if minus then sc "-" else []) := by
  refine ⟨rfl, rfl, ?_⟩
  unfold optionsGetSign optionsSign
  cases plus <;> cases minus <;> rfl

/-- Formatter observable state and write effects (`fmtx.x:137-175`). -/
theorem fmtx_formatter_write_contract (f : Formatter) (a b : Str) :
    formatterContents formatterNew = [] ∧
    formatterNew.options = optionsNew ∧
    (formatterWithOptions optionsNew).out = [] ∧
    formatterContents (formatterWriteStr f a) = formatterContents f ++ a ∧
    formatterContents (formatterWriteStr (formatterWriteStr f a) b) =
      formatterContents f ++ (a ++ b) ∧
    formatterWriteFmt f a = formatterWriteStr f a ∧
    formatterContents (formatterWriteStr f []) = formatterContents f := by
  simp [formatterContents, formatterNew, formatterWithOptions,
    formatterWriteStr, formatterWriteFmt, List.append_assoc]

/-- `fmtx_pad` writes exactly the padded string, including the no-op branch
    when the width already fits (`fmtx.x:177-211`). -/
theorem fmtx_pad_writes_padded (f : Formatter) (text : Str) (width : Nat)
    (align : Alignment) (fill : Char) :
    formatterContents (formatterPad f text width align fill) =
      formatterContents f ++ padStringModel text width align fill ∧
    (width ≤ text.length →
      formatterContents (formatterPad f text width align fill) =
        formatterContents f ++ text) := by
  constructor
  · simp [formatterPad, formatterWriteStr, formatterContents]
  · intro h
    simp [formatterPad, formatterWriteStr, formatterContents, padStringModel, h]

/-- Non-exhaustive DebugMap builder (`fmtx.x:413-417`): empty maps produce
    `"{..}"`; non-empty key/value pairs replace the closing brace with
    `", ..}"`; concrete examples match the source tests. -/
theorem fmtx_debugmap_ne_contract (k : Str) (ks : List Str) (v : Str) (vs : List Str) :
    debugMapNE [] = sc "{..}" ∧
    debugMapNE (debugMapPairs (k :: ks) (v :: vs)) =
      ['{'] ++ joinComma (debugMapPairs (k :: ks) (v :: vs)) ++ sc ", ..}" ∧
    debugMapNE (debugMapPairs [sc "a"] [sc "1"]) = sc "{a: 1, ..}" ∧
    debugMapNE (debugMapPairs [sc "a"] []) = sc "{..}" := by
  have hprefix : ∀ (x : Str) (xs : List Str),
      ∃ rest, joinComma (x :: xs) = x ++ rest := by
    intro x xs
    cases xs with
    | nil => exact ⟨[], by simp [joinComma]⟩
    | cons y ys =>
        exact ⟨sc ", " ++ joinComma (y :: ys), by simp [joinComma]⟩
  have hpair : k ++ sc ": " ++ v ≠ [] := by
    intro h
    have hlen := congrArg List.length h
    simp only [List.length_append, List.length_nil] at hlen
    have h2 : (sc ": ").length = 2 := by decide
    rw [h2] at hlen
    omega
  have hne : debugMapBody (debugMapPairs (k :: ks) (v :: vs)) ≠ sc "{}" := by
    intro h
    have hlenEq := congrArg List.length h
    have hlen2 : (sc "{}").length = 2 := by decide
    rw [hlen2] at hlenEq
    obtain ⟨rest, hpre⟩ := hprefix (k ++ sc ": " ++ v) (debugMapPairs ks vs)
    have hjc : joinComma (debugMapPairs (k :: ks) (v :: vs)) =
        (k ++ sc ": " ++ v) ++ rest := by
      simpa [debugMapPairs] using hpre
    have hpairPos : 0 < (k ++ sc ": " ++ v).length := by
      cases hh : k ++ sc ": " ++ v <;> simp_all
    have hbodyLen : (debugMapBody (debugMapPairs (k :: ks) (v :: vs))).length =
        (joinComma (debugMapPairs (k :: ks) (v :: vs))).length + 2 := by
      simp [debugMapBody, List.length_append]
    rw [hjc, List.length_append] at hbodyLen
    omega
  refine ⟨by decide, ?_, by decide, by decide⟩
  unfold debugMapNE
  rw [ite_eq_right hne]
  simp only [debugMapBody]
  rw [List.dropLast_concat]

end Fmtx

/-! ## 4. `cdecimal.x` — format bounds, constructors, predicates, formatting -/

namespace CDecimal

def CDEC_FINITE : Nat := 0
def CDEC_INFINITE : Nat := 1
def CDEC_QNAN : Nat := 2
def CDEC_SNAN : Nat := 3

/-- `record CDecimal` (`cdecimal.x:48-56`).  The non-negative `BigInt`
    coefficient is represented as a `Nat` for constructors/predicates and
    small formatting examples (big-integer coefficient arithmetic is modelled
    separately in `StdlibMath2`). -/
structure CDec where
  negative : Bool
  coefficient : Nat
  exponent : Int
  precision : Int
  emax : Int
  emin : Int
  special : Nat
  deriving DecidableEq

/-- `cdecimal_make` (`cdecimal.x:60-69`). -/
def make (negative : Bool) (coefficient : Nat) (exponent : Int)
    (precision : Int) (emax emin : Int) (special : Nat) : CDec :=
  { negative := negative, coefficient := coefficient, exponent := exponent,
    precision := precision, emax := emax, emin := emin, special := special }

/-- `cdecimal_emax_for` (`cdecimal.x:71-75`). -/
def emaxFor (precision : Int) : Int :=
  if precision = 7 then 96 else if precision = 16 then 384 else 6144

/-- `cdecimal_emin_for` (`cdecimal.x:77-81`). -/
def eminFor (precision : Int) : Int :=
  if precision = 7 then -95 else if precision = 16 then -383 else -6143

/-- `cdecimal_zero_precision` (`cdecimal.x:83-85`). -/
def zeroPrecision (precision : Int) (negative : Bool) : CDec :=
  make negative 0 0 precision (emaxFor precision) (eminFor precision) CDEC_FINITE

/-- `cdecimal_nan_precision` (`cdecimal.x:87-89`). -/
def nanPrecision (precision : Int) (negative : Bool) : CDec :=
  make negative 0 0 precision (emaxFor precision) (eminFor precision) CDEC_QNAN

/-- `cdecimal_infinity_precision` (`cdecimal.x:91-93`). -/
def infinityPrecision (precision : Int) (negative : Bool) : CDec :=
  make negative 0 0 precision (emaxFor precision) (eminFor precision) CDEC_INFINITE

/-- `cdecimal_is_nan` (`cdecimal.x:95-97`). -/
def isNan (x : CDec) : Bool := decide (x.special = CDEC_QNAN ∨ x.special = CDEC_SNAN)
/-- `cdecimal_is_signaling_nan` (`cdecimal.x:99-101`). -/
def isSignalingNan (x : CDec) : Bool := decide (x.special = CDEC_SNAN)
/-- `cdecimal_is_infinite` (`cdecimal.x:103-105`). -/
def isInfinite (x : CDec) : Bool := decide (x.special = CDEC_INFINITE)
/-- `cdecimal_is_finite` (`cdecimal.x:107-109`). -/
def isFinite (x : CDec) : Bool := decide (x.special = CDEC_FINITE)
/-- `cdecimal_is_zero` (`cdecimal.x:111-113`). -/
def isZero (x : CDec) : Bool := decide (x.special = CDEC_FINITE ∧ x.coefficient = 0)
/-- `cdecimal_signbit` (`cdecimal.x:115-117`). -/
def signbit (x : CDec) : Bool := x.negative
/-- `cdecimal_negate` (`cdecimal.x:119-128`). -/
def negate (x : CDec) : CDec := { x with negative := !x.negative }

/-- `cdecimal_to_fixed` (`cdecimal.x:396-435`). -/
def toFixed (x : CDec) : Str :=
  if x.special = CDEC_QNAN ∨ x.special = CDEC_SNAN then sc "NaN"
  else if x.special = CDEC_INFINITE then
    (if x.negative then sc "-Infinity" else sc "Infinity")
  else
    let digits := Nat.toDigits 10 x.coefficient
    let body :=
      if x.exponent ≥ 0 then
        digits ++ repeatChar '0' x.exponent.toNat
      else
        let point := (digits.length : Int) + x.exponent
        if point > 0 then
          digits.take point.toNat ++ ['.'] ++ digits.drop point.toNat
        else
          sc "0." ++ repeatChar '0' (-point).toNat ++ digits
    if x.negative then '-' :: body else body

/-- Left-pad decimal digits with `'0'` to `width` (`format.padded_integer`
    usage in `cdecimal.x:453,473`). -/
def padLeftZero (width : Nat) (cs : Str) : Str :=
  repeatChar '0' (width - cs.length) ++ cs

/-- `cdecimal_to_scientific` (`cdecimal.x:437-479`). -/
def toScientific (x : CDec) : Str :=
  if x.special = CDEC_QNAN ∨ x.special = CDEC_SNAN then sc "NaN"
  else if x.special = CDEC_INFINITE then
    (if x.negative then sc "-Infinity" else sc "Infinity")
  else if x.coefficient = 0 then
    let eneg := x.exponent < 0
    let mag := (if eneg then -x.exponent else x.exponent).toNat
    let body := sc "0e" ++ (if eneg then sc "-" else sc "+") ++
      padLeftZero 2 (Nat.toDigits 10 mag)
    if x.negative then '-' :: body else body
  else
    let digits := Nat.toDigits 10 x.coefficient
    let exponent := x.exponent + (digits.length : Int) - 1
    let mantissa :=
      match digits with
      | [] => []
      | [c] => [c]
      | c :: rest => c :: '.' :: rest
    let eneg := exponent < 0
    let mag := (if eneg then -exponent else exponent).toNat
    let body := mantissa ++ sc "e" ++ (if eneg then sc "-" else sc "+") ++
      padLeftZero 2 (Nat.toDigits 10 mag)
    if x.negative then '-' :: body else body

/-- Format bounds mapping for decimal32/64/128 (`cdecimal.x:71-81`). -/
theorem cdecimal_format_bounds :
    emaxFor 7 = 96 ∧ eminFor 7 = -95 ∧
    emaxFor 16 = 384 ∧ eminFor 16 = -383 ∧
    emaxFor 34 = 6144 ∧ eminFor 34 = -6143 ∧
    (∀ p, p ≠ 7 → p ≠ 16 → emaxFor p = 6144 ∧ eminFor p = -6143) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide, ?_⟩
  intro p hp7 hp16
  unfold emaxFor eminFor
  rw [ite_eq_right hp7, ite_eq_right hp16, ite_eq_right hp7, ite_eq_right hp16]
  simp

/-- Constructor field contracts for zero/NaN/infinity
    (`cdecimal.x:60-93`). -/
theorem cdecimal_constructor_fields (precision : Int) (negative : Bool) :
    (zeroPrecision precision negative).negative = negative ∧
    (zeroPrecision precision negative).coefficient = 0 ∧
    (zeroPrecision precision negative).exponent = 0 ∧
    (zeroPrecision precision negative).precision = precision ∧
    (zeroPrecision precision negative).emax = emaxFor precision ∧
    (zeroPrecision precision negative).emin = eminFor precision ∧
    (zeroPrecision precision negative).special = CDEC_FINITE ∧
    (nanPrecision precision negative).special = CDEC_QNAN ∧
    (nanPrecision precision negative).coefficient = 0 ∧
    (nanPrecision precision negative).precision = precision ∧
    (infinityPrecision precision negative).special = CDEC_INFINITE ∧
    (infinityPrecision precision negative).coefficient = 0 ∧
    (infinityPrecision precision negative).precision = precision := by
  simp [zeroPrecision, nanPrecision, infinityPrecision, make]

/-- Exact boolean classification of special values (`cdecimal.x:95-113`). -/
theorem cdecimal_classification (x : CDec) :
    (isNan x = true ↔ x.special = CDEC_QNAN ∨ x.special = CDEC_SNAN) ∧
    (isSignalingNan x = true ↔ x.special = CDEC_SNAN) ∧
    (isInfinite x = true ↔ x.special = CDEC_INFINITE) ∧
    (isFinite x = true ↔ x.special = CDEC_FINITE) := by
  simp [isNan, isSignalingNan, isInfinite, isFinite, decide_eq_true_eq]

/-- `cdecimal_is_zero` iff finite with zero coefficient (`cdecimal.x:111-113`). -/
theorem cdecimal_is_zero_iff (x : CDec) :
    isZero x = true ↔ x.special = CDEC_FINITE ∧ x.coefficient = 0 := by
  unfold isZero
  rw [CDEC_FINITE]
  rw [decide_eq_true_eq]

/-- Negation flips only the sign, is an involution, and preserves special
    classification/zero-ness (`cdecimal.x:119-128`). -/
theorem cdecimal_negate_laws (x : CDec) :
    (negate x).negative = !x.negative ∧
    (negate x).coefficient = x.coefficient ∧
    (negate x).exponent = x.exponent ∧
    (negate x).special = x.special ∧
    negate (negate x) = x ∧
    isNan (negate x) = isNan x ∧
    isZero (negate x) = isZero x := by
  refine ⟨rfl, rfl, rfl, rfl, ?_, ?_, ?_⟩
  · simp [negate]
  · unfold negate; rfl
  · unfold negate; rfl

/-- NaN and infinity formatting in `cdecimal_to_fixed`
    (`cdecimal.x:396-403`). -/
theorem cdecimal_to_fixed_special (neg : Bool) :
    toFixed (make neg 0 0 16 384 (-383) CDEC_QNAN) = sc "NaN" ∧
    toFixed (make neg 0 0 16 384 (-383) CDEC_SNAN) = sc "NaN" ∧
    toFixed (make false 0 0 16 384 (-383) CDEC_INFINITE) = sc "Infinity" ∧
    toFixed (make true 0 0 16 384 (-383) CDEC_INFINITE) = sc "-Infinity" := by
  cases neg <;> decide

/-- Concrete finite fixed-format outputs (`cdecimal.x:404-435`). -/
theorem cdecimal_to_fixed_finite_examples :
    toFixed (make false 123 (-2) 16 384 (-383) CDEC_FINITE) = sc "1.23" ∧
    toFixed (make false 12 (-3) 16 384 (-383) CDEC_FINITE) = sc "0.012" ∧
    toFixed (make true 12 2 16 384 (-383) CDEC_FINITE) = sc "-1200" ∧
    toFixed (make false 0 0 16 384 (-383) CDEC_FINITE) = sc "0" ∧
    toFixed (make true 0 0 16 384 (-383) CDEC_FINITE) = sc "-0" := by
  decide

/-- Concrete `cdecimal_to_scientific` outputs, including zero exponent sign
    and two-digit exponent padding (`cdecimal.x:437-479`). -/
theorem cdecimal_to_scientific_examples :
    toScientific (make false 0 (-5) 16 384 (-383) CDEC_FINITE) = sc "0e-05" ∧
    toScientific (make true 0 3 16 384 (-383) CDEC_FINITE) = sc "-0e+03" ∧
    toScientific (make false 12 (-2) 16 384 (-383) CDEC_FINITE) = sc "1.2e-01" ∧
    toScientific (make false 5 3 16 384 (-383) CDEC_FINITE) = sc "5e+03" ∧
    toScientific (make true 0 0 16 384 (-383) CDEC_QNAN) = sc "NaN" ∧
    toScientific (make true 0 0 16 384 (-383) CDEC_INFINITE) = sc "-Infinity" := by
  decide

end CDecimal

/-! ## 5. `panicx.x` — panic message table, hook registry, backtrace states -/

namespace PanicX

/-- The 22 const-panic messages of `panicx.x:89-110` in source order. -/
def constMessages : List Str :=
  [ sc "attempt to add with overflow",
    sc "attempt to subtract with overflow",
    sc "attempt to multiply with overflow",
    sc "attempt to divide by zero",
    sc "attempt to calculate the remainder with a divisor of zero",
    sc "attempt to divide with overflow",
    sc "attempt to calculate the remainder with overflow",
    sc "attempt to negate with overflow",
    sc "attempt to shift left with overflow",
    sc "attempt to shift right with overflow",
    sc "`async fn` resumed after completion",
    sc "`async fn` resumed after completion while dropping",
    sc "`async fn` resumed after panicking",
    sc "`async gen fn` resumed after completion",
    sc "`async gen fn` resumed after completion while dropping",
    sc "`async gen fn` resumed after panicking",
    sc "coroutine resumed after completion",
    sc "coroutine resumed after completion while dropping",
    sc "coroutine resumed after panicking",
    sc "`gen fn` returned None",
    sc "`gen fn` returned None while dropping",
    sc "`gen fn` returned None after panicking" ]

/-- Replace the last hook, or install `[hook]` when the list is empty
    (`panicx_set_hook`, `panicx.x:128-135`). -/
def setLast : List Nat → Nat → List Nat
  | [], h => [h]
  | [_], h => [h]
  | x :: y :: ys, h => x :: setLast (y :: ys) h

/-- `record PanicRegistry` (`panicx.x:40-43`) with hook functions abstracted
    to numeric ids and backtrace style as a code. -/
structure Registry where
  hooks : List Nat
  style : Nat
  deriving DecidableEq

/-- `panicx_registry_new` (`panicx.x:123-126`): empty hooks, style `off`. -/
def registryNew : Registry := { hooks := [], style := 0 }

/-- `panicx_set_hook` / `panicx_update_hook` (`panicx.x:128-151`). -/
def setHook (r : Registry) (hook : Nat) : Registry :=
  { r with hooks := setLast r.hooks hook }

/-- `panicx_take_hook` (`panicx.x:137-142`) normalized to always clear the
    hooks (in the empty case clearing is a no-op). -/
def takeHook (r : Registry) : Int × Registry :=
  (if r.hooks = [] then 0 else 1, { r with hooks := [] })

/-- `panicx_set_backtrace_style` returning the style and updated registry
    (`panicx.x:153-157`). -/
def setStyle (r : Registry) (style : Nat) : Nat × Registry :=
  (style, { r with style := style })

/-- `panicx_get_backtrace_style` (`panicx.x:159-161`). -/
def getStyle (r : Registry) : Nat := r.style

/-- `choice BacktraceStatus` (`panicx.x:12-16`). -/
inductive BacktraceStatus where
  | captured
  | disabled
  | unsupported
  deriving DecidableEq

/-- `record Backtrace` (`panicx.x:24-27`). -/
structure Backtrace where
  frames : List Str
  status : BacktraceStatus
  deriving DecidableEq

/-- `panicx_backtrace_capture` (`panicx.x:167-177`): status `0` captures the
    payload frames; any other status yields `unsupported` with no frames. -/
def capture (status : Int) (payload : List Str) : Backtrace :=
  if status = 0 then { frames := payload, status := BacktraceStatus.captured }
  else { frames := [], status := BacktraceStatus.unsupported }

/-- `panicx_backtrace_force_capture` (`panicx.x:179-181`) delegates to capture. -/
def forceCapture (status : Int) (payload : List Str) : Backtrace :=
  capture status payload

/-- `panicx_backtrace_disabled` (`panicx.x:183-186`). -/
def disabledBacktrace : Backtrace :=
  { frames := [], status := BacktraceStatus.disabled }

/-- All 22 const-panic messages are present and pairwise distinct. -/
theorem panicx_const_messages_shape :
    constMessages.length = 22 ∧ constMessages.Nodup := by
  decide

/-- `setLast` preserves non-emptiness, keeps the new hook in the registry, and
    replaces exactly the last slot (`panicx.x:128-135`). -/
theorem panicx_set_last_spec (xs : List Nat) (h : Nat) :
    (setLast xs h).length = max 1 xs.length ∧
    h ∈ setLast xs h ∧
    setLast xs h ≠ [] := by
  induction xs with
  | nil => simp [setLast]
  | cons x rest ih =>
      cases rest with
      | nil => simp [setLast]
      | cons y ys =>
          obtain ⟨hlen, hmem, _⟩ := ih
          have hrec : setLast (x :: y :: ys) h = x :: setLast (y :: ys) h := rfl
          rw [hrec]
          refine ⟨?_, by simp [hmem], ?_⟩
          · simp only [List.length_cons, hlen]
            have hy : 1 ≤ (y :: ys).length := by simp
            omega
          · simp

/-- Taking hooks always clears them, and setting a hook afterwards installs a
    singleton hook list while preserving the registry style
    (`panicx.x:128-142`). -/
theorem panicx_take_hook_after_set (r : Registry) (h h2 : Nat) :
    (takeHook (setHook r h)).1 = 1 ∧
    (setHook (takeHook r).2 h2).hooks = [h2] ∧
    (takeHook r).2.hooks = [] := by
  have hne : (setHook r h).hooks ≠ [] :=
    (panicx_set_last_spec r.hooks h).2.2
  refine ⟨?_, ?_, ?_⟩
  · simp [takeHook, hne]
  · simp [setHook, takeHook, setLast]
  · rfl

/-- Calling `takeHook` twice is idempotent on hooks and returns code `0` the
    second time (`panicx.x:137-142`). -/
theorem panicx_take_hook_twice (r : Registry) :
    (takeHook (takeHook r).2).1 = 0 ∧
    (takeHook (takeHook r).2).2.hooks = [] ∧
    (takeHook r).2.hooks = [] ∧
    (takeHook r).2.style = r.style := by
  refine ⟨?_, ?_, ?_, rfl⟩
  · simp [takeHook]
  · simp [takeHook]
  · rfl

/-- Setting a backtrace style is idempotent and preserves hooks; getters report
    the last set style (`panicx.x:153-161`). -/
theorem panicx_style_roundtrip (r : Registry) (style : Nat) :
    (setStyle r style).1 = style ∧
    getStyle (setStyle r style).2 = style ∧
    (setStyle (setStyle r style).2 style).2 = (setStyle r style).2 ∧
    (setStyle r style).2.hooks = r.hooks := by
  simp [setStyle, getStyle]

/-- Backtrace capture and disabled state contracts (`panicx.x:167-186`). -/
theorem panicx_backtrace_contract (payload : List Str) (status : Int) :
    capture 0 payload = { frames := payload, status := BacktraceStatus.captured } ∧
    (status ≠ 0 →
      capture status payload = { frames := [], status := BacktraceStatus.unsupported }) ∧
    forceCapture status payload = capture status payload ∧
    (capture status payload).status ≠ BacktraceStatus.disabled ∧
    disabledBacktrace.frames = [] ∧
    disabledBacktrace.status = BacktraceStatus.disabled := by
  refine ⟨rfl, ?_, rfl, ?_, rfl, rfl⟩
  · intro h
    unfold capture
    rw [ite_eq_right h]
  · unfold capture
    by_cases h : status = 0
    · simp [h]
    · rw [ite_eq_right h]
      simp

end PanicX

/-! ## 6. `errorx.x` — matching/join order laws and timeout case folding -/

namespace ErrorX

/-- `record Error` with `kind` represented by its `errors_kind_code` value and
    `message` as a list of code points (`errorx.x:12-35`). -/
structure Err where
  kind : Nat
  message : List Nat
  code : Int
  deriving DecidableEq

/-- Convert a Lean string literal to message code points. -/
def mn (s : String) : List Nat := s.toList.map Char.toNat

/-- `errorx_is` (`errorx.x:12-14`): equality-style matching on kind code and
    error code. -/
def is (problem target : Err) : Bool :=
  decide (problem.kind = target.kind ∧ problem.code = target.code)

/-- `errorx_join` message concatenation (`errorx.x:16-27`), using `'\n' = 10`. -/
def joinMessages : List Err → List Nat
  | [] => []
  | e :: [] => e.message
  | e :: (e2 :: rest) => e.message ++ [10] ++ joinMessages (e2 :: rest)

/-- `errorx_join` (`errorx.x:16-27`). -/
def joinErrors : List Err → Err
  | [] => { kind := 11, message := [], code := 0 }
  | e :: rest => { e with message := joinMessages (e :: rest) }

/-- ASCII lowercase on code points (`strings.to_lower` use in
    `errorx_is_timeout`, `errorx.x:122`). -/
def lowerCode (n : Nat) : Nat :=
  if 65 ≤ n ∧ n ≤ 90 then n + 32 else n

def lowerCodes (xs : List Nat) : List Nat := xs.map lowerCode

def startsWithCodes : List Nat → List Nat → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => if a = b then startsWithCodes as bs else false

def containsCodes (needle : List Nat) : List Nat → Bool
  | [] => needle = []
  | h :: hs =>
      if startsWithCodes needle (h :: hs) then true else containsCodes needle hs

/-- `errorx_is_timeout` message substring test (`errorx.x:122-123`). -/
def isTimeoutMessage (message : List Nat) : Bool :=
  let lower := lowerCodes message
  containsCodes (mn "timeout") lower ||
  containsCodes (mn "timed out") lower ||
  containsCodes (mn "deadline exceeded") lower

/-- `errorx_is` is transitive on kind code and error code (`errorx.x:12-14`). -/
theorem errorx_is_trans (a b c : Err) (hab : is a b = true)
    (hbc : is b c = true) : is a c = true := by
  unfold is at *
  simp only [decide_eq_true_eq] at hab hbc ⊢
  exact ⟨hab.1.trans hbc.1, hab.2.trans hbc.2⟩

/-- Matching ignores the human-readable messages: replacing either message
    keeps the same matching result (`errorx.x:12-14`). -/
theorem errorx_is_message_irrelevant (a b : Err) (m1 m2 : List Nat)
    (h : is a b = true) :
    is { a with message := m1 } { b with message := m2 } = true := by
  simpa [is] using h

/-- Joining message blocks is associative up to the newline separator for two
    non-empty error lists (`errorx.x:20-26`). -/
theorem errorx_join_messages_append (xs ys : List Err) :
    xs ≠ [] → ys ≠ [] →
      joinMessages (xs ++ ys) = joinMessages xs ++ [10] ++ joinMessages ys := by
  induction xs with
  | nil => intro hx; contradiction
  | cons e rest ih =>
      intro _ hy
      cases rest with
      | nil =>
          cases ys with
          | nil => contradiction
          | cons y ys' => simp [joinMessages]
      | cons e2 rest' =>
          cases ys with
          | nil => contradiction
          | cons y ys' =>
              simp only [List.cons_append, joinMessages]
              have hih := ih (by simp) (by simp)
              simp only [List.cons_append] at hih
              rw [hih]
              simp only [List.append_assoc]

/-- The last error's message is a suffix of the joined message
    (`errorx.x:20-26`). -/
theorem errorx_join_messages_last_suffix (xs : List Err) (e : Err) :
    ∃ pre : List Nat, joinMessages (xs ++ [e]) = pre ++ e.message := by
  induction xs with
  | nil => exact ⟨[], by rfl⟩
  | cons x rest ih =>
      cases rest with
      | nil => exact ⟨x.message ++ [10], by simp [joinMessages]⟩
      | cons y ys =>
          obtain ⟨pre, hpre⟩ := ih
          refine ⟨x.message ++ [10] ++ pre, ?_⟩
          simp only [List.cons_append, joinMessages]
          have hpre' : joinMessages (y :: (ys ++ [e])) = pre ++ e.message := by
            simpa only [List.cons_append] using hpre
          rw [hpre']
          simp only [List.append_assoc]

/-- Lowercasing a single code point is idempotent (`errorx.x:122`). -/
theorem errorx_lower_code_idempotent (n : Nat) :
    lowerCode (lowerCode n) = lowerCode n := by
  unfold lowerCode
  by_cases h : 65 ≤ n ∧ n ≤ 90
  · rw [ite_eq_left h]
    have h' : ¬ (65 ≤ n + 32 ∧ n + 32 ≤ 90) := by omega
    rw [ite_eq_right h']
  · rw [ite_eq_right h]
    rw [ite_eq_right h]

/-- Lowercasing a message is idempotent (`errorx.x:122`). -/
theorem errorx_lower_codes_idempotent (xs : List Nat) :
    lowerCodes (lowerCodes xs) = lowerCodes xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      unfold lowerCodes at ih ⊢
      simp only [List.map_cons] at ih ⊢
      rw [errorx_lower_code_idempotent x, ih]

/-- The timeout message classifier is invariant under pre-lowercasing
    (`errorx.x:122-123`). -/
theorem errorx_timeout_message_lower_invariant (message : List Nat) :
    isTimeoutMessage (lowerCodes message) = isTimeoutMessage message := by
  unfold isTimeoutMessage
  rw [errorx_lower_codes_idempotent message]

end ErrorX

/-! ## 7. `intr3x.x` — TypeId, assertion guards, SVE tuples, va_list copy -/

namespace Intr3x

/-- `record TypeId` (`intr3x.x:15-21`). -/
structure TypeId where
  typeName : Str
  typeSize : Int
  signedType : Bool
  fieldNames : List Str
  variantNames : List Str
  deriving DecidableEq

/-- `intr3x_type_id_eq` (`intr3x.x:165-167`). -/
def typeIdEq (first second : TypeId) : Bool :=
  decide (first.typeName = second.typeName ∧ first.typeSize = second.typeSize)

/-- Index lookup recusive core for `intr3x_type_id_field`
    (`intr3x.x:173-176`); out-of-range returns `[]`. -/
def listIdx : List Str → Nat → Str
  | [], _ => []
  | x :: _, 0 => x
  | _ :: rest, n + 1 => listIdx rest n

/-- `intr3x_type_id_field` (`intr3x.x:173-176`). -/
def typeIdField (id : TypeId) (index : Int) : Str :=
  if index < 0 ∨ (id.fieldNames.length : Int) ≤ index then []
  else listIdx id.fieldNames index.toNat

/-- `intr3x_assert_inhabited` / `assert_mem_uninitialized_valid` /
    `assert_zero_valid` failure results (`intr3x.x:74-90`). -/
inductive GuardResult where
  | ok
  | fail (message : Str)
  deriving DecidableEq

def guardMsgInhabited : Str := sc "intr3x.assert_inhabited: type is not inhabited"
def guardMsgUninit : Str :=
  sc "intr3x.assert_mem_uninitialized_valid: type does not permit uninitialized memory"
def guardMsgZero : Str := sc "intr3x.assert_zero_valid: all-zero bit pattern is invalid for type"

def assertInhabitedGuard (condition : Bool) : GuardResult :=
  if condition then GuardResult.ok else GuardResult.fail guardMsgInhabited

def assertUninitGuard (condition : Bool) : GuardResult :=
  if condition then GuardResult.ok else GuardResult.fail guardMsgUninit

def assertZeroGuard (condition : Bool) : GuardResult :=
  if condition then GuardResult.ok else GuardResult.fail guardMsgZero

/-- `record SseTuple2/3/4` (`intr3x.x:28-44`). -/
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

def create2 (first second : Int) : SseTuple2 :=
  { first := first, second := second }
def create3 (first second third : Int) : SseTuple3 :=
  { first := first, second := second, third := third }
def create4 (first second third fourth : Int) : SseTuple4 :=
  { first := first, second := second, third := third, fourth := fourth }

/-- `intr3x_sve_tuple_set` (`intr3x.x:224-227`). -/
def tupleSet (tuple : SseTuple2) (index : Int) (value : Int) : SseTuple2 :=
  if index = 0 then { first := value, second := tuple.second }
  else { first := tuple.first, second := value }

/-- `record VaList` (`intr3x.x:23-26`); the one-element `index` cell is a
    `List Int`. -/
structure VaList where
  values : List Int
  index : List Int
  deriving DecidableEq

def vaFirst : List Int → Int
  | i :: _ => i
  | [] => 0

def setFirst (l : List Int) (v : Int) : List Int :=
  match l with
  | _ :: rest => v :: rest
  | [] => [v]

def vaSetIndex (l : VaList) (v : Int) : VaList :=
  { l with index := setFirst l.index v }

/-- `intr3x_va_arg` (`intr3x.x:187-193`): returns the value and the updated
    list, or `none` when the cursor is past the values. -/
def vaArg (l : VaList) : Option (Int × VaList) :=
  let cur := vaFirst l.index
  if (l.values.length : Int) ≤ cur then none
  else
    let value := l.values.getD cur.toNat 0
    some (value, vaSetIndex l (cur + 1))

/-- `intr3x_va_copy` (`intr3x.x:195-198`) starts a fresh index cell at the
    same cursor while sharing the values. -/
def vaCopy (l : VaList) : VaList :=
  { values := l.values, index := [vaFirst l.index] }

/-- `typeIdEq` only compares name and size, so it is transitive
    (`intr3x.x:165-167`). -/
theorem intr3x_type_id_eq_trans (a b c : TypeId)
    (hab : typeIdEq a b = true) (hbc : typeIdEq b c = true) :
    typeIdEq a c = true := by
  unfold typeIdEq at *
  simp only [decide_eq_true_eq] at hab hbc ⊢
  exact ⟨hab.1.trans hbc.1, hab.2.trans hbc.2⟩

/-- In-range `intr3x_type_id_field` reads back the corresponding field name
    (`intr3x.x:173-176`). -/
theorem intr3x_type_id_field_inrange (id : TypeId) (index : Int)
    (h0 : 0 ≤ index) (hlt : index < (id.fieldNames.length : Int)) :
    id.fieldNames[index.toNat]? = some (typeIdField id index) := by
  have hlist : ∀ (xs : List Str) (n : Nat), n < xs.length →
      xs[n]? = some (listIdx xs n) := by
    intro xs
    induction xs with
    | nil => intro n h; simp at h
    | cons x rest ih =>
        intro n h
        cases n with
        | zero => rfl
        | succ k =>
            simp only [listIdx]
            exact ih k (by simp at h; omega)
  unfold typeIdField
  have hnot : ¬ (index < 0 ∨ (id.fieldNames.length : Int) ≤ index) := by omega
  rw [ite_eq_right hnot]
  have hnat : index.toNat < id.fieldNames.length := by omega
  exact hlist id.fieldNames index.toNat hnat

/-- The three assertion guards succeed on `true` and fail with their exact
    source messages on `false` (`intr3x.x:74-90`). -/
theorem intr3x_assert_guards (condition : Bool) :
    assertInhabitedGuard condition =
      (if condition then GuardResult.ok else GuardResult.fail guardMsgInhabited) ∧
    assertUninitGuard condition =
      (if condition then GuardResult.ok else GuardResult.fail guardMsgUninit) ∧
    assertZeroGuard condition =
      (if condition then GuardResult.ok else GuardResult.fail guardMsgZero) := by
  cases condition <;>
    simp [assertInhabitedGuard, assertUninitGuard, assertZeroGuard]

/-- The three assertion failure messages are pairwise distinct
    (`intr3x.x:76,82,88`). -/
theorem intr3x_assert_messages_distinct :
    guardMsgInhabited ≠ guardMsgUninit ∧
    guardMsgUninit ≠ guardMsgZero ∧
    guardMsgInhabited ≠ guardMsgZero := by
  decide

/-- SVE tuple constructors populate all fields (`intr3x.x:207-217`). -/
theorem intr3x_sve_tuple_create_fields :
    (create2 1 2).first = 1 ∧ (create2 1 2).second = 2 ∧
    (create3 1 2 3).first = 1 ∧ (create3 1 2 3).second = 2 ∧
    (create3 1 2 3).third = 3 ∧
    (create4 1 2 3 4).first = 1 ∧ (create4 1 2 3 4).second = 2 ∧
    (create4 1 2 3 4).third = 3 ∧ (create4 1 2 3 4).fourth = 4 := by
  decide

/-- `intr3x_sve_tuple_set` changes only the addressed component
    (`intr3x.x:224-227`). -/
theorem intr3x_sve_tuple_set_preserves (tuple : SseTuple2) (value : Int) :
    (tupleSet tuple 0 value).second = tuple.second ∧
    (∀ i, i ≠ 0 → (tupleSet tuple i value).first = tuple.first) := by
  constructor
  · simp [tupleSet]
  · intro i hi
    unfold tupleSet
    rw [ite_eq_right hi]

/-- Copying a va_list and advancing the copy yields the same value and the
    copy of the advanced state (`intr3x.x:187-198`). -/
theorem intr3x_va_copy_commutes_arg (l : VaList) (v : Int) (l' : VaList)
    (h : vaArg l = some (v, l')) :
    vaArg (vaCopy l) = some (v, vaCopy l') := by
  unfold vaArg at h
  by_cases hex : (l.values.length : Int) ≤ vaFirst l.index
  · rw [ite_eq_left hex] at h
    contradiction
  · rw [ite_eq_right hex] at h
    have hsome : some (l.values.getD (vaFirst l.index).toNat 0,
        vaSetIndex l (vaFirst l.index + 1)) = some (v, l') := h
    injection hsome with hp
    injection hp with hv hl
    unfold vaArg
    have hvcopyFirst : vaFirst (vaCopy l).index = vaFirst l.index := rfl
    have hvcopyValues : (vaCopy l).values = l.values := rfl
    rw [hvcopyFirst, hvcopyValues]
    rw [ite_eq_right hex]
    dsimp only
    rw [← hv]
    congr 1
    rw [← hl]
    unfold vaCopy vaSetIndex vaFirst setFirst
    cases l.index <;> simp

end Intr3x

end XDesign.Stdlib.CoreMore
