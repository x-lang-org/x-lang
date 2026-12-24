/-
  XDesign.Stdlib.CompatGoMoreB
  ----------------------------
  Lean 4 models and machine-checked pure contracts for eight smaller Go
  compatibility modules under `stdlib/ext/compat-go/` not covered by the
  earlier `StdlibCompatGo2` / `StdlibCompatGoMore` developments:

  * `goembed.x`      - embed file validation, open/read classification,
  * `goquick.x`      - quick error formatting and check-loop state,
  * `goscan.x`       - scanner peek/next cursor machine and char classes,
  * `goimporter.x`   - `skip_spec` token scan, bracket/line stop rules,
  * `goiotest.x`     - helper result constructors, reader wrappers, logger
                       preview and TestReader's Read(0) precondition,
  * `gobx.x`         - gob value wire framing and payload header parsing,
  * `goregexp.x`     - subexpression helpers and `Expand` template model,
  * `goconstraint.x` - constraint nodes, evaluation/negation/splitting,
                       Go version tags and build-line recognition.

  Strings/bytes are modelled as `List Nat` of code points/bytes.  Runtime-only
  primitives (bytes builders, Go reflection/parser, regex program execution,
  scanner Unicode tables, OS file reads, error types' runtime intrinsics) are
  abstracted and recorded as gaps in `formal/ProofLedgerCompatGoMoreB.md`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.CompatGoMoreB

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-- Decimal digit code points of a natural number. -/
def natDigits (n : Nat) : List Nat := (Nat.toDigits 10 n).map Char.toNat

/-- Signed decimal digit code points of an integer. -/
def intDigits (n : Int) : List Nat :=
  if n < 0 then 45 :: natDigits n.natAbs else natDigits n.toNat

/-- List-prefix test used by the build-line recognisers. -/
def startsWithL (pre text : List Nat) : Bool :=
  decide (text.take pre.length = pre)

/-! ## `goembed.x` — entry validation, open/read classification -/

namespace GoEmbed

structure EmbedEntry where
  name : List Nat
  data : List Nat
  isDir : Bool

structure EmbedFile where
  name : List Nat
  data : List Nat
  isDir : Bool
  offset : Int

inductive EmbedErrKind where
  | invalidInput
  | notFound

inductive EmbedNewResult where
  | ok (entries : List EmbedEntry)
  | invalid (msg : List Nat)

inductive EmbedOpenResult where
  | ok (file : EmbedFile)
  | error (kind : EmbedErrKind) (msg : List Nat)

inductive EmbedReadResult where
  | ok (data : List Nat)
  | error (kind : EmbedErrKind) (msg : List Nat)

def dotPath : List Nat := [46]

def entryOf (name data : List Nat) : EmbedEntry :=
  { name := name, data := data, isDir := false }

def dirOf (name : List Nat) : EmbedEntry :=
  { name := name, data := [], isDir := true }

def dotEntry : EmbedEntry := { name := dotPath, data := [], isDir := false }

def invalidEntryPrefix : List Nat := strC "goembed: invalid entry name: "

/-- `iofs.valid_path` is passed as an explicit predicate; the dot-entry guard
    is kept concretely (`"."` is `.` = 46). -/
def validEntry (vp : List Nat → Bool) (e : EmbedEntry) : Bool :=
  vp e.name && decide (e.name ≠ dotPath)

def checkEntries (vp : List Nat → Bool) : List EmbedEntry → EmbedNewResult
  | [] => .ok []
  | e :: es =>
    if validEntry vp e then
      match checkEntries vp es with
      | .ok rest => .ok (e :: rest)
      | .invalid msg => .invalid msg
    else .invalid (invalidEntryPrefix ++ e.name)

theorem goembedNew_ok_iff (vp : List Nat → Bool) (es : List EmbedEntry) :
    checkEntries vp es = .ok es ↔ es.all (validEntry vp) = true := by
  have check_ok : ∀ (rest : List EmbedEntry) (out : List EmbedEntry),
      checkEntries vp rest = .ok out → out = rest := by
    intro rest
    induction rest with
    | nil =>
      intro out h
      simp only [checkEntries, EmbedNewResult.ok.injEq] at h
      exact h.symm
    | cons e rest ih =>
      intro out h
      unfold checkEntries at h
      by_cases hv : validEntry vp e = true
      · rw [ite_eq_left hv] at h
        cases hr : checkEntries vp rest with
        | ok outRest =>
          rw [hr] at h
          simp only [EmbedNewResult.ok.injEq] at h
          have hrest := ih outRest hr
          rw [← h, hrest]
        | invalid msg =>
          rw [hr] at h
          simp at h
      · rw [ite_eq_right (by simp [hv])] at h
        simp at h
  induction es with
  | nil => simp [checkEntries]
  | cons e rest ih =>
    unfold checkEntries
    by_cases h : validEntry vp e = true
    · rw [ite_eq_left h]
      simp only [List.all_cons, h, Bool.true_and]
      constructor
      · intro hres
        cases hr : checkEntries vp rest with
        | ok out =>
          rw [hr] at hres
          simp only [EmbedNewResult.ok.injEq, List.cons.injEq] at hres
          have hout : out = rest := hres.2
          have hok : checkEntries vp rest = .ok rest := by
            rw [hout] at hr
            exact hr
          exact ih.mp hok
        | invalid msg =>
          rw [hr] at hres
          simp at hres
      · intro hall
        have hrest := ih.mpr hall
        simp [hrest]
    · rw [ite_eq_right (by simp [h])]
      have hne : validEntry vp e = false := by
        cases hv : validEntry vp e <;> simp_all
      simp [hne]

theorem goembedNew_invalid_entry (vp : List Nat → Bool) (e : EmbedEntry)
    (es : List EmbedEntry) (h : validEntry vp e = false) :
    checkEntries vp (e :: es) = .invalid (invalidEntryPrefix ++ e.name) := by
  unfold checkEntries
  rw [ite_eq_right (by simp [h])]

theorem goembedNew_dot_rejected (vp : List Nat → Bool) (es : List EmbedEntry) :
    checkEntries vp (dotEntry :: es) =
      .invalid (invalidEntryPrefix ++ [46]) := by
  unfold checkEntries
  have hv : validEntry vp dotEntry = false := by
    unfold validEntry dotEntry dotPath
    simp
  rw [ite_eq_right (by simp [hv])]
  simp [dotEntry, dotPath]

def invalidPathMsg (name : List Nat) : List Nat :=
  strC "goembed: invalid path " ++ name

def dirMsg (name : List Nat) : List Nat :=
  strC "goembed: is a directory: " ++ name

def notFoundMsg (name : List Nat) : List Nat :=
  strC "goembed: file does not exist: " ++ name

def dirFile (name : List Nat) : EmbedFile :=
  { name := name, data := [], isDir := true, offset := 0 }

def copyFile (e : EmbedEntry) : EmbedFile :=
  { name := e.name, data := e.data, isDir := false, offset := 0 }

def fsOpenModel (vp : List Nat → Bool) (find : List Nat → Option EmbedEntry)
    (implied : List Nat → Bool) (name : List Nat) : EmbedOpenResult :=
  if !vp name then .error .invalidInput (invalidPathMsg name)
  else if name = dotPath then .ok (dirFile dotPath)
  else match find name with
    | some e => if e.isDir then .ok (dirFile e.name) else .ok (copyFile e)
    | none =>
      if implied name then .ok (dirFile name)
      else .error .notFound (notFoundMsg name)

theorem fsOpen_path_and_dot (vp : List Nat → Bool)
    (find : List Nat → Option EmbedEntry) (implied : List Nat → Bool)
    (name : List Nat) :
    (vp name = false →
      fsOpenModel vp find implied name =
        .error .invalidInput (invalidPathMsg name)) ∧
    (vp dotPath = true →
      fsOpenModel vp find implied dotPath = .ok (dirFile dotPath)) := by
  constructor
  · intro h
    unfold fsOpenModel
    simp [h]
  · intro h
    unfold fsOpenModel
    simp [h]

theorem fsOpen_lookup_spec (vp : List Nat → Bool)
    (find : List Nat → Option EmbedEntry) (implied : List Nat → Bool)
    (name : List Nat) :
    (∀ (e : EmbedEntry), vp name = true → name ≠ dotPath →
      find name = some e → e.isDir = true →
      fsOpenModel vp find implied name = .ok (dirFile e.name)) ∧
    (∀ (e : EmbedEntry), vp name = true → name ≠ dotPath →
      find name = some e → e.isDir = false →
      fsOpenModel vp find implied name = .ok (copyFile e)) ∧
    (vp name = true → name ≠ dotPath → find name = none →
      implied name = true →
      fsOpenModel vp find implied name = .ok (dirFile name)) ∧
    (vp name = true → name ≠ dotPath → find name = none →
      implied name = false →
      fsOpenModel vp find implied name =
        .error .notFound (notFoundMsg name)) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro e hv hne hf hd
    unfold fsOpenModel
    simp [hv, hne, hf, hd]
  · intro e hv hne hf hd
    unfold fsOpenModel
    simp [hv, hne, hf, hd]
  · intro hv hne hf hi
    unfold fsOpenModel
    simp [hv, hne, hf, hi]
  · intro hv hne hf hi
    unfold fsOpenModel
    simp [hv, hne, hf, hi]

def fsReadFileModel (vp : List Nat → Bool)
    (find : List Nat → Option EmbedEntry) (implied : List Nat → Bool)
    (name : List Nat) : EmbedReadResult :=
  if !vp name then .error .invalidInput (invalidPathMsg name)
  else match find name with
    | some e =>
      if e.isDir then .error .invalidInput (dirMsg name) else .ok e.data
    | none =>
      if name ≠ dotPath ∧ implied name then
        .error .invalidInput (dirMsg name)
      else .error .notFound (notFoundMsg name)

theorem fsReadFile_spec (vp : List Nat → Bool)
    (find : List Nat → Option EmbedEntry) (implied : List Nat → Bool)
    (name : List Nat) :
    (vp name = false →
      fsReadFileModel vp find implied name =
        .error .invalidInput (invalidPathMsg name)) ∧
    (∀ (e : EmbedEntry), vp name = true → find name = some e →
      e.isDir = true →
      fsReadFileModel vp find implied name =
        .error .invalidInput (dirMsg name)) ∧
    (∀ (e : EmbedEntry), vp name = true → find name = some e →
      e.isDir = false →
      fsReadFileModel vp find implied name = .ok e.data) ∧
    (vp name = true → find name = none → name ≠ dotPath →
      implied name = true →
      fsReadFileModel vp find implied name =
        .error .invalidInput (dirMsg name)) ∧
    (vp name = true → find name = none →
      ¬ (name ≠ dotPath ∧ implied name = true) →
      fsReadFileModel vp find implied name =
        .error .notFound (notFoundMsg name)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold fsReadFileModel
    simp [h]
  · intro e hv hf hd
    unfold fsReadFileModel
    simp [hv, hf, hd]
  · intro e hv hf hd
    unfold fsReadFileModel
    simp [hv, hf, hd]
  · intro hv hf hne hi
    unfold fsReadFileModel
    simp [hv, hf, hne, hi]
  · intro hv hf hnot
    unfold fsReadFileModel
    simp [hv, hf, hnot]

end GoEmbed

/-! ## `goquick.x` — error strings and `Check` loop -/

namespace GoQuick

inductive QuickStep where
  | ok
  | failed
  | panicked (msg : List Nat)

structure QuickCheckError where
  count : Nat
  inValues : List (List Nat)

structure QuickCheckEqualError where
  checkError : QuickCheckError
  out1 : List (List Nat)
  out2 : List (List Nat)

structure QuickSetupError where
  message : List Nat

def spaceJoin : List (List Nat) → List Nat
  | [] => []
  | [x] => x
  | x :: y :: rest => x ++ [32] ++ spaceJoin (y :: rest)

def valuesStringModel (vals : List (List Nat)) : List Nat :=
  [91] ++ spaceJoin vals ++ [93]

def quickCheckErrorString (e : QuickCheckError) : List Nat :=
  natDigits e.count ++ strC ": failed on input " ++
    valuesStringModel e.inValues

def quickCheckEqualErrorString (e : QuickCheckEqualError) : List Nat :=
  natDigits e.checkError.count ++ strC ": failed on input " ++
    valuesStringModel e.checkError.inValues ++
    strC ". Output 1: " ++ valuesStringModel e.out1 ++
    strC ". Output 2: " ++ valuesStringModel e.out2

def quickSetupErrorString (e : QuickSetupError) : List Nat := e.message

def panicMessage (idx : Nat) (msg : List Nat) : List Nat :=
  natDigits (idx + 1) ++ strC ": failed on input []: panic: " ++ msg

def quickCheckLoop (step : Nat → QuickStep) :
    Nat → Nat → Option QuickCheckError
  | _, 0 => none
  | idx, n + 1 =>
    match step idx with
    | .ok => quickCheckLoop step (idx + 1) n
    | .failed => some { count := idx + 1, inValues := [] }
    | .panicked msg =>
      some { count := idx + 1, inValues := [panicMessage idx msg] }

theorem quickCheckLoop_none_of_all_ok (step : Nat → QuickStep)
    (start n : Nat)
    (h : ∀ k, k < n → step (start + k) = .ok) :
    quickCheckLoop step start n = none := by
  induction n generalizing start with
  | zero => simp [quickCheckLoop]
  | succ n ih =>
    have h0 : step start = .ok := h 0 (by omega)
    have htail : ∀ k, k < n → step (start + 1 + k) = .ok := by
      intro k hk
      have hk1 := h (k + 1) (by omega)
      have heq : start + (k + 1) = start + 1 + k := by omega
      rwa [heq] at hk1
    simp only [quickCheckLoop, h0]
    exact ih (start + 1) htail

theorem quickCheckLoop_failed (step : Nat → QuickStep) (start n : Nat)
    (h : step start = .failed) :
    quickCheckLoop step start (n + 1) =
      some { count := start + 1, inValues := [] } := by
  simp [quickCheckLoop, h]

theorem quickCheckLoop_panicked (step : Nat → QuickStep) (start n : Nat)
    (msg : List Nat) (h : step start = .panicked msg) :
    quickCheckLoop step start (n + 1) =
      some { count := start + 1, inValues := [panicMessage start msg] } := by
  simp [quickCheckLoop, h]

theorem quickCheckLoop_some_bounds (step : Nat → QuickStep) (start n : Nat)
    (err : QuickCheckError)
    (h : quickCheckLoop step start n = some err) :
    start < err.count ∧ err.count ≤ start + n := by
  induction n generalizing start with
  | zero => simp [quickCheckLoop] at h
  | succ n ih =>
    cases hs : step start with
    | ok =>
      simp only [quickCheckLoop, hs] at h
      have hb := ih (start + 1) h
      omega
    | failed =>
      simp only [quickCheckLoop, hs, Option.some.injEq] at h
      subst h
      show start < start + 1 ∧ start + 1 ≤ start + (n + 1)
      omega
    | panicked msg =>
      simp only [quickCheckLoop, hs, Option.some.injEq] at h
      subst h
      show start < start + 1 ∧ start + 1 ≤ start + (n + 1)
      omega

theorem quickErrorStrings (n : Nat) (vals : List (List Nat))
    (msg : List Nat) :
    quickCheckErrorString { count := n, inValues := vals } =
        natDigits n ++ strC ": failed on input " ++
          valuesStringModel vals ∧
    quickSetupErrorString { message := msg } = msg ∧
    quickCheckEqualErrorString
        { checkError := { count := n, inValues := vals },
          out1 := [], out2 := [msg] } =
      natDigits n ++ strC ": failed on input " ++
        valuesStringModel vals ++
        strC ". Output 1: " ++ valuesStringModel [] ++
        strC ". Output 2: " ++ valuesStringModel [msg] ∧
    valuesStringModel [] = [91, 93] := by
  simp [quickCheckErrorString, quickSetupErrorString,
    quickCheckEqualErrorString, valuesStringModel, spaceJoin]

end GoQuick

/-! ## `goscan.x` — scanner cursor state machine and character classes -/

namespace GoScan

def advPos (line column scalar : Nat) : Nat × Nat :=
  if scalar = 10 then (line + 1, 1) else (line, column + 1)

structure ScanState where
  text : List Nat
  offset : Nat
  line : Nat
  column : Nat
  peek : Option Nat

/-- Cursor invariant: offset stays within the text and a buffered peek
    character is the character at `offset`. -/
def scanInv (st : ScanState) : Prop :=
  st.offset ≤ st.text.length ∧
  match st.peek with
  | none => True
  | some c => st.text[st.offset]? = some c

def scanPeek (st : ScanState) : Option Nat × ScanState :=
  match st.peek with
  | some c => (some c, st)
  | none =>
    match st.text[st.offset]? with
    | some c => (some c, { st with peek := some c })
    | none => (none, st)

def scanNext (st : ScanState) : Option Nat × ScanState :=
  match st.peek with
  | some c =>
    let p := advPos st.line st.column c
    (some c, { text := st.text, offset := st.offset + 1, line := p.1,
               column := p.2, peek := none })
  | none =>
    match st.text[st.offset]? with
    | some c =>
      let p := advPos st.line st.column c
      (some c, { text := st.text, offset := st.offset + 1, line := p.1,
                 column := p.2, peek := none })
    | none => (none, st)

theorem scanPeek_laws (st : ScanState) :
    (∀ c, st.peek = some c → scanPeek st = (some c, st)) ∧
    (∀ c, st.peek = none → st.text[st.offset]? = some c →
      scanPeek st = (some c, { st with peek := some c })) ∧
    (st.peek = none → st.text[st.offset]? = none →
      scanPeek st = (none, st)) ∧
    (scanPeek (scanPeek st).2).1 = (scanPeek st).1 ∧
    (scanPeek (scanPeek st).2).2 = (scanPeek st).2 := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro c hc
    simp [scanPeek, hc]
  · intro c hp hc
    simp [scanPeek, hp, hc]
  · intro hp hc
    simp [scanPeek, hp, hc]
  · cases hp : st.peek with
    | some c => simp [scanPeek, hp]
    | none =>
      cases hc : st.text[st.offset]? with
      | some c => simp [scanPeek, hp, hc]
      | none => simp [scanPeek, hp, hc]
  · cases hp : st.peek with
    | some c => simp [scanPeek, hp]
    | none =>
      cases hc : st.text[st.offset]? with
      | some c => simp [scanPeek, hp, hc]
      | none => simp [scanPeek, hp, hc]

theorem scanNext_hasPeek (st : ScanState) (c : Nat)
    (h : st.peek = some c) :
    scanNext st =
      (some c, { text := st.text, offset := st.offset + 1,
                 line := (advPos st.line st.column c).1,
                 column := (advPos st.line st.column c).2,
                 peek := none }) := by
  simp [scanNext, h]

theorem scanNext_char (st : ScanState) (c : Nat)
    (hp : st.peek = none) (hc : st.text[st.offset]? = some c) :
    scanNext st =
      (some c, { text := st.text, offset := st.offset + 1,
                 line := (advPos st.line st.column c).1,
                 column := (advPos st.line st.column c).2,
                 peek := none }) := by
  simp [scanNext, hp, hc]

theorem scanNext_eof (st : ScanState) (hp : st.peek = none)
    (hc : st.text[st.offset]? = none) :
    scanNext st = (none, st) := by
  simp [scanNext, hp, hc]

theorem scanNext_preserves_inv (st : ScanState) (h : scanInv st) :
    scanInv (scanNext st).2 := by
  have hoff : st.offset ≤ st.text.length := h.1
  cases hp : st.peek with
  | some c =>
    have hpcons : st.text[st.offset]? = some c := by
      simpa [scanInv, hp] using h.2
    have hlt : st.offset < st.text.length := by
      by_cases hle : st.text.length ≤ st.offset
      · have hnone : st.text[st.offset]? = none :=
          List.getElem?_eq_none_iff.mpr hle
        rw [hnone] at hpcons
        cases hpcons
      · omega
    rw [scanNext_hasPeek st c hp]
    change st.offset + 1 ≤ st.text.length ∧ True
    exact ⟨by omega, trivial⟩
  | none =>
    cases hc : st.text[st.offset]? with
    | some c =>
      have hlt : st.offset < st.text.length := by
        by_cases hle : st.text.length ≤ st.offset
        · have hnone : st.text[st.offset]? = none :=
            List.getElem?_eq_none_iff.mpr hle
          rw [hnone] at hc
          cases hc
        · omega
      rw [scanNext_char st c hp hc]
      change st.offset + 1 ≤ st.text.length ∧ True
      exact ⟨by omega, trivial⟩
    | none =>
      rw [scanNext_eof st hp hc]
      exact h

def scanIsDecimal (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def scanIsHex (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨
    (97 ≤ c ∧ c ≤ 102))

def scanIsIdentStart (letter : Nat → Bool) (c : Nat) : Bool :=
  if c = 95 then true
  else if c < 128 then
    decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))
  else letter c

def scanIsIdentContinue (letter digit : Nat → Bool) (c : Nat) : Bool :=
  if c = 95 then true
  else if c < 128 then
    decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
      (48 ≤ c ∧ c ≤ 57))
  else letter c || digit c

