/-
  XDesign.Stdlib.CompatGo2
  ------------------------
  Lean 4 models and machine-checked contracts for deterministic pure helpers
  in X's Go compatibility layer (`stdlib/ext/compat-go/*.x`):

    goast, gobx, godoc, goembed, goexpvar, goextra, gofmtsrc, gofmtx,
    gofstest, goimporter, goiotest, goiter, golog, goparser, goprinter,
    goquick, gorand, gorand2, goreflect, goregexp, goscan, goscanner,
    goslogtest, gostructs, gosym, gotmpl, gotoken, gotparse, gotypes,
    gounique, goversion, goweak

  Strings/bytes are modelled as `List Nat` of code units/bytes, matching the
  ASCII/byte view used across the compatibility layer.  Where X uses runtime
  stores, maps or 64-bit two's-complement bit patterns, the model uses small
  pure inductive/functional abstractions documented at each namespace.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.CompatGo2

/-! ## Shared helpers: strings, base-256 bytes, fixed-width masks -/

/-- Convert a Lean string literal to a list of code points for examples. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-- Little-endian base-256 accumulator (mirror of byte-wise decode loops). -/
def fromBase256 : List Nat → Nat
  | [] => 0
  | b :: bs => (b % 256) + 256 * fromBase256 bs

/-- Fixed-width little-endian base-256 expansion (low byte first). -/
def toBase256Aux : Nat → Nat → List Nat
  | _, 0 => []
  | n, k + 1 => (n % 256) :: toBase256Aux (n / 256) k

theorem fromBase256_toBase256Aux (n k : Nat) :
    fromBase256 (toBase256Aux n k) = n % 256 ^ k := by
  induction k generalizing n with
  | zero =>
    simp only [toBase256Aux, fromBase256]
    exact (Nat.mod_one n).symm
  | succ k ih =>
    calc fromBase256 (toBase256Aux n (k + 1))
        = n % 256 + 256 * (n / 256 % 256 ^ k) := by
          simp only [toBase256Aux, fromBase256, ih]
          rw [Nat.mod_eq_of_lt (Nat.mod_lt n (by decide : 0 < 256))]
      _ = n % (256 * 256 ^ k) := by rw [Nat.mod_mul]
      _ = n % 256 ^ (k + 1) := by rw [Nat.pow_succ']

theorem fromBase256_toBase256Aux_val (n k : Nat) (h : n < 256 ^ k) :
    fromBase256 (toBase256Aux n k) = n := by
  rw [fromBase256_toBase256Aux, Nat.mod_eq_of_lt h]

theorem toBase256Aux_length (n k : Nat) : (toBase256Aux n k).length = k := by
  induction k generalizing n with
  | zero => rfl
  | succ k ih => simp [toBase256Aux, ih]

theorem toBase256Aux_mem_lt (n k : Nat) : ∀ b ∈ toBase256Aux n k, b < 256 := by
  induction k generalizing n with
  | zero => simp [toBase256Aux]
  | succ k ih =>
    intro b hb
    simp only [toBase256Aux, List.mem_cons] at hb
    rcases hb with rfl | hb
    · exact Nat.mod_lt _ (by decide)
    · exact ih (n / 256) b hb

/-- Big-endian fixed-width base-256 expansion (high byte first). -/
def writeBase256BE (v k : Nat) : List Nat := (toBase256Aux v k).reverse

/-- Read a big-endian byte list. -/
def readBase256BE (bs : List Nat) : Nat := fromBase256 bs.reverse

theorem readBase256BE_writeBase256BE (v k : Nat) (h : v < 256 ^ k) :
    readBase256BE (writeBase256BE v k) = v := by
  unfold readBase256BE writeBase256BE
  rw [List.reverse_reverse]
  exact fromBase256_toBase256Aux_val v k h

theorem writeBase256BE_length (v k : Nat) :
    (writeBase256BE v k).length = k := by
  unfold writeBase256BE
  rw [List.length_reverse, toBase256Aux_length]

theorem writeBase256BE_mem_lt (v k : Nat) :
    ∀ b ∈ writeBase256BE v k, b < 256 := by
  unfold writeBase256BE
  intro b hb
  exact toBase256Aux_mem_lt v k b (List.mem_reverse.mp hb)

/-- Mask range lemma used by power-of-two branches of rand draw helpers. -/
theorem and_mask_lt (x k : Nat) : x &&& (2 ^ k - 1) < 2 ^ k := by
  apply Nat.and_lt_two_pow
  have : (0 : Nat) < 2 ^ k := Nat.pow_pos (by decide)
  omega

/-- Append-with-separator model (used by several formatting helpers). -/
def joinWith (sep : List Nat) : List (List Nat) → List Nat
  | [] => []
  | [x] => x
  | x :: y :: rest => x ++ sep ++ joinWith sep (y :: rest)

theorem joinWith_nil (sep : List Nat) : joinWith sep [] = [] := rfl

theorem joinWith_single (sep x : List Nat) : joinWith sep [x] = x := rfl

theorem joinWith_cons_cons (sep x y : List Nat) (rest : List (List Nat)) :
    joinWith sep (x :: y :: rest) = x ++ sep ++ joinWith sep (y :: rest) := rfl

/-! ## `gotoken.x` — tokens, precedence, line tables, FileSet -/

namespace GoToken

def tokenIsLiteral (tok : Int) : Bool := decide (tok > 3 ∧ tok < 10)

def tokenIsOperator (tok : Int) : Bool :=
  decide ((tok > 11 ∧ tok < 59) ∨ tok = 88)

def tokenIsKeyword (tok : Int) : Bool := decide (tok > 60 ∧ tok < 86)

theorem tokenIsLiteral_iff (tok : Int) :
    tokenIsLiteral tok = true ↔ 4 ≤ tok ∧ tok ≤ 9 := by
  unfold tokenIsLiteral
  simp only [decide_eq_true_eq]
  omega

theorem tokenIsOperator_iff (tok : Int) :
    tokenIsOperator tok = true ↔ (12 ≤ tok ∧ tok ≤ 58) ∨ tok = 88 := by
  unfold tokenIsOperator
  simp only [decide_eq_true_eq]
  omega

theorem tokenIsKeyword_iff (tok : Int) :
    tokenIsKeyword tok = true ↔ 61 ≤ tok ∧ tok ≤ 85 := by
  unfold tokenIsKeyword
  simp only [decide_eq_true_eq]
  omega

theorem literal_operator_keyword_disjoint (tok : Int) :
    ¬ (tokenIsLiteral tok = true ∧ tokenIsOperator tok = true) ∧
    ¬ (tokenIsLiteral tok = true ∧ tokenIsKeyword tok = true) ∧
    ¬ (tokenIsOperator tok = true ∧ tokenIsKeyword tok = true) := by
  unfold tokenIsLiteral tokenIsOperator tokenIsKeyword
  simp only [decide_eq_true_eq]
  omega

/-- Precedence table of `gotoken_token_precedence`. -/
def tokenPrecedence (tok : Int) : Int :=
  if tok = 35 then 1
  else if tok = 34 then 2
  else if tok = 39 ∨ tok = 44 ∨ tok = 40 ∨ tok = 45 ∨ tok = 41 ∨ tok = 46 then 3
  else if tok = 12 ∨ tok = 13 ∨ tok = 18 ∨ tok = 19 then 4
  else if tok = 14 ∨ tok = 15 ∨ tok = 16 ∨ tok = 20 ∨ tok = 21 ∨ tok = 17 ∨ tok = 22 then 5
  else 0

theorem precedence_lor : tokenPrecedence 35 = 1 := by decide
theorem precedence_land : tokenPrecedence 34 = 2 := by decide
theorem precedence_cmp : tokenPrecedence 39 = 3 ∧ tokenPrecedence 44 = 3 ∧
    tokenPrecedence 40 = 3 ∧ tokenPrecedence 45 = 3 ∧
    tokenPrecedence 41 = 3 ∧ tokenPrecedence 46 = 3 := by decide
theorem precedence_add : tokenPrecedence 12 = 4 ∧ tokenPrecedence 13 = 4 ∧
    tokenPrecedence 18 = 4 ∧ tokenPrecedence 19 = 4 := by decide
theorem precedence_mul : tokenPrecedence 14 = 5 ∧ tokenPrecedence 15 = 5 ∧
    tokenPrecedence 16 = 5 ∧ tokenPrecedence 20 = 5 ∧ tokenPrecedence 21 = 5 ∧
    tokenPrecedence 17 = 5 ∧ tokenPrecedence 22 = 5 := by decide
theorem precedence_other (tok : Int) (h : tok = 0) :
    tokenPrecedence tok = 0 := by subst tok; decide

theorem precedence_bounds (tok : Int) :
    0 ≤ tokenPrecedence tok ∧ tokenPrecedence tok ≤ 5 := by
  unfold tokenPrecedence
  repeat (first | split | omega)

def fixOffset (size offset : Int) : Int :=
  if offset < 0 then 0 else if offset > size then size else offset

theorem fixOffset_neg (size offset : Int) (h : offset < 0) :
    fixOffset size offset = 0 := by
  simp [fixOffset, h]

theorem fixOffset_over (size offset : Int) (h0 : 0 ≤ offset) (h : offset > size) :
    fixOffset size offset = size := by
  have h1 : ¬ offset < 0 := by omega
  simp [fixOffset, h1, h]

theorem fixOffset_in (size offset : Int) (h0 : 0 ≤ offset) (h1 : offset ≤ size) :
    fixOffset size offset = offset := by
  have hneg : ¬ offset < 0 := by omega
  have hgt : ¬ offset > size := by omega
  simp [fixOffset, hneg, hgt]

theorem fixOffset_bounds (size offset : Int) (hs : 0 ≤ size) :
    0 ≤ fixOffset size offset ∧ fixOffset size offset ≤ size := by
  unfold fixOffset
  by_cases h1 : offset < 0
  · simp [h1]; omega
  · by_cases h2 : offset > size
    · simp [h1, h2]; omega
    · simp [h1, h2]; omega

theorem fixOffset_idempotent (size offset : Int) (hs : 0 ≤ size) :
    fixOffset size (fixOffset size offset) = fixOffset size offset := by
  have hb := fixOffset_bounds size offset hs
  exact fixOffset_in size _ hb.1 hb.2

theorem fileOffset_roundtrip (base size offset : Int)
    (h0 : 0 ≤ offset) (h1 : offset ≤ size) :
    fixOffset size ((base + offset) - base) = offset := by
  have hx : (base + offset) - base = offset := by omega
  rw [hx]
  exact fixOffset_in size offset h0 h1

/-- Validate line starts as `gotoken_file_set_lines`: strictly increasing and
    each less than the file size. -/
def linesValidAux (size : Nat) : Option Nat → List Nat → Bool
  | _, [] => true
  | none, x :: xs => decide (x < size) && linesValidAux size (some x) xs
  | some p, x :: xs => decide (p < x ∧ x < size) && linesValidAux size (some x) xs

def linesValid (size : Nat) (lines : List Nat) : Bool :=
  linesValidAux size none lines

def setLines (size : Nat) (lines : List Nat) : Option (List Nat) :=
  if linesValid size lines then some lines else none

theorem setLines_ok_iff (size : Nat) (lines out : List Nat) :
    setLines size lines = some out ↔ linesValid size lines = true ∧ out = lines := by
  unfold setLines
  by_cases h : linesValid size lines = true
  · rw [if_pos h]
    constructor
    · intro ho
      exact ⟨h, (Option.some.inj ho).symm⟩
    · rintro ⟨_, rfl⟩
      rfl
  · have hf : linesValid size lines = false := by
      cases hb : linesValid size lines <;> simp_all
    rw [if_neg (by simp [hf])]
    constructor
    · intro hnone
      cases hnone
    · rintro ⟨hv, _⟩
      exact absurd hv h

theorem linesValid_cons_boundary (size : Nat) (a b : Nat) (rest : List Nat)
    (h : linesValid size (a :: b :: rest) = true) : a < b ∧ b < size := by
  unfold linesValid at h
  rw [linesValidAux, Bool.and_eq_true] at h
  have h2 := h.2
  rw [linesValidAux, Bool.and_eq_true, decide_eq_true_eq] at h2
  exact h2.1

theorem linesValid_first_bound (size : Nat) (a : Nat) (rest : List Nat)
    (h : linesValid size (a :: rest) = true) : a < size := by
  unfold linesValid at h
  rw [linesValidAux, Bool.and_eq_true, decide_eq_true_eq] at h
  exact h.1

/-- `gotoken_file_add_line` conditional append. -/
def linesLastOk (lines : List Nat) (offset : Nat) : Bool :=
  match lines.getLast? with
    | none => true
    | some p => decide (p < offset)

def addLine (size : Nat) (lines : List Nat) (offset : Nat) : List Nat :=
  if linesLastOk lines offset && decide (offset < size) then lines ++ [offset] else lines

theorem addLine_length (size : Nat) (lines : List Nat) (offset : Nat) :
    (addLine size lines offset).length = lines.length ∨
    (addLine size lines offset).length = lines.length + 1 := by
  unfold addLine
  by_cases hc : (linesLastOk lines offset && decide (offset < size)) = true
  · simp [hc]
  · simp [hc]

theorem addLine_offset_lt (size : Nat) (lines : List Nat) (offset : Nat)
    (h : (addLine size lines offset).length = lines.length + 1) :
    offset < size := by
  unfold addLine at h
  by_cases hc : (linesLastOk lines offset && decide (offset < size)) = true
  · rw [if_pos hc] at h
    simp only [List.length_append, List.length_singleton] at h
    have hdec : decide (offset < size) = true := (Bool.and_eq_true _ _ |>.mp hc).2
    exact of_decide_eq_true hdec
  · rw [if_neg hc] at h
    simp at h

theorem addLine_ge_size_noop (size : Nat) (lines : List Nat) (offset : Nat)
    (h : size ≤ offset) : addLine size lines offset = lines := by
  unfold addLine
  have hnot : ¬ (linesLastOk lines offset && decide (offset < size)) = true := by
    intro hc
    have hdec : decide (offset < size) = true := (Bool.and_eq_true _ _ |>.mp hc).2
    have : offset < size := of_decide_eq_true hdec
    omega
  rw [if_neg hnot]

/-- FileSet base allocation after adding a file of `size` bytes. -/
def addFileBase (base size : Nat) : Nat := base + size + 1

theorem fileset_add_advances (base size : Nat) :
    addFileBase base size = base + size + 1 ∧ base + size < addFileBase base size := by
  unfold addFileBase
  constructor <;> omega

theorem fileset_new_base (filesetBase size : Nat) :
    addFileBase filesetBase size > filesetBase := by
  unfold addFileBase; omega

/-! ### Token-name table, keyword lookup and identifier checks -/

def tokenNamesL : List (List Nat) :=
  [ strC "ILLEGAL", strC "EOF", strC "COMMENT", [], strC "IDENT",
    strC "INT", strC "FLOAT", strC "IMAG", strC "CHAR", strC "STRING",
    [], [], strC "+", strC "-", strC "*", strC "/",
    strC "%", strC "&", strC "|", strC "^", strC "<<", strC ">>",
    strC "&^", strC "+=", strC "-=", strC "*=", strC "/=", strC "%=",
    strC "&=", strC "|=", strC "^=", strC "<<=", strC ">>=", strC "&^=",
    strC "&&", strC "||", strC "<-", strC "++", strC "--", strC "==",
    strC "<", strC ">", strC "=", strC "!", strC "!=", strC "<=",
    strC ">=", strC ":=", strC "...", strC "(", strC "[", strC "{{",
    strC ",", strC ".", strC ")", strC "]", strC "}}", strC ";",
    strC ":", [], [], strC "break", strC "case", strC "chan",
    strC "const", strC "continue", strC "default", strC "defer",
    strC "else", strC "fallthrough", strC "for", strC "func",
    strC "go", strC "goto", strC "if", strC "import",
    strC "interface", strC "map", strC "package", strC "range",
    strC "return", strC "select", strC "struct", strC "switch",
    strC "type", strC "var", [], [], strC "~" ]

theorem tokenNamesL_length : tokenNamesL.length = 89 := rfl

def tokenNameL (tok : Int) : Option (List Nat) :=
  if 0 ≤ tok ∧ tok < 89 then
    match tokenNamesL[tok.toNat]? with
    | some n => if n = [] then none else some n
    | none => none
  else none

def tokenStringL (tok : Int) : List Nat :=
  match tokenNameL tok with
  | some n => n
  | none => strC ("token(" ++ toString tok ++ ")")

theorem tokenNameL_oob (tok : Int) (h : tok < 0 ∨ tok ≥ 89) :
    tokenNameL tok = none := by
  unfold tokenNameL
  have hnot : ¬ (0 ≤ tok ∧ tok < 89) := by omega
  simp [hnot]

theorem tokenNameL_examples :
    tokenNameL 0 = some (strC "ILLEGAL") ∧
    tokenNameL 1 = some (strC "EOF") ∧
    tokenNameL 4 = some (strC "IDENT") ∧
    tokenNameL 12 = some (strC "+") ∧
    tokenNameL 48 = some (strC "...") ∧
    tokenNameL 51 = some (strC "{{") ∧
    tokenNameL 56 = some (strC "}}") ∧
    tokenNameL 61 = some (strC "break") ∧
    tokenNameL 85 = some (strC "var") ∧
    tokenNameL 88 = some (strC "~") ∧
    tokenNameL 3 = none ∧
    tokenNameL 11 = none ∧
    tokenNameL 60 = none ∧
    tokenNameL 86 = none ∧
    tokenNameL 87 = none ∧
    tokenNameL 89 = none ∧
    tokenNameL (-1) = none := by decide

theorem tokenStringL_examples :
    tokenStringL 0 = strC "ILLEGAL" ∧
    tokenStringL 51 = strC "{{" ∧
    tokenStringL 56 = strC "}}" ∧
    tokenStringL 61 = strC "break" ∧
    tokenStringL 88 = strC "~" := by decide

def keywordTable : List (List Nat × Int) :=
  [ (strC "break", 61), (strC "case", 62), (strC "chan", 63),
    (strC "const", 64), (strC "continue", 65), (strC "default", 66),
    (strC "defer", 67), (strC "else", 68), (strC "fallthrough", 69),
    (strC "for", 70), (strC "func", 71), (strC "go", 72),
    (strC "goto", 73), (strC "if", 74), (strC "import", 75),
    (strC "interface", 76), (strC "map", 77), (strC "package", 78),
    (strC "range", 79), (strC "return", 80), (strC "select", 81),
    (strC "struct", 82), (strC "switch", 83), (strC "type", 84),
    (strC "var", 85) ]

theorem keywordTable_length : keywordTable.length = 25 := rfl

def tokenLookupL (ident : List Nat) : Int :=
  match keywordTable.find? (fun p => decide (p.1 = ident)) with
  | some p => p.2
  | none => 4

theorem tokenLookupL_examples :
    tokenLookupL (strC "break") = 61 ∧
    tokenLookupL (strC "case") = 62 ∧
    tokenLookupL (strC "chan") = 63 ∧
    tokenLookupL (strC "const") = 64 ∧
    tokenLookupL (strC "continue") = 65 ∧
    tokenLookupL (strC "default") = 66 ∧
    tokenLookupL (strC "defer") = 67 ∧
    tokenLookupL (strC "else") = 68 ∧
    tokenLookupL (strC "fallthrough") = 69 ∧
    tokenLookupL (strC "for") = 70 ∧
    tokenLookupL (strC "func") = 71 ∧
    tokenLookupL (strC "go") = 72 ∧
    tokenLookupL (strC "goto") = 73 ∧
    tokenLookupL (strC "if") = 74 ∧
    tokenLookupL (strC "import") = 75 ∧
    tokenLookupL (strC "interface") = 76 ∧
    tokenLookupL (strC "map") = 77 ∧
    tokenLookupL (strC "package") = 78 ∧
    tokenLookupL (strC "range") = 79 ∧
    tokenLookupL (strC "return") = 80 ∧
    tokenLookupL (strC "select") = 81 ∧
    tokenLookupL (strC "struct") = 82 ∧
    tokenLookupL (strC "switch") = 83 ∧
    tokenLookupL (strC "type") = 84 ∧
    tokenLookupL (strC "var") = 85 := by decide

theorem tokenLookupL_nonkeyword_examples :
    tokenLookupL (strC "foo") = 4 ∧
    tokenLookupL [] = 4 ∧
    tokenLookupL (strC "_") = 4 ∧
    tokenLookupL (strC "Break") = 4 ∧
    tokenLookupL (strC "go1") = 4 ∧
    tokenLookupL (strC "int") = 4 := by decide

def isKeywordNameL (name : List Nat) : Bool :=
  decide (tokenLookupL name ≠ 4)

theorem isKeywordNameL_examples :
    isKeywordNameL (strC "break") = true ∧
    isKeywordNameL (strC "func") = true ∧
    isKeywordNameL (strC "go") = true ∧
    isKeywordNameL (strC "foo") = false ∧
    isKeywordNameL [] = false := by decide

def isExportedL : List Nat → Bool
  | [] => false
  | c :: _ => decide (65 ≤ c ∧ c ≤ 90)

theorem isExportedL_nil : isExportedL [] = false := rfl

theorem isExportedL_cons_iff (c : Nat) (rest : List Nat) :
    isExportedL (c :: rest) = true ↔ 65 ≤ c ∧ c ≤ 90 := by
  simp [isExportedL]

theorem isExportedL_examples :
    isExportedL (strC "Foo") = true ∧
    isExportedL (strC "foo") = false ∧
    isExportedL (strC "Z") = true ∧
    isExportedL (strC "9") = false ∧
    isExportedL [] = false := by decide

end GoToken

/-! ## `goscanner.x` — character predicates, operator scanning, error list -/

namespace GoScanner

def isDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def isHex (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102))

theorem isDigit_iff (c : Nat) : isDigit c = true ↔ 48 ≤ c ∧ c ≤ 57 := by
  unfold isDigit; simp

theorem isHex_iff (c : Nat) :
    isHex c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102) := by
  unfold isHex; simp

theorem isDigit_implies_isHex (c : Nat) (h : isDigit c = true) : isHex c = true := by
  rw [isDigit_iff] at h
  rw [isHex_iff]
  omega

/-- Model of `goscanner_is_ident_start` / `_continue` for ASCII codes, with the
    letter predicate left abstract via `isLetter`. -/
def isIdentStart (isLetter : Nat → Bool) (c : Nat) : Bool :=
  isLetter c || decide (c = 95)

def isIdentContinue (isLetter : Nat → Bool) (c : Nat) : Bool :=
  isLetter c || isDigit c || decide (c = 95)

theorem identStart_underscore (isLetter : Nat → Bool) :
    isIdentStart isLetter 95 = true := by simp [isIdentStart]

theorem identStart_digit_false (isLetter : Nat → Bool)
    (hl : isLetter 48 = false) : isIdentStart isLetter 48 = false := by
  simp [isIdentStart, hl]

theorem identStart_digit_ne_underscore (isLetter : Nat → Bool)
    (hl : isLetter 55 = false) : isIdentStart isLetter 55 = false := by
  simp [isIdentStart, hl]

theorem identContinue_digit (isLetter : Nat → Bool) (c : Nat)
    (h : isDigit c = true) : isIdentContinue isLetter c = true := by
  unfold isIdentContinue
  rw [h]; simp

/-- Scanning of the `+` family: `+`, `++`, `+=`, returning token code and
    number of consumed code units (mirror of `goscanner_scan_operator`). -/
def scanPlus : List Nat → Int × Nat
  | 43 :: 43 :: _ => (37, 2)
  | 43 :: 61 :: _ => (23, 2)
  | 43 :: _ => (12, 1)
  | _ => (0, 0)

theorem scanPlus_inc : scanPlus [43, 43, 1] = (37, 2) := by decide
theorem scanPlus_assign : scanPlus [43, 61, 1] = (23, 2) := by decide
theorem scanPlus_add : scanPlus [43, 40] = (12, 1) := by decide
theorem scanPlus_eof : scanPlus [] = (0, 0) := by decide

/-- Deduplicate error messages preserving the first occurrence
    (mirror of `goscanner_error_list_remove_multiples`). -/
def dedupAux (seen : List (List Nat)) : List (List Nat) → List (List Nat)
  | [] => []
  | x :: xs =>
    if decide (x ∈ seen) then dedupAux seen xs
    else x :: dedupAux (x :: seen) xs

def dedup (l : List (List Nat)) : List (List Nat) := dedupAux [] l

theorem dedupAux_mem_iff (seen l : List (List Nat)) (y : List Nat) :
    y ∈ dedupAux seen l ↔ y ∈ l ∧ y ∉ seen := by
  induction l generalizing seen with
  | nil => simp [dedupAux]
  | cons x xs ih =>
    by_cases hx : x ∈ seen
    · have hd : decide (x ∈ seen) = true := decide_eq_true hx
      simp only [dedupAux, hd, ite_true]
      rw [ih seen]
      constructor
      · rintro ⟨hy, hns⟩
        exact ⟨List.mem_cons_of_mem x hy, hns⟩
      · rintro ⟨hy, hns⟩
        rcases List.mem_cons.mp hy with hyx | hy'
        · exact absurd (by rw [hyx]; exact hx) hns
        · exact ⟨hy', hns⟩
    · have hd : decide (x ∈ seen) = false := by simp [hx]
      simp only [dedupAux, hd, Bool.false_eq_true, ite_false]
      rw [List.mem_cons, ih (x :: seen)]
      simp only [List.mem_cons]
      constructor
      · rintro (rfl | ⟨hy, hns⟩)
        · exact ⟨Or.inl rfl, hx⟩
        · exact ⟨Or.inr hy, fun hs => hns (Or.inr hs)⟩
      · rintro ⟨hy, hns⟩
        rcases hy with rfl | hy'
        · exact Or.inl rfl
        · by_cases hyx : y = x
          · subst hyx; exact Or.inl rfl
          · refine Or.inr ⟨hy', ?_⟩
            intro hmem
            rcases hmem with hxy | hseen
            · exact hyx hxy
            · exact hns hseen

theorem dedup_mem_iff (l : List (List Nat)) (y : List Nat) :
    y ∈ dedup l ↔ y ∈ l := by
  unfold dedup
  rw [dedupAux_mem_iff]
  simp

theorem dedupAux_nodup (seen l : List (List Nat)) :
    (dedupAux seen l).Nodup ∧ ∀ y ∈ dedupAux seen l, y ∉ seen := by
  induction l generalizing seen with
  | nil => simp [dedupAux]
  | cons x xs ih =>
    by_cases hx : x ∈ seen
    · have hd : decide (x ∈ seen) = true := decide_eq_true hx
      simp only [dedupAux, hd, ite_true]
      exact ih seen
    · have hd : decide (x ∈ seen) = false := by simp [hx]
      simp only [dedupAux, hd, Bool.false_eq_true, ite_false]
      have ih' := ih (x :: seen)
      constructor
      · rw [List.nodup_cons]
        constructor
        · intro hmem
          exact (ih'.2 x hmem) List.mem_cons_self
        · exact ih'.1
      · intro y hy
        rcases List.mem_cons.mp hy with rfl | hy'
        · exact hx
        · intro hmem
          exact (ih'.2 y hy') (List.mem_cons_of_mem x hmem)

theorem dedup_nodup (l : List (List Nat)) :
    (dedup l).Nodup := by
  unfold dedup
  exact (dedupAux_nodup [] l).1

theorem dedupAux_length_le (seen l : List (List Nat)) :
    (dedupAux seen l).length ≤ l.length := by
  induction l generalizing seen with
  | nil => simp [dedupAux]
  | cons x xs ih =>
    by_cases hx : x ∈ seen
    · have hd : decide (x ∈ seen) = true := decide_eq_true hx
      simp only [dedupAux, hd, ite_true]
      have := ih seen
      simp only [List.length_cons]
      omega
    · have hd : decide (x ∈ seen) = false := by simp [hx]
      simp only [dedupAux, hd, Bool.false_eq_true, ite_false]
      have := ih (x :: seen)
      simp only [List.length_cons]
      omega

theorem dedup_length_le (l : List (List Nat)) :
    (dedup l).length ≤ l.length := by
  unfold dedup
  exact dedupAux_length_le [] l

end GoScanner

/-! ## `goscan.x` — whitespace bitmask, identifier tests, position updates -/

namespace GoScan

def GO_EOF : Int := -1
def GO_IDENT : Int := -2
def GO_INT : Int := -3
def GO_FLOAT : Int := -4
def GO_CHAR : Int := -5
def GO_STRING : Int := -6
def GO_RAW_STRING : Int := -7
def GO_COMMENT : Int := -8

def GO_SCAN_IDENTS : Int := 4
def GO_SCAN_INTS : Int := 8
def GO_SCAN_FLOATS : Int := 16
def GO_SCAN_CHARS : Int := 32
def GO_SCAN_STRINGS : Int := 64
def GO_SCAN_RAW_STRINGS : Int := 128
def GO_SCAN_COMMENTS : Int := 256
def GO_SKIP_COMMENTS : Int := 512
def GO_TOKENS : Int := 1012

/-- Source `GOSCAN_GO_WHITESPACE = 4294977024`. -/
def GO_WHITESPACE : Nat := 4294977024

def scanWhitespace (code : Nat) : Bool :=
  if code < 63 then (((GO_WHITESPACE >>> code) &&& 1) == 1) else false

theorem whitespace_mask_decomposition :
    GO_WHITESPACE = 2 ^ 9 + 2 ^ 10 + 2 ^ 13 + 2 ^ 32 := by decide

theorem scanWhitespace_tab : scanWhitespace 9 = true := by decide
theorem scanWhitespace_newline : scanWhitespace 10 = true := by decide
theorem scanWhitespace_return : scanWhitespace 13 = true := by decide
theorem scanWhitespace_space : scanWhitespace 32 = true := by decide
theorem scanWhitespace_non_ws : scanWhitespace 0 = false ∧
    scanWhitespace 65 = false ∧ scanWhitespace 122 = false := by decide
theorem scanWhitespace_ge_63 (code : Nat) (h : 63 ≤ code) :
    scanWhitespace code = false := by
  unfold scanWhitespace
  have : ¬ code < 63 := by omega
  simp [this]

/-! `GoTokens` excludes `ScanInts` (numbers are enabled by `ScanFloats` as
    well: the scanner's number branch checks `ScanFloats || ScanInts`). -/
theorem goTokens_bits :
    GO_TOKENS = GO_SCAN_IDENTS + GO_SCAN_FLOATS +
      GO_SCAN_CHARS + GO_SCAN_STRINGS + GO_SCAN_RAW_STRINGS +
      GO_SCAN_COMMENTS + GO_SKIP_COMMENTS := by decide

theorem goTokens_value : GO_TOKENS = 1012 := by decide

theorem goTokens_bit_without_ints :
    ((GO_TOKENS / GO_SCAN_INTS) % 2) = 0 := by decide

/-- Token-advance model of `goscan_next`: newline resets column to 1 and
    increments line; any other character increments column. -/
def nextPos (line column ch : Nat) : Nat × Nat :=
  if ch = 10 then (line + 1, 1) else (line, column + 1)

theorem nextPos_newline (line column : Nat) :
    nextPos line column 10 = (line + 1, 1) := by simp [nextPos]

theorem nextPos_other (line column ch : Nat) (h : ch ≠ 10) :
    nextPos line column ch = (line, column + 1) := by
  simp [nextPos, h]

theorem nextPos_line_monotone (line column ch : Nat) :
    line ≤ (nextPos line column ch).1 := by
  unfold nextPos
  by_cases h : ch = 10 <;> simp [h] <;> omega

theorem nextPos_column_positive (line column ch : Nat) :
    1 ≤ (nextPos line column ch).2 := by
  unfold nextPos
  by_cases h : ch = 10 <;> simp [h] <;> omega

/-- Initial scan offset/column after skipping a UTF-8 BOM (U+FEFF). -/
def initialPos (firstCode : Option Nat) : Nat × Nat :=
  match firstCode with
  | some 65279 => (1, 0)
  | _ => (0, 1)

theorem initialPos_bom : initialPos (some 65279) = (1, 0) := rfl
theorem initialPos_none : initialPos none = (0, 1) := rfl
theorem initialPos_regular : initialPos (some 65) = (0, 1) := rfl

/-- Model of `goscan_token_string` for the special negative tokens. -/
def tokenString (tok : Int) : String :=
  if tok = GO_EOF then "GOSCAN_EOF"
  else if tok = GO_IDENT then "Ident"
  else if tok = GO_INT then "Int"
  else if tok = GO_FLOAT then "Float"
  else if tok = GO_CHAR then "Char"
  else if tok = GO_STRING then "String"
  else if tok = GO_RAW_STRING then "RawString"
  else if tok = GO_COMMENT then "Comment"
  else s!"'{String.singleton (Char.ofNat tok.toNat)}'"

theorem tokenString_eof : tokenString GO_EOF = "GOSCAN_EOF" := by decide
theorem tokenString_ident : tokenString GO_IDENT = "Ident" := by decide

theorem tokenString_special_distinct :
    tokenString GO_EOF ≠ tokenString GO_IDENT ∧
    tokenString GO_IDENT ≠ tokenString GO_INT ∧
    tokenString GO_INT ≠ tokenString GO_FLOAT ∧
    tokenString GO_CHAR ≠ tokenString GO_STRING ∧
    tokenString GO_STRING ≠ tokenString GO_RAW_STRING ∧
    tokenString GO_RAW_STRING ≠ tokenString GO_COMMENT := by decide

end GoScan


/-! ## `goregexp.x` — regex pattern helpers -/

namespace GoRegexp

/-- Reassemble split pieces with the delimiters that separate them. -/
def joinWithSeps : List (List Nat) → List (List Nat) → List Nat
  | [], _ => []
  | p :: ps, [] => p ++ joinWithSeps ps []
  | p :: ps, s :: ss => p ++ s ++ joinWithSeps ps ss

/-- Faithful model of fixed `goregexp_split_string`: for `n > 0` it takes the
    first `n-1` pieces and keeps delimiters in the unsplit remainder; `n = 1`
    returns the whole text reconstructed with its delimiters. -/
def splitKeep (parts seps : List (List Nat)) (n : Int) : List (List Nat) :=
  if n = 0 then []
  else if n < 0 then parts
  else
    let k := n.toNat - 1
    let first := parts.take k
    if k < parts.length then
      first ++ [joinWithSeps (parts.drop k) (seps.drop k)]
    else first

theorem splitKeep_zero (parts seps : List (List Nat)) :
    splitKeep parts seps 0 = [] := by
  unfold splitKeep; simp

theorem splitKeep_neg (parts seps : List (List Nat)) (n : Int) (h : n < 0) :
    splitKeep parts seps n = parts := by
  unfold splitKeep
  have h1 : ¬ n = 0 := by omega
  simp [h1, h]

theorem splitKeep_one (p : List Nat) (ps seps : List (List Nat)) :
    splitKeep (p :: ps) seps 1 = [joinWithSeps (p :: ps) seps] := by
  unfold splitKeep
  simp

theorem splitKeep_length_le (parts seps : List (List Nat)) (n : Int) (h : 0 < n) :
    (splitKeep parts seps n).length ≤ parts.length := by
  have h0 : ¬ n = 0 := by omega
  have hneg : ¬ n < 0 := by omega
  by_cases hk : n.toNat - 1 < parts.length
  · have hsplit : splitKeep parts seps n =
        parts.take (n.toNat - 1) ++
          [joinWithSeps (parts.drop (n.toNat - 1)) (seps.drop (n.toNat - 1))] := by
      unfold splitKeep; simp [h0, hneg, hk]
    rw [hsplit, List.length_append, List.length_singleton, List.length_take]
    omega
  · have hsplit : splitKeep parts seps n = parts.take (n.toNat - 1) := by
      unfold splitKeep; simp [h0, hneg, hk]
    rw [hsplit, List.length_take]
    omega

theorem splitKeep_two_preserves_separator :
    splitKeep [[97], [98], [99]] [[44], [44]] 2 = [[97], [98, 44, 99]] := by decide

theorem splitKeep_one_joins :
    splitKeep [[97], [98]] [[44]] 1 = [[97, 44, 98]] := by decide

def hasMeta (c : Nat) : Bool :=
  decide (c = 46 ∨ c = 43 ∨ c = 42 ∨ c = 63 ∨ c = 40 ∨ c = 41 ∨
    c = 124 ∨ c = 91 ∨ c = 93 ∨ c = 123 ∨ c = 125 ∨ c = 94 ∨
    c = 36 ∨ c = 92)

/-- Literal prefix scan of `goregexp_literal_prefix`: chars before the first
    metacharacter, plus completeness flag. -/
def literalPrefixAux : List Nat → List Nat × Bool
  | [] => ([], true)
  | c :: rest =>
    if hasMeta c then ([], false)
    else
      let r := literalPrefixAux rest
      (c :: r.1, r.2)

theorem literalPrefix_prefix (p : List Nat) :
    ∃ suffix, p = (literalPrefixAux p).1 ++ suffix := by
  induction p with
  | nil => exact ⟨[], rfl⟩
  | cons c rest ih =>
    by_cases hm : hasMeta c = true
    · refine ⟨c :: rest, ?_⟩
      simp [literalPrefixAux, hm]
    · have hmf : hasMeta c = false := by
        cases hb : hasMeta c <;> simp_all
      rcases ih with ⟨suf, hsuf⟩
      refine ⟨suf, ?_⟩
      simp only [literalPrefixAux, hmf, Bool.false_eq_true, if_false]
      exact congrArg (fun z => c :: z) hsuf

theorem literalPrefix_complete_iff (p : List Nat) :
    (literalPrefixAux p).2 = true ↔ ∀ c ∈ p, hasMeta c = false := by
  induction p with
  | nil => simp [literalPrefixAux]
  | cons c rest ih =>
    by_cases hm : hasMeta c = true
    · simp [literalPrefixAux, hm]
    · have hmf : hasMeta c = false := by
        cases hb : hasMeta c <;> simp_all
      have hL : (literalPrefixAux (c :: rest)).2 = true ↔
          (literalPrefixAux rest).2 = true := by
        simp [literalPrefixAux, hmf]
      rw [hL, ih]
      constructor
      · intro h x hx
        rcases List.mem_cons.mp hx with rfl | hx'
        · exact hmf
        · exact h x hx'
      · intro h x hx
        exact h x (List.mem_cons_of_mem c hx)

theorem literalPrefix_plain (p : List Nat)
    (h : ∀ c ∈ p, hasMeta c = false) :
    literalPrefixAux p = (p, true) := by
  induction p with
  | nil => rfl
  | cons c rest ih =>
    have hc : hasMeta c = false := h c (List.mem_cons_self)
    have hr : ∀ x ∈ rest, hasMeta x = false :=
      fun x hx => h x (List.mem_cons_of_mem c hx)
    simp [literalPrefixAux, hc, ih hr]

theorem literalPrefix_stops_at_meta (pre : List Nat) (m : Nat) (rest : List Nat)
    (hpre : ∀ c ∈ pre, hasMeta c = false) (hm : hasMeta m = true) :
    literalPrefixAux (pre ++ m :: rest) = (pre, false) := by
  induction pre with
  | nil => simp [literalPrefixAux, hm]
  | cons c cs ih =>
    have hc : hasMeta c = false := hpre c List.mem_cons_self
    have hcs : ∀ x ∈ cs, hasMeta x = false :=
      fun x hx => hpre x (List.mem_cons_of_mem c hx)
    simp [literalPrefixAux, hc, ih hcs]

/-- `goregexp_num_subexp` scanner over pattern characters, fuelled by
    pattern length (fuel `0` returns the count). -/
def numSubexpAux : Nat → List Nat → Bool → Bool → Nat → Nat
  | 0, _, _, _, count => count
  | _ + 1, [], _, _, count => count
  | fuel + 1, _ :: rest, true, inClass, count =>
      numSubexpAux fuel rest false inClass count
  | fuel + 1, c :: rest, false, inClass, count =>
    if c = 92 then numSubexpAux fuel rest true inClass count
    else if inClass then
      if c = 93 then numSubexpAux fuel rest false false count
      else numSubexpAux fuel rest false true count
    else if c = 91 then numSubexpAux fuel rest false true count
    else if c = 40 then
      match rest with
      | 63 :: rest2 => numSubexpAux fuel rest2 false false count
      | _ => numSubexpAux fuel rest false false (count + 1)
    else numSubexpAux fuel rest false false count

def numSubexp (p : List Nat) : Nat :=
  numSubexpAux (p.length + 1) p false false 0

theorem numSubexp_empty : numSubexp [] = 0 := by decide

theorem numSubexp_examples :
    numSubexp (strC "()") = 1 ∧
    numSubexp (strC "(a)(b)") = 2 ∧
    numSubexp (strC "(?:a)") = 0 ∧
    numSubexp (strC "[(]") = 0 ∧
    numSubexp (strC "\\(x\\)") = 0 ∧
    numSubexp (strC "a(b(c))") = 2 := by decide

theorem numSubexp_no_paren (p : List Nat) (h : 40 ∉ p) : numSubexp p = 0 := by
  have aux : ∀ (q : List Nat) (fuel : Nat) (esc ic : Bool) (cnt : Nat),
      40 ∉ q → numSubexpAux fuel q esc ic cnt ≤ cnt := by
    intro q
    induction q with
    | nil => intro fuel esc ic cnt hmem; cases fuel <;> simp [numSubexpAux]
    | cons c cs ih =>
      intro fuel esc ic cnt hmem
      have hcs : 40 ∉ cs := fun hx => hmem (List.mem_cons_of_mem c hx)
      have hc : c ≠ 40 := fun hc => hmem (by simp [hc])
      cases fuel with
      | zero => simp [numSubexpAux]
      | succ fuel =>
        cases esc with
        | true =>
          simp only [numSubexpAux]
          exact ih fuel false ic cnt hcs
        | false =>
          simp only [numSubexpAux]
          by_cases h92 : c = 92
          · simp only [h92, if_true]; exact ih fuel true ic cnt hcs
          · simp only [h92, if_false]
            by_cases hic : ic = true
            · subst hic
              by_cases h93 : c = 93
              · simp only [h93, if_true]; exact ih fuel false false cnt hcs
              · simp only [h93, if_false]; exact ih fuel false true cnt hcs
            · have hicf : ic = false := by cases ic <;> simp_all
              subst hicf
              by_cases h91 : c = 91
              · simp only [h91, if_true]; exact ih fuel false true cnt hcs
              · simp only [h91, if_false]
                have h40 : ¬ c = 40 := hc
                simp only [h40, if_false]
                exact ih fuel false false cnt hcs
  have hle := aux p (p.length + 1) false false 0 h
  have hzero : numSubexpAux (p.length + 1) p false false 0 = 0 :=
    Nat.eq_zero_of_le_zero hle
  unfold numSubexp
  exact hzero

end GoRegexp

/-! ## `goversion.x` — Go toolchain version parsing/comparison -/

namespace GoVersion

def isDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def takeDigits : List Nat → List Nat
  | [] => []
  | c :: rest => if isDigit c then c :: takeDigits rest else []

theorem takeDigits_mem (l : List Nat) : ∀ c ∈ takeDigits l, isDigit c = true := by
  induction l with
  | nil => simp [takeDigits]
  | cons c rest ih =>
    unfold takeDigits
    by_cases h : isDigit c = true
    · simp only [h, if_true, List.mem_cons]
      intro x hx
      rcases hx with rfl | hx'
      · exact h
      · exact ih x hx'
    · have hf : isDigit c = false := by cases hb : isDigit c <;> simp_all
      simp [takeDigits, hf]

theorem takeDigits_eq_take_length (l : List Nat) :
    takeDigits l = l.take (takeDigits l).length := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
    by_cases h : isDigit c = true
    · have htd : takeDigits (c :: rest) = c :: takeDigits rest := by
        simp [takeDigits, h]
      have hlen : (takeDigits (c :: rest)).length = (takeDigits rest).length + 1 := by
        rw [htd]; simp
      rw [hlen, List.take_succ_cons, htd]
      exact congrArg (List.cons c) ih
    · have hf : isDigit c = false := by cases hb : isDigit c <;> simp_all
      have htd : takeDigits (c :: rest) = [] := by simp [takeDigits, hf]
      rw [htd]
      simp

theorem takeDigits_length_le (l : List Nat) : (takeDigits l).length ≤ l.length := by
  induction l with
  | nil => simp [takeDigits]
  | cons c rest ih =>
    unfold takeDigits
    by_cases h : isDigit c = true
    · simp [h]; omega
    · have hf : isDigit c = false := by cases hb : isDigit c <;> simp_all
      simp [takeDigits, hf]

/-- `goversion_cut_int`: scan digits from the start, reject empty fields and
    multi-digit fields with a leading zero.  Returns digit slice and consumed
    count. -/
def cutDigits : List Nat → Option (List Nat × Nat)
  | [] => none
  | c :: rest =>
    if c = 48 ∧ (c :: rest).length ≠ 1 then none
    else some (c :: rest, (c :: rest).length)

def cutIntList (l : List Nat) : Option (List Nat × Nat) :=
  cutDigits (takeDigits l)

theorem cutDigits_none_iff (d : List Nat) :
    cutDigits d = none ↔
      d = [] ∨ (d.head? = some 48 ∧ d.length ≠ 1) := by
  cases d with
  | nil => simp [cutDigits]
  | cons c rest =>
    by_cases hbad : c = 48 ∧ (c :: rest).length ≠ 1
    · have hh : (c :: rest).head? = some 48 := by
        rw [hbad.1]; rfl
      simp [cutDigits, hbad, hh]
    · have hh : ¬ ((c :: rest).head? = some 48 ∧ (c :: rest).length ≠ 1) := by
        intro hx
        apply hbad
        constructor
        · simpa using hx.1
        · exact hx.2
      simp [cutDigits, hbad, hh]

theorem cutIntList_none_iff (l : List Nat) :
    cutIntList l = none ↔
      takeDigits l = [] ∨
        ((takeDigits l).head? = some 48 ∧ (takeDigits l).length ≠ 1) := by
  unfold cutIntList
  exact cutDigits_none_iff (takeDigits l)

theorem cutIntList_some_facts (l d : List Nat) (k : Nat)
    (h : cutIntList l = some (d, k)) :
    d = takeDigits l ∧ k = d.length := by
  unfold cutIntList at h
  cases hd : takeDigits l with
  | nil => simp [hd, cutDigits] at h
  | cons c rest =>
    by_cases hbad : c = 48 ∧ (c :: rest).length ≠ 1
    · have hnone : cutDigits (c :: rest) = none := by
        simp only [cutDigits, if_pos hbad]
      rw [hd, hnone] at h
      cases h
    · rw [hd] at h
      simp only [cutDigits, hbad, if_false, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨h1, h2⟩
      constructor
      · exact h1.symm
      · rw [← h1]; exact h2.symm

theorem takeDigits_all_digits_from_cut (l d : List Nat) (k : Nat)
    (h : cutIntList l = some (d, k)) :
    ∀ c ∈ d, isDigit c = true ∧ d = l.take k := by
  have hs := cutIntList_some_facts l d k h
  have hd : d = takeDigits l := hs.1
  have hk : k = d.length := hs.2
  have hk' : k = (takeDigits l).length := by rw [hk, hd]
  refine fun c hc => ⟨takeDigits_mem l c (by rw [← hd]; exact hc), ?_⟩
  rw [hd, hk']
  exact takeDigits_eq_take_length l

theorem cutIntList_zero : cutIntList [48] = some ([48], 1) := by decide

theorem cutIntList_leading_zero_rejected :
    cutIntList [48, 49] = none ∧ cutIntList [48, 48] = none := by decide

theorem cutIntList_digits_accepted :
    cutIntList [49, 50, 51] = some ([49, 50, 51], 3) := by decide

theorem cutIntList_empty : cutIntList [] = none := by decide
theorem cutIntList_non_digit : cutIntList [97, 49] = none := by decide

/-- Lexicographic comparison of digit lists. -/
def lexCmpDigits : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
    if a < b then -1 else if a > b then 1 else lexCmpDigits as bs

theorem lexCmpDigits_antisym (a b : List Nat) :
    lexCmpDigits a b = -lexCmpDigits b a := by
  induction a generalizing b with
  | nil => cases b <;> simp [lexCmpDigits]
  | cons x xs ih =>
    cases b with
    | nil => simp [lexCmpDigits]
    | cons y ys =>
      simp only [lexCmpDigits]
      by_cases hxy : x < y
      · have hyx : ¬ y < x := by omega
        have hygt : y > x := by omega
        simp [hxy, hyx, hygt]
      · by_cases hyx : y < x
        · have hxgt : x > y := by omega
          simp [hxy, hyx, hxgt]
        · have heq : x = y := by omega
          subst x
          have h1 : ¬ y < y := by omega
          have h2 : ¬ y > y := by omega
          simp [h1, h2, ih]

theorem lexCmpDigits_eq_zero_iff (a b : List Nat) :
    lexCmpDigits a b = 0 ↔ a = b := by
  induction a generalizing b with
  | nil => cases b <;> simp [lexCmpDigits]
  | cons x xs ih =>
    cases b with
    | nil => simp [lexCmpDigits]
    | cons y ys =>
      simp only [lexCmpDigits]
      by_cases hlt : x < y
      · have hne : x ≠ y := by omega
        simp [hlt, hne]
      · by_cases hgt : x > y
        · have hne : x ≠ y := by omega
          simp [hlt, hgt, hne]
        · have heq : x = y := by omega
          subst y
          have h1 : ¬ x < x := by omega
          have h2 : ¬ x > x := by omega
          simp [h1, h2, ih]

/-- Numeric comparison of leading-zero-free decimal fields
    (`_goversion_decimal_cmp`): compare lengths first, then lexicographically. -/
def decimalCmp (a b : List Nat) : Int :=
  if a = b then 0
  else if a.length < b.length then -1
  else if a.length > b.length then 1
  else lexCmpDigits a b

theorem decimalCmp_self (a : List Nat) : decimalCmp a a = 0 := by
  unfold decimalCmp; simp

theorem decimalCmp_antisym (a b : List Nat) :
    decimalCmp a b = -decimalCmp b a := by
  unfold decimalCmp
  by_cases heq : a = b
  · subst heq; simp [decimalCmp_self]
  · have heq2 : ¬ b = a := fun h => heq h.symm
    simp only [heq, heq2, if_false]
    by_cases hlt : a.length < b.length
    · have hgt : b.length > a.length := by omega
      have hnlt : ¬ b.length < a.length := by omega
      simp [hlt, hnlt, hgt]
    · by_cases hgt : a.length > b.length
      · have hlt2 : b.length < a.length := by omega
        have hngt : ¬ b.length > a.length := by omega
        simp [hlt, hgt, hlt2, hngt]
      · have hnlt2 : ¬ b.length > a.length := by omega
        have hnb : ¬ b.length < a.length := by omega
        simp only [hlt, hgt, hnlt2, hnb, if_false]
        exact lexCmpDigits_antisym a b

theorem decimalCmp_eq_zero_iff (a b : List Nat) :
    decimalCmp a b = 0 ↔ a = b := by
  constructor
  · intro hz
    by_cases heq : a = b
    · exact heq
    · exfalso
      by_cases hlt : a.length < b.length
      · have hval : decimalCmp a b = -1 := by
          unfold decimalCmp; simp [heq, hlt]
        rw [hval] at hz
        omega
      · by_cases hgt : a.length > b.length
        · have hval : decimalCmp a b = 1 := by
            unfold decimalCmp; simp [heq, hlt, hgt]
          rw [hval] at hz
          omega
        · have hval : decimalCmp a b = lexCmpDigits a b := by
            unfold decimalCmp; simp [heq, hlt, hgt]
          rw [hval] at hz
          exact heq ((lexCmpDigits_eq_zero_iff a b).mp hz)
  · intro heq
    rw [heq]
    exact decimalCmp_self b

theorem decimalCmp_examples :
    decimalCmp [50, 49] [49, 56] = 1 ∧
    decimalCmp [49, 50] [57] = 1 ∧
    decimalCmp [50, 49] [50, 49] = 0 ∧
    decimalCmp [49, 48] [49, 48] = 0 ∧
    decimalCmp [57] [49, 48] = -1 := by decide

/-- Rank in `_goversion_kind_rank`: alpha < beta < rc < release, other = 0. -/
def kindRank : List Nat → Int
  | [] => 4
  | [97, 108, 112, 104, 97] => 1
  | [98, 101, 116, 97] => 2
  | [114, 99] => 3
  | _ => 0

theorem kindRank_examples :
    kindRank (strC "alpha") = 1 ∧ kindRank (strC "beta") = 2 ∧
    kindRank (strC "rc") = 3 ∧ kindRank (strC "") = 4 ∧
    kindRank (strC "custom") = 0 := by decide

theorem kindRank_ordering :
    kindRank (strC "alpha") < kindRank (strC "beta") ∧
    kindRank (strC "beta") < kindRank (strC "rc") ∧
    kindRank (strC "rc") < kindRank (strC "") := by decide

/-- Strip the `go` prefix and trailing `-suffix` (`goversion_strip`). -/
def strip (text : List Nat) : List Nat :=
  match text with
  | 103 :: 111 :: rest =>
    let i := (List.takeWhile (fun c => decide (c ≠ 45)) (103 :: 111 :: rest)).length
    if i < 2 then [] else rest.take (i - 2)
  | _ => []

theorem strip_examples :
    strip (strC "go1.22rc2") = strC "1.22rc2" ∧
    strip (strC "go1.23.4-custom") = strC "1.23.4" ∧
    strip (strC "go") = [] ∧
    strip (strC "go1") = strC "1" ∧
    strip (strC "1.22") = [] ∧
    strip (strC "") = [] := by decide

theorem strip_non_go (c : Nat) (rest : List Nat) (h : c ≠ 103) :
    strip (c :: rest) = [] := by
  unfold strip
  split
  · rename_i rest' heq
    injection heq with hc _
    exact absurd hc h
  · rfl

structure VParts where
  major : List Nat
  minor : List Nat
  patch : List Nat
  kind : List Nat
  pre : List Nat
  valid : Bool

def emptyVParts : VParts :=
  { major := [], minor := [], patch := [], kind := [], pre := [], valid := false }

def parseKindAux (acc : List Nat) : List Nat → Option (List Nat × List Nat)
  | [] => if acc.isEmpty then none else some (acc.reverse, [])
  | c :: rest =>
    if 97 ≤ c ∧ c ≤ 122 then parseKindAux (c :: acc) rest
    else if 48 ≤ c ∧ c ≤ 57 then
      if acc.isEmpty then none else some (acc.reverse, c :: rest)
    else none

def parseBody (text : List Nat) : VParts :=
  match cutIntList text with
  | none => emptyVParts
  | some (major, restPos) =>
    let afterMajor := text.drop restPos
    match afterMajor with
    | [] => { major := major, minor := [48], patch := [48], kind := [], pre := [], valid := true }
    | 46 :: r1 =>
      match cutIntList r1 with
      | none => emptyVParts
      | some (minor, minorLen) =>
        let afterMinor := r1.drop minorLen
        match afterMinor with
        | [] =>
          if decimalCmp minor [50, 49] < 0 then
            { major := major, minor := minor, patch := [48], kind := [], pre := [], valid := true }
          else
            { major := major, minor := minor, patch := [], kind := [], pre := [], valid := true }
        | 46 :: r2 =>
          match cutIntList r2 with
          | none => emptyVParts
          | some (patch, patchLen) =>
            if patchLen ≠ r2.length then emptyVParts
            else
              { major := major, minor := minor, patch := patch, kind := [], pre := [], valid := true }
        | _ =>
          match parseKindAux [] afterMinor with
          | none => emptyVParts
          | some (kind, afterKind) =>
            match afterKind with
            | [] => { major := major, minor := minor, patch := [], kind := kind, pre := [], valid := true }
            | _ =>
              match cutIntList afterKind with
              | none => emptyVParts
              | some (pre, preLen) =>
                if preLen ≠ afterKind.length then emptyVParts
                else
                  { major := major, minor := minor, patch := [], kind := kind, pre := pre, valid := true }
    | _ => emptyVParts

theorem parseBody_examples :
    (parseBody (strC "1")).valid = true ∧
    (parseBody (strC "1")).minor = [48] ∧
    (parseBody (strC "1")).patch = [48] ∧
    (parseBody (strC "1.21")).valid = true ∧
    (parseBody (strC "1.21")).patch = [] ∧
    (parseBody (strC "1.20")).patch = [48] ∧
    (parseBody (strC "1.22rc2")).valid = true ∧
    (parseBody (strC "1.22rc2")).kind = strC "rc" ∧
    (parseBody (strC "1.22rc2")).pre = strC "2" ∧
    (parseBody (strC "1.22.3")).valid = true ∧
    (parseBody (strC "1.22")).kind = [] ∧
    (parseBody (strC "1.22rc")).valid = true ∧
    (parseBody (strC "01")).valid = false ∧
    (parseBody (strC "1.02")).valid = false ∧
    (parseBody (strC "1.22.3.4")).valid = false ∧
    (parseBody (strC "1.22R")).valid = false ∧
    (parseBody (strC "")).valid = false := by decide

/-- `goversion_compare` control flow over the modelled helpers. -/
def compareVersions (x y : List Nat) : Int :=
  let sx := strip x
  let sy := strip y
  if sx.isEmpty ∧ sy.isEmpty then 0
  else if sx.isEmpty then -1
  else if sy.isEmpty then 1
  else
    let vx := parseBody sx
    let vy := parseBody sy
    if !vx.valid ∧ !vy.valid then 0
    else if !vx.valid then -1
    else if !vy.valid then 1
    else
      let c1 := decimalCmp vx.major vy.major
      if c1 ≠ 0 then c1
      else
        let c2 := decimalCmp vx.minor vy.minor
        if c2 ≠ 0 then c2
        else
          let c3 := decimalCmp vx.patch vy.patch
          if c3 ≠ 0 then c3
          else
            let kx := kindRank vx.kind
            let ky := kindRank vy.kind
            if kx < ky then -1
            else if kx > ky then 1
            else decimalCmp vx.pre vy.pre

theorem compareVersions_self (x : List Nat) : compareVersions x x = 0 := by
  unfold compareVersions
  simp only []
  by_cases he : (strip x).isEmpty = true
  · simp [he]
  · simp only [he, Bool.false_eq_true, false_and, if_false]
    by_cases hv : (parseBody (strip x)).valid = true
    · have hv' : (!(parseBody (strip x)).valid) = false := by simp [hv]
      simp [hv', decimalCmp_self]
    · have hv' : (parseBody (strip x)).valid = false := by
        cases hb : (parseBody (strip x)).valid <;> simp_all
      simp [hv']

theorem compareVersions_invalid_empty_left (y : List Nat)
    (h : strip y ≠ []) : compareVersions [] y = -1 := by
  have hemp : (strip y).isEmpty = false := by
    cases hsy : strip y with
    | nil => exact absurd hsy h
    | cons _ _ => rfl
  unfold compareVersions
  dsimp only
  have hs0 : strip [] = [] := rfl
  rw [hs0]
  have hC : ¬ ((([] : List Nat).isEmpty = true) ∧ ((strip y).isEmpty = true)) := by
    intro hh
    have h2 := hh.2
    rw [hemp] at h2
    exact Bool.noConfusion h2
  rw [if_neg hC]
  have hnil : (([] : List Nat).isEmpty) = true := rfl
  rw [if_pos hnil]

theorem compareVersions_examples :
    compareVersions (strC "go1.21") (strC "go1.22") = -1 ∧
    compareVersions (strC "go1.22") (strC "go1.21") = 1 ∧
    compareVersions (strC "go1.22rc2") (strC "go1.22") = -1 ∧
    compareVersions (strC "go1.22") (strC "go1.22rc2") = 1 ∧
    compareVersions (strC "go1.22alpha1") (strC "go1.22beta1") = -1 ∧
    compareVersions (strC "go1.22") (strC "go1.22.1") = -1 ∧
    compareVersions (strC "go1.22rc2") (strC "go1.22rc2") = 0 ∧
    compareVersions (strC "bad") (strC "also-bad") = 0 := by decide

end GoVersion


/-! ## `gorand.x` — math/rand pure helpers and state transitions -/

namespace GoRand

/-- Cached-second-value transition of `gorand_rand_norm_float64`. -/
def normStep (has : Bool) (cached first second : Int) : Int × Bool × Int :=
  if has then (cached, false, cached)
  else (first, true, second)

theorem normStep_hit (cached first second : Int) :
    normStep true cached first second = (cached, false, cached) := by
  simp [normStep]

theorem normStep_miss (cached first second : Int) :
    normStep false cached first second = (first, true, second) := by
  simp [normStep]

theorem normStep_miss_then_hit (cached first second : Int) :
    let r1 := normStep false cached first second
    let r2 := normStep r1.2.1 r1.2.2 first second
    r1.1 = first ∧ r1.2.1 = true ∧ r2.1 = second ∧ r2.2.1 = false := by
  simp [normStep]

/-- `rand.Seed` clears the cached normal value. -/
def seedState (has : Bool) : Bool × Int := (false, 0)

theorem seedState_clears (has : Bool) :
    (seedState has).1 = false ∧ (seedState has).2 = 0 := by
  simp [seedState]

/-- `Int63 >> 32` model on a 63-bit unsigned draw. -/
def int31Of (v : Nat) : Nat := v / 2 ^ 32

/-- `(Int63 >> 31) & 0xffffffff` model. -/
def uint32Of (v : Nat) : Nat := v % 2 ^ 32

/-- `(uint32 hi << 32) | lo` model. -/
def uint64Of (hi lo : Nat) : Nat := hi * 2 ^ 32 + lo

theorem int31Of_lt (v : Nat) (h : v < 2 ^ 63) : int31Of v < 2 ^ 31 := by
  unfold int31Of
  have hp : (2 : Nat) ^ 63 = 2 ^ 32 * 2 ^ 31 := by decide
  have hv : v < 2 ^ 32 * 2 ^ 31 := by
    rw [← hp]
    exact h
  exact Nat.div_lt_of_lt_mul hv

theorem uint32Of_lt (v : Nat) : uint32Of v < 2 ^ 32 := by
  unfold uint32Of
  exact Nat.mod_lt v (by decide)

theorem uint64Of_lt (hi lo : Nat) (hhi : hi < 2 ^ 32) (hlo : lo < 2 ^ 32) :
    uint64Of hi lo < 2 ^ 64 := by
  unfold uint64Of
  have hp : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by decide
  have h2eq : hi * 2 ^ 32 + 2 ^ 32 = (hi + 1) * 2 ^ 32 := by
    rw [Nat.add_mul, Nat.one_mul]
  have hlt : hi * 2 ^ 32 + lo < (hi + 1) * 2 ^ 32 := by
    rw [← h2eq]
    exact Nat.add_lt_add_left hlo (hi * 2 ^ 32)
  have hle : (hi + 1) * 2 ^ 32 ≤ 2 ^ 32 * 2 ^ 32 := by
    exact Nat.mul_le_mul_right (2 ^ 32) (by omega)
  calc hi * 2 ^ 32 + lo < (hi + 1) * 2 ^ 32 := hlt
    _ ≤ 2 ^ 32 * 2 ^ 32 := hle
    _ = 2 ^ 64 := hp.symm

/-- Power-of-two branch of `Int31n`/`Uint64n`: result is a bitmask below `n`. -/
theorem pow2_mask_lt (x k : Nat) : x &&& (2 ^ k - 1) < 2 ^ k :=
  and_mask_lt x k

/-- Rejection branch return value is below `n`. -/
theorem intn_mod_lt (x n : Nat) (h : 0 < n) : x % n < n :=
  Nat.mod_lt x h

/-- Dispatch contract of `gorand_rand_intn`. -/
def intnModel (draw31 draw63 n : Nat) : Option Nat :=
  if n = 0 then none
  else if n ≤ 2147483648 then some (draw31 % n)
  else some (draw63 % n)

theorem intnModel_none_iff (draw31 draw63 n : Nat) :
    intnModel draw31 draw63 n = none ↔ n = 0 := by
  unfold intnModel
  by_cases h : n = 0
  · simp [h]
  · by_cases hle : n ≤ 2147483648 <;> simp [h, hle]

theorem intnModel_some_lt (draw31 draw63 n : Nat)
    (h : intnModel draw31 draw63 n = some r) : r < n := by
  unfold intnModel at h
  by_cases h0 : n = 0
  · simp [h0] at h
  · by_cases hle : n ≤ 2147483648
    · simp [h0, hle] at h
      rw [← h]
      exact Nat.mod_lt _ (by omega)
    · simp [h0, hle] at h
      rw [← h]
      exact Nat.mod_lt _ (by omega)

/-- Zipf constructor validation (float thresholds abstracted to integer order). -/
def zipfValid (s v imax : Int) : Bool :=
  decide (s > 1 ∧ v ≥ 1 ∧ imax ≥ 0)

theorem zipfValid_iff (s v imax : Int) :
    zipfValid s v imax = true ↔ s > 1 ∧ v ≥ 1 ∧ imax ≥ 0 := by
  unfold zipfValid; simp

theorem zipfValid_rejects :
    zipfValid 1 1 10 = false ∧ zipfValid 2 0 10 = false ∧
    zipfValid 2 1 (-1) = false ∧ zipfValid 2 1 10 = true := by decide

/-- Perm size zero/negative handling (`gorand_rand_perm`). -/
def iota : Nat → List Nat
  | 0 => []
  | n + 1 => iota n ++ [n]

theorem iota_length (n : Nat) : (iota n).length = n := by
  induction n with
  | zero => rfl
  | succ n ih => simp [iota, ih]

def permModel (n : Int) : Option (List Nat) :=
  if n < 0 then none else some (iota n.toNat)

theorem permModel_negative (n : Int) (h : n < 0) : permModel n = none := by
  simp [permModel, h]

theorem permModel_length (n : Int) (h : 0 ≤ n) :
    permModel n = some (iota n.toNat) ∧ (iota n.toNat).length = n.toNat := by
  have hnot : ¬ n < 0 := by omega
  exact ⟨by simp [permModel, hnot], iota_length n.toNat⟩

/-- Number of 64-bit word draws in `gorand_rand_read` for `total` bytes. -/
def readWordDraws (total : Nat) : Nat := (total + 7) / 8

theorem readWordDraws_zero : readWordDraws 0 = 0 := by decide
theorem readWordDraws_upto_8 (t : Nat) (h : 1 ≤ t ∧ t ≤ 8) :
    readWordDraws t = 1 := by
  unfold readWordDraws; omega
theorem readWordDraws_9 : readWordDraws 9 = 2 := by decide
theorem readWordDraws_bounded (t : Nat) (h : 1 ≤ t) :
    1 ≤ readWordDraws t ∧ readWordDraws t * 8 ≥ t := by
  unfold readWordDraws; omega

end GoRand

/-! ## `gorand2.x` — PCG/ChaCha8 wire formats and unsigned helpers -/

namespace GoRand2

def u64Modulus : Int := 18446744073709551616
def i64Min : Int := -9223372036854775808
def i64Max : Int := 9223372036854775807

/-- `gorand2_u64_lt`: signed-bit-pattern unsigned comparison. -/
def u64Lt (a b : Int) : Bool :=
  if a < 0 ∧ b ≥ 0 then false
  else if a ≥ 0 ∧ b < 0 then true
  else decide (a < b)

def toU64 (a : Int) : Int := if a < 0 then a + u64Modulus else a

theorem u64Lt_iff_unsigned (a b : Int)
    (ha : i64Min ≤ a ∧ a ≤ i64Max) (hb : i64Min ≤ b ∧ b ≤ i64Max) :
    u64Lt a b = true ↔ toU64 a < toU64 b := by
  unfold u64Lt toU64 u64Modulus i64Min i64Max at *
  by_cases h1 : a < 0 <;> by_cases h2 : b < 0
  · have hc1 : ¬ a ≥ 0 := by omega
    have hc2 : ¬ b ≥ 0 := by omega
    simp [h1, h2, hc1, hc2]
    all_goals omega
  · have hc1 : ¬ a ≥ 0 := by omega
    have hc2 : b ≥ 0 := by omega
    simp [h1, h2, hc1, hc2]
    all_goals omega
  · have hc1 : a ≥ 0 := by omega
    have hc2 : ¬ b ≥ 0 := by omega
    simp [h1, h2, hc1, hc2]
    all_goals omega
  · have hc1 : a ≥ 0 := by omega
    have hc2 : b ≥ 0 := by omega
    simp [h1, h2, hc1, hc2]
    all_goals omega

theorem u64Lt_irrefl (a : Int) : u64Lt a a = false := by
  unfold u64Lt
  by_cases h : a < 0 <;> simp [h]

theorem u64Lt_asymm (a b : Int)
    (ha : i64Min ≤ a ∧ a ≤ i64Max) (hb : i64Min ≤ b ∧ b ≤ i64Max) :
    u64Lt a b = true → u64Lt b a = false := by
  rw [u64Lt_iff_unsigned a b ha hb]
  intro hlt
  cases hval : u64Lt b a with
  | false => rfl
  | true =>
    have hgt := (u64Lt_iff_unsigned b a hb ha).mp hval
    omega

/-- Big-endian/little-endian 64-bit helpers as base-256 digits. -/
def appendU64BE (v : Nat) : List Nat := writeBase256BE v 8
def appendU64LE (v : Nat) : List Nat := toBase256Aux v 8
def readU64BE (bs : List Nat) : Nat := readBase256BE bs
def readU64LE (bs : List Nat) : Nat := fromBase256 bs

theorem readU64BE_appendU64BE (v : Nat) (h : v < 2 ^ 64) :
    readU64BE (appendU64BE v) = v := by
  unfold readU64BE appendU64BE
  apply readBase256BE_writeBase256BE
  have : (256 : Nat) ^ 8 = 2 ^ 64 := by decide
  rw [this]; exact h

theorem readU64LE_appendU64LE (v : Nat) (h : v < 2 ^ 64) :
    readU64LE (appendU64LE v) = v := by
  unfold readU64LE appendU64LE
  apply fromBase256_toBase256Aux_val
  have : (256 : Nat) ^ 8 = 2 ^ 64 := by decide
  rw [this]; exact h

theorem appendU64BE_length (v : Nat) : (appendU64BE v).length = 8 := by
  unfold appendU64BE; exact writeBase256BE_length v 8

theorem appendU64LE_length (v : Nat) : (appendU64LE v).length = 8 := by
  unfold appendU64LE; exact toBase256Aux_length v 8

theorem appendU64BE_bytes_lt (v : Nat) : ∀ b ∈ appendU64BE v, b < 256 :=
  writeBase256BE_mem_lt v 8

theorem appendU64LE_bytes_lt (v : Nat) : ∀ b ∈ appendU64LE v, b < 256 :=
  toBase256Aux_mem_lt v 8

/-- PCG binary encoding: `"pcg:"` + BE hi + BE lo (20 bytes). -/
def pcgEncode (hi lo : Nat) : List Nat :=
  strC "pcg:" ++ appendU64BE hi ++ appendU64BE lo

def pcgDecode (data : List Nat) : Option (Nat × Nat) :=
  if data.length = 20 ∧ data.take 4 = strC "pcg:" then
    some (readU64BE (data.drop 4 |>.take 8),
          readU64BE (data.drop 12 |>.take 8))
  else none

theorem pcgEncode_length (hi lo : Nat) : (pcgEncode hi lo).length = 20 := by
  unfold pcgEncode
  simp only [List.length_append, appendU64BE_length]
  decide

theorem pcgDecode_encode (hi lo : Nat) (hhi : hi < 2 ^ 64) (hlo : lo < 2 ^ 64) :
    pcgDecode (pcgEncode hi lo) = some (hi, lo) := by
  unfold pcgDecode pcgEncode
  let full := strC "pcg:" ++ appendU64BE hi ++ appendU64BE lo
  have hlen : full.length = 20 := pcgEncode_length hi lo
  have hpre : full.take 4 = strC "pcg:" := by
    simp [full, strC]
  have hfull : full = (strC "pcg:" ++ appendU64BE hi) ++ appendU64BE lo := by
    simp [full, List.append_assoc]
  have hpre4 : (strC "pcg:").length = 4 := by decide
  have hpre12 : (strC "pcg:" ++ appendU64BE hi).length = 12 := by
    simp only [List.length_append, appendU64BE_length, hpre4]
  have hdrop4 : full.drop 4 = appendU64BE hi ++ appendU64BE lo := by
    rw [hfull, ← hpre4]
    exact List.drop_left
  have hdrop12 : full.drop 12 = appendU64BE lo := by
    rw [hfull, ← hpre12]
    exact List.drop_left
  change (if full.length = 20 ∧ full.take 4 = strC "pcg:" then
      some (readU64BE ((full.drop 4).take 8), readU64BE ((full.drop 12).take 8))
    else none) = some (hi, lo)
  rw [hlen, hpre]
  simp only [and_self, if_true]
  rw [hdrop4, hdrop12]
  have htake8 : (appendU64BE hi ++ appendU64BE lo).take 8 = appendU64BE hi := by
    rw [← appendU64BE_length hi]
    exact List.take_left
  have htakeLo : (appendU64BE lo).take 8 = appendU64BE lo := by
    rw [← appendU64BE_length lo]
    exact List.take_length
  rw [htake8, htakeLo]
  have hpow : (256 : Nat) ^ 8 = 2 ^ 64 := by decide
  simp only [readU64BE, appendU64BE]
  rw [readBase256BE_writeBase256BE hi 8 (by rw [hpow]; exact hhi),
      readBase256BE_writeBase256BE lo 8 (by rw [hpow]; exact hlo)]

/-- ChaCha8 refill counter transition: advance by 4, reseed and reset at 16. -/
def refillCounter (counter : Nat) : Nat × Bool :=
  let c := counter + 4
  if c = 16 then (0, true) else (c, false)

def refillBufLen (counter : Nat) : Nat := if counter = 12 then 28 else 32

theorem refillCounter_steps :
    refillCounter 0 = (4, false) ∧
    refillCounter 4 = (8, false) ∧
    refillCounter 8 = (12, false) ∧
    refillCounter 12 = (0, true) := by decide

theorem refillBufLen_steps :
    refillBufLen 0 = 32 ∧ refillBufLen 4 = 32 ∧
    refillBufLen 8 = 32 ∧ refillBufLen 12 = 28 := by decide

theorem refillBufLen_bounds (c : Nat) : refillBufLen c = 28 ∨ refillBufLen c = 32 := by
  unfold refillBufLen; split <;> simp

theorem refill_reseed_only_at_twelve (c : Nat) :
    (refillCounter c).1 = 0 → (refillCounter c).2 = true := by
  unfold refillCounter
  by_cases h : c + 4 = 16 <;> simp [h]

/-- Right shift model matching `gorand2_ushr` for bounded non-negative values. -/
def ushrNat (value count : Nat) : Nat :=
  if count = 0 then value
  else if count ≥ 64 then 0
  else value / 2 ^ count

theorem ushrNat_zero (v : Nat) : ushrNat v 0 = v := by simp [ushrNat]

theorem ushrNat_ge64 (v count : Nat) (h : 64 ≤ count) : ushrNat v count = 0 := by
  have hne : ¬ count = 0 := by omega
  simp [ushrNat, hne, h]

theorem ushrNat_le (v count : Nat) : ushrNat v count ≤ v := by
  unfold ushrNat
  by_cases h0 : count = 0
  · simp [h0]
  · by_cases h64 : count ≥ 64
    · simp [h0, h64]
    · simp [h0, h64]
      exact Nat.div_le_self v _

theorem ushrNat_eq_div_pow (v count : Nat) (h0 : count ≠ 0) (h64 : count < 64) :
    ushrNat v count = v / 2 ^ count := by
  have hnot : ¬ count ≥ 64 := by omega
  simp [ushrNat, h0, hnot]

theorem rand_int64_mask_lt (x : Nat) :
    x &&& (2 ^ 63 - 1) < 2 ^ 63 := and_mask_lt x 63

theorem rand_float64_bits_lt (x : Nat) :
    x &&& (2 ^ 53 - 1) < 2 ^ 53 := and_mask_lt x 53

theorem rand_float32_bits_lt (x : Nat) :
    x &&& (2 ^ 24 - 1) < 2 ^ 24 := and_mask_lt x 24

theorem int64_mask_constant :
    (9223372036854775807 : Nat) = 2 ^ 63 - 1 := by decide

theorem float64_mask_constant :
    (9007199254740991 : Nat) = 2 ^ 53 - 1 := by decide

theorem float32_mask_constant :
    (16777215 : Nat) = 2 ^ 24 - 1 := by decide

/-- Package-level cached normal-sample transition of fixed
    `gorand2_norm_float64`: the cache flag and sample persist in the global
    state across package calls that wrap the default PCG source. -/
def gorand2NormStep (has : Bool) (cached first second : Int) :
    Int × Bool × Int :=
  if has then (cached, false, cached) else (first, true, second)

theorem gorand2NormStep_hit (cached first second : Int) :
    gorand2NormStep true cached first second = (cached, false, cached) := by
  simp [gorand2NormStep]

theorem gorand2NormStep_miss (cached first second : Int) :
    gorand2NormStep false cached first second = (first, true, second) := by
  simp [gorand2NormStep]

theorem gorand2NormStep_miss_then_hit (cached first second : Int) :
    let r1 := gorand2NormStep false cached first second
    let r2 := gorand2NormStep r1.2.1 r1.2.2 first second
    r1.1 = first ∧ r1.2.1 = true ∧ r2.1 = second ∧ r2.2.1 = false := by
  simp [gorand2NormStep]

end GoRand2

/-! ## `goquick.x` — configuration limits, equality and value formatting -/

namespace GoQuick

def quickMaxCount (maxCount : Int) (scalePositive : Bool) (scaled : Int) : Int :=
  if maxCount > 0 then maxCount
  else if !scalePositive then 100
  else if scaled < 1 then 1 else scaled

theorem quickMaxCount_positive (maxCount : Int) (scalePositive : Bool)
    (scaled : Int) : 0 < quickMaxCount maxCount scalePositive scaled := by
  unfold quickMaxCount
  by_cases h1 : maxCount > 0
  · simp [h1]
  · by_cases h2 : scalePositive
    · simp [h1, h2]
      by_cases h3 : scaled < 1
      · simp [h3]
      · simp [h3]; omega
    · simp [h1, h2]

theorem quickMaxCount_explicit (m : Int) (sp : Bool) (s : Int) (h : m > 0) :
    quickMaxCount m sp s = m := by
  simp [quickMaxCount, h]

theorem quickMaxCount_default (sp : Bool) (s : Int) :
    quickMaxCount 0 sp s = (if sp then (if s < 1 then 1 else s) else 100) := by
  by_cases hsp : sp <;> by_cases hs : s < 1 <;> simp [quickMaxCount, hsp, hs]

theorem quickMaxCount_default_100 :
    quickMaxCount 0 false 0 = 100 := by decide

theorem quickMaxCount_scaled_min (s : Int) (h : s < 1) :
    quickMaxCount 0 true s = 1 := by
  simp [quickMaxCount, h]

theorem quickMaxCount_scaled (s : Int) (h : 1 ≤ s) :
    quickMaxCount 0 true s = s := by
  have hnot : ¬ s < 1 := by omega
  simp [quickMaxCount, hnot]

/-- Decimal rendering of an integer model (`any_string` for ints), using the
    core decimal digit conversion so concrete checks reduce in the kernel. -/
def intRepr (n : Int) : List Nat :=
  if n < 0 then 45 :: (Nat.toDigits 10 n.natAbs).map Char.toNat
  else (Nat.toDigits 10 n.toNat).map Char.toNat

theorem intRepr_5 : intRepr 5 = [53] := by decide

inductive QuickVal where
  | int (n : Int)
  | str (s : List Nat)
  | boolean (b : Bool)
  | floatV (f : Int)
  | charV (c : Nat)
  | other (r : List Nat)

def quickRepr : QuickVal → List Nat
  | .int n => intRepr n
  | .str s => s
  | .boolean true => strC "true"
  | .boolean false => strC "false"
  | .floatV f => intRepr f
  | .charV c => [c]
  | .other r => r

def quickEqual : QuickVal → QuickVal → Bool
  | .int a, .int b => decide (a = b)
  | .str a, .str b => decide (a = b)
  | .boolean a, .boolean b => decide (a = b)
  | .floatV a, .floatV b => decide (a = b)
  | .charV a, .charV b => decide (a = b)
  | .other a, .other b => decide (a = b)
  | _, _ => false

theorem quickEqual_refl (v : QuickVal) : quickEqual v v = true := by
  cases v <;> simp [quickEqual]

theorem quickEqual_int_iff (a b : Int) :
    quickEqual (.int a) (.int b) = true ↔ a = b := by
  simp [quickEqual]

theorem quickEqual_str_iff (a b : List Nat) :
    quickEqual (.str a) (.str b) = true ↔ a = b := by
  simp [quickEqual]

theorem quickEqual_bool_iff (a b : Bool) :
    quickEqual (.boolean a) (.boolean b) = true ↔ a = b := by
  simp [quickEqual]

/-- Mixed primitive kinds are rejected instead of comparing rendered text. -/
theorem quickEqual_cross_type_false :
    quickEqual (.int 5) (.str (strC "5")) = false ∧
    quickEqual (.str (strC "5")) (.int 5) = false ∧
    quickEqual (.int 5) (.boolean true) = false ∧
    quickEqual (.int 5) (.other (strC "5")) = false := by decide

theorem quickEqual_cross_type_distinct :
    quickEqual (.int 5) (.str (strC "6")) = false := by decide

def quickValuesString (vals : List (List Nat)) : List Nat :=
  91 :: (joinWith [32] vals ++ [93])

theorem quickValuesString_nil : quickValuesString [] = [91, 93] := by decide

theorem quickValuesString_one (x : List Nat) :
    quickValuesString [x] = 91 :: (x ++ [93]) := by
  simp [quickValuesString, joinWith]

theorem quickValuesString_two (x y : List Nat) :
    quickValuesString [x, y] = 91 :: (x ++ 32 :: (y ++ [93])) := by
  simp [quickValuesString, joinWith]

end GoQuick

/-! ## `goembed.x` — path decomposition, implied dirs, find, bounded reads -/

namespace GoEmbed

def splitLastSlash : List Nat → Option (List Nat × List Nat)
  | [] => none
  | x :: xs =>
    match splitLastSlash xs with
    | some (pre, suf) => some (x :: pre, suf)
    | none => if x = 47 then some ([], xs) else none

theorem splitLastSlash_none_spec (l : List Nat)
    (h : splitLastSlash l = none) : ∀ c ∈ l, c ≠ 47 := by
  induction l with
  | nil => simp
  | cons x xs ih =>
    unfold splitLastSlash at h
    split at h
    · rename_i pre suf hsome
      cases h
    · rename_i hnone
      intro c hc
      rcases List.mem_cons.mp hc with rfl | hc'
      · intro hx; subst hx
        simp [hnone] at h
      · exact ih hnone c hc'

theorem splitLastSlash_some_spec (l : List Nat)
    (pre suf : List Nat) (h : splitLastSlash l = some (pre, suf)) :
    l = pre ++ [47] ++ suf ∧ 47 ∉ suf := by
  induction l generalizing pre suf with
  | nil => simp [splitLastSlash] at h
  | cons x xs ih =>
    unfold splitLastSlash at h
    split at h
    · rename_i p s hsome
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hpre, hsuf⟩
      subst hpre; subst hsuf
      have hx := ih p s hsome
      constructor
      · simp only [List.cons_append]
        rw [hx.1]
      · exact hx.2
    · rename_i hnone
      by_cases hx47 : x = 47
      · subst hx47
        rw [if_pos (rfl : (47 : Nat) = 47)] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, rfl⟩
        constructor
        · rfl
        · intro hmem
          exact splitLastSlash_none_spec xs hnone 47 hmem rfl
      · simp [hx47] at h

def baseName (l : List Nat) : List Nat :=
  match splitLastSlash l with
  | some (_, suf) => suf
  | none => l

def parentName (l : List Nat) : List Nat :=
  match splitLastSlash l with
  | some (pre, _) => pre
  | none => []

theorem parent_base_recompose (l pre suf : List Nat)
    (h : splitLastSlash l = some (pre, suf)) :
    parentName l ++ [47] ++ baseName l = l := by
  simpa [parentName, baseName, h, List.append_assoc] using
    (splitLastSlash_some_spec l pre suf h).1.symm

theorem no_slash_parent_base (l : List Nat) (h : splitLastSlash l = none) :
    parentName l = [] ∧ baseName l = l := by
  simp [parentName, baseName, h]

theorem baseName_examples :
    baseName (strC "pkg/dir/file.go") = strC "file.go" ∧
    parentName (strC "pkg/dir/file.go") = strC "pkg/dir" ∧
    baseName (strC "file.go") = strC "file.go" ∧
    parentName (strC "file.go") = [] := by decide

def startsWithL (pre text : List Nat) : Bool :=
  decide (text.take pre.length = pre)

theorem startsWithL_iff (pre text : List Nat) :
    startsWithL pre text = true ↔ ∃ rest, text = pre ++ rest := by
  unfold startsWithL
  constructor
  · intro hdec
    have h' := of_decide_eq_true hdec
    refine ⟨text.drop pre.length, ?_⟩
    have ht := (List.take_append_drop pre.length text).symm
    rw [h'] at ht
    exact ht
  · rintro ⟨rest, rfl⟩
    exact decide_eq_true List.take_left

def impliedDir (entries : List (List Nat)) (name : List Nat) : Bool :=
  let pref := name ++ [47]
  entries.any (fun e => startsWithL pref e)

theorem impliedDir_iff (entries : List (List Nat)) (name : List Nat) :
    impliedDir entries name = true ↔
      ∃ e ∈ entries, ∃ rest, e = name ++ [47] ++ rest := by
  unfold impliedDir
  rw [List.any_eq_true]
  constructor
  · rintro ⟨e, he, hs⟩
    exact ⟨e, he, (startsWithL_iff _ _).mp hs⟩
  · rintro ⟨e, he, rest, heq⟩
    refine ⟨e, he, ?_⟩
    exact (startsWithL_iff _ _).mpr ⟨rest, by simpa [List.append_assoc] using heq⟩

theorem impliedDir_nil (name : List Nat) : impliedDir [] name = false := by
  simp [impliedDir]

theorem impliedDir_examples :
    impliedDir [strC "a/b/c"] (strC "a") = true ∧
    impliedDir [strC "a/b/c"] (strC "a/b") = true ∧
    impliedDir [strC "ab/c"] (strC "a") = false ∧
    impliedDir [strC "a/b"] (strC "a/b") = false := by decide

def findEntry : List (List Nat) → List Nat → Option (List Nat)
  | [], _ => none
  | e :: es, name =>
    if e = name then some e else findEntry es name

theorem findEntry_isSome_iff (entries : List (List Nat)) (name : List Nat) :
    (findEntry entries name).isSome = true ↔ name ∈ entries := by
  induction entries with
  | nil => simp [findEntry]
  | cons e es ih =>
    unfold findEntry
    by_cases h : e = name
    · subst h; simp [findEntry]
    · have hne : ¬ name = e := fun hh => h hh.symm
      simp [findEntry, h, hne, ih]

theorem findEntry_some_eq (entries : List (List Nat)) (name e : List Nat)
    (h : findEntry entries name = some e) : e = name ∧ name ∈ entries := by
  induction entries with
  | nil => simp [findEntry] at h
  | cons x xs ih =>
    unfold findEntry at h
    by_cases hx : x = name
    · subst hx
      simp [findEntry] at h
      subst h
      exact ⟨rfl, List.mem_cons_self⟩
    · simp [findEntry, hx] at h
      have h' := ih h
      exact ⟨h'.1, List.mem_cons_of_mem x h'.2⟩

/-- Bounded read model of `goembed_file_read`: returns (chunk length, new offset). -/
def fileRead (offset total maxBytes : Int) : Int × Int :=
  if offset ≥ total ∨ maxBytes ≤ 0 then (0, offset)
  else
    let e := if offset + maxBytes < total then offset + maxBytes else total
    (e - offset, e)

theorem fileRead_eof (offset total maxBytes : Int) (h : offset ≥ total) :
    fileRead offset total maxBytes = (0, offset) := by
  unfold fileRead; simp [h]

theorem fileRead_nonpos (offset total maxBytes : Int) (h : maxBytes ≤ 0) :
    fileRead offset total maxBytes = (0, offset) := by
  unfold fileRead
  have h2 : offset ≥ total ∨ maxBytes ≤ 0 := Or.inr h
  simp [h2]

theorem fileRead_bounds (offset total maxBytes : Int)
    (h0 : 0 ≤ offset) (h1 : offset ≤ total) (h2 : 0 < maxBytes) :
    let r := fileRead offset total maxBytes
    offset ≤ r.2 ∧ r.2 ≤ total ∧ r.1 = r.2 - offset ∧ r.1 ≤ maxBytes := by
  unfold fileRead
  by_cases hcond : offset ≥ total ∨ maxBytes ≤ 0
  · rw [if_pos hcond]
    dsimp only
    omega
  · rw [if_neg hcond]
    dsimp only
    by_cases hlt : offset + maxBytes < total
    · rw [if_pos hlt]
      omega
    · rw [if_neg hlt]
      omega

theorem fileRead_progress (offset total maxBytes : Int)
    (h0 : 0 ≤ offset) (h1 : offset < total) (h2 : 0 < maxBytes) :
    let r := fileRead offset total maxBytes
    0 < r.1 ∧ offset < r.2 := by
  unfold fileRead
  have hcond : ¬ (offset ≥ total ∨ maxBytes ≤ 0) := by omega
  rw [if_neg hcond]
  dsimp only
  by_cases hlt : offset + maxBytes < total
  · rw [if_pos hlt]
    omega
  · rw [if_neg hlt]
    omega

theorem fileRead_at_end_zero (total maxBytes : Int) (h : 0 < maxBytes) :
    fileRead total total maxBytes = (0, total) :=
  fileRead_eof total total maxBytes (by omega)

end GoEmbed

/-! ## `goiter.x` — pull iterator cursor transitions -/

namespace GoIter

structure PullState (α : Type) where
  remaining : List α
  stopped : Bool

def pullNext {α : Type} (st : PullState α) : Option α × PullState α :=
  if st.stopped then (none, st)
  else
    match st.remaining with
    | [] => (none, st)
    | x :: xs => (some x, { remaining := xs, stopped := false })

def pullStop {α : Type} (st : PullState α) : PullState α :=
  { st with stopped := true }

theorem pullNext_empty {α : Type} (st : PullState α)
    (hrem : st.remaining = []) (hstop : st.stopped = false) :
    pullNext st = (none, st) := by
  unfold pullNext
  simp [hrem, hstop]

theorem pullNext_cons {α : Type} (st : PullState α) (x : α) (xs : List α)
    (hrem : st.remaining = x :: xs) (hstop : st.stopped = false) :
    pullNext st = (some x, { remaining := xs, stopped := false }) := by
  unfold pullNext
  simp [hrem, hstop]

theorem pullNext_stopped {α : Type} (st : PullState α) (h : st.stopped = true) :
    pullNext st = (none, st) := by
  unfold pullNext; simp [h]

theorem pullStop_next_none {α : Type} (st : PullState α) :
    (pullNext (pullStop st)).1 = none := by
  unfold pullNext pullStop
  simp

theorem pullStop_idempotent {α : Type} (st : PullState α) :
    pullStop (pullStop st) = pullStop st := by
  simp [pullStop]

def drainAux {α : Type} : Nat → PullState α → List α × PullState α
  | 0, st => ([], st)
  | fuel + 1, st =>
    match pullNext st with
    | (none, st') => ([], st')
    | (some x, st') =>
      let rest := drainAux fuel st'
      (x :: rest.1, rest.2)

theorem drainAux_items {α : Type} (items : List α) (fuel : Nat) (st : PullState α)
    (hrem : st.remaining = items) (hstop : st.stopped = false)
    (hfuel : items.length < fuel) :
    (drainAux fuel st).1 = items ∧
      (drainAux fuel st).2.remaining = [] ∧
      (drainAux fuel st).2.stopped = false := by
  induction items generalizing fuel st with
  | nil =>
    cases fuel with
    | zero => simp at hfuel
    | succ f =>
      have hnext := pullNext_empty st hrem hstop
      simp [drainAux, hnext, hrem, hstop]
  | cons x xs ih =>
    cases fuel with
    | zero => simp at hfuel
    | succ f =>
      have hnext := pullNext_cons st x xs hrem hstop
      have ih' := ih f { remaining := xs, stopped := false } rfl rfl (by simp at hfuel; omega)
      simp [drainAux, hnext]
      exact ih'

theorem pull_drain_items {α : Type} (items : List α) :
    let st : PullState α := { remaining := items, stopped := false }
    let out := drainAux (items.length + 1) st
    out.1 = items ∧ out.2.remaining = [] ∧ out.2.stopped = false := by
  apply drainAux_items items (items.length + 1) _ rfl rfl
  omega

end GoIter

/-! ## `golog.x` — quoting, printf subset, sprint/sprintln, newline policy -/

namespace GoLog

def quoteChar : Nat → List Nat
  | 34 => [92, 34]
  | 92 => [92, 92]
  | 10 => [92, 110]
  | 13 => [92, 114]
  | 9 => [92, 116]
  | c => [c]

def quoteBody : List Nat → List Nat
  | [] => []
  | c :: rest => quoteChar c ++ quoteBody rest

def quoteL (l : List Nat) : List Nat := 34 :: (quoteBody l ++ [34])

theorem quoteL_empty : quoteL [] = [34, 34] := by decide

theorem quoteL_quote : quoteL [34] = [34, 92, 34, 34] := by decide

theorem quoteL_backslash : quoteL [92] = [34, 92, 92, 34] := by decide

theorem quoteL_newline : quoteL [10] = [34, 92, 110, 34] := by decide

theorem quoteL_plain (l : List Nat)
    (h : ∀ c ∈ l, c ≠ 34 ∧ c ≠ 92 ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 9) :
    quoteL l = 34 :: (l ++ [34]) := by
  have hbody : quoteBody l = l := by
    induction l with
    | nil => rfl
    | cons c rest ih =>
      have hc := h c List.mem_cons_self
      have hr : ∀ x ∈ rest, x ≠ 34 ∧ x ≠ 92 ∧ x ≠ 10 ∧ x ≠ 13 ∧ x ≠ 9 :=
        fun x hx => h x (List.mem_cons_of_mem c hx)
      have hqc : quoteChar c = [c] := by
        unfold quoteChar
        rcases hc with ⟨h1, h2, h3, h4, h5⟩
        by_cases e1 : c = 34
        · exact absurd e1 h1
        · by_cases e2 : c = 92
          · exact absurd e2 h2
          · by_cases e3 : c = 10
            · exact absurd e3 h3
            · by_cases e4 : c = 13
              · exact absurd e4 h4
              · by_cases e5 : c = 9
                · exact absurd e5 h5
                · simp [quoteChar, e1, e2, e3, e4, e5]
      simp [quoteBody, hqc, ih hr]
  simp [quoteL, hbody]

/-- Printf subset of `golog_format_message`. -/
def formatMsg : List Nat → List (List Nat) → List Nat
  | [], _ => []
  | 37 :: 37 :: rest, args => 37 :: formatMsg rest args
  | 37 :: c :: rest, args =>
    if c = 118 ∨ c = 115 ∨ c = 100 ∨ c = 102 ∨ c = 113 then
      match args with
      | [] => 37 :: 33 :: c :: formatMsg rest []
      | a :: as =>
        (if c = 113 then quoteL a else a) ++ formatMsg rest as
    else 37 :: c :: formatMsg rest args
  | c :: rest, args => c :: formatMsg rest args

theorem formatMsg_nil (args : List (List Nat)) : formatMsg [] args = [] := rfl

theorem formatMsg_percent (args : List (List Nat)) :
    formatMsg [37, 37] args = [37] := rfl

theorem formatMsg_d (a : List Nat) :
    formatMsg [37, 100] [a] = a := by simp [formatMsg]

theorem formatMsg_s (a : List Nat) :
    formatMsg [37, 115] [a] = a := by simp [formatMsg]

theorem formatMsg_q (a : List Nat) :
    formatMsg [37, 113] [a] = quoteL a := by simp [formatMsg]

theorem formatMsg_missing :
    formatMsg [37, 100] [] = [37, 33, 100] := by decide

theorem formatMsg_unknown (a : List Nat) :
    formatMsg [37, 120] [a] = [37, 120] := by simp [formatMsg]

theorem formatMsg_two (a b : List Nat) :
    formatMsg [37, 100, 37, 115] [a, b] = a ++ b := by
  simp [formatMsg]

/-- `golog_sprint`: spaces only between two non-string operands. -/
def sprintAux : List (Bool × List Nat) → Option Bool → List Nat
  | [], _ => []
  | (isStr, text) :: rest, none => text ++ sprintAux rest (some isStr)
  | (isStr, text) :: rest, some prev =>
    (if !prev && !isStr then [32] else []) ++ text ++ sprintAux rest (some isStr)

def sprint (items : List (Bool × List Nat)) : List Nat := sprintAux items none

theorem sprint_nil : sprint [] = [] := rfl
theorem sprint_one (isStr : Bool) (t : List Nat) : sprint [(isStr, t)] = t := by
  cases isStr <;> simp [sprint, sprintAux]
theorem sprint_two_strings (a b : List Nat) :
    sprint [(true, a), (true, b)] = a ++ b := by simp [sprint, sprintAux]
theorem sprint_two_nonstrings (a b : List Nat) :
    sprint [(false, a), (false, b)] = a ++ [32] ++ b := by simp [sprint, sprintAux]
theorem sprint_mixed (a b : List Nat) :
    sprint [(false, a), (true, b)] = a ++ b ∧
    sprint [(true, a), (false, b)] = a ++ b := by
  constructor <;> simp [sprint, sprintAux]

def sprintlnL (texts : List (List Nat)) : List Nat := joinWith [32] texts

theorem sprintln_nil : sprintlnL [] = [] := rfl
theorem sprintln_one (x : List Nat) : sprintlnL [x] = x := rfl
theorem sprintln_two (x y : List Nat) : sprintlnL [x, y] = x ++ [32] ++ y := rfl

/-- `golog_format_line` newline guarantee. -/
def ensureNewline (l : List Nat) : List Nat :=
  if l = [] ∨ l.getLast? ≠ some 10 then l ++ [10] else l

theorem ensureNewline_empty : ensureNewline [] = [10] := by decide

theorem ensureNewline_ends_newline (l : List Nat) :
    (ensureNewline l).getLast? = some 10 := by
  unfold ensureNewline
  by_cases hlast : l.getLast? = some 10
  · have hcond : ¬ (l = [] ∨ l.getLast? ≠ some 10) := by
      intro hh; rcases hh with he | hne
      · rw [he] at hlast; simp at hlast
      · exact hne hlast
    rw [if_neg hcond]
    exact hlast
  · have hcond : l = [] ∨ l.getLast? ≠ some 10 := Or.inr hlast
    rw [if_pos hcond]
    simp [List.getLast?_append]

theorem ensureNewline_idempotent (l : List Nat) :
    ensureNewline (ensureNewline l) = ensureNewline l := by
  have hlast := ensureNewline_ends_newline l
  have hcond : ¬ (ensureNewline l = [] ∨
      (ensureNewline l).getLast? ≠ some 10) := by
    intro hh; rcases hh with he | hne
    · rw [he] at hlast; simp at hlast
    · exact hne hlast
  rw [show ensureNewline (ensureNewline l) =
      (if (ensureNewline l = [] ∨
          (ensureNewline l).getLast? ≠ some 10)
        then ensureNewline l ++ [10] else ensureNewline l) from rfl]
  rw [if_neg hcond]

theorem ensureNewline_existing (l : List Nat) (h : l.getLast? = some 10) :
    ensureNewline l = l := by
  unfold ensureNewline
  have hne : l ≠ [] := by intro he; rw [he] at h; simp at h
  simp [hne, h]

theorem golog_flag_values :
    (1 : Nat) = 1 ∧ (2 : Nat) = 2 ∧ (3 : Nat) = 1 + 2 ∧
    (4 : Nat) = 4 ∧ (32 : Nat) = 32 ∧ (64 : Nat) = 64 := by decide

def needTimeFlag (flags : Nat) : Bool :=
  decide ((flags / 2) % 2 = 1 ∨ (flags / 4) % 2 = 1)

theorem needTimeFlag_std : needTimeFlag 3 = true := by decide
theorem needTimeFlag_date_only : needTimeFlag 1 = false := by decide
theorem needTimeFlag_micro : needTimeFlag 4 = true := by decide
theorem needTimeFlag_utc_only : needTimeFlag 32 = false := by decide

def prefixAfterFlag (flags : Nat) : Bool :=
  decide ((flags / 64) % 2 = 1)

theorem prefixAfterFlag_std : prefixAfterFlag 3 = false := by decide
theorem prefixAfterFlag_msgprefix : prefixAfterFlag 67 = true := by decide

end GoLog

/-! ## Shared byte splitting helpers (used by path/log/scanning models) -/

def splitOnByte (sep : Nat) : List Nat → List (List Nat)
  | [] => [[]]
  | c :: rest =>
    if c = sep then [] :: splitOnByte sep rest
    else
      match splitOnByte sep rest with
      | [] => [[c]]
      | head :: tail => (c :: head) :: tail

def repeatByte (b : Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => b :: repeatByte b n

theorem repeatByte_length (b n : Nat) : (repeatByte b n).length = n := by
  induction n with
  | zero => rfl
  | succ n ih => simp [repeatByte, ih]

theorem splitOnByte_cons_ne (sep c : Nat) (rest : List Nat) (h : c ≠ sep) :
    splitOnByte sep (c :: rest) =
      match splitOnByte sep rest with
      | [] => [[c]]
      | head :: tail => (c :: head) :: tail := by
  simp [splitOnByte, h]

theorem splitOnByte_cons_sep (sep : Nat) (rest : List Nat) :
    splitOnByte sep (sep :: rest) = [] :: splitOnByte sep rest := by
  simp [splitOnByte]

theorem splitOnByte_no_sep (sep : Nat) (l : List Nat) (h : sep ∉ l) :
    splitOnByte sep l = [l] := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
    have hc : c ≠ sep := fun hc => h (by simp [hc])
    have hr : sep ∉ rest := fun hm => h (List.mem_cons_of_mem c hm)
    rw [splitOnByte_cons_ne sep c rest hc, ih hr]

theorem splitOnByte_nonempty (sep : Nat) (l : List Nat) :
    splitOnByte sep l ≠ [] := by
  induction l with
  | nil => simp [splitOnByte]
  | cons c rest ih =>
    by_cases hc : c = sep
    · subst hc; rw [splitOnByte_cons_sep]; simp
    · rw [splitOnByte_cons_ne sep c rest hc]
      cases hparts : splitOnByte sep rest with
      | nil => exact absurd hparts ih
      | cons head tail => simp

theorem splitOnByte_mem_no_sep (sep c : Nat) (l : List Nat) (p : List Nat)
    (hp : p ∈ splitOnByte sep l) (hc : c ∈ p) : c ≠ sep := by
  revert c p
  induction l with
  | nil =>
    intro c p hp hc
    simp [splitOnByte] at hp
    rw [hp] at hc
    simp at hc
  | cons x xs ih =>
    intro c p hp hc
    by_cases hx : x = sep
    · subst hx
      rw [splitOnByte_cons_sep] at hp
      rcases List.mem_cons.mp hp with hp0 | hp'
      · rw [hp0] at hc
        simp at hc
      · exact ih c p hp' hc
    · rw [splitOnByte_cons_ne sep x xs hx] at hp
      cases hparts : splitOnByte sep xs with
      | nil =>
        rw [hparts] at hp
        simp only [List.mem_singleton] at hp
        rw [hp] at hc
        rcases List.mem_cons.mp hc with hcx | hc'
        · intro h
          exact hx (hcx.symm.trans h)
        · simp at hc'
      | cons head tail =>
        rw [hparts] at hp
        simp only [List.mem_cons] at hp
        rcases hp with hp0 | hp'
        · rw [hp0] at hc
          rcases List.mem_cons.mp hc with hcx | hc'
          · intro h
            exact hx (hcx.symm.trans h)
          · exact ih c head (by rw [hparts]; simp) hc'
        · exact ih c p (by rw [hparts]; exact List.mem_cons_of_mem head hp') hc

def nonEmptyParts (sep : Nat) (l : List Nat) : List (List Nat) :=
  (splitOnByte sep l).filter (fun p => !p.isEmpty)

theorem nonEmptyParts_nil (sep : Nat) : nonEmptyParts sep [] = [] := by
  simp [nonEmptyParts, splitOnByte]

theorem nonEmptyParts_mem_nonempty (sep : Nat) (l p : List Nat)
    (hp : p ∈ nonEmptyParts sep l) : p ≠ [] := by
  unfold nonEmptyParts at hp
  rw [List.mem_filter] at hp
  intro hnil
  subst hnil
  simp at hp

theorem nonEmptyParts_mem_no_sep (sep c : Nat) (l p : List Nat)
    (hp : p ∈ nonEmptyParts sep l) (hc : c ∈ p) : c ≠ sep := by
  unfold nonEmptyParts at hp
  rw [List.mem_filter] at hp
  exact splitOnByte_mem_no_sep sep c l p hp.1 hc

theorem nonEmptyParts_no_sep_input (sep : Nat) (l : List Nat) (h : sep ∉ l) :
    nonEmptyParts sep l = if l = [] then [] else [l] := by
  unfold nonEmptyParts
  rw [splitOnByte_no_sep sep l h]
  cases l with
  | nil => rfl
  | cons c rest => rfl

/-! ## `gostructs.x` — HostLayout marker -/

namespace GoStructs

structure HostLayoutModel where
  reserved : Int

def hostLayoutModel : HostLayoutModel := { reserved := 0 }

theorem hostLayout_reserved_zero : hostLayoutModel.reserved = 0 := rfl

theorem hostLayout_unique (x : HostLayoutModel) (h : x.reserved = 0) :
    x = hostLayoutModel := by
  cases x
  simp [hostLayoutModel] at h ⊢
  exact h

end GoStructs

/-! ## `goweak.x` — pointer handle model -/

namespace GoWeak

structure WeakPointerModel where
  value : Nat
  present : Bool

def weakMake (value : Nat) : WeakPointerModel := { value := value, present := true }

def weakPointerValue (p : WeakPointerModel) : Option Nat :=
  if p.present then some p.value else none

def weakPointerClear (p : WeakPointerModel) : WeakPointerModel :=
  { p with present := false }

theorem weakMake_present (v : Nat) : (weakMake v).present = true := rfl

theorem weakMake_value (v : Nat) : (weakMake v).value = v := rfl

theorem weakPointerValue_make (v : Nat) :
    weakPointerValue (weakMake v) = some v := by
  simp [weakPointerValue, weakMake]

theorem weakPointerValue_clear (p : WeakPointerModel) :
    weakPointerValue (weakPointerClear p) = none := by
  simp [weakPointerValue, weakPointerClear]

theorem weakPointerValue_none_iff (p : WeakPointerModel) :
    weakPointerValue p = none ↔ p.present = false := by
  unfold weakPointerValue
  cases p.present <;> simp

theorem weakPointerValue_some_iff (p : WeakPointerModel) (v : Nat) :
    weakPointerValue p = some v ↔ p.present = true ∧ p.value = v := by
  unfold weakPointerValue
  cases h : p.present <;> simp [h]

theorem weakPointerClear_idempotent (p : WeakPointerModel) :
    weakPointerClear (weakPointerClear p) = weakPointerClear p := rfl

theorem weakPointerClear_present_false (p : WeakPointerModel) :
    (weakPointerClear p).present = false := rfl

theorem weakPointerClear_value (p : WeakPointerModel) :
    (weakPointerClear p).value = p.value := rfl

end GoWeak

/-! ## `gounique.x` — canonical scalar keys and interning model -/

namespace GoUnique

inductive UniqueVar where
  | str (s : List Nat)
  | intV (n : Int)
  | boolV (b : Bool)
  | charV (c : Nat)
  | floatV (f : Int)
  | other (tag : Nat)

def uniqueKey : UniqueVar → Option (List Nat)
  | .str s => some (strC "s:" ++ s)
  | .intV n => some (strC "i:" ++ GoQuick.intRepr n)
  | .boolV b => some (strC "b:" ++ if b then strC "true" else strC "false")
  | .charV c => some (strC "c:" ++ GoQuick.intRepr (Int.ofNat c))
  | .floatV f => some (strC "f:" ++ GoQuick.intRepr f)
  | .other _ => none

theorem uniqueKey_other (tag : Nat) : uniqueKey (.other tag) = none := rfl

theorem uniqueKey_str_head (s : List Nat) :
    ∃ rest, uniqueKey (.str s) = some (115 :: rest) := by
  refine ⟨strC ":" ++ s, ?_⟩
  simp [uniqueKey, strC]

theorem uniqueKey_int_head (n : Int) :
    ∃ rest, uniqueKey (.intV n) = some (105 :: rest) := by
  refine ⟨strC ":" ++ GoQuick.intRepr n, ?_⟩
  simp [uniqueKey, strC]

theorem uniqueKey_bool_head (b : Bool) :
    ∃ rest, uniqueKey (.boolV b) = some (98 :: rest) := by
  cases b
  · exact ⟨strC ":false", by decide⟩
  · exact ⟨strC ":true", by decide⟩

theorem uniqueKey_str_injective (a b : List Nat)
    (h : uniqueKey (.str a) = uniqueKey (.str b)) : a = b := by
  simp only [uniqueKey, Option.some.injEq] at h
  have hd := congrArg (List.drop 2) h
  simpa [strC] using hd

theorem uniqueKey_str_ne_int (a : List Nat) (n : Int) :
    uniqueKey (.str a) ≠ uniqueKey (.intV n) := by
  intro h
  have hs : strC "s:" = [115, 58] := by decide
  have hi : strC "i:" = [105, 58] := by decide
  simp only [uniqueKey, Option.some.injEq] at h
  rw [hs, hi] at h
  simp at h

theorem uniqueKey_other_none_iff (v : UniqueVar) :
    uniqueKey v = none ↔ ∃ tag, v = .other tag := by
  cases v <;> simp [uniqueKey]

/-- Functional registry model: key to handle id, plus fresh next id. -/
def uniqueMakeWith (reg : List Nat → Option Nat) (next : Nat) (v : UniqueVar) :
    Nat × (List Nat → Option Nat) × Nat :=
  match uniqueKey v with
  | none => (next, reg, next + 1)
  | some k =>
    match reg k with
    | some h => (h, reg, next)
    | none =>
      (next, (fun k' => if k' = k then some next else reg k'), next + 1)

theorem uniqueMakeWith_other (reg next tag) :
    (uniqueMakeWith reg next (.other tag)).1 = next ∧
    (uniqueMakeWith reg next (.other tag)).2.1 = reg ∧
    (uniqueMakeWith reg next (.other tag)).2.2 = next + 1 := by
  simp [uniqueMakeWith, uniqueKey]

theorem uniqueMakeWith_hit (reg next v k h)
    (hk : uniqueKey v = some k) (hr : reg k = some h) :
    (uniqueMakeWith reg next v).1 = h ∧
    (uniqueMakeWith reg next v).2.1 = reg ∧
    (uniqueMakeWith reg next v).2.2 = next := by
  simp [uniqueMakeWith, hk, hr]

theorem uniqueMakeWith_miss (reg next v k)
    (hk : uniqueKey v = some k) (hr : reg k = none) :
    (uniqueMakeWith reg next v).1 = next ∧
    (uniqueMakeWith reg next v).2.1 k = some next ∧
    (uniqueMakeWith reg next v).2.2 = next + 1 := by
  simp [uniqueMakeWith, hk, hr]

theorem uniqueMakeWith_miss_preserves (reg next v k k')
    (hk : uniqueKey v = some k) (hr : reg k = none) (hne : k' ≠ k) :
    (uniqueMakeWith reg next v).2.1 k' = reg k' := by
  simp [uniqueMakeWith, hk, hr, hne]

end GoUnique

/-! ## `goextra.x` — small process/builder helpers -/

namespace GoExtra

def bufferAvailableBuffer : List Nat := []

theorem buffer_available_length : bufferAvailableBuffer.length = 0 := rfl

def builderGrowAccepts (n : Int) : Bool := decide (0 ≤ n)

theorem builderGrow_negative_rejected (n : Int) (h : n < 0) :
    builderGrowAccepts n = false := by
  simp [builderGrowAccepts, h]

theorem builderGrow_nonneg_ok (n : Int) (h : 0 ≤ n) :
    builderGrowAccepts n = true := by
  simp [builderGrowAccepts, h]

structure ExecCmdModel where
  started : Bool
  finished : Bool
  handle : Int

inductive HandleOutcome where
  | ok (handle : Int)
  | invalidInput (message : List Nat)

def withHandle (cmd : ExecCmdModel) : HandleOutcome :=
  if !cmd.started then
    .invalidInput (strC "goextra: process has not been started")
  else if cmd.finished then
    .invalidInput (strC "goextra: process already finished")
  else .ok cmd.handle

theorem withHandle_not_started (cmd : ExecCmdModel) (h : cmd.started = false) :
    withHandle cmd = .invalidInput (strC "goextra: process has not been started") := by
  simp [withHandle, h]

theorem withHandle_finished (cmd : ExecCmdModel) (h1 : cmd.started = true)
    (h2 : cmd.finished = true) :
    withHandle cmd = .invalidInput (strC "goextra: process already finished") := by
  simp [withHandle, h1, h2]

theorem withHandle_ok (cmd : ExecCmdModel) (h1 : cmd.started = true)
    (h2 : cmd.finished = false) :
    withHandle cmd = .ok cmd.handle := by
  simp [withHandle, h1, h2]

theorem withHandle_ok_iff (cmd : ExecCmdModel) (h : Int) :
    withHandle cmd = .ok h ↔ cmd.started = true ∧ cmd.finished = false ∧ cmd.handle = h := by
  unfold withHandle
  cases hs : cmd.started <;> cases hf : cmd.finished <;> simp [hs, hf]

end GoExtra

/-! ## `gofmtsrc.x` — formatting pipeline result mapping -/

namespace GoFmtSrc

inductive FmtSrcOut where
  | ok (data : List Nat)
  | invalidInput (msg : List Nat)
  | passthrough (msg : List Nat)

def formatSourceModel (decoded : Option (List Nat)) (decodeErr : List Nat)
    (parsed : Option (List Nat)) (parseErr : List Nat)
    (print : List Nat → List Nat) : FmtSrcOut :=
  match decoded with
  | none => .passthrough decodeErr
  | some _ =>
    match parsed with
    | none => .invalidInput (strC "format: " ++ parseErr)
    | some ast => .ok (print ast)

theorem formatSource_decode_error (decodeErr : List Nat)
    (parsed : Option (List Nat)) (parseErr : List Nat) (print : List Nat → List Nat) :
    formatSourceModel none decodeErr parsed parseErr print = .passthrough decodeErr := rfl

theorem formatSource_parse_error (text parseErr : List Nat)
    (print : List Nat → List Nat) :
    formatSourceModel (some text) [] none parseErr print =
      .invalidInput (strC "format: " ++ parseErr) := rfl

theorem formatSource_parse_error_prefix (text parseErr : List Nat)
    (print : List Nat → List Nat) :
    ∃ rest, formatSourceModel (some text) [] none parseErr print =
      .invalidInput (strC "format: " ++ rest) :=
  ⟨parseErr, rfl⟩

theorem formatSource_ok (text ast : List Nat) (parseErr : List Nat)
    (print : List Nat → List Nat) :
    formatSourceModel (some text) [] (some ast) parseErr print = .ok (print ast) := rfl

theorem formatSource_ok_iff (decoded parsed : Option (List Nat)) (decodeErr parseErr : List Nat)
    (print : List Nat → List Nat) (out : List Nat) :
    formatSourceModel decoded decodeErr parsed parseErr print = .ok out ↔
      ∃ ast, decoded.isSome = true ∧ parsed = some ast ∧ print ast = out := by
  unfold formatSourceModel
  cases decoded with
  | none => simp
  | some text =>
    cases parsed with
    | none => simp
    | some ast => simp

end GoFmtSrc

/-! ## `gofmtx.x` — format-string construction, padding, sprint/scan helpers -/

namespace GoFmtx

theorem fmtBoolFalseOfNeTrue (b : Bool) (h : b ≠ true) : b = false := by
  cases b <;> simp_all

def fmtNatText (n : Nat) : List Nat := (Nat.toDigits 10 n).map Char.toNat

theorem fmtNatText_zero : fmtNatText 0 = [48] := by decide
theorem fmtNatText_12 : fmtNatText 12 = [49, 50] := by decide

def fmtFormatString (flags : List Nat) (hasWidth : Bool) (width : Nat)
    (hasPrec : Bool) (prec : Nat) (verb : Nat) : List Nat :=
  ((37 :: flags) ++ ((if hasWidth then fmtNatText width else []) ++
    (if hasPrec then 46 :: fmtNatText prec else []))) ++ [verb]

theorem fmtFormatString_head (flags : List Nat) (hw : Bool) (width : Nat)
    (hp : Bool) (prec verb : Nat) :
    (fmtFormatString flags hw width hp prec verb).head? = some 37 := by
  unfold fmtFormatString
  simp

theorem fmtFormatString_last (flags : List Nat) (hw : Bool) (width : Nat)
    (hp : Bool) (prec : Nat) (verb : Nat) :
    (fmtFormatString flags hw width hp prec verb).getLast? = some verb := by
  unfold fmtFormatString
  rw [List.getLast?_append]
  simp

theorem fmtFormatString_no_width_precision (flags : List Nat) (verb : Nat) :
    fmtFormatString flags false 0 false 0 verb = (37 :: flags) ++ [verb] := by
  simp [fmtFormatString]

theorem fmtFormatString_example :
    fmtFormatString [] true 12 false 0 100 = [37, 49, 50, 100] := by decide

/-- Width/precision padding block of `gofmtx_format_verb`. -/
def fmtPadText (text : List Nat) (width : Nat) (hasWidth leftAlign zeroPad numeric : Bool) :
    List Nat :=
  if hasWidth && text.length < width then
    let padLen := width - text.length
    if leftAlign then text ++ repeatByte 32 padLen
    else if zeroPad && numeric then
      match text with
      | [] => repeatByte 48 padLen
      | c :: rest =>
        if c = 45 ∨ c = 43 then [c] ++ repeatByte 48 padLen ++ rest
        else repeatByte 48 padLen ++ text
    else repeatByte 32 padLen ++ text
  else text

theorem fmtPadText_no_width (text : List Nat) (width : Nat) (left zero num : Bool) :
    fmtPadText text width false left zero num = text := by
  simp [fmtPadText]

theorem fmtPadText_wide (text : List Nat) (width : Nat) (left zero num : Bool)
    (h : width ≤ text.length) :
    fmtPadText text width true left zero num = text := by
  unfold fmtPadText
  have hlt : ¬ text.length < width := by omega
  simp [hlt]

theorem fmtPadText_left (text : List Nat) (width : Nat) (zero num : Bool)
    (hshort : text.length < width) :
    fmtPadText text width true true zero num =
      text ++ repeatByte 32 (width - text.length) := by
  simp [fmtPadText, hshort]

theorem fmtPadText_right_space (text : List Nat) (width : Nat) (zero num : Bool)
    (hshort : text.length < width) (hzn : (zero && num) = false) :
    fmtPadText text width true false zero num =
      repeatByte 32 (width - text.length) ++ text := by
  simp [fmtPadText, hshort, hzn]

theorem fmtPadText_zero_nosign (rest : List Nat) (c : Nat) (width : Nat)
    (hshort : (c :: rest).length < width) (hnot : ¬ (c = 45 ∨ c = 43)) :
    fmtPadText (c :: rest) width true false true true =
      repeatByte 48 (width - (c :: rest).length) ++ (c :: rest) := by
  unfold fmtPadText
  have hshort' : rest.length + 1 < width := by simpa using hshort
  have hcond : (true && decide ((c :: rest).length < width)) = true := by
    simp [hshort']
  rw [if_pos hcond]
  dsimp only
  simp only [Bool.false_eq_true, if_false, Bool.true_and, if_true]
  rw [if_neg hnot]

theorem fmtPadText_zero_sign (rest : List Nat) (c : Nat) (width : Nat)
    (hshort : (c :: rest).length < width) (hsign : c = 45 ∨ c = 43) :
    fmtPadText (c :: rest) width true false true true =
      [c] ++ repeatByte 48 (width - (c :: rest).length) ++ rest := by
  unfold fmtPadText
  have hshort' : rest.length + 1 < width := by simpa using hshort
  have hcond : (true && decide ((c :: rest).length < width)) = true := by
    simp [hshort']
  rw [if_pos hcond]
  dsimp only
  simp only [Bool.false_eq_true, if_false, Bool.true_and, if_true]
  rw [if_pos hsign]

theorem fmtPadText_length (text : List Nat) (width : Nat)
    (left zero num : Bool) :
    (fmtPadText text width true left zero num).length = max width text.length := by
  by_cases hlt : text.length < width
  · rw [Nat.max_eq_left (Nat.le_of_lt hlt)]
    cases left with
    | true =>
      rw [fmtPadText_left text width zero num hlt]
      simp [repeatByte_length, List.length_append]
      omega
    | false =>
      by_cases hz : (zero && num) = true
      · have hz0 : zero = true := by cases zero <;> cases num <;> simp_all
        have hz1 : num = true := by cases zero <;> cases num <;> simp_all
        subst hz0; subst hz1
        cases text with
        | nil =>
          unfold fmtPadText
          have hcond : (true && decide (([] : List Nat).length < width)) = true := by
            simp; omega
          rw [if_pos hcond]
          dsimp only
          simp only [Bool.false_eq_true, if_false, Bool.true_and, if_true]
          simp [repeatByte_length]
        | cons c rest =>
          have hlen : (c :: rest).length = rest.length + 1 := rfl
          rw [hlen] at hlt
          by_cases hsign : c = 45 ∨ c = 43
          · rw [fmtPadText_zero_sign rest c width hlt hsign]
            simp [repeatByte_length, List.length_append]
            omega
          · rw [fmtPadText_zero_nosign rest c width hlt hsign]
            simp [repeatByte_length, List.length_append]
            omega
      · have hz' := fmtBoolFalseOfNeTrue (zero && num) hz
        rw [fmtPadText_right_space text width zero num hlt hz']
        simp [repeatByte_length, List.length_append]
        omega
  · rw [Nat.max_eq_right (by omega)]
    unfold fmtPadText
    rw [if_neg (by simp [hlt])]

inductive FmtVal where
  | intV (n : Int)
  | floatV (f : Int)
  | boolV (b : Bool)
  | strV (s : List Nat)
  | other

def fmtParseDigits (acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: rest =>
    if 48 ≤ c ∧ c ≤ 57 then fmtParseDigits (acc * 10 + (c - 48)) rest
    else none

def fmtParseIntText : List Nat → Int
  | 45 :: rest =>
    match fmtParseDigits 0 rest with
    | some n => -(Int.ofNat n)
    | none => 0
  | l =>
    match fmtParseDigits 0 l with
    | some n => Int.ofNat n
    | none => 0

def fmtToInteger : FmtVal → Int
  | .intV n => n
  | .floatV f => f
  | .boolV true => 1
  | .boolV false => 0
  | .strV s => fmtParseIntText s
  | .other => 0

theorem fmtToInteger_int (n : Int) : fmtToInteger (.intV n) = n := rfl
theorem fmtToInteger_float (f : Int) : fmtToInteger (.floatV f) = f := rfl
theorem fmtToInteger_bool_true : fmtToInteger (.boolV true) = 1 := rfl
theorem fmtToInteger_bool_false : fmtToInteger (.boolV false) = 0 := rfl
theorem fmtToInteger_other : fmtToInteger .other = 0 := rfl
theorem fmtToInteger_string_42 : fmtToInteger (.strV (strC "42")) = 42 := by decide
theorem fmtToInteger_string_bad : fmtToInteger (.strV (strC "x")) = 0 := by decide

def fmtValueText : FmtVal → List Nat
  | .intV n => GoQuick.intRepr n
  | .floatV f => GoQuick.intRepr f
  | .boolV true => strC "true"
  | .boolV false => strC "false"
  | .strV s => s
  | .other => []

def fmtIsString : FmtVal → Bool
  | .strV _ => true
  | _ => false

def fmtSprintAux : Bool → List FmtVal → List Nat
  | _, [] => []
  | prev, x :: xs =>
    (if prev && !fmtIsString x then [32] else []) ++
      fmtValueText x ++ fmtSprintAux (!fmtIsString x) xs

def fmtSprint (xs : List FmtVal) : List Nat := fmtSprintAux false xs

theorem fmtSprint_nil : fmtSprint [] = [] := rfl

theorem fmtSprint_one (v : FmtVal) : fmtSprint [v] = fmtValueText v := by
  cases v <;> simp [fmtSprint, fmtSprintAux, fmtIsString, fmtValueText]

theorem fmtSprint_two_strings (a b : List Nat) :
    fmtSprint [.strV a, .strV b] = a ++ b := by
  simp [fmtSprint, fmtSprintAux, fmtIsString, fmtValueText]

theorem fmtSprint_two_ints (a b : Int) :
    fmtSprint [.intV a, .intV b] =
      GoQuick.intRepr a ++ [32] ++ GoQuick.intRepr b := by
  simp [fmtSprint, fmtSprintAux, fmtIsString, fmtValueText, List.append_assoc]

theorem fmtSprint_int_string (a : Int) (b : List Nat) :
    fmtSprint [.intV a, .strV b] = GoQuick.intRepr a ++ b := by
  simp [fmtSprint, fmtSprintAux, fmtIsString, fmtValueText, List.append_assoc]

theorem fmtSprint_string_int (a : List Nat) (b : Int) :
    fmtSprint [.strV a, .intV b] = a ++ GoQuick.intRepr b := by
  simp [fmtSprint, fmtSprintAux, fmtIsString, fmtValueText, List.append_assoc]

def fmtSprintln (xs : List FmtVal) : List Nat :=
  joinWith [32] (xs.map fmtValueText) ++ [10]

theorem fmtSprintln_nil : fmtSprintln [] = [10] := by simp [fmtSprintln, joinWith]

theorem fmtSprintln_one (v : FmtVal) :
    fmtSprintln [v] = fmtValueText v ++ [10] := by
  simp [fmtSprintln, joinWith]

theorem fmtSprintln_two (a b : FmtVal) :
    fmtSprintln [a, b] = fmtValueText a ++ [32] ++ fmtValueText b ++ [10] := by
  simp [fmtSprintln, joinWith, List.append_assoc]

theorem fmtSprintln_ends_newline (xs : List FmtVal) :
    (fmtSprintln xs).getLast? = some 10 := by
  unfold fmtSprintln
  simp [List.getLast?_append]

theorem fmtSprintln_length_pos (xs : List FmtVal) : 0 < (fmtSprintln xs).length := by
  unfold fmtSprintln
  simp

structure ScanState where
  input : List Nat
  pos : Nat
  lastPos : Nat
  width : Nat
  hasWidth : Bool

def scanRead (s : ScanState) (count : Nat) : List Nat × ScanState :=
  if count = 0 ∨ s.pos ≥ s.input.length then ([], s)
  else
    let take := min count (s.input.length - s.pos)
    ((s.input.drop s.pos).take take,
      { s with pos := s.pos + take, lastPos := s.pos,
               width := take, hasWidth := true })

theorem scanRead_zero (s : ScanState) : scanRead s 0 = ([], s) := by
  simp [scanRead]

theorem scanRead_at_end (s : ScanState) (count : Nat)
    (h : s.pos ≥ s.input.length) : scanRead s count = ([], s) := by
  unfold scanRead
  have hcond : count = 0 ∨ s.pos ≥ s.input.length := Or.inr h
  rw [if_pos hcond]

theorem scanRead_progress (s : ScanState) (count : Nat)
    (hcount : 0 < count) (hpos : s.pos < s.input.length) :
    let r := scanRead s count
    let k := min count (s.input.length - s.pos)
    r.1 = (s.input.drop s.pos).take k ∧
    r.1.length = k ∧
    r.2.pos = s.pos + k ∧
    r.2.pos ≤ s.input.length ∧
    r.2.lastPos = s.pos ∧
    r.2.width = k ∧
    r.2.hasWidth = true ∧
    r.2.input = s.input := by
  unfold scanRead
  have hnot : ¬ (count = 0 ∨ s.pos ≥ s.input.length) := by omega
  rw [if_neg hnot]
  dsimp only
  refine ⟨rfl, ?_, rfl, ?_, rfl, rfl, rfl, rfl⟩
  · rw [List.length_take, List.length_drop]
    exact Nat.min_eq_left (Nat.min_le_right _ _)
  · have hk := Nat.min_le_right count (s.input.length - s.pos)
    omega

theorem scanRead_advances (s : ScanState) (count : Nat)
    (hcount : 0 < count) (hpos : s.pos < s.input.length) :
    s.pos < (scanRead s count).2.pos := by
  have hp := scanRead_progress s count hcount hpos
  have hk : 0 < min count (s.input.length - s.pos) := by
    have : 0 < s.input.length - s.pos := by omega
    exact Nat.lt_min.mpr ⟨hcount, this⟩
  rw [hp.2.2.1]
  omega

def scanReadRune (s : ScanState) : Option Nat × ScanState :=
  if s.pos ≥ s.input.length then (none, s)
  else
    match s.input[s.pos]? with
    | none => (none, s)
    | some c =>
      (some c, { s with pos := s.pos + 1, lastPos := s.pos,
                        width := 1, hasWidth := true })

theorem scanReadRune_eof (s : ScanState) (h : s.pos ≥ s.input.length) :
    scanReadRune s = (none, s) := by
  unfold scanReadRune
  rw [if_pos h]

theorem scanReadRune_some (s : ScanState) (c : Nat)
    (hpos : s.pos < s.input.length) (hget : s.input[s.pos]? = some c) :
    scanReadRune s =
      (some c, { s with pos := s.pos + 1, lastPos := s.pos,
                        width := 1, hasWidth := true }) := by
  unfold scanReadRune
  have hnot : ¬ s.pos ≥ s.input.length := by omega
  rw [if_neg hnot]
  simp [hget]

def scanUnreadRune (s : ScanState) : Bool × ScanState :=
  if s.pos ≤ s.lastPos then (false, s)
  else (true, { s with pos := s.lastPos })

theorem scanUnreadRune_false (s : ScanState) (h : s.pos ≤ s.lastPos) :
    scanUnreadRune s = (false, s) := by
  unfold scanUnreadRune
  rw [if_pos h]

theorem scanUnreadRune_true (s : ScanState) (h : s.lastPos < s.pos) :
    scanUnreadRune s = (true, { s with pos := s.lastPos }) := by
  unfold scanUnreadRune
  have hnot : ¬ s.pos ≤ s.lastPos := by omega
  rw [if_neg hnot]

theorem scanReadRune_unread (s : ScanState) (c : Nat)
    (hpos : s.pos < s.input.length) (hget : s.input[s.pos]? = some c) :
    (scanUnreadRune (scanReadRune s).2).1 = true ∧
    (scanUnreadRune (scanReadRune s).2).2.pos = s.pos := by
  rw [scanReadRune_some s c hpos hget]
  dsimp only
  have hlt : s.pos < s.pos + 1 := by omega
  rw [scanUnreadRune_true _ hlt]
  simp

theorem scanUnreadRune_idempotent (s : ScanState) :
    (scanUnreadRune (scanUnreadRune s).2).2 = (scanUnreadRune s).2 := by
  by_cases h : s.pos ≤ s.lastPos
  · rw [scanUnreadRune_false s h]
    exact congrArg Prod.snd (scanUnreadRune_false s h)
  · have hlt : s.lastPos < s.pos := by omega
    rw [scanUnreadRune_true s hlt]
    dsimp only
    have hle : s.lastPos ≤ s.lastPos := by omega
    rw [scanUnreadRune_false _ hle]

def fmtIsSpaceByte (c : Nat) : Bool :=
  c = 32 || c = 9 || c = 10 || c = 13 || c = 11 || c = 12

theorem fmtIsSpaceByte_examples :
    fmtIsSpaceByte 32 = true ∧ fmtIsSpaceByte 9 = true ∧
    fmtIsSpaceByte 10 = true ∧ fmtIsSpaceByte 65 = false := by decide

def fmtSkipLeading : List Nat → List Nat
  | [] => []
  | c :: rest => if fmtIsSpaceByte c then fmtSkipLeading rest else c :: rest

def skipSpacePrefixLen : List Nat → Nat
  | [] => 0
  | c :: rest => if fmtIsSpaceByte c then 1 + skipSpacePrefixLen rest else 0

theorem skipSpacePrefixLen_le (l : List Nat) : skipSpacePrefixLen l ≤ l.length := by
  induction l with
  | nil => simp [skipSpacePrefixLen]
  | cons c rest ih =>
    unfold skipSpacePrefixLen
    by_cases h : fmtIsSpaceByte c = true
    · simp [h, ih]; omega
    · simp [h]

theorem fmtSkipLeading_nonspace (l : List Nat) (c : Nat)
    (h : (fmtSkipLeading l).head? = some c) : fmtIsSpaceByte c = false := by
  induction l with
  | nil => simp [fmtSkipLeading] at h
  | cons x rest ih =>
    unfold fmtSkipLeading at h
    by_cases hx : fmtIsSpaceByte x = true
    · simp [hx] at h
      exact ih h
    · have hxf := fmtBoolFalseOfNeTrue (fmtIsSpaceByte x) hx
      simp [hxf] at h
      rw [← h]
      exact hxf

theorem skipSpacePrefixLen_skipLeading (l : List Nat) :
    skipSpacePrefixLen (fmtSkipLeading l) = 0 := by
  cases h : fmtSkipLeading l with
  | nil => simp [skipSpacePrefixLen]
  | cons c rest =>
    have hns := fmtSkipLeading_nonspace l c (by rw [h]; rfl)
    simp [skipSpacePrefixLen, hns]

theorem drop_skipSpacePrefixLen (l : List Nat) :
    l.drop (skipSpacePrefixLen l) = fmtSkipLeading l := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
    by_cases hc : fmtIsSpaceByte c = true
    · have hskip : skipSpacePrefixLen (c :: rest) = 1 + skipSpacePrefixLen rest := by
        simp [skipSpacePrefixLen, hc]
      rw [hskip]
      have hdrop : (c :: rest).drop (1 + skipSpacePrefixLen rest) =
          rest.drop (skipSpacePrefixLen rest) := by
        rw [Nat.add_comm, List.drop_succ_cons]
      rw [hdrop, ih]
      simp [fmtSkipLeading, hc]
    · have hcf := fmtBoolFalseOfNeTrue (fmtIsSpaceByte c) hc
      have hskip : skipSpacePrefixLen (c :: rest) = 0 := by
        simp [skipSpacePrefixLen, hcf]
      rw [hskip]
      simp [fmtSkipLeading, hcf]

def fmtSkipSpaces (s : ScanState) : ScanState :=
  { s with pos := s.pos + skipSpacePrefixLen (s.input.drop s.pos) }

theorem fmtSkipSpaces_ge (s : ScanState) :
    s.pos ≤ (fmtSkipSpaces s).pos := by
  simp [fmtSkipSpaces]

theorem fmtSkipSpaces_le (s : ScanState) (h : s.pos ≤ s.input.length) :
    (fmtSkipSpaces s).pos ≤ s.input.length := by
  unfold fmtSkipSpaces
  dsimp only
  have hle := skipSpacePrefixLen_le (s.input.drop s.pos)
  rw [List.length_drop] at hle
  omega

theorem fmtSkipSpaces_idempotent (s : ScanState) :
    fmtSkipSpaces (fmtSkipSpaces s) = fmtSkipSpaces s := by
  unfold fmtSkipSpaces
  dsimp only
  have hdrop : s.input.drop (s.pos + skipSpacePrefixLen (s.input.drop s.pos)) =
      fmtSkipLeading (s.input.drop s.pos) := by
    rw [← List.drop_drop, drop_skipSpacePrefixLen]
  rw [hdrop, skipSpacePrefixLen_skipLeading]
  simp

theorem fmtSkipSpaces_stop (s : ScanState) (c : Nat)
    (h : s.input[(fmtSkipSpaces s).pos]? = some c) :
    fmtIsSpaceByte c = false := by
  unfold fmtSkipSpaces at h
  dsimp only at h
  have hdrop : s.input.drop (s.pos + skipSpacePrefixLen (s.input.drop s.pos)) =
      fmtSkipLeading (s.input.drop s.pos) := by
    rw [← List.drop_drop, drop_skipSpacePrefixLen]
  have hget : (s.input.drop (s.pos + skipSpacePrefixLen (s.input.drop s.pos))).head? = some c := by
    rw [List.head?_drop]
    exact h
  rw [hdrop] at hget
  exact fmtSkipLeading_nonspace (s.input.drop s.pos) c hget

def takeWhileP (p : Nat → Bool) : List Nat → List Nat
  | [] => []
  | c :: rest => if p c then c :: takeWhileP p rest else []

theorem takeWhileP_all (p : Nat → Bool) (l : List Nat) (c : Nat)
    (hc : c ∈ takeWhileP p l) : p c = true := by
  induction l with
  | nil => simp [takeWhileP] at hc
  | cons x rest ih =>
    unfold takeWhileP at hc
    by_cases hx : p x = true
    · simp only [hx, if_true, List.mem_cons] at hc
      rcases hc with rfl | hc'
      · exact hx
      · exact ih hc'
    · have hxf : p x = false := by cases p x <;> simp_all
      simp [hxf] at hc

theorem takeWhileP_stop (p : Nat → Bool) (l : List Nat) (c : Nat)
    (h : (l.drop (takeWhileP p l).length).head? = some c) : p c = false := by
  induction l with
  | nil => simp [takeWhileP] at h
  | cons x rest ih =>
    unfold takeWhileP at h
    by_cases hx : p x = true
    · simp only [hx, if_true] at h
      exact ih h
    · have hxf := fmtBoolFalseOfNeTrue (p x) hx
      simp [takeWhileP, hxf] at h
      rw [← h]
      exact hxf

theorem takeWhileP_length_le (p : Nat → Bool) (l : List Nat) :
    (takeWhileP p l).length ≤ l.length := by
  induction l with
  | nil => simp [takeWhileP]
  | cons x rest ih =>
    unfold takeWhileP
    by_cases hx : p x = true
    · simp [hx]; omega
    · simp [hx]

def scanToken (s : ScanState) (skipSpaceFirst : Bool) (p : Nat → Bool) :
    List Nat × ScanState :=
  let start := if skipSpaceFirst then (fmtSkipSpaces s).pos else s.pos
  let tok := takeWhileP p (s.input.drop start)
  (tok, { s with pos := start + tok.length, width := tok.length,
                 hasWidth := true })

theorem scanToken_fields (s : ScanState) (skipSpaceFirst : Bool) (p : Nat → Bool) :
    (scanToken s skipSpaceFirst p).2.hasWidth = true ∧
    (scanToken s skipSpaceFirst p).2.width = (scanToken s skipSpaceFirst p).1.length ∧
    (scanToken s skipSpaceFirst p).2.input = s.input := by
  simp [scanToken]

theorem scanToken_all (s : ScanState) (skipSpaceFirst : Bool) (p : Nat → Bool) (c : Nat)
    (hc : c ∈ (scanToken s skipSpaceFirst p).1) : p c = true := by
  dsimp only [scanToken] at hc
  exact takeWhileP_all p _ c hc

theorem scanToken_length_le (s : ScanState) (skipSpaceFirst : Bool) (p : Nat → Bool) :
    (scanToken s skipSpaceFirst p).1.length ≤ s.input.length := by
  unfold scanToken
  dsimp only
  let start := if skipSpaceFirst then (fmtSkipSpaces s).pos else s.pos
  change (takeWhileP p (s.input.drop start)).length ≤ s.input.length
  have hle := takeWhileP_length_le p (s.input.drop start)
  rw [List.length_drop] at hle
  omega

inductive FmtScanResult where
  | ok (value : Nat)
  | error (message : List Nat)

def scannerScanModel (token : List Nat) (verb : Nat) (parseOk : Bool)
    (parsedVal : Nat) : FmtScanResult :=
  if token = [] then
    .error (strC "fmt: scan: unexpected EOF")
  else if verb = 115 then
    .ok token.length
  else if verb = 100 ∨ verb = 118 ∨ verb = 102 then
    if parseOk then .ok parsedVal
    else .error (strC "fmt: scan: parse error")
  else .ok token.length

theorem scannerScanModel_empty (verb : Nat) (parseOk : Bool) (parsedVal : Nat) :
    scannerScanModel [] verb parseOk parsedVal =
      .error (strC "fmt: scan: unexpected EOF") := by
  simp [scannerScanModel]

theorem scannerScanModel_string_verb (token : List Nat) (hne : token ≠ []) :
    scannerScanModel token 115 false 0 = .ok token.length := by
  simp [scannerScanModel, hne]

theorem scannerScanModel_unknown_verb (token : List Nat) (verb : Nat)
    (hne : token ≠ []) (hv : verb ≠ 115)
    (hnum : ¬ (verb = 100 ∨ verb = 118 ∨ verb = 102)) :
    scannerScanModel token verb false 0 = .ok token.length := by
  simp [scannerScanModel, hne, hv, hnum]

theorem scannerScanModel_numeric_error (token : List Nat) (verb : Nat)
    (hne : token ≠ []) (hnum : verb = 100 ∨ verb = 118 ∨ verb = 102) :
    scannerScanModel token verb false 0 =
      .error (strC "fmt: scan: parse error") := by
  have hv : verb ≠ 115 := by
    rcases hnum with rfl | rfl | rfl <;> decide
  simp [scannerScanModel, hne, hv, hnum]

theorem scannerScanModel_ok_nonempty (token : List Nat) (verb : Nat)
    (parseOk : Bool) (parsedVal v : Nat)
    (h : scannerScanModel token verb parseOk parsedVal = .ok v) : token ≠ [] := by
  intro he
  subst he
  simp [scannerScanModel] at h

def fmtNormalizeSpace : List Nat → List Nat
  | [] => []
  | c :: rest => (if fmtIsSpaceByte c then 32 else c) :: fmtNormalizeSpace rest

def fmtScanTokens (input : List Nat) : List (List Nat) :=
  nonEmptyParts 32 (fmtNormalizeSpace input)

theorem fmtScanTokens_nil : fmtScanTokens [] = [] := by decide

theorem fmtScanTokens_example :
    fmtScanTokens (strC " a\tbb\nccc ") = [strC "a", strC "bb", strC "ccc"] := by decide

theorem fmtScanTokens_nonempty (input : List Nat) (p : List Nat)
    (hp : p ∈ fmtScanTokens input) : p ≠ [] :=
  nonEmptyParts_mem_nonempty 32 (fmtNormalizeSpace input) p hp

theorem fmtScanTokens_no_space (input : List Nat) (p : List Nat) (c : Nat)
    (hp : p ∈ fmtScanTokens input) (hc : c ∈ p) : c ≠ 32 :=
  nonEmptyParts_mem_no_sep 32 c (fmtNormalizeSpace input) p hp hc

end GoFmtx

/-! ## `gofstest.x` — map filesystem modes, path splitting, glob patterns -/

namespace GoFstest

def fstestModeDir : Nat := 2147483648
def fstestModeSymlink : Nat := 134217728
def fstestDefaultDirMode : Nat := 2147484013

def fstestIsDirMode (mode : Nat) : Bool := (mode &&& fstestModeDir) != 0
def fstestIsSymlinkMode (mode : Nat) : Bool := (mode &&& fstestModeSymlink) != 0

theorem fstestDefaultDirMode_is_dir : fstestIsDirMode fstestDefaultDirMode = true := by decide
theorem fstestDefaultDirMode_not_symlink :
    fstestIsSymlinkMode fstestDefaultDirMode = false := by decide
theorem fstestTextMode_not_dir : fstestIsDirMode 420 = false := by decide
theorem fstestTextMode_not_symlink : fstestIsSymlinkMode 420 = false := by decide
theorem fstestSymlinkMode_is_symlink :
    fstestIsSymlinkMode (fstestModeSymlink ||| 511) = true := by decide
theorem fstestSymlinkMode_not_dir :
    fstestIsDirMode (fstestModeSymlink ||| 511) = false := by decide

def fstestSplitSlash (l : List Nat) : List (List Nat) := splitOnByte 47 l

theorem fstestSplitSlash_nil : fstestSplitSlash [] = [[]] := rfl

theorem fstestSplitSlash_no_slash (l : List Nat) (h : 47 ∉ l) :
    fstestSplitSlash l = [l] := splitOnByte_no_sep 47 l h

theorem fstestSplitSlash_examples :
    fstestSplitSlash (strC "a/b/c") = [strC "a", strC "b", strC "c"] ∧
    fstestSplitSlash (strC "a/") = [strC "a", []] ∧
    fstestSplitSlash (strC "/a") = [[], strC "a"] := by decide

theorem fstestSplitSlash_nonempty (l : List Nat) :
    fstestSplitSlash l ≠ [] := splitOnByte_nonempty 47 l

def fstestStartsWith (pre text : List Nat) : Bool :=
  decide (text.take pre.length = pre)

theorem fstestStartsWith_iff (pre text : List Nat) :
    fstestStartsWith pre text = true ↔ ∃ rest, text = pre ++ rest := by
  unfold fstestStartsWith
  constructor
  · intro h
    have htake : text.take pre.length = pre := of_decide_eq_true h
    refine ⟨text.drop pre.length, ?_⟩
    have hsplit := List.take_append_drop pre.length text
    rw [htake] at hsplit
    exact hsplit.symm
  · rintro ⟨rest, rfl⟩
    simp [List.take_left]

theorem fstestStartsWith_empty (text : List Nat) :
    fstestStartsWith [] text = true := by
  simp [fstestStartsWith]

theorem fstestStartsWith_self (text : List Nat) :
    fstestStartsWith text text = true := by
  simp [fstestStartsWith, List.take_length]

theorem fstestStartsWith_examples :
    fstestStartsWith (strC "ab") (strC "abc") = true ∧
    fstestStartsWith (strC "abc") (strC "ab") = false ∧
    fstestStartsWith (strC "a/b/") (strC "a/b/c") = true := by decide

def fstestPatternValidAux : List Nat → Bool → Bool
  | [], inClass => !inClass
  | 92 :: [], _ => false
  | 92 :: _ :: rest, inClass => fstestPatternValidAux rest inClass
  | 91 :: rest, inClass =>
    if inClass then false else fstestPatternValidAux rest true
  | 93 :: rest, inClass =>
    if inClass then fstestPatternValidAux rest false else false
  | _ :: rest, inClass => fstestPatternValidAux rest inClass

def fstestPatternValid (pattern : List Nat) : Bool :=
  if pattern = [] then false else fstestPatternValidAux pattern false

theorem fstestPatternValid_empty : fstestPatternValid [] = false := rfl

theorem fstestPatternValid_abc : fstestPatternValid (strC "abc") = true := by decide
theorem fstestPatternValid_class : fstestPatternValid (strC "[ab]") = true := by decide
theorem fstestPatternValid_empty_class : fstestPatternValid (strC "[]") = true := by decide
theorem fstestPatternValid_unclosed : fstestPatternValid (strC "[ab") = false := by decide
theorem fstestPatternValid_unopened : fstestPatternValid (strC "]") = false := by decide
theorem fstestPatternValid_trailing_escape : fstestPatternValid (strC "ab\\") = false := by decide
theorem fstestPatternValid_escaped_bracket : fstestPatternValid (strC "\\[") = true := by decide

theorem fstestPatternValidAux_close_class (rest : List Nat) :
    fstestPatternValidAux (93 :: rest) true = fstestPatternValidAux rest false := rfl

theorem fstestPatternValidAux_open_in_class (rest : List Nat) :
    fstestPatternValidAux (91 :: rest) true = false := rfl

end GoFstest

/-! ## `goiotest.x` — pure adapters over buffer read/write models -/

namespace GoIoTest

def iotestOneByteRequest (max : Nat) : Nat := if max = 0 then 0 else 1

theorem iotestOneByteRequest_zero : iotestOneByteRequest 0 = 0 := rfl
theorem iotestOneByteRequest_pos (n : Nat) (h : 0 < n) :
    iotestOneByteRequest n = 1 := by
  simp [iotestOneByteRequest, Nat.ne_of_gt h]

def iotestHalfRequest (max : Nat) : Nat :=
  if max = 0 then 0 else (max + 1) / 2

theorem iotestHalfRequest_zero : iotestHalfRequest 0 = 0 := rfl
theorem iotestHalfRequest_one : iotestHalfRequest 1 = 1 := by decide
theorem iotestHalfRequest_two : iotestHalfRequest 2 = 1 := by decide
theorem iotestHalfRequest_three : iotestHalfRequest 3 = 2 := by decide

theorem iotestHalfRequest_pos (n : Nat) (h : 0 < n) :
    0 < iotestHalfRequest n := by
  unfold iotestHalfRequest
  simp [Nat.ne_of_gt h]
  omega

theorem iotestHalfRequest_le (n : Nat) : iotestHalfRequest n ≤ n := by
  unfold iotestHalfRequest
  by_cases h : n = 0
  · subst h; simp
  · simp [h]
    exact Nat.div_le_of_le_mul (by omega)

def iotestFromBytesRead (source : List Nat) (offset maxBytes : Nat) :
    List Nat × Nat × Bool :=
  if maxBytes = 0 then ([], offset, false)
  else if offset ≥ source.length then ([], offset, true)
  else
    let e := min (offset + maxBytes) source.length
    ((source.drop offset).take (e - offset), e, false)

theorem iotestFromBytesRead_zero (source : List Nat) (offset : Nat) :
    iotestFromBytesRead source offset 0 = ([], offset, false) := by
  simp [iotestFromBytesRead]

theorem iotestFromBytesRead_eof (source : List Nat) (offset maxBytes : Nat)
    (hmax : 0 < maxBytes) (h : offset ≥ source.length) :
    iotestFromBytesRead source offset maxBytes = ([], offset, true) := by
  unfold iotestFromBytesRead
  have hz' : maxBytes ≠ 0 := by omega
  simp [hz', h]

theorem iotestFromBytesRead_spec (source : List Nat) (offset maxBytes : Nat)
    (hmax : 0 < maxBytes) (hoff : offset < source.length) :
    let r := iotestFromBytesRead source offset maxBytes
    let e := min (offset + maxBytes) source.length
    r.1 = (source.drop offset).take (e - offset) ∧
    r.1.length = e - offset ∧
    r.2.1 = e ∧
    offset < r.2.1 ∧
    r.2.1 ≤ source.length ∧
    r.2.1 ≤ offset + maxBytes ∧
    r.2.2 = false := by
  unfold iotestFromBytesRead
  have hz : ¬ maxBytes = 0 := by omega
  have hnot : ¬ offset ≥ source.length := by omega
  rw [if_neg hz, if_neg hnot]
  dsimp only
  refine ⟨rfl, ?_, rfl, ?_, ?_, ?_, rfl⟩
  · rw [List.length_take, List.length_drop]
    congr 1
    omega
  · have hle : offset < min (offset + maxBytes) source.length := by
      exact Nat.lt_min.mpr ⟨by omega, hoff⟩
    exact hle
  · exact Nat.min_le_right _ _
  · exact Nat.min_le_left _ _

inductive IoReadOutcome where
  | data (len : Nat) (eof : Bool)
  | err (msg : List Nat)

inductive IoWriteOutcome where
  | ok (count : Nat)
  | err (msg : List Nat)

def iotestTimeoutStep (count : Nat) (inner : IoReadOutcome) :
    Nat × IoReadOutcome :=
  let c := count + 1
  (c, if c = 2 then .err (strC "timeout") else inner)

theorem iotestTimeoutStep_first (inner : IoReadOutcome) :
    (iotestTimeoutStep 0 inner).1 = 1 ∧
    (iotestTimeoutStep 0 inner).2 = inner := by
  simp [iotestTimeoutStep]

theorem iotestTimeoutStep_second (count : Nat) (inner : IoReadOutcome)
    (h : count + 1 = 2) :
    (iotestTimeoutStep count inner).1 = 2 ∧
    (iotestTimeoutStep count inner).2 = .err (strC "timeout") := by
  unfold iotestTimeoutStep
  simp [h]

theorem iotestTimeoutStep_third (inner : IoReadOutcome) :
    (iotestTimeoutStep 2 inner).2 = inner := by
  simp [iotestTimeoutStep]

theorem iotestTimeoutStep_count (count : Nat) (inner : IoReadOutcome) :
    (iotestTimeoutStep count inner).1 = count + 1 := rfl

def iotestTruncateStep (remaining total : Nat) (inner : IoWriteOutcome) :
    Nat × IoWriteOutcome :=
  if remaining = 0 then (remaining, .ok total)
  else
    match inner with
    | .ok count => (remaining - count, .ok total)
    | .err msg => (remaining, .err msg)

theorem iotestTruncateStep_at_limit (total : Nat) (inner : IoWriteOutcome) :
    iotestTruncateStep 0 total inner = (0, .ok total) := by
  simp [iotestTruncateStep]

theorem iotestTruncateStep_ok (remaining total count : Nat)
    (h : remaining ≠ 0) :
    iotestTruncateStep remaining total (.ok count) =
      (remaining - count, .ok total) := by
  simp [iotestTruncateStep, h]

theorem iotestTruncateStep_error (remaining total : Nat) (msg : List Nat)
    (h : remaining ≠ 0) :
    iotestTruncateStep remaining total (.err msg) = (remaining, .err msg) := by
  simp [iotestTruncateStep, h]

theorem iotestTruncateStep_reports_total (remaining total : Nat) (inner : IoWriteOutcome)
    (h : remaining ≠ 0) (res : Nat) (out : IoWriteOutcome)
    (heq : iotestTruncateStep remaining total inner = (res, out))
    (hout : ∃ c, out = .ok c) :
    res = remaining - (match inner with | .ok count => count | .err _ => 0) ∧
    ∃ c, out = .ok c ∧ c = total := by
  cases inner with
  | ok count =>
    simp [iotestTruncateStep, h] at heq
    rcases heq with ⟨rfl, rfl⟩
    exact ⟨rfl, ⟨total, rfl, rfl⟩⟩
  | err msg =>
    simp [iotestTruncateStep, h] at heq
    rcases heq with ⟨rfl, rfl⟩
    rcases hout with ⟨c, hc⟩
    simp at hc

theorem iotestTruncateStep_remaining_le (remaining total count : Nat) (h : remaining ≠ 0)
    (hcount : count ≤ remaining) :
    (iotestTruncateStep remaining total (.ok count)).1 ≤ remaining := by
  rw [iotestTruncateStep_ok remaining total count h]
  exact Nat.sub_le _ _

end GoIoTest

/-! ## `goslogtest.x` — line filtering and output validation control flow -/

namespace GoSlogTest

def slogLines (text : List Nat) : List (List Nat) := nonEmptyParts 10 text

theorem slogLines_nil : slogLines [] = [] := by decide

theorem slogLines_no_newline (l : List Nat) (h : 10 ∉ l) :
    slogLines l = if l = [] then [] else [l] :=
  nonEmptyParts_no_sep_input 10 l h

theorem slogLines_examples :
    slogLines (strC "a\n\nb\n") = [strC "a", strC "b"] ∧
    slogLines (strC "\n\n") = [] := by decide

theorem slogLines_nonempty (text : List Nat) (p : List Nat)
    (hp : p ∈ slogLines text) : p ≠ [] :=
  nonEmptyParts_mem_nonempty 10 text p hp

inductive SlogOutcome where
  | ok
  | badData
  | badInput

def slogCheckLoop (kind : List Nat) (lineOk : List Nat → Bool) :
    List (List Nat) → SlogOutcome
  | [] => .ok
  | line :: rest =>
    if kind = strC "json" then
      if lineOk line then slogCheckLoop kind lineOk rest else .badData
    else if kind = strC "text" then
      if lineOk line then slogCheckLoop kind lineOk rest else .badData
    else .badInput

def slogValidateOutput (kind : List Nat) (lineOk : List Nat → Bool)
    (recordCount : Nat) (text : List Nat) : SlogOutcome :=
  let lines := slogLines text
  if lines.length ≠ recordCount then .badData
  else if kind = strC "json" ∨ kind = strC "text" then
    slogCheckLoop kind lineOk lines
  else .badInput

theorem slogValidateOutput_count_mismatch (kind : List Nat)
    (lineOk : List Nat → Bool) (recordCount : Nat) (text : List Nat)
    (h : (slogLines text).length ≠ recordCount) :
    slogValidateOutput kind lineOk recordCount text = .badData := by
  unfold slogValidateOutput
  simp [h]

theorem slogValidateOutput_empty_lines (kind : List Nat)
    (lineOk : List Nat → Bool) (recordCount : Nat) (text : List Nat)
    (hrec : recordCount = 0) (hlines : slogLines text = [])
    (hkind : kind = strC "json" ∨ kind = strC "text") :
    slogValidateOutput kind lineOk recordCount text = .ok := by
  unfold slogValidateOutput
  dsimp only
  rw [hlines, hrec]
  simp only [List.length_nil, ne_eq, not_true_eq_false, if_false]
  rw [if_pos hkind]
  rfl

theorem slogValidateOutput_unknown_empty_rejected (lineOk : List Nat → Bool) :
    slogValidateOutput (strC "bogus") lineOk 0 (strC "\n\n") = .badInput := by
  unfold slogValidateOutput
  have hlines : slogLines (strC "\n\n") = [] := by decide
  have hkind : ¬ (strC "bogus" = strC "json" ∨ strC "bogus" = strC "text") := by decide
  rw [hlines]
  simp [hkind]

theorem slogLines_x : slogLines (strC "x") = [strC "x"] := by decide

theorem slogValidateOutput_unknown_nonempty (lineOk : List Nat → Bool) :
    slogValidateOutput (strC "bogus") lineOk 1 (strC "x") = .badInput := by
  have hkind : ¬ (strC "bogus" = strC "json" ∨ strC "bogus" = strC "text") := by decide
  unfold slogValidateOutput
  rw [slogLines_x]
  simp [hkind]

theorem slogValidateOutput_text_line_ok (lineOk : List Nat → Bool)
    (h : lineOk (strC "x") = true) :
    slogValidateOutput (strC "text") lineOk 1 (strC "x") = .ok := by
  have h1 : strC "text" ≠ strC "json" := by decide
  have hkind : strC "text" = strC "json" ∨ strC "text" = strC "text" := Or.inr rfl
  unfold slogValidateOutput
  rw [slogLines_x]
  simp [slogCheckLoop, h1, hkind, h]

theorem slogValidateOutput_text_line_bad (lineOk : List Nat → Bool)
    (h : lineOk (strC "x") = false) :
    slogValidateOutput (strC "text") lineOk 1 (strC "x") = .badData := by
  have h1 : strC "text" ≠ strC "json" := by decide
  have hkind : strC "text" = strC "json" ∨ strC "text" = strC "text" := Or.inr rfl
  unfold slogValidateOutput
  rw [slogLines_x]
  simp [slogCheckLoop, h1, hkind, h]

theorem slogValidateOutput_json_line_ok (lineOk : List Nat → Bool)
    (h : lineOk (strC "x") = true) :
    slogValidateOutput (strC "json") lineOk 1 (strC "x") = .ok := by
  have hkind : strC "json" = strC "json" ∨ strC "json" = strC "text" := Or.inl rfl
  unfold slogValidateOutput
  rw [slogLines_x]
  simp [slogCheckLoop, hkind, h]

theorem slogValidateOutput_ok_count (kind : List Nat) (lineOk : List Nat → Bool)
    (recordCount : Nat) (text : List Nat)
    (h : slogValidateOutput kind lineOk recordCount text = .ok) :
    (slogLines text).length = recordCount := by
  unfold slogValidateOutput at h
  by_cases hc : (slogLines text).length ≠ recordCount
  · simp [hc] at h
  · omega

theorem slogValidateOutput_ok_kind (kind : List Nat)
    (lineOk : List Nat → Bool) (recordCount : Nat) (text : List Nat)
    (h : slogValidateOutput kind lineOk recordCount text = .ok) :
    kind = strC "json" ∨ kind = strC "text" := by
  unfold slogValidateOutput at h
  dsimp only at h
  by_cases hc : (slogLines text).length ≠ recordCount
  · simp [hc] at h
  · by_cases hk : kind = strC "json" ∨ kind = strC "text"
    · exact hk
    · simp [hc, hk] at h

end GoSlogTest



/-! ## Shared byte-list helpers for path/trimming/decoding models -/

theorem drop_eq_nil_of_length_le {α : Type} (l : List α) (n : Nat)
    (h : l.length ≤ n) : l.drop n = [] := by
  induction l generalizing n with
  | nil => simp
  | cons a rest ih =>
    cases n with
    | zero => simp at h
    | succ n =>
      simp only [List.drop_succ_cons]
      apply ih
      simp at h
      omega

def asciiSpaceByte (c : Nat) : Bool :=
  c = 32 || c = 9 || c = 10 || c = 13

def trimLeftAscii : List Nat → List Nat
  | [] => []
  | c :: rest => if asciiSpaceByte c then trimLeftAscii rest else c :: rest

def trimRightAscii (l : List Nat) : List Nat :=
  (trimLeftAscii l.reverse).reverse

def asciiTrim (l : List Nat) : List Nat :=
  trimRightAscii (trimLeftAscii l)

def trimNonEmptyParts (sep : Nat) (l : List Nat) : List (List Nat) :=
  ((splitOnByte sep l).map asciiTrim).filter (fun p => !p.isEmpty)

theorem trimNonEmptyParts_mem (sep : Nat) (l p : List Nat)
    (hp : p ∈ trimNonEmptyParts sep l) : p ≠ [] := by
  unfold trimNonEmptyParts at hp
  rw [List.mem_filter] at hp
  intro hnil
  subst hnil
  simp at hp

/-! ## `gobx.x` — gob tags, wire bytes, functional type registry -/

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

theorem gobTagOf_lt_eight (v : GobVal) : gobTagOf v < 8 := by
  cases v <;> simp [gobTagOf]

theorem gobTagOf_null : gobTagOf .null = 0 := rfl
theorem gobTagOf_bool (b : Bool) : gobTagOf (.boolV b) = 1 := rfl
theorem gobTagOf_int (n : Int) : gobTagOf (.intV n) = 2 := rfl
theorem gobTagOf_string (s : List Nat) : gobTagOf (.strV s) = 4 := rfl
theorem gobTagOf_list (xs : List GobVal) : gobTagOf (.listV xs) = 6 := rfl

def gobxAppendNull (out : List Nat) : List Nat := out ++ [0]

def gobxAppendBool (out : List Nat) (b : Bool) : List Nat :=
  out ++ [1, if b then 1 else 0]

/-- Length-prefixed encoding for payloads whose length fits one varint byte. -/
def gobxAppendString (out : List Nat) (s : List Nat) : List Nat :=
  out ++ [4, s.length] ++ s

def gobxAppendBytes (out : List Nat) (s : List Nat) : List Nat :=
  out ++ [5, s.length] ++ s

theorem gobxAppendNull_length (out : List Nat) :
    (gobxAppendNull out).length = out.length + 1 := by
  simp [gobxAppendNull]

theorem gobxAppendBool_length (out : List Nat) (b : Bool) :
    (gobxAppendBool out b).length = out.length + 2 := by
  cases b <;> simp [gobxAppendBool]

theorem gobxAppendString_length (out s : List Nat) :
    (gobxAppendString out s).length = out.length + 2 + s.length := by
  simp [gobxAppendString, List.append_assoc]
  omega

theorem gobxAppendBytes_length (out s : List Nat) :
    (gobxAppendBytes out s).length = out.length + 2 + s.length := by
  simp [gobxAppendBytes, List.append_assoc]
  omega

theorem gobxAppendNull_example : gobxAppendNull [] = [0] := by decide
theorem gobxAppendBool_true_example : gobxAppendBool [] true = [1, 1] := by decide
theorem gobxAppendBool_false_example : gobxAppendBool [] false = [1, 0] := by decide

def gobxParseTag (data : List Nat) (offset : Nat) : Option (Nat × Nat) :=
  match data.drop offset with
  | [] => none
  | 0 :: _ => some (0, offset + 1)
  | 1 :: b :: _ => some (1, offset + 2)
  | 1 :: [] => none
  | t :: _ => if t < 8 then some (t, offset + 1) else none

theorem gobxParseTag_nil (offset : Nat) : gobxParseTag [] offset = none := by
  simp [gobxParseTag]

theorem gobxParseTag_oob (data : List Nat) (offset : Nat)
    (h : data.length ≤ offset) : gobxParseTag data offset = none := by
  unfold gobxParseTag
  rw [drop_eq_nil_of_length_le data offset h]

theorem gobxParseTag_null : gobxParseTag [0] 0 = some (0, 1) := by decide
theorem gobxParseTag_bool_true : gobxParseTag [1, 1] 0 = some (1, 2) := by decide
theorem gobxParseTag_bool_false : gobxParseTag [1, 0] 0 = some (1, 2) := by decide
theorem gobxParseTag_bool_missing : gobxParseTag [1] 0 = none := by decide
theorem gobxParseTag_unknown : gobxParseTag [8] 0 = none := by decide

/-- Functional registry model matching `GOBX_REGISTRY` (`next_id = 65`). -/
structure GobRegistryModel where
  nextId : Nat
  lookup : List Nat → Option Nat

def gobxInitialRegistry : GobRegistryModel :=
  { nextId := 65, lookup := fun _ => none }

def gobxRegisterName (reg : GobRegistryModel) (name : List Nat) :
    Nat × GobRegistryModel :=
  match reg.lookup name with
  | some id => (id, reg)
  | none =>
    (reg.nextId,
      { nextId := reg.nextId + 1,
        lookup := fun n => if n = name then some reg.nextId else reg.lookup n })

theorem gobxInitialRegistry_next : gobxInitialRegistry.nextId = 65 := rfl
theorem gobxInitialRegistry_lookup (name : List Nat) :
    gobxInitialRegistry.lookup name = none := rfl

theorem gobxRegisterName_initial (name : List Nat) :
    (gobxRegisterName gobxInitialRegistry name).1 = 65 ∧
    (gobxRegisterName gobxInitialRegistry name).2.nextId = 66 ∧
    (gobxRegisterName gobxInitialRegistry name).2.lookup name = some 65 := by
  simp [gobxRegisterName, gobxInitialRegistry]

theorem gobxRegisterName_hit (reg : GobRegistryModel) (name : List Nat) (id : Nat)
    (h : reg.lookup name = some id) :
    (gobxRegisterName reg name).1 = id ∧
    (gobxRegisterName reg name).2 = reg := by
  simp [gobxRegisterName, h]

theorem gobxRegisterName_miss (reg : GobRegistryModel) (name : List Nat)
    (h : reg.lookup name = none) :
    (gobxRegisterName reg name).1 = reg.nextId ∧
    (gobxRegisterName reg name).2.nextId = reg.nextId + 1 ∧
    (gobxRegisterName reg name).2.lookup name = some reg.nextId := by
  simp [gobxRegisterName, h]

theorem gobxRegisterName_preserves (reg : GobRegistryModel) (name other : List Nat)
    (h : reg.lookup name = none) (hne : other ≠ name) :
    (gobxRegisterName reg name).2.lookup other = reg.lookup other := by
  simp [gobxRegisterName, h, hne]

theorem gobxRegisterName_next_ge (reg : GobRegistryModel) (name : List Nat)
    (h : 65 ≤ reg.nextId) :
    65 ≤ (gobxRegisterName reg name).2.nextId := by
  unfold gobxRegisterName
  cases hlk : reg.lookup name with
  | some id => simp [hlk, h]
  | none => simp [hlk]; omega

theorem gobxRegisterName_twice (reg : GobRegistryModel) (name : List Nat)
    (h : reg.lookup name = none) :
    let first := gobxRegisterName reg name
    (gobxRegisterName first.2 name).1 = first.1 ∧
    (gobxRegisterName first.2 name).2 = first.2 := by
  dsimp only
  rcases hfirst : gobxRegisterName reg name with ⟨id, reg'⟩
  have hm := gobxRegisterName_miss reg name h
  rw [hfirst] at hm
  rcases hm with ⟨hid, hnext, hlook⟩
  subst hid
  have hlook' : reg'.lookup name = some reg.nextId := by simpa using hlook
  simp [gobxRegisterName, hlook']

def gobxRemains (total pos : Nat) : Nat := total - pos

theorem gobxRemains_at_end (total pos : Nat) (h : total ≤ pos) :
    gobxRemains total pos = 0 :=
  Nat.sub_eq_zero_of_le h

theorem gobxRemains_step (total pos : Nat) (h : pos < total) :
    gobxRemains total (pos + 1) + 1 = gobxRemains total pos := by
  unfold gobxRemains
  have hpos : 0 < total - pos := Nat.sub_pos_of_lt h
  rw [Nat.sub_succ]
  exact Nat.succ_pred_eq_of_pos hpos

end Gobx

/-! ## `goimporter.x` — token bracket predicates, package-name scan -/

namespace GoImporter

structure ImpTok where
  tok : Int
  lit : List Nat
  line : Nat

def importerIsOpen (tok : Int) : Bool :=
  tok = 49 ∨ tok = 50 ∨ tok = 51

def importerIsClose (tok : Int) : Bool :=
  tok = 54 ∨ tok = 55 ∨ tok = 56

theorem importerIsOpen_iff (tok : Int) :
    importerIsOpen tok = true ↔ tok = 49 ∨ tok = 50 ∨ tok = 51 := by
  simp [importerIsOpen]

theorem importerIsClose_iff (tok : Int) :
    importerIsClose tok = true ↔ tok = 54 ∨ tok = 55 ∨ tok = 56 := by
  simp [importerIsClose]

theorem importerOpen_close_disjoint (tok : Int) :
    ¬ (importerIsOpen tok = true ∧ importerIsClose tok = true) := by
  intro h
  have h1 := h.1
  have h2 := h.2
  simp only [importerIsOpen, importerIsClose, decide_eq_true_eq] at h1 h2
  omega

theorem importerIsOpen_examples :
    importerIsOpen 49 = true ∧ importerIsOpen 50 = true ∧
    importerIsOpen 51 = true ∧ importerIsOpen 54 = false := by decide

theorem importerIsClose_examples :
    importerIsClose 54 = true ∧ importerIsClose 55 = true ∧
    importerIsClose 56 = true ∧ importerIsClose 49 = false := by decide

def importerBracketStep (depth : Nat) (tok : Int) : Nat :=
  if importerIsOpen tok then depth + 1
  else if importerIsClose tok then depth - 1
  else depth

theorem importerBracketStep_open (depth : Nat) (tok : Int)
    (h : importerIsOpen tok = true) :
    importerBracketStep depth tok = depth + 1 := by
  simp [importerBracketStep, h]

theorem importerBracketStep_close (depth : Nat) (tok : Int)
    (h : importerIsClose tok = true) (hd : importerIsOpen tok = false) :
    importerBracketStep depth tok = depth - 1 := by
  simp [importerBracketStep, h, hd]

theorem importerBracketStep_neutral (depth : Nat) (tok : Int)
    (h1 : importerIsOpen tok = false) (h2 : importerIsClose tok = false) :
    importerBracketStep depth tok = depth := by
  simp [importerBracketStep, h1, h2]

theorem importerBracketStep_open_close (depth : Nat) (o c : Int)
    (ho : importerIsOpen o = true) (hc : importerIsClose c = true) :
    importerBracketStep (importerBracketStep depth o) c = depth := by
  rw [importerBracketStep_open depth o ho]
  have hoc : importerIsOpen c = false := by
    have hd := importerOpen_close_disjoint c
    cases h : importerIsOpen c <;> cases h2 : importerIsClose c <;> simp_all
  rw [importerBracketStep_close (depth + 1) c hc hoc]
  omega

def importerPackageName : List ImpTok → List Nat
  | [] => []
  | t :: rest =>
    if t.tok = 78 then
      match rest with
      | n :: rest' =>
        if n.tok = 4 then n.lit else importerPackageName rest
      | [] => []
    else importerPackageName rest

theorem importerPackageName_nil : importerPackageName [] = [] := rfl

theorem importerPackageName_nonpkg (t : ImpTok) (rest : List ImpTok)
    (h : t.tok ≠ 78) :
    importerPackageName (t :: rest) = importerPackageName rest := by
  simp [importerPackageName, h]

theorem importerPackageName_pkg_ident (lit : List Nat) (rest : List ImpTok) :
    importerPackageName ({ tok := 78, lit := [], line := 0 } ::
      ({ tok := 4, lit := lit, line := 0 } :: rest)) = lit := by
  simp [importerPackageName]

theorem importerPackageName_examples :
    importerPackageName [{ tok := 78, lit := [], line := 0 },
      { tok := 4, lit := strC "fmt", line := 0 }] = strC "fmt" := by decide

theorem importerPackageName_skip:
    importerPackageName [{ tok := 71, lit := [], line := 0 },
      { tok := 78, lit := [], line := 0 },
      { tok := 4, lit := strC "p", line := 0 }] = strC "p" := by decide

theorem importerPackageName_pkg_no_ident :
    importerPackageName [{ tok := 78, lit := [], line := 0 },
      { tok := 51, lit := [], line := 0 },
      { tok := 78, lit := [], line := 0 },
      { tok := 4, lit := strC "q", line := 0 }] = strC "q" := by decide

end GoImporter

/-! ## `goparser.x` — modes, token predicates, parser state control -/

namespace GoParser

def parserScanComments (mode : Nat) : Bool := (mode &&& 4) != 0
def parserPackageClauseOnly (mode : Nat) : Bool := (mode &&& 1) != 0
def parserImportsOnly (mode : Nat) : Bool := (mode &&& 2) != 0

theorem parserModeFlags_examples :
    parserPackageClauseOnly 1 = true ∧ parserImportsOnly 1 = false ∧
    parserScanComments 4 = true ∧ parserScanComments 0 = false := by decide

theorem parserScanComments_iff (mode : Nat) :
    parserScanComments mode = true ↔ (mode &&& 4) ≠ 0 := by
  simp [parserScanComments]

def parserPrecedence (tok : Int) : Int := GoToken.tokenPrecedence tok

theorem parserPrecedence_bounds (tok : Int) :
    0 ≤ parserPrecedence tok ∧ parserPrecedence tok ≤ 5 :=
  GoToken.precedence_bounds tok

theorem parserPrecedence_examples :
    parserPrecedence 35 = 1 ∧ parserPrecedence 34 = 2 ∧
    parserPrecedence 39 = 3 ∧ parserPrecedence 12 = 4 ∧
    parserPrecedence 14 = 5 ∧ parserPrecedence 0 = 0 := by decide

def parserTypeStart (tok : Int) : Bool :=
  decide (tok = 4 ∨ tok = 14 ∨ tok = 50 ∨ tok = 77 ∨ tok = 63 ∨
    tok = 71 ∨ tok = 82 ∨ tok = 76)

theorem parserTypeStart_iff (tok : Int) :
    parserTypeStart tok = true ↔
      (tok = 4 ∨ tok = 14 ∨ tok = 50 ∨ tok = 77 ∨ tok = 63 ∨
        tok = 71 ∨ tok = 82 ∨ tok = 76) := by
  simp [parserTypeStart]

theorem parserTypeStart_examples :
    parserTypeStart 4 = true ∧ parserTypeStart 14 = true ∧
    parserTypeStart 50 = true ∧ parserTypeStart 77 = true ∧
    parserTypeStart 78 = false ∧ parserTypeStart 5 = false := by decide

def parserIsAssignOp (tok : Int) : Bool :=
  decide ((23 ≤ tok ∧ tok ≤ 33) ∨ tok = 42 ∨ tok = 47)

theorem parserIsAssignOp_iff (tok : Int) :
    parserIsAssignOp tok = true ↔ ((23 ≤ tok ∧ tok ≤ 33) ∨ tok = 42 ∨ tok = 47) := by
  simp [parserIsAssignOp]

theorem parserIsAssignOp_examples :
    parserIsAssignOp 42 = true ∧ parserIsAssignOp 47 = true ∧
    parserIsAssignOp 23 = true ∧ parserIsAssignOp 33 = true ∧
    parserIsAssignOp 34 = false ∧ parserIsAssignOp 4 = false := by decide

theorem parserTypeStart_assignOp_disjoint (tok : Int) :
    ¬ (parserTypeStart tok = true ∧ parserIsAssignOp tok = true) := by
  unfold parserTypeStart parserIsAssignOp
  simp only [decide_eq_true_eq]
  omega

inductive ParseFileOutcome where
  | okPkgOnly
  | okImportsOnly
  | okFull
  | err (msg : List Nat)

def parseFileControl (mode : Nat) (pkgFailed importsFailed declFailed : Bool) :
    ParseFileOutcome :=
  if parserPackageClauseOnly mode then
    if pkgFailed then .err (strC "parser: package") else .okPkgOnly
  else if parserImportsOnly mode then
    if pkgFailed ∨ importsFailed then .err (strC "parser: imports")
    else .okImportsOnly
  else
    if pkgFailed ∨ importsFailed ∨ declFailed then .err (strC "parser: decl")
    else .okFull

theorem parseFileControl_pkgOnly_ok (mode : Nat)
    (pkg imports decl : Bool)
    (hbit : parserPackageClauseOnly mode = true) (hp : pkg = false) :
    parseFileControl mode pkg imports decl = .okPkgOnly := by
  simp [parseFileControl, hbit, hp]

theorem parseFileControl_pkgOnly_fail (mode : Nat)
    (pkg imports decl : Bool)
    (hbit : parserPackageClauseOnly mode = true) (hp : pkg = true) :
    parseFileControl mode pkg imports decl = .err (strC "parser: package") := by
  simp [parseFileControl, hbit, hp]

theorem parseFileControl_importsOnly_ok (mode : Nat)
    (pkg imports decl : Bool)
    (h1 : parserPackageClauseOnly mode = false)
    (h2 : parserImportsOnly mode = true)
    (hp : pkg = false) (hi : imports = false) :
    parseFileControl mode pkg imports decl = .okImportsOnly := by
  simp [parseFileControl, h1, h2, hp, hi]

theorem parseFileControl_full_ok (mode : Nat)
    (pkg imports decl : Bool)
    (h1 : parserPackageClauseOnly mode = false)
    (h2 : parserImportsOnly mode = false)
    (hp : pkg = false) (hi : imports = false) (hd : decl = false) :
    parseFileControl mode pkg imports decl = .okFull := by
  simp [parseFileControl, h1, h2, hp, hi, hd]

theorem parseFileControl_full_decl_fail (mode : Nat)
    (pkg imports decl : Bool)
    (h1 : parserPackageClauseOnly mode = false)
    (h2 : parserImportsOnly mode = false)
    (hp : pkg = false) (hi : imports = false) (hd : decl = true) :
    parseFileControl mode pkg imports decl = .err (strC "parser: decl") := by
  simp [parseFileControl, h1, h2, hp, hi, hd]

structure ParserTokenModel where
  tok : Int
  lit : List Nat
  pos : Int

structure ParserStateModel where
  tokens : List ParserTokenModel
  index : Nat
  failed : Bool
  message : List Nat

def parserTokAt (st : ParserStateModel) (offset : Nat) : Int :=
  if h : st.index + offset < st.tokens.length then
    st.tokens[st.index + offset].tok
  else 1

theorem parserTokAt_in_bounds (st : ParserStateModel) (offset : Nat)
    (h : st.index + offset < st.tokens.length) :
    parserTokAt st offset = st.tokens[st.index + offset].tok := by
  simp [parserTokAt, h]

theorem parserTokAt_oob (st : ParserStateModel) (offset : Nat)
    (h : st.tokens.length ≤ st.index + offset) :
    parserTokAt st offset = 1 := by
  have hnot : ¬ st.index + offset < st.tokens.length := by omega
  simp [parserTokAt, hnot]

def parserAdvance (st : ParserStateModel) : ParserTokenModel × ParserStateModel :=
  if h : st.index < st.tokens.length then
    (st.tokens[st.index], { st with index := st.index + 1 })
  else
    ({ tok := 1, lit := [], pos := 0 }, { st with index := st.index + 1 })

theorem parserAdvance_in_bounds (st : ParserStateModel)
    (h : st.index < st.tokens.length) :
    (parserAdvance st).1 = st.tokens[st.index] ∧
    (parserAdvance st).2.index = st.index + 1 ∧
    (parserAdvance st).2.tokens = st.tokens := by
  simp [parserAdvance, h]

theorem parserAdvance_eof (st : ParserStateModel)
    (h : ¬ st.index < st.tokens.length) :
    (parserAdvance st).1 = { tok := 1, lit := [], pos := 0 } ∧
    (parserAdvance st).2.index = st.index + 1 := by
  have h' : ¬ st.index < st.tokens.length := h
  simp [parserAdvance, h']

theorem parserAdvance_index (st : ParserStateModel) :
    (parserAdvance st).2.index = st.index + 1 := by
  unfold parserAdvance
  split <;> simp

theorem parserAdvance_oob_stays_eof (st : ParserStateModel) (offset : Nat)
    (h : st.tokens.length ≤ st.index) :
    parserTokAt st offset = 1 := by
  apply parserTokAt_oob
  omega

def parserFail (st : ParserStateModel) (msg : List Nat) : ParserStateModel :=
  if st.failed then st else { st with failed := true, message := msg }

theorem parserFail_sets (st : ParserStateModel) (msg : List Nat)
    (h : st.failed = false) :
    (parserFail st msg).failed = true ∧ (parserFail st msg).message = msg := by
  simp [parserFail, h]

theorem parserFail_sticky (st : ParserStateModel) (msg : List Nat)
    (h : st.failed = true) : parserFail st msg = st := by
  simp [parserFail, h]

theorem parserFail_first_message (st : ParserStateModel) (m1 m2 : List Nat) :
    (parserFail (parserFail st m1) m2).message = (parserFail st m1).message ∧
    (parserFail (parserFail st m1) m2).failed = true := by
  unfold parserFail
  cases h : st.failed with
  | true => simp [h]
  | false => simp [h]

end GoParser

/-! ## `goprinter.x` — printer config, repeat/indent, joins, import spec -/

namespace GoPrinter

structure PrinterConfigModel where
  mode : Nat
  tabwidth : Nat
  indent : Nat

def printerDefaultConfig : PrinterConfigModel :=
  { mode := 0, tabwidth := 8, indent := 0 }

def printUsesSpaces (mode : Nat) : Bool := (mode &&& 4) != 0

def printRepeatList (unit : List Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => unit ++ printRepeatList unit n

theorem printRepeatList_length (unit : List Nat) (n : Nat) :
    (printRepeatList unit n).length = unit.length * n := by
  induction n with
  | zero => simp [printRepeatList]
  | succ n ih =>
    simp [printRepeatList, List.length_append, ih, Nat.mul_succ]
    omega

def printUnit (config : PrinterConfigModel) : List Nat :=
  if config.tabwidth = 0 then
    if printUsesSpaces config.mode then repeatByte 32 8 else [9]
  else if printUsesSpaces config.mode then repeatByte 32 config.tabwidth else [9]

theorem printUnit_default : printUnit printerDefaultConfig = [9] := by decide

theorem printUnit_spaces (config : PrinterConfigModel)
    (hw : config.tabwidth ≠ 0) (hm : printUsesSpaces config.mode = true) :
    printUnit config = repeatByte 32 config.tabwidth := by
  simp [printUnit, hw, hm]

theorem printUnit_tabs (config : PrinterConfigModel)
    (hm : printUsesSpaces config.mode = false) :
    printUnit config = [9] := by
  unfold printUnit
  by_cases hw : config.tabwidth = 0
  · simp [hw, hm]
  · simp [hw, hm]

theorem printUnit_zero_width_spaces (config : PrinterConfigModel)
    (hw : config.tabwidth = 0) (hm : printUsesSpaces config.mode = true) :
    printUnit config = repeatByte 32 8 := by
  simp [printUnit, hw, hm]

def printIndent (config : PrinterConfigModel) (level : Nat) : List Nat :=
  printRepeatList (printUnit config) level ++ repeatByte 32 config.indent

theorem printIndent_length (config : PrinterConfigModel) (level : Nat) :
    (printIndent config level).length =
      (printUnit config).length * level + config.indent := by
  simp [printIndent, printRepeatList_length, repeatByte_length]

theorem printIndent_level_zero (config : PrinterConfigModel) :
    printIndent config 0 = repeatByte 32 config.indent := by
  simp [printIndent, printRepeatList]

def printIdentNames (names : List (List Nat)) : List Nat :=
  joinWith [44, 32] names

theorem printIdentNames_nil : printIdentNames [] = [] := rfl
theorem printIdentNames_one (a : List Nat) : printIdentNames [a] = a := rfl
theorem printIdentNames_two (a b : List Nat) :
    printIdentNames [a, b] = a ++ [44, 32] ++ b := rfl

def printExprList (printOne : List Nat → List Nat) (items : List (List Nat)) : List Nat :=
  joinWith [44, 32] (items.map printOne)

theorem printExprList_nil (printOne : List Nat → List Nat) :
    printExprList printOne [] = [] := rfl

theorem printExprList_one (printOne : List Nat → List Nat) (x : List Nat) :
    printExprList printOne [x] = printOne x := rfl

theorem printExprList_two (printOne : List Nat → List Nat) (x y : List Nat) :
    printExprList printOne [x, y] = printOne x ++ [44, 32] ++ printOne y := rfl

def printImportSpec (alias : Option (List Nat)) (path : List Nat) : List Nat :=
  match alias with
  | some name => name ++ [32] ++ path
  | none => path

theorem printImportSpec_none (path : List Nat) :
    printImportSpec none path = path := rfl

theorem printImportSpec_some (name path : List Nat) :
    printImportSpec (some name) path = name ++ [32] ++ path := rfl

theorem printImportSpec_examples :
    printImportSpec none (strC "\"fmt\"") = strC "\"fmt\"" ∧
    printImportSpec (some (strC "f")) (strC "\"fmt\"") = strC "f \"fmt\"" := by decide

theorem printerModeFlags_disjoint :
    (1 &&& 2 = 0) ∧ (1 &&& 4 = 0) ∧ (1 &&& 8 = 0) ∧
    (2 &&& 4 = 0) ∧ (2 &&& 8 = 0) ∧ (4 &&& 8 = 0) := by decide

theorem printUsesSpaces_flag :
    printUsesSpaces 0 = false ∧ printUsesSpaces 4 = true ∧
    printUsesSpaces 5 = true ∧ printUsesSpaces 3 = false := by decide

end GoPrinter

/-! ## `gotparse.x` — template node types and pipeline helpers -/

namespace GotParse

def gpNodeTypeOf (kind : Nat) : Nat :=
  match kind with
  | 0 => 0
  | 1 => 1
  | 2 => 10
  | 3 => 15
  | 4 => 19
  | 5 => 17
  | 6 => 17
  | 7 => 17
  | 8 => 7
  | 9 => 6
  | 10 => 20
  | 11 => 21
  | 12 => 22
  | 13 => 2
  | 14 => 3
  | 15 => 4
  | 16 => 5
  | 17 => 8
  | 18 => 9
  | 19 => 11
  | 20 => 12
  | 21 => 13
  | 22 => 14
  | 23 => 16
  | 24 => 18
  | _ => 1

theorem gpNodeTypeOf_examples :
    gpNodeTypeOf 0 = 0 ∧ gpNodeTypeOf 1 = 1 ∧ gpNodeTypeOf 2 = 10 ∧
    gpNodeTypeOf 3 = 15 ∧ gpNodeTypeOf 4 = 19 ∧ gpNodeTypeOf 5 = 17 ∧
    gpNodeTypeOf 6 = 17 ∧ gpNodeTypeOf 7 = 17 ∧ gpNodeTypeOf 8 = 7 ∧
    gpNodeTypeOf 9 = 6 ∧ gpNodeTypeOf 10 = 20 ∧ gpNodeTypeOf 11 = 21 ∧
    gpNodeTypeOf 12 = 22 ∧ gpNodeTypeOf 13 = 2 ∧ gpNodeTypeOf 14 = 3 ∧
    gpNodeTypeOf 15 = 4 ∧ gpNodeTypeOf 16 = 5 ∧ gpNodeTypeOf 17 = 8 ∧
    gpNodeTypeOf 18 = 9 ∧ gpNodeTypeOf 19 = 11 ∧ gpNodeTypeOf 20 = 12 ∧
    gpNodeTypeOf 21 = 13 ∧ gpNodeTypeOf 22 = 14 ∧ gpNodeTypeOf 23 = 16 ∧
    gpNodeTypeOf 24 = 18 ∧ gpNodeTypeOf 99 = 1 := by decide

def gotparseBoolNodeTrue (text pipeline : List Nat) : Bool :=
  let t := if pipeline ≠ [] then pipeline else text
  asciiTrim t = strC "true"

theorem gotparseBoolNodeTrue_examples :
    gotparseBoolNodeTrue [] (strC "true") = true ∧
    gotparseBoolNodeTrue (strC "true") [] = true ∧
    gotparseBoolNodeTrue [] (strC " true ") = true ∧
    gotparseBoolNodeTrue (strC "false") (strC "true") = true ∧
    gotparseBoolNodeTrue [] (strC "false") = false ∧
    gotparseBoolNodeTrue [] [] = false := by decide

def gotparseDropLeadingDots : List Nat → List Nat
  | [] => []
  | 46 :: rest => gotparseDropLeadingDots rest
  | c :: rest => c :: rest

def gotparseChainField (pipeline : List Nat) : List (List Nat) :=
  let text := gotparseDropLeadingDots (asciiTrim pipeline)
  if text = [] then [] else nonEmptyParts 46 text

theorem gotparseChainField_empty : gotparseChainField [] = [] := by decide
theorem gotparseChainField_dots : gotparseChainField (strC "...") = [] := by decide

theorem gotparseChainField_examples :
    gotparseChainField (strC ".Foo.Bar") = [strC "Foo", strC "Bar"] ∧
    gotparseChainField (strC "Foo..Bar") = [strC "Foo", strC "Bar"] ∧
    gotparseChainField (strC " .A ") = [strC "A"] := by decide

theorem gotparseChainField_no_empty (pipeline : List Nat) (p : List Nat)
    (hp : p ∈ gotparseChainField pipeline) : p ≠ [] := by
  unfold gotparseChainField at hp
  dsimp only at hp
  by_cases h : gotparseDropLeadingDots (asciiTrim pipeline) = []
  · simp [h] at hp
  · simp only [h, if_false] at hp
    exact nonEmptyParts_mem_nonempty 46 _ p hp

def gotparseFirstWord : List Nat → List Nat
  | [] => []
  | c :: rest =>
    if c = 32 ∨ c = 9 ∨ c = 10 then [] else c :: gotparseFirstWord rest

def gotparseIdentifierIdent (text pipeline : List Nat) : List Nat :=
  if text ≠ [] then text else gotparseFirstWord pipeline

theorem gotparseIdentifierIdent_text (text pipeline : List Nat) (h : text ≠ []) :
    gotparseIdentifierIdent text pipeline = text := by
  simp [gotparseIdentifierIdent, h]

theorem gotparseIdentifierIdent_empty (pipeline : List Nat) :
    gotparseIdentifierIdent [] pipeline = gotparseFirstWord pipeline := by
  simp [gotparseIdentifierIdent]

theorem gotparseFirstWord_examples :
    gotparseFirstWord (strC "cmd arg") = strC "cmd" ∧
    gotparseFirstWord (strC " cmd") = [] ∧
    gotparseFirstWord (strC "a\tb") = strC "a" ∧
    gotparseFirstWord [] = [] := by decide

def gotparseNumberText (text pipeline : List Nat) : List Nat :=
  if text ≠ [] then text else asciiTrim pipeline

theorem gotparseNumberText_text (text pipeline : List Nat) (h : text ≠ []) :
    gotparseNumberText text pipeline = text := by
  simp [gotparseNumberText, h]

theorem gotparseNumberText_pipeline (pipeline : List Nat) :
    gotparseNumberText [] pipeline = asciiTrim pipeline := by
  simp [gotparseNumberText]

def gotparseNumberIsComplex (text pipeline : List Nat) : Bool :=
  match (gotparseNumberText text pipeline).getLast? with
  | some c => c = 105
  | none => false

theorem gotparseNumberIsComplex_examples :
    gotparseNumberIsComplex (strC "12i") [] = true ∧
    gotparseNumberIsComplex [] (strC " 3.5i ") = true ∧
    gotparseNumberIsComplex (strC "12") [] = false ∧
    gotparseNumberIsComplex [] [] = false := by decide

/-- Naive substring search returning byte offset or `-1`. -/
def gotparseFindSubAux (needle : List Nat) : Nat → List Nat → Int
  | i, [] => -1
  | i, text =>
    if needle.length > text.length then -1
    else if text.take needle.length = needle then Int.ofNat i
    else
      match text with
      | [] => -1
      | _ :: rest => gotparseFindSubAux needle (i + 1) rest

def gotparseFindSubstring (text needle : List Nat) : Int :=
  if needle = [] then 0
  else gotparseFindSubAux needle 0 text

theorem gotparseFindSubstring_empty (text : List Nat) :
    gotparseFindSubstring text [] = 0 := by
  simp [gotparseFindSubstring]

theorem gotparseFindSubstring_longer (text needle : List Nat)
    (h : text.length < needle.length) :
    gotparseFindSubstring text needle = -1 := by
  by_cases hn : needle = []
  · simp [hn] at h
  · have hn' : ¬ needle = [] := hn
    cases text with
    | nil => simp [gotparseFindSubstring, hn', gotparseFindSubAux]
    | cons c rest =>
      have hcond : needle.length > (c :: rest).length := by omega
      unfold gotparseFindSubstring
      simp only [hn', if_false]
      unfold gotparseFindSubAux
      split
      · rfl
      · omega

theorem gotparseFindSubstring_examples :
    gotparseFindSubstring (strC "abcabc") (strC "bc") = 1 ∧
    gotparseFindSubstring (strC "abc") (strC "z") = -1 ∧
    gotparseFindSubstring (strC "abc") (strC "abc") = 0 ∧
    gotparseFindSubstring (strC "abc") [] = 0 := by decide

def gotparsePipeIsAssign (pipeline : List Nat) : Bool :=
  if 0 ≤ gotparseFindSubstring pipeline (strC ":=") then false
  else 0 ≤ gotparseFindSubstring pipeline (strC "=")

theorem gotparsePipeIsAssign_examples :
    gotparsePipeIsAssign (strC "x := y") = false ∧
    gotparsePipeIsAssign (strC "x = y") = true ∧
    gotparsePipeIsAssign (strC "x") = false ∧
    gotparsePipeIsAssign (strC ":=") = false := by decide

theorem gotparsePipeIsAssign_decl_wins (pipeline : List Nat)
    (h : 0 ≤ gotparseFindSubstring pipeline (strC ":=")) :
    gotparsePipeIsAssign pipeline = false := by
  simp [gotparsePipeIsAssign, h]

def gotparsePipeCmds (pipeline : List Nat) : List (List Nat) :=
  (splitOnByte 124 pipeline).map asciiTrim

theorem gotparsePipeCmds_nil : gotparsePipeCmds [] = [[]] := by decide

theorem gotparsePipeCmds_examples :
    gotparsePipeCmds (strC "a | b | c") = [strC "a", strC "b", strC "c"] ∧
    gotparsePipeCmds (strC " a ") = [strC "a"] ∧
    gotparsePipeCmds (strC "a||b") = [strC "a", [], strC "b"] := by decide

def gotparsePipeDecl (pipeline : List Nat) : List (List Nat) :=
  let declAt := gotparseFindSubstring pipeline (strC ":=")
  let assignAt := gotparseFindSubstring pipeline (strC "=")
  let marker := if 0 ≤ declAt then declAt else assignAt
  if marker < 0 then []
  else
    let pref := asciiTrim (pipeline.take marker.toNat)
    if pref = [] then [] else trimNonEmptyParts 44 pref

theorem gotparsePipeDecl_empty : gotparsePipeDecl [] = [] := by decide

theorem gotparsePipeDecl_examples :
    gotparsePipeDecl (strC "x, y := 1, 2") = [strC "x", strC "y"] ∧
    gotparsePipeDecl (strC "x = 1") = [strC "x"] ∧
    gotparsePipeDecl (strC " = 1") = [] ∧
    gotparsePipeDecl (strC "x, y") = [] ∧
    gotparsePipeDecl (strC "x := y = z") = [strC "x"] := by decide

end GotParse

/-! ## `gotmpl.x` — template values, escapes, words, unquote, split/parse helpers -/

namespace GoTmpl

inductive TVal where
  | none
  | str (s : List Nat)
  | intV (n : Int)
  | floatV (f : Int)
  | boolV (b : Bool)
  | listV (items : List TVal)
  | fieldsV (entries : List (List Nat × TVal))

def tmplTruth : TVal → Bool
  | .none => false
  | .boolV b => b
  | .intV n => decide (n ≠ 0)
  | .floatV f => decide (f ≠ 0)
  | .str s => decide (s ≠ [])
  | .listV xs => decide (xs ≠ [])
  | .fieldsV fs => decide (fs ≠ [])

theorem tmplTruth_none : tmplTruth .none = false := rfl
theorem tmplTruth_bool (b : Bool) : tmplTruth (.boolV b) = b := rfl

theorem tmplTruth_int_iff (n : Int) :
    tmplTruth (.intV n) = true ↔ n ≠ 0 := by
  simp [tmplTruth]

theorem tmplTruth_str_iff (s : List Nat) :
    tmplTruth (.str s) = true ↔ s ≠ [] := by
  simp [tmplTruth]

theorem tmplTruth_list_iff (xs : List TVal) :
    tmplTruth (.listV xs) = true ↔ xs ≠ [] := by
  simp [tmplTruth]

theorem tmplTruth_fields_iff (fs : List (List Nat × TVal)) :
    tmplTruth (.fieldsV fs) = true ↔ fs ≠ [] := by
  simp [tmplTruth]

def tmplValueString : TVal → List Nat
  | .str s => s
  | .intV n => GoQuick.intRepr n
  | .floatV _ => []
  | .boolV true => strC "true"
  | .boolV false => strC "false"
  | _ => []

theorem tmplValueString_str (s : List Nat) : tmplValueString (.str s) = s := rfl
theorem tmplValueString_int (n : Int) :
    tmplValueString (.intV n) = GoQuick.intRepr n := rfl
theorem tmplValueString_bool_true : tmplValueString (.boolV true) = strC "true" := rfl
theorem tmplValueString_bool_false : tmplValueString (.boolV false) = strC "false" := rfl
theorem tmplValueString_none : tmplValueString .none = [] := rfl
theorem tmplValueString_list (xs : List TVal) : tmplValueString (.listV xs) = [] := rfl

def tmplLookupFields : List (List Nat × TVal) → List Nat → Option TVal
  | [], _ => none
  | (k, v) :: rest, key => if k = key then some v else tmplLookupFields rest key

def tmplValueField (v : TVal) (key : List Nat) : TVal :=
  match v with
  | .fieldsV fs =>
    match tmplLookupFields fs key with
    | some x => x
    | none => .none
  | _ => .none

theorem tmplValueField_head (k : List Nat) (v : TVal) (fs : List (List Nat × TVal)) :
    tmplValueField (.fieldsV ((k, v) :: fs)) k = v := by
  simp [tmplValueField, tmplLookupFields]

theorem tmplValueField_miss_empty (key : List Nat) :
    tmplValueField (.fieldsV []) key = .none := by
  simp [tmplValueField, tmplLookupFields]

theorem tmplValueField_nonfields (v : TVal) (key : List Nat)
    (h : ∀ fs, v ≠ .fieldsV fs) : tmplValueField v key = .none := by
  cases v with
  | fieldsV fs => exact absurd rfl (h fs)
  | _ => rfl

theorem tmplValueField_skip (k k' : List Nat) (v : TVal)
    (fs : List (List Nat × TVal)) (hne : k ≠ k') :
    tmplValueField (.fieldsV ((k, v) :: fs)) k' =
      tmplValueField (.fieldsV fs) k' := by
  simp [tmplValueField, tmplLookupFields, hne]

def tmplHtmlByte (c : Nat) : List Nat :=
  if c = 38 then strC "&amp;"
  else if c = 60 then strC "&lt;"
  else if c = 62 then strC "&gt;"
  else if c = 34 then strC "&#34;"
  else if c = 39 then strC "&#39;"
  else [c]

def tmplEscapeHtml : List Nat → List Nat
  | [] => []
  | c :: rest => tmplHtmlByte c ++ tmplEscapeHtml rest

theorem tmplEscapeHtml_concat (a b : List Nat) :
    tmplEscapeHtml (a ++ b) = tmplEscapeHtml a ++ tmplEscapeHtml b := by
  induction a with
  | nil => simp [tmplEscapeHtml]
  | cons c rest ih =>
    simp only [List.cons_append, tmplEscapeHtml, ih, List.append_assoc]

theorem tmplHtmlByte_length_ge (c : Nat) : 1 ≤ (tmplHtmlByte c).length := by
  unfold tmplHtmlByte
  repeat (first | split | simp [strC] | decide | omega)

theorem tmplEscapeHtml_length_ge (text : List Nat) :
    text.length ≤ (tmplEscapeHtml text).length := by
  induction text with
  | nil => simp [tmplEscapeHtml]
  | cons c rest ih =>
    simp only [tmplEscapeHtml, List.length_append, List.length_cons]
    have h := tmplHtmlByte_length_ge c
    omega

theorem tmplEscapeHtml_examples :
    tmplEscapeHtml (strC "&") = strC "&amp;" ∧
    tmplEscapeHtml (strC "<>") = strC "&lt;&gt;" ∧
    tmplEscapeHtml (strC "'\"") = strC "&#39;&#34;" ∧
    tmplEscapeHtml (strC "abc") = strC "abc" := by decide

def tmplJsByte (c : Nat) : List Nat :=
  if c = 92 then [92, 92]
  else if c = 34 then [92, 34]
  else if c = 39 then strC "\\u0027"
  else if c = 60 then strC "\\u003c"
  else if c = 62 then strC "\\u003e"
  else if c = 38 then strC "\\u0026"
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else [c]

def tmplEscapeJs : List Nat → List Nat
  | [] => []
  | c :: rest => tmplJsByte c ++ tmplEscapeJs rest

theorem tmplEscapeJs_concat (a b : List Nat) :
    tmplEscapeJs (a ++ b) = tmplEscapeJs a ++ tmplEscapeJs b := by
  induction a with
  | nil => simp [tmplEscapeJs]
  | cons c rest ih =>
    simp only [List.cons_append, tmplEscapeJs, ih, List.append_assoc]

theorem tmplEscapeJs_examples :
    tmplEscapeJs (strC "a\\b") = strC "a\\\\b" ∧
    tmplEscapeJs (strC "\"") = strC "\\\"" ∧
    tmplEscapeJs (strC "<&>") = strC "\\u003c\\u0026\\u003e" := by decide

def tmplUrlUnreserved (c : Nat) : Bool :=
  (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    c = 45 ∨ c = 95 ∨ c = 46 ∨ c = 126

def tmplHexUpper (n : Nat) : Nat := if n < 10 then 48 + n else 55 + n

def tmplUrlByte (c : Nat) : List Nat :=
  if tmplUrlUnreserved c then [c]
  else if c = 32 then [43]
  else [37, tmplHexUpper ((c / 16) % 16), tmplHexUpper (c % 16)]

def tmplEscapeUrlQuery : List Nat → List Nat
  | [] => []
  | c :: rest => tmplUrlByte c ++ tmplEscapeUrlQuery rest

theorem tmplUrlByte_unreserved (c : Nat) (h : tmplUrlUnreserved c = true) :
    tmplUrlByte c = [c] := by
  simp [tmplUrlByte, h]

theorem tmplEscapeUrlQuery_plain (text : List Nat)
    (h : ∀ c ∈ text, tmplUrlUnreserved c = true) :
    tmplEscapeUrlQuery text = text := by
  induction text with
  | nil => rfl
  | cons c rest ih =>
    have hc := h c List.mem_cons_self
    have hr : ∀ x ∈ rest, tmplUrlUnreserved x = true :=
      fun x hx => h x (List.mem_cons_of_mem c hx)
    simp [tmplEscapeUrlQuery, tmplUrlByte_unreserved c hc, ih hr]

theorem tmplUrlByte_length_le (c : Nat) : (tmplUrlByte c).length ≤ 3 := by
  unfold tmplUrlByte
  split
  · simp
  · split
    · simp
    · simp [tmplHexUpper]

theorem tmplEscapeUrlQuery_length_le (text : List Nat) :
    (tmplEscapeUrlQuery text).length ≤ 3 * text.length := by
  induction text with
  | nil => simp [tmplEscapeUrlQuery]
  | cons c rest ih =>
    simp only [tmplEscapeUrlQuery, List.length_append, List.length_cons]
    have h := tmplUrlByte_length_le c
    omega

theorem tmplEscapeUrlQuery_examples :
    tmplEscapeUrlQuery (strC "a b") = strC "a+b" ∧
    tmplEscapeUrlQuery (strC "a/b") = strC "a%2Fb" ∧
    tmplEscapeUrlQuery (strC "Az09-._~") = strC "Az09-._~" := by decide

def tmplHtmlAttrAllowed (c : Nat) : Bool :=
  (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    c = 45 ∨ c = 95 ∨ c = 58

def tmplAttrByte (c : Nat) : List Nat :=
  if tmplHtmlAttrAllowed c then [c]
  else strC "&#" ++ GoQuick.intRepr (Int.ofNat c) ++ [59]

def tmplEscapeHtmlAttr : List Nat → List Nat
  | [] => []
  | c :: rest => tmplAttrByte c ++ tmplEscapeHtmlAttr rest

theorem tmplEscapeHtmlAttr_plain (text : List Nat)
    (h : ∀ c ∈ text, tmplHtmlAttrAllowed c = true) :
    tmplEscapeHtmlAttr text = text := by
  induction text with
  | nil => rfl
  | cons c rest ih =>
    have hc := h c List.mem_cons_self
    have hr : ∀ x ∈ rest, tmplHtmlAttrAllowed x = true :=
      fun x hx => h x (List.mem_cons_of_mem c hx)
    simp [tmplEscapeHtmlAttr, tmplAttrByte, hc, ih hr]

theorem tmplEscapeHtmlAttr_examples :
    tmplEscapeHtmlAttr (strC "a-b_c:1") = strC "a-b_c:1" ∧
    tmplEscapeHtmlAttr (strC " ") = strC "&#32;" ∧
    tmplEscapeHtmlAttr (strC "<") = strC "&#60;" := by decide

def tmplIsWordSep (c : Nat) : Bool := c = 32 ∨ c = 9 ∨ c = 10

def tmplFirstWord : List Nat → List Nat
  | [] => []
  | c :: rest => if tmplIsWordSep c then [] else c :: tmplFirstWord rest

def tmplDropSeps : List Nat → List Nat
  | [] => []
  | c :: rest => if tmplIsWordSep c then tmplDropSeps rest else c :: rest

def tmplRestAfterWord : List Nat → List Nat
  | [] => []
  | c :: rest =>
    if tmplIsWordSep c then tmplDropSeps (c :: rest)
    else tmplRestAfterWord rest

theorem tmplFirstWord_nil : tmplFirstWord [] = [] := rfl

theorem tmplFirstWord_head_sep (c : Nat) (rest : List Nat)
    (h : tmplIsWordSep c = true) : tmplFirstWord (c :: rest) = [] := by
  simp [tmplFirstWord, h]

theorem tmplFirstWord_all_nonsep (text : List Nat) (c : Nat)
    (hc : c ∈ tmplFirstWord text) : tmplIsWordSep c = false := by
  induction text with
  | nil => simp [tmplFirstWord] at hc
  | cons x rest ih =>
    unfold tmplFirstWord at hc
    by_cases hx : tmplIsWordSep x = true
    · simp [hx] at hc
    · have hxf : tmplIsWordSep x = false := by
        cases hb : tmplIsWordSep x <;> simp_all
      simp [hxf] at hc
      rcases hc with hcx | hc'
      · rw [hcx]
        exact hxf
      · exact ih hc'

theorem tmplDropSeps_head_nonsep (text : List Nat) (c : Nat)
    (h : (tmplDropSeps text).head? = some c) : tmplIsWordSep c = false := by
  induction text with
  | nil => simp [tmplDropSeps] at h
  | cons x rest ih =>
    unfold tmplDropSeps at h
    by_cases hx : tmplIsWordSep x = true
    · simp [hx] at h
      exact ih h
    · have hxf : tmplIsWordSep x = false := by
        cases hb : tmplIsWordSep x <;> simp_all
      simp only [hxf, if_false] at h
      have hxc : x = c := by
        have hh : (x :: rest).head? = some c := h
        exact Option.some.inj hh
      rw [← hxc]
      exact hxf

theorem tmplRestAfterWord_head_nonsep (text : List Nat) (c : Nat)
    (h : (tmplRestAfterWord text).head? = some c) : tmplIsWordSep c = false := by
  induction text with
  | nil => simp [tmplRestAfterWord] at h
  | cons x rest ih =>
    unfold tmplRestAfterWord at h
    by_cases hx : tmplIsWordSep x = true
    · simp [hx] at h
      exact tmplDropSeps_head_nonsep (x :: rest) c h
    · simp [hx] at h
      exact ih h

theorem tmplFirstWord_examples :
    tmplFirstWord (strC "foo bar") = strC "foo" ∧
    tmplFirstWord (strC "  x") = [] ∧
    tmplFirstWord [] = [] := by decide

theorem tmplRestAfterWord_examples :
    tmplRestAfterWord (strC "foo  bar") = strC "bar" ∧
    tmplRestAfterWord (strC "foo") = [] ∧
    tmplRestAfterWord (strC "  x") = strC "x" := by decide

def tmplUnescape : List Nat → List Nat
  | [] => []
  | 92 :: esc :: rest =>
    (if esc = 110 then [10]
     else if esc = 116 then [9]
     else if esc = 114 then [13]
     else if esc = 34 then [34]
     else if esc = 92 then [92]
     else [esc]) ++ tmplUnescape rest
  | c :: rest => c :: tmplUnescape rest

theorem tmplUnescape_id_of_no_backslash (l : List Nat) (h : 92 ∉ l) :
    tmplUnescape l = l := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
    have hc : c ≠ 92 := fun hc => h (by simp [hc])
    have hr : 92 ∉ rest := fun hm => h (List.mem_cons_of_mem c hm)
    simp [tmplUnescape, hc, ih hr]

def tmplUnquote (arg : List Nat) : List Nat :=
  if arg.length < 2 then arg
  else if arg.head? = some 96 then
    (arg.drop 1).take (arg.length - 2)
  else if arg.head? = some 34 then
    tmplUnescape ((arg.drop 1).take (arg.length - 2))
  else arg

theorem tmplUnquote_short (arg : List Nat) (h : arg.length < 2) :
    tmplUnquote arg = arg := by
  simp [tmplUnquote, h]

theorem tmplUnquote_backtick (s : List Nat) :
    tmplUnquote (96 :: (s ++ [96])) = s := by
  unfold tmplUnquote
  have hlen : ¬ (96 :: (s ++ [96])).length < 2 := by simp
  have hhead : (96 :: (s ++ [96])).head? = some 96 := rfl
  simp only [hlen, if_false, hhead, if_true]
  simp

theorem tmplUnquote_quoted_plain (s : List Nat) (h : 92 ∉ s) :
    tmplUnquote (34 :: (s ++ [34])) = s := by
  unfold tmplUnquote
  have hlen : ¬ (34 :: (s ++ [34])).length < 2 := by simp
  have hhead : (34 :: (s ++ [34])).head? = some 34 := rfl
  have hheadne : (34 :: (s ++ [34])).head? ≠ some 96 := by
    rw [hhead]; decide
  simp only [hlen, if_false, hheadne, if_false, hhead, if_true]
  have hsub : ((34 :: (s ++ [34])).drop 1).take ((34 :: (s ++ [34])).length - 2) = s := by
    simp
  rw [hsub]
  exact tmplUnescape_id_of_no_backslash s h

theorem tmplUnescape_examples :
    tmplUnescape (strC "a\\nb") = [97, 10, 98] ∧
    tmplUnescape (strC "\\t\\r") = [9, 13] ∧
    tmplUnescape (strC "\\\"\\\\") = [34, 92] ∧
    tmplUnescape (strC "\\q") = strC "q" := by decide

theorem tmplUnquote_examples :
    tmplUnquote (strC "\"hi\"") = strC "hi" ∧
    tmplUnquote (strC "`raw`") = strC "raw" ∧
    tmplUnquote (strC "abc") = strC "abc" ∧
    tmplUnquote (strC "a") = strC "a" := by decide

theorem tmplUnquote_unquoted_identity (s : List Nat) :
    tmplUnquote (97 :: (s ++ [98])) = 97 :: (s ++ [98]) := by
  -- only backtick- and double-quoted arguments are unquoted
  unfold tmplUnquote
  have hlen : ¬ (97 :: (s ++ [98])).length < 2 := by simp
  have hhead : (97 :: (s ++ [98])).head? = some 97 := rfl
  have hne96 : (97 :: (s ++ [98])).head? ≠ some 96 := by
    rw [hhead]; decide
  have hne34 : (97 :: (s ++ [98])).head? ≠ some 34 := by
    rw [hhead]; decide
  simp only [hlen, if_false, hne96, if_false, hne34, if_false]

def tmplSplitCmdGo (depth : Nat) (inStr : Bool) (quote : Nat)
    (cur : List Nat) (acc : List (List Nat)) : List Nat → List (List Nat)
  | [] => acc ++ [asciiTrim cur]
  | c :: rest =>
    if inStr then
      if c = 92 then
        match rest with
        | c2 :: rest2 => tmplSplitCmdGo depth true quote (cur ++ [c, c2]) acc rest2
        | [] => tmplSplitCmdGo depth true quote (cur ++ [c]) acc []
      else if c = quote then
        tmplSplitCmdGo depth false quote (cur ++ [c]) acc rest
      else
        tmplSplitCmdGo depth true quote (cur ++ [c]) acc rest
    else
      if c = 34 ∨ c = 96 then
        tmplSplitCmdGo depth true c (cur ++ [c]) acc rest
      else if c = 40 then
        tmplSplitCmdGo (depth + 1) false quote (cur ++ [c]) acc rest
      else if c = 41 then
        tmplSplitCmdGo (if depth > 0 then depth - 1 else 0) false quote (cur ++ [c]) acc rest
      else if c = 124 ∧ depth = 0 then
        tmplSplitCmdGo depth false quote [] (acc ++ [asciiTrim cur]) rest
      else
        tmplSplitCmdGo depth false quote (cur ++ [c]) acc rest

def tmplSplitCommands (text : List Nat) : List (List Nat) :=
  tmplSplitCmdGo 0 false 32 [] [] text

theorem tmplSplitCommands_examples :
    tmplSplitCommands (strC "a | b | c") = [strC "a", strC "b", strC "c"] ∧
    tmplSplitCommands (strC "  a |  b  ") = [strC "a", strC "b"] ∧
    tmplSplitCommands (strC "call(a|b) | c") = [strC "call(a|b)", strC "c"] ∧
    tmplSplitCommands (strC "a \"b|c\"") = [strC "a \"b|c\""] := by decide

theorem tmplSplitCommands_empty : tmplSplitCommands [] = [[]] := by decide

def tmplSplitArgsGo (depth : Nat) (inStr : Bool) (quote : Nat)
    (cur : List Nat) (acc : List (List Nat)) : List Nat → List (List Nat)
  | [] => if cur = [] then acc else acc ++ [cur]
  | c :: rest =>
    if inStr then
      if c = 92 then
        match rest with
        | c2 :: rest2 => tmplSplitArgsGo depth true quote (cur ++ [c, c2]) acc rest2
        | [] => tmplSplitArgsGo depth true quote (cur ++ [c]) acc []
      else if c = quote then
        tmplSplitArgsGo depth false quote (cur ++ [c]) acc rest
      else
        tmplSplitArgsGo depth true quote (cur ++ [c]) acc rest
    else
      if c = 34 ∨ c = 96 then
        tmplSplitArgsGo depth true c (cur ++ [c]) acc rest
      else if c = 40 then
        tmplSplitArgsGo (depth + 1) false quote (cur ++ [c]) acc rest
      else if c = 41 then
        tmplSplitArgsGo (if depth > 0 then depth - 1 else 0) false quote (cur ++ [c]) acc rest
      else if (c = 32 ∨ c = 9 ∨ c = 10) ∧ depth = 0 then
        if cur = [] then tmplSplitArgsGo depth false quote [] acc rest
        else tmplSplitArgsGo depth false quote [] (acc ++ [cur]) rest
      else
        tmplSplitArgsGo depth false quote (cur ++ [c]) acc rest

def tmplSplitArgs (text : List Nat) : List (List Nat) :=
  tmplSplitArgsGo 0 false 32 [] [] text

theorem tmplSplitArgs_empty : tmplSplitArgs [] = [] := by decide
theorem tmplSplitArgs_spaces : tmplSplitArgs (strC "   ") = [] := by decide

theorem tmplSplitArgs_examples :
    tmplSplitArgs (strC "a  b\tc") = [strC "a", strC "b", strC "c"] ∧
    tmplSplitArgs (strC "a \"c d\" (e f)") =
      [strC "a", strC "\"c d\"", strC "(e f)"] ∧
    tmplSplitArgs (strC "(a (b c)) d") = [strC "(a (b c))", strC "d"] := by decide

def tmplParseIntDigits (acc : Nat) : List Nat → Nat
  | [] => acc
  | c :: rest =>
    if 48 ≤ c ∧ c ≤ 57 then tmplParseIntDigits (acc * 10 + (c - 48)) rest
    else tmplParseIntDigits acc rest

def tmplParseInt (text : List Nat) : Int :=
  match text with
  | 45 :: rest => -(Int.ofNat (tmplParseIntDigits 0 rest))
  | _ => Int.ofNat (tmplParseIntDigits 0 text)

theorem tmplParseInt_empty : tmplParseInt [] = 0 := rfl
theorem tmplParseInt_123 : tmplParseInt (strC "123") = 123 := by decide
theorem tmplParseInt_neg45 : tmplParseInt (strC "-45") = -45 := by decide

theorem tmplParseInt_ignores_nondigits :
    tmplParseInt (strC "12ab34") = 1234 := by decide

theorem tmplParseInt_double_minus :
    tmplParseInt (strC "--5") = -5 := by decide

end GoTmpl



/-! ## `goast.x` — AST helper models, scopes, directives, filters -/

namespace GoAst

def goastIsUpperByte (c : Nat) : Bool := decide (65 ≤ c ∧ c ≤ 90)

def goastIsExported : List Nat → Bool
  | [] => false
  | c :: _ => goastIsUpperByte c

theorem goastIsExported_nil : goastIsExported [] = false := rfl

theorem goastIsExported_cons_iff (c : Nat) (rest : List Nat) :
    goastIsExported (c :: rest) = true ↔ 65 ≤ c ∧ c ≤ 90 := by
  simp [goastIsExported, goastIsUpperByte]

theorem goastIsExported_examples :
    goastIsExported (strC "Foo") = true ∧
    goastIsExported (strC "foo") = false ∧
    goastIsExported (strC "_X") = false ∧
    goastIsExported [] = false ∧
    goastIsExported (strC "Z9") = true := by decide

def goastObjKindString (kind : Nat) : List Nat :=
  if kind = 0 then strC "bad"
  else if kind = 1 then strC "package"
  else if kind = 2 then strC "const"
  else if kind = 3 then strC "type"
  else if kind = 4 then strC "var"
  else if kind = 5 then strC "func"
  else if kind = 6 then strC "label"
  else strC "bad"

theorem goastObjKindString_examples :
    goastObjKindString 0 = strC "bad" ∧
    goastObjKindString 1 = strC "package" ∧
    goastObjKindString 2 = strC "const" ∧
    goastObjKindString 3 = strC "type" ∧
    goastObjKindString 4 = strC "var" ∧
    goastObjKindString 5 = strC "func" ∧
    goastObjKindString 6 = strC "label" := by decide

theorem goastObjKindString_fallback (kind : Nat) (h : 7 ≤ kind) :
    goastObjKindString kind = strC "bad" := by
  unfold goastObjKindString
  have h0 : kind ≠ 0 := by omega
  have h1 : kind ≠ 1 := by omega
  have h2 : kind ≠ 2 := by omega
  have h3 : kind ≠ 3 := by omega
  have h4 : kind ≠ 4 := by omega
  have h5 : kind ≠ 5 := by omega
  have h6 : kind ≠ 6 := by omega
  simp [h0, h1, h2, h3, h4, h5, h6]

def goastCommentOne (text : List Nat) : List Nat :=
  match text with
  | 47 :: 47 :: rest =>
      match rest with
      | 32 :: r => r
      | _ => rest
  | 47 :: 42 :: rest =>
      if 4 ≤ text.length then (text.drop 2).take (text.length - 4) else text
  | _ => text

def goastCommentText : List (List Nat) → List Nat
  | [] => []
  | g :: gs => goastCommentOne g ++ [10] ++ goastCommentText gs

theorem goastCommentText_nil : goastCommentText [] = [] := rfl

theorem goastCommentOne_line_no_space (c : Nat) (rest : List Nat) (h : c ≠ 32) :
    goastCommentOne (47 :: 47 :: c :: rest) = c :: rest := by
  simp [goastCommentOne, h]

theorem goastCommentOne_examples :
    goastCommentOne (strC "// hello") = strC "hello" ∧
    goastCommentOne (strC "//hello") = strC "hello" ∧
    goastCommentOne (strC "///x") = strC "/x" ∧
    goastCommentOne (strC "/*hi*/") = strC "hi" ∧
    goastCommentOne (strC "/**/") = [] ∧
    goastCommentOne (strC "/") = strC "/" ∧
    goastCommentOne (strC "/*") = strC "/*" ∧
    goastCommentOne (strC "plain") = strC "plain" := by decide

theorem goastCommentText_examples :
    goastCommentText [strC "// a", strC "/*b*/"] = strC "a\nb\n" ∧
    goastCommentText [strC "//"] = [10] := by decide

inductive AstExpr where
  | atom (tag : Nat)
  | paren (inner : AstExpr)

def goastUnparen : AstExpr → AstExpr
  | AstExpr.atom n => AstExpr.atom n
  | AstExpr.paren inner => goastUnparen inner

theorem goastUnparen_idempotent (e : AstExpr) :
    goastUnparen (goastUnparen e) = goastUnparen e := by
  induction e with
  | atom n => rfl
  | paren inner ih => simpa [goastUnparen] using ih

theorem goastUnparen_is_atom (e : AstExpr) :
    ∃ n, goastUnparen e = AstExpr.atom n := by
  induction e with
  | atom n => exact ⟨n, rfl⟩
  | paren inner ih => simpa [goastUnparen] using ih

theorem goastUnparen_examples :
    goastUnparen (AstExpr.paren (AstExpr.paren (AstExpr.atom 7))) = AstExpr.atom 7 ∧
    goastUnparen (AstExpr.atom 3) = AstExpr.atom 3 := by
  constructor <;> rfl

structure ScopeObj where
  kind : Nat
  name : List Nat
deriving DecidableEq

def goastScopeInsert : List ScopeObj → ScopeObj → Option ScopeObj × List ScopeObj
  | [], obj => (none, [obj])
  | o :: os, obj =>
      if o.name = obj.name then (some o, o :: os)
      else
        let r := goastScopeInsert os obj
        (r.1, o :: r.2)

def goastScopeLookup : List ScopeObj → List Nat → Option ScopeObj
  | [], _ => none
  | o :: os, name => if o.name = name then some o else goastScopeLookup os name

theorem goastScopeLookup_nil (name : List Nat) :
    goastScopeLookup [] name = none := rfl

theorem goastScopeLookup_cons_same (o : ScopeObj) (os : List ScopeObj) :
    goastScopeLookup (o :: os) o.name = some o := by
  simp [goastScopeLookup]

theorem goastScopeLookup_cons_ne (o : ScopeObj) (os : List ScopeObj) (name : List Nat)
    (h : o.name ≠ name) :
    goastScopeLookup (o :: os) name = goastScopeLookup os name := by
  simp [goastScopeLookup, h]

theorem goastScopeInsert_nil (obj : ScopeObj) :
    goastScopeInsert [] obj = (none, [obj]) := rfl

theorem goastScopeInsert_hit (o : ScopeObj) (os : List ScopeObj) (obj : ScopeObj)
    (h : o.name = obj.name) :
    goastScopeInsert (o :: os) obj = (some o, o :: os) := by
  simp [goastScopeInsert, h]

theorem goastScopeInsert_existing (os : List ScopeObj) (obj old : ScopeObj)
    (h : goastScopeLookup os obj.name = some old) :
    goastScopeInsert os obj = (some old, os) := by
  induction os with
  | nil => simp [goastScopeLookup] at h
  | cons o rest ih =>
      by_cases hname : o.name = obj.name
      · have hs : goastScopeLookup (o :: rest) obj.name = some o := by
          simp [goastScopeLookup, hname]
        rw [hs] at h
        have ho : o = old := Option.some.inj h
        cases ho
        simp [goastScopeInsert, hname]
      · have hlook : goastScopeLookup (o :: rest) obj.name = goastScopeLookup rest obj.name := by
          simp [goastScopeLookup, hname]
        rw [hlook] at h
        have heir := ih h
        simp [goastScopeInsert, hname, heir]

theorem goastScopeInsert_absent_lookup (os : List ScopeObj) (obj : ScopeObj)
    (h : goastScopeLookup os obj.name = none) :
    (goastScopeInsert os obj).1 = none ∧
    goastScopeLookup (goastScopeInsert os obj).2 obj.name = some obj := by
  induction os with
  | nil => simp [goastScopeInsert, goastScopeLookup]
  | cons o rest ih =>
      by_cases hname : o.name = obj.name
      · have hs : goastScopeLookup (o :: rest) obj.name = some o := by
          simp [goastScopeLookup, hname]
        rw [hs] at h
        cases h
      · have hlook : goastScopeLookup (o :: rest) obj.name = goastScopeLookup rest obj.name := by
          simp [goastScopeLookup, hname]
        rw [hlook] at h
        have ih' := ih h
        simp [goastScopeInsert, goastScopeLookup, hname, ih'.1, ih'.2]

theorem goastScopeInsert_absent_length (os : List ScopeObj) (obj : ScopeObj)
    (h : goastScopeLookup os obj.name = none) :
    (goastScopeInsert os obj).2.length = os.length + 1 := by
  induction os with
  | nil => rfl
  | cons o rest ih =>
      by_cases hname : o.name = obj.name
      · have hs : goastScopeLookup (o :: rest) obj.name = some o := by
          simp [goastScopeLookup, hname]
        rw [hs] at h
        cases h
      · have hlook : goastScopeLookup (o :: rest) obj.name = goastScopeLookup rest obj.name := by
          simp [goastScopeLookup, hname]
        rw [hlook] at h
        simp [goastScopeInsert, hname, ih h]

theorem goastScopeInsert_examples :
    let a := ScopeObj.mk 4 (strC "x")
    let b := ScopeObj.mk 3 (strC "y")
    let l0 := [a]
    (goastScopeLookup l0 (strC "x") = some a) ∧
    (goastScopeInsert l0 a).1 = some a ∧
    (goastScopeInsert l0 b).1 = none ∧
    (goastScopeInsert l0 b).2 = [a, b] := by decide

def goastTakeNonBlank : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: rest =>
      if c = 32 ∨ c = 9 then ([], c :: rest)
      else
        let r := goastTakeNonBlank rest
        (c :: r.1, r.2)

theorem goastTakeNonBlank_nonblank (c : Nat) (rest : List Nat)
    (h1 : c ≠ 32) (h2 : c ≠ 9) :
    goastTakeNonBlank (c :: rest) =
      (c :: (goastTakeNonBlank rest).1, (goastTakeNonBlank rest).2) := by
  have hc : ¬ (c = 32 ∨ c = 9) := by omega
  simp [goastTakeNonBlank, hc]

def goastDropSpaces : List Nat → List Nat
  | [] => []
  | c :: rest => if c = 32 then goastDropSpaces rest else c :: rest

def goastDropBlank : List Nat → List Nat
  | [] => []
  | c :: rest => if c = 32 ∨ c = 9 then goastDropBlank rest else c :: rest

theorem goastDropSpaces_32 (rest : List Nat) :
    goastDropSpaces (32 :: rest) = goastDropSpaces rest := rfl

theorem goastDropSpaces_head (c : Nat) (rest : List Nat) (h : c ≠ 32) :
    goastDropSpaces (c :: rest) = c :: rest := by
  simp [goastDropSpaces, h]

theorem goastDropBlank_head (c : Nat) (rest : List Nat) (h1 : c ≠ 32) (h2 : c ≠ 9) :
    goastDropBlank (c :: rest) = c :: rest := by
  have hc : ¬ (c = 32 ∨ c = 9) := by omega
  simp [goastDropBlank, hc]

def goastParseDirective (text : List Nat) : Option (List Nat × List Nat × List Nat) :=
  match text with
  | 47 :: 47 :: 103 :: 111 :: 58 :: rest =>
      let tr := goastTakeNonBlank rest
      if tr.1 = [] then none
      else
        let nr := goastTakeNonBlank (goastDropBlank tr.2)
        some (tr.1, nr.1, goastDropBlank nr.2)
  | _ => none

theorem goastParseDirective_examples :
    goastParseDirective (strC "//go:build ignore") = some (strC "build", strC "ignore", []) ∧
    goastParseDirective (strC "//go:generate go run x") = some (strC "generate", strC "go", strC "run x") ∧
    goastParseDirective (strC "//go:build") = some (strC "build", [], []) ∧
    goastParseDirective (strC "//go: tool") = none ∧
    goastParseDirective (strC "//go:") = none ∧
    goastParseDirective (strC "//go") = none ∧
    goastParseDirective (strC "//gox:y") = none ∧
    goastParseDirective (strC "// x") = none ∧
    goastParseDirective [] = none := by decide

theorem goastParseDirective_tab :
    goastParseDirective (strC "//go:generate\tgo run x") =
      some (strC "generate", strC "go", strC "run x") := by decide

inductive GoSpec where
  | importSpec
  | valueSpec (names : List (List Nat))
  | typeSpec (name : List Nat)
deriving DecidableEq

def goastFilterSpec (keep : List Nat → Bool) : GoSpec → Option GoSpec
  | GoSpec.importSpec => none
  | GoSpec.valueSpec names =>
      let ks := names.filter keep
      if ks = [] then none else some (GoSpec.valueSpec ks)
  | GoSpec.typeSpec name => if keep name then some (GoSpec.typeSpec name) else none

theorem goastFilterSpec_import (keep : List Nat → Bool) :
    goastFilterSpec keep GoSpec.importSpec = none := rfl

theorem goastFilterSpec_type_iff (keep : List Nat → Bool) (name : List Nat) :
    goastFilterSpec keep (GoSpec.typeSpec name) = some (GoSpec.typeSpec name) ↔
      keep name = true := by
  unfold goastFilterSpec
  by_cases h : keep name = true <;> simp [h]

theorem goastFilterSpec_value_none_iff (keep : List Nat → Bool) (names : List (List Nat)) :
    goastFilterSpec keep (GoSpec.valueSpec names) = none ↔ names.filter keep = [] := by
  unfold goastFilterSpec
  by_cases h : names.filter keep = [] <;> simp [h]

theorem goastFilterSpec_value_some (keep : List Nat → Bool) (names : List (List Nat))
    (h : names.filter keep ≠ []) :
    goastFilterSpec keep (GoSpec.valueSpec names) =
      some (GoSpec.valueSpec (names.filter keep)) := by
  unfold goastFilterSpec
  simp [h]

theorem goastFilterSpec_value_mem (keep : List Nat → Bool) (names out : List (List Nat))
    (h : goastFilterSpec keep (GoSpec.valueSpec names) = some (GoSpec.valueSpec out)) :
    ∀ n ∈ out, n ∈ names ∧ keep n = true := by
  intro n hn
  unfold goastFilterSpec at h
  by_cases hempty : names.filter keep = []
  · simp [hempty] at h
  · simp only [hempty, if_false, Option.some.injEq, GoSpec.valueSpec.injEq] at h
    subst h
    exact List.mem_filter.mp hn

theorem goastFilterSpec_examples :
    goastFilterSpec (fun n => decide (n.length > 1))
      (GoSpec.valueSpec [strC "a", strC "bb"]) = some (GoSpec.valueSpec [strC "bb"]) ∧
    goastFilterSpec (fun _ => false) (GoSpec.valueSpec [strC "a"]) = none ∧
    goastFilterSpec (fun n => decide (n = strC "T")) (GoSpec.typeSpec (strC "T")) =
      some (GoSpec.typeSpec (strC "T")) ∧
    goastFilterSpec (fun _ => false) (GoSpec.typeSpec (strC "T")) = none := by decide

def goastHasCodeGenAux : List Nat → Bool
  | [] => false
  | c :: rest =>
      let l := c :: rest
      if l.length < 9 then false
      else if l.take 9 = strC "Code gene" then true
      else goastHasCodeGenAux rest

def goastHasCodeGen (text : List Nat) : Bool := goastHasCodeGenAux text

theorem goastHasCodeGen_nil : goastHasCodeGen [] = false := rfl

theorem goastHasCodeGen_short (text : List Nat) (h : text.length < 9) :
    goastHasCodeGen text = false := by
  cases text with
  | nil => rfl
  | cons c rest =>
      unfold goastHasCodeGen goastHasCodeGenAux
      dsimp only
      rw [if_pos h]

theorem goastHasCodeGen_examples :
    goastHasCodeGen (strC "Code generated by hand. DO NOT EDIT.") = true ∧
    goastHasCodeGen (strC "prefix Code gene suffix") = true ∧
    goastHasCodeGen (strC "ordinary comment") = false ∧
    goastHasCodeGen (strC "Code gen") = false := by decide

def goastIsGenerated : List (List (List Nat)) → Bool
  | [] => false
  | g :: gs => goastHasCodeGen (goastCommentText g) || goastIsGenerated gs

theorem goastIsGenerated_cons_hit (g : List (List Nat))
    (gs : List (List (List Nat)))
    (h : goastHasCodeGen (goastCommentText g) = true) :
    goastIsGenerated (g :: gs) = true := by
  simp [goastIsGenerated, h]

theorem goastIsGenerated_examples :
    goastIsGenerated [[strC "// Code generated by hand. DO NOT EDIT."]] = true ∧
    goastIsGenerated [[strC "// ordinary comment"]] = false ∧
    goastIsGenerated [] = false := by decide

inductive GoAstMini where
  | ident (name : List Nat) (pos : Nat)
  | basicLit (value : List Nat) (pos : Nat)
  | other

def goastNotNilFilter : GoAstMini → Bool
  | GoAstMini.ident name pos => decide (name ≠ [] ∨ pos ≠ 0)
  | GoAstMini.basicLit value pos => decide (value ≠ [] ∨ pos ≠ 0)
  | GoAstMini.other => true

theorem goastNotNilFilter_examples :
    goastNotNilFilter (GoAstMini.ident [] 0) = false ∧
    goastNotNilFilter (GoAstMini.ident (strC "x") 0) = true ∧
    goastNotNilFilter (GoAstMini.ident [] 5) = true ∧
    goastNotNilFilter (GoAstMini.basicLit [] 0) = false ∧
    goastNotNilFilter (GoAstMini.basicLit (strC "1") 0) = true ∧
    goastNotNilFilter GoAstMini.other = true := by decide

/-! ### `goast_directive_parse_args` scanner model -/

def isDirectiveBlank (c : Nat) : Bool := decide (c = 32 ∨ c = 9)

def dropDirectiveBlanks : List Nat → List Nat
  | [] => []
  | c :: cs =>
      if isDirectiveBlank c then dropDirectiveBlanks cs else c :: cs

theorem dropDirectiveBlanks_nil : dropDirectiveBlanks [] = [] := rfl

theorem dropDirectiveBlanks_head_blank (c : Nat) (cs : List Nat)
    (h : isDirectiveBlank c = true) :
    dropDirectiveBlanks (c :: cs) = dropDirectiveBlanks cs := by
  simp [dropDirectiveBlanks, h]

theorem dropDirectiveBlanks_head_nonspace (c : Nat) (cs : List Nat)
    (h : isDirectiveBlank c = false) :
    dropDirectiveBlanks (c :: cs) = c :: cs := by
  simp [dropDirectiveBlanks, h]

theorem dropDirectiveBlanks_idempotent (l : List Nat) :
    dropDirectiveBlanks (dropDirectiveBlanks l) = dropDirectiveBlanks l := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    by_cases hc : isDirectiveBlank c = true
    · simp [dropDirectiveBlanks, hc, ih]
    · have hf : isDirectiveBlank c = false := by
        cases hb : isDirectiveBlank c <;> simp_all
      simp [dropDirectiveBlanks, hf]

theorem dropDirectiveBlanks_append_blanks (bs l : List Nat)
    (h : ∀ b ∈ bs, isDirectiveBlank b = true) :
    dropDirectiveBlanks (bs ++ l) = dropDirectiveBlanks l := by
  induction bs with
  | nil => rfl
  | cons b bs ih =>
    have hb : isDirectiveBlank b = true := h b (by simp)
    have hbs : ∀ x ∈ bs, isDirectiveBlank x = true := by
      intro x hx
      exact h x (by simp [hx])
    simp [List.cons_append, dropDirectiveBlanks, hb, ih hbs]

theorem dropDirectiveBlanks_eq_nil_of_all (l : List Nat)
    (h : ∀ c ∈ l, isDirectiveBlank c = true) :
    dropDirectiveBlanks l = [] := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    have hc : isDirectiveBlank c = true := h c (by simp)
    have hcs : ∀ x ∈ cs, isDirectiveBlank x = true := by
      intro x hx
      exact h x (by simp [hx])
    simp [dropDirectiveBlanks, hc, ih hcs]

structure QuotedScanResult where
  arg : List Nat
  rest : List Nat
  closed : Bool
  deriving DecidableEq

def scanQuotedArg (quote : Nat) : List Nat → List Nat → QuotedScanResult
  | [], acc => ⟨acc, [], false⟩
  | c :: cs, acc =>
      if quote = 34 ∧ c = 92 then
        match cs with
        | [] => ⟨acc ++ [92], [], false⟩
        | d :: ds => scanQuotedArg quote ds (acc ++ [d])
      else if c = quote then ⟨acc, cs, true⟩
      else scanQuotedArg quote cs (acc ++ [c])

def scanBareArg : List Nat → List Nat → List Nat × List Nat
  | [], acc => (acc, [])
  | c :: cs, acc =>
      if isDirectiveBlank c then (acc, c :: cs)
      else scanBareArg cs (acc ++ [c])

def directiveArgsAux (fuel : Nat) :
    List Nat → List (List Nat) → Bool → Bool × List (List Nat)
  | input, acc, ok =>
      match fuel with
      | 0 => (ok, acc)
      | f + 1 =>
          let rest := dropDirectiveBlanks input
          match rest with
          | [] => (ok, acc)
          | c :: cs =>
              if c = 34 ∨ c = 96 then
                let r := scanQuotedArg c cs []
                directiveArgsAux f r.rest (acc ++ [r.arg]) (ok && r.closed)
              else
                let r := scanBareArg (c :: cs) []
                directiveArgsAux f r.2 (acc ++ [r.1]) ok

def directiveParseArgsL (text : List Nat) : Bool × List (List Nat) :=
  directiveArgsAux text.length text [] true

theorem scanQuotedArg_empty (q : Nat) (acc : List Nat) :
    scanQuotedArg q [] acc = ⟨acc, [], false⟩ := rfl

theorem scanQuotedArg_closing (q : Nat) (cs acc : List Nat) :
    scanQuotedArg q (q :: cs) acc = ⟨acc, cs, true⟩ := by
  have h : ¬ (q = 34 ∧ q = 92) := by omega
  unfold scanQuotedArg
  rw [if_neg h]
  simp

theorem scanQuotedArg_escape_double (d : Nat) (ds acc : List Nat) :
    scanQuotedArg 34 (92 :: d :: ds) acc =
      scanQuotedArg 34 ds (acc ++ [d]) := by
  conv =>
    lhs
    unfold scanQuotedArg
  have hh : (34 = 34 ∧ 92 = 92) := by decide
  rw [if_pos hh]

theorem scanQuotedArg_backtick_backslash (cs acc : List Nat) :
    scanQuotedArg 96 (92 :: cs) acc =
      scanQuotedArg 96 cs (acc ++ [92]) := by
  conv =>
    lhs
    unfold scanQuotedArg
  have hne : ¬ (96 = 34 ∧ 92 = 92) := by decide
  rw [if_neg hne]
  have hne2 : ¬ (92 = 96) := by decide
  rw [if_neg hne2]

theorem directiveArgsAux_nil (fuel : Nat) (acc : List (List Nat)) (ok : Bool) :
    directiveArgsAux fuel [] acc ok = (ok, acc) := by
  cases fuel <;> rfl

theorem directiveArgsAux_all_blanks (fuel : Nat) (l : List Nat)
    (h : ∀ c ∈ l, isDirectiveBlank c = true)
    (acc : List (List Nat)) (ok : Bool) :
    directiveArgsAux fuel l acc ok = (ok, acc) := by
  cases fuel with
  | zero => rfl
  | succ f =>
    unfold directiveArgsAux
    rw [dropDirectiveBlanks_eq_nil_of_all l h]

theorem directiveParseArgsL_nil : directiveParseArgsL [] = (true, []) := rfl

theorem directiveParseArgsL_space_only :
    directiveParseArgsL (strC " \t  ") = (true, []) := by
  unfold directiveParseArgsL
  apply directiveArgsAux_all_blanks
  intro c hc
  have : c ∈ strC " \t  " := hc
  simp [strC, isDirectiveBlank] at this
  rcases this with rfl | rfl | rfl | rfl <;> decide

theorem directiveParseArgsL_examples :
    directiveParseArgsL (strC "a b") = (true, [strC "a", strC "b"]) ∧
    directiveParseArgsL (strC "  go\trun x ") =
      (true, [strC "go", strC "run", strC "x"]) ∧
    directiveParseArgsL (strC "\"a b\" c") = (true, [strC "a b", strC "c"]) ∧
    directiveParseArgsL (strC "`a\\b c` d") =
      (true, [strC "a\\b c", strC "d"]) ∧
    directiveParseArgsL (strC "\"a\\\"b\" c") =
      (true, [strC "a\"b", strC "c"]) ∧
    directiveParseArgsL (strC "\"a\\\\b\"") = (true, [strC "a\\b"]) ∧
    directiveParseArgsL (strC "'a b'") = (true, [strC "'a", strC "b'"]) ∧
    directiveParseArgsL (strC "\"abc") = (false, [strC "abc"]) ∧
    directiveParseArgsL (strC "\"abc\\") = (false, [strC "abc\\"]) ∧
    directiveParseArgsL (strC "`xy") = (false, [strC "xy"]) ∧
    directiveParseArgsL [] = (true, []) := by decide

end GoAst

/-! ## `godoc.x` — doc helpers, notes, synopsis, predeclared names -/

namespace GoDoc

def godocStringsContains : List (List Nat) → List Nat → Bool
  | [], _ => false
  | x :: xs, v => if x = v then true else godocStringsContains xs v

theorem godocStringsContains_eq_true_iff (items : List (List Nat)) (v : List Nat) :
    godocStringsContains items v = true ↔ v ∈ items := by
  induction items with
  | nil => simp [godocStringsContains]
  | cons x xs ih =>
      by_cases h : x = v
      · subst h
        simp [godocStringsContains]
      · have hvx : ¬ v = x := fun h' => h h'.symm
        simp [godocStringsContains, h, hvx, ih]

theorem godocStringsContains_examples :
    godocStringsContains [strC "a", strC "b"] (strC "b") = true ∧
    godocStringsContains [strC "a"] (strC "b") = false ∧
    godocStringsContains [] (strC "a") = false := by decide

def godocLast? : List Nat → Option Nat
  | [] => none
  | c :: rest =>
      match rest with
      | [] => some c
      | _ :: _ => godocLast? rest

theorem godocLast?_append_single (mid : List Nat) (x : Nat) :
    godocLast? (mid ++ [x]) = some x := by
  induction mid with
  | nil => rfl
  | cons c rest ih =>
      cases rest with
      | nil => rfl
      | cons d ds =>
          simpa [godocLast?] using ih

def godocDropLast : List Nat → List Nat
  | [] => []
  | [_] => []
  | c :: rest => c :: godocDropLast rest

theorem godocDropLast_append_single (mid : List Nat) (x : Nat) :
    godocDropLast (mid ++ [x]) = mid := by
  induction mid with
  | nil => rfl
  | cons c rest ih =>
      cases rest with
      | nil => rfl
      | cons d ds =>
          simpa [godocDropLast] using ih

def godocUnquote (value : List Nat) : List Nat :=
  match value with
  | 34 :: rest =>
      match godocLast? rest with
      | some 34 => godocDropLast rest
      | _ => value
  | 96 :: rest =>
      match godocLast? rest with
      | some 96 => godocDropLast rest
      | _ => value
  | _ => value

theorem godocUnquote_double (mid : List Nat) :
    godocUnquote (34 :: (mid ++ [34])) = mid := by
  simp [godocUnquote, godocLast?_append_single, godocDropLast_append_single]

theorem godocUnquote_backtick (mid : List Nat) :
    godocUnquote (96 :: (mid ++ [96])) = mid := by
  simp [godocUnquote, godocLast?_append_single, godocDropLast_append_single]

theorem godocUnquote_examples :
    godocUnquote (strC "\"hi\"") = strC "hi" ∧
    godocUnquote (strC "`hi`") = strC "hi" ∧
    godocUnquote (strC "hi") = strC "hi" ∧
    godocUnquote [34] = [34] ∧
    godocUnquote [96] = [96] ∧
    godocUnquote [34, 97, 96] = [34, 97, 96] ∧
    godocUnquote [34, 34] = [] := by decide

def godocDropStar (l : List Nat) : List Nat :=
  if l.head? = some 42 then l.tail else l

def godocTakeUntilBracket : List Nat → List Nat
  | [] => []
  | c :: rest => if c = 91 then [] else c :: godocTakeUntilBracket rest

def godocBaseTypeName (recv : List Nat) : List Nat :=
  godocTakeUntilBracket (godocDropStar recv)

theorem godocDropStar_no_star (l : List Nat) (h : l.head? ≠ some 42) :
    godocDropStar l = l := by
  simp [godocDropStar, h]

theorem godocDropStar_star (rest : List Nat) :
    godocDropStar (42 :: rest) = rest := by
  simp [godocDropStar]

theorem godocTakeUntilBracket_noBracket (text : List Nat) (h : 91 ∉ text) :
    godocTakeUntilBracket text = text := by
  induction text with
  | nil => rfl
  | cons c rest ih =>
      have hc : c ≠ 91 := fun e => h (by simp [e])
      have hr : 91 ∉ rest := fun e => h (by simp [e])
      simp [godocTakeUntilBracket, hc, ih hr]

theorem godocBaseTypeName_plain (recv : List Nat)
    (hs : recv.head? ≠ some 42) (hb : 91 ∉ recv) :
    godocBaseTypeName recv = recv := by
  unfold godocBaseTypeName
  rw [godocDropStar_no_star recv hs]
  exact godocTakeUntilBracket_noBracket recv hb

theorem godocBaseTypeName_star_plain (rest : List Nat) (hb : 91 ∉ rest) :
    godocBaseTypeName (42 :: rest) = rest := by
  unfold godocBaseTypeName
  rw [godocDropStar_star rest]
  exact godocTakeUntilBracket_noBracket rest hb

theorem godocBaseTypeName_examples :
    godocBaseTypeName (strC "*T") = strC "T" ∧
    godocBaseTypeName (strC "T[int]") = strC "T" ∧
    godocBaseTypeName (strC "*T[int]") = strC "T" ∧
    godocBaseTypeName (strC "**T") = strC "*T" ∧
    godocBaseTypeName (strC "[]T") = [] ∧
    godocBaseTypeName [] = [] := by decide

def godocIllegalPrefixes : List (List Nat) :=
  [strC "copyright", strC "all rights", strC "author"]

theorem godocIllegalPrefixes_examples :
    godocIllegalPrefixes = [strC "copyright", strC "all rights", strC "author"] ∧
    godocIllegalPrefixes.length = 3 := by decide

def godocPredeclaredTypes : List (List Nat) :=
  [strC "any", strC "bool", strC "byte", strC "comparable", strC "complex64",
   strC "complex128", strC "error", strC "float32", strC "float64", strC "int",
   strC "int8", strC "int16", strC "int32", strC "int64", strC "rune",
   strC "string", strC "uint", strC "uint8", strC "uint16", strC "uint32",
   strC "uint64", strC "uintptr"]

def godocPredeclaredFuncs : List (List Nat) :=
  [strC "append", strC "cap", strC "clear", strC "close", strC "complex",
   strC "copy", strC "delete", strC "imag", strC "len", strC "make",
   strC "max", strC "min", strC "new", strC "panic", strC "print",
   strC "println", strC "real", strC "recover"]

def godocPredeclaredConsts : List (List Nat) :=
  [strC "false", strC "iota", strC "nil", strC "true"]

def godocIsPredeclared (s : List Nat) : Bool :=
  godocStringsContains godocPredeclaredTypes s ||
  godocStringsContains godocPredeclaredFuncs s ||
  godocStringsContains godocPredeclaredConsts s

theorem godocIsPredeclared_iff (s : List Nat) :
    godocIsPredeclared s = true ↔
      (s ∈ godocPredeclaredTypes ∨ s ∈ godocPredeclaredFuncs) ∨
      s ∈ godocPredeclaredConsts := by
  unfold godocIsPredeclared
  rw [Bool.or_eq_true, Bool.or_eq_true,
      godocStringsContains_eq_true_iff, godocStringsContains_eq_true_iff,
      godocStringsContains_eq_true_iff]

theorem godocPredeclared_counts :
    godocPredeclaredTypes.length = 22 ∧
    godocPredeclaredFuncs.length = 18 ∧
    godocPredeclaredConsts.length = 4 := by decide

theorem godocIsPredeclared_examples :
    godocIsPredeclared (strC "int") = true ∧
    godocIsPredeclared (strC "uintptr") = true ∧
    godocIsPredeclared (strC "append") = true ∧
    godocIsPredeclared (strC "recover") = true ∧
    godocIsPredeclared (strC "false") = true ∧
    godocIsPredeclared (strC "foo") = false ∧
    godocIsPredeclared [] = false := by decide

def godocTakeUpper : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: rest =>
      if 65 ≤ c ∧ c ≤ 90 then
        let r := godocTakeUpper rest
        (c :: r.1, r.2)
      else ([], c :: rest)

def godocUntilClose : List Nat → Option (List Nat × List Nat)
  | [] => none
  | c :: rest =>
      if c = 41 then some ([], rest)
      else
        match godocUntilClose rest with
        | none => none
        | some p => some (c :: p.1, p.2)

def godocNoteAtComment (text : List Nat) : Option (List Nat × List Nat × List Nat) :=
  match text with
  | 47 :: 47 :: rest =>
      let t := trimLeftAscii rest
      let mr := godocTakeUpper t
      if mr.1.length < 2 then none
      else
        match mr.2 with
        | 40 :: r2 =>
            match godocUntilClose r2 with
            | none => none
            | some up =>
                if up.1 = [] then none
                else
                  let body0 := trimLeftAscii up.2
                  let body := match body0 with
                    | 58 :: b => asciiTrim b
                    | _ => body0
                  some (mr.1, up.1, body)
        | _ => none
  | _ => none

theorem godocNoteAtComment_examples1 :
    godocNoteAtComment (strC "// BUG(123): something") =
      some (strC "BUG", strC "123", strC "something") ∧
    godocNoteAtComment (strC "//BUG(1): x") =
      some (strC "BUG", strC "1", strC "x") ∧
    godocNoteAtComment (strC "//   BUGS(9):   spaced  ") =
      some (strC "BUGS", strC "9", strC "spaced") ∧
    godocNoteAtComment (strC "// AB(12) body") =
      some (strC "AB", strC "12", strC "body") := by decide

theorem godocNoteAtComment_examples2 :
    godocNoteAtComment (strC "// AB(12):") =
      some (strC "AB", strC "12", []) ∧
    godocNoteAtComment (strC "/* BUG(1): x */") = none ∧
    godocNoteAtComment (strC "//A(1): x") = none ∧
    godocNoteAtComment (strC "//AB(): x") = none ∧
    godocNoteAtComment (strC "//AB") = none := by decide

theorem godocNoteAtComment_examples3 :
    godocNoteAtComment (strC "//AB(12") = none ∧
    godocNoteAtComment (strC "//ab(1): x") = none ∧
    godocNoteAtComment (strC "//B2(1): x") = none ∧
    godocNoteAtComment [] = none := by decide

def godocExported : List (List Nat) → Bool
  | [] => false
  | n :: ns => if GoAst.goastIsExported n then true else godocExported ns

theorem godocExported_eq_true_iff (names : List (List Nat)) :
    godocExported names = true ↔ ∃ n ∈ names, GoAst.goastIsExported n = true := by
  induction names with
  | nil => simp [godocExported]
  | cons n ns ih =>
      by_cases h : GoAst.goastIsExported n = true
      · simp [godocExported, h]
      · simp [godocExported, h, ih]

theorem godocExported_examples :
    godocExported [strC "foo", strC "Bar"] = true ∧
    godocExported [strC "foo"] = false ∧
    godocExported [] = false := by decide

def godocAttachMethod : List (List Nat × List (List Nat)) → List Nat → List Nat →
    List (List Nat × List (List Nat))
  | [], _, _ => []
  | (n, ms) :: ts, base, method =>
      if n = base then (n, ms ++ [method]) :: ts
      else (n, ms) :: godocAttachMethod ts base method

theorem godocAttachMethod_hit (n : List Nat) (ms : List (List Nat))
    (ts : List (List Nat × List (List Nat))) (method : List Nat) :
    godocAttachMethod ((n, ms) :: ts) n method = (n, ms ++ [method]) :: ts := by
  simp [godocAttachMethod]

theorem godocAttachMethod_length (types : List (List Nat × List (List Nat)))
    (base method : List Nat) :
    (godocAttachMethod types base method).length = types.length := by
  induction types with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨n, ms⟩
      unfold godocAttachMethod
      by_cases h : n = base <;> simp [h, ih]

theorem godocAttachMethod_notfound (types : List (List Nat × List (List Nat)))
    (base method : List Nat)
    (h : ∀ n ms, (n, ms) ∈ types → n ≠ base) :
    godocAttachMethod types base method = types := by
  induction types with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨n, ms⟩
      have hn : n ≠ base := h n ms (by simp)
      have hrest : ∀ n' ms', (n', ms') ∈ rest → n' ≠ base := by
        intro n' ms' hm
        exact h n' ms' (List.mem_cons_of_mem (n, ms) hm)
      simp [godocAttachMethod, hn, ih hrest]

theorem godocAttachMethod_examples :
    godocAttachMethod [(strC "a", []), (strC "b", [])] (strC "b") (strC "m") =
      [(strC "a", []), (strC "b", [strC "m"])] ∧
    godocAttachMethod [] (strC "b") (strC "m") = [] := by decide

def godocAsciiLowerByte (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def godocAsciiLower (l : List Nat) : List Nat := l.map godocAsciiLowerByte

def godocStartsWith : List Nat → List Nat → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => if a = b then godocStartsWith as bs else false

theorem godocStartsWith_nil_left (l : List Nat) : godocStartsWith [] l = true := rfl

theorem godocStartsWith_self : ∀ (l : List Nat), godocStartsWith l l = true
  | [] => rfl
  | a :: as => by simp [godocStartsWith, godocStartsWith_self as]

def godocHasIllegalPrefix (s : List Nat) : Bool :=
  godocIllegalPrefixes.any (fun p => godocStartsWith p (godocAsciiLower s))

def godocNormSpaceGo (prevSpace : Bool) : List Nat → List Nat
  | [] => []
  | c :: rest =>
      if c = 10 ∨ c = 13 ∨ c = 9 ∨ c = 32 then
        if prevSpace then godocNormSpaceGo true rest
        else 32 :: godocNormSpaceGo true rest
      else c :: godocNormSpaceGo false rest

def godocSynopsisCore (text : List Nat) : List Nat :=
  if godocHasIllegalPrefix text then []
  else asciiTrim (godocNormSpaceGo true text)

theorem godocSynopsisCore_examples :
    godocSynopsisCore (strC "copyright 2020") = [] ∧
    godocSynopsisCore (strC "All Rights Reserved") = [] ∧
    godocSynopsisCore (strC "author: me") = [] ∧
    godocSynopsisCore (strC "Copyrighted") = [] ∧
    godocSynopsisCore (strC "Hello   world\n\tfoo") = strC "Hello world foo" ∧
    godocSynopsisCore (strC "  spaced  ") = strC "spaced" ∧
    godocSynopsisCore [] = [] ∧
    godocSynopsisCore (strC "ok") = strC "ok" := by decide

end GoDoc

/-! ## `goexpvar.x` — JSON quoting, names, slots, map arithmetic, store ids -/

namespace GoExpvar

def goexpvarDigitChar (value : Nat) : Nat :=
  if value < 10 then 48 + value else 97 + value - 10

theorem goexpvarDigitChar_examples :
    goexpvarDigitChar 0 = 48 ∧
    goexpvarDigitChar 9 = 57 ∧
    goexpvarDigitChar 10 = 97 ∧
    goexpvarDigitChar 15 = 102 := by decide

theorem goexpvarDigitChar_lt10 (v : Nat) (h : v < 10) :
    goexpvarDigitChar v = 48 + v := by
  simp [goexpvarDigitChar, h]

theorem goexpvarDigitChar_ge10 (v : Nat) (h : 10 ≤ v) :
    goexpvarDigitChar v = 87 + v := by
  unfold goexpvarDigitChar
  rw [if_neg (by omega)]
  omega

def goexpvarQuoteByte (c : Nat) : List Nat :=
  if c = 34 then [92, 34]
  else if c = 92 then [92, 92]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else if c = 8 then [92, 98]
  else if c = 12 then [92, 102]
  else if c < 32 then
    [92, 117, 48, 48, goexpvarDigitChar (c / 16), goexpvarDigitChar (c % 16)]
  else [c]

def goexpvarQuoteGo (acc : List Nat) : List Nat → List Nat
  | [] => acc
  | c :: rest => goexpvarQuoteGo (acc ++ goexpvarQuoteByte c) rest

def goexpvarQuote (text : List Nat) : List Nat :=
  34 :: (goexpvarQuoteGo [] text ++ [34])

theorem goexpvarQuote_empty : goexpvarQuote [] = [34, 34] := rfl

theorem goexpvarQuoteByte_plain (c : Nat) (h32 : 32 ≤ c)
    (h34 : c ≠ 34) (h92 : c ≠ 92) :
    goexpvarQuoteByte c = [c] := by
  unfold goexpvarQuoteByte
  have h10 : c ≠ 10 := by omega
  have h13 : c ≠ 13 := by omega
  have h9 : c ≠ 9 := by omega
  have h8 : c ≠ 8 := by omega
  have h12 : c ≠ 12 := by omega
  have hc32 : ¬ c < 32 := by omega
  simp [h34, h92, h10, h13, h9, h8, h12, hc32]

theorem goexpvarQuote_head (text : List Nat) :
    (goexpvarQuote text).head? = some 34 := rfl

theorem goexpvarQuote_getLast (text : List Nat) :
    (goexpvarQuote text).getLast? = some 34 := by
  unfold goexpvarQuote
  rw [List.getLast?_cons_of_ne_nil (by simp)]
  simp [List.getLast?_append]

theorem goexpvarQuote_examples :
    goexpvarQuote (strC "abc") = strC "\"abc\"" ∧
    goexpvarQuote [97, 34, 98] = [34, 97, 92, 34, 98, 34] ∧
    goexpvarQuote [92] = [34, 92, 92, 34] ∧
    goexpvarQuote [10] = [34, 92, 110, 34] ∧
    goexpvarQuote [1] = [34, 92, 117, 48, 48, 48, 49, 34] ∧
    goexpvarQuote [31] = [34, 92, 117, 48, 48, 49, 102, 34] ∧
    goexpvarQuote [127] = [34, 127, 34] := by decide

def goexpvarValidByte (c : Nat) : Bool := decide (32 < c ∧ c ≠ 34 ∧ c ≠ 92)

def goexpvarAllValid : List Nat → Bool
  | [] => true
  | c :: rest => goexpvarValidByte c && goexpvarAllValid rest

def goexpvarValidName : List Nat → Bool
  | [] => false
  | c :: rest => goexpvarValidByte c && goexpvarAllValid rest

theorem goexpvarValidByte_iff (c : Nat) :
    goexpvarValidByte c = true ↔ 32 < c ∧ c ≠ 34 ∧ c ≠ 92 := by
  simp [goexpvarValidByte]

theorem goexpvarAllValid_iff (l : List Nat) :
    goexpvarAllValid l = true ↔
      ∀ c ∈ l, 32 < c ∧ c ≠ 34 ∧ c ≠ 92 := by
  induction l with
  | nil => simp [goexpvarAllValid]
  | cons c rest ih =>
      simp [goexpvarAllValid, goexpvarValidByte_iff, ih]

theorem goexpvarValidName_iff (l : List Nat) :
    goexpvarValidName l = true ↔
      l ≠ [] ∧ ∀ c ∈ l, 32 < c ∧ c ≠ 34 ∧ c ≠ 92 := by
  cases l with
  | nil => simp [goexpvarValidName]
  | cons c rest =>
      simp [goexpvarValidName, goexpvarValidByte_iff, goexpvarAllValid_iff]

theorem goexpvarValidName_examples :
    goexpvarValidName (strC "abc") = true ∧
    goexpvarValidName (strC "a~b") = true ∧
    goexpvarValidName [127] = true ∧
    goexpvarValidName [] = false ∧
    goexpvarValidName (strC "a b") = false ∧
    goexpvarValidName [97, 34] = false ∧
    goexpvarValidName [92] = false ∧
    goexpvarValidName [9] = false := by decide

def goexpvarSlot (mapId : Nat) (key : List Nat) : List Nat :=
  GoFmtx.fmtNatText mapId ++ (58 :: key)

theorem goexpvarSlot_examples :
    goexpvarSlot 1 (strC "x") = strC "1:x" ∧
    goexpvarSlot 42 [] = strC "42:" ∧
    goexpvarSlot 0 (strC "k") = strC "0:k" := by decide

theorem goexpvarSlot_length (mapId : Nat) (key : List Nat) :
    (goexpvarSlot mapId key).length =
      (GoFmtx.fmtNatText mapId).length + 1 + key.length := by
  simp [goexpvarSlot, List.length_append]
  omega

inductive ExpVal where
  | intV (n : Int)
  | strV (s : List Nat)
  | other (tag : Nat)
deriving DecidableEq

abbrev ExpMap := List Nat → Option ExpVal

def expMapSet (m : ExpMap) (key : List Nat) (v : ExpVal) : ExpMap :=
  fun k => if k = key then some v else m k

theorem expMapSet_get_same (m : ExpMap) (key : List Nat) (v : ExpVal) :
    expMapSet m key v key = some v := by
  simp [expMapSet]

theorem expMapSet_get_ne (m : ExpMap) (key other : List Nat) (v : ExpVal)
    (h : other ≠ key) :
    expMapSet m key v other = m other := by
  simp [expMapSet, h]

theorem expMapSet_idempotent (m : ExpMap) (key : List Nat) (v1 v2 : ExpVal) :
    expMapSet (expMapSet m key v1) key v2 = expMapSet m key v2 := by
  funext k
  by_cases h : k = key <;> simp [expMapSet, h]

def goexpvarMapAdd (m : ExpMap) (key : List Nat) (delta : Int) : ExpMap :=
  match m key with
  | none => expMapSet m key (ExpVal.intV delta)
  | some (ExpVal.intV n) => expMapSet m key (ExpVal.intV (n + delta))
  | some _ => m

theorem goexpvarMapAdd_absent (m : ExpMap) (key : List Nat) (delta : Int)
    (h : m key = none) :
    goexpvarMapAdd m key delta key = some (ExpVal.intV delta) ∧
    ∀ other, other ≠ key → goexpvarMapAdd m key delta other = m other := by
  unfold goexpvarMapAdd
  rw [h]
  constructor
  · simp [expMapSet]
  · intro other hne
    simp [expMapSet, hne]

theorem goexpvarMapAdd_int (m : ExpMap) (key : List Nat) (delta : Int) (n : Int)
    (h : m key = some (ExpVal.intV n)) :
    goexpvarMapAdd m key delta key = some (ExpVal.intV (n + delta)) ∧
    ∀ other, other ≠ key → goexpvarMapAdd m key delta other = m other := by
  unfold goexpvarMapAdd
  rw [h]
  constructor
  · simp [expMapSet]
  · intro other hne
    simp [expMapSet, hne]

theorem goexpvarMapAdd_nonint (m : ExpMap) (key : List Nat) (delta : Int) (v : ExpVal)
    (h : m key = some v) (hv : ∀ n, v ≠ ExpVal.intV n) :
    goexpvarMapAdd m key delta = m := by
  unfold goexpvarMapAdd
  rw [h]
  cases v with
  | intV n => exact absurd rfl (hv n)
  | strV s => rfl
  | other t => rfl

theorem goexpvarMapAdd_twice_absent (m : ExpMap) (key : List Nat) (d1 d2 : Int)
    (h : m key = none) :
    goexpvarMapAdd (goexpvarMapAdd m key d1) key d2 key =
      some (ExpVal.intV (d1 + d2)) := by
  have h1 := (goexpvarMapAdd_absent m key d1 h).1
  exact (goexpvarMapAdd_int (goexpvarMapAdd m key d1) key d2 d1 h1).1

theorem goexpvarMapAdd_preserves_other (m : ExpMap) (key other : List Nat) (delta : Int)
    (h : other ≠ key) :
    goexpvarMapAdd m key delta other = m other := by
  unfold goexpvarMapAdd
  cases hm : m key with
  | none => simp [expMapSet, hm, h]
  | some v =>
      cases v with
      | intV n => simp [expMapSet, hm, h]
      | strV s => simp [hm]
      | other t => simp [hm]

structure ExpStore where
  nextId : Nat
deriving DecidableEq

def goexpvarStoreAllocId (s : ExpStore) : Nat × ExpStore :=
  (s.nextId, { nextId := s.nextId + 1 })

theorem goexpvarStoreAllocId_returns (s : ExpStore) :
    (goexpvarStoreAllocId s).1 = s.nextId := rfl

theorem goexpvarStoreAllocId_advances (s : ExpStore) :
    (goexpvarStoreAllocId s).2.nextId = s.nextId + 1 := rfl

theorem goexpvarStoreAllocId_consecutive (s : ExpStore) :
    (goexpvarStoreAllocId (goexpvarStoreAllocId s).2).1 = s.nextId + 1 := rfl

end GoExpvar

/-! ## `gosym.x` — byte decoding, strings, symbol tables, varints -/

namespace GoSym

def gosymGetNat : List Nat → Nat → Nat
  | [], _ => 0
  | c :: _, 0 => c
  | _ :: rest, k + 1 => gosymGetNat rest k

def gosymU8 (data : List Nat) (offset : Int) : Nat :=
  if offset < 0 then 0
  else gosymGetNat data offset.toNat % 256

theorem gosymGetNat_oob (l : List Nat) (k : Nat) (h : l.length ≤ k) :
    gosymGetNat l k = 0 := by
  induction l generalizing k with
  | nil => cases k <;> rfl
  | cons c rest ih =>
      cases k with
      | zero => simp at h
      | succ k =>
          simp only [List.length_cons] at h
          simp [gosymGetNat]
          exact ih k (by omega)

theorem gosymU8_neg (data : List Nat) (offset : Int) (h : offset < 0) :
    gosymU8 data offset = 0 := by
  simp [gosymU8, h]

theorem gosymU8_oob (data : List Nat) (offset : Int) (h0 : 0 ≤ offset)
    (h : data.length ≤ offset.toNat) :
    gosymU8 data offset = 0 := by
  unfold gosymU8
  have hlt : ¬ offset < 0 := by omega
  simp [hlt, gosymGetNat_oob data offset.toNat h]

theorem gosymU8_lt_256 (data : List Nat) (offset : Int) :
    gosymU8 data offset < 256 := by
  unfold gosymU8
  by_cases h : offset < 0
  · simp [h]
  · simp [h, Nat.mod_lt]

theorem gosymU8_examples :
    gosymU8 [10, 20, 30] 0 = 10 ∧
    gosymU8 [10, 20, 30] 1 = 20 ∧
    gosymU8 [10, 20, 30] 2 = 30 ∧
    gosymU8 [10, 20, 30] 3 = 0 ∧
    gosymU8 [10, 20, 30] 10 = 0 ∧
    gosymU8 [10, 20, 30] (-1) = 0 := by decide

def gosymU32 (data : List Nat) (offset : Int) (little : Bool) : Nat :=
  let b0 := gosymU8 data offset
  let b1 := gosymU8 data (offset + 1)
  let b2 := gosymU8 data (offset + 2)
  let b3 := gosymU8 data (offset + 3)
  if little then b0 + b1 * 256 + b2 * 65536 + b3 * 16777216
  else b0 * 16777216 + b1 * 65536 + b2 * 256 + b3

def gosymU64 (data : List Nat) (offset : Int) (little : Bool) : Nat :=
  if little then
    gosymU32 data offset true + gosymU32 data (offset + 4) true * 4294967296
  else
    gosymU32 data offset false * 4294967296 + gosymU32 data (offset + 4) false

def gosymWord (data : List Nat) (offset : Int) (ptrSize : Nat) (little : Bool) : Nat :=
  if ptrSize = 4 then gosymU32 data offset little
  else gosymU64 data offset little

theorem gosymU32_empty (offset : Int) (little : Bool) :
    gosymU32 [] offset little = 0 := by
  unfold gosymU32
  cases little <;> simp [gosymU8, gosymGetNat]

theorem gosymU32_examples :
    gosymU32 [1, 2, 3, 4] 0 true = 67305985 ∧
    gosymU32 [1, 2, 3, 4] 0 false = 16909060 ∧
    gosymU32 [1, 2] 0 false = 16908288 ∧
    gosymU32 [1, 2] 0 true = 513 := by decide

theorem gosymU64_empty (offset : Int) (little : Bool) :
    gosymU64 [] offset little = 0 := by
  unfold gosymU64
  cases little <;> simp [gosymU32_empty]

theorem gosymU64_examples :
    gosymU64 [1, 0, 0, 0, 0, 0, 0, 0] 0 true = 1 ∧
    gosymU64 [0, 0, 0, 0, 0, 0, 0, 1] 0 true = 72057594037927936 ∧
    gosymU64 [1, 0, 0, 0, 0, 0, 0, 0] 0 false = 72057594037927936 ∧
    gosymU64 [0, 0, 0, 0, 0, 0, 0, 1] 0 false = 1 := by decide

theorem gosymWord_ptr4 (data : List Nat) (offset : Int) (little : Bool) :
    gosymWord data offset 4 little = gosymU32 data offset little := by
  simp [gosymWord]

theorem gosymWord_ptr8 (data : List Nat) (offset : Int) (little : Bool) :
    gosymWord data offset 8 little = gosymU64 data offset little := by
  simp [gosymWord]

theorem gosymWord_other_ptr (data : List Nat) (offset : Int) (ptrSize : Nat)
    (little : Bool) (h : ptrSize ≠ 4) :
    gosymWord data offset ptrSize little = gosymU64 data offset little := by
  simp [gosymWord, h]

def gosymCStringFrom : List Nat → List Nat
  | [] => []
  | c :: rest => if c = 0 then [] else c :: gosymCStringFrom rest

def gosymCString (data : List Nat) (offset : Int) : List Nat :=
  if offset < 0 then []
  else gosymCStringFrom (data.drop offset.toNat)

theorem gosymCStringFrom_no_zero (l : List Nat) (h : 0 ∉ l) :
    gosymCStringFrom l = l := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
      have hc : c ≠ 0 := fun e => h (by simp [e])
      have hr : 0 ∉ rest := fun e => h (by simp [e])
      simp [gosymCStringFrom, hc, ih hr]

theorem gosymCString_examples :
    gosymCString [97, 98, 0, 99] 0 = [97, 98] ∧
    gosymCString [97, 98, 0, 99] 1 = [98] ∧
    gosymCString [97, 98, 0, 99] 2 = [] ∧
    gosymCString [97, 98, 0, 99] 3 = [99] ∧
    gosymCString [97, 98, 0, 99] 10 = [] ∧
    gosymCString [97, 98, 0, 99] (-1) = [] ∧
    gosymCString [97, 110, 115] 0 = [97, 110, 115] ∧
    gosymCString [] 0 = [] := by decide

def gosymNameWithoutInstGo (depth : Int) (bad : Bool) :
    List Nat → List Nat × Int × Bool
  | [] => ([], depth, bad)
  | c :: rest =>
      if c = 91 then
        let r := gosymNameWithoutInstGo (depth + 1) bad rest
        (91 :: r.1, r.2.1, r.2.2)
      else if c = 93 then
        let d := depth - 1
        let bad' := bad || decide (d < 0)
        let r := gosymNameWithoutInstGo d bad' rest
        (93 :: r.1, r.2.1, r.2.2)
      else if 0 < depth then
        let r := gosymNameWithoutInstGo depth bad rest
        (95 :: r.1, r.2.1, r.2.2)
      else
        let r := gosymNameWithoutInstGo depth bad rest
        (c :: r.1, r.2.1, r.2.2)

def gosymNameWithoutInst (name : List Nat) : List Nat :=
  let r := gosymNameWithoutInstGo 0 false name
  if r.2.2 || decide (r.2.1 ≠ 0) then name else r.1

theorem gosymNameWithoutInstGo_length (name : List Nat) (depth : Int) (bad : Bool) :
    (gosymNameWithoutInstGo depth bad name).1.length = name.length := by
  induction name generalizing depth bad with
  | nil => rfl
  | cons c rest ih =>
      by_cases h1 : c = 91
      · simp [gosymNameWithoutInstGo, h1, ih]
      · by_cases h2 : c = 93
        · simp [gosymNameWithoutInstGo, h1, h2, ih]
        · by_cases h3 : 0 < depth
          · simp [gosymNameWithoutInstGo, h1, h2, h3, ih]
          · simp [gosymNameWithoutInstGo, h1, h2, h3, ih]

theorem gosymNameWithoutInst_length (name : List Nat) :
    (gosymNameWithoutInst name).length = name.length := by
  unfold gosymNameWithoutInst
  dsimp only
  split
  · rfl
  · exact gosymNameWithoutInstGo_length name 0 false

theorem gosymNameWithoutInst_examples :
    gosymNameWithoutInst (strC "T[int]") = strC "T[___]" ∧
    gosymNameWithoutInst (strC "pkg.T[go.shape.int]") =
      strC "pkg.T[____________]" ∧
    gosymNameWithoutInst (strC "a[b[c]d]e") = strC "a[_[_]_]e" ∧
    gosymNameWithoutInst (strC "[]") = strC "[]" ∧
    gosymNameWithoutInst (strC "plain") = strC "plain" ∧
    gosymNameWithoutInst (strC "[") = strC "[" ∧
    gosymNameWithoutInst (strC "]") = strC "]" ∧
    gosymNameWithoutInst (strC "a[b") = strC "a[b" ∧
    gosymNameWithoutInst (strC "a]b") = strC "a]b" ∧
    gosymNameWithoutInst (strC "a]b[c]") = strC "a]b[c]" ∧
    gosymNameWithoutInst (strC "][") = strC "][" ∧
    gosymNameWithoutInst [] = [] := by decide

def gosymSubstring (text : List Nat) (start endIdx : Nat) : List Nat :=
  let e := min endIdx text.length
  (text.drop start).take (e - start)

theorem gosymSubstring_full (text : List Nat) :
    gosymSubstring text 0 text.length = text := by
  simp [gosymSubstring, List.take_length]

theorem gosymSubstring_start_ge (text : List Nat) (start endIdx : Nat)
    (h : text.length ≤ start) :
    gosymSubstring text start endIdx = [] := by
  unfold gosymSubstring
  rw [drop_eq_nil_of_length_le text start h]
  simp

theorem gosymSubstring_le_start (text : List Nat) (start endIdx : Nat)
    (h : endIdx ≤ start) :
    gosymSubstring text start endIdx = [] := by
  unfold gosymSubstring
  dsimp only
  have he : min endIdx text.length ≤ start := by
    have := Nat.min_le_left endIdx text.length
    omega
  rw [Nat.sub_eq_zero_of_le he]
  simp

theorem gosymSubstring_prefix (text : List Nat) (endIdx : Nat)
    (h : endIdx ≤ text.length) :
    gosymSubstring text 0 endIdx = text.take endIdx := by
  unfold gosymSubstring
  rw [Nat.min_eq_left h]
  simp

theorem gosymSubstring_length_le (text : List Nat) (start endIdx : Nat) :
    (gosymSubstring text start endIdx).length ≤ endIdx - start := by
  unfold gosymSubstring
  rw [List.length_take]
  have h1 : min (min endIdx text.length - start) (text.drop start).length ≤
      min endIdx text.length - start := Nat.min_le_left _ _
  have h2 : min endIdx text.length - start ≤ endIdx - start :=
    Nat.sub_le_sub_right (Nat.min_le_left endIdx text.length) start
  omega

theorem gosymSubstring_examples :
    gosymSubstring (strC "hello") 1 4 = strC "ell" ∧
    gosymSubstring (strC "hello") 2 100 = strC "llo" ∧
    gosymSubstring (strC "hello") 3 2 = [] ∧
    gosymSubstring (strC "hello") 5 5 = [] ∧
    gosymSubstring (strC "hello") 0 0 = [] ∧
    gosymSubstring (strC "hello") 9 20 = [] ∧
    gosymSubstring [] 0 3 = [] := by decide

def gosymIndexOfAux (target : Nat) (base : Nat) : List Nat → Int
  | [] => -1
  | c :: rest =>
      if c = target then Int.ofNat base
      else gosymIndexOfAux target (base + 1) rest

def gosymIndexOf (text : List Nat) (target : Nat) (start : Nat) : Int :=
  gosymIndexOfAux target start (text.drop start)

theorem gosymIndexOfAux_mem (target base : Nat) (l : List Nat) :
    gosymIndexOfAux target base l ≠ -1 ↔ target ∈ l := by
  induction l generalizing base with
  | nil => simp [gosymIndexOfAux]
  | cons c rest ih =>
      unfold gosymIndexOfAux
      by_cases h : c = target
      · subst h
        simp
      · have ht : target ≠ c := fun e => h e.symm
        simp [h, ht, ih]

theorem gosymIndexOf_ne_neg_one_iff (text : List Nat) (target start : Nat) :
    gosymIndexOf text target start ≠ -1 ↔ target ∈ text.drop start := by
  unfold gosymIndexOf
  exact gosymIndexOfAux_mem target start (text.drop start)

theorem gosymIndexOf_examples :
    gosymIndexOf (strC "hello") 108 0 = 2 ∧
    gosymIndexOf (strC "hello") 108 3 = 3 ∧
    gosymIndexOf (strC "hello") 108 4 = -1 ∧
    gosymIndexOf (strC "hello") 122 0 = -1 ∧
    gosymIndexOf (strC "hello") 108 100 = -1 ∧
    gosymIndexOf [] 97 0 = -1 := by decide

def gosymLastIndexOfAux (target : Nat) (idx : Nat) : List Nat → Int
  | [] => -1
  | c :: rest =>
      let r := gosymLastIndexOfAux target (idx + 1) rest
      if r ≥ 0 then r
      else if c = target then Int.ofNat idx else -1

def gosymLastIndexOf (text : List Nat) (target : Nat) (before : Nat) : Int :=
  gosymLastIndexOfAux target 0 (text.take (min before text.length))

theorem gosymLastIndexOf_before_zero (text : List Nat) (target : Nat) :
    gosymLastIndexOf text target 0 = -1 := by
  unfold gosymLastIndexOf
  simp [gosymLastIndexOfAux]

theorem gosymLastIndexOf_examples :
    gosymLastIndexOf (strC "hello") 108 5 = 3 ∧
    gosymLastIndexOf (strC "hello") 108 3 = 2 ∧
    gosymLastIndexOf (strC "hello") 108 2 = -1 ∧
    gosymLastIndexOf (strC "hello") 108 100 = 3 ∧
    gosymLastIndexOf (strC "hello") 122 5 = -1 ∧
    gosymLastIndexOf [] 97 5 = -1 := by decide

def gosymSymBaseName (name : List Nat) : List Nat :=
  let clean := gosymNameWithoutInst name
  let dot := gosymLastIndexOf clean 46 clean.length
  if dot ≥ 0 then gosymSubstring name (dot.toNat + 1) name.length else name

def gosymStarts (pref text : List Nat) : Bool := GoDoc.godocStartsWith pref text

def gosymSymPackageName (name : List Nat) : List Nat :=
  let clean := gosymNameWithoutInst name
  if gosymStarts (strC "go:") clean then []
  else if gosymStarts (strC "type:") clean then []
  else
    let slash := gosymLastIndexOf clean 47 clean.length
    let start : Nat := if slash ≥ 0 then slash.toNat else 0
    let dot := gosymIndexOf clean 46 start
    if dot ≥ 0 then gosymSubstring name 0 dot.toNat else []

def gosymSymReceiverName (name : List Nat) : List Nat :=
  let clean := gosymNameWithoutInst name
  let slash := gosymLastIndexOf clean 47 clean.length
  let start : Nat := if slash ≥ 0 then slash.toNat else 0
  let first := gosymIndexOf clean 46 start
  let last := gosymLastIndexOf clean 46 clean.length
  if first < 0 ∨ last < 0 ∨ first = last then []
  else gosymSubstring name (first.toNat + 1) last.toNat

theorem gosymSymBaseName_examples :
    gosymSymBaseName (strC "pkg.Func") = strC "Func" ∧
    gosymSymBaseName (strC "main") = strC "main" ∧
    gosymSymBaseName (strC "pkg.(*T).M") = strC "M" ∧
    gosymSymBaseName (strC "T[int].M") = strC "M" ∧
    gosymSymBaseName (strC "pkg.T[go.shape.int].M") = strC "M" := by decide

theorem gosymSymPackageName_examples :
    gosymSymPackageName (strC "main.Foo") = strC "main" ∧
    gosymSymPackageName (strC "example.com/pkg.Foo") = strC "example.com/pkg" ∧
    gosymSymPackageName (strC "go:main.Foo") = [] ∧
    gosymSymPackageName (strC "type:int") = [] ∧
    gosymSymPackageName (strC "noDot") = [] ∧
    gosymSymPackageName (strC "pkg.T[int].M") = strC "pkg" := by decide

theorem gosymSymReceiverName_examples :
    gosymSymReceiverName (strC "pkg.(*T).M") = strC "(*T)" ∧
    gosymSymReceiverName (strC "pkg.T.M") = strC "T" ∧
    gosymSymReceiverName (strC "a/b.T.M") = strC "T" ∧
    gosymSymReceiverName (strC "main") = [] ∧
    gosymSymReceiverName (strC "pkg.Func") = [] ∧
    gosymSymReceiverName (strC "T[int].M") = [] := by decide

def gosymSymStatic (typeValue : Nat) : Bool := decide (97 ≤ typeValue)

theorem gosymSymStatic_iff (typeValue : Nat) :
    gosymSymStatic typeValue = true ↔ 97 ≤ typeValue := by
  simp [gosymSymStatic]

theorem gosymSymStatic_examples :
    gosymSymStatic 84 = false ∧
    gosymSymStatic 96 = false ∧
    gosymSymStatic 97 = true ∧
    gosymSymStatic 100 = true := by decide

structure SymRecord where
  value : Nat
  typeValue : Nat
  name : List Nat
deriving DecidableEq

def gosymSymOf (value typeValue : Nat) (name : List Nat) : SymRecord :=
  { value := value, typeValue := typeValue, name := name }

theorem gosymSymOf_fields (value typeValue : Nat) (name : List Nat) :
    (gosymSymOf value typeValue name).value = value ∧
    (gosymSymOf value typeValue name).typeValue = typeValue ∧
    (gosymSymOf value typeValue name).name = name := by
  simp [gosymSymOf]

theorem gosymSymOf_static_iff (value typeValue : Nat) (name : List Nat) :
    gosymSymStatic (gosymSymOf value typeValue name).typeValue = true ↔
      97 ≤ typeValue := by
  simp [gosymSymOf, gosymSymStatic_iff]

structure SymFunc where
  entry : Nat
  endPc : Nat
  name : List Nat
  frameSize : Nat
  typeValue : Nat
deriving DecidableEq

def gosymTablePcToFunc : List SymFunc → Nat → Option SymFunc
  | [], _ => none
  | f :: fs, pc =>
      if f.entry ≤ pc ∧ pc < f.endPc then some f else gosymTablePcToFunc fs pc

theorem gosymTablePcToFunc_nil (pc : Nat) :
    gosymTablePcToFunc [] pc = none := rfl

theorem gosymTablePcToFunc_head_hit (f : SymFunc) (fs : List SymFunc) (pc : Nat)
    (h : f.entry ≤ pc ∧ pc < f.endPc) :
    gosymTablePcToFunc (f :: fs) pc = some f := by
  simp [gosymTablePcToFunc, h]

theorem gosymTablePcToFunc_none_iff (fs : List SymFunc) (pc : Nat) :
    gosymTablePcToFunc fs pc = none ↔
      ∀ f ∈ fs, ¬ (f.entry ≤ pc ∧ pc < f.endPc) := by
  induction fs with
  | nil => simp [gosymTablePcToFunc]
  | cons g gs ih =>
      have hstep : gosymTablePcToFunc (g :: gs) pc =
          if g.entry ≤ pc ∧ pc < g.endPc then some g else gosymTablePcToFunc gs pc := rfl
      rw [hstep]
      by_cases h : g.entry ≤ pc ∧ pc < g.endPc
      · rw [if_pos h]
        constructor
        · intro hnone
          cases hnone
        · intro hall
          exact absurd h (hall g List.mem_cons_self)
      · rw [if_neg h]
        rw [ih]
        constructor
        · intro hgs f hf
          rcases List.mem_cons.mp hf with rfl | hmem
          · exact h
          · exact hgs f hmem
        · intro hall f hf
          exact hall f (List.mem_cons_of_mem g hf)

theorem gosymTablePcToFunc_sound (fs : List SymFunc) (pc : Nat) (f : SymFunc)
    (h : gosymTablePcToFunc fs pc = some f) :
    f ∈ fs ∧ f.entry ≤ pc ∧ pc < f.endPc := by
  induction fs with
  | nil => simp [gosymTablePcToFunc] at h
  | cons g gs ih =>
      unfold gosymTablePcToFunc at h
      by_cases hhit : g.entry ≤ pc ∧ pc < g.endPc
      · simp [hhit] at h
        subst h
        exact ⟨by simp, hhit⟩
      · simp [hhit] at h
        have hi := ih h
        exact ⟨List.mem_cons_of_mem g hi.1, hi.2.1, hi.2.2⟩

theorem gosymTablePcToFunc_examples :
    let f0 := SymFunc.mk 0 10 (strC "a") 16 84
    let f1 := SymFunc.mk 10 20 (strC "b") 32 84
    gosymTablePcToFunc [f0, f1] 0 = some f0 ∧
    gosymTablePcToFunc [f0, f1] 9 = some f0 ∧
    gosymTablePcToFunc [f0, f1] 10 = some f1 ∧
    gosymTablePcToFunc [f0, f1] 20 = none := by decide

def gosymTableLookupFunc : List SymFunc → List Nat → Option SymFunc
  | [], _ => none
  | f :: fs, name => if f.name = name then some f else gosymTableLookupFunc fs name

theorem gosymTableLookupFunc_none_iff (fs : List SymFunc) (name : List Nat) :
    gosymTableLookupFunc fs name = none ↔ ∀ f ∈ fs, f.name ≠ name := by
  induction fs with
  | nil => simp [gosymTableLookupFunc]
  | cons g gs ih =>
      unfold gosymTableLookupFunc
      by_cases h : g.name = name
      · simp [h]
      · have hn : name ≠ g.name := fun e => h e.symm
        simp [h, hn, ih]

theorem gosymTableLookupFunc_sound (fs : List SymFunc) (name : List Nat) (f : SymFunc)
    (h : gosymTableLookupFunc fs name = some f) :
    f ∈ fs ∧ f.name = name := by
  induction fs with
  | nil => simp [gosymTableLookupFunc] at h
  | cons g gs ih =>
      unfold gosymTableLookupFunc at h
      by_cases hhit : g.name = name
      · simp [hhit] at h
        subst h
        exact ⟨by simp, hhit⟩
      · simp [hhit] at h
        have hi := ih h
        exact ⟨List.mem_cons_of_mem g hi.1, hi.2⟩

theorem gosymTableLookupFunc_examples :
    let f0 := SymFunc.mk 0 10 (strC "a") 16 84
    let f1 := SymFunc.mk 10 20 (strC "b") 32 84
    gosymTableLookupFunc [f0, f1] (strC "b") = some f1 ∧
    gosymTableLookupFunc [f0, f1] (strC "c") = none := by decide

def gosymTableSymByAddr : List SymRecord → Nat → Option SymRecord
  | [], _ => none
  | s :: ss, addr => if s.value = addr then some s else gosymTableSymByAddr ss addr

theorem gosymTableSymByAddr_none_iff (ss : List SymRecord) (addr : Nat) :
    gosymTableSymByAddr ss addr = none ↔ ∀ s ∈ ss, s.value ≠ addr := by
  induction ss with
  | nil => simp [gosymTableSymByAddr]
  | cons g gs ih =>
      unfold gosymTableSymByAddr
      by_cases h : g.value = addr
      · simp [h]
      · have hn : addr ≠ g.value := fun e => h e.symm
        simp [h, hn, ih]

theorem gosymTableSymByAddr_examples :
    let s0 := gosymSymOf 10 84 (strC "a")
    let s1 := gosymSymOf 20 84 (strC "b")
    gosymTableSymByAddr [s0, s1] 10 = some s0 ∧
    gosymTableSymByAddr [s0, s1] 20 = some s1 ∧
    gosymTableSymByAddr [s0, s1] 15 = none := by decide

def gosymBestLe (best : Option SymRecord) (v : Nat) : Bool :=
  match best with
  | none => true
  | some b => decide (b.value ≤ v)

def gosymTableLookupSymAux (pc : Nat) : Option SymRecord → List SymRecord →
    Option SymRecord
  | best, [] => best
  | best, s :: ss =>
      if s.value ≤ pc ∧ gosymBestLe best s.value = true then
        gosymTableLookupSymAux pc (some s) ss
      else gosymTableLookupSymAux pc best ss

def gosymTableLookupSym (syms : List SymRecord) (pc : Nat) : Option SymRecord :=
  gosymTableLookupSymAux pc none syms

def gosymBestValid (pc : Nat) : Option SymRecord → Prop
  | none => True
  | some b => b.value ≤ pc

theorem gosymTableLookupSymAux_props (syms : List SymRecord) :
    ∀ (pc : Nat) (best : Option SymRecord) (s : SymRecord),
      gosymBestValid pc best →
      gosymTableLookupSymAux pc best syms = some s →
      (s ∈ syms ∨ best = some s) ∧ s.value ≤ pc := by
  induction syms with
  | nil =>
      intro pc best s hvalid h
      simp [gosymTableLookupSymAux] at h
      refine ⟨Or.inr h, ?_⟩
      rw [h] at hvalid
      exact hvalid
  | cons g gs ih =>
      intro pc best s hvalid h
      unfold gosymTableLookupSymAux at h
      by_cases hcond : g.value ≤ pc ∧ gosymBestLe best g.value = true
      · simp [hcond] at h
        have hvalid' : gosymBestValid pc (some g) := hcond.1
        have hp := ih pc (some g) s hvalid' h
        refine ⟨?_, hp.2⟩
        rcases hp.1 with hm | he
        · exact Or.inl (List.mem_cons_of_mem g hm)
        · have hgs : g = s := Option.some.inj he
          subst hgs
          exact Or.inl List.mem_cons_self
      · simp [hcond] at h
        have hp := ih pc best s hvalid h
        refine ⟨?_, hp.2⟩
        rcases hp.1 with hm | he
        · exact Or.inl (List.mem_cons_of_mem g hm)
        · exact Or.inr he

theorem gosymTableLookupSym_sound (syms : List SymRecord) (pc : Nat) (s : SymRecord)
    (h : gosymTableLookupSym syms pc = some s) :
    s ∈ syms ∧ s.value ≤ pc := by
  unfold gosymTableLookupSym at h
  have hp := gosymTableLookupSymAux_props syms pc none s trivial h
  refine ⟨?_, hp.2⟩
  rcases hp.1 with hm | he
  · exact hm
  · cases he

theorem gosymTableLookupSym_examples :
    let s0 := gosymSymOf 10 84 (strC "a")
    let s1 := gosymSymOf 20 84 (strC "b")
    let s2 := gosymSymOf 30 84 (strC "c")
    gosymTableLookupSym [s0, s1, s2] 15 = some s0 ∧
    gosymTableLookupSym [s0, s1, s2] 20 = some s1 ∧
    gosymTableLookupSym [s0, s1, s2] 100 = some s2 ∧
    gosymTableLookupSym [s0, s1, s2] 5 = none ∧
    gosymTableLookupSym [] 10 = none := by decide

def gosymReadVarintAux (value shift pos : Nat) : List Nat → Nat × Nat
  | [] => (value, pos)
  | b :: rest =>
      let b' := b % 256
      let v := value + (b' % 128) * 2 ^ shift
      let p := pos + 1
      if b' / 128 = 0 then (v, p)
      else gosymReadVarintAux v (shift + 7) p rest

def gosymReadVarint (data : List Nat) (pos : Nat) : Nat × Nat :=
  gosymReadVarintAux 0 0 pos (data.drop pos)

theorem gosymReadVarint_oob (data : List Nat) (pos : Nat)
    (h : data.length ≤ pos) :
    gosymReadVarint data pos = (0, pos) := by
  unfold gosymReadVarint
  rw [drop_eq_nil_of_length_le data pos h]
  rfl

theorem gosymReadVarint_examples :
    gosymReadVarint [] 0 = (0, 0) ∧
    gosymReadVarint [1] 0 = (1, 1) ∧
    gosymReadVarint [127] 0 = (127, 1) ∧
    gosymReadVarint [128, 1] 0 = (128, 2) ∧
    gosymReadVarint [129, 3] 0 = (385, 2) ∧
    gosymReadVarint [128] 0 = (0, 1) ∧
    gosymReadVarint [1, 2] 5 = (0, 5) := by decide

def gosymMagicVersion (le be : Nat) : Nat :=
  if le = 4294967291 then 12
  else if be = 4294967291 then 12
  else if le = 4294967290 then 116
  else if be = 4294967290 then 116
  else if le = 4294967280 then 118
  else if be = 4294967280 then 118
  else if le = 4294967281 then 120
  else if be = 4294967281 then 120
  else 0

theorem gosymMagicVersion_examples :
    gosymMagicVersion 4294967291 0 = 12 ∧
    gosymMagicVersion 0 4294967291 = 12 ∧
    gosymMagicVersion 0 4294967290 = 116 ∧
    gosymMagicVersion 4294967280 0 = 118 ∧
    gosymMagicVersion 0 4294967281 = 120 ∧
    gosymMagicVersion 4294967291 4294967290 = 12 ∧
    gosymMagicVersion 0 0 = 0 := by decide

end GoSym

/-! ## `gotypes.x` — type model, underlying/identity, comparability, assignability, sizes -/

namespace GoTypes

def gotypesIsBoolean : Nat := 1
def gotypesIsInteger : Nat := 2
def gotypesIsUnsigned : Nat := 4
def gotypesIsFloat : Nat := 8
def gotypesIsComplex : Nat := 16
def gotypesIsString : Nat := 32
def gotypesIsUntyped : Nat := 64
def gotypesIsOrdered : Nat := 42
def gotypesIsNumeric : Nat := 26
def gotypesIsConstType : Nat := 59

theorem gotypesInfoConstants :
    gotypesIsBoolean = 1 ∧ gotypesIsInteger = 2 ∧ gotypesIsUnsigned = 4 ∧
    gotypesIsFloat = 8 ∧ gotypesIsComplex = 16 ∧ gotypesIsString = 32 ∧
    gotypesIsUntyped = 64 ∧ gotypesIsOrdered = 42 ∧
    gotypesIsNumeric = 26 ∧ gotypesIsConstType = 59 ∧
    (gotypesIsBoolean ||| gotypesIsInteger ||| gotypesIsUnsigned |||
      gotypesIsFloat ||| gotypesIsComplex ||| gotypesIsString |||
      gotypesIsUntyped) = 127 := by decide

def gotypesBasicNames : List (List Nat) :=
  [strC "invalid", strC "bool", strC "int", strC "int8", strC "int16",
   strC "int32", strC "int64", strC "uint", strC "uint8", strC "uint16",
   strC "uint32", strC "uint64", strC "uintptr", strC "float32",
   strC "float64", strC "complex64", strC "complex128", strC "string",
   strC "unsafe.Pointer", strC "untyped bool", strC "untyped int",
   strC "untyped rune", strC "untyped float", strC "untyped complex",
   strC "untyped string", strC "untyped nil"]

def gotypesBasicInfos : List Nat :=
  [0, 1, 2, 2, 2, 2, 2, 6, 6, 6, 6, 6, 6, 8, 8, 16, 16, 32, 0,
   65, 66, 66, 72, 80, 96, 64]

def gotypesBasicName (kind : Nat) : List Nat :=
  match gotypesBasicNames[kind]? with
  | some s => s
  | none => []

def gotypesBasicInfo (kind : Nat) : Nat :=
  match gotypesBasicInfos[kind]? with
  | some n => n
  | none => 0

theorem gotypesBasicTables :
    gotypesBasicNames.length = 26 ∧ gotypesBasicInfos.length = 26 := by decide

theorem gotypesBasic_examples :
    gotypesBasicName 0 = strC "invalid" ∧
    gotypesBasicName 1 = strC "bool" ∧
    gotypesBasicName 17 = strC "string" ∧
    gotypesBasicName 18 = strC "unsafe.Pointer" ∧
    gotypesBasicName 25 = strC "untyped nil" ∧
    gotypesBasicName 26 = [] ∧
    gotypesBasicInfo 0 = 0 ∧
    gotypesBasicInfo 1 = 1 ∧
    gotypesBasicInfo 2 = 2 ∧
    gotypesBasicInfo 7 = 6 ∧
    gotypesBasicInfo 13 = 8 ∧
    gotypesBasicInfo 15 = 16 ∧
    gotypesBasicInfo 17 = 32 ∧
    gotypesBasicInfo 18 = 0 ∧
    gotypesBasicInfo 19 = 65 ∧
    gotypesBasicInfo 20 = 66 ∧
    gotypesBasicInfo 22 = 72 ∧
    gotypesBasicInfo 23 = 80 ∧
    gotypesBasicInfo 24 = 96 ∧
    gotypesBasicInfo 25 = 64 ∧
    gotypesBasicInfo 26 = 0 := by decide

inductive Ty where
  | basic (kind info : Nat)
  | array (len : Nat) (elem : Ty)
  | slice (elem : Ty)
  | struct (fields : List (List Nat × List Nat × Bool × Ty))
  | pointer (elem : Ty)
  | tuple (vars : List Ty)
  | signature (variadic : Bool) (params results : Ty)
  | interface (methods : List (List Nat × Ty))
  | mapT (key elem : Ty)
  | chan (dir : Nat) (elem : Ty)
  | named (name : List Nat) (underlying : Ty)
  | alias (rhs : Ty)
  | typeParam (index : Nat) (constraint : Ty)
  | union (terms : List (Bool × Ty))

def gotypesBasicTy (kind : Nat) : Ty := Ty.basic kind (gotypesBasicInfo kind)

abbrev GoTypesField := List Nat × List Nat × Bool × Ty

def gtFieldName (f : GoTypesField) : List Nat := f.1
def gtFieldTag (f : GoTypesField) : List Nat := f.2.1
def gtFieldEmbedded (f : GoTypesField) : Bool := f.2.2.1
def gtFieldTy (f : GoTypesField) : Ty := f.2.2.2

def gotypesUnderlying : Ty → Ty
  | Ty.named _ u => u
  | Ty.alias r => gotypesUnderlying r
  | Ty.typeParam _ c => c
  | t => t

theorem gotypesUnderlying_basic (k i : Nat) :
    gotypesUnderlying (Ty.basic k i) = Ty.basic k i := rfl

theorem gotypesUnderlying_named (n : List Nat) (u : Ty) :
    gotypesUnderlying (Ty.named n u) = u := rfl

theorem gotypesUnderlying_alias (r : Ty) :
    gotypesUnderlying (Ty.alias r) = gotypesUnderlying r := rfl

theorem gotypesUnderlying_typeParam (i : Nat) (c : Ty) :
    gotypesUnderlying (Ty.typeParam i c) = c := rfl

theorem gotypesUnderlying_alias_chain :
    gotypesUnderlying (Ty.alias (Ty.alias (Ty.basic 1 1))) = Ty.basic 1 1 := rfl

theorem gotypesUnderlying_named_not_recursive :
    gotypesUnderlying (Ty.named (strC "T") (Ty.alias (Ty.basic 1 1))) =
      Ty.alias (Ty.basic 1 1) := rfl

def gotypesUnalias : Ty → Ty
  | Ty.alias r => gotypesUnalias r
  | t => t

theorem gotypesUnalias_alias_chain :
    gotypesUnalias (Ty.alias (Ty.alias (Ty.basic 2 2))) = Ty.basic 2 2 := rfl

theorem gotypesUnalias_named (n : List Nat) (u : Ty) :
    gotypesUnalias (Ty.named n u) = Ty.named n u := rfl

theorem gotypesUnalias_idempotent : (t : Ty) →
    gotypesUnalias (gotypesUnalias t) = gotypesUnalias t
  | Ty.alias r => by simp [gotypesUnalias, gotypesUnalias_idempotent r]
  | Ty.basic _ _ => rfl
  | Ty.array _ _ => rfl
  | Ty.slice _ => rfl
  | Ty.struct _ => rfl
  | Ty.pointer _ => rfl
  | Ty.tuple _ => rfl
  | Ty.signature _ _ _ => rfl
  | Ty.interface _ => rfl
  | Ty.mapT _ _ => rfl
  | Ty.chan _ _ => rfl
  | Ty.named _ _ => rfl
  | Ty.typeParam _ _ => rfl
  | Ty.union _ => rfl

def gotypesJoinTypes (fmt : Ty → List Nat) (sep : List Nat) : List Ty → List Nat
  | [] => []
  | x :: rest =>
      fmt x ++ (match rest with
        | [] => []
        | _ => sep ++ gotypesJoinTypes fmt sep rest)

def gotypesFieldText (fmt : Ty → List Nat) (f : GoTypesField) : List Nat :=
  let name := gtFieldName f
  let tag := gtFieldTag f
  let ty := gtFieldTy f
  (if name = [] then [] else name ++ [32]) ++ fmt ty ++
  (if tag = [] then [] else [32] ++ tag)

def gotypesStructText (fmt : Ty → List Nat) (fields : List GoTypesField) : List Nat :=
  joinWith (strC "; ") (fields.map (gotypesFieldText fmt))

def gotypesInterfaceText (fmt : Ty → List Nat) (methods : List (List Nat × Ty)) : List Nat :=
  joinWith (strC "; ") (methods.map (fun m => m.1 ++ fmt m.2))

def gotypesUnionText (fmt : Ty → List Nat) (terms : List (Bool × Ty)) : List Nat :=
  joinWith (strC " | ") (terms.map (fun t =>
    (if t.1 then [126] else []) ++ fmt t.2))

def gotypesTupleVars : Ty → List Ty
  | Ty.tuple vs => vs
  | _ => []

def gotypesSignatureText (fmt : Ty → List Nat) (params results : Ty) : List Nat :=
  let pvs := gotypesTupleVars params
  let rvs := gotypesTupleVars results
  let base := strC "func(" ++ gotypesJoinTypes fmt (strC ", ") pvs ++ strC ")"
  match rvs with
  | [] => base
  | [r] => base ++ [32] ++ fmt r
  | _ :: _ :: _ => base ++ strC " (" ++ gotypesJoinTypes fmt (strC ", ") rvs ++ strC ")"

def gotypesTypeStringGo : Nat → Ty → List Nat
  | 0, _ => []
  | fuel + 1, t =>
      match t with
      | Ty.basic kind _ => gotypesBasicName kind
      | Ty.array len elem =>
          strC "[" ++ GoQuick.intRepr (Int.ofNat len) ++ [93] ++
            gotypesTypeStringGo fuel elem
      | Ty.slice elem => strC "[]" ++ gotypesTypeStringGo fuel elem
      | Ty.struct fields =>
          strC "struct{" ++ gotypesStructText (gotypesTypeStringGo fuel) fields ++ strC "}"
      | Ty.pointer elem => [42] ++ gotypesTypeStringGo fuel elem
      | Ty.tuple vars =>
          strC "(" ++ gotypesJoinTypes (gotypesTypeStringGo fuel) (strC ", ") vars ++ strC ")"
      | Ty.signature _ params results =>
          gotypesSignatureText (gotypesTypeStringGo fuel) params results
      | Ty.interface methods =>
          strC "interface{" ++ gotypesInterfaceText (gotypesTypeStringGo fuel) methods ++ strC "}"
      | Ty.mapT key elem =>
          strC "map[" ++ gotypesTypeStringGo fuel key ++ [93] ++ gotypesTypeStringGo fuel elem
      | Ty.chan dir elem =>
          let dirText :=
            if dir = 1 then strC "chan<- "
            else if dir = 2 then strC "<-chan "
            else strC "chan "
          dirText ++ gotypesTypeStringGo fuel elem
      | Ty.named name _ => if name = [] then strC "named" else name
      | Ty.alias rhs => gotypesTypeStringGo fuel rhs
      | Ty.typeParam _ _ => strC "typeparam"
      | Ty.union terms => gotypesUnionText (gotypesTypeStringGo fuel) terms

def gotypesTypeString (t : Ty) : List Nat := gotypesTypeStringGo 32 t

theorem gotypesTypeString_basic_examples :
    gotypesTypeString (gotypesBasicTy 2) = strC "int" ∧
    gotypesTypeString (gotypesBasicTy 17) = strC "string" ∧
    gotypesTypeString (gotypesBasicTy 18) = strC "unsafe.Pointer" ∧
    gotypesTypeString (gotypesBasicTy 25) = strC "untyped nil" := by decide

theorem gotypesTypeString_array_lengths :
    gotypesTypeString (Ty.array 5 (gotypesBasicTy 2)) = strC "[5]int" ∧
    gotypesTypeString (Ty.array 0 (gotypesBasicTy 2)) = strC "[0]int" ∧
    gotypesTypeString (Ty.array 12 (gotypesBasicTy 17)) = strC "[12]string" := by decide

theorem gotypesTypeString_compound_examples :
    gotypesTypeString (Ty.slice (gotypesBasicTy 2)) = strC "[]int" ∧
    gotypesTypeString (Ty.pointer (gotypesBasicTy 17)) = strC "*string" ∧
    gotypesTypeString (Ty.mapT (gotypesBasicTy 17) (gotypesBasicTy 2)) =
      strC "map[string]int" ∧
    gotypesTypeString (Ty.chan 0 (gotypesBasicTy 2)) = strC "chan int" ∧
    gotypesTypeString (Ty.chan 1 (gotypesBasicTy 2)) = strC "chan<- int" ∧
    gotypesTypeString (Ty.chan 2 (gotypesBasicTy 2)) = strC "<-chan int" ∧
    gotypesTypeString (Ty.named (strC "T") (gotypesBasicTy 2)) = strC "T" ∧
    gotypesTypeString (Ty.named [] (gotypesBasicTy 2)) = strC "named" ∧
    gotypesTypeString (Ty.alias (gotypesBasicTy 2)) = strC "int" ∧
    gotypesTypeString (Ty.typeParam 0 (gotypesBasicTy 2)) = strC "typeparam" ∧
    gotypesTypeString (Ty.union [(true, gotypesBasicTy 2), (false, gotypesBasicTy 17)]) =
      strC "~int | string" := by decide

theorem gotypesTypeString_struct_examples :
    gotypesTypeString (Ty.struct []) = strC "struct{}" ∧
    gotypesTypeString (Ty.struct [(strC "x", [], false, gotypesBasicTy 2)]) =
      strC "struct{x int}" ∧
    gotypesTypeString (Ty.struct [(strC "x", [], false, gotypesBasicTy 2),
      (strC "y", strC "json:\"y\"", false, gotypesBasicTy 17)]) =
      strC "struct{x int; y string json:\"y\"}" := by decide

theorem gotypesTypeString_tuple_signature_examples :
    gotypesTypeString (Ty.tuple [gotypesBasicTy 2, gotypesBasicTy 17]) =
      strC "(int, string)" ∧
    gotypesTypeString (Ty.signature false (Ty.tuple [gotypesBasicTy 2])
      (Ty.tuple [gotypesBasicTy 17])) = strC "func(int) string" ∧
    gotypesTypeString (Ty.signature false (Ty.tuple [gotypesBasicTy 2])
      (Ty.tuple [gotypesBasicTy 17, gotypesBasicTy 1])) =
      strC "func(int) (string, bool)" ∧
    gotypesTypeString (Ty.signature true (Ty.tuple [])
      (Ty.tuple [])) = strC "func()" ∧
    gotypesTypeString (Ty.interface []) = strC "interface{}" ∧
    gotypesTypeString (Ty.interface [(strC "M",
      Ty.signature false (Ty.tuple []) (Ty.tuple []))]) =
      strC "interface{Mfunc()}" := by decide

def gotypesListTyEqualWith (cmp : Ty → Ty → Bool) : List Ty → List Ty → Bool
  | [], [] => true
  | a :: as, b :: bs => cmp a b && gotypesListTyEqualWith cmp as bs
  | _, _ => false

def gotypesFieldsEqualWith (cmp : Ty → Ty → Bool) :
    List GoTypesField → List GoTypesField → Bool
  | [], [] => true
  | f :: fs, g :: gs =>
      decide (gtFieldName f = gtFieldName g) &&
      decide (gtFieldTag f = gtFieldTag g) &&
      decide (gtFieldEmbedded f = gtFieldEmbedded g) &&
      cmp (gtFieldTy f) (gtFieldTy g) &&
      gotypesFieldsEqualWith cmp fs gs
  | _, _ => false

def gotypesMethodsEqualWith (cmp : Ty → Ty → Bool) :
    List (List Nat × Ty) → List (List Nat × Ty) → Bool
  | [], [] => true
  | m1 :: r1, m2 :: r2 =>
      decide (m1.1 = m2.1) && cmp m1.2 m2.2 && gotypesMethodsEqualWith cmp r1 r2
  | _, _ => false

def gotypesTermsEqualWith (cmp : Ty → Ty → Bool) :
    List (Bool × Ty) → List (Bool × Ty) → Bool
  | [], [] => true
  | t1 :: r1, t2 :: r2 =>
      decide (t1.1 = t2.1) && cmp t1.2 t2.2 && gotypesTermsEqualWith cmp r1 r2
  | _, _ => false

def gotypesIdenticalGo : Nat → Ty → Ty → Bool
  | 0, _, _ => false
  | fuel + 1, a, b =>
      match a, b with
      | Ty.basic k1 _, Ty.basic k2 _ => decide (k1 = k2)
      | Ty.array l1 e1, Ty.array l2 e2 =>
          decide (l1 = l2) && gotypesIdenticalGo fuel e1 e2
      | Ty.slice e1, Ty.slice e2 => gotypesIdenticalGo fuel e1 e2
      | Ty.struct f1, Ty.struct f2 =>
          gotypesFieldsEqualWith (gotypesIdenticalGo fuel) f1 f2
      | Ty.pointer e1, Ty.pointer e2 => gotypesIdenticalGo fuel e1 e2
      | Ty.tuple v1, Ty.tuple v2 =>
          gotypesListTyEqualWith (gotypesIdenticalGo fuel) v1 v2
      | Ty.signature v1 p1 r1, Ty.signature v2 p2 r2 =>
          decide (v1 = v2) && gotypesIdenticalGo fuel p1 p2 &&
          gotypesIdenticalGo fuel r1 r2
      | Ty.interface m1, Ty.interface m2 =>
          gotypesMethodsEqualWith (gotypesIdenticalGo fuel) m1 m2
      | Ty.mapT k1 e1, Ty.mapT k2 e2 =>
          gotypesIdenticalGo fuel k1 k2 && gotypesIdenticalGo fuel e1 e2
      | Ty.chan d1 e1, Ty.chan d2 e2 =>
          decide (d1 = d2) && gotypesIdenticalGo fuel e1 e2
      | Ty.named id1 _, Ty.named id2 _ => decide (id1 = id2)
      | Ty.alias r1, Ty.alias r2 => gotypesIdenticalGo fuel r1 r2
      | Ty.typeParam _ _, Ty.typeParam _ _ => false
      | Ty.union t1, Ty.union t2 =>
          gotypesTermsEqualWith (gotypesIdenticalGo fuel) t1 t2
      | _, _ => false

def gotypesIdentical (a b : Ty) : Bool := gotypesIdenticalGo 32 a b

theorem gotypesIdentical_basic (k1 i1 k2 i2 : Nat) :
    gotypesIdentical (Ty.basic k1 i1) (Ty.basic k2 i2) = decide (k1 = k2) := by
  simp [gotypesIdentical, gotypesIdenticalGo]

theorem gotypesIdentical_named (id1 id2 : List Nat) (u1 u2 : Ty) :
    gotypesIdentical (Ty.named id1 u1) (Ty.named id2 u2) =
      decide (id1 = id2) := by
  simp [gotypesIdentical, gotypesIdenticalGo]

theorem gotypesIdentical_typeParam_false (i j : Nat) (c1 c2 : Ty) :
    gotypesIdentical (Ty.typeParam i c1) (Ty.typeParam j c2) = false := by
  simp [gotypesIdentical, gotypesIdenticalGo]

theorem gotypesIdentical_examples :
    gotypesIdentical (gotypesBasicTy 2) (gotypesBasicTy 2) = true ∧
    gotypesIdentical (gotypesBasicTy 2) (gotypesBasicTy 17) = false ∧
    gotypesIdentical (Ty.slice (gotypesBasicTy 2)) (Ty.slice (gotypesBasicTy 2)) = true ∧
    gotypesIdentical (Ty.slice (gotypesBasicTy 2)) (Ty.slice (gotypesBasicTy 17)) = false ∧
    gotypesIdentical (Ty.array 3 (gotypesBasicTy 2)) (Ty.array 3 (gotypesBasicTy 2)) = true ∧
    gotypesIdentical (Ty.array 3 (gotypesBasicTy 2)) (Ty.array 4 (gotypesBasicTy 2)) = false ∧
    gotypesIdentical (Ty.pointer (gotypesBasicTy 2)) (Ty.pointer (gotypesBasicTy 2)) = true ∧
    gotypesIdentical (Ty.named (strC "T") (gotypesBasicTy 2))
      (Ty.named (strC "T") (gotypesBasicTy 17)) = true ∧
    gotypesIdentical (Ty.named (strC "T") (gotypesBasicTy 2))
      (Ty.named (strC "U") (gotypesBasicTy 2)) = false ∧
    gotypesIdentical (Ty.alias (gotypesBasicTy 2)) (Ty.alias (gotypesBasicTy 2)) = true ∧
    gotypesIdentical (Ty.alias (gotypesBasicTy 2)) (Ty.alias (gotypesBasicTy 17)) = false ∧
    gotypesIdentical (Ty.typeParam 0 (gotypesBasicTy 2))
      (Ty.typeParam 0 (gotypesBasicTy 2)) = false := by decide

def gotypesFieldsComparableWith (cmp : Ty → Bool) : List GoTypesField → Bool
  | [] => true
  | f :: fs => cmp (gtFieldTy f) && gotypesFieldsComparableWith cmp fs

def gotypesComparableGo : Nat → Ty → Bool
  | 0, _ => false
  | fuel + 1, t =>
      match gotypesUnderlying t with
      | Ty.basic k info => decide (k ≠ 0 ∧ k ≠ 18 ∧ (info &&& 59) ≠ 0)
      | Ty.pointer _ => true
      | Ty.chan _ _ => true
      | Ty.array _ elem => gotypesComparableGo fuel elem
      | Ty.struct fields => gotypesFieldsComparableWith (gotypesComparableGo fuel) fields
      | Ty.interface _ => true
      | _ => false

def gotypesComparable (t : Ty) : Bool := gotypesComparableGo 32 t

theorem gotypesComparable_basic_examples :
    gotypesComparable (gotypesBasicTy 1) = true ∧
    gotypesComparable (gotypesBasicTy 2) = true ∧
    gotypesComparable (gotypesBasicTy 17) = true ∧
    gotypesComparable (gotypesBasicTy 0) = false ∧
    gotypesComparable (gotypesBasicTy 18) = false ∧
    gotypesComparable (gotypesBasicTy 25) = false ∧
    gotypesComparable (gotypesBasicTy 19) = true ∧
    gotypesComparable (gotypesBasicTy 20) = true := by decide

theorem gotypesComparable_compound_examples :
    gotypesComparable (Ty.pointer (Ty.slice (gotypesBasicTy 2))) = true ∧
    gotypesComparable (Ty.chan 0 (Ty.slice (gotypesBasicTy 2))) = true ∧
    gotypesComparable (Ty.interface []) = true ∧
    gotypesComparable (Ty.array 3 (gotypesBasicTy 2)) = true ∧
    gotypesComparable (Ty.array 3 (Ty.slice (gotypesBasicTy 2))) = false ∧
    gotypesComparable (Ty.struct []) = true ∧
    gotypesComparable (Ty.struct [(strC "x", [], false, gotypesBasicTy 2)]) = true ∧
    gotypesComparable (Ty.struct [(strC "x", [], false, Ty.slice (gotypesBasicTy 2))]) = false ∧
    gotypesComparable (Ty.slice (gotypesBasicTy 2)) = false ∧
    gotypesComparable (Ty.mapT (gotypesBasicTy 17) (gotypesBasicTy 2)) = false ∧
    gotypesComparable (Ty.named (strC "T") (gotypesBasicTy 2)) = true ∧
    gotypesComparable (Ty.alias (gotypesBasicTy 2)) = true ∧
    gotypesComparable (Ty.typeParam 0 (gotypesBasicTy 2)) = true := by decide

def gotypesUntypedAssign (iv iu : Nat) : Option Bool :=
  if (iv &&& 1) ≠ 0 then some (decide ((iu &&& 1) ≠ 0))
  else if (iv &&& 32) ≠ 0 then some (decide ((iu &&& 32) ≠ 0))
  else if (iv &&& 2) ≠ 0 then some (decide ((iu &&& 2) ≠ 0))
  else if (iv &&& 8) ≠ 0 then some (decide ((iu &&& 24) ≠ 0))
  else if (iv &&& 16) ≠ 0 then some (decide ((iu &&& 16) ≠ 0))
  else none

def gotypesIsNamedNode : Ty → Bool
  | Ty.named _ _ => true
  | _ => false

def gotypesAssignableFallback (v t uv ut : Ty) : Bool :=
  match uv, ut with
  | Ty.chan d1 e1, Ty.chan d2 e2 =>
      if decide (d1 = d2) && gotypesIdentical e1 e2 then true
      else decide (gotypesIsNamedNode v ∨ gotypesIsNamedNode t)
  | Ty.basic k1 _, Ty.basic k2 _ => decide (k1 = k2)
  | _, _ => false

def gotypesAssignableTo (v t : Ty) : Bool :=
  if gotypesIdentical v t then true
  else
    let uv := gotypesUnderlying v
    let ut := gotypesUnderlying t
    match v with
    | Ty.basic kv iv =>
        if kv = 25 then true
        else if (iv &&& 64) ≠ 0 then
          match ut with
          | Ty.basic _ iu =>
              match gotypesUntypedAssign iv iu with
              | some b => b
              | none => gotypesAssignableFallback v t uv ut
          | _ => gotypesAssignableFallback v t uv ut
        else gotypesAssignableFallback v t uv ut
    | _ => gotypesAssignableFallback v t uv ut

theorem gotypesAssignableTo_nil (t : Ty) :
    gotypesAssignableTo (gotypesBasicTy 25) t = true := by
  unfold gotypesAssignableTo
  by_cases h : gotypesIdentical (gotypesBasicTy 25) t = true
  · simp [h]
  · simp [h, gotypesBasicTy, gotypesBasicInfo]

theorem gotypesAssignableTo_identical (v t : Ty)
    (h : gotypesIdentical v t = true) :
    gotypesAssignableTo v t = true := by
  simp [gotypesAssignableTo, h]

theorem gotypesAssignableTo_examples :
    gotypesAssignableTo (gotypesBasicTy 25) (gotypesBasicTy 2) = true ∧
    gotypesAssignableTo (gotypesBasicTy 19) (gotypesBasicTy 1) = true ∧
    gotypesAssignableTo (gotypesBasicTy 19) (gotypesBasicTy 2) = false ∧
    gotypesAssignableTo (gotypesBasicTy 20) (gotypesBasicTy 2) = true ∧
    gotypesAssignableTo (gotypesBasicTy 20) (gotypesBasicTy 13) = false ∧
    gotypesAssignableTo (gotypesBasicTy 22) (gotypesBasicTy 13) = true ∧
    gotypesAssignableTo (gotypesBasicTy 22) (gotypesBasicTy 14) = true ∧
    gotypesAssignableTo (gotypesBasicTy 22) (gotypesBasicTy 15) = true ∧
    gotypesAssignableTo (gotypesBasicTy 22) (gotypesBasicTy 2) = false ∧
    gotypesAssignableTo (gotypesBasicTy 24) (gotypesBasicTy 17) = true ∧
    gotypesAssignableTo (gotypesBasicTy 24) (gotypesBasicTy 2) = false ∧
    gotypesAssignableTo (gotypesBasicTy 17) (gotypesBasicTy 2) = false ∧
    gotypesAssignableTo (gotypesBasicTy 2) (gotypesBasicTy 17) = false ∧
    gotypesAssignableTo (Ty.named (strC "T") (gotypesBasicTy 2)) (gotypesBasicTy 2) = true ∧
    gotypesAssignableTo (gotypesBasicTy 2) (Ty.named (strC "T") (gotypesBasicTy 2)) = true ∧
    gotypesAssignableTo (Ty.slice (gotypesBasicTy 2)) (Ty.slice (gotypesBasicTy 2)) = true ∧
    gotypesAssignableTo (Ty.slice (gotypesBasicTy 2)) (Ty.slice (gotypesBasicTy 17)) = false ∧
    gotypesAssignableTo (Ty.chan 1 (gotypesBasicTy 2)) (Ty.chan 1 (gotypesBasicTy 2)) = true ∧
    gotypesAssignableTo (Ty.chan 1 (gotypesBasicTy 2)) (Ty.chan 2 (gotypesBasicTy 2)) = false ∧
    gotypesAssignableTo (Ty.named (strC "C") (Ty.chan 1 (gotypesBasicTy 2)))
      (Ty.chan 2 (gotypesBasicTy 2)) = true := by decide

def gotypesConvertibleTo (v t : Ty) : Bool :=
  if gotypesAssignableTo v t then true
  else
    let uv := gotypesUnderlying v
    let ut := gotypesUnderlying t
    match uv, ut with
    | Ty.basic _ iv, Ty.basic _ iu =>
        if (iv &&& 59) ≠ 0 then true
        else if (iv &&& 2) ≠ 0 ∧ (iu &&& 32) ≠ 0 then true
        else false
    | Ty.slice e1, Ty.slice e2 => gotypesIdentical e1 e2
    | Ty.basic _ iv, Ty.slice e2 =>
        if (iv &&& 32) ≠ 0 then
          match e2 with
          | Ty.basic 8 _ => true
          | _ => false
        else false
    | _, _ => false

theorem gotypesConvertibleTo_of_assignable (v t : Ty)
    (h : gotypesAssignableTo v t = true) :
    gotypesConvertibleTo v t = true := by
  simp [gotypesConvertibleTo, h]

theorem gotypesConvertibleTo_examples :
    gotypesConvertibleTo (gotypesBasicTy 1) (gotypesBasicTy 2) = true ∧
    gotypesConvertibleTo (gotypesBasicTy 2) (gotypesBasicTy 1) = true ∧
    gotypesConvertibleTo (gotypesBasicTy 2) (gotypesBasicTy 17) = true ∧
    gotypesConvertibleTo (gotypesBasicTy 17) (gotypesBasicTy 2) = true ∧
    gotypesConvertibleTo (gotypesBasicTy 17) (Ty.slice (gotypesBasicTy 8)) = true ∧
    gotypesConvertibleTo (gotypesBasicTy 17) (Ty.slice (gotypesBasicTy 2)) = false ∧
    gotypesConvertibleTo (Ty.slice (gotypesBasicTy 2)) (Ty.slice (gotypesBasicTy 2)) = true ∧
    gotypesConvertibleTo (Ty.slice (gotypesBasicTy 2)) (Ty.slice (gotypesBasicTy 17)) = false ∧
    gotypesConvertibleTo (gotypesBasicTy 2) (Ty.slice (gotypesBasicTy 8)) = false ∧
    gotypesConvertibleTo (gotypesBasicTy 25) (Ty.slice (gotypesBasicTy 2)) = true ∧
    gotypesConvertibleTo (Ty.alias (gotypesBasicTy 2)) (gotypesBasicTy 1) = true ∧
    gotypesConvertibleTo (Ty.named (strC "S") (gotypesBasicTy 17))
      (Ty.slice (gotypesBasicTy 8)) = true := by decide

def gotypesMethodLookup : List (List Nat × Ty) → List Nat → Option Ty
  | [], _ => none
  | (n, t) :: rest, name => if n = name then some t else gotypesMethodLookup rest name

theorem gotypesMethodLookup_nil (name : List Nat) :
    gotypesMethodLookup [] name = none := rfl

theorem gotypesMethodLookup_cons_same (n : List Nat) (t : Ty)
    (rest : List (List Nat × Ty)) :
    gotypesMethodLookup ((n, t) :: rest) n = some t := by
  simp [gotypesMethodLookup]

theorem gotypesMethodLookup_none_iff (methods : List (List Nat × Ty)) (name : List Nat) :
    gotypesMethodLookup methods name = none ↔
      ∀ m ∈ methods, m.1 ≠ name := by
  induction methods with
  | nil => simp [gotypesMethodLookup]
  | cons p rest ih =>
      rcases p with ⟨n, t⟩
      unfold gotypesMethodLookup
      by_cases h : n = name
      · simp [h]
      · have hn : name ≠ n := fun e => h e.symm
        simp [h, hn, ih]

def gotypesMethodSatisfies (available : List (List Nat × Ty)) (m : List Nat × Ty) : Bool :=
  match gotypesMethodLookup available m.1 with
  | some mt => gotypesIdentical mt m.2
  | none => false

def gotypesMethodsAll (available : List (List Nat × Ty)) :
    List (List Nat × Ty) → Bool
  | [] => true
  | m :: ms => gotypesMethodSatisfies available m && gotypesMethodsAll available ms

def gotypesImplementsMethods (available : List (List Nat × Ty)) (iface : Ty) : Bool :=
  match gotypesUnderlying iface with
  | Ty.interface ms => gotypesMethodsAll available ms
  | _ => false

theorem gotypesImplementsMethods_empty (available : List (List Nat × Ty)) :
    gotypesImplementsMethods available (Ty.interface []) = true := by
  simp [gotypesImplementsMethods, gotypesUnderlying, gotypesMethodsAll]

theorem gotypesImplementsMethods_noninterface (available : List (List Nat × Ty)) (t : Ty)
    (h : ∀ ms, gotypesUnderlying t ≠ Ty.interface ms) :
    gotypesImplementsMethods available t = false := by
  unfold gotypesImplementsMethods
  cases hu : gotypesUnderlying t with
  | interface ms => exact absurd hu (h ms)
  | basic _ _ => rfl
  | array _ _ => rfl
  | slice _ => rfl
  | struct _ => rfl
  | pointer _ => rfl
  | tuple _ => rfl
  | signature _ _ _ => rfl
  | mapT _ _ => rfl
  | chan _ _ => rfl
  | named _ _ => rfl
  | alias _ => rfl
  | typeParam _ _ => rfl
  | union _ => rfl

theorem gotypesImplementsMethods_examples :
    let sig := Ty.signature false (Ty.tuple []) (Ty.tuple [])
    let available := [(strC "M", sig)]
    gotypesImplementsMethods available (Ty.interface [(strC "M", sig)]) = true ∧
    gotypesImplementsMethods available (Ty.interface []) = true ∧
    gotypesImplementsMethods available
      (Ty.interface [(strC "M", Ty.signature true (Ty.tuple []) (Ty.tuple []))]) = false ∧
    gotypesImplementsMethods available (Ty.interface [(strC "N", sig)]) = false ∧
    gotypesImplementsMethods available (gotypesBasicTy 2) = false := by decide

structure Sizes where
  word : Nat
  maxAlign : Nat
deriving DecidableEq

def gotypesSizesFor (arch : List Nat) : Sizes :=
  if arch = strC "386" ∨ arch = strC "arm" then { word := 4, maxAlign := 4 }
  else { word := 8, maxAlign := 8 }

theorem gotypesSizesFor_examples :
    gotypesSizesFor (strC "386") = { word := 4, maxAlign := 4 } ∧
    gotypesSizesFor (strC "arm") = { word := 4, maxAlign := 4 } ∧
    gotypesSizesFor (strC "wasm") = { word := 8, maxAlign := 8 } ∧
    gotypesSizesFor (strC "amd64") = { word := 8, maxAlign := 8 } := by decide

def gotypesAlignUp (offset align : Nat) : Nat :=
  if align ≤ 1 ∨ offset = 0 then offset
  else if offset % align = 0 then offset
  else offset + (align - offset % align)

theorem gotypesAlignUp_ge (offset align : Nat) : offset ≤ gotypesAlignUp offset align := by
  unfold gotypesAlignUp
  by_cases h : align ≤ 1 ∨ offset = 0
  · simp [h]
  · rw [if_neg h]
    by_cases h2 : offset % align = 0
    · simp [h2]
    · simp [h2]

theorem gotypesAlignUp_examples :
    gotypesAlignUp 6 4 = 8 ∧ gotypesAlignUp 8 4 = 8 ∧
    gotypesAlignUp 5 1 = 5 ∧ gotypesAlignUp 5 0 = 5 ∧
    gotypesAlignUp 0 8 = 0 := by decide

theorem gotypesAlignUp_of_align_le_one (offset align : Nat) (h : align ≤ 1) :
    gotypesAlignUp offset align = offset := by
  unfold gotypesAlignUp
  simp [h]

theorem gotypesAlignUp_zero (align : Nat) : gotypesAlignUp 0 align = 0 := by
  unfold gotypesAlignUp
  simp

theorem gotypesAlignUp_aligned (offset align : Nat) (h : 1 < align) :
    gotypesAlignUp offset align % align = 0 := by
  unfold gotypesAlignUp
  by_cases h0 : offset = 0
  · simp [h0]
  · have hle : ¬ align ≤ 1 := by omega
    have hcond : ¬ (align ≤ 1 ∨ offset = 0) := by
      intro hc; rcases hc with hc | hc; exact hle hc; exact h0 hc
    rw [if_neg hcond]
    by_cases hrem : offset % align = 0
    · simp [hrem]
    · rw [if_neg hrem]
      have hlt : offset % align < align := Nat.mod_lt offset (by omega)
      have hpos : 0 < offset % align := Nat.pos_of_ne_zero hrem
      have hle2 : align - offset % align < align := by omega
      rw [Nat.add_mod, Nat.mod_eq_of_lt hle2]
      have hsum : offset % align + (align - offset % align) = align := by omega
      rw [hsum]
      simp

theorem gotypesAlignUp_idempotent (offset align : Nat) :
    gotypesAlignUp (gotypesAlignUp offset align) align =
      gotypesAlignUp offset align := by
  by_cases hle : align ≤ 1
  · rw [gotypesAlignUp_of_align_le_one offset align hle,
      gotypesAlignUp_of_align_le_one offset align hle]
  · have hgt : 1 < align := by omega
    by_cases h0 : offset = 0
    · rw [h0, gotypesAlignUp_zero, gotypesAlignUp_zero]
    · have hcond : ¬ (align ≤ 1 ∨ offset = 0) := by
        intro hc; rcases hc with hc | hc; omega; exact h0 hc
      by_cases hrem : offset % align = 0
      · have hself : gotypesAlignUp offset align = offset := by
          unfold gotypesAlignUp
          rw [if_neg hcond, if_pos hrem]
        rw [hself, hself]
      · have hval : gotypesAlignUp offset align =
            offset + (align - offset % align) := by
          unfold gotypesAlignUp
          rw [if_neg hcond, if_neg hrem]
        rw [hval]
        have hal : (offset + (align - offset % align)) % align = 0 := by
          have h1 := gotypesAlignUp_aligned offset align hgt
          rwa [hval] at h1
        have hcond2 : ¬ (align ≤ 1 ∨
            offset + (align - offset % align) = 0) := by
          intro hc
          rcases hc with hc | hc
          · omega
          · have hlt : offset % align < align := Nat.mod_lt offset (by omega)
            have hpos : 0 < offset % align := Nat.pos_of_ne_zero hrem
            omega
        rw [show gotypesAlignUp (offset + (align - offset % align)) align =
            offset + (align - offset % align) from by
          unfold gotypesAlignUp
          rw [if_neg hcond2, if_pos hal]]

theorem gotypesAlignUp_lt_add (offset align : Nat) (h : 1 < align) :
    gotypesAlignUp offset align < offset + align := by
  unfold gotypesAlignUp
  by_cases h0 : offset = 0
  · simp [h0]; omega
  · have hcond : ¬ (align ≤ 1 ∨ offset = 0) := by
      intro hc; rcases hc with hc | hc; omega; exact h0 hc
    rw [if_neg hcond]
    by_cases hrem : offset % align = 0
    · simp [hrem]; omega
    · rw [if_neg hrem]
      have hlt : offset % align < align := Nat.mod_lt offset (by omega)
      have hpos : 0 < offset % align := Nat.pos_of_ne_zero hrem
      omega

theorem gotypesAlignUp_eq_self_iff (offset align : Nat) (h : 1 < align) :
    gotypesAlignUp offset align = offset ↔ offset % align = 0 := by
  constructor
  · intro heq
    have hal := gotypesAlignUp_aligned offset align h
    rw [heq] at hal
    exact hal
  · intro hrem
    unfold gotypesAlignUp
    by_cases h0 : offset = 0
    · simp [h0]
    · have hle : ¬ align ≤ 1 := by omega
      simp [hle, h0, hrem]

theorem gotypesAlignUp_multiple (k align : Nat) (h : 1 < align) :
    gotypesAlignUp (k * align) align = k * align := by
  by_cases hk : k = 0
  · subst hk
    simp [gotypesAlignUp_zero]
  · have hkpos : 0 < k := by omega
    have hmulpos : 0 < k * align := Nat.mul_pos hkpos (by omega)
    unfold gotypesAlignUp
    have hcond : ¬ (align ≤ 1 ∨ k * align = 0) := by
      intro hc
      rcases hc with hc | hc
      · omega
      · omega
    have hmod : (k * align) % align = 0 :=
      Nat.mod_eq_zero_of_dvd (Nat.dvd_mul_left align k)
    simp [hcond, hmod]

theorem gotypesAlignUp_padding_pos (offset align : Nat) (h : 1 < align)
    (hrem : offset % align ≠ 0) :
    0 < align - offset % align := by
  have hlt : offset % align < align := Nat.mod_lt offset (by omega)
  omega

theorem gotypesAlignUp_padding_lt (offset align : Nat) (h : 1 < align)
    (hrem : offset % align ≠ 0) :
    align - offset % align < align := by
  have hpos : 0 < offset % align := Nat.pos_of_ne_zero hrem
  omega

theorem gotypesAlignUp_eq_add_padding (offset align : Nat) (h : 1 < align)
    (h0 : offset ≠ 0) (hrem : offset % align ≠ 0) :
    gotypesAlignUp offset align = offset + (align - offset % align) := by
  unfold gotypesAlignUp
  have hcond : ¬ (align ≤ 1 ∨ offset = 0) := by
    intro hc
    rcases hc with hc | hc
    · omega
    · exact h0 hc
  simp [hcond, hrem]

theorem gotypesAlignUp_add_padding_ge (offset align : Nat) (h : 1 < align) :
    offset + (align - offset % align) ≥ gotypesAlignUp offset align := by
  unfold gotypesAlignUp
  by_cases h0 : offset = 0
  · simp [h0]
  · have hcond : ¬ (align ≤ 1 ∨ offset = 0) := by
      intro hc
      rcases hc with hc | hc
      · omega
      · exact h0 hc
    rw [if_neg hcond]
    by_cases hrem : offset % align = 0
    · rw [if_pos hrem]
      omega
    · rw [if_neg hrem]
      exact Nat.le_refl _

def gotypesBasicAlign (sz : Sizes) (kind : Nat) : Nat :=
  if kind = 1 ∨ kind = 3 ∨ kind = 8 then 1
  else if kind = 4 ∨ kind = 9 then 2
  else if kind = 5 ∨ kind = 10 ∨ kind = 13 then 4
  else sz.word

def gotypesAlignFieldsWith (alignOf : Ty → Nat) : List GoTypesField → Nat
  | [] => 1
  | f :: fs => max (alignOf (gtFieldTy f)) (gotypesAlignFieldsWith alignOf fs)

def gotypesAlignofGo : Nat → Sizes → Ty → Nat
  | 0, _, _ => 1
  | fuel + 1, sz, t =>
      match t with
      | Ty.basic kind _ => gotypesBasicAlign sz kind
      | Ty.array _ elem => gotypesAlignofGo fuel sz elem
      | Ty.struct fields => gotypesAlignFieldsWith (gotypesAlignofGo fuel sz) fields
      | Ty.slice _ => sz.word
      | Ty.pointer _ => sz.word
      | Ty.tuple _ => sz.word
      | Ty.signature _ _ _ => sz.word
      | Ty.interface _ => sz.word
      | Ty.mapT _ _ => sz.word
      | Ty.chan _ _ => sz.word
      | Ty.named _ _ => sz.word
      | Ty.alias _ => sz.word
      | Ty.typeParam _ _ => sz.word
      | Ty.union _ => sz.word

def gotypesClampAlign (sz : Sizes) (a : Nat) : Nat :=
  let b := if a < 1 then 1 else a
  if sz.maxAlign < b then sz.maxAlign else b

def gotypesAlignof (sz : Sizes) (t : Ty) : Nat :=
  gotypesClampAlign sz (gotypesAlignofGo 32 sz t)

def gotypesFieldAlign (sz : Sizes) (fuel : Nat) (t : Ty) : Nat :=
  gotypesClampAlign sz (gotypesAlignofGo fuel sz t)

def gotypesStructLayout (sizeOf : Ty → Nat) (alignOf : Ty → Nat) :
    Nat → List GoTypesField → List Nat × Nat
  | offset, [] => ([], offset)
  | offset, f :: fs =>
      let o := gotypesAlignUp offset (alignOf (gtFieldTy f))
      let rest := gotypesStructLayout sizeOf alignOf (o + sizeOf (gtFieldTy f)) fs
      (o :: rest.1, rest.2)

def gotypesSizeofGo : Nat → Sizes → Ty → Nat
  | 0, sz, _ => sz.word
  | fuel + 1, sz, t =>
      match t with
      | Ty.basic kind _ =>
          if kind = 1 then 1
          else if kind = 3 ∨ kind = 8 then 1
          else if kind = 4 ∨ kind = 9 then 2
          else if kind = 5 ∨ kind = 10 ∨ kind = 13 then 4
          else if kind = 6 ∨ kind = 11 ∨ kind = 14 ∨ kind = 15 then 8
          else if kind = 16 then 16
          else if kind = 17 then 2 * sz.word
          else sz.word
      | Ty.array len elem => len * gotypesSizeofGo fuel sz elem
      | Ty.slice _ => sz.word
      | Ty.struct fields =>
          let layout := gotypesStructLayout (gotypesSizeofGo fuel sz)
            (gotypesFieldAlign sz fuel) 0 fields
          let structAlign :=
            gotypesClampAlign sz (gotypesAlignFieldsWith (gotypesAlignofGo fuel sz) fields)
          gotypesAlignUp layout.2 structAlign
      | Ty.pointer _ => sz.word
      | Ty.tuple _ => sz.word
      | Ty.signature _ _ _ => sz.word
      | Ty.interface _ => 2 * sz.word
      | Ty.mapT _ _ => sz.word
      | Ty.chan _ _ => sz.word
      | Ty.named _ _ => sz.word
      | Ty.alias _ => sz.word
      | Ty.typeParam _ _ => sz.word
      | Ty.union _ => sz.word

def gotypesSizeof (sz : Sizes) (t : Ty) : Nat := gotypesSizeofGo 32 sz t

theorem gotypesSizeof_basic_examples :
    let sz := gotypesSizesFor (strC "amd64")
    gotypesSizeof sz (gotypesBasicTy 1) = 1 ∧
    gotypesSizeof sz (gotypesBasicTy 3) = 1 ∧
    gotypesSizeof sz (gotypesBasicTy 8) = 1 ∧
    gotypesSizeof sz (gotypesBasicTy 4) = 2 ∧
    gotypesSizeof sz (gotypesBasicTy 9) = 2 ∧
    gotypesSizeof sz (gotypesBasicTy 5) = 4 ∧
    gotypesSizeof sz (gotypesBasicTy 10) = 4 ∧
    gotypesSizeof sz (gotypesBasicTy 13) = 4 ∧
    gotypesSizeof sz (gotypesBasicTy 6) = 8 ∧
    gotypesSizeof sz (gotypesBasicTy 11) = 8 ∧
    gotypesSizeof sz (gotypesBasicTy 14) = 8 ∧
    gotypesSizeof sz (gotypesBasicTy 15) = 8 ∧
    gotypesSizeof sz (gotypesBasicTy 16) = 16 ∧
    gotypesSizeof sz (gotypesBasicTy 17) = 16 ∧
    gotypesSizeof sz (gotypesBasicTy 2) = 8 ∧
    gotypesSizeof sz (gotypesBasicTy 25) = 8 := by decide

theorem gotypesSizeof_word_examples :
    let sz4 := gotypesSizesFor (strC "386")
    let sz8 := gotypesSizesFor (strC "amd64")
    gotypesSizeof sz4 (gotypesBasicTy 17) = 8 ∧
    gotypesSizeof sz4 (Ty.slice (gotypesBasicTy 2)) = 4 ∧
    gotypesSizeof sz4 (Ty.pointer (gotypesBasicTy 2)) = 4 ∧
    gotypesSizeof sz4 (Ty.interface []) = 8 ∧
    gotypesSizeof sz8 (Ty.slice (gotypesBasicTy 2)) = 8 ∧
    gotypesSizeof sz8 (Ty.pointer (gotypesBasicTy 2)) = 8 ∧
    gotypesSizeof sz8 (Ty.interface []) = 16 ∧
    gotypesSizeof sz8 (Ty.mapT (gotypesBasicTy 17) (gotypesBasicTy 2)) = 8 ∧
    gotypesSizeof sz8 (Ty.chan 0 (gotypesBasicTy 2)) = 8 ∧
    gotypesSizeof sz8 (Ty.signature false (Ty.tuple []) (Ty.tuple [])) = 8 ∧
    gotypesSizeof sz8 (Ty.tuple [gotypesBasicTy 2]) = 8 := by decide

theorem gotypesSizeof_array_struct_examples :
    let sz := gotypesSizesFor (strC "amd64")
    gotypesSizeof sz (Ty.array 5 (gotypesBasicTy 5)) = 20 ∧
    gotypesSizeof sz (Ty.struct []) = 0 ∧
    gotypesSizeof sz (Ty.struct [(strC "x", [], false, gotypesBasicTy 5),
      (strC "y", [], false, gotypesBasicTy 4)]) = 8 ∧
    gotypesSizeof sz (Ty.struct [(strC "a", [], false, gotypesBasicTy 3),
      (strC "b", [], false, gotypesBasicTy 5),
      (strC "c", [], false, gotypesBasicTy 3)]) = 12 ∧
    gotypesSizeof sz (Ty.named (strC "T") (gotypesBasicTy 16)) = 8 ∧
    gotypesSizeof sz (Ty.alias (gotypesBasicTy 16)) = 8 ∧
    gotypesSizeof sz (Ty.typeParam 0 (gotypesBasicTy 16)) = 8 ∧
    gotypesSizeof sz (Ty.union [(true, gotypesBasicTy 16)]) = 8 := by decide

theorem gotypesSizeof_array_formula (fuel : Nat) (sz : Sizes) (len : Nat) (elem : Ty) :
    gotypesSizeofGo (fuel + 1) sz (Ty.array len elem) =
      len * gotypesSizeofGo fuel sz elem := rfl

theorem gotypesAlignof_bounds (sz : Sizes) (t : Ty) (h : 1 ≤ sz.maxAlign) :
    1 ≤ gotypesAlignof sz t ∧ gotypesAlignof sz t ≤ sz.maxAlign := by
  unfold gotypesAlignof gotypesClampAlign
  dsimp only
  by_cases hzero : gotypesAlignofGo 32 sz t < 1
  · have hb : (if gotypesAlignofGo 32 sz t < 1 then 1
        else gotypesAlignofGo 32 sz t) = 1 := by simp [hzero]
    rw [hb]
    have hnot : ¬ sz.maxAlign < 1 := by omega
    rw [if_neg hnot]
    constructor <;> omega
  · have hb : (if gotypesAlignofGo 32 sz t < 1 then 1
        else gotypesAlignofGo 32 sz t) = gotypesAlignofGo 32 sz t := by
      simp [hzero]
    rw [hb]
    by_cases hbig : sz.maxAlign < gotypesAlignofGo 32 sz t
    · rw [if_pos hbig]
      constructor <;> omega
    · rw [if_neg hbig]
      constructor <;> omega

theorem gotypesAlignof_examples :
    let sz := gotypesSizesFor (strC "amd64")
    let sz4 := gotypesSizesFor (strC "386")
    gotypesAlignof sz (gotypesBasicTy 5) = 4 ∧
    gotypesAlignof sz (gotypesBasicTy 16) = 8 ∧
    gotypesAlignof sz (gotypesBasicTy 17) = 8 ∧
    gotypesAlignof sz (Ty.struct []) = 1 ∧
    gotypesAlignof sz (Ty.struct [(strC "x", [], false, gotypesBasicTy 16)]) = 8 ∧
    gotypesAlignof sz (Ty.array 4 (gotypesBasicTy 6)) = 8 ∧
    gotypesAlignof sz (Ty.slice (gotypesBasicTy 2)) = 8 ∧
    gotypesAlignof sz (Ty.array 2 (gotypesBasicTy 5)) = 4 ∧
    gotypesAlignof sz (Ty.array 4 (gotypesBasicTy 4)) = 2 ∧
    gotypesAlignof sz (Ty.array 8 (gotypesBasicTy 1)) = 1 ∧
    gotypesAlignof sz
      (Ty.struct [(strC "a", [], false, gotypesBasicTy 5),
        (strC "b", [], false, gotypesBasicTy 5)]) = 4 ∧
    gotypesAlignof sz
      (Ty.struct [(strC "a", [], false, gotypesBasicTy 4),
        (strC "b", [], false, gotypesBasicTy 4)]) = 2 ∧
    gotypesAlignof sz4 (gotypesBasicTy 6) = 4 ∧
    gotypesAlignof sz4 (Ty.array 4 (gotypesBasicTy 5)) = 4 := by decide

def gotypesOffsetsofAux (sz : Sizes) (offset : Nat) : List GoTypesField → List Nat
  | [] => []
  | f :: fs =>
      let o := gotypesAlignUp offset (gotypesFieldAlign sz 32 (gtFieldTy f))
      o :: gotypesOffsetsofAux sz (o + gotypesSizeof sz (gtFieldTy f)) fs

def gotypesOffsetsof (sz : Sizes) (t : Ty) : List Nat :=
  match t with
  | Ty.struct fields => gotypesOffsetsofAux sz 0 fields
  | _ => []

theorem gotypesOffsetsofAux_length (sz : Sizes) (offset : Nat) (fields : List GoTypesField) :
    (gotypesOffsetsofAux sz offset fields).length = fields.length := by
  induction fields generalizing offset with
  | nil => rfl
  | cons f rest ih => simp [gotypesOffsetsofAux, ih]

theorem gotypesOffsetsof_struct_length (sz : Sizes) (fields : List GoTypesField) :
    (gotypesOffsetsof sz (Ty.struct fields)).length = fields.length := by
  simp [gotypesOffsetsof, gotypesOffsetsofAux_length]

theorem gotypesOffsetsof_examples :
    let sz := gotypesSizesFor (strC "amd64")
    gotypesOffsetsof sz (gotypesBasicTy 2) = [] ∧
    gotypesOffsetsof sz (Ty.struct []) = [] ∧
    gotypesOffsetsof sz (Ty.struct [(strC "x", [], false, gotypesBasicTy 5),
      (strC "y", [], false, gotypesBasicTy 4),
      (strC "z", [], false, gotypesBasicTy 6)]) = [0, 4, 8] ∧
    gotypesOffsetsof sz (Ty.struct [(strC "a", [], false, gotypesBasicTy 3),
      (strC "b", [], false, gotypesBasicTy 5),
      (strC "c", [], false, gotypesBasicTy 3)]) = [0, 4, 8] := by decide

theorem gotypesOffsetsofAux_cons (sz : Sizes) (offset : Nat)
    (f : GoTypesField) (fs : List GoTypesField) :
    gotypesOffsetsofAux sz offset (f :: fs) =
      gotypesAlignUp offset (gotypesFieldAlign sz 32 (gtFieldTy f)) ::
        gotypesOffsetsofAux sz
          (gotypesAlignUp offset (gotypesFieldAlign sz 32 (gtFieldTy f)) +
            gotypesSizeof sz (gtFieldTy f)) fs := rfl

theorem gotypesOffsetsofAux_head_aligned (sz : Sizes) (offset : Nat)
    (f : GoTypesField) (fs : List GoTypesField)
    (h : 1 < gotypesFieldAlign sz 32 (gtFieldTy f)) :
    ∃ o, (gotypesOffsetsofAux sz offset (f :: fs)).head? = some o ∧
      o % gotypesFieldAlign sz 32 (gtFieldTy f) = 0 := by
  refine ⟨gotypesAlignUp offset (gotypesFieldAlign sz 32 (gtFieldTy f)), ?_, ?_⟩
  · rw [gotypesOffsetsofAux_cons]
    rfl
  · exact gotypesAlignUp_aligned offset _ h

theorem gotypesSizeof_struct_aligned (sz : Sizes) (fields : List GoTypesField)
    (h : 1 < gotypesClampAlign sz
      (gotypesAlignFieldsWith (gotypesAlignofGo 31 sz) fields)) :
    gotypesSizeof sz (Ty.struct fields) %
      gotypesClampAlign sz
        (gotypesAlignFieldsWith (gotypesAlignofGo 31 sz) fields) = 0 := by
  unfold gotypesSizeof
  rw [show gotypesSizeofGo 32 sz (Ty.struct fields) =
      gotypesAlignUp (gotypesStructLayout (gotypesSizeofGo 31 sz)
        (gotypesFieldAlign sz 31) 0 fields).2
        (gotypesClampAlign sz
          (gotypesAlignFieldsWith (gotypesAlignofGo 31 sz) fields)) from rfl]
  exact gotypesAlignUp_aligned _ _ h

def gotypesId (name path : List Nat) : List Nat :=
  if path = [] then name else path ++ (46 :: name)

theorem gotypesId_empty_path (name : List Nat) : gotypesId name [] = name := by
  simp [gotypesId]

theorem gotypesId_nonempty_path (name path : List Nat) (h : path ≠ []) :
    gotypesId name path = path ++ (46 :: name) := by
  simp [gotypesId, h]

theorem gotypesId_examples :
    gotypesId (strC "T") (strC "example.com/p") = strC "example.com/p.T" ∧
    gotypesId (strC "T") [] = strC "T" := by decide

def gotypesDefaultSizes : Sizes := { word := 8, maxAlign := 8 }

theorem gotypes_default_sizes_fields :
    gotypesDefaultSizes.word = 8 ∧ gotypesDefaultSizes.maxAlign = 8 := by
  simp [gotypesDefaultSizes]

theorem gotypes_default_sizes_eq_sizes_for (arch : List Nat)
    (h1 : arch ≠ strC "386") (h2 : arch ≠ strC "arm") :
    gotypesSizesFor arch = gotypesDefaultSizes := by
  unfold gotypesSizesFor gotypesDefaultSizes
  simp [h1, h2]

def gotypesSizesWordSize (sz : Sizes) : Nat := sz.word
def gotypesSizesMaxAlign (sz : Sizes) : Nat := sz.maxAlign

theorem gotypes_sizes_accessors (sz : Sizes) :
    gotypesSizesWordSize sz = sz.word ∧
    gotypesSizesMaxAlign sz = sz.maxAlign := ⟨rfl, rfl⟩

theorem gotypes_default_sizes_accessors :
    gotypesSizesWordSize gotypesDefaultSizes = 8 ∧
    gotypesSizesMaxAlign gotypesDefaultSizes = 8 := by decide

def gotypesIsInterfaceTy (t : Ty) : Bool :=
  match gotypesUnderlying t with
  | Ty.interface _ => true
  | _ => false

theorem gotypes_is_interface_ty_iff (t : Ty) :
    gotypesIsInterfaceTy t = true ↔
      ∃ ms, gotypesUnderlying t = Ty.interface ms := by
  unfold gotypesIsInterfaceTy
  cases h : gotypesUnderlying t with
  | interface ms => simp [h]
  | basic _ _ => simp [h]
  | array _ _ => simp [h]
  | slice _ => simp [h]
  | struct _ => simp [h]
  | pointer _ => simp [h]
  | tuple _ => simp [h]
  | signature _ _ _ => simp [h]
  | mapT _ _ => simp [h]
  | chan _ _ => simp [h]
  | named _ _ => simp [h]
  | alias _ => simp [h]
  | typeParam _ _ => simp [h]
  | union _ => simp [h]

def gotypesTermIdenticalAny (t : Ty) (terms : List (Bool × Ty)) : Bool :=
  terms.any (fun term => gotypesIdentical t term.2)

theorem gotypesTermIdenticalAny_iff (t : Ty) (terms : List (Bool × Ty)) :
    gotypesTermIdenticalAny t terms = true ↔
      ∃ term ∈ terms, gotypesIdentical t term.2 = true := by
  unfold gotypesTermIdenticalAny
  simp [List.any_eq_true]

def gotypesSatisfies (available : List (List Nat × Ty)) (t constraint : Ty) : Bool :=
  match gotypesUnderlying constraint with
  | Ty.interface _ => gotypesImplementsMethods available constraint
  | Ty.union terms => gotypesTermIdenticalAny t terms
  | _ => false

theorem gotypesSatisfies_union_iff (available : List (List Nat × Ty))
    (t : Ty) (terms : List (Bool × Ty)) :
    gotypesSatisfies available t (Ty.union terms) = true ↔
      ∃ term ∈ terms, gotypesIdentical t term.2 = true := by
  unfold gotypesSatisfies gotypesUnderlying
  exact gotypesTermIdenticalAny_iff t terms

theorem gotypesSatisfies_non_interface_union (available : List (List Nat × Ty))
    (t constraint : Ty)
    (h : ∀ ms, gotypesUnderlying constraint ≠ Ty.interface ms)
    (hu : ∀ terms, gotypesUnderlying constraint ≠ Ty.union terms) :
    gotypesSatisfies available t constraint = false := by
  unfold gotypesSatisfies
  cases hc : gotypesUnderlying constraint with
  | interface ms => exact absurd hc (h ms)
  | union terms => exact absurd hc (hu terms)
  | basic _ _ => rfl
  | array _ _ => rfl
  | slice _ => rfl
  | struct _ => rfl
  | pointer _ => rfl
  | tuple _ => rfl
  | signature _ _ _ => rfl
  | mapT _ _ => rfl
  | chan _ _ => rfl
  | named _ _ => rfl
  | alias _ => rfl
  | typeParam _ _ => rfl

def gotypesAssertableTo (v t : Ty) : Bool := gotypesIsInterfaceTy t

theorem gotypesAssertableTo_eq_is_interface (v t : Ty) :
    gotypesAssertableTo v t = gotypesIsInterfaceTy t := rfl

theorem gotypesSatisfies_examples :
    let sz := gotypesSizesFor (strC "amd64")
    gotypesSatisfies [] (gotypesBasicTy 2)
      (Ty.interface []) = true ∧
    gotypesSatisfies [] (gotypesBasicTy 2)
      (Ty.union [(true, gotypesBasicTy 2), (false, gotypesBasicTy 5)]) = true ∧
    gotypesSatisfies [] (gotypesBasicTy 2)
      (Ty.union [(true, gotypesBasicTy 5)]) = false ∧
    gotypesSatisfies [] (gotypesBasicTy 2) (gotypesBasicTy 2) = false ∧
    gotypesIsInterfaceTy (Ty.interface []) = true ∧
    gotypesIsInterfaceTy (Ty.named (strC "I") (Ty.interface [])) = true ∧
    gotypesIsInterfaceTy (gotypesBasicTy 2) = false ∧
    gotypesAssertableTo (gotypesBasicTy 2) (Ty.interface []) = true ∧
    sz.word = 8 := by decide

end GoTypes

/-! ## `goreflect.x` — reflect kind/type model, tag quoting, layout, strings, identity -/

namespace GoReflect

def goreflectKindNames : List (List Nat) :=
  [strC "invalid", strC "bool", strC "int", strC "int8", strC "int16",
   strC "int32", strC "int64", strC "uint", strC "uint8", strC "uint16",
   strC "uint32", strC "uint64", strC "uintptr", strC "float32",
   strC "float64", strC "complex64", strC "complex128", strC "array",
   strC "chan", strC "func", strC "interface", strC "map", strC "ptr",
   strC "slice", strC "string", strC "struct", strC "unsafe.Pointer"]

def goreflectKindString (kind : Int) : List Nat :=
  if kind < 0 then strC "invalid"
  else
    match goreflectKindNames[kind.toNat]? with
    | some s => s
    | none => strC "invalid"

theorem goreflectKindNames_length : goreflectKindNames.length = 27 := by decide

theorem goreflectKindString_examples :
    goreflectKindString (-1) = strC "invalid" ∧
    goreflectKindString 0 = strC "invalid" ∧
    goreflectKindString 1 = strC "bool" ∧
    goreflectKindString 2 = strC "int" ∧
    goreflectKindString 17 = strC "array" ∧
    goreflectKindString 18 = strC "chan" ∧
    goreflectKindString 19 = strC "func" ∧
    goreflectKindString 20 = strC "interface" ∧
    goreflectKindString 21 = strC "map" ∧
    goreflectKindString 22 = strC "ptr" ∧
    goreflectKindString 23 = strC "slice" ∧
    goreflectKindString 24 = strC "string" ∧
    goreflectKindString 25 = strC "struct" ∧
    goreflectKindString 26 = strC "unsafe.Pointer" ∧
    goreflectKindString 27 = strC "invalid" := by decide

def goreflectChanDirString (dir : Int) : List Nat :=
  if dir = 1 then strC "chan<-"
  else if dir = 2 then strC "<-chan"
  else strC "chan"

theorem goreflectChanDirString_examples :
    goreflectChanDirString 1 = strC "chan<-" ∧
    goreflectChanDirString 2 = strC "<-chan" ∧
    goreflectChanDirString 3 = strC "chan" ∧
    goreflectChanDirString 0 = strC "chan" ∧
    goreflectChanDirString 9 = strC "chan" := by decide

def goreflectKindIsInteger (kind : Int) : Bool := decide (2 ≤ kind ∧ kind ≤ 12)

def goreflectKindIsFloat (kind : Int) : Bool := decide (kind = 13 ∨ kind = 14)

def goreflectKindIsComplex (kind : Int) : Bool :=
  decide (kind = 15 ∨ kind = 16)

def goreflectKindIsBasic (kind : Int) : Bool :=
  decide ((1 ≤ kind ∧ kind ≤ 16) ∨ kind = 24)

theorem goreflectKindIsInteger_iff (kind : Int) :
    goreflectKindIsInteger kind = true ↔ 2 ≤ kind ∧ kind ≤ 12 := by
  simp [goreflectKindIsInteger]

theorem goreflectKindIsFloat_iff (kind : Int) :
    goreflectKindIsFloat kind = true ↔ kind = 13 ∨ kind = 14 := by
  simp [goreflectKindIsFloat]

theorem goreflectKindIsComplex_iff (kind : Int) :
    goreflectKindIsComplex kind = true ↔ kind = 15 ∨ kind = 16 := by
  simp [goreflectKindIsComplex]

theorem goreflectKindIsBasic_iff (kind : Int) :
    goreflectKindIsBasic kind = true ↔
      (1 ≤ kind ∧ kind ≤ 16) ∨ kind = 24 := by
  simp [goreflectKindIsBasic]

theorem goreflectKindPredicate_examples :
    goreflectKindIsInteger 1 = false ∧
    goreflectKindIsInteger 2 = true ∧
    goreflectKindIsInteger 12 = true ∧
    goreflectKindIsInteger 13 = false ∧
    goreflectKindIsFloat 12 = false ∧
    goreflectKindIsFloat 13 = true ∧
    goreflectKindIsFloat 14 = true ∧
    goreflectKindIsFloat 15 = false ∧
    goreflectKindIsComplex 14 = false ∧
    goreflectKindIsComplex 15 = true ∧
    goreflectKindIsComplex 16 = true ∧
    goreflectKindIsComplex 17 = false ∧
    goreflectKindIsBasic 0 = false ∧
    goreflectKindIsBasic 1 = true ∧
    goreflectKindIsBasic 16 = true ∧
    goreflectKindIsBasic 17 = false ∧
    goreflectKindIsBasic 24 = true ∧
    goreflectKindIsBasic 26 = false := by decide

/-- Scaled model of fixed `goreflect_overflow_float32`: any magnitude above
MAX_FLOAT32 overflows, including values beyond MAX_FLOAT64. -/
def goreflectOverflowFloat32Model (x : Nat) : Bool :=
  if 3 < x then true else false

theorem goreflectOverflowFloat32Model_examples :
    goreflectOverflowFloat32Model 0 = false ∧
    goreflectOverflowFloat32Model 3 = false ∧
    goreflectOverflowFloat32Model 4 = true ∧
    goreflectOverflowFloat32Model 5 = true ∧
    goreflectOverflowFloat32Model 6 = true ∧
    goreflectOverflowFloat32Model 100 = true := by decide

theorem goreflectOverflowFloat32Model_above (x : Nat) (h : 5 < x) :
    goreflectOverflowFloat32Model x = true := by
  unfold goreflectOverflowFloat32Model
  have h1 : 3 < x := by omega
  simp [h1]

theorem goreflectOverflowFloat32Model_between (x : Nat) (h1 : 3 < x) (h2 : x ≤ 5) :
    goreflectOverflowFloat32Model x = true := by
  unfold goreflectOverflowFloat32Model
  simp [h1]

theorem goreflectOverflowFloat32Model_iff (x : Nat) :
    goreflectOverflowFloat32Model x = true ↔ 3 < x := by
  unfold goreflectOverflowFloat32Model
  by_cases h : 3 < x <;> simp [h]

def goreflectTakeUntilSlash : List Nat → List Nat
  | [] => []
  | c :: rest => if c = 47 then [] else c :: goreflectTakeUntilSlash rest

def goreflectPackageName (path : List Nat) : List Nat :=
  (goreflectTakeUntilSlash path.reverse).reverse

theorem goreflectTakeUntilSlash_no_slash (l : List Nat) (h : 47 ∉ l) :
    goreflectTakeUntilSlash l = l := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
      have hc : c ≠ 47 := fun e => h (by simp [e])
      have hr : 47 ∉ rest := fun e => h (by simp [e])
      simp [goreflectTakeUntilSlash, hc, ih hr]

theorem goreflectPackageName_no_slash (path : List Nat) (h : 47 ∉ path) :
    goreflectPackageName path = path := by
  unfold goreflectPackageName
  have hr : 47 ∉ path.reverse := by
    intro hm
    exact h (List.mem_reverse.mp hm)
  rw [goreflectTakeUntilSlash_no_slash _ hr, List.reverse_reverse]

theorem goreflectPackageName_examples :
    goreflectPackageName [] = [] ∧
    goreflectPackageName (strC "abc") = strC "abc" ∧
    goreflectPackageName (strC "example.com/pkg") = strC "pkg" ∧
    goreflectPackageName (strC "a/b/c") = strC "c" ∧
    goreflectPackageName (strC "a/") = [] ∧
    goreflectPackageName (strC "a//b") = strC "b" := by decide

def goreflectQuoteTagByte (c : Nat) : List Nat :=
  if c = 92 then [92, 92]
  else if c = 34 then [92, 34]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else if c < 32 then
    [92, 120, GoExpvar.goexpvarDigitChar ((c / 16) % 16),
     GoExpvar.goexpvarDigitChar (c % 16)]
  else if c = 127 then
    [92, 120, GoExpvar.goexpvarDigitChar 7, GoExpvar.goexpvarDigitChar 15]
  else [c]

def goreflectQuoteTagGo (acc : List Nat) : List Nat → List Nat
  | [] => acc
  | c :: rest => goreflectQuoteTagGo (acc ++ goreflectQuoteTagByte c) rest

def goreflectQuoteTag (tag : List Nat) : List Nat :=
  34 :: (goreflectQuoteTagGo [] tag ++ [34])

theorem goreflectQuoteTagByte_plain (c : Nat) (h32 : 32 ≤ c)
    (h34 : c ≠ 34) (h92 : c ≠ 92) (h127 : c ≠ 127) :
    goreflectQuoteTagByte c = [c] := by
  unfold goreflectQuoteTagByte
  have h10 : c ≠ 10 := by omega
  have h13 : c ≠ 13 := by omega
  have h9 : c ≠ 9 := by omega
  have hc32 : ¬ c < 32 := by omega
  simp [h34, h92, h10, h13, h9, hc32, h127]

theorem goreflectQuoteTag_examples :
    goreflectQuoteTag [] = [34, 34] ∧
    goreflectQuoteTag (strC "abc") = strC "\"abc\"" ∧
    goreflectQuoteTag [97, 34, 98] = [34, 97, 92, 34, 98, 34] ∧
    goreflectQuoteTag [92] = [34, 92, 92, 34] ∧
    goreflectQuoteTag [10] = [34, 92, 110, 34] ∧
    goreflectQuoteTag [13] = [34, 92, 114, 34] ∧
    goreflectQuoteTag [9] = [34, 92, 116, 34] ∧
    goreflectQuoteTag [1] = [34, 92, 120, 48, 49, 34] ∧
    goreflectQuoteTag [31] = [34, 92, 120, 49, 102, 34] ∧
    goreflectQuoteTag [127] = [34, 92, 120, 55, 102, 34] ∧
    goreflectQuoteTag [65] = [34, 65, 34] := by decide

theorem goreflectQuoteTag_head (tag : List Nat) :
    (goreflectQuoteTag tag).head? = some 34 := rfl

theorem goreflectQuoteTag_getLast (tag : List Nat) :
    (goreflectQuoteTag tag).getLast? = some 34 := by
  unfold goreflectQuoteTag
  rw [List.getLast?_cons_of_ne_nil (by simp)]
  simp [List.getLast?_append]

def goreflectHexDigit (c : Int) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then c - 48
  else if 97 ≤ c ∧ c ≤ 102 then c - 87
  else if 65 ≤ c ∧ c ≤ 70 then c - 55
  else -1

theorem goreflectHexDigit_examples :
    goreflectHexDigit 48 = 0 ∧
    goreflectHexDigit 57 = 9 ∧
    goreflectHexDigit 97 = 10 ∧
    goreflectHexDigit 102 = 15 ∧
    goreflectHexDigit 65 = 10 ∧
    goreflectHexDigit 70 = 15 ∧
    goreflectHexDigit 103 = -1 ∧
    goreflectHexDigit 47 = -1 ∧
    goreflectHexDigit 58 = -1 := by decide

def goreflectMod256Bounds (x : Int) :
    0 ≤ x % 256 ∧ x % 256 < 256 :=
  ⟨Int.emod_nonneg x (by decide : (256 : Int) ≠ 0),
   Int.emod_lt_of_pos x (by decide : (0 : Int) < 256)⟩

def goreflectTruncateInt (kind : Int) (x : Int) : Int :=
  if kind = 3 then ((x + 128) % 256) - 128
  else if kind = 8 then x % 256
  else if kind = 4 then ((x + 32768) % 65536) - 32768
  else if kind = 9 then x % 65536
  else if kind = 5 then ((x + 2147483648) % 4294967296) - 2147483648
  else if kind = 10 then x % 4294967296
  else x

theorem goreflectTruncateInt_int8_eq (x : Int) :
    goreflectTruncateInt 3 x = ((x + 128) % 256) - 128 := by
  simp [goreflectTruncateInt]

theorem goreflectTruncateInt_uint8_eq (x : Int) :
    goreflectTruncateInt 8 x = x % 256 := by
  simp [goreflectTruncateInt]

theorem goreflectTruncateInt_int16_eq (x : Int) :
    goreflectTruncateInt 4 x = ((x + 32768) % 65536) - 32768 := by
  simp [goreflectTruncateInt]

theorem goreflectTruncateInt_uint16_eq (x : Int) :
    goreflectTruncateInt 9 x = x % 65536 := by
  simp [goreflectTruncateInt]

theorem goreflectTruncateInt_int32_eq (x : Int) :
    goreflectTruncateInt 5 x = ((x + 2147483648) % 4294967296) - 2147483648 := by
  simp [goreflectTruncateInt]

theorem goreflectTruncateInt_uint32_eq (x : Int) :
    goreflectTruncateInt 10 x = x % 4294967296 := by
  simp [goreflectTruncateInt]

theorem goreflectTruncateInt_other (kind : Int) (x : Int)
    (h3 : kind ≠ 3) (h8 : kind ≠ 8) (h4 : kind ≠ 4)
    (h9 : kind ≠ 9) (h5 : kind ≠ 5) (h10 : kind ≠ 10) :
    goreflectTruncateInt kind x = x := by
  unfold goreflectTruncateInt
  simp [h3, h8, h4, h9, h5, h10]

theorem goreflectTruncateInt_int8_bounds (x : Int) :
    -128 ≤ goreflectTruncateInt 3 x ∧ goreflectTruncateInt 3 x ≤ 127 := by
  rw [goreflectTruncateInt_int8_eq]
  have h := goreflectMod256Bounds (x + 128)
  omega

theorem goreflectTruncateInt_uint8_bounds (x : Int) :
    0 ≤ goreflectTruncateInt 8 x ∧ goreflectTruncateInt 8 x ≤ 255 := by
  rw [goreflectTruncateInt_uint8_eq]
  have h := goreflectMod256Bounds x
  omega

theorem goreflectTruncateInt_int16_bounds (x : Int) :
    -32768 ≤ goreflectTruncateInt 4 x ∧ goreflectTruncateInt 4 x ≤ 32767 := by
  rw [goreflectTruncateInt_int16_eq]
  have h0 : 0 ≤ (x + 32768) % 65536 :=
    Int.emod_nonneg _ (by decide : (65536 : Int) ≠ 0)
  have h1 : (x + 32768) % 65536 < 65536 :=
    Int.emod_lt_of_pos _ (by decide : (0 : Int) < 65536)
  omega

theorem goreflectTruncateInt_uint16_bounds (x : Int) :
    0 ≤ goreflectTruncateInt 9 x ∧ goreflectTruncateInt 9 x ≤ 65535 := by
  rw [goreflectTruncateInt_uint16_eq]
  have h0 : 0 ≤ x % 65536 := Int.emod_nonneg _ (by decide : (65536 : Int) ≠ 0)
  have h1 : x % 65536 < 65536 :=
    Int.emod_lt_of_pos _ (by decide : (0 : Int) < 65536)
  omega

theorem goreflectTruncateInt_examples :
    goreflectTruncateInt 3 128 = -128 ∧
    goreflectTruncateInt 3 (-129) = 127 ∧
    goreflectTruncateInt 3 127 = 127 ∧
    goreflectTruncateInt 3 0 = 0 ∧
    goreflectTruncateInt 8 256 = 0 ∧
    goreflectTruncateInt 8 (-1) = 255 ∧
    goreflectTruncateInt 8 255 = 255 ∧
    goreflectTruncateInt 4 32768 = -32768 ∧
    goreflectTruncateInt 4 (-32769) = 32767 ∧
    goreflectTruncateInt 9 65536 = 0 ∧
    goreflectTruncateInt 9 (-1) = 65535 ∧
    goreflectTruncateInt 5 2147483648 = -2147483648 ∧
    goreflectTruncateInt 5 (-1) = -1 ∧
    goreflectTruncateInt 10 4294967296 = 0 ∧
    goreflectTruncateInt 10 (-1) = 4294967295 ∧
    goreflectTruncateInt 2 12345 = 12345 := by decide

structure RType where
  kind : Int
  name : List Nat
  pkgPath : List Nat
  elem : Option RType
  key : Option RType
  len : Nat
  fields : List (List Nat × List Nat × List Nat × Bool × Nat × RType)
  inTypes : List RType
  outTypes : List RType
  variadic : Bool
  chanDir : Int
  methods : List (List Nat × List Nat × RType)
  embeddeds : List RType
  bits : Nat
  align : Nat
  fieldAlign : Nat
  size : Nat
  comparable : Bool

abbrev RField := List Nat × List Nat × List Nat × Bool × Nat × RType
abbrev RMethod := List Nat × List Nat × RType

def rfName (f : RField) : List Nat := f.1
def rfPkg (f : RField) : List Nat := f.2.1
def rfTag (f : RField) : List Nat := f.2.2.1
def rfAnon (f : RField) : Bool := f.2.2.2.1
def rfOffset (f : RField) : Nat := f.2.2.2.2.1
def rfTy (f : RField) : RType := f.2.2.2.2.2

def goreflectMakeField (name : List Nat) (ty : RType) : RField :=
  (name, [], [], false, 0, ty)

def goreflectDefaultType (kind : Int) : RType :=
  { kind := kind, name := [], pkgPath := [], elem := none, key := none,
    len := 0, fields := [], inTypes := [], outTypes := [], variadic := false,
    chanDir := 0, methods := [], embeddeds := [], bits := 0, align := 1,
    fieldAlign := 1, size := 0, comparable := false }

def goreflectKindType (kind : Int) : RType :=
  if kind = 0 then goreflectDefaultType kind
  else if kind = 1 then
    { (goreflectDefaultType kind) with name := strC "bool", size := 1, align := 1, fieldAlign := 1, comparable := true }
  else if kind = 2 ∨ kind = 6 ∨ kind = 7 ∨ kind = 11 then
    { (goreflectDefaultType kind) with name := goreflectKindString kind, size := 8, align := 8, fieldAlign := 8, bits := 64, comparable := true }
  else if kind = 3 ∨ kind = 8 then
    { (goreflectDefaultType kind) with name := goreflectKindString kind, size := 1, align := 1, fieldAlign := 1, bits := 8, comparable := true }
  else if kind = 4 ∨ kind = 9 then
    { (goreflectDefaultType kind) with name := goreflectKindString kind, size := 2, align := 2, fieldAlign := 2, bits := 16, comparable := true }
  else if kind = 5 ∨ kind = 10 ∨ kind = 13 then
    { (goreflectDefaultType kind) with name := goreflectKindString kind, size := 4, align := 4, fieldAlign := 4, bits := 32, comparable := true }
  else if kind = 12 then
    { (goreflectDefaultType kind) with name := strC "uintptr", size := 8, align := 8, fieldAlign := 8, bits := 64, comparable := true }
  else if kind = 14 then
    { (goreflectDefaultType kind) with name := strC "float64", size := 8, align := 8, fieldAlign := 8, bits := 64, comparable := true }
  else if kind = 15 then
    { (goreflectDefaultType kind) with name := strC "complex64", size := 8, align := 4, fieldAlign := 4, bits := 64, comparable := true }
  else if kind = 16 then
    { (goreflectDefaultType kind) with name := strC "complex128", size := 16, align := 8, fieldAlign := 8, bits := 128, comparable := true }
  else if kind = 24 then
    { (goreflectDefaultType kind) with name := strC "string", size := 16, align := 8, fieldAlign := 8, comparable := true }
  else if kind = 22 then
    { (goreflectDefaultType kind) with size := 8, align := 8, fieldAlign := 8, comparable := true }
  else if kind = 26 then
    { (goreflectDefaultType kind) with name := strC "Pointer", pkgPath := strC "unsafe", size := 8, align := 8, fieldAlign := 8, comparable := true }
  else if kind = 18 then
    { (goreflectDefaultType kind) with size := 8, align := 8, fieldAlign := 8, comparable := true }
  else if kind = 21 then
    { (goreflectDefaultType kind) with size := 8, align := 8, fieldAlign := 8 }
  else if kind = 19 then
    { (goreflectDefaultType kind) with size := 8, align := 8, fieldAlign := 8 }
  else if kind = 23 then
    { (goreflectDefaultType kind) with size := 24, align := 8, fieldAlign := 8 }
  else if kind = 20 then
    { (goreflectDefaultType kind) with size := 16, align := 8, fieldAlign := 8, comparable := true }
  else if kind = 17 then goreflectDefaultType kind
  else if kind = 25 then
    { (goreflectDefaultType kind) with comparable := true }
  else goreflectDefaultType kind

theorem goreflectKindType_examples :
    (goreflectKindType 0).size = 0 ∧
    (goreflectKindType 0).align = 1 ∧
    (goreflectKindType 0).comparable = false ∧
    (goreflectKindType 1).name = strC "bool" ∧
    (goreflectKindType 1).size = 1 ∧
    (goreflectKindType 1).comparable = true ∧
    (goreflectKindType 2).name = strC "int" ∧
    (goreflectKindType 2).size = 8 ∧
    (goreflectKindType 2).bits = 64 ∧
    (goreflectKindType 3).size = 1 ∧
    (goreflectKindType 3).bits = 8 ∧
    (goreflectKindType 4).size = 2 ∧
    (goreflectKindType 4).align = 2 ∧
    (goreflectKindType 5).size = 4 ∧
    (goreflectKindType 5).bits = 32 ∧
    (goreflectKindType 12).name = strC "uintptr" ∧
    (goreflectKindType 14).name = strC "float64" ∧
    (goreflectKindType 15).name = strC "complex64" ∧
    (goreflectKindType 15).size = 8 ∧
    (goreflectKindType 15).align = 4 ∧
    (goreflectKindType 16).size = 16 ∧
    (goreflectKindType 16).align = 8 ∧
    (goreflectKindType 16).bits = 128 ∧
    (goreflectKindType 24).name = strC "string" ∧
    (goreflectKindType 24).size = 16 := by decide

theorem goreflectKindType_composite_examples :
    (goreflectKindType 17).size = 0 ∧
    (goreflectKindType 17).comparable = false ∧
    (goreflectKindType 18).size = 8 ∧
    (goreflectKindType 18).comparable = true ∧
    (goreflectKindType 19).size = 8 ∧
    (goreflectKindType 19).comparable = false ∧
    (goreflectKindType 20).size = 16 ∧
    (goreflectKindType 20).comparable = true ∧
    (goreflectKindType 21).size = 8 ∧
    (goreflectKindType 21).comparable = false ∧
    (goreflectKindType 22).size = 8 ∧
    (goreflectKindType 22).comparable = true ∧
    (goreflectKindType 23).size = 24 ∧
    (goreflectKindType 23).comparable = false ∧
    (goreflectKindType 25).size = 0 ∧
    (goreflectKindType 25).comparable = true ∧
    (goreflectKindType 26).name = strC "Pointer" ∧
    (goreflectKindType 26).pkgPath = strC "unsafe" ∧
    (goreflectKindType 26).comparable = true ∧
    (goreflectKindType 99).size = 0 ∧
    (goreflectKindType 99).align = 1 ∧
    (goreflectKindType 99).name = [] := by decide

def goreflectElemOrInvalid (t : RType) : RType :=
  match t.elem with
  | some e => e
  | none => goreflectKindType 0

def goreflectKeyOrInvalid (t : RType) : RType :=
  match t.key with
  | some k => k
  | none => goreflectKindType 0

theorem goreflectElemOrInvalid_some (t e : RType) (h : t.elem = some e) :
    goreflectElemOrInvalid t = e := by
  unfold goreflectElemOrInvalid
  rw [h]

theorem goreflectElemOrInvalid_none (t : RType) (h : t.elem = none) :
    (goreflectElemOrInvalid t).kind = 0 ∧
    (goreflectElemOrInvalid t).size = 0 ∧
    (goreflectElemOrInvalid t).align = 1 := by
  unfold goreflectElemOrInvalid
  rw [h]
  decide

theorem goreflectKeyOrInvalid_none (t : RType) (h : t.key = none) :
    (goreflectKeyOrInvalid t).kind = 0 ∧
    (goreflectKeyOrInvalid t).comparable = false := by
  unfold goreflectKeyOrInvalid
  rw [h]
  decide

def goreflectPointerTo (elem : RType) : RType :=
  { (goreflectKindType 22) with elem := some elem }

def goreflectSliceOf (elem : RType) : RType :=
  { (goreflectKindType 23) with elem := some elem }

def goreflectArrayOf (length : Int) (elem : RType) : RType :=
  let n : Nat := if length < 0 then 0 else length.toNat
  let a : Nat := if elem.align < 1 then 1 else elem.align
  { (goreflectKindType 17) with elem := some elem, len := n, size := n * elem.size, align := a, fieldAlign := a, comparable := elem.comparable }

def goreflectMapOf (key elem : RType) : RType :=
  { (goreflectKindType 21) with key := some key, elem := some elem }

def goreflectChanOf (dir : Int) (elem : RType) : RType :=
  { (goreflectKindType 18) with chanDir := dir, elem := some elem }

def goreflectFuncOf (inTypes outTypes : List RType) (variadic : Bool) : RType :=
  { (goreflectKindType 19) with inTypes := inTypes, outTypes := outTypes, variadic := variadic }

def goreflectElemKind (t : RType) : Int :=
  match t.elem with
  | some e => e.kind
  | none => -1

def goreflectKeyKind (t : RType) : Int :=
  match t.key with
  | some k => k.kind
  | none => -1

theorem goreflectElemKind_pointer (elem : RType) :
    goreflectElemKind (goreflectPointerTo elem) = elem.kind := by
  simp [goreflectElemKind, goreflectPointerTo, goreflectKindType, goreflectDefaultType]

theorem goreflectElemKind_slice (elem : RType) :
    goreflectElemKind (goreflectSliceOf elem) = elem.kind := by
  simp [goreflectElemKind, goreflectSliceOf, goreflectKindType, goreflectDefaultType]

theorem goreflectElemKind_array (length : Int) (elem : RType) :
    goreflectElemKind (goreflectArrayOf length elem) = elem.kind := by
  simp [goreflectElemKind, goreflectArrayOf, goreflectKindType, goreflectDefaultType]

theorem goreflectKeyKind_map (key elem : RType) :
    goreflectKeyKind (goreflectMapOf key elem) = key.kind ∧
    goreflectElemKind (goreflectMapOf key elem) = elem.kind := by
  simp [goreflectKeyKind, goreflectElemKind, goreflectMapOf, goreflectKindType,
    goreflectDefaultType]

theorem goreflectElemKind_chan (dir : Int) (elem : RType) :
    goreflectElemKind (goreflectChanOf dir elem) = elem.kind := by
  simp [goreflectElemKind, goreflectChanOf, goreflectKindType, goreflectDefaultType]


def goreflectFieldAlign (t : RType) : Nat :=
  if t.align < 1 then 1 else t.align

def goreflectAlignUp (offset a : Nat) : Nat :=
  ((offset + a - 1) / a) * a

def goreflectLayoutFields (offset maxAlign : Nat) (comp : Bool) :
    List RField → Nat × Nat × Bool × List RField
  | [] => (offset, maxAlign, comp, [])
  | f :: rest =>
      let ft := rfTy f
      let a := goreflectFieldAlign ft
      let off' := goreflectAlignUp offset a
      let nf := (rfName f, rfPkg f, rfTag f, rfAnon f, off', ft)
      let r := goreflectLayoutFields (off' + ft.size) (max maxAlign a)
        (comp && ft.comparable) rest
      (r.1, r.2.1, r.2.2.1, nf :: r.2.2.2)

def goreflectHasLastZero (fields : List RField) : Bool :=
  match fields.getLast? with
  | some f => decide ((rfTy f).size = 0)
  | none => false

def goreflectFinalSize (offset maxAlign : Nat) : Nat :=
  ((offset + maxAlign - 1) / maxAlign) * maxAlign

def goreflectStructOf (fields : List RField) : RType :=
  let lr := goreflectLayoutFields 0 1 true fields
  let off := lr.1 + (if goreflectHasLastZero fields then 1 else 0)
  let maxA := lr.2.1
  let comp := lr.2.2.1
  { (goreflectKindType 25) with fields := lr.2.2.2, align := maxA, fieldAlign := maxA, size := goreflectFinalSize off maxA, comparable := comp }

theorem goreflectAlignUp_examples :
    goreflectAlignUp 0 4 = 0 ∧
    goreflectAlignUp 1 4 = 4 ∧
    goreflectAlignUp 4 4 = 4 ∧
    goreflectAlignUp 5 4 = 8 ∧
    goreflectAlignUp 8 8 = 8 ∧
    goreflectAlignUp 9 8 = 16 ∧
    goreflectAlignUp 17 8 = 24 := by decide

theorem goreflectFieldAlign_zero (t : RType) (h : t.align = 0) :
    goreflectFieldAlign t = 1 := by
  simp [goreflectFieldAlign, h]

theorem goreflectFieldAlign_pos (t : RType) (h : 1 ≤ t.align) :
    goreflectFieldAlign t = t.align := by
  unfold goreflectFieldAlign
  have hc : ¬ t.align < 1 := by omega
  simp [hc]

theorem goreflectLayoutFields_length (fields : List RField) :
    ∀ (off maxA : Nat) (comp : Bool),
      (goreflectLayoutFields off maxA comp fields).2.2.2.length = fields.length := by
  induction fields with
  | nil => intro; simp [goreflectLayoutFields]
  | cons f rest ih =>
      intro off maxA comp
      simp [goreflectLayoutFields, ih]

theorem goreflectStructOf_fields_length (fields : List RField) :
    (goreflectStructOf fields).fields.length = fields.length := by
  unfold goreflectStructOf
  dsimp only
  rw [goreflectLayoutFields_length fields 0 1 true]

theorem goreflectStructOf_examples :
    (goreflectStructOf []).size = 0 ∧
    (goreflectStructOf []).align = 1 ∧
    (goreflectStructOf []).fieldAlign = 1 ∧
    (goreflectStructOf []).comparable = true ∧
    (goreflectStructOf []).fields.length = 0 ∧
    (goreflectStructOf [goreflectMakeField (strC "x") (goreflectKindType 5)]).size = 4 ∧
    (goreflectStructOf [goreflectMakeField (strC "x") (goreflectKindType 5)]).align = 4 ∧
    (goreflectStructOf [goreflectMakeField (strC "x") (goreflectKindType 5)]).comparable = true ∧
    ((goreflectStructOf [goreflectMakeField (strC "x") (goreflectKindType 5)]).fields.map rfOffset) = [0] := by decide

theorem goreflectStructOf_layout_examples :
    let f1 := goreflectMakeField (strC "a") (goreflectKindType 1)
    let f2 := goreflectMakeField (strC "b") (goreflectKindType 6)
    let s := goreflectStructOf [f1, f2]
    s.size = 16 ∧ s.align = 8 ∧ (s.fields.map rfOffset) = [0, 8] ∧ s.comparable = true ∧
    let g1 := goreflectMakeField (strC "a") (goreflectKindType 5)
    let g2 := goreflectMakeField (strC "b") (goreflectKindType 4)
    let t := goreflectStructOf [g1, g2]
    t.size = 8 ∧ t.align = 4 ∧ (t.fields.map rfOffset) = [0, 4] ∧
    let z1 := goreflectMakeField (strC "a") (goreflectKindType 5)
    let z2 := goreflectMakeField (strC "empty") (goreflectStructOf [])
    (goreflectStructOf [z1, z2]).size = 8 ∧
    (goreflectStructOf [goreflectMakeField (strC "s") (goreflectKindType 23)]).comparable = false := by decide

theorem goreflectPointerSlice_examples :
    (goreflectPointerTo (goreflectKindType 2)).kind = 22 ∧
    (goreflectPointerTo (goreflectKindType 2)).size = 8 ∧
    (goreflectPointerTo (goreflectKindType 2)).comparable = true ∧
    (goreflectSliceOf (goreflectKindType 2)).kind = 23 ∧
    (goreflectSliceOf (goreflectKindType 2)).size = 24 ∧
    (goreflectSliceOf (goreflectKindType 2)).comparable = false := by decide

theorem goreflectArrayOf_examples :
    (goreflectArrayOf (-5) (goreflectKindType 2)).len = 0 ∧
    (goreflectArrayOf (-5) (goreflectKindType 2)).size = 0 ∧
    (goreflectArrayOf 3 (goreflectKindType 2)).len = 3 ∧
    (goreflectArrayOf 3 (goreflectKindType 2)).size = 24 ∧
    (goreflectArrayOf 3 (goreflectKindType 2)).align = 8 ∧
    (goreflectArrayOf 3 (goreflectKindType 23)).align = 8 ∧
    (goreflectArrayOf 2 (goreflectKindType 23)).size = 48 ∧
    (goreflectArrayOf 2 (goreflectKindType 23)).comparable = false := by decide

theorem goreflectArrayOf_len_neg (length : Int) (elem : RType) (h : length < 0) :
    (goreflectArrayOf length elem).len = 0 := by
  unfold goreflectArrayOf
  simp [h]

theorem goreflectArrayOf_len_nonneg (length : Int) (elem : RType) (h : 0 ≤ length) :
    (goreflectArrayOf length elem).len = length.toNat := by
  unfold goreflectArrayOf
  have hc : ¬ length < 0 := by omega
  simp [hc]

theorem goreflectArrayOf_size_formula (length : Int) (elem : RType) :
    (goreflectArrayOf length elem).size =
      (goreflectArrayOf length elem).len * elem.size := rfl

theorem goreflectArrayOf_comparable (length : Int) (elem : RType) :
    (goreflectArrayOf length elem).comparable = elem.comparable := rfl

theorem goreflectArrayOf_align_pos (length : Int) (elem : RType)
    (h : 1 ≤ elem.align) :
    (goreflectArrayOf length elem).align = elem.align := by
  unfold goreflectArrayOf
  have hc : ¬ elem.align < 1 := by omega
  simp [hc]

theorem goreflectArrayOf_align_zero (length : Int) (elem : RType)
    (h : elem.align = 0) :
    (goreflectArrayOf length elem).align = 1 := by
  simp [goreflectArrayOf, h]

theorem goreflectMapChanFunc_examples :
    (goreflectMapOf (goreflectKindType 24) (goreflectKindType 2)).kind = 21 ∧
    (goreflectChanOf 1 (goreflectKindType 2)).kind = 18 ∧
    (goreflectChanOf 1 (goreflectKindType 2)).chanDir = 1 ∧
    (goreflectChanOf 1 (goreflectKindType 2)).comparable = true ∧
    (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] true).kind = 19 ∧
    (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] true).variadic = true ∧
    (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] true).size = 8 ∧
    (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] true).comparable = false := by decide

def goreflectNameExported : List Nat → Bool
  | [] => false
  | c :: _ => decide (65 ≤ c ∧ c ≤ 90)

theorem goreflectNameExported_examples :
    goreflectNameExported [] = false ∧
    goreflectNameExported (strC "Name") = true ∧
    goreflectNameExported (strC "name") = false ∧
    goreflectNameExported (strC "_X") = false ∧
    goreflectNameExported (strC "Z") = true := by decide

def goreflectFieldStringWith (fmt : RType → List Nat) (f : RField) : List Nat :=
  let base :=
    if rfAnon f then fmt (rfTy f)
    else rfName f ++ [32] ++ fmt (rfTy f)
  if rfTag f = [] then base else base ++ [32] ++ goreflectQuoteTag (rfTag f)

def goreflectFieldsStringWith (fmt : RType → List Nat)
    (fields : List RField) : List Nat :=
  joinWith (strC "; ") (fields.map (goreflectFieldStringWith fmt))

def goreflectSigParamsGo (fmt : RType → List Nat) (variadic : Bool) :
    List RType → List Nat
  | [] => []
  | x :: rest =>
      let head :=
        if variadic ∧ rest = [] then
          if x.kind = 23 then strC "..." ++ fmt (goreflectElemOrInvalid x)
          else strC "..." ++ fmt x
        else fmt x
      match rest with
      | [] => head
      | _ => head ++ strC ", " ++ goreflectSigParamsGo fmt variadic rest

def goreflectSignatureStringWith (fmt : RType → List Nat) (t : RType) : List Nat :=
  let out := strC "(" ++ goreflectSigParamsGo fmt t.variadic t.inTypes ++ strC ")"
  match t.outTypes with
  | [] => out
  | [r] => out ++ [32] ++ fmt r
  | _ :: _ :: _ =>
      out ++ strC " (" ++ joinWith (strC ", ") (t.outTypes.map fmt) ++ strC ")"

def goreflectMethodStringWith (fmt : RType → List Nat) (m : RMethod) : List Nat :=
  let pkgQual :=
    if (!goreflectNameExported m.1) && decide (m.2.1 ≠ []) then
      goreflectPackageName m.2.1 ++ [46]
    else []
  let namePart := pkgQual ++ m.1
  let tyPart :=
    if m.2.2.kind = 19 then goreflectSignatureStringWith fmt m.2.2
    else [32] ++ fmt m.2.2
  namePart ++ tyPart

def goreflectInterfaceStringWith (fmt : RType → List Nat) (t : RType) : List Nat :=
  if t.methods.length = 0 ∧ t.embeddeds.length = 0 then strC "interface {}"
  else
    let parts := t.embeddeds.map fmt ++ t.methods.map (goreflectMethodStringWith fmt)
    strC "interface { " ++ joinWith (strC "; ") parts ++ strC " }"

def goreflectTypeStringGo : Nat → RType → List Nat
  | 0, _ => []
  | fuel + 1, t =>
      if t.kind = 0 then []
      else if t.name ≠ [] then
        if t.kind = 26 then strC "unsafe.Pointer"
        else if t.pkgPath ≠ [] then
          goreflectPackageName t.pkgPath ++ (46 :: t.name)
        else t.name
      else if t.kind = 22 then
        [42] ++ goreflectTypeStringGo fuel (goreflectElemOrInvalid t)
      else if t.kind = 23 then
        strC "[]" ++ goreflectTypeStringGo fuel (goreflectElemOrInvalid t)
      else if t.kind = 17 then
        [91] ++ GoFmtx.fmtNatText t.len ++ [93] ++
          goreflectTypeStringGo fuel (goreflectElemOrInvalid t)
      else if t.kind = 21 then
        strC "map[" ++ goreflectTypeStringGo fuel (goreflectKeyOrInvalid t) ++
          [93] ++ goreflectTypeStringGo fuel (goreflectElemOrInvalid t)
      else if t.kind = 18 then
        let elem := goreflectElemOrInvalid t
        let elemText := goreflectTypeStringGo fuel elem
        let adjusted :=
          if t.chanDir = 3 ∧ elem.kind = 18 ∧ elem.chanDir = 2 then
            [40] ++ elemText ++ [41]
          else elemText
        goreflectChanDirString t.chanDir ++ (32 :: adjusted)
      else if t.kind = 25 then
        if t.fields.length = 0 then strC "struct {}"
        else
          strC "struct { " ++
            goreflectFieldsStringWith (goreflectTypeStringGo fuel) t.fields ++
            strC " }"
      else if t.kind = 19 then
        strC "func" ++ goreflectSignatureStringWith (goreflectTypeStringGo fuel) t
      else if t.kind = 20 then
        goreflectInterfaceStringWith (goreflectTypeStringGo fuel) t
      else if t.kind = 26 then strC "unsafe.Pointer"
      else goreflectKindString t.kind

def goreflectTypeString (t : RType) : List Nat := goreflectTypeStringGo 32 t

theorem goreflectTypeString_basic_examples :
    goreflectTypeString (goreflectKindType 0) = [] ∧
    goreflectTypeString (goreflectKindType 1) = strC "bool" ∧
    goreflectTypeString (goreflectKindType 2) = strC "int" ∧
    goreflectTypeString (goreflectKindType 24) = strC "string" ∧
    goreflectTypeString (goreflectKindType 26) = strC "unsafe.Pointer" := by decide

theorem goreflectTypeString_named_pkg_examples :
    let named := { (goreflectDefaultType 10) with name := strC "T", pkgPath := strC "example.com/pkg" }
    goreflectTypeString named = strC "pkg.T" ∧
    let locT := { (goreflectDefaultType 10) with name := strC "T" }
    goreflectTypeString locT = strC "T" ∧
    goreflectTypeString (goreflectPointerTo (goreflectKindType 2)) = strC "*int" ∧
    goreflectTypeString (goreflectSliceOf (goreflectKindType 2)) = strC "[]int" ∧
    goreflectTypeString (goreflectArrayOf 12 (goreflectKindType 2)) = strC "[12]int" ∧
    goreflectTypeString (goreflectArrayOf (-1) (goreflectKindType 2)) = strC "[0]int" ∧
    goreflectTypeString (goreflectMapOf (goreflectKindType 24) (goreflectKindType 2)) =
      strC "map[string]int" := by decide

theorem goreflectTypeString_chan_examples :
    goreflectTypeString (goreflectChanOf 0 (goreflectKindType 2)) = strC "chan int" ∧
    goreflectTypeString (goreflectChanOf 1 (goreflectKindType 2)) = strC "chan<- int" ∧
    goreflectTypeString (goreflectChanOf 2 (goreflectKindType 2)) = strC "<-chan int" ∧
    goreflectTypeString (goreflectChanOf 3
      (goreflectChanOf 2 (goreflectKindType 2))) = strC "chan (<-chan int)" ∧
    goreflectTypeString (goreflectChanOf 3
      (goreflectChanOf 1 (goreflectKindType 2))) = strC "chan chan<- int" := by decide

theorem goreflectTypeString_struct_examples :
    goreflectTypeString (goreflectStructOf []) = strC "struct {}" ∧
    goreflectTypeString (goreflectStructOf
      [goreflectMakeField (strC "x") (goreflectKindType 2)]) =
      strC "struct { x int }" ∧
    goreflectTypeString (goreflectStructOf
      [(strC "x", [], strC "json:x", false, 0, goreflectKindType 2)]) =
      strC "struct { x int \"json:x\" }" ∧
    goreflectTypeString (goreflectStructOf
      [([], [], [], true, 0, goreflectKindType 2)]) =
      strC "struct { int }" := by decide

theorem goreflectTypeString_func_interface_examples :
    goreflectTypeString (goreflectFuncOf [] [] false) = strC "func()" ∧
    goreflectTypeString (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] false) =
      strC "func(int) bool" ∧
    goreflectTypeString (goreflectFuncOf [goreflectKindType 2, goreflectKindType 24]
      [goreflectKindType 1, goreflectKindType 2] false) =
      strC "func(int, string) (bool, int)" ∧
    goreflectTypeString (goreflectFuncOf
      [goreflectSliceOf (goreflectKindType 2)] [] true) =
      strC "func(...int)" ∧
    goreflectTypeString (goreflectFuncOf [goreflectKindType 2] [] true) =
      strC "func(...int)" ∧
    goreflectTypeString (goreflectKindType 20) = strC "interface {}" ∧
    goreflectTypeString { (goreflectKindType 20) with methods := [(strC "M", [], goreflectFuncOf [] [] false)] } =
      strC "interface { M() }" ∧
    goreflectTypeString { (goreflectKindType 20) with methods := [(strC "m", strC "example.com/p", goreflectFuncOf [] [] false)] } =
      strC "interface { p.m() }" ∧
    goreflectTypeString { (goreflectKindType 20) with methods := [(strC "M", [], goreflectKindType 2)] } =
      strC "interface { M int }" := by decide

def goreflectTypeName (t : RType) : List Nat :=
  if t.kind = 0 then [] else t.name

theorem goreflectTypeName_examples :
    goreflectTypeName (goreflectKindType 0) = [] ∧
    goreflectTypeName (goreflectKindType 2) = strC "int" ∧
    goreflectTypeName { (goreflectDefaultType 10) with name := strC "T" } = strC "T" := by decide

def goreflectListTypeEqualWith (cmp : RType → RType → Bool) :
    List RType → List RType → Bool
  | [], [] => true
  | x :: xs, y :: ys => cmp x y && goreflectListTypeEqualWith cmp xs ys
  | _, _ => false

def goreflectFieldsIdenticalWith (cmp : RType → RType → Bool) :
    List RField → List RField → Bool
  | [], [] => true
  | f :: fs, g :: gs =>
      decide (rfName f = rfName g) &&
      decide (rfPkg f = rfPkg g) &&
      decide (rfTag f = rfTag g) &&
      decide (rfAnon f = rfAnon g) &&
      cmp (rfTy f) (rfTy g) &&
      goreflectFieldsIdenticalWith cmp fs gs
  | _, _ => false

def goreflectMethodFoundWith (cmp : RType → RType → Bool) (m : RMethod) :
    List RMethod → Bool
  | [] => false
  | m2 :: rest =>
      (decide (m.1 = m2.1) && cmp m.2.2 m2.2.2) ||
        goreflectMethodFoundWith cmp m rest

def goreflectMethodsFoundWith (cmp : RType → RType → Bool) :
    List RMethod → List RMethod → Bool
  | [], _ => true
  | m :: rest, ms => goreflectMethodFoundWith cmp m ms &&
      goreflectMethodsFoundWith cmp rest ms

def goreflectTypeFoundWith (cmp : RType → RType → Bool) (x : RType) :
    List RType → Bool
  | [] => false
  | y :: rest => cmp x y || goreflectTypeFoundWith cmp x rest

def goreflectEmbeddedsFoundWith (cmp : RType → RType → Bool) :
    List RType → List RType → Bool
  | [], _ => true
  | x :: rest, ys => goreflectTypeFoundWith cmp x ys &&
      goreflectEmbeddedsFoundWith cmp rest ys

def goreflectInterfaceIdenticalWith (cmp : RType → RType → Bool) (a b : RType) : Bool :=
  if a.kind = 20 ∧ b.kind = 20 then
    decide (a.methods.length = b.methods.length) &&
    decide (a.embeddeds.length = b.embeddeds.length) &&
    goreflectMethodsFoundWith cmp a.methods b.methods &&
    goreflectEmbeddedsFoundWith cmp a.embeddeds b.embeddeds
  else false

def goreflectTypeIdenticalGo : Nat → RType → RType → Bool
  | 0, _, _ => false
  | fuel + 1, a, b =>
      if a.kind ≠ b.kind then false
      else if decide (a.name ≠ b.name) || decide (a.pkgPath ≠ b.pkgPath) then false
      else if 0 < a.name.length then true
      else if a.kind = 22 ∨ a.kind = 23 then
        goreflectTypeIdenticalGo fuel (goreflectElemOrInvalid a)
          (goreflectElemOrInvalid b)
      else if a.kind = 17 then
        decide (a.len = b.len) &&
        goreflectTypeIdenticalGo fuel (goreflectElemOrInvalid a)
          (goreflectElemOrInvalid b)
      else if a.kind = 21 then
        goreflectTypeIdenticalGo fuel (goreflectKeyOrInvalid a)
          (goreflectKeyOrInvalid b) &&
        goreflectTypeIdenticalGo fuel (goreflectElemOrInvalid a)
          (goreflectElemOrInvalid b)
      else if a.kind = 18 then
        decide (a.chanDir = b.chanDir) &&
        goreflectTypeIdenticalGo fuel (goreflectElemOrInvalid a)
          (goreflectElemOrInvalid b)
      else if a.kind = 25 then
        goreflectFieldsIdenticalWith (goreflectTypeIdenticalGo fuel) a.fields b.fields
      else if a.kind = 19 then
        decide (a.inTypes.length = b.inTypes.length) &&
        decide (a.outTypes.length = b.outTypes.length) &&
        decide (a.variadic = b.variadic) &&
        goreflectListTypeEqualWith (goreflectTypeIdenticalGo fuel) a.inTypes b.inTypes &&
        goreflectListTypeEqualWith (goreflectTypeIdenticalGo fuel) a.outTypes b.outTypes
      else if a.kind = 20 then
        goreflectInterfaceIdenticalWith (goreflectTypeIdenticalGo fuel) a b
      else true

def goreflectTypeIdentical (a b : RType) : Bool := goreflectTypeIdenticalGo 32 a b

theorem goreflectTypeIdentical_examples :
    goreflectTypeIdentical (goreflectKindType 2) (goreflectKindType 2) = true ∧
    goreflectTypeIdentical (goreflectKindType 2) (goreflectKindType 24) = false ∧
    goreflectTypeIdentical (goreflectPointerTo (goreflectKindType 2))
      (goreflectPointerTo (goreflectKindType 2)) = true ∧
    goreflectTypeIdentical (goreflectPointerTo (goreflectKindType 2))
      (goreflectPointerTo (goreflectKindType 24)) = false ∧
    goreflectTypeIdentical (goreflectSliceOf (goreflectKindType 2))
      (goreflectSliceOf (goreflectKindType 2)) = true ∧
    goreflectTypeIdentical (goreflectArrayOf 3 (goreflectKindType 2))
      (goreflectArrayOf 3 (goreflectKindType 2)) = true ∧
    goreflectTypeIdentical (goreflectArrayOf 3 (goreflectKindType 2))
      (goreflectArrayOf 4 (goreflectKindType 2)) = false ∧
    goreflectTypeIdentical (goreflectMapOf (goreflectKindType 24) (goreflectKindType 2))
      (goreflectMapOf (goreflectKindType 24) (goreflectKindType 2)) = true ∧
    goreflectTypeIdentical (goreflectChanOf 1 (goreflectKindType 2))
      (goreflectChanOf 1 (goreflectKindType 2)) = true ∧
    goreflectTypeIdentical (goreflectChanOf 1 (goreflectKindType 2))
      (goreflectChanOf 2 (goreflectKindType 2)) = false ∧
    goreflectTypeIdentical (goreflectStructOf [])
      (goreflectStructOf []) = true ∧
    goreflectTypeIdentical (goreflectStructOf [goreflectMakeField (strC "x") (goreflectKindType 2)])
      (goreflectStructOf [goreflectMakeField (strC "x") (goreflectKindType 2)]) = true ∧
    goreflectTypeIdentical (goreflectStructOf [goreflectMakeField (strC "x") (goreflectKindType 2)])
      (goreflectStructOf [goreflectMakeField (strC "y") (goreflectKindType 2)]) = false ∧
    goreflectTypeIdentical (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] false)
      (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] false) = true ∧
    goreflectTypeIdentical (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] false)
      (goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] true) = false := by decide

theorem goreflectTypeIdentical_named_examples :
    let a := { (goreflectDefaultType 10) with name := strC "T", pkgPath := strC "p" }
    let b := { (goreflectDefaultType 10) with name := strC "T", pkgPath := strC "p", size := 99 }
    goreflectTypeIdentical a b = true ∧
    let c := { (goreflectDefaultType 10) with name := strC "T", pkgPath := strC "q" }
    goreflectTypeIdentical a c = false ∧
    goreflectTypeIdentical (goreflectKindType 0) (goreflectKindType 0) = true := by decide

theorem goreflectTypeIdentical_interface_examples :
    let fa := goreflectFuncOf [] [] false
    let fb := goreflectFuncOf [goreflectKindType 2] [goreflectKindType 1] false
    let i1 := { (goreflectKindType 20) with methods := [(strC "M", [], fa), (strC "N", [], fb)] }
    let i2 := { (goreflectKindType 20) with methods := [(strC "N", [], fb), (strC "M", [], fa)] }
    goreflectTypeIdentical i1 i2 = true ∧
    let i3 := { (goreflectKindType 20) with methods := [(strC "M", [], fa)] }
    goreflectTypeIdentical i1 i3 = false ∧
    let i4 := { (goreflectKindType 20) with methods := [(strC "M", [], fa)], embeddeds := [goreflectKindType 2] }
    let i5 := { (goreflectKindType 20) with methods := [(strC "M", [], fa)], embeddeds := [goreflectKindType 2] }
    goreflectTypeIdentical i4 i5 = true := by decide

def goreflectTypeCanRangeFunc (t : RType) (arity : Nat) : Bool :=
  if t.kind ≠ 19 then false
  else if t.inTypes.length ≠ 1 ∨ t.outTypes.length ≠ 0 then false
  else
    match t.inTypes with
    | [y] =>
        if y.kind ≠ 19 then false
        else if y.inTypes.length ≠ arity ∨ y.outTypes.length ≠ 1 then false
        else
          match y.outTypes with
          | [r] => decide (r.kind = 1 ∧ r.pkgPath = [])
          | _ => false
    | _ => false

theorem goreflectTypeCanRangeFunc_examples :
    let boolT := goreflectKindType 1
    let intT := goreflectKindType 2
    let yield1 := goreflectFuncOf [intT] [boolT] false
    let outer1 := goreflectFuncOf [yield1] [] false
    let yield2 := goreflectFuncOf [intT, intT] [boolT] false
    let outer2 := goreflectFuncOf [yield2] [] false
    goreflectTypeCanRangeFunc outer1 1 = true ∧
    goreflectTypeCanRangeFunc outer2 2 = true ∧
    goreflectTypeCanRangeFunc outer2 1 = false ∧
    goreflectTypeCanRangeFunc intT 1 = false ∧
    let badRes := goreflectFuncOf [intT] [intT] false
    goreflectTypeCanRangeFunc (goreflectFuncOf [badRes] [] false) 1 = false ∧
    let badPkg := { boolT with pkgPath := strC "p" }
    let yBad := goreflectFuncOf [intT] [badPkg] false
    goreflectTypeCanRangeFunc (goreflectFuncOf [yBad] [] false) 1 = false := by decide

def goreflectTypeCanSeq (t : RType) : Bool :=
  if goreflectKindIsInteger t.kind then true
  else if t.kind = 17 ∨ t.kind = 23 ∨ t.kind = 18 ∨ t.kind = 24 ∨ t.kind = 21 then true
  else if t.kind = 19 then goreflectTypeCanRangeFunc t 1
  else if t.kind = 22 then
    match t.elem with
    | some e => decide (e.kind = 17)
    | none => false
  else false

def goreflectTypeCanSeq2 (t : RType) : Bool :=
  if t.kind = 17 ∨ t.kind = 23 ∨ t.kind = 24 ∨ t.kind = 21 then true
  else if t.kind = 19 then goreflectTypeCanRangeFunc t 2
  else if t.kind = 22 then
    match t.elem with
    | some e => decide (e.kind = 17)
    | none => false
  else false

theorem goreflectTypeCanSeq_examples :
    goreflectTypeCanSeq (goreflectKindType 2) = true ∧
    goreflectTypeCanSeq2 (goreflectKindType 2) = false ∧
    goreflectTypeCanSeq (goreflectKindType 17) = true ∧
    goreflectTypeCanSeq2 (goreflectKindType 17) = true ∧
    goreflectTypeCanSeq (goreflectKindType 23) = true ∧
    goreflectTypeCanSeq (goreflectKindType 18) = true ∧
    goreflectTypeCanSeq2 (goreflectKindType 18) = false ∧
    goreflectTypeCanSeq (goreflectKindType 24) = true ∧
    goreflectTypeCanSeq (goreflectKindType 21) = true ∧
    goreflectTypeCanSeq (goreflectPointerTo (goreflectKindType 17)) = true ∧
    goreflectTypeCanSeq (goreflectPointerTo (goreflectKindType 2)) = false ∧
    goreflectTypeCanSeq (goreflectKindType 22) = false ∧
    goreflectTypeCanSeq (goreflectKindType 1) = false ∧
    let boolT := goreflectKindType 1
    let yield1 := goreflectFuncOf [boolT] [boolT] false
    goreflectTypeCanSeq (goreflectFuncOf [yield1] [] false) = true ∧
    let yield2 := goreflectFuncOf [boolT, boolT] [boolT] false
    goreflectTypeCanSeq2 (goreflectFuncOf [yield2] [] false) = true := by decide

def goreflectTypeOverflowInt (t : RType) (x : Int) : Bool :=
  if t.kind = 3 then decide (x < -128 ∨ x > 127)
  else if t.kind = 4 then decide (x < -32768 ∨ x > 32767)
  else if t.kind = 5 then decide (x < -2147483648 ∨ x > 2147483647)
  else false

def goreflectTypeOverflowUint (t : RType) (x : Int) : Bool :=
  if t.kind = 8 then decide (x < 0 ∨ x > 255)
  else if t.kind = 9 then decide (x < 0 ∨ x > 65535)
  else if t.kind = 10 then decide (x < 0 ∨ x > 4294967295)
  else if t.kind = 7 ∨ t.kind = 11 ∨ t.kind = 12 then decide (x < 0)
  else false

theorem goreflectOverflow_examples :
    goreflectTypeOverflowInt (goreflectKindType 3) (-128) = false ∧
    goreflectTypeOverflowInt (goreflectKindType 3) 127 = false ∧
    goreflectTypeOverflowInt (goreflectKindType 3) 128 = true ∧
    goreflectTypeOverflowInt (goreflectKindType 3) (-129) = true ∧
    goreflectTypeOverflowInt (goreflectKindType 4) (-32768) = false ∧
    goreflectTypeOverflowInt (goreflectKindType 4) 32767 = false ∧
    goreflectTypeOverflowInt (goreflectKindType 4) 32768 = true ∧
    goreflectTypeOverflowInt (goreflectKindType 5) 2147483647 = false ∧
    goreflectTypeOverflowInt (goreflectKindType 5) 2147483648 = true ∧
    goreflectTypeOverflowInt (goreflectKindType 2) 2147483648 = false ∧
    goreflectTypeOverflowUint (goreflectKindType 8) 0 = false ∧
    goreflectTypeOverflowUint (goreflectKindType 8) 255 = false ∧
    goreflectTypeOverflowUint (goreflectKindType 8) 256 = true ∧
    goreflectTypeOverflowUint (goreflectKindType 8) (-1) = true ∧
    goreflectTypeOverflowUint (goreflectKindType 9) 65535 = false ∧
    goreflectTypeOverflowUint (goreflectKindType 9) 65536 = true ∧
    goreflectTypeOverflowUint (goreflectKindType 10) 4294967295 = false ∧
    goreflectTypeOverflowUint (goreflectKindType 10) 4294967296 = true ∧
    goreflectTypeOverflowUint (goreflectKindType 7) 0 = false ∧
    goreflectTypeOverflowUint (goreflectKindType 7) (-1) = true ∧
    goreflectTypeOverflowUint (goreflectKindType 2) (-1) = false := by decide

/-! ### Struct-tag lookup and escape decoding model -/

def tagIsBlank (c : Nat) : Bool := decide (c = 32 ∨ c = 9)

def tagDropBlanks : List Nat → List Nat
  | [] => []
  | c :: cs => if tagIsBlank c then tagDropBlanks cs else c :: cs

theorem tagDropBlanks_idempotent (l : List Nat) :
    tagDropBlanks (tagDropBlanks l) = tagDropBlanks l := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    by_cases hc : tagIsBlank c = true
    · simp [tagDropBlanks, hc, ih]
    · have hf : tagIsBlank c = false := by
        cases hb : tagIsBlank c <;> simp_all
      simp [tagDropBlanks, hf]

def tagHexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else none

def tagScalarValid (code : Nat) : Bool :=
  decide (code ≤ 1114111 ∧ ¬ (55296 ≤ code ∧ code ≤ 57343))

def tagTakeHexAcc : Nat → Nat → List Nat → Option (Nat × List Nat)
  | 0, acc, rest => some (acc, rest)
  | _ + 1, _, [] => none
  | k + 1, acc, c :: cs =>
      match tagHexVal c with
      | some v => tagTakeHexAcc k (acc * 16 + v) cs
      | none => none

def tagTakeHex (n : Nat) (rest : List Nat) : Option (Nat × List Nat) :=
  tagTakeHexAcc n 0 rest

def tagTakeOctAcc : Nat → Nat → List Nat → Nat × List Nat
  | 0, acc, rest => (acc, rest)
  | _ + 1, acc, [] => (acc, [])
  | k + 1, acc, c :: cs =>
      if 48 ≤ c ∧ c ≤ 55 then
        tagTakeOctAcc k (acc * 8 + (c - 48)) cs
      else (acc, c :: cs)

structure TagQuotedResult where
  value : List Nat
  rest : List Nat
  valid : Bool
  deriving DecidableEq

def tagSimpleEscape (esc : Nat) : Option Nat :=
  if esc = 97 then some 7
  else if esc = 98 then some 8
  else if esc = 102 then some 12
  else if esc = 110 then some 10
  else if esc = 114 then some 13
  else if esc = 116 then some 9
  else if esc = 118 then some 11
  else if esc = 34 ∨ esc = 92 then some esc
  else none

def parseTagQuotedAux : Nat → List Nat → List Nat → TagQuotedResult
  | 0, _, val => ⟨val, [], false⟩
  | _ + 1, [], val => ⟨val, [], false⟩
  | f + 1, c :: cs, val =>
      if c = 34 then ⟨val, cs, true⟩
      else if c = 92 then
        match cs with
        | [] => ⟨val, [], false⟩
        | esc :: more =>
            match tagSimpleEscape esc with
            | some code => parseTagQuotedAux f more (val ++ [code])
            | none =>
                if esc = 120 then
                  match tagTakeHex 2 more with
                  | some (code, rest) => parseTagQuotedAux f rest (val ++ [code])
                  | none => ⟨val, [], false⟩
                else if esc = 117 then
                  match tagTakeHex 4 more with
                  | some (code, rest) =>
                      if tagScalarValid code = true then
                        parseTagQuotedAux f rest (val ++ [code])
                      else ⟨val, [], false⟩
                  | none => ⟨val, [], false⟩
                else if esc = 85 then
                  match tagTakeHex 8 more with
                  | some (code, rest) =>
                      if tagScalarValid code = true then
                        parseTagQuotedAux f rest (val ++ [code])
                      else ⟨val, [], false⟩
                  | none => ⟨val, [], false⟩
                else if 48 ≤ esc ∧ esc ≤ 55 then
                  let r := tagTakeOctAcc 2 (esc - 48) more
                  if r.1 ≤ 255 then
                    parseTagQuotedAux f r.2 (val ++ [r.1])
                  else ⟨val, [], false⟩
                else ⟨val, [], false⟩
      else if c < 32 ∨ c = 127 then ⟨val, [], false⟩
      else parseTagQuotedAux f cs (val ++ [c])

def parseTagQuoted (input : List Nat) : TagQuotedResult :=
  parseTagQuotedAux input.length input []

def scanTagName : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
      if 32 < c ∧ c ≠ 58 ∧ c ≠ 34 ∧ c ≠ 127 then
        let r := scanTagName cs
        (c :: r.1, r.2)
      else ([], c :: cs)

theorem scanTagName_nil : scanTagName [] = ([], []) := rfl

theorem scanTagName_stops (c : Nat) (cs : List Nat)
    (h : ¬ (32 < c ∧ c ≠ 58 ∧ c ≠ 34 ∧ c ≠ 127)) :
    scanTagName (c :: cs) = ([], c :: cs) := by
  unfold scanTagName
  rw [if_neg h]

theorem scanTagName_plain (c : Nat) (cs : List Nat)
    (h : 32 < c ∧ c ≠ 58 ∧ c ≠ 34 ∧ c ≠ 127) :
    scanTagName (c :: cs) =
      (c :: (scanTagName cs).1, (scanTagName cs).2) := by
  conv =>
    lhs
    unfold scanTagName
  rw [if_pos h]

def parseTagEntries : Nat → List Nat → List Nat → Option (List Nat)
  | 0, _, _ => none
  | f + 1, input, key =>
      let rest0 := tagDropBlanks input
      match rest0 with
      | [] => none
      | c :: cs =>
          let r := scanTagName (c :: cs)
          match r.1 with
          | [] => none
          | name =>
              match r.2 with
              | 58 :: afterColon =>
                  match afterColon with
                  | 34 :: body =>
                      let qr := parseTagQuoted body
                      if qr.valid = true then
                        if name = key then some qr.value
                        else parseTagEntries f qr.rest key
                      else none
                  | _ => none
              | rest => parseTagEntries f rest key

def goreflectStructTagLookup (tag key : List Nat) : Option (List Nat) :=
  parseTagEntries tag.length tag key

def goreflectStructTagGet (tag key : List Nat) : List Nat :=
  match goreflectStructTagLookup tag key with
  | some v => v
  | none => []

theorem parseTagQuoted_empty (val : List Nat) :
    parseTagQuotedAux 0 [] val = ⟨val, [], false⟩ := rfl

theorem parseTagQuoted_closing (val : List Nat) :
    parseTagQuotedAux 1 [34] val = ⟨val, [], true⟩ := rfl

theorem tagHexVal_examples :
    tagHexVal 48 = some 0 ∧ tagHexVal 57 = some 9 ∧
    tagHexVal 97 = some 10 ∧ tagHexVal 102 = some 15 ∧
    tagHexVal 65 = some 10 ∧ tagHexVal 70 = some 15 ∧
    tagHexVal 103 = none ∧ tagHexVal 47 = none := by decide

theorem tagTakeHex_examples :
    tagTakeHex 2 (strC "41") = some (65, []) ∧
    tagTakeHex 4 (strC "0041x") = some (65, [120]) ∧
    tagTakeHex 2 (strC "4g") = none ∧
    tagTakeHex 2 (strC "4") = none := by decide

theorem tagTakeOctAcc_examples :
    tagTakeOctAcc 2 1 (strC "01") = (65, []) ∧
    tagTakeOctAcc 2 1 (strC "0x") = (8, [120]) ∧
    tagTakeOctAcc 2 4 (strC "00") = (256, []) := by decide

theorem parseTagQuoted_examples :
    parseTagQuoted (strC "x\"") = ⟨strC "x", [], true⟩ ∧
    parseTagQuoted (strC "a\\nb\"") = ⟨[97, 10, 98], [], true⟩ ∧
    parseTagQuoted (strC "\\x41z\"") = ⟨[65, 122], [], true⟩ ∧
    parseTagQuoted (strC "\\101z\"") = ⟨[65, 122], [], true⟩ ∧
    parseTagQuoted (strC "\\u0041z\"") = ⟨[65, 122], [], true⟩ ∧
    parseTagQuoted (strC "\\U00000041z\"") = ⟨[65, 122], [], true⟩ ∧
    parseTagQuoted (strC "a\\\"b\"") = ⟨strC "a\"b", [], true⟩ ∧
    parseTagQuoted (strC "a\\\\b\"") = ⟨strC "a\\b", [], true⟩ ∧
    parseTagQuoted (strC "abc") = ⟨strC "abc", [], false⟩ ∧
    parseTagQuoted (strC "abc\\") = ⟨strC "abc", [], false⟩ ∧
    parseTagQuoted (strC "\\q\"") = ⟨[], [], false⟩ ∧
    parseTagQuoted (strC "\\uD800\"") = ⟨[], [], false⟩ ∧
    parseTagQuoted (strC "\\400\"") = ⟨[], [], false⟩ ∧
    parseTagQuoted [10, 34] = ⟨[], [], false⟩ := by decide

theorem goreflectStructTagLookup_examples :
    goreflectStructTagLookup [] (strC "json") = none ∧
    goreflectStructTagLookup (strC "json:\"x\"") (strC "json") = some (strC "x") ∧
    goreflectStructTagLookup (strC "  json:\"x\"\t") (strC "json") =
      some (strC "x") ∧
    goreflectStructTagLookup (strC "json:\"j\" xml:\"x\"") (strC "xml") =
      some (strC "x") ∧
    goreflectStructTagLookup (strC "json:\"j\" xml:\"x\"") (strC "json") =
      some (strC "j") ∧
    goreflectStructTagLookup (strC "a:\"1\" a:\"2\"") (strC "a") =
      some (strC "1") ∧
    goreflectStructTagLookup (strC "json:\"x\"") (strC "xml") = none ∧
    goreflectStructTagLookup (strC "json:x") (strC "json") = none ∧
    goreflectStructTagLookup (strC "json:\"x") (strC "json") = none ∧
    goreflectStructTagLookup (strC "json:\"x\"y") (strC "json") =
      some (strC "x") ∧
    goreflectStructTagLookup (strC "json:\"x\"y") (strC "y") = none := by decide

theorem goreflectStructTagGet_some (tag key v : List Nat)
    (h : goreflectStructTagLookup tag key = some v) :
    goreflectStructTagGet tag key = v := by
  simp [goreflectStructTagGet, h]

theorem goreflectStructTagGet_none (tag key : List Nat)
    (h : goreflectStructTagLookup tag key = none) :
    goreflectStructTagGet tag key = [] := by
  simp [goreflectStructTagGet, h]

end GoReflect


/-! ## Deepening pass: additional deterministic pure-helper contracts (Go2) -/

namespace GoToken

theorem tokenNameL_some_bounds (tok : Int) (n : List Nat)
    (h : tokenNameL tok = some n) : 0 ≤ tok ∧ tok < 89 := by
  unfold tokenNameL at h
  by_cases hr : 0 ≤ tok ∧ tok < 89
  · exact hr
  · simp [hr] at h

theorem tokenPrecedence_nonneg (tok : Int) : 0 ≤ tokenPrecedence tok :=
  (precedence_bounds tok).1

theorem isExportedL_append (a b : List Nat) :
    isExportedL (a ++ b) = if a = [] then isExportedL b else isExportedL a := by
  cases a with
  | nil => simp [isExportedL]
  | cons c rest => simp [isExportedL]

theorem fixOffset_monotone (size x y : Int) (hs : 0 ≤ size) (h : x ≤ y) :
    fixOffset size x ≤ fixOffset size y := by
  unfold fixOffset
  by_cases hx : x < 0 <;> by_cases hy : y < 0 <;>
    by_cases hxs : x > size <;> by_cases hys : y > size <;> simp [hx, hy, hxs, hys] <;> omega

theorem fixOffset_le_size (size offset : Int) (hs : 0 ≤ size) :
    fixOffset size offset ≤ size := (fixOffset_bounds size offset hs).2

theorem linesValidAux_cons_none (size : Nat) (a : Nat) (rest : List Nat) :
    linesValidAux size none (a :: rest) =
      (decide (a < size) && linesValidAux size (some a) rest) := rfl

theorem linesValidAux_cons_some (size : Nat) (p a : Nat) (rest : List Nat) :
    linesValidAux size (some p) (a :: rest) =
      (decide (p < a ∧ a < size) && linesValidAux size (some a) rest) := rfl

theorem linesValidAux_lt_mem (size : Nat) : ∀ (prev : Option Nat) (l : List Nat),
    linesValidAux size prev l = true →
    ∀ (p : Nat), prev = some p → ∀ x ∈ l, p < x := by
  intro prev l
  induction l generalizing prev with
  | nil => intro _ _ _ x hx; cases hx
  | cons a rest ih =>
      intro h p hp x hx
      cases prev with
      | none => cases hp
      | some q =>
          have hq : q = p := Option.some.inj hp
          subst hq
          rw [linesValidAux_cons_some] at h
          simp only [Bool.and_eq_true, decide_eq_true_eq] at h
          rcases List.mem_cons.mp hx with rfl | hmem
          · exact h.1.1
          · have hrest : linesValidAux size (some a) rest = true := h.2
            have hax := ih (some a) hrest a rfl x hmem
            omega

theorem linesValidAux_bound (size : Nat) : ∀ (prev : Option Nat) (l : List Nat),
    linesValidAux size prev l = true → ∀ x ∈ l, x < size := by
  intro prev l
  induction l generalizing prev with
  | nil => intro _ x hx; cases hx
  | cons a rest ih =>
      intro h x hx
      cases prev with
      | none =>
          rw [linesValidAux_cons_none] at h
          simp only [Bool.and_eq_true, decide_eq_true_eq] at h
          rcases List.mem_cons.mp hx with rfl | hmem
          · exact h.1
          · exact ih (some a) h.2 x hmem
      | some q =>
          rw [linesValidAux_cons_some] at h
          simp only [Bool.and_eq_true, decide_eq_true_eq] at h
          rcases List.mem_cons.mp hx with rfl | hmem
          · exact h.1.2
          · exact ih (some a) h.2 x hmem

theorem linesValidAux_pairwise (size : Nat) : ∀ (prev : Option Nat) (l : List Nat),
    linesValidAux size prev l = true → l.Pairwise (· < ·) := by
  intro prev l
  induction l generalizing prev with
  | nil => intro _; simp
  | cons a rest ih =>
      intro h
      cases prev with
      | none =>
          rw [linesValidAux_cons_none] at h
          simp only [Bool.and_eq_true, decide_eq_true_eq] at h
          rw [List.pairwise_cons]
          refine ⟨?_, ih (some a) h.2⟩
          intro x hx
          exact linesValidAux_lt_mem size (some a) rest h.2 a rfl x hx
      | some q =>
          rw [linesValidAux_cons_some] at h
          simp only [Bool.and_eq_true, decide_eq_true_eq] at h
          rw [List.pairwise_cons]
          refine ⟨?_, ih (some a) h.2⟩
          intro x hx
          exact linesValidAux_lt_mem size (some a) rest h.2 a rfl x hx

theorem linesValidAux_of_pairwise (size : Nat) : ∀ (prev : Option Nat) (l : List Nat),
    (match prev with | some p => ∀ x ∈ l, p < x | none => True) →
    l.Pairwise (· < ·) → (∀ x ∈ l, x < size) →
    linesValidAux size prev l = true := by
  intro prev l
  induction l generalizing prev with
  | nil => intro _ _ _; rfl
  | cons a rest ih =>
      intro hprev hp hbound
      rw [List.pairwise_cons] at hp
      have hrestprev : ∀ x ∈ rest, a < x := fun x hx => hp.1 x hx
      have hrestbd : ∀ x ∈ rest, x < size := fun x hx => hbound x (List.mem_cons_of_mem a hx)
      have htail := ih (some a) hrestprev hp.2 hrestbd
      cases prev with
      | none =>
          simp only [linesValidAux, Bool.and_eq_true, decide_eq_true_eq]
          exact ⟨hbound a List.mem_cons_self, htail⟩
      | some p =>
          have hpa : p < a := hprev a List.mem_cons_self
          simp only [linesValidAux, Bool.and_eq_true, decide_eq_true_eq]
          exact ⟨⟨hpa, hbound a List.mem_cons_self⟩, htail⟩

theorem linesValid_iff (size : Nat) (l : List Nat) :
    linesValid size l = true ↔ l.Pairwise (· < ·) ∧ ∀ x ∈ l, x < size := by
  constructor
  · intro h
    exact ⟨linesValidAux_pairwise size none l h, linesValidAux_bound size none l h⟩
  · rintro ⟨hp, hb⟩
    exact linesValidAux_of_pairwise size none l trivial hp hb

theorem linesValid_append_gt (size : Nat) (l : List Nat) (off : Nat)
    (hl : linesValid size l = true)
    (hgt : ∀ x ∈ l, x < off) (hoff : off < size) :
    linesValid size (l ++ [off]) = true := by
  rw [linesValid_iff] at hl ⊢
  refine ⟨?_, ?_⟩
  · rw [List.pairwise_append]
    refine ⟨hl.1, by simp, ?_⟩
    intro a ha b hb
    simp at hb
    subst hb
    exact hgt a ha
  · intro x hx
    rcases List.mem_append.mp hx with hx | hx
    · exact hl.2 x hx
    · simp at hx
      subst hx
      exact hoff

end GoToken

/-! ## Deepening pass: additional deterministic pure-helper contracts (Go2) -/

namespace GoToken

theorem lt_to_last_in (a x : Nat) (l : List Nat)
    (hpair : (a :: l).Pairwise (· < ·)) (hlast : l.getLast? = some x) (hne : l ≠ []) :
    a < x := by
  induction l generalizing a x with
  | nil => exact absurd rfl hne
  | cons b r ih =>
      rw [List.pairwise_cons] at hpair
      cases r with
      | nil =>
          simp only [List.getLast?_singleton, Option.some.injEq] at hlast
          subst hlast
          exact hpair.1 b List.mem_cons_self
      | cons c r' =>
          have h1 : (b :: c :: r').getLast? = some x := by simpa using hlast
          have hbx : b < x := ih b x hpair.2 h1 (by simp)
          have hab : a < b := hpair.1 b List.mem_cons_self
          omega

theorem pairwise_lt_le_last : ∀ (l : List Nat) (p : Nat),
    l.Pairwise (· < ·) → l.getLast? = some p → ∀ x ∈ l, x ≤ p := by
  intro l
  induction l with
  | nil => intro p _ h; simp at h
  | cons a rest ih =>
      intro p hp hlast
      cases rest with
      | nil =>
          simp only [List.getLast?_singleton, Option.some.injEq] at hlast
          subst hlast
          intro x hx
          rcases List.mem_singleton.mp hx with rfl
          exact Nat.le_refl x
      | cons b r =>
          have hp' : (a :: (b :: r)).Pairwise (· < ·) := hp
          have hp2 : (b :: r).Pairwise (· < ·) := (List.pairwise_cons.mp hp').2
          have h1 : (b :: r).getLast? = some p := by simpa using hlast
          have htail : ∀ x ∈ b :: r, x ≤ p := ih p hp2 h1
          intro x hx
          rcases List.mem_cons.mp hx with hx' | hmem
          · rw [hx']
            have hav : a < p := lt_to_last_in a p (b :: r) hp' hlast (by simp)
            omega
          · exact htail x hmem

theorem addLine_keeps_valid (size : Nat) (lines : List Nat) (off : Nat)
    (hl : linesValid size lines = true) :
    linesValid size (addLine size lines off) = true := by
  rw [linesValid_iff] at hl
  unfold addLine
  by_cases hc : (linesLastOk lines off && decide (off < size)) = true
  · rw [if_pos hc]
    have hlast : ∀ p, lines.getLast? = some p → p < off := by
      intro p hp
      unfold linesLastOk at hc
      rw [hp] at hc
      simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
      exact hc.1
    have hoff : off < size := by
      simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
      exact hc.2
    have hgt : ∀ x ∈ lines, x < off := by
      intro x hx
      cases hl2 : lines.getLast? with
      | none =>
          have hlen : lines.length = 0 := by
            cases h : lines.length with
            | zero => rfl
            | succ n =>
                cases lines with
                | nil => simp at h
                | cons a r => simp [List.getLast?] at hl2
          have hnil : lines = [] := List.length_eq_zero_iff.mp hlen
          subst hnil
          cases hx
      | some p =>
          have hle := pairwise_lt_le_last lines p hl.1 hl2 x hx
          have hlt := hlast p hl2
          omega
    exact linesValid_append_gt size lines off (by rw [linesValid_iff]; exact hl) hgt hoff
  · rw [if_neg hc]
    rw [linesValid_iff]
    exact hl

end GoToken

/-! ## Deepening pass, part 2: scanner/scan/version/rand/rand2/quick/embed/iter -/

namespace GoScanner

theorem isDigit_lt_ten (c : Nat) (h : isDigit c = true) : c < 58 := by
  rw [isDigit_iff] at h; omega

theorem isDigit_ge_48 (c : Nat) (h : isDigit c = true) : 48 ≤ c := by
  rw [isDigit_iff] at h; omega

theorem isIdentStart_letter (isLetter : Nat → Bool) (c : Nat)
    (h : isLetter c = true) : isIdentStart isLetter c = true := by
  simp [isIdentStart, h]

theorem isIdentStart_implies_continue (isLetter : Nat → Bool) (c : Nat)
    (h : isIdentStart isLetter c = true) : isIdentContinue isLetter c = true := by
  by_cases hl : isLetter c = true
  · simp [isIdentContinue, hl]
  · unfold isIdentStart at h
    simp [hl] at h
    unfold isIdentContinue
    simp [hl, h]

theorem scanPlus_nil : scanPlus [] = (0, 0) := rfl

theorem scanPlus_other (c : Nat) (rest : List Nat) (h1 : c ≠ 43) (h2 : c ≠ 61) :
    scanPlus (43 :: c :: rest) = (12, 1) := by
  simp [scanPlus, h1, h2]

theorem dedup_nil : dedup [] = [] := rfl

theorem dedupAux_nil (seen : List (List Nat)) : dedupAux seen [] = [] := rfl

end GoScanner

namespace GoScan

theorem goScanModes_values :
    GO_SCAN_IDENTS = 4 ∧ GO_SCAN_INTS = 8 ∧ GO_SCAN_FLOATS = 16 ∧
      GO_SCAN_CHARS = 32 ∧ GO_SCAN_STRINGS = 64 ∧
      GO_SCAN_RAW_STRINGS = 128 ∧ GO_SCAN_COMMENTS = 256 ∧
      GO_SKIP_COMMENTS = 512 ∧ GO_TOKENS = 1012 := by decide

theorem nextPos_newline_fields (line column : Nat) :
    (nextPos line column 10).1 = line + 1 ∧ (nextPos line column 10).2 = 1 := by
  simp [nextPos]

theorem nextPos_other_fields (line column ch : Nat) (h : ch ≠ 10) :
    (nextPos line column ch).1 = line ∧ (nextPos line column ch).2 = column + 1 := by
  simp [nextPos, h]

theorem nextPos_column_le (line column ch : Nat) :
    (nextPos line column ch).2 ≤ column + 1 := by
  unfold nextPos
  by_cases h : ch = 10 <;> simp [h] <;> omega

end GoScan

namespace GoVersion

theorem decimalCmp_le_antisym (a b : List Nat) :
    decimalCmp a b ≤ 0 ↔ decimalCmp b a ≥ 0 := by
  have h := decimalCmp_antisym a b
  rw [h]
  omega

theorem kindRank_nonneg (k : List Nat) : 0 ≤ kindRank k := by
  unfold kindRank
  split <;> omega

theorem kindRank_le_four (k : List Nat) : kindRank k ≤ 4 := by
  unfold kindRank
  split <;> omega

theorem cutIntList_nonempty (l d : List Nat) (k : Nat)
    (h : cutIntList l = some (d, k)) : d ≠ [] := by
  obtain ⟨hd, _⟩ := cutIntList_some_facts l d k h
  rw [hd]
  intro hemp
  have hn := cutIntList_none_iff l
  rw [hemp] at hn
  simp at hn
  rw [hn] at h
  cases h

end GoVersion

namespace GoRand

theorem iota_succ (n : Nat) : iota (n + 1) = iota n ++ [n] := rfl

theorem iota_monotone_length (m n : Nat) (h : m ≤ n) :
    (iota m).length ≤ (iota n).length := by
  rw [iota_length, iota_length]; exact h

theorem permModel_some_iff (n : Int) :
    (permModel n).isSome = true ↔ 0 ≤ n := by
  unfold permModel
  by_cases h : n < 0
  · have hn : ¬ 0 ≤ n := by omega
    simp [h, hn]
  · have h0 : 0 ≤ n := by omega
    simp [h, h0]

theorem intnModel_none_zero (d1 d2 : Nat) :
    intnModel d1 d2 0 = none := by
  unfold intnModel
  simp

theorem intnModel_some_ne_zero (d1 d2 n : Nat) (h : intnModel d1 d2 n = some r) :
    n ≠ 0 := by
  unfold intnModel at h
  by_cases h0 : n = 0
  · simp [h0] at h
  · exact h0

theorem readWordDraws_monotone (a b : Nat) (h : a ≤ b) :
    readWordDraws a ≤ readWordDraws b := by
  unfold readWordDraws
  have : a + 7 ≤ b + 7 := by omega
  exact Nat.div_le_div_right this

theorem readWordDraws_le_add (t : Nat) : readWordDraws t ≤ t + 7 := by
  unfold readWordDraws
  exact Nat.div_le_self _ _

end GoRand

namespace GoRand2

theorem toU64_nonneg (a : Int) (h : 0 ≤ a) : toU64 a = a := by
  unfold toU64
  have hnot : ¬ a < 0 := by omega
  simp [hnot]

theorem toU64_neg (a : Int) (h : a < 0) : toU64 a = a + u64Modulus := by
  simp [toU64, h]

theorem toU64_bound (a : Int) (ha : i64Min ≤ a ∧ a ≤ i64Max) :
    0 ≤ toU64 a ∧ toU64 a < u64Modulus := by
  unfold toU64 u64Modulus i64Min i64Max at *
  by_cases h : a < 0 <;> simp [h] <;> omega

theorem u64Lt_trans (a b c : Int)
    (ha : i64Min ≤ a ∧ a ≤ i64Max) (hb : i64Min ≤ b ∧ b ≤ i64Max)
    (hc : i64Min ≤ c ∧ c ≤ i64Max)
    (hab : u64Lt a b = true) (hbc : u64Lt b c = true) :
    u64Lt a c = true := by
  rw [u64Lt_iff_unsigned a b ha hb] at hab
  rw [u64Lt_iff_unsigned b c hb hc] at hbc
  rw [u64Lt_iff_unsigned a c ha hc]
  omega

theorem u64Lt_trichotomy (a b : Int)
    (ha : i64Min ≤ a ∧ a ≤ i64Max) (hb : i64Min ≤ b ∧ b ≤ i64Max) :
    u64Lt a b = true ∨ toU64 a = toU64 b ∨ u64Lt b a = true := by
  rw [u64Lt_iff_unsigned a b ha hb]
  by_cases h : toU64 a < toU64 b
  · exact Or.inl h
  · by_cases he : toU64 a = toU64 b
    · exact Or.inr (Or.inl he)
    · have hgt : toU64 b < toU64 a := by omega
      rw [u64Lt_iff_unsigned b a hb ha]
      exact Or.inr (Or.inr hgt)

theorem pcgDecode_none_iff (data : List Nat) :
    pcgDecode data = none ↔
      ¬ (data.length = 20 ∧ data.take 4 = strC "pcg:") := by
  unfold pcgDecode
  by_cases h : data.length = 20 ∧ data.take 4 = strC "pcg:"
  · simp [h]
  · simp [h]

theorem refillCounter_fst_le (c : Nat) : (refillCounter c).1 ≤ c + 4 := by
  unfold refillCounter
  by_cases h : c + 4 = 16
  · simp [h]
  · simp [h]

theorem refillCounter_second_iff (c : Nat) :
    (refillCounter c).2 = true ↔ c + 4 = 16 := by
  unfold refillCounter
  by_cases h : c + 4 = 16 <;> simp [h]

theorem refillBufLen_ge_twenty_eight (c : Nat) : 28 ≤ refillBufLen c := by
  unfold refillBufLen
  split <;> omega

theorem refillBufLen_le_thirty_two (c : Nat) : refillBufLen c ≤ 32 := by
  unfold refillBufLen
  split <;> omega

theorem ushrNat_add_one_le (v c : Nat) (h : c < 63) :
    ushrNat v (c + 1) ≤ ushrNat v c := by
  unfold ushrNat
  by_cases h0 : c = 0
  · subst h0
    simp [Nat.div_le_self]
  · have hc1 : ¬ c + 1 = 0 := Nat.succ_ne_zero c
    have h2 : ¬ 64 ≤ c := by omega
    have h3 : ¬ 64 ≤ c + 1 := by omega
    simp only [h0, hc1, h2, h3, ite_false]
    rw [Nat.pow_succ]
    exact Nat.div_le_div_left (a := v) (b := 2 ^ c * 2) (c := 2 ^ c)
      (Nat.le_mul_of_pos_right (2 ^ c) (by decide)) (Nat.pow_pos (by decide))

end GoRand2

namespace GoQuick

theorem quickEqual_symm (a b : QuickVal) : quickEqual a b = quickEqual b a := by
  cases a <;> cases b <;> simp [quickEqual]
  all_goals simp [eq_comm]

end GoQuick

namespace GoEmbed

theorem startsWithL_append_left (a b : List Nat) :
    startsWithL a (a ++ b) = true := by
  unfold startsWithL
  rw [List.take_left]
  exact decide_eq_true rfl

theorem impliedDir_mono (entries : List (List Nat)) (name : List Nat) (e : List Nat) :
    impliedDir entries name = true → impliedDir (entries ++ [e]) name = true := by
  intro h
  unfold impliedDir at h ⊢
  rw [List.any_eq_true] at h ⊢
  obtain ⟨x, hx, hmod⟩ := h
  exact ⟨x, by simp [hx], hmod⟩

theorem findEntry_none_iff (entries : List (List Nat)) (name : List Nat) :
    findEntry entries name = none ↔ name ∉ entries := by
  constructor
  · intro h hmem
    have hs := (findEntry_isSome_iff entries name).mpr hmem
    rw [h] at hs
    simp at hs
  · intro hnot
    cases hf : findEntry entries name with
    | none => rfl
    | some e =>
        have hmem : e = name ∧ name ∈ entries := findEntry_some_eq entries name e hf
        exact absurd hmem.2 hnot

theorem fileRead_chunk_max (offset total maxBytes : Int)
    (h0 : 0 ≤ offset) (h1 : offset ≤ total) (h2 : 0 < maxBytes) :
    (fileRead offset total maxBytes).1 ≤ maxBytes :=
  (fileRead_bounds offset total maxBytes h0 h1 h2).2.2.2

theorem fileRead_never_backwards (offset total maxBytes : Int)
    (h0 : 0 ≤ offset) (h1 : offset ≤ total) (h2 : 0 < maxBytes) :
    offset ≤ (fileRead offset total maxBytes).2 :=
  (fileRead_bounds offset total maxBytes h0 h1 h2).1

end GoEmbed

namespace GoIter

theorem pullNext_some_mem {α : Type} (st : PullState α) (x : α)
    (h : (pullNext st).1 = some x) : x ∈ st.remaining := by
  unfold pullNext at h
  split at h
  · simp at h
  · cases hr : st.remaining with
    | nil => simp [hr] at h
    | cons y ys =>
        simp [hr] at h
        subst h
        simp

theorem pullNext_step_remaining {α : Type} (st : PullState α) (x : α)
    (h : (pullNext st).1 = some x) : (pullNext st).2.remaining = st.remaining.tail := by
  unfold pullNext at h ⊢
  by_cases hs : st.stopped = true
  · simp [hs] at h
  · simp [hs]
    cases hr : st.remaining with
    | nil => simp [hr] at h
    | cons y ys => simp [hr]

theorem drainAux_length_le {α : Type} : ∀ (fuel : Nat) (st : PullState α),
    (drainAux fuel st).1.length ≤ fuel := by
  intro fuel
  induction fuel with
  | zero => intro st; simp [drainAux]
  | succ f ih =>
      intro st
      unfold drainAux
      cases hp : pullNext st with
      | mk o st' =>
          cases o with
          | none => simp
          | some x =>
              simp only [List.length_cons]
              have := ih st'
              omega

end GoIter

/-! ## Deepening pass, part 3: parser/printer/reflect/types/slog/doc/expvar/log/sym/tmpl -/

namespace GoAst

theorem goastIsExported_singleton (c : Nat) :
    goastIsExported [c] = goastIsUpperByte c := by simp [goastIsExported]

theorem goastIsExported_append (a b : List Nat) :
    goastIsExported (a ++ b) = if a = [] then goastIsExported b else goastIsExported a := by
  cases a with
  | nil => simp [goastIsExported]
  | cons c rest => simp [goastIsExported]

theorem goastDropBlank_append_blanks (bs l : List Nat)
    (h : ∀ b ∈ bs, b = 32 ∨ b = 9) :
    goastDropBlank (bs ++ l) = goastDropBlank l := by
  induction bs with
  | nil => rfl
  | cons b bs ih =>
      have hb : b = 32 ∨ b = 9 := h b (by simp)
      have hbs : ∀ x ∈ bs, x = 32 ∨ x = 9 := fun x hx => h x (by simp [hx])
      have hcond : b = 32 ∨ b = 9 := hb
      simp [List.cons_append, goastDropBlank, hcond, ih hbs]

theorem goastScopeInsert_length_ge (os : List ScopeObj) (obj : ScopeObj) :
    os.length ≤ (goastScopeInsert os obj).2.length := by
  induction os with
  | nil => simp [goastScopeInsert]
  | cons o rest ih =>
      unfold goastScopeInsert
      by_cases h : o.name = obj.name
      · simp [h]
      · simp only [h, ite_false, List.length_cons]
        have := ih
        omega

theorem dropDirectiveBlanks_length_le (l : List Nat) :
    (dropDirectiveBlanks l).length ≤ l.length := by
  induction l with
  | nil => simp [dropDirectiveBlanks]
  | cons c cs ih =>
      unfold dropDirectiveBlanks
      by_cases hc : isDirectiveBlank c = true
      · simp only [hc, ite_true]
        simp only [List.length_cons]
        omega
      · have hf : isDirectiveBlank c = false := by
          cases hb : isDirectiveBlank c <;> simp_all
        simp [hf]

end GoAst

namespace GoParser

theorem parserAdvance_tokens_preserved (st : ParserStateModel) :
    (parserAdvance st).2.tokens = st.tokens := by
  unfold parserAdvance
  split <;> rfl

theorem parserAdvance_failed_preserved (st : ParserStateModel) :
    (parserAdvance st).2.failed = st.failed ∧
    (parserAdvance st).2.message = st.message := by
  unfold parserAdvance
  split <;> simp

theorem parserFail_idempotent (st : ParserStateModel) (m1 m2 : List Nat) :
    parserFail (parserFail st m1) m2 = parserFail st m1 := by
  unfold parserFail
  split <;> simp

theorem parserFail_message_after_fail (st : ParserStateModel) (m1 m2 : List Nat)
    (h : st.failed = false) :
    (parserFail (parserFail st m1) m2).message = m1 := by
  simp [parserFail, h]

theorem parserTokAt_eof_default (st : ParserStateModel) (offset : Nat)
    (h : st.index + offset < st.tokens.length) :
    parserTokAt st offset = st.tokens[st.index + offset].tok :=
  parserTokAt_in_bounds st offset h

end GoParser

namespace GoPrinter

theorem printRepeatList_zero (unit : List Nat) :
    printRepeatList unit 0 = [] := rfl

theorem printRepeatList_succ (unit : List Nat) (n : Nat) :
    printRepeatList unit (n + 1) = unit ++ printRepeatList unit n := rfl

theorem printRepeatList_length_le_zero (unit : List Nat) (n : Nat)
    (h : unit = []) : printRepeatList unit n = [] := by
  subst h
  induction n with
  | zero => rfl
  | succ n ih => simp [printRepeatList, ih]

theorem printUnit_length (config : PrinterConfigModel) :
    (printUnit config).length = if printUsesSpaces config.mode then
      (if config.tabwidth = 0 then 8 else config.tabwidth) else 1 := by
  unfold printUnit
  by_cases hw : config.tabwidth = 0 <;> by_cases hm : printUsesSpaces config.mode = true
  · simp [hw, hm, repeatByte_length]
  · simp [hw, hm, repeatByte_length]
  · simp [hw, hm, repeatByte_length]
  · simp [hw, hm]

theorem printExprList_cons_nil (printOne : List Nat → List Nat) (x : List Nat) :
    printExprList printOne [x] = printOne x := rfl

end GoPrinter

namespace GoSlogTest

theorem slogCheckLoop_nil (kind : List Nat) (lineOk : List Nat → Bool) :
    slogCheckLoop kind lineOk [] = .ok := rfl

theorem slogCheckLoop_cons_bad_kind (kind : List Nat) (lineOk : List Nat → Bool)
    (line : List Nat) (rest : List (List Nat))
    (h : ¬ (kind = strC "json" ∨ kind = strC "text")) :
    slogCheckLoop kind lineOk (line :: rest) = .badInput := by
  have h1 : kind ≠ strC "json" := fun e => h (Or.inl e)
  have h2 : kind ≠ strC "text" := fun e => h (Or.inr e)
  simp [slogCheckLoop, h1, h2]

theorem slogCheckLoop_cons_text_ok (lineOk : List Nat → Bool)
    (line : List Nat) (rest : List (List Nat))
    (h : lineOk line = true) :
    slogCheckLoop (strC "text") lineOk (line :: rest) =
      slogCheckLoop (strC "text") lineOk rest := by
  have hne : strC "text" ≠ strC "json" := by decide
  simp [slogCheckLoop, hne, h]

theorem slogCheckLoop_cons_text_bad (lineOk : List Nat → Bool)
    (line : List Nat) (rest : List (List Nat))
    (h : lineOk line = false) :
    slogCheckLoop (strC "text") lineOk (line :: rest) = .badData := by
  have hne : strC "text" ≠ strC "json" := by decide
  simp [slogCheckLoop, hne, h]

theorem slogCheckLoop_ok_forall_lines (kind : List Nat) (lineOk : List Nat → Bool)
    (hkind : kind = strC "json" ∨ kind = strC "text") :
    ∀ lines : List (List Nat),
      (∀ l ∈ lines, lineOk l = true) → slogCheckLoop kind lineOk lines = .ok := by
  intro lines
  induction lines with
  | nil => intro _; rfl
  | cons line rest ih =>
      intro hall
      have hl : lineOk line = true := hall line List.mem_cons_self
      have hrest : ∀ l ∈ rest, lineOk l = true :=
        fun l hl' => hall l (List.mem_cons_of_mem line hl')
      cases hkind with
      | inl hj =>
          subst hj
          simp [slogCheckLoop, hl, ih hrest]
      | inr ht =>
          subst ht
          rw [slogCheckLoop_cons_text_ok lineOk line rest hl]
          exact ih hrest

end GoSlogTest

namespace GoDoc

theorem godocStringsContains_append (xs ys : List (List Nat)) (v : List Nat) :
    godocStringsContains (xs ++ ys) v =
      (godocStringsContains xs v || godocStringsContains ys v) := by
  induction xs with
  | nil => simp [godocStringsContains]
  | cons x rest ih =>
      rw [List.cons_append]
      simp only [godocStringsContains]
      by_cases h : x = v
      · subst h
        simp
      · have hf : ¬ (x = v) := h
        rw [if_neg hf, if_neg hf]
        rw [ih]

theorem godocPredeclared_inventory :
    godocPredeclaredTypes.length = 22 ∧
    godocPredeclaredFuncs.length = 18 ∧
    godocPredeclaredConsts.length = 4 := by decide

theorem godocPredeclaredTypes_examples :
    strC "int" ∈ godocPredeclaredTypes ∧
    strC "append" ∈ godocPredeclaredFuncs ∧
    strC "nil" ∈ godocPredeclaredConsts ∧
    strC "foo" ∉ godocPredeclaredTypes := by decide

end GoDoc

/-! ## Deepening pass, part 4: additional expvar/log/sym/tmpl/rand/token helpers -/

namespace GoExpvar

theorem goexpvarAllValid_append (a b : List Nat) :
    goexpvarAllValid (a ++ b) = (goexpvarAllValid a && goexpvarAllValid b) := by
  induction a with
  | nil => simp [goexpvarAllValid]
  | cons c rest ih =>
      simp only [List.cons_append, goexpvarAllValid, ih, Bool.and_assoc]

theorem goexpvarQuoteByte_quote : goexpvarQuoteByte 34 = [92, 34] := by decide

theorem goexpvarQuoteByte_backslash : goexpvarQuoteByte 92 = [92, 92] := by decide

theorem goexpvarQuoteByte_control (c : Nat) (h : c < 32)
    (h34 : c ≠ 34) (h92 : c ≠ 92) (h10 : c ≠ 10) (h13 : c ≠ 13)
    (h9 : c ≠ 9) (h8 : c ≠ 8) (h12 : c ≠ 12) :
    goexpvarQuoteByte c =
      [92, 117, 48, 48, goexpvarDigitChar (c / 16), goexpvarDigitChar (c % 16)] := by
  unfold goexpvarQuoteByte
  simp [h34, h92, h10, h13, h9, h8, h12, h]

theorem goexpvarStoreAllocId_strict (s : ExpStore) :
    s.nextId < (goexpvarStoreAllocId s).2.nextId := by
  unfold goexpvarStoreAllocId; simp

end GoExpvar

namespace GoLog

theorem quoteChar_plain (c : Nat) (h : c ≠ 34 ∧ c ≠ 92 ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 9) :
    quoteChar c = [c] := by
  unfold quoteChar
  obtain ⟨h1, h2, h3, h4, h5⟩ := h
  simp [h1, h2, h3, h4, h5]

theorem quoteBody_nil : quoteBody [] = [] := rfl

theorem quoteBody_cons_plain (c : Nat) (rest : List Nat)
    (h : c ≠ 34 ∧ c ≠ 92 ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 9) :
    quoteBody (c :: rest) = c :: quoteBody rest := by
  simp [quoteBody, quoteChar_plain c h]

theorem ensureNewline_length (l : List Nat) :
    l.length ≤ (ensureNewline l).length := by
  unfold ensureNewline
  by_cases h : l = [] ∨ l.getLast? ≠ some 10
  · rw [if_pos h]
    simp
  · rw [if_neg h]
    exact Nat.le_refl _

theorem ensureNewline_preserves_prefix (l : List Nat) :
    List.take l.length (ensureNewline l) = l := by
  unfold ensureNewline
  by_cases h : l = [] ∨ l.getLast? ≠ some 10
  · rw [if_pos h]
    rw [List.take_left]
  · rw [if_neg h]
    exact List.take_length

theorem sprintln_length (a b : List Nat) :
    (sprintlnL [a, b]).length = a.length + 1 + b.length := by
  unfold sprintlnL
  change (a ++ [32] ++ b).length = a.length + 1 + b.length
  simp only [List.length_append, List.length_singleton]

end GoLog

namespace GoSym

theorem gosymCStringFrom_nil : gosymCStringFrom [] = [] := rfl

theorem gosymCStringFrom_prefix (pref : List Nat) (rest : List Nat) (h : 0 ∉ pref) :
    gosymCStringFrom (pref ++ 0 :: rest) = pref := by
  induction pref with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 0 := fun e => h (by simp [e])
      have hr : 0 ∉ cs := fun e => h (by simp [e])
      simp [gosymCStringFrom, hc, ih hr]

theorem gosymIndexOfAux_cons_eq (target base : Nat) (rest : List Nat) :
    gosymIndexOfAux target base (target :: rest) = Int.ofNat base := by
  simp [gosymIndexOfAux]

theorem gosymU8_cons (c : Nat) (rest : List Nat) :
    gosymU8 (c :: rest) 0 = c % 256 := by
  unfold gosymU8
  have hnot : ¬ (0 : Int) < 0 := by omega
  simp [hnot, gosymGetNat]

theorem gosymMagicVersion_symm (a b : Nat) :
    gosymMagicVersion a b = gosymMagicVersion b a := by
  unfold gosymMagicVersion
  by_cases h1 : a = 4294967291
  · subst h1
    by_cases h2 : b = 4294967291 <;> simp [h2]
  · by_cases h2 : b = 4294967291
    · subst h2; simp [h1]
    · by_cases h3 : a = 4294967290
      · subst h3
        by_cases h4 : b = 4294967290 <;> simp [h4]
      · by_cases h4 : b = 4294967290
        · subst h4; simp [h3]
        · by_cases h5 : a = 4294967280
          · subst h5
            by_cases h6 : b = 4294967280 <;> simp [h6]
          · by_cases h6 : b = 4294967280
            · subst h6; simp [h5]
            · by_cases h7 : a = 4294967281
              · subst h7
                by_cases h8 : b = 4294967281 <;> simp [h8]
              · by_cases h8 : b = 4294967281
                · subst h8; simp [h7]
                · simp [h1, h2, h3, h4, h5, h6, h7, h8]

end GoSym

namespace GoTmpl

theorem tmplFirstWord_append (a b : List Nat)
    (hall : ∀ c ∈ a, tmplIsWordSep c = false) :
    tmplFirstWord (a ++ b) = a ++ tmplFirstWord b := by
  induction a with
  | nil => rfl
  | cons c rest ih =>
      have hc : tmplIsWordSep c = false := hall c List.mem_cons_self
      have hr : ∀ x ∈ rest, tmplIsWordSep x = false :=
        fun x hx => hall x (List.mem_cons_of_mem c hx)
      simp only [List.cons_append, tmplFirstWord]
      rw [if_neg (by simp [hc])]
      congr 1
      exact ih hr

theorem tmplUnescape_append_no_backslash (a b : List Nat) (h : 92 ∉ a) :
    tmplUnescape (a ++ b) = a ++ tmplUnescape b := by
  induction a with
  | nil => rfl
  | cons c rest ih =>
      have hc : c ≠ 92 := fun e => h (by simp [e])
      have hr : 92 ∉ rest := fun e => h (by simp [e])
      simp [List.cons_append, tmplUnescape, hc, ih hr]

theorem tmplUnquote_nil : tmplUnquote [] = [] := rfl

theorem tmplTruth_listV_nil : tmplTruth (.listV []) = false := by decide

theorem tmplTruth_fieldsV_nil : tmplTruth (.fieldsV []) = false := by decide

theorem tmplTruth_none_not : ¬ tmplTruth TVal.none = true := by decide

theorem tmplHtmlByte_plain (c : Nat)
    (h1 : c ≠ 38) (h2 : c ≠ 60) (h3 : c ≠ 62) (h4 : c ≠ 34) (h5 : c ≠ 39) :
    tmplHtmlByte c = [c] := by
  unfold tmplHtmlByte
  simp [h1, h2, h3, h4, h5]

end GoTmpl

namespace GoRand2

theorem pcgEncode_head_prefix (hi lo : Nat) :
    (pcgEncode hi lo).take 4 = strC "pcg:" := by
  unfold pcgEncode
  simp [strC]

theorem appendU64LE_append_lt (v : Nat) (b : Nat) (h : b ∈ appendU64LE v) : b < 256 :=
  appendU64LE_bytes_lt v b h

end GoRand2

namespace GoQuick

theorem quickMaxCount_ge_one (m : Int) (sp : Bool) (s : Int) :
    1 ≤ quickMaxCount m sp s := by
  have h := quickMaxCount_positive m sp s
  omega

theorem intRepr_zero : intRepr 0 = [48] := by decide

theorem quickEqual_other_iff (a b : List Nat) :
    quickEqual (.other a) (.other b) = true ↔ a = b := by
  simp [quickEqual]

end GoQuick

/-! ## Deepening pass, part 5: types/reflect/doc/sym/tmpl helper contracts -/

namespace GoTypes

theorem gotypesBasicInfo_zero_for_unknown (k : Nat) (h : 26 ≤ k) :
    gotypesBasicInfo k = 0 := by
  unfold gotypesBasicInfo
  have hnil : gotypesBasicInfos[k]? = none := by
    apply List.getElem?_eq_none
    have hl : gotypesBasicInfos.length = 26 := by decide
    rw [hl]; omega
  rw [hnil]

theorem gotypesClampAlign_le_max (sz : Sizes) (a : Nat) (h : 1 ≤ sz.maxAlign) :
    gotypesClampAlign sz a ≤ sz.maxAlign := by
  unfold gotypesClampAlign
  dsimp only
  by_cases ha : a < 1
  · simp only [ha, ite_true]
    split <;> omega
  · simp only [ha, ite_false]
    split <;> omega

theorem gotypesClampAlign_ge_one (sz : Sizes) (a : Nat) (h : 1 ≤ sz.maxAlign) :
    1 ≤ gotypesClampAlign sz a := by
  unfold gotypesClampAlign
  dsimp only
  by_cases ha : a < 1
  · simp only [ha, ite_true]
    split
    · omega
    · rename_i h2
      simp
  · simp only [ha, ite_false]
    split
    · omega
    · rename_i h2
      omega

theorem gotypesDefaultSizes_maxAlign : gotypesDefaultSizes.maxAlign = 8 := by
  decide

theorem gotypesSizesFor_386_fields :
    (gotypesSizesFor (strC "386")).word = 4 ∧
    (gotypesSizesFor (strC "386")).maxAlign = 4 := by decide

theorem gotypesId_nil_name (path : List Nat) :
    gotypesId [] path = (if path = [] then [] else path ++ [46]) := by
  unfold gotypesId
  by_cases h : path = []
  · simp [h]
  · simp [h]

theorem gotypesIdentical_basic_eq (a b : Nat) :
    gotypesIdentical (gotypesBasicTy a) (gotypesBasicTy b) = decide (a = b) :=
  gotypesIdentical_basic a _ b _

end GoTypes

namespace GoReflect

theorem goreflectKindIsInteger_ge_two (k : Int)
    (h : goreflectKindIsInteger k = true) : 2 ≤ k :=
  (goreflectKindIsInteger_iff k).mp h |>.1

theorem goreflectKindIsInteger_le_twelve (k : Int)
    (h : goreflectKindIsInteger k = true) : k ≤ 12 :=
  (goreflectKindIsInteger_iff k).mp h |>.2

theorem goreflectKindIsFloat_disjunction (k : Int)
    (h : goreflectKindIsFloat k = true) : k = 13 ∨ k = 14 :=
  (goreflectKindIsFloat_iff k).mp h

theorem goreflectFieldAlign_zero_eq_one (a : Nat) (h : a < 1) :
    goreflectFieldAlign { (goreflectDefaultType 0) with align := a } = 1 := by
  unfold goreflectFieldAlign
  have h0 : a = 0 := by omega
  simp [h0]

theorem goreflectAlignUp_zero_left (a : Nat) : goreflectAlignUp 0 a = 0 := by
  unfold goreflectAlignUp
  cases a with
  | zero => rfl
  | succ k =>
      have h : k < k + 1 := Nat.lt_succ_self k
      simp [Nat.div_eq_of_lt h]

theorem goreflectStructOf_fields_length_eq (fields : List RField) :
    (goreflectStructOf fields).fields.length = fields.length :=
  goreflectStructOf_fields_length fields

theorem goreflectPointerTo_kind (elem : RType) :
    (goreflectPointerTo elem).kind = 22 := by
  simp [goreflectPointerTo, goreflectKindType, goreflectDefaultType]

theorem goreflectSliceOf_kind (elem : RType) :
    (goreflectSliceOf elem).kind = 23 := by
  simp [goreflectSliceOf, goreflectKindType, goreflectDefaultType]

theorem goreflectArrayOf_kind (len : Int) (elem : RType) :
    (goreflectArrayOf len elem).kind = 17 := by
  simp [goreflectArrayOf, goreflectKindType, goreflectDefaultType]

theorem goreflectMapOf_kind (key elem : RType) :
    (goreflectMapOf key elem).kind = 21 := by
  simp [goreflectMapOf, goreflectKindType, goreflectDefaultType]

theorem goreflectChanOf_kind (dir : Int) (elem : RType) :
    (goreflectChanOf dir elem).kind = 18 := by
  simp [goreflectChanOf, goreflectKindType, goreflectDefaultType]

end GoReflect

namespace GoDoc

theorem godocUnquote_double_append (mid : List Nat) :
    godocUnquote (34 :: (mid ++ [34])) = mid := godocUnquote_double mid

theorem godocBaseTypeName_plain_not_star (recv : List Nat)
    (hstar : recv.head? ≠ some 42) (hb : 91 ∉ recv) :
    godocBaseTypeName recv = recv := godocBaseTypeName_plain recv hstar hb

theorem godocSynopsisCore_illegal_prefix_returns_nil (s : List Nat)
    (h : godocHasIllegalPrefix s = true) :
    godocSynopsisCore s = [] := by
  simp [godocSynopsisCore, h]

theorem godocAsciiLowerByte_lower (c : Nat) (h1 : 97 ≤ c) (h2 : c ≤ 122) :
    godocAsciiLowerByte c = c := by
  unfold godocAsciiLowerByte
  have hnot : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
  simp [hnot]

theorem godocAsciiLowerByte_upper (c : Nat) (h1 : 65 ≤ c) (h2 : c ≤ 90) :
    godocAsciiLowerByte c = c + 32 := by
  unfold godocAsciiLowerByte
  simp [h1, h2]

theorem godocAsciiLower_append (a b : List Nat) :
    godocAsciiLower (a ++ b) = godocAsciiLower a ++ godocAsciiLower b := by
  simp [godocAsciiLower, List.map_append]

end GoDoc

namespace GoSym

theorem gosymU8_mod_bound (data : List Nat) (offset : Int) :
    gosymU8 data offset < 256 := gosymU8_lt_256 data offset

theorem gosymWord_ne4 (data : List Nat) (offset : Int) (ptrSize : Nat)
    (little : Bool) (h : ptrSize ≠ 4) :
    gosymWord data offset ptrSize little = gosymU64 data offset little :=
  gosymWord_other_ptr data offset ptrSize little h

theorem gosymGetNat_zero_cons (c : Nat) (rest : List Nat) :
    gosymGetNat (c :: rest) 0 = c := rfl

theorem gosymGetNat_nil_zero (k : Nat) : gosymGetNat [] k = 0 := by
  cases k <;> rfl

theorem gosymSubstring_full_start0 (text : List Nat) :
    gosymSubstring text 0 text.length = text := gosymSubstring_full text

end GoSym

namespace GoTmpl

theorem tmplUnescape_nil_eq : tmplUnescape [] = [] := rfl

theorem tmplUnescape_unknown_escape (c : Nat) (rest : List Nat)
    (h : c ≠ 110 ∧ c ≠ 116 ∧ c ≠ 114 ∧ c ≠ 34 ∧ c ≠ 92) :
    tmplUnescape (92 :: c :: rest) = c :: tmplUnescape rest := by
  obtain ⟨h1, h2, h3, h4, h5⟩ := h
  show (if c = 110 then [10]
     else if c = 116 then [9]
     else if c = 114 then [13]
     else if c = 34 then [34]
     else if c = 92 then [92]
     else [c]) ++ tmplUnescape rest = c :: tmplUnescape rest
  rw [if_neg h1, if_neg h2, if_neg h3, if_neg h4, if_neg h5]
  rfl

theorem tmplUnescape_newline_char_eq :
    tmplUnescape [92, 110] = [10] := by decide

theorem tmplSplitCommands_nil_eq : tmplSplitCommands [] = [[]] := rfl

theorem tmplSplitArgs_nil_eq : tmplSplitArgs [] = [] := rfl

theorem tmplParseInt_plus_sign : tmplParseInt (strC "+5") = 5 := by decide

theorem tmplParseInt_lone_minus : tmplParseInt (strC "-") = 0 := by decide

end GoTmpl

end XDesign.Stdlib.CompatGo2