theorem scanCharClasses_iff :
    (∀ c, scanIsDecimal c = true ↔ 48 ≤ c ∧ c ≤ 57) ∧
    (∀ c, scanIsHex c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨
        (97 ≤ c ∧ c ≤ 102)) ∧
    (∀ letter c, c < 128 → (scanIsIdentStart letter c = true ↔
      c = 95 ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))) ∧
    (∀ letter digit c, c < 128 →
      (scanIsIdentContinue letter digit c = true ↔
        c = 95 ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
          (48 ≤ c ∧ c ≤ 57))) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro c
    unfold scanIsDecimal
    simp only [decide_eq_true_eq]
  · intro c
    unfold scanIsHex
    simp only [decide_eq_true_eq]
  · intro letter c hlt
    unfold scanIsIdentStart
    by_cases h95 : c = 95
    · simp [h95]
    · have hnot : ¬ c = 95 := h95
      simp [hnot, hlt, decide_eq_true_eq]
  · intro letter digit c hlt
    unfold scanIsIdentContinue
    by_cases h95 : c = 95
    · simp [h95]
    · have hnot : ¬ c = 95 := h95
      simp [hnot, hlt, decide_eq_true_eq]

end GoScan

/-! ## `goimporter.x` — token skip scan and package build validation -/

namespace GoImporter

structure ImpTok where
  tok : Int
  lit : List Nat
  line : Nat

def impIsOpen (tok : Int) : Bool :=
  tok = 49 ∨ tok = 50 ∨ tok = 51

def impIsClose (tok : Int) : Bool :=
  tok = 54 ∨ tok = 55 ∨ tok = 56

def impIsKeywordStart (tok : Int) : Bool :=
  tok = 71 ∨ tok = 84 ∨ tok = 85 ∨ tok = 64 ∨ tok = 75

def impDepthStep (depth : Nat) (tok : Int) : Nat :=
  if impIsOpen tok then depth + 1
  else if impIsClose tok then (if depth > 0 then depth - 1 else 0)
  else depth

def lineAdvanced (prevLine : Option Nat) (line : Nat) : Bool :=
  match prevLine with
  | some pl => decide (line > pl)
  | none => false

def skipSpecFrom (start : Nat) (prevLine : Option Nat) (depth : Nat)
    (i : Nat) : List ImpTok → Nat
  | [] => i
  | t :: ts =>
    if depth = 0 ∧ (t.tok = 57 ∨ t.tok = 54) then i
    else if depth = 0 ∧ i > start ∧
        lineAdvanced prevLine t.line = true ∧
        impIsKeywordStart t.tok = true then i
    else
      skipSpecFrom start (some t.line) (impDepthStep depth t.tok) (i + 1) ts

def skipSpec (tokens : List ImpTok) (start : Nat) : Nat :=
  skipSpecFrom start none 0 start (tokens.drop start)

theorem skipSpecFrom_bounds (start : Nat) (prevLine : Option Nat)
    (depth : Nat) (i : Nat) (ts : List ImpTok) :
    i ≤ skipSpecFrom start prevLine depth i ts ∧
    skipSpecFrom start prevLine depth i ts ≤ i + ts.length := by
  induction ts generalizing i prevLine depth with
  | nil => simp [skipSpecFrom]
  | cons t rest ih =>
    unfold skipSpecFrom
    by_cases h1 : depth = 0 ∧ (t.tok = 57 ∨ t.tok = 54)
    · rw [ite_eq_left h1]
      simp only [List.length_cons]
      omega
    · rw [ite_eq_right h1]
      by_cases h2 : depth = 0 ∧ i > start ∧
          lineAdvanced prevLine t.line = true ∧
          impIsKeywordStart t.tok = true
      · rw [ite_eq_left h2]
        simp only [List.length_cons]
        omega
      · rw [ite_eq_right h2]
        have hb := ih (i := i + 1) (prevLine := some t.line)
          (depth := impDepthStep depth t.tok)
        simp only [List.length_cons] at hb ⊢
        omega

theorem skipSpecFrom_stop (start : Nat) (prevLine : Option Nat) (i : Nat)
    (t : ImpTok) (rest : List ImpTok) (h : t.tok = 57 ∨ t.tok = 54) :
    skipSpecFrom start prevLine 0 i (t :: rest) = i := by
  unfold skipSpecFrom
  have hcond : (0 : Nat) = 0 ∧ (t.tok = 57 ∨ t.tok = 54) := ⟨rfl, h⟩
  rw [ite_eq_left hcond]

def mkTok (tok : Int) (line : Nat) : ImpTok :=
  { tok := tok, lit := [], line := line }

theorem skipSpecFrom_bracket_example :
    skipSpecFrom 0 none 0 0 [mkTok 49 1, mkTok 54 1, mkTok 57 1] = 2 ∧
    skipSpecFrom 0 (some 1) 0 1 [mkTok 71 2] = 1 := by
  simp [skipSpecFrom, mkTok, impIsOpen, impIsClose, impIsKeywordStart,
    impDepthStep, lineAdvanced]

theorem skipSpec_out_of_bounds (tokens : List ImpTok) (start : Nat)
    (h : tokens.length ≤ start) : skipSpec tokens start = start := by
  unfold skipSpec
  rw [List.drop_eq_nil_of_le h]
  simp [skipSpecFrom]

inductive BuildErrKind where
  | notFound
  | invalidData

inductive PkgResult where
  | ok (name : List Nat)
  | error (kind : BuildErrKind) (msg : List Nat)

def packageNameTokens : List ImpTok → List Nat
  | [] => []
  | t :: rest =>
    if t.tok = 78 then
      match rest with
      | n :: _ => if n.tok = 4 then n.lit else packageNameTokens rest
      | [] => []
    else packageNameTokens rest

def noSourcesMsg (path : List Nat) : List Nat :=
  strC "goimporter: no Go source files for package " ++ path

def missingClauseMsg (path : List Nat) : List Nat :=
  strC "goimporter: missing package clause in " ++ path

def buildPackageModel (tokenize : List Nat → List ImpTok) (path : List Nat)
    (sources : List (List Nat)) : PkgResult :=
  match sources with
  | [] => .error .notFound (noSourcesMsg path)
  | s0 :: _ =>
    match packageNameTokens (tokenize s0) with
    | [] => .error .invalidData (missingClauseMsg path)
    | name => .ok name

theorem buildPackage_validation (tokenize : List Nat → List ImpTok)
    (path : List Nat) (s0 : List Nat) (rest : List (List Nat))
    (hmiss : packageNameTokens (tokenize s0) = []) :
    buildPackageModel tokenize path [] =
        .error .notFound (noSourcesMsg path) ∧
    buildPackageModel tokenize path (s0 :: rest) =
        .error .invalidData (missingClauseMsg path) := by
  constructor
  · simp [buildPackageModel]
  · simp [buildPackageModel, hmiss]

end GoImporter

/-! ## `goiotest.x` — constructors, wrappers, logger preview, TestReader(0) -/

namespace GoIoTest

structure ReadResult where
  data : List Nat
  eof : Bool
  error : Option (List Nat)

def resultOk (data : List Nat) (eof : Bool) : ReadResult :=
  { data := data, eof := eof, error := none }

def resultErr (msg : List Nat) : ReadResult :=
  { data := [], eof := false, error := some msg }

theorem iotestResult_constructors (data : List Nat) (eof : Bool)
    (msg : List Nat) :
    (resultOk data eof).data = data ∧ (resultOk data eof).eof = eof ∧
    (resultOk data eof).error = none ∧
    (resultErr msg).data = [] ∧ (resultErr msg).eof = false ∧
    (resultErr msg).error = some msg := by
  simp [resultOk, resultErr]

inductive WriteOutcome where
  | ok (count : Nat)
  | err (msg : List Nat)

structure WriterState where
  data : List Nat

def writerToBytesWrite (st : WriterState) (data : List Nat) :
    WriterState × WriteOutcome :=
  ({ data := st.data ++ data }, .ok data.length)

theorem iotestWriterToBytes (st : WriterState) (data : List Nat) :
    (writerToBytesWrite st data).1.data = st.data ++ data ∧
    (writerToBytesWrite st data).2 = .ok data.length ∧
    (writerToBytesWrite st data).1.data.length =
      st.data.length + data.length := by
  simp [writerToBytesWrite, List.length_append]

def ReaderFn := Nat → ReadResult

def oneByteRead (r : ReaderFn) (max : Nat) : ReadResult :=
  if max = 0 then resultOk [] false else r 1

def halfRead (r : ReaderFn) (max : Nat) : ReadResult :=
  if max = 0 then resultOk [] false else r ((max + 1) / 2)

theorem iotestReaderWrappers (r : ReaderFn) (max : Nat) :
    oneByteRead r 0 = resultOk [] false ∧
    halfRead r 0 = resultOk [] false ∧
    (0 < max → oneByteRead r max = r 1 ∧
      halfRead r max = r ((max + 1) / 2)) ∧
    (0 < max → 0 < (max + 1) / 2 ∧ (max + 1) / 2 ≤ max) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [oneByteRead]
  · simp [halfRead]
  · intro h
    have hne : ¬ max = 0 := by omega
    simp [oneByteRead, halfRead, hne]
  · intro h
    constructor
    · exact Nat.div_pos (by omega) (by decide)
    · apply Nat.div_le_of_le_mul
      omega

def loggerPreview (count : Nat) (data : List Nat) : List Nat :=
  data.take (min count data.length)

theorem iotestLoggerPreview (count : Nat) (data : List Nat) :
    (loggerPreview count data).length = min count data.length ∧
    (∃ rest, data = loggerPreview count data ++ rest) ∧
    (data.length ≤ count → loggerPreview count data = data) ∧
    loggerPreview 0 data = [] := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [loggerPreview]
  · refine ⟨data.drop (min count data.length), ?_⟩
    simp [loggerPreview, List.take_append_drop]
  · intro h
    simp [loggerPreview, Nat.min_eq_right h]
  · simp [loggerPreview]

def testReaderMessage : List Nat :=
  strC "goiotest.TestReader: Read(0) returned data or EOF, want 0, nil"

def testReaderZeroPrecheck (content : List Nat) (read0 : ReadResult) :
    Option (List Nat) :=
  if content.length > 0 ∧
      (read0.data.length ≠ 0 ∨ read0.eof = true) then
    some testReaderMessage
  else none

theorem iotestTestReaderPrecheck (content : List Nat)
    (read0 : ReadResult) :
    (content.length = 0 → testReaderZeroPrecheck content read0 = none) ∧
    (content.length > 0 → read0.data.length = 0 → read0.eof = false →
      testReaderZeroPrecheck content read0 = none) ∧
    (content.length > 0 →
      (read0.data.length ≠ 0 ∨ read0.eof = true) →
      testReaderZeroPrecheck content read0 = some testReaderMessage) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold testReaderZeroPrecheck
    have hnot : ¬ (content.length > 0 ∧
        (read0.data.length ≠ 0 ∨ read0.eof = true)) := by omega
    exact ite_eq_right hnot
  · intro hlen hdata heof
    unfold testReaderZeroPrecheck
    have hnot : ¬ (content.length > 0 ∧
        (read0.data.length ≠ 0 ∨ read0.eof = true)) := by
      simp [hdata, heof]
    exact ite_eq_right hnot
  · intro hlen hbad
    unfold testReaderZeroPrecheck
    exact ite_eq_left ⟨hlen, hbad⟩

end GoIoTest

/-! ## `gobx.x` — gob value framing and payload header parsing -/

namespace Gobx

inductive GobVal where
  | null
  | boolV (b : Bool)
  | intV (n : Int)
  | floatV (f : Int)
  | strV (s : List Nat)
  | bytesV (b : List Nat)
  | listV (xs : List GobVal)
  | fieldsV (fs : List (List Nat × GobVal))

def gobTagOf : GobVal → Nat
  | .null => 0
  | .boolV _ => 1
  | .intV _ => 2
  | .floatV _ => 3
  | .strV _ => 4
  | .bytesV _ => 5
  | .listV _ => 6
  | .fieldsV _ => 7

/-- Single-byte length prefix model (valid for modelled lengths < 128). -/
def encodeIntPayload (n : Int) : List Nat :=
  (intDigits n).length :: intDigits n

mutual
def encodeValue : GobVal → List Nat
  | .null => [0]
  | .boolV b => 1 :: (if b then [1] else [0])
  | .intV n => 2 :: encodeIntPayload n
  | .floatV _ => [3, 0, 0, 0, 0, 0, 0, 0, 0]
  | .strV s => 4 :: s.length :: s
  | .bytesV s => 5 :: s.length :: s
  | .listV xs => 6 :: xs.length :: encodeValues xs
  | .fieldsV fs => 7 :: fs.length :: encodeFields fs
def encodeValues : List GobVal → List Nat
  | [] => []
  | v :: vs => encodeValue v ++ encodeValues vs
def encodeField : List Nat × GobVal → List Nat
  | (k, v) => k.length :: (k ++ encodeValue v)
def encodeFields : List (List Nat × GobVal) → List Nat
  | [] => []
  | kv :: rest => encodeField kv ++ encodeFields rest
end

def totalLen : List (List Nat) → Nat
  | [] => 0
  | x :: xs => x.length + totalLen xs

theorem gobxEncodeValue_head (v : GobVal) :
    (encodeValue v).head? = some (gobTagOf v) := by
  cases v <;> simp [encodeValue, gobTagOf]

theorem gobxEncodeInt_frame (n : Int) :
    encodeValue (.intV n) = 2 :: (intDigits n).length :: intDigits n ∧
    (encodeValue (.intV n)).length = 2 + (intDigits n).length := by
  constructor
  · simp [encodeValue, encodeIntPayload]
  · simp [encodeValue, encodeIntPayload]
    omega

theorem gobxEncodeStringBytes_frames (s : List Nat) :
    encodeValue (.strV s) = 4 :: s.length :: s ∧
    encodeValue (.bytesV s) = 5 :: s.length :: s ∧
    (encodeValue (.strV s)).length = 2 + s.length ∧
    (encodeValue (.bytesV s)).length = 2 + s.length := by
  simp [encodeValue]
  omega

theorem gobxEncodeList_length (xs : List GobVal) :
    (encodeValue (.listV xs)).length =
      2 + totalLen (xs.map encodeValue) := by
  have hv : (encodeValues xs).length =
      totalLen (xs.map encodeValue) := by
    induction xs with
    | nil => simp [encodeValues, totalLen]
    | cons v vs ih =>
      simp [encodeValues, totalLen, ih, List.length_append]
  simp [encodeValue, hv]
  omega

theorem gobxEncodeFields_frame (k : List Nat) (v : GobVal)
    (fs : List (List Nat × GobVal)) :
    encodeField (k, v) = k.length :: (k ++ encodeValue v) ∧
    (encodeValue (.fieldsV fs)).length =
      2 + totalLen (fs.map encodeField) := by
  constructor
  · simp [encodeField]
  · have hf : (encodeFields fs).length =
        totalLen (fs.map encodeField) := by
      induction fs with
      | nil => simp [encodeFields, totalLen]
      | cons kv rest ih =>
        simp [encodeFields, totalLen, ih, List.length_append]
    simp [encodeValue, hf]
    omega

inductive GobHead where
  | eof
  | known (tag : Nat)
  | unknown (tag : Nat)

def parseHead (data : List Nat) (offset : Nat) : GobHead :=
  match data[offset]? with
  | none => .eof
  | some t => if t < 8 then .known t else .unknown t

theorem gobxParseHead_spec (data : List Nat) (offset : Nat) :
    (parseHead data offset = .eof ↔ data.length ≤ offset) ∧
    (∀ t, parseHead data offset = .known t ↔
      data[offset]? = some t ∧ t < 8) ∧
    (∀ t, parseHead data offset = .unknown t ↔
      data[offset]? = some t ∧ 8 ≤ t) := by
  refine ⟨?_, ?_, ?_⟩
  · unfold parseHead
    by_cases h : offset < data.length
    · have hsome : data[offset]? = some data[offset] :=
        List.getElem?_eq_getElem h
      have hle : ¬ data.length ≤ offset := by omega
      rw [hsome]
      by_cases ht : data[offset] < 8
      · simp [ht, hle]
      · simp [ht, hle]
    · have hnone : data[offset]? = none :=
        List.getElem?_eq_none_iff.mpr (by omega)
      have hle : data.length ≤ offset := by omega
      rw [hnone]
      simp [hle]
  · intro t
    unfold parseHead
    cases hc : data[offset]? with
    | none => simp
    | some c =>
      dsimp only
      by_cases ht : c < 8
      · rw [ite_eq_left ht]
        simp
        intro hct
        omega
      · rw [ite_eq_right ht]
        constructor
        · intro h; cases h
        · intro h
          have hct : c = t := by simpa using h.1
          omega
  · intro t
    unfold parseHead
    cases hc : data[offset]? with
    | none => simp
    | some c =>
      dsimp only
      by_cases ht : c < 8
      · rw [ite_eq_left ht]
        constructor
        · intro h; cases h
        · intro h
          have hct : c = t := by simpa using h.1
          omega
      · rw [ite_eq_right ht]
        simp
        intro hct
        omega

end Gobx

/-! ## `goregexp.x` — subexpression helpers and `Expand` template -/

namespace GoRegexp

structure RegexpM where
  pattern : List Nat
  program : Nat

def compileModel (p : List Nat) : RegexpM :=
  { pattern := p, program := 0 }

def reString (r : RegexpM) : List Nat := r.pattern
def reLongest (r : RegexpM) : RegexpM := r
def reCopy (r : RegexpM) : RegexpM := r
def reMarshalText (r : RegexpM) : List Nat := r.pattern
def reUnmarshalText (p : List Nat) : RegexpM := compileModel p
def reAppendText (r : RegexpM) (text : List Nat) : List Nat :=
  text ++ r.pattern

theorem regexpAccessors (r : RegexpM) (text : List Nat) :
    reString r = r.pattern ∧ reLongest r = r ∧ reCopy r = r ∧
    reMarshalText r = r.pattern ∧
    reUnmarshalText r.pattern = compileModel r.pattern ∧
    reAppendText r text = text ++ r.pattern ∧
    reLongest (reCopy r) = r := by
  simp [reString, reLongest, reCopy, reMarshalText, reUnmarshalText,
    reAppendText]

def subexpNames : Nat → List (List Nat)
  | 0 => [[]]
  | n + 1 => subexpNames n ++ [[]]

theorem subexpNames_spec (n : Nat) :
    (subexpNames n).length = n + 1 ∧
    ∀ x ∈ subexpNames n, x = [] := by
  induction n with
  | zero => simp [subexpNames]
  | succ n ih =>
    obtain ⟨hlen, hempty⟩ := ih
    constructor
    · simp [subexpNames, hlen]
    · intro x hx
      simp only [subexpNames, List.mem_append, List.mem_singleton] at hx
      rcases hx with hx | rfl
      · exact hempty x hx
      · rfl

def subexpIndex (name : List Nat) : Int :=
  if name = [] then 0 else -1

theorem subexpIndex_iff (name : List Nat) :
    (subexpIndex name = 0 ↔ name = []) ∧
    (subexpIndex name = -1 ↔ name ≠ []) := by
  by_cases h : name = []
  · simp [subexpIndex, h]
  · simp [subexpIndex, h]

def isNameChar (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨
    (97 ≤ c ∧ c ≤ 122) ∨ c = 95)

def splitName : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
    if isNameChar c then
      let r := splitName cs
      (c :: r.1, r.2)
    else ([], c :: cs)

def digitsValAux : Nat → List Nat → Option Nat
  | acc, [] => some acc
  | acc, c :: cs =>
    if 48 ≤ c ∧ c ≤ 57 then
      digitsValAux (acc * 10 + (c - 48)) cs
    else none

def digitsVal : List Nat → Option Nat
  | [] => none
  | c :: cs =>
    if 48 ≤ c ∧ c ≤ 57 then digitsValAux 0 (c :: cs) else none

def expandString (m : List (List Nat)) : List Nat → List Nat
  | [] => []
  | [36] => [36]
  | 36 :: 36 :: rest => 36 :: expandString m rest
  | 36 :: rest =>
    let p := splitName rest
    let repl :=
      if p.1 = [] then
        match m with
        | [] => []
        | x :: _ => x
      else
        match digitsVal p.1 with
        | some n =>
          match m[n]? with
          | some x => x
          | none => []
        | none => []
    repl ++ expandString m p.2
  | c :: rest => c :: expandString m rest
termination_by t => t.length
decreasing_by
  all_goals
    have hle : ∀ l : List Nat, (splitName l).2.length ≤ l.length := by
      intro l
      induction l with
      | nil => simp [splitName]
      | cons c cs ih =>
        unfold splitName
        by_cases h : isNameChar c = true
        · rw [ite_eq_left h]
          dsimp only
          exact Nat.le_succ_of_le ih
        · rw [ite_eq_right h]
          simp only [List.length_cons]
          omega
    simp only [List.length_cons]
    have h := hle rest
    omega

theorem expandString_plain (m : List (List Nat)) (t : List Nat)
    (h : 36 ∉ t) : expandString m t = t := by
  induction t with
  | nil => simp [expandString]
  | cons c cs ih =>
    have hc : c ≠ 36 := by intro hc; exact h (by simp [hc])
    have hcs : 36 ∉ cs := by
      intro hx; exact h (List.mem_cons_of_mem c hx)
    simp [expandString, hc, ih hcs]

theorem expandString_dollar_dollar (m : List (List Nat))
    (rest : List Nat) :
    expandString m (36 :: 36 :: rest) =
      36 :: expandString m rest := by
  simp [expandString]

theorem expandString_empty_name (a : List Nat) (as : List (List Nat))
    (x : Nat) (rest : List Nat)
    (hname : isNameChar x = false) (hx : x ≠ 36) :
    expandString (a :: as) (36 :: x :: rest) =
      a ++ expandString (a :: as) (x :: rest) := by
  have hnot : ¬ isNameChar x = true := by simp [hname]
  simp [expandString, hx, splitName, hnot]

end GoRegexp

/-! ## `goconstraint.x` — constraint nodes, versions, build lines -/

namespace GoConstraint

inductive CNode where
  | tag (name : List Nat)
  | not (x : CNode)
  | and (x y : CNode)
  | or (x y : CNode)

def cIsLiteral : CNode → Bool
  | .tag _ => true
  | .not (.tag _) => true
  | _ => false

theorem isLiteral_spec (x : CNode) :
    cIsLiteral x = true ↔
      (∃ t, x = .tag t) ∨ (∃ t, x = .not (.tag t)) := by
  cases x with
  | tag t => simp [cIsLiteral]
  | not y =>
    cases y <;> simp [cIsLiteral]
  | and l r => simp [cIsLiteral]
  | or l r => simp [cIsLiteral]

def tagChar (c : Nat) : Bool :=
  decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    (48 ≤ c ∧ c ≤ 57) ∨ c = 95 ∨ c = 46)

def isValidTag (w : List Nat) : Bool :=
  !w.isEmpty && w.all tagChar

theorem isValidTag_spec :
    (∀ w, isValidTag w = true ↔
      w ≠ [] ∧ ∀ c ∈ w, tagChar c = true) ∧
    isValidTag (strC "linux") = true ∧
    isValidTag (strC "amd64") = true ∧
    isValidTag (strC "go1.21_x") = true ∧
    isValidTag (strC "") = false ∧
    isValidTag (strC "a-b") = false ∧
    isValidTag (strC "a b") = false := by
  constructor
  · intro w
    unfold isValidTag
    cases w with
    | nil => simp
    | cons c cs => simp [List.all_eq_true]
  · decide

def opPrec (op : List Nat) : Nat :=
  if op = strC "||" then 1
  else if op = strC "&&" then 2
  else 3

def combine (op : List Nat) (l r : CNode) : CNode :=
  if op = strC "&&" then .and l r else .or l r

theorem constraintOp_laws (op : List Nat) (l r : CNode) :
    (op = strC "||" → opPrec op = 1) ∧
    (op ≠ strC "||" → op = strC "&&" → opPrec op = 2) ∧
    (op ≠ strC "||" → op ≠ strC "&&" → opPrec op = 3) ∧
    (op = strC "&&" → combine op l r = .and l r) ∧
    (op ≠ strC "&&" → combine op l r = .or l r) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h1
    unfold opPrec
    rw [ite_eq_left h1]
  · intro h1 h2
    unfold opPrec
    rw [ite_eq_right h1]
    rw [ite_eq_left h2]
  · intro h1 h2
    unfold opPrec
    rw [ite_eq_right h1, ite_eq_right h2]
  · intro h
    unfold combine
    rw [ite_eq_left h]
  · intro h
    unfold combine
    rw [ite_eq_right h]

def cEval (ok : List Nat → Bool) : CNode → Bool
  | .tag t => ok t
  | .not x => !(cEval ok x)
  | .and x y => cEval ok x && cEval ok y
  | .or x y => cEval ok x || cEval ok y

def pushNot : CNode → Bool → CNode
  | .tag t, true => .not (.tag t)
  | .tag t, false => .tag t
  | .not x, neg => pushNot x (!neg)
  | .and l r, neg =>
    let l' := pushNot l neg
    let r' := pushNot r neg
    if neg then .or l' r' else .and l' r'
  | .or l r, neg =>
    let l' := pushNot l neg
    let r' := pushNot r neg
    if neg then .and l' r' else .or l' r'

theorem eval_pushNot (ok : List Nat → Bool) (x : CNode) (neg : Bool) :
    cEval ok (pushNot x neg) =
      if neg then !(cEval ok x) else cEval ok x := by
  induction x generalizing neg with
  | tag t =>
    cases neg <;> simp [pushNot, cEval]
  | not y ih =>
    cases neg <;> simp [pushNot, cEval, ih]
  | and l r ihl ihr =>
    cases neg <;> simp [pushNot, cEval, ihl, ihr]
  | or l r ihl ihr =>
    cases neg <;> simp [pushNot, cEval, ihl, ihr]

def splitOr : CNode → List CNode
  | .or l r => splitOr l ++ splitOr r
  | x => [x]

def splitAnd : CNode → List CNode
  | .and l r => splitAnd l ++ splitAnd r
  | x => [x]

theorem eval_splitOr_iff (ok : List Nat → Bool) (x : CNode) :
    cEval ok x = true ↔
      ∃ y ∈ splitOr x, cEval ok y = true := by
  induction x with
  | tag t => simp [splitOr, cEval]
  | not y ih => simp [splitOr, cEval]
  | and l r _ _ => simp [splitOr, cEval]
  | or l r ihl ihr =>
    simp only [splitOr, cEval, Bool.or_eq_true, List.mem_append]
    constructor
    · intro h
      rcases h with h | h
      · rcases ihl.mp h with ⟨y, hy, he⟩
        exact ⟨y, Or.inl hy, he⟩
      · rcases ihr.mp h with ⟨y, hy, he⟩
        exact ⟨y, Or.inr hy, he⟩
    · rintro ⟨y, hy | hy, he⟩
      · exact Or.inl (ihl.mpr ⟨y, hy, he⟩)
      · exact Or.inr (ihr.mpr ⟨y, hy, he⟩)

theorem eval_splitAnd_iff (ok : List Nat → Bool) (x : CNode) :
    cEval ok x = true ↔
      ∀ y ∈ splitAnd x, cEval ok y = true := by
  induction x with
  | tag t => simp [splitAnd, cEval]
  | not y ih => simp [splitAnd, cEval]
  | and l r ihl ihr =>
    simp only [splitAnd, cEval, Bool.and_eq_true, List.mem_append]
    constructor
    · intro h y hy
      rcases h with ⟨hl, hr⟩
      rcases hy with hy | hy
      · exact ihl.mp hl y hy
      · exact ihr.mp hr y hy
    · intro h
      exact ⟨ihl.mpr (fun y hy => h y (Or.inl hy)),
             ihr.mpr (fun y hy => h y (Or.inr hy))⟩
  | or l r _ _ => simp [splitAnd, cEval]

def digitNat (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def allDigits : List Nat → Bool
  | [] => true
  | c :: cs => digitNat c && allDigits cs

def digitsAcc : Nat → List Nat → Nat
  | acc, [] => acc
  | acc, c :: cs => digitsAcc (acc * 10 + (c - 48)) cs

def parseVersionDigits : List Nat → Int
  | [] => -1
  | c :: cs =>
    if digitNat c then
      if c = 48 then (if cs = [] then 0 else -1)
      else if allDigits cs then Int.ofNat (digitsAcc 0 (c :: cs))
      else -1
    else -1

def tagGo1 : List Nat := strC "go1"
def tagGo1Prefix : List Nat := strC "go1."

def tagVersion (tag : List Nat) : Int :=
  if tag = tagGo1 then 0
  else if tag.length > tagGo1Prefix.length ∧
      tag.take tagGo1Prefix.length = tagGo1Prefix then
    parseVersionDigits (tag.drop tagGo1Prefix.length)
  else -1

theorem tagVersion_examples :
    tagVersion (strC "go1") = 0 ∧
    tagVersion (strC "go1.21") = 21 ∧
    tagVersion (strC "go1.0") = 0 ∧
    tagVersion (strC "go1.01") = -1 ∧
    tagVersion (strC "go1.x") = -1 ∧
    tagVersion (strC "go2.0") = -1 := by
  decide

def minVersion : CNode → Int → Int
  | .tag t, sign => if sign < 0 then -1 else tagVersion t
  | .not x, sign => minVersion x (-sign)
  | .and l r, sign =>
    let a := minVersion l sign
    let b := minVersion r sign
    if sign < 0 then min a b else max a b
  | .or l r, sign =>
    let a := minVersion l sign
    let b := minVersion r sign
    if sign < 0 then max a b else min a b

theorem minVersion_spec (l r : CNode) (t : List Nat) :
    (∀ sign, minVersion (.not l) sign = minVersion l (-sign)) ∧
    (∀ sign, minVersion (.not (.not l)) sign = minVersion l sign) ∧
    (∀ sign, 0 < sign → minVersion (.tag t) sign = tagVersion t) ∧
    (∀ sign, sign < 0 → minVersion (.tag t) sign = -1) ∧
    minVersion (.and l r) 1 = max (minVersion l 1) (minVersion r 1) ∧
    minVersion (.or l r) 1 = min (minVersion l 1) (minVersion r 1) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro sign; simp [minVersion]
  · intro sign; simp [minVersion]
  · intro sign h
    unfold minVersion
    have hnot : ¬ sign < 0 := by omega
    rw [ite_eq_right hnot]
  · intro sign h
    unfold minVersion
    rw [ite_eq_left h]
  · simp [minVersion]
  · simp [minVersion]

def goVersion (x : CNode) : List Nat :=
  let v := minVersion x 1
  if v < 0 then []
  else if v = 0 then strC "go1"
  else strC "go1." ++ intDigits v

theorem goVersion_examples :
    goVersion (.tag (strC "go1.21")) = strC "go1.21" ∧
    goVersion (.tag (strC "go1")) = strC "go1" ∧
    goVersion (.tag (strC "linux")) = [] ∧
    goVersion (.not (.not (.tag (strC "go1.20")))) = strC "go1.20" ∧
    goVersion (.or (.tag (strC "go1.18")) (.tag (strC "go1.20"))) =
      strC "go1.18" ∧
    goVersion (.and (.tag (strC "go1.18")) (.tag (strC "go1.20"))) =
      strC "go1.20" := by
  decide

def stripTrailNl (line : List Nat) : List Nat :=
  match line.reverse with
  | 10 :: rest => rest.reverse
  | _ => line

def goBuildPrefix : List Nat := strC "//go:build"

def isGoBuildLine (line : List Nat) : Bool :=
  let text := stripTrailNl line
  if 10 ∈ text then false
  else if startsWithL goBuildPrefix text then
    if text.length = goBuildPrefix.length then true
    else match text[goBuildPrefix.length]? with
      | some c => c = 32 ∨ c = 9 ∨ c = 13
      | none => false
  else false

def plusBuildPrefix : List Nat := strC "+build"

def skipSpacesTabs : List Nat → List Nat
  | [] => []
  | c :: cs =>
    if c = 32 ∨ c = 9 then skipSpacesTabs cs else c :: cs

def isPlusBuildLine (line : List Nat) : Bool :=
  let text := stripTrailNl line
  if 10 ∈ text then false
  else
    match text with
    | 47 :: 47 :: rest =>
      let afterSlash := skipSpacesTabs rest
      if startsWithL plusBuildPrefix afterSlash then
        if afterSlash.length = plusBuildPrefix.length then true
        else match afterSlash[plusBuildPrefix.length]? with
          | some c => c = 32 ∨ c = 9 ∨ c = 13
          | none => false
      else false
    | _ => false

theorem buildLine_spec :
    (isGoBuildLine (strC "//go:build") = true ∧
    isGoBuildLine (strC "//go:build linux") = true ∧
    isGoBuildLine (strC "//go:build\tamd64") = true ∧
    isGoBuildLine (strC "//go:build linux\n") = true ∧
    isGoBuildLine (strC "//go:buildx") = false ∧
    isGoBuildLine (strC " //go:build linux") = false ∧
    isGoBuildLine (strC "//go:build\nlinux") = false ∧
    isPlusBuildLine (strC "//+build") = true ∧
    isPlusBuildLine (strC "// +build linux") = true ∧
    isPlusBuildLine (strC "//\t+build linux amd64\n") = true ∧
    isPlusBuildLine (strC "// +buildx") = false ∧
    isPlusBuildLine (strC "// build +build") = false ∧
    isPlusBuildLine (strC "/+build") = false) ∧
    (∀ line, 10 ∈ stripTrailNl line →
      isGoBuildLine line = false ∧ isPlusBuildLine line = false) := by
  constructor
  · decide
  · intro line h
    unfold isGoBuildLine isPlusBuildLine
    simp [h]

end GoConstraint

end XDesign.Stdlib.CompatGoMoreB
