/-
  XDesign.Stdlib.CompatZigMoreI
  -----------------------------
  Lean 4 models and machine-checked contracts for complementary pure subsets
  of two stdlib/ext/compat-zig modules:

    * `stdlib/ext/compat-zig/zigast.x`  — tokenizer/scanner predicates,
      keyword/operator metadata, whitespace/comment rules, source locations,
      delimiter balance and AST index/offset type helpers
    * `stdlib/ext/compat-zig/zigio3.x`  — remaining pure adapter corners not
      covered by `StdlibIO2`: ANSI/TTY sniffing, file-update/atomic control
      flow, timeout/host wrappers, stream-control constants, errno/argv0/path
      identity helpers and metadata accessors

  Conventions
  * Text and token tags are `List Nat` code units (`Str`); `S "..."` maps a
    Lean literal to code units.
  * Source `integer` values used as positions, offsets or sentinels are `Int`
    where negatives matter (character codes, source offsets, node/token index
    and offset wrappers, error offsets) and `Nat` for lengths, indices and
    scan positions after clamping to nonnegative values.
  * Mutable loops are represented structurally/functionally.  `zigast.x` is
    standalone here (`import Init`) and no other XDesign file is imported or
    modified.
  * No `sorry`, `admit`, custom `axiom` or `native_decide`.  Concrete finite
    tables use kernel `decide`; branch reasoning uses `by_cases` with
    `ite_eq_left`/`ite_eq_right` and `omega`.  `List.set` and `split_ifs` are
    not used.
-/
import Init

set_option maxRecDepth 200000
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatZigMoreI

abbrev Str := List Nat
abbrev Bytes := List Nat

def S (s : String) : Str := s.toList.map Char.toNat

/-! ## zigast.x — character classes and keyword table -/

def identStartCode (code : Int) : Bool :=
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code == 95

def identContinueCode (code : Int) : Bool :=
  identStartCode code || (code >= 48 && code <= 57)

def spaceCodeI (code : Int) : Bool :=
  code == 32 || code == 10 || code == 13 || code == 9

def spaceCode (c : Nat) : Bool := spaceCodeI (c : Int)

theorem identCode_laws :
    (∀ code : Int, identStartCode code = true ↔
      (65 ≤ code ∧ code ≤ 90) ∨ (97 ≤ code ∧ code ≤ 122) ∨ code = 95) ∧
    (∀ code : Int, identContinueCode code = true ↔
      identStartCode code = true ∨ (48 ≤ code ∧ code ≤ 57)) ∧
    identStartCode 65 = true ∧ identStartCode 90 = true ∧
    identStartCode 97 = true ∧ identStartCode 122 = true ∧
    identStartCode 95 = true ∧ identStartCode 64 = false ∧
    identStartCode 91 = false ∧ identStartCode 96 = false ∧
    identStartCode 123 = false ∧ identStartCode 48 = false ∧
    identContinueCode 48 = true ∧ identContinueCode 57 = true ∧
    identContinueCode 58 = false ∧ identContinueCode 47 = false ∧
    (∀ code : Int, spaceCodeI code = true ↔
      code = 32 ∨ code = 10 ∨ code = 13 ∨ code = 9) := by
  have hsI : ∀ code : Int, spaceCodeI code = true ↔
      code = 32 ∨ code = 10 ∨ code = 13 ∨ code = 9 := by
    intro code
    unfold spaceCodeI
    simp [beq_iff_eq, or_assoc]
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, hsI⟩
  · intro code
    unfold identStartCode
    simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
      beq_iff_eq]
    omega
  · intro code
    unfold identContinueCode
    simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq]

def isDigitChar (code : Int) : Bool :=
  (code >= 48 && code <= 57) || code == 95 ||
  (code >= 65 && code <= 90 && code != 69 && code != 80) ||
  (code >= 97 && code <= 122 && code != 101 && code != 112)

theorem digitChar_laws :
    (∀ code : Int, isDigitChar code = true ↔
      (48 ≤ code ∧ code ≤ 57) ∨ code = 95 ∨
      (65 ≤ code ∧ code ≤ 90 ∧ code ≠ 69 ∧ code ≠ 80) ∨
      (97 ≤ code ∧ code ≤ 122 ∧ code ≠ 101 ∧ code ≠ 112)) ∧
    isDigitChar 48 = true ∧ isDigitChar 57 = true ∧
    isDigitChar 95 = true ∧ isDigitChar 65 = true ∧
    isDigitChar 90 = true ∧ isDigitChar 97 = true ∧
    isDigitChar 122 = true ∧ isDigitChar 47 = false ∧
    isDigitChar 58 = false ∧ isDigitChar 69 = false ∧
    isDigitChar 80 = false ∧ isDigitChar 101 = false ∧
    isDigitChar 112 = false := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  intro code
  unfold isDigitChar
  simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
    beq_iff_eq, bne_iff_ne]
  omega

/-- Model of `zigast_parse_utf8_range` on a leading character code:
    `low ≤ code ≤ high`.  The twelve source wrappers are the concrete ranges
    proved in `utf8RangePredicates_laws`. -/
def utf8Range (code low high : Int) : Bool :=
  code >= low && code <= high

def ox80_8F (code : Int) : Bool := utf8Range code 128 143
def ox80_9F (code : Int) : Bool := utf8Range code 128 159
def ox80_BF (code : Int) : Bool := utf8Range code 128 191
def ox90_BF (code : Int) : Bool := utf8Range code 144 191
def oxA0_BF (code : Int) : Bool := utf8Range code 160 191
def oxC2_DF (code : Int) : Bool := utf8Range code 194 223
def oxE0 (code : Int) : Bool := utf8Range code 224 224
def oxE1_EC (code : Int) : Bool := utf8Range code 225 236
def oxED (code : Int) : Bool := utf8Range code 237 237
def oxEE_EF (code : Int) : Bool := utf8Range code 238 239
def oxF0 (code : Int) : Bool := utf8Range code 240 240
def oxF1_F3 (code : Int) : Bool := utf8Range code 241 243
def oxF4 (code : Int) : Bool := utf8Range code 244 244

theorem utf8RangePredicates_laws :
    (∀ code low high : Int,
      utf8Range code low high = true ↔ low ≤ code ∧ code ≤ high) ∧
    (∀ code : Int, ox80_8F code = true → ox80_9F code = true) ∧
    (∀ code : Int, ox80_9F code = true → ox80_BF code = true) ∧
    (∀ code : Int, ox80_8F code = true → ox90_BF code = true → False) ∧
    (∀ code : Int, ox80_BF code = true ↔ ox80_8F code = true ∨ ox90_BF code = true) ∧
    ox80_8F 128 = true ∧ ox80_8F 143 = true ∧ ox80_8F 144 = false ∧
    ox90_BF 144 = true ∧ ox90_BF 191 = true ∧ ox90_BF 128 = false ∧
    oxC2_DF 194 = true ∧ oxC2_DF 223 = true ∧ oxC2_DF 193 = false ∧
    oxE0 224 = true ∧ oxED 237 = true ∧ oxEE_EF 239 = true ∧
    oxF0 240 = true ∧ oxF1_F3 243 = true ∧ oxF4 244 = true ∧
    oxF4 245 = false := by
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide⟩
  · intro code low high
    unfold utf8Range
    simp only [Bool.and_eq_true, decide_eq_true_eq]
  · intro code h
    unfold ox80_8F at h
    unfold ox80_9F
    unfold utf8Range at h ⊢
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h ⊢
    omega
  · intro code h
    unfold ox80_9F at h
    unfold ox80_BF
    unfold utf8Range at h ⊢
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h ⊢
    omega
  · intro code h1 h2
    unfold ox80_8F at h1
    unfold ox90_BF at h2
    unfold utf8Range at h1 h2
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h1 h2
    omega
  · intro code
    unfold ox80_BF ox80_8F ox90_BF utf8Range
    simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq]
    constructor
    · intro h
      by_cases hlt : code ≤ 143
      · left; omega
      · right; omega
    · rintro (h | h) <;> omega

/-- The 46 Zig keywords recognized by `zigast_keyword_tag`, in source order. -/
def kwList : List Str :=
  [S "addrspace", S "align", S "allowzero", S "and", S "anyframe",
   S "anytype", S "asm", S "break", S "callconv", S "catch",
   S "comptime", S "const", S "continue", S "defer", S "else",
   S "enum", S "errdefer", S "error", S "export", S "extern",
   S "fn", S "for", S "if", S "inline", S "linksection",
   S "noalias", S "noinline", S "nosuspend", S "opaque", S "or",
   S "orelse", S "packed", S "pub", S "resume", S "return",
   S "struct", S "suspend", S "switch", S "test", S "threadlocal",
   S "try", S "union", S "unreachable", S "var", S "volatile",
   S "while"]

def isKeywordText (text : Str) : Bool := decide (text ∈ kwList)

def zigastKeywordTag (text : Str) : Str :=
  if isKeywordText text then S "keyword_" ++ text else S "identifier"

def zigastIsKeywordText (text : Str) : Bool :=
  zigastKeywordTag text != S "identifier"

theorem keywordTag_laws :
    (∀ text : Str,
      (zigastKeywordTag text = S "keyword_" ++ text ↔
        isKeywordText text = true) ∧
      (zigastKeywordTag text = S "identifier" ↔
        isKeywordText text = false) ∧
      (isKeywordText text = true ↔ text ∈ kwList) ∧
      (zigastIsKeywordText text = true ↔ zigastKeywordTag text ≠ S "identifier")) := by
  intro text
  have hb : isKeywordText text = true ↔ text ∈ kwList := by
    simp [isKeywordText]
  have hne : S "keyword_" ++ text ≠ S "identifier" := by
    intro h
    have hhead := congrArg List.head? h
    simp [S] at hhead
  by_cases h : isKeywordText text = true
  · have htag : zigastKeywordTag text = S "keyword_" ++ text := by
      unfold zigastKeywordTag
      rw [ite_eq_left h]
    refine ⟨?_, ?_, hb, ?_⟩
    · rw [htag]; simp [h]
    · rw [htag]; simp [h, hne]
    · unfold zigastIsKeywordText
      rw [htag]
      simp [bne_iff_ne, hne]
  · have htag : zigastKeywordTag text = S "identifier" := by
      unfold zigastKeywordTag
      rw [ite_eq_right h]
    have hnf : isKeywordText text = false := by
      cases hh : isKeywordText text with
      | false => rfl
      | true => exact absurd hh h
    have hmem : ¬ text ∈ kwList := fun hm => h (hb.2 hm)
    refine ⟨?_, ?_, ?_, ?_⟩
    · rw [htag]
      constructor
      · intro heq; exact absurd heq.symm hne
      · intro htrue; exact absurd htrue h
    · rw [htag]; simp [hnf]
    · constructor
      · intro htrue; exact absurd htrue h
      · intro hm; exact absurd hm hmem
    · unfold zigastIsKeywordText
      rw [htag]
      simp [bne_iff_ne]

theorem keywordTag_known :
    kwList.length = 46 ∧
    zigastKeywordTag (S "addrspace") = S "keyword_addrspace" ∧
    zigastKeywordTag (S "fn") = S "keyword_fn" ∧
    zigastKeywordTag (S "if") = S "keyword_if" ∧
    zigastKeywordTag (S "while") = S "keyword_while" ∧
    zigastKeywordTag (S "pub") = S "keyword_pub" ∧
    zigastKeywordTag (S "return") = S "keyword_return" ∧
    zigastKeywordTag (S "unreachable") = S "keyword_unreachable" ∧
    zigastKeywordTag (S "struct") = S "keyword_struct" ∧
    zigastKeywordTag (S "callconv") = S "keyword_callconv" ∧
    zigastKeywordTag (S "orelse") = S "keyword_orelse" ∧
    zigastKeywordTag (S "threadlocal") = S "keyword_threadlocal" ∧
    zigastKeywordTag (S "identifier") = S "identifier" ∧
    zigastKeywordTag (S "foo") = S "identifier" ∧
    zigastKeywordTag (S "iff") = S "identifier" ∧
    zigastKeywordTag (S "structs") = S "identifier" ∧
    zigastIsKeywordText (S "fn") = true ∧
    zigastIsKeywordText (S "fnx") = false := by
  decide

/-! ## zigast.x — operator table, tags and lengths -/

def matchOp (source : Str) (pos : Nat) (text : Str) : Bool :=
  decide (pos + text.length ≤ source.length) &&
    ((source.drop pos).take text.length == text)

/-- The 61-entry operator table in source priority order (longest matches
    first, e.g. `...` before `..` and `<<|=` before `<<|`). -/
def opTable : List (Str × Str) :=
  [(S "...", S "ellipsis3"),
   (S "..", S "ellipsis2"),
   (S ".*", S "period_asterisk"),
   (S "<<|=", S "angle_bracket_angle_bracket_left_pipe_equal"),
   (S "<<|", S "angle_bracket_angle_bracket_left_pipe"),
   (S "<<=", S "angle_bracket_angle_bracket_left_equal"),
   (S "<<", S "angle_bracket_angle_bracket_left"),
   (S ">>=", S "angle_bracket_angle_bracket_right_equal"),
   (S ">>", S "angle_bracket_angle_bracket_right"),
   (S "=>", S "equal_angle_bracket_right"),
   (S "->", S "arrow"),
   (S "||", S "pipe_pipe"),
   (S "|=", S "pipe_equal"),
   (S "==", S "equal_equal"),
   (S "!=", S "bang_equal"),
   (S "<=", S "angle_bracket_left_equal"),
   (S ">=", S "angle_bracket_right_equal"),
   (S "+%=", S "plus_percent_equal"),
   (S "+%", S "plus_percent"),
   (S "+|=", S "plus_pipe_equal"),
   (S "+|", S "plus_pipe"),
   (S "++", S "plus_plus"),
   (S "+=", S "plus_equal"),
   (S "-%=", S "minus_percent_equal"),
   (S "-%", S "minus_percent"),
   (S "-|=", S "minus_pipe_equal"),
   (S "-|", S "minus_pipe"),
   (S "-=", S "minus_equal"),
   (S "*%=", S "asterisk_percent_equal"),
   (S "*%", S "asterisk_percent"),
   (S "*|=", S "asterisk_pipe_equal"),
   (S "*|", S "asterisk_pipe"),
   (S "*=", S "asterisk_equal"),
   (S "/=", S "slash_equal"),
   (S "&=", S "ampersand_equal"),
   (S "^=", S "caret_equal"),
   (S "%=", S "percent_equal"),
   (S "!", S "bang"),
   (S "|", S "pipe"),
   (S "=", S "equal"),
   (S "(", S "l_paren"),
   (S ")", S "r_paren"),
   (S ";", S "semicolon"),
   (S "%", S "percent"),
   (S "[", S "l_bracket"),
   (S "]", S "r_bracket"),
   (S "{", S "l_brace"),
   (S "}", S "r_brace"),
   (S ".", S "period"),
   (S "^", S "caret"),
   (S "+", S "plus"),
   (S "-", S "minus"),
   (S "*", S "asterisk"),
   (S ":", S "colon"),
   (S "/", S "slash"),
   (S ",", S "comma"),
   (S "&", S "ampersand"),
   (S "?", S "question_mark"),
   (S "<", S "angle_bracket_left"),
   (S ">", S "angle_bracket_right"),
   (S "~", S "tilde")]

def opFirst : List (Str × Str) → Str → Nat → Str
  | [], _, _ => S "invalid"
  | (txt, tag) :: rest, source, pos =>
      if matchOp source pos txt then tag else opFirst rest source pos

def operatorTag (source : Str) (pos : Nat) : Str :=
  opFirst opTable source pos

theorem matchOp_laws :
    (∀ source pos text,
      matchOp source pos text = true ↔
        pos + text.length ≤ source.length ∧
          (source.drop pos).take text.length = text) ∧
    (∀ source pos text,
      source.length < pos + text.length → matchOp source pos text = false) ∧
    (∀ source pos, matchOp source pos [] = true ↔ pos ≤ source.length) ∧
    (∀ text rest, matchOp (text ++ rest) 0 text = true) ∧
    (∀ source pos, matchOp source pos [] = false ↔ source.length < pos) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro source pos text
    unfold matchOp
    simp [decide_eq_true_eq, beq_iff_eq]
  · intro source pos text h
    unfold matchOp
    have hdec : decide (pos + text.length ≤ source.length) = false := by
      simp [show ¬ pos + text.length ≤ source.length by omega]
    simp [hdec]
  · intro source pos
    unfold matchOp
    simp
  · intro text rest
    unfold matchOp
    simp [List.drop_zero, List.take_length]
  · intro source pos
    unfold matchOp
    by_cases h : pos + 0 ≤ source.length
    · have hn : ¬ source.length < pos := by omega
      simp [h, hn]
    · have hlt : source.length < pos := by omega
      simp [h, hlt]

def opFourTags : List Str :=
  [S "angle_bracket_angle_bracket_left_pipe_equal"]

def opThreeTags : List Str :=
  [S "ellipsis3", S "angle_bracket_angle_bracket_left_pipe",
   S "angle_bracket_angle_bracket_left_equal",
   S "angle_bracket_angle_bracket_right_equal"]

def opTwoTags : List Str :=
  [S "ellipsis2", S "period_asterisk",
   S "angle_bracket_angle_bracket_left",
   S "angle_bracket_angle_bracket_right",
   S "equal_angle_bracket_right", S "arrow", S "pipe_pipe",
   S "pipe_equal", S "equal_equal", S "bang_equal",
   S "angle_bracket_left_equal", S "angle_bracket_right_equal",
   S "plus_percent_equal", S "plus_pipe_equal", S "plus_plus",
   S "plus_equal", S "minus_percent_equal", S "minus_pipe_equal",
   S "minus_equal", S "asterisk_percent_equal",
   S "asterisk_pipe_equal", S "asterisk_equal", S "slash_equal",
   S "ampersand_equal", S "caret_equal", S "percent_equal",
   S "plus_percent", S "plus_pipe", S "minus_percent",
   S "minus_pipe", S "asterisk_percent", S "asterisk_pipe"]

def operatorLength (tag : Str) : Nat :=
  if tag ∈ opFourTags then 4
  else if tag ∈ opThreeTags then 3
  else if tag ∈ opTwoTags then 2
  else 1

theorem operatorTag_known :
    operatorTag (S "...") 0 = S "ellipsis3" ∧
    operatorTag (S "..") 0 = S "ellipsis2" ∧
    operatorTag (S ".*") 0 = S "period_asterisk" ∧
    operatorTag (S "<<|=") 0 = S "angle_bracket_angle_bracket_left_pipe_equal" ∧
    operatorTag (S "<<|") 0 = S "angle_bracket_angle_bracket_left_pipe" ∧
    operatorTag (S "<<=") 0 = S "angle_bracket_angle_bracket_left_equal" ∧
    operatorTag (S "<<") 0 = S "angle_bracket_angle_bracket_left" ∧
    operatorTag (S ">>=") 0 = S "angle_bracket_angle_bracket_right_equal" ∧
    operatorTag (S ">>") 0 = S "angle_bracket_angle_bracket_right" ∧
    operatorTag (S "=>") 0 = S "equal_angle_bracket_right" ∧
    operatorTag (S "->") 0 = S "arrow" ∧
    operatorTag (S "||") 0 = S "pipe_pipe" ∧
    operatorTag (S "|=") 0 = S "pipe_equal" ∧
    operatorTag (S "==") 0 = S "equal_equal" ∧
    operatorTag (S "!=") 0 = S "bang_equal" ∧
    operatorTag (S "<=") 0 = S "angle_bracket_left_equal" ∧
    operatorTag (S ">=") 0 = S "angle_bracket_right_equal" ∧
    operatorTag (S "+%=") 0 = S "plus_percent_equal" ∧
    operatorTag (S "+%") 0 = S "plus_percent" ∧
    operatorTag (S "++") 0 = S "plus_plus" ∧
    operatorTag (S "|") 0 = S "pipe" ∧
    operatorTag (S "=") 0 = S "equal" ∧
    operatorTag (S "{") 0 = S "l_brace" ∧
    operatorTag (S "}") 0 = S "r_brace" ∧
    operatorTag (S "valid") 0 = S "invalid" ∧
    operatorTag (S "..x") 0 = S "ellipsis2" ∧
    operatorTag (S "x+") 1 = S "plus" := by
  decide

theorem operatorLength_laws :
    (∀ tag : Str, 1 ≤ operatorLength tag ∧ operatorLength tag ≤ 4) ∧
    operatorLength (S "ellipsis3") = 3 ∧
    operatorLength (S "ellipsis2") = 2 ∧
    operatorLength (S "period_asterisk") = 2 ∧
    operatorLength (S "angle_bracket_angle_bracket_left_pipe_equal") = 4 ∧
    operatorLength (S "angle_bracket_angle_bracket_left_pipe") = 3 ∧
    operatorLength (S "angle_bracket_angle_bracket_left_equal") = 3 ∧
    operatorLength (S "angle_bracket_angle_bracket_right_equal") = 3 ∧
    operatorLength (S "angle_bracket_angle_bracket_left") = 2 ∧
    operatorLength (S "plus_percent") = 2 ∧
    operatorLength (S "plus_percent_equal") = 2 ∧
    operatorLength (S "bang") = 1 ∧
    operatorLength (S "invalid") = 1 := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  intro tag
  unfold operatorLength
  by_cases h4 : tag ∈ opFourTags
  · rw [ite_eq_left h4]; omega
  · rw [ite_eq_right h4]
    by_cases h3 : tag ∈ opThreeTags
    · rw [ite_eq_left h3]; omega
    · rw [ite_eq_right h3]
      by_cases h2 : tag ∈ opTwoTags
      · rw [ite_eq_left h2]; omega
      · rw [ite_eq_right h2]; omega

/-! ## zigast.x — AST node/tag metadata and index/offset type helpers -/

def nodeTagIsContainerField (tag : Str) : Bool :=
  (tag == S "container_field") || (tag == S "container_field_align") ||
    (tag == S "container_field_init")

theorem nodeTagIsContainerField_laws :
    (∀ tag : Str, nodeTagIsContainerField tag = true ↔
      tag = S "container_field" ∨ tag = S "container_field_align" ∨
        tag = S "container_field_init") ∧
    nodeTagIsContainerField (S "container_field") = true ∧
    nodeTagIsContainerField (S "container_field_align") = true ∧
    nodeTagIsContainerField (S "container_field_init") = true ∧
    nodeTagIsContainerField (S "container_field_align_init") = false ∧
    nodeTagIsContainerField (S "identifier") = false ∧
    nodeTagIsContainerField (S "container") = false := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  intro tag
  unfold nodeTagIsContainerField
  simp only [Bool.or_eq_true, beq_iff_eq]
  constructor
  · rintro ((h | h) | h)
    · exact Or.inl h
    · exact Or.inr (Or.inl h)
    · exact Or.inr (Or.inr h)
  · rintro (h | h | h)
    · exact Or.inl (Or.inl h)
    · exact Or.inl (Or.inr h)
    · exact Or.inr h

structure AstNodeIndex where
  value : Int
  deriving DecidableEq, Repr

structure AstNodeOffset where
  value : Int
  deriving DecidableEq, Repr

structure AstOptionalIndex where
  present : Bool
  value : Int
  deriving DecidableEq, Repr

structure AstOptionalOffset where
  present : Bool
  value : Int
  deriving DecidableEq, Repr

structure AstTokenIndex where
  value : Int
  deriving DecidableEq, Repr

structure AstTokenOffset where
  value : Int
  deriving DecidableEq, Repr

structure AstOptionalTokenIndex where
  present : Bool
  value : Int
  deriving DecidableEq, Repr

structure AstOptionalTokenOffset where
  present : Bool
  value : Int
  deriving DecidableEq, Repr

structure AstSpan where
  start : Int
  stop : Int
  main : Int
  deriving DecidableEq, Repr

structure ZToken where
  tag : Str
  start : Nat
  stop : Nat
  deriving DecidableEq, Repr

def nodeIndexToOffset (index : AstNodeIndex) : AstNodeOffset :=
  ⟨index.value⟩

def nodeIndexToOptional (index : AstNodeIndex) : AstOptionalIndex :=
  ⟨true, index.value⟩

def nodeOffsetToAbsolute (offset : AstNodeOffset) (base : Int) : AstNodeIndex :=
  ⟨base + offset.value⟩

def nodeOffsetToOptional (offset : AstNodeOffset) : AstOptionalOffset :=
  ⟨true, offset.value⟩

def nodeOptionalIndexFromOptional (opt : AstOptionalIndex) : AstNodeIndex :=
  ⟨opt.value⟩

def nodeOptionalIndexUnwrap (opt : AstOptionalIndex) : Int := opt.value

def nodeOptionalOffsetUnwrap (opt : AstOptionalOffset) : Int := opt.value

def optionalTokenIndexFromOptional (opt : AstOptionalTokenIndex) : AstTokenIndex :=
  ⟨opt.value⟩

def optionalTokenIndexFromToken (index : AstTokenIndex) : AstOptionalTokenIndex :=
  ⟨true, index.value⟩

def optionalTokenIndexUnwrap (opt : AstOptionalTokenIndex) : Int := opt.value

def optionalTokenOffsetUnwrap (opt : AstOptionalTokenOffset) : Int := opt.value

def tokenOffsetInit (value : Int) : AstTokenOffset := ⟨value⟩

def tokenOffsetToAbsolute (offset : AstTokenOffset) (base : Int) : AstTokenIndex :=
  ⟨base + offset.value⟩

def tokenOffsetToOptional (offset : AstTokenOffset) : AstOptionalTokenOffset :=
  ⟨true, offset.value⟩

def tokenToSpan (tok : ZToken) : AstSpan :=
  ⟨Int.ofNat tok.start, Int.ofNat tok.stop, Int.ofNat tok.start⟩

theorem typeHelpers_laws :
    (∀ i : AstNodeIndex,
      (nodeIndexToOffset i).value = i.value ∧
      (nodeIndexToOptional i).present = true ∧
      (nodeIndexToOptional i).value = i.value ∧
      (nodeOptionalIndexFromOptional (nodeIndexToOptional i)).value = i.value ∧
      nodeOptionalIndexUnwrap (nodeIndexToOptional i) = i.value) ∧
    (∀ o : AstNodeOffset, ∀ base : Int,
      (nodeOffsetToAbsolute o base).value = base + o.value ∧
      (nodeOffsetToOptional o).present = true ∧
      (nodeOffsetToOptional o).value = o.value) ∧
    (∀ o : AstOptionalIndex,
      (nodeOptionalIndexFromOptional o).value = o.value ∧
      nodeOptionalIndexUnwrap o = o.value) ∧
    (∀ o : AstOptionalOffset, nodeOptionalOffsetUnwrap o = o.value) ∧
    (∀ i : AstTokenIndex,
      (optionalTokenIndexFromToken i).present = true ∧
      (optionalTokenIndexFromToken i).value = i.value ∧
      (optionalTokenIndexFromOptional (optionalTokenIndexFromToken i)).value = i.value ∧
      optionalTokenIndexUnwrap (optionalTokenIndexFromToken i) = i.value) ∧
    (∀ o : AstOptionalTokenIndex,
      (optionalTokenIndexFromOptional o).value = o.value ∧
      optionalTokenIndexUnwrap o = o.value) ∧
    (∀ o : AstOptionalTokenOffset, optionalTokenOffsetUnwrap o = o.value) ∧
    (∀ v : Int, (tokenOffsetInit v).value = v) ∧
    (∀ o : AstTokenOffset, ∀ base : Int,
      (tokenOffsetToAbsolute o base).value = base + o.value ∧
      (tokenOffsetToOptional o).present = true ∧
      (tokenOffsetToOptional o).value = o.value) ∧
    (∀ t : ZToken,
      (tokenToSpan t).start = (t.start : Int) ∧
      (tokenToSpan t).stop = (t.stop : Int) ∧
      (tokenToSpan t).main = (t.start : Int)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro i; simp [nodeIndexToOffset, nodeIndexToOptional,
      nodeOptionalIndexFromOptional, nodeOptionalIndexUnwrap]
  · intro o base; simp [nodeOffsetToAbsolute, nodeOffsetToOptional]
  · intro o; simp [nodeOptionalIndexFromOptional, nodeOptionalIndexUnwrap]
  · intro o; simp [nodeOptionalOffsetUnwrap]
  · intro i; simp [optionalTokenIndexFromToken, optionalTokenIndexFromOptional,
      optionalTokenIndexUnwrap]
  · intro o; simp [optionalTokenIndexFromOptional, optionalTokenIndexUnwrap]
  · intro o; simp [optionalTokenOffsetUnwrap]
  · intro v; simp [tokenOffsetInit]
  · intro o base; simp [tokenOffsetToAbsolute, tokenOffsetToOptional]
  · intro t; simp [tokenToSpan]

def tokenSlice (source : Str) (tok : ZToken) : Str :=
  if tok.start ≥ tok.stop then []
  else (source.drop tok.start).take (tok.stop - tok.start)

theorem tokenSlice_laws :
    (∀ source tok, tok.start ≥ tok.stop → tokenSlice source tok = []) ∧
    (∀ source tok, tok.start ≤ tok.stop →
      tokenSlice source tok =
        (source.drop tok.start).take (tok.stop - tok.start)) ∧
    (∀ source tok, tok.start ≤ tok.stop → tok.stop ≤ source.length →
      (tokenSlice source tok).length = tok.stop - tok.start) ∧
    (∀ source tok, (tokenSlice source tok).length ≤ source.length) ∧
    tokenSlice (S "abcde") ⟨S "identifier", 1, 3⟩ = S "bc" ∧
    tokenSlice (S "abcde") ⟨S "identifier", 3, 1⟩ = [] ∧
    tokenSlice (S "abcde") ⟨S "identifier", 4, 5⟩ = S "e" ∧
    tokenSlice (S "abcde") ⟨S "identifier", 5, 5⟩ = [] := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro source tok h
    unfold tokenSlice
    rw [ite_eq_left h]
  · intro source tok h
    unfold tokenSlice
    by_cases hge : tok.start ≥ tok.stop
    · rw [ite_eq_left hge]
      have hz : tok.stop - tok.start = 0 := by omega
      rw [hz]
      simp
    · rw [ite_eq_right hge]
  · intro source tok hle hbound
    unfold tokenSlice
    by_cases hge : tok.start ≥ tok.stop
    · rw [ite_eq_left hge]
      have hz : tok.stop - tok.start = 0 := by omega
      rw [hz]
      simp
    · rw [ite_eq_right hge]
      simp only [List.length_take, List.length_drop]
      have h1 : tok.stop - tok.start ≤ source.length - tok.start := by omega
      rw [Nat.min_eq_left h1]
  · intro source tok
    unfold tokenSlice
    by_cases hge : tok.start ≥ tok.stop
    · rw [ite_eq_left hge]
      simp
    · rw [ite_eq_right hge]
      simp only [List.length_take, List.length_drop]
      have hmin : min (tok.stop - tok.start) (source.length - tok.start) ≤
          source.length := by
        have hle := Nat.min_le_right (tok.stop - tok.start)
          (source.length - tok.start)
        omega
      exact hmin

def startsBom (source : Str) : Bool :=
  match source with
  | 239 :: 187 :: 191 :: _ => true
  | _ => false

def posByteOrderMark (source : Str) : Bool × Nat :=
  if startsBom source then (true, 3) else (false, 0)

def parseByteOrderMark (source : Str) : Bool := startsBom source

theorem bom_laws :
    (∀ source : Str, startsBom source = true ↔
      ∃ rest, source = 239 :: 187 :: 191 :: rest) ∧
    (∀ source : Str, posByteOrderMark source = (true, 3) ↔
      startsBom source = true) ∧
    (∀ source : Str, posByteOrderMark source = (false, 0) ↔
      startsBom source = false) ∧
    (∀ source : Str, startsBom source = true → 3 ≤ source.length) ∧
    startsBom [] = false ∧
    startsBom [239, 187] = false ∧
    startsBom [239, 187, 191] = true ∧
    startsBom [239, 187, 191, 120] = true ∧
    startsBom [239, 187, 192] = false ∧
    startsBom [239, 188, 191] = false ∧
    (∀ source : Str, parseByteOrderMark source = startsBom source) := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide, (fun source => rfl)⟩
  · intro source
    cases source with
    | nil => simp [startsBom]
    | cons a r =>
      cases r with
      | nil => simp [startsBom]
      | cons b r2 =>
        cases r2 with
        | nil => simp [startsBom]
        | cons c r3 =>
          by_cases ha : a = 239
          · subst ha
            by_cases hb : b = 187
            · subst hb
              by_cases hc : c = 191
              · subst hc
                simp [startsBom]
              · simp [startsBom, hc]
            · simp [startsBom, hb]
          · simp [startsBom, ha]
  · intro source
    unfold posByteOrderMark
    by_cases h : startsBom source = true
    · rw [ite_eq_left h]; simp [h]
    · have hf : startsBom source = false := by
        cases hh : startsBom source <;> simp_all
      rw [ite_eq_right h]; simp [hf]
  · intro source
    unfold posByteOrderMark
    by_cases h : startsBom source = true
    · rw [ite_eq_left h]; simp [h]
    · have hf : startsBom source = false := by
        cases hh : startsBom source <;> simp_all
      rw [ite_eq_right h]; simp [hf]
  · intro source h
    cases source with
    | nil => simp [startsBom] at h
    | cons a r =>
      cases r with
      | nil => simp [startsBom] at h
      | cons b r2 =>
        cases r2 with
        | nil => simp [startsBom] at h
        | cons c r3 => simp

/-! ## zigast.x — line, doc-comment and token scanning primitives -/

/-- Counts characters up to (not including) the first byte 10, or to the end. -/
def lineCommentScan : Str → Nat
  | [] => 0
  | c :: cs => if c = 10 then 0 else 1 + lineCommentScan cs

/-- `zigast_line_comment_end`: returns the newline index (or length) when
    `source` starts with `//` at `pos`; otherwise returns `pos`. -/
def lineCommentEnd (source : Str) (pos : Nat) : Nat :=
  match source.drop pos with
  | 47 :: 47 :: rest => pos + 2 + lineCommentScan rest
  | _ => pos

/-- `zigast_is_doc_comment_start`: true for `///` and `//!` at `pos`. -/
def isDocCommentStart (source : Str) (pos : Nat) : Bool :=
  match source.drop pos with
  | 47 :: 47 :: 47 :: _ => true
  | 47 :: 47 :: 33 :: _ => true
  | _ => false

theorem lineCommentEnd_laws :
    (∀ xs : Str, lineCommentScan xs ≤ xs.length) ∧
    (∀ xs : Str, (∀ x ∈ xs, x ≠ 10) → lineCommentScan xs = xs.length) ∧
    (∀ pre rest : Str, (∀ x ∈ pre, x ≠ 10) →
      lineCommentScan (pre ++ 10 :: rest) = pre.length) ∧
    (∀ source pos, pos ≤ lineCommentEnd source pos) ∧
    (∀ source pos, pos ≤ source.length →
      lineCommentEnd source pos ≤ source.length) ∧
    (∀ source pos, (∀ rest, source.drop pos ≠ 47 :: 47 :: rest) →
      lineCommentEnd source pos = pos) ∧
    (∀ pre rest : Str, (∀ x ∈ pre, x ≠ 10) →
      lineCommentEnd (47 :: 47 :: pre ++ 10 :: rest) 0 = 2 + pre.length) ∧
    (∀ body : Str, (∀ x ∈ body, x ≠ 10) →
      lineCommentEnd (47 :: 47 :: body) 0 = 2 + body.length) ∧
    lineCommentEnd (S "// hi\nx") 0 = 5 ∧
    lineCommentEnd (S "x // y") 2 = 6 ∧
    lineCommentEnd (S "/// doc") 0 = 7 ∧
    lineCommentEnd (S "//") 0 = 2 ∧
    lineCommentEnd (S "/x") 0 = 0 ∧
    lineCommentEnd (S "x") 5 = 5 := by
  have lcs_le : ∀ xs : Str, lineCommentScan xs ≤ xs.length := by
    intro xs
    induction xs with
    | nil => simp [lineCommentScan]
    | cons c cs ih =>
        unfold lineCommentScan
        by_cases h : c = 10
        · rw [ite_eq_left h]; omega
        · rw [ite_eq_right h]; simp only [List.length_cons]; omega
  have lcs_no10 : ∀ xs : Str, (∀ x ∈ xs, x ≠ 10) →
      lineCommentScan xs = xs.length := by
    intro xs h
    induction xs with
    | nil => simp [lineCommentScan]
    | cons c cs ih =>
        have hc : c ≠ 10 := h c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ 10 := fun x hx => h x (by simp [hx])
        unfold lineCommentScan
        rw [ite_eq_right hc, ih hcs]
        simp
        omega
  have lcs_newline : ∀ pre rest : Str, (∀ x ∈ pre, x ≠ 10) →
      lineCommentScan (pre ++ 10 :: rest) = pre.length := by
    intro pre rest h
    induction pre with
    | nil => simp [lineCommentScan]
    | cons c cs ih =>
        have hc : c ≠ 10 := h c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ 10 := fun x hx => h x (by simp [hx])
        simp only [List.cons_append]
        unfold lineCommentScan
        rw [ite_eq_right hc, ih hcs]
        simp
        omega
  refine ⟨lcs_le, lcs_no10, lcs_newline, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide⟩
  · intro source pos
    unfold lineCommentEnd
    cases hd : source.drop pos with
    | nil => simp [hd]
    | cons a r =>
      cases r with
      | nil => simp [hd]
      | cons b r2 =>
        by_cases ha : a = 47
        · subst ha
          by_cases hb : b = 47
          · subst hb
            simp
            omega
          · simp [hb]
        · simp [ha]
  · intro source pos hpos
    unfold lineCommentEnd
    cases hd : source.drop pos with
    | nil => simp [hd]; exact hpos
    | cons a r =>
      cases r with
      | nil => simp [hd]; exact hpos
      | cons b r2 =>
        by_cases ha : a = 47
        · subst ha
          by_cases hb : b = 47
          · subst hb
            simp
            have hlen : (source.drop pos).length = r2.length + 2 := by simp [hd]
            have hdrop := List.length_drop (i := pos) (l := source)
            have hl := lcs_le r2
            omega
          · simp [hb]
            exact hpos
        · simp [ha]
          exact hpos
  · intro source pos h
    unfold lineCommentEnd
    cases hd : source.drop pos with
    | nil => simp [hd]
    | cons a r =>
      cases r with
      | nil => simp [hd]
      | cons b r2 =>
        by_cases ha : a = 47
        · subst ha
          by_cases hb : b = 47
          · subst hb
            exfalso; exact h r2 hd
          · simp [hd, hb]
        · simp [hd, ha]
  · intro pre rest h
    unfold lineCommentEnd
    change 0 + 2 + lineCommentScan (pre ++ 10 :: rest) = 2 + pre.length
    rw [lcs_newline pre rest h]
  · intro body h
    unfold lineCommentEnd
    change 0 + 2 + lineCommentScan body = 2 + body.length
    rw [lcs_no10 body h]

theorem isDocCommentStart_laws :
    (∀ source pos, isDocCommentStart source pos = true ↔
      (∃ rest, source.drop pos = 47 :: 47 :: 47 :: rest) ∨
      (∃ rest, source.drop pos = 47 :: 47 :: 33 :: rest)) ∧
    isDocCommentStart (S "/// doc") 0 = true ∧
    isDocCommentStart (S "//! doc") 0 = true ∧
    isDocCommentStart (S "// doc") 0 = false ∧
    isDocCommentStart (S "//") 0 = false ∧
    isDocCommentStart (S "/") 0 = false ∧
    isDocCommentStart (S "x///") 1 = true ∧
    isDocCommentStart (S "x///") 0 = false ∧
    isDocCommentStart (S "////") 0 = true ∧
    isDocCommentStart (S "//!") 0 = true := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  intro source pos
  unfold isDocCommentStart
  cases hd : source.drop pos with
  | nil => simp [hd]
  | cons a r =>
    cases r with
    | nil => simp [hd]
    | cons b r2 =>
      cases r2 with
      | nil => simp [hd]
      | cons c r3 =>
        by_cases ha : a = 47
        · subst ha
          by_cases hb : b = 47
          · subst hb
            by_cases hc : c = 47
            · subst hc
              simp [hd]
            · by_cases hc2 : c = 33
              · subst hc2
                simp [hd]
              · simp [hd, hc, hc2]
          · simp [hd, hb]
        · simp [hd, ha]

/-- `zigast_scan_ident`: number of leading identifier-continue codes. -/
def identScan : Str → Nat
  | [] => 0
  | c :: cs => if identContinueCode (c : Int) then 1 + identScan cs else 0

def scanIdent (source : Str) (start : Nat) : Nat :=
  start + identScan (source.drop start)

def skipIdentWord (source : Str) (pos : Nat) : Nat :=
  pos + identScan (source.drop pos)

def advanceIdent (source : Str) (pos : Nat) : Nat :=
  match source.drop pos with
  | c :: _ => if identContinueCode (c : Int) then pos + 1 else pos
  | [] => pos

theorem scanIdent_laws :
    (∀ xs : Str, identScan xs ≤ xs.length) ∧
    (∀ xs : Str, (∀ x ∈ xs, identContinueCode (x : Int) = true) →
      identScan xs = xs.length) ∧
    (∀ (xs : Str) (c : Nat) (rest : Str), (∀ x ∈ xs, identContinueCode (x : Int) = true) →
      identContinueCode (c : Int) = false →
      identScan (xs ++ c :: rest) = xs.length) ∧
    (∀ source start, start ≤ source.length →
      start ≤ scanIdent source start ∧ scanIdent source start ≤ source.length) ∧
    (∀ source pos, skipIdentWord source pos = scanIdent source pos) ∧
    (∀ source pos,
      (identScan (source.drop pos) = 0 → advanceIdent source pos = pos) ∧
      (identScan (source.drop pos) > 0 → advanceIdent source pos = pos + 1)) ∧
    (∀ source pos, advanceIdent source pos ≤ pos + 1) ∧
    (∀ source pos, pos ≤ advanceIdent source pos) ∧
    identScan (S "abc_1;") = 5 ∧
    scanIdent (S "abc_1;") 0 = 5 ∧
    scanIdent (S " abc") 1 = 4 ∧
    advanceIdent (S "abc") 1 = 2 ∧
    advanceIdent (S "a;") 1 = 1 ∧
    advanceIdent (S "abc") 3 = 3 := by
  have is_le : ∀ xs : Str, identScan xs ≤ xs.length := by
    intro xs
    induction xs with
    | nil => simp [identScan]
    | cons c cs ih =>
        unfold identScan
        by_cases h : identContinueCode (c : Int) = true
        · rw [ite_eq_left h]; simp only [List.length_cons]; omega
        · rw [ite_eq_right h]; omega
  have is_all : ∀ xs : Str, (∀ x ∈ xs, identContinueCode (x : Int) = true) →
      identScan xs = xs.length := by
    intro xs h
    induction xs with
    | nil => simp [identScan]
    | cons c cs ih =>
        have hc : identContinueCode (c : Int) = true := h c (by simp)
        have hcs : ∀ x ∈ cs, identContinueCode (x : Int) = true :=
          fun x hx => h x (by simp [hx])
        unfold identScan
        rw [ite_eq_left hc, ih hcs]
        simp
        omega
  have is_stop : ∀ (xs : Str) (c : Nat) (rest : Str),
      (∀ x ∈ xs, identContinueCode (x : Int) = true) →
      identContinueCode (c : Int) = false →
      identScan (xs ++ c :: rest) = xs.length := by
    intro xs c rest h hc
    induction xs with
    | nil =>
        simp only [List.nil_append, List.length_nil]
        unfold identScan
        rw [ite_eq_right (by simp [hc] : ¬ identContinueCode (c : Int) = true)]
    | cons x xs ih =>
        have hx : identContinueCode (x : Int) = true := h x (by simp)
        have hxs : ∀ y ∈ xs, identContinueCode (y : Int) = true :=
          fun y hy => h y (by simp [hy])
        simp only [List.cons_append]
        unfold identScan
        rw [ite_eq_left hx, ih hxs]
        simp
        omega
  refine ⟨is_le, is_all, is_stop, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide⟩
  · intro source start hstart
    unfold scanIdent
    have hdrop := is_le (source.drop start)
    rw [List.length_drop] at hdrop
    constructor <;> omega
  · intro source pos; rfl
  · intro source pos
    constructor
    · intro hz
      unfold advanceIdent
      cases hd : source.drop pos with
      | nil => simp [hd]
      | cons c cs =>
        by_cases hc : identContinueCode (c : Int) = true
        · have hpos : identScan (c :: cs) > 0 := by
            unfold identScan
            rw [ite_eq_left hc]
            omega
          rw [hd] at hz
          omega
        · simp [hd, hc]
    · intro hpos
      unfold advanceIdent
      cases hd : source.drop pos with
      | nil =>
        rw [hd] at hpos
        simp [identScan] at hpos
      | cons c cs =>
        by_cases hc : identContinueCode (c : Int) = true
        · simp [hd, hc]
        · have hz : identScan (c :: cs) = 0 := by
            unfold identScan
            rw [ite_eq_right hc]
          rw [hd] at hpos
          omega
  · intro source pos
    unfold advanceIdent
    cases hd : source.drop pos with
    | nil => simp [hd]
    | cons c cs =>
      by_cases hc : identContinueCode (c : Int) = true
      · simp [hd, hc]
      · simp [hd, hc]
  · intro source pos
    unfold advanceIdent
    cases hd : source.drop pos with
    | nil => simp [hd]
    | cons c cs =>
      by_cases hc : identContinueCode (c : Int) = true
      · simp [hd, hc]
      · simp [hd, hc]

/-- `zigast_scan_number`: identifier-continue / dot / exponent-sign scanner. -/
def numContinue (c : Nat) : Bool :=
  identContinueCode (c : Int) || (c == 46)

def numSign (c : Nat) : Bool := (c == 43) || (c == 45)

def expMarker (c : Nat) : Bool :=
  (c == 101) || (c == 69) || (c == 112) || (c == 80)

def scanNumberAux (started : Bool) (prev : Nat) : Str → Nat
  | [] => 0
  | c :: cs =>
      if numContinue c then 1 + scanNumberAux true c cs
      else if numSign c && started then
        if expMarker prev then 1 + scanNumberAux true c cs else 0
      else 0

def scanNumber (source : Str) (start : Nat) : Nat :=
  start + scanNumberAux false 0 (source.drop start)

theorem scanNumber_laws :
    (∀ (started : Bool) (prev : Nat) (xs : Str),
      scanNumberAux started prev xs ≤ xs.length) ∧
    (∀ source start, start ≤ source.length →
      start ≤ scanNumber source start ∧
        scanNumber source start ≤ source.length) ∧
    (∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = true →
      scanNumberAux started prev (c :: cs) =
        1 + scanNumberAux true c cs) ∧
    (∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = false → (numSign c && started) = true →
      expMarker prev = true →
      scanNumberAux started prev (c :: cs) =
        1 + scanNumberAux true c cs) ∧
    (∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = false → (numSign c && started) = true →
      expMarker prev = false →
      scanNumberAux started prev (c :: cs) = 0) ∧
    (∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = false → (numSign c && started) = false →
      scanNumberAux started prev (c :: cs) = 0) ∧
    scanNumberAux false 0 [49, 101, 43, 50] = 4 ∧
    scanNumberAux false 0 [49, 45, 50] = 1 ∧
    scanNumberAux false 0 [46, 46, 46] = 3 ∧
    scanNumberAux false 0 [49, 101, 43, 45, 50] = 3 ∧
    scanNumber (S "0x1.fp-3") 0 = 8 ∧
    scanNumber (S "123;") 0 = 3 ∧
    scanNumber (S "1-2") 0 = 1 ∧
    scanNumber (S "e+1") 0 = 3 := by
  have aux_le : ∀ (started : Bool) (prev : Nat) (xs : Str),
      scanNumberAux started prev xs ≤ xs.length := by
    intro started prev xs
    induction xs generalizing started prev with
    | nil => simp [scanNumberAux]
    | cons c cs ih =>
        simp only [scanNumberAux]
        by_cases h1 : numContinue c = true
        · rw [ite_eq_left h1]
          have := ih true c
          simp only [List.length_cons]
          omega
        · rw [ite_eq_right h1]
          by_cases h2 : (numSign c && started) = true
          · rw [ite_eq_left h2]
            by_cases h3 : expMarker prev = true
            · rw [ite_eq_left h3]
              have := ih true c
              simp only [List.length_cons]
              omega
            · rw [ite_eq_right h3]
              omega
          · rw [ite_eq_right h2]
            omega
  have step_cont : ∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = true →
      scanNumberAux started prev (c :: cs) =
        1 + scanNumberAux true c cs := by
    intro started prev c cs h
    simp only [scanNumberAux]
    rw [ite_eq_left h]
  have step_sign_exp : ∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = false → (numSign c && started) = true →
      expMarker prev = true →
      scanNumberAux started prev (c :: cs) =
        1 + scanNumberAux true c cs := by
    intro started prev c cs h1 h2 h3
    have h1n : ¬ numContinue c = true := by simp [h1]
    simp only [scanNumberAux]
    rw [ite_eq_right h1n, ite_eq_left h2, ite_eq_left h3]
  have step_sign_stop : ∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = false → (numSign c && started) = true →
      expMarker prev = false →
      scanNumberAux started prev (c :: cs) = 0 := by
    intro started prev c cs h1 h2 h3
    have h1n : ¬ numContinue c = true := by simp [h1]
    have h3n : ¬ expMarker prev = true := by simp [h3]
    simp only [scanNumberAux]
    rw [ite_eq_right h1n, ite_eq_left h2, ite_eq_right h3n]
  have step_stop : ∀ (started : Bool) (prev : Nat) (c : Nat) (cs : Str),
      numContinue c = false → (numSign c && started) = false →
      scanNumberAux started prev (c :: cs) = 0 := by
    intro started prev c cs h1 h2
    have h1n : ¬ numContinue c = true := by simp [h1]
    have h2n : ¬ (numSign c && started) = true := by simp [h2]
    simp only [scanNumberAux]
    rw [ite_eq_right h1n, ite_eq_right h2n]
  refine ⟨aux_le, ?_, step_cont, step_sign_exp, step_sign_stop, step_stop,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  intro source start hstart
  unfold scanNumber
  have hdrop := aux_le false 0 (source.drop start)
  rw [List.length_drop] at hdrop
  constructor <;> omega

/-- `zigast_scan_string`: counts from after the opening quote through the
    closing quote (or to the end).  A backslash consumes two code units
    (except a final lone backslash, which consumes only itself). -/
def scanStringAux : Str → Nat
  | [] => 0
  | 34 :: _ => 1
  | 92 :: [] => 1
  | 92 :: _ :: cs => 2 + scanStringAux cs
  | _ :: cs => 1 + scanStringAux cs

def scanStringEnd (source : Str) (start : Nat) : Nat :=
  if start < source.length then
    start + 1 + scanStringAux (source.drop (start + 1))
  else source.length

theorem scanString_laws :
    (∀ xs : Str, scanStringAux xs ≤ xs.length) ∧
    (∀ xs : Str, scanStringAux (34 :: xs) = 1) ∧
    (∀ (c : Nat) (cs : Str), scanStringAux (92 :: c :: cs) =
      2 + scanStringAux cs) ∧
    scanStringAux [92] = 1 ∧
    (∀ source start, start ≤ source.length →
      start ≤ scanStringEnd source start ∧
        scanStringEnd source start ≤ source.length) ∧
    (∀ source start, start < source.length →
      scanStringEnd source start =
        start + 1 + scanStringAux (source.drop (start + 1))) ∧
    scanStringEnd [34, 97, 34] 0 = 3 ∧
    scanStringEnd [34, 97, 92, 34, 98, 34] 0 = 6 ∧
    scanStringEnd [34, 97, 98] 0 = 3 ∧
    scanStringEnd [34, 97, 92] 0 = 3 ∧
    scanStringEnd [34, 34] 0 = 2 ∧
    scanStringEnd [34, 97] 2 = 2 ∧
    scanStringEnd [34, 97] 5 = 2 := by
  have aux_le : ∀ xs : Str, scanStringAux xs ≤ xs.length := by
    have key : ∀ n : Nat, ∀ ys : Str, ys.length = n →
        scanStringAux ys ≤ ys.length := by
      intro n
      induction n using Nat.strongRecOn with
      | ind n ih =>
        intro ys hlen
        cases ys with
        | nil => simp [scanStringAux]
        | cons c cs =>
          by_cases hq : c = 34
          · subst hq; simp [scanStringAux]
          · by_cases hb : c = 92
            · subst hb
              cases cs with
              | nil => simp [scanStringAux]
              | cons d ds =>
                have hlt : ds.length < n := by
                  rw [← hlen]; simp; omega
                have hih := ih ds.length hlt ds rfl
                simp [scanStringAux]
                omega
            · have hq' : ¬ c = 34 := hq
              have hb' : ¬ c = 92 := hb
              have hlt : cs.length < n := by
                rw [← hlen]; simp
              have hih := ih cs.length hlt cs rfl
              simp [scanStringAux, hb']
              omega
    intro xs; exact key xs.length xs rfl
  refine ⟨aux_le, ?_, ?_, by decide, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro xs; simp [scanStringAux]
  · intro c cs; simp [scanStringAux]
  · intro source start hstart
    unfold scanStringEnd
    by_cases h : start < source.length
    · rw [ite_eq_left h]
      have hdrop := aux_le (source.drop (start + 1))
      rw [List.length_drop] at hdrop
      constructor <;> omega
    · rw [ite_eq_right h]
      omega
  · intro source start h
    unfold scanStringEnd
    rw [ite_eq_left h]

def scanCharAux : Str → Nat
  | [] => 0
  | 39 :: _ => 1
  | 92 :: [] => 1
  | 92 :: _ :: cs => 2 + scanCharAux cs
  | _ :: cs => 1 + scanCharAux cs

def scanCharEnd (source : Str) (start : Nat) : Nat :=
  if start < source.length then
    start + 1 + scanCharAux (source.drop (start + 1))
  else source.length

theorem scanChar_laws :
    (∀ xs : Str, scanCharAux xs ≤ xs.length) ∧
    (∀ xs : Str, scanCharAux (39 :: xs) = 1) ∧
    (∀ (c : Nat) (cs : Str), scanCharAux (92 :: c :: cs) =
      2 + scanCharAux cs) ∧
    scanCharAux [92] = 1 ∧
    (∀ source start, start ≤ source.length →
      start ≤ scanCharEnd source start ∧
        scanCharEnd source start ≤ source.length) ∧
    (∀ source start, start < source.length →
      scanCharEnd source start =
        start + 1 + scanCharAux (source.drop (start + 1))) ∧
    scanCharEnd [39, 97, 39] 0 = 3 ∧
    scanCharEnd [39, 92, 39, 98, 39] 0 = 5 ∧
    scanCharEnd [39, 97] 0 = 2 ∧
    scanCharEnd [39, 92] 0 = 2 ∧
    scanCharEnd [39, 39] 0 = 2 ∧
    scanCharEnd [39, 97] 2 = 2 ∧
    scanCharEnd [39, 97] 5 = 2 := by
  have aux_le : ∀ xs : Str, scanCharAux xs ≤ xs.length := by
    have key : ∀ n : Nat, ∀ ys : Str, ys.length = n →
        scanCharAux ys ≤ ys.length := by
      intro n
      induction n using Nat.strongRecOn with
      | ind n ih =>
        intro ys hlen
        cases ys with
        | nil => simp [scanCharAux]
        | cons c cs =>
          by_cases hq : c = 39
          · subst hq; simp [scanCharAux]
          · by_cases hb : c = 92
            · subst hb
              cases cs with
              | nil => simp [scanCharAux]
              | cons d ds =>
                have hlt : ds.length < n := by
                  rw [← hlen]; simp; omega
                have hih := ih ds.length hlt ds rfl
                simp [scanCharAux]
                omega
            · have hq' : ¬ c = 39 := hq
              have hb' : ¬ c = 92 := hb
              have hlt : cs.length < n := by
                rw [← hlen]; simp
              have hih := ih cs.length hlt cs rfl
              simp [scanCharAux, hb']
              omega
    intro xs; exact key xs.length xs rfl
  refine ⟨aux_le, ?_, ?_, by decide, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro xs; simp [scanCharAux]
  · intro c cs; simp [scanCharAux]
  · intro source start hstart
    unfold scanCharEnd
    by_cases h : start < source.length
    · rw [ite_eq_left h]
      have hdrop := aux_le (source.drop (start + 1))
      rw [List.length_drop] at hdrop
      constructor <;> omega
    · rw [ite_eq_right h]
      omega
  · intro source start h
    unfold scanCharEnd
    rw [ite_eq_left h]

/-- `zigast_line_comment_match_end` body scan: counts through LF/CRLF (inclusive)
    or to the end, returning `none` on forbidden control bytes (except tab) or
    DEL (127). -/
def optSucc : Option Nat → Option Nat
  | some n => some (1 + n)
  | none => none

def lineCommentBody : Str → Option Nat
  | [] => some 0
  | 10 :: _ => some 1
  | 13 :: 10 :: _ => some 2
  | c :: cs =>
      if c < 32 then
        if c = 9 then optSucc (lineCommentBody cs) else none
      else if c = 127 then none
      else optSucc (lineCommentBody cs)

def lineCommentBodyEnd (start : Nat) (xs : Str) : Int :=
  match lineCommentBody xs with
  | some k => (start + k : Int)
  | none => -1

/-- `zigast_line_comment_match_end`: returns the offset after a valid `//`
    comment line, or `-1` for non-comments, doc comments (`//!`, `///`),
    invalid control bytes, or lone CR. -/
def lineCommentMatchEnd (source : Str) (pos : Nat) : Int :=
  match source.drop pos with
  | 47 :: 47 :: rest =>
      match rest with
      | 47 :: 47 :: rest2 => lineCommentBodyEnd (pos + 4) rest2
      | 47 :: _ => -1
      | 33 :: _ => -1
      | _ => lineCommentBodyEnd (pos + 2) rest
  | _ => -1

theorem lineCommentBody_laws :
    (∀ xs : Str, ∀ n : Nat, lineCommentBody xs = some n → n ≤ xs.length) ∧
    (∀ xs : Str, (∀ x ∈ xs, 32 ≤ x ∧ x ≠ 127) →
      lineCommentBody xs = some xs.length) ∧
    lineCommentBody [] = some 0 ∧
    (∀ rest : Str, lineCommentBody (10 :: rest) = some 1) ∧
    (∀ rest : Str, lineCommentBody (13 :: 10 :: rest) = some 2) ∧
    (∀ cs : Str, lineCommentBody (9 :: cs) = optSucc (lineCommentBody cs)) ∧
    (∀ (c : Nat) (cs : Str), c < 32 → c ≠ 9 → c ≠ 10 → c ≠ 13 →
      lineCommentBody (c :: cs) = none) ∧
    (∀ rest : Str, lineCommentBody (13 :: 120 :: rest) = none) ∧
    (∀ rest : Str, lineCommentBody (127 :: rest) = none) ∧
    lineCommentBody (S "abc") = some 3 ∧
    lineCommentBody [97, 10, 98] = some 2 ∧
    lineCommentBody [97, 13, 10, 98] = some 3 ∧
    lineCommentBody [97, 9, 98] = some 3 ∧
    lineCommentBody [97, 1] = none ∧
    lineCommentBody [97, 13, 98] = none ∧
    lineCommentBody [97, 127] = none := by
  have bound : ∀ xs : Str, ∀ n : Nat, lineCommentBody xs = some n →
      n ≤ xs.length := by
    intro xs
    induction xs with
    | nil =>
        intro n h
        simp [lineCommentBody] at h
        omega
    | cons c cs ih =>
        intro n h
        by_cases h10 : c = 10
        · subst h10
          have hn : lineCommentBody (10 :: cs) = some 1 := by simp [lineCommentBody]
          rw [hn] at h
          have hn1 : 1 = n := by simpa using h
          subst hn1
          simp
        · by_cases h13 : c = 13
          · subst h13
            cases cs with
            | nil =>
                simp [lineCommentBody] at h
            | cons d ds =>
                by_cases hd : d = 10
                · subst hd
                  have hn : lineCommentBody (13 :: 10 :: ds) = some 2 := by
                    simp [lineCommentBody]
                  rw [hn] at h
                  have hn2 : 2 = n := by simpa using h
                  subst hn2
                  simp
                · have hbody : lineCommentBody (13 :: d :: ds) = none := by
                    simp [lineCommentBody, hd]
                  rw [hbody] at h; simp at h
          · by_cases hlt : c < 32
            · by_cases h9 : c = 9
              · subst h9
                have hcs : optSucc (lineCommentBody cs) = some n := by
                  have hstep : lineCommentBody (9 :: cs) =
                      optSucc (lineCommentBody cs) := by simp [lineCommentBody]
                  rw [hstep] at h
                  exact h
                cases hb : lineCommentBody cs with
                | none => simp [optSucc, hb] at hcs
                | some k =>
                    simp [optSucc, hb] at hcs
                    have hk := ih k hb
                    subst hcs
                    simp only [List.length_cons]
                    omega
              · have hbody : lineCommentBody (c :: cs) = none := by
                  simp [lineCommentBody, h13, hlt, h9]
                rw [hbody] at h; simp at h
            · by_cases h127 : c = 127
              · subst h127
                simp [lineCommentBody] at h
              · have hcs : optSucc (lineCommentBody cs) = some n := by
                  have hstep : lineCommentBody (c :: cs) =
                      optSucc (lineCommentBody cs) := by
                    simp [lineCommentBody, h10, h13, hlt, h127]
                  rw [hstep] at h
                  exact h
                cases hb : lineCommentBody cs with
                | none => simp [optSucc, hb] at hcs
                | some k =>
                    simp [optSucc, hb] at hcs
                    have hk := ih k hb
                    subst hcs
                    simp only [List.length_cons]
                    omega
  have plain : ∀ xs : Str, (∀ x ∈ xs, 32 ≤ x ∧ x ≠ 127) →
      lineCommentBody xs = some xs.length := by
    intro xs h
    induction xs with
    | nil => simp [lineCommentBody]
    | cons c cs ih =>
        have hc := h c (by simp)
        have hcs : ∀ x ∈ cs, 32 ≤ x ∧ x ≠ 127 :=
          fun x hx => h x (by simp [hx])
        have hc10 : ¬ c = 10 := by omega
        have hc13 : ¬ c = 13 := by omega
        have hclt : ¬ c < 32 := by omega
        have hc127 : ¬ c = 127 := by omega
        have hrec := ih hcs
        have hstep : lineCommentBody (c :: cs) = optSucc (lineCommentBody cs) := by
          simp [lineCommentBody, hc10, hc13, hclt, hc127]
        rw [hstep, hrec]
        simp only [optSucc, List.length_cons]
        simp [Nat.add_comm]
  refine ⟨bound, plain, by decide, ?_, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro rest; simp [lineCommentBody]
  · intro rest; simp [lineCommentBody]
  · intro cs; simp [lineCommentBody]
  · intro c cs h1 h9 h10 h13
    simp [lineCommentBody, h10, h13, h1, h9]
  · intro rest; simp [lineCommentBody]
  · intro rest; simp [lineCommentBody]

theorem lineCommentMatchEnd_laws :
    (∀ source pos, (∀ rest, source.drop pos ≠ 47 :: 47 :: rest) →
      lineCommentMatchEnd source pos = -1) ∧
    (∀ source pos rest, source.drop pos = 47 :: 47 :: 33 :: rest →
      lineCommentMatchEnd source pos = -1) ∧
    (∀ source pos, source.drop pos = [47, 47, 47] →
      lineCommentMatchEnd source pos = -1) ∧
    (∀ source pos (c : Nat) (rest : Str),
      source.drop pos = 47 :: 47 :: 47 :: c :: rest → c ≠ 47 →
      lineCommentMatchEnd source pos = -1) ∧
    (∀ source pos rest, source.drop pos = 47 :: 47 :: 47 :: 47 :: rest →
      lineCommentMatchEnd source pos = lineCommentBodyEnd (pos + 4) rest) ∧
    (∀ source pos, source.drop pos = [47, 47] →
      lineCommentMatchEnd source pos = (pos + 2 : Int)) ∧
    (∀ source pos (c : Nat) (rest : Str),
      source.drop pos = 47 :: 47 :: c :: rest → c ≠ 47 → c ≠ 33 →
      lineCommentMatchEnd source pos =
        lineCommentBodyEnd (pos + 2) (c :: rest)) ∧
    (∀ start xs, lineCommentBody xs = none →
      lineCommentBodyEnd start xs = -1) ∧
    lineCommentMatchEnd (S "// hi\nx") 0 = 6 ∧
    lineCommentMatchEnd (S "//\n") 0 = 3 ∧
    lineCommentMatchEnd (S "//") 0 = 2 ∧
    lineCommentMatchEnd (S "//a\r\nb") 0 = 5 ∧
    lineCommentMatchEnd (S "///x\n") 0 = -1 ∧
    lineCommentMatchEnd (S "//! d") 0 = -1 ∧
    lineCommentMatchEnd (S "////x\n") 0 = 6 ∧
    lineCommentMatchEnd (S "x// y") 1 = 5 ∧
    lineCommentMatchEnd [47, 47, 97, 1] 0 = -1 ∧
    lineCommentMatchEnd [47, 47, 97, 127] 0 = -1 ∧
    lineCommentMatchEnd [47, 47, 97, 13, 120] 0 = -1 ∧
    lineCommentMatchEnd [47, 47, 13, 10] 0 = 4 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide⟩
  · intro source pos h
    unfold lineCommentMatchEnd
    cases hd : source.drop pos with
    | nil => simp [hd]
    | cons a r =>
      cases r with
      | nil => simp [hd]
      | cons b r2 =>
        by_cases ha : a = 47
        · subst ha
          by_cases hb : b = 47
          · subst hb
            exfalso; exact h r2 hd
          · simp [hd, hb]
        · simp [hd, ha]
  · intro source pos rest hd
    unfold lineCommentMatchEnd
    rw [hd]
    simp
  · intro source pos hd
    unfold lineCommentMatchEnd
    rw [hd]
    simp
  · intro source pos c rest hd hc
    unfold lineCommentMatchEnd
    rw [hd]
    simp [hc]
  · intro source pos rest hd
    unfold lineCommentMatchEnd
    rw [hd]
    simp
  · intro source pos hd
    unfold lineCommentMatchEnd
    rw [hd]
    simp [lineCommentBodyEnd, lineCommentBody]
  · intro source pos c rest hd hc1 hc2
    unfold lineCommentMatchEnd
    rw [hd]
    simp [hc1, hc2]
  · intro start xs h
    unfold lineCommentBodyEnd
    rw [h]

/-- `zigast_skip_whitespace_only`: skips only ASCII whitespace (not comments). -/
def wsScan : Str → Nat
  | [] => 0
  | c :: cs => if spaceCode c then 1 + wsScan cs else 0

def skipWhitespaceOnly (source : Str) (start : Nat) : Nat :=
  start + wsScan (source.drop start)

/-- A comment is a `//` not followed by a doc marker (`/` or `!`). -/
def isCommentStart : Str → Bool
  | 47 :: 47 :: _ => true
  | _ => false

def isDocMarker : Str → Bool
  | 47 :: 47 :: third :: _ => third = 47 ∨ third = 33
  | _ => false

/-- Fuel-driven model of the source `zigast_skip` loop (excluding the BOM
    adjustment, which is handled in `skip`). -/
def skipFuel (source : Str) : Nat → Str → Nat
  | 0, _ => 0
  | _ + 1, [] => 0
  | fuel + 1, rest@(c :: cs) =>
      if spaceCode c then 1 + skipFuel source fuel cs
      else if isCommentStart rest then
        if isDocMarker rest then 0
        else
          let k := lineCommentScan rest
          k + skipFuel source fuel (rest.drop k)
      else 0

def skipRel (source : Str) (rest : Str) : Nat :=
  skipFuel source (rest.length + 1) rest

def skipStop : Str → Bool
  | [] => true
  | rest@(c :: _) =>
      if spaceCode c then false
      else if isCommentStart rest then isDocMarker rest
      else true

/-- `zigast_skip`: skip an optional initial BOM, ASCII whitespace and
    non-doc `//` comments. -/
def skip (source : Str) (start : Nat) : Nat :=
  if start = 0 ∧ startsBom source then
    3 + skipRel source (source.drop 3)
  else
    start + skipRel source (source.drop start)

theorem skip_laws :
    (∀ xs : Str, wsScan xs ≤ xs.length) ∧
    (∀ xs : Str, (∀ x ∈ xs, spaceCode x = true) → wsScan xs = xs.length) ∧
    (∀ (source : Str) (start : Nat), start ≤ source.length →
      start ≤ skipWhitespaceOnly source start ∧
        skipWhitespaceOnly source start ≤ source.length) ∧
    (∀ (source : Str) (rest : Str), skipRel source rest ≤ rest.length) ∧
    (∀ (source : Str) (rest : Str),
      skipStop (rest.drop (skipRel source rest)) = true) ∧
    (∀ (source : Str) (rest : Str),
      skipRel source (rest.drop (skipRel source rest)) = 0) ∧
    (∀ (source : Str) (start : Nat), start ≤ source.length →
      start ≤ skip source start ∧ skip source start ≤ source.length) ∧
    (∀ (source : Str) (start : Nat), start ≤ source.length →
      skip source (skip source start) = skip source start) ∧
    (∀ (source : Str) (start : Nat), start ≤ source.length →
      skip source start < source.length →
      ∀ (c : Nat) (rest : Str),
        source.drop (skip source start) = c :: rest → spaceCode c = false) ∧
    (∀ (source : Str), startsBom source = true →
      skip source 0 = skip source 3 ∧ 3 ≤ skip source 0) ∧
    skipWhitespaceOnly (S "  \t\n x") 0 = 5 ∧
    skipWhitespaceOnly (S "x y") 0 = 0 ∧
    skipWhitespaceOnly (S " \n") 0 = 2 ∧
    skip (S "  // c\n  x") 0 = 9 ∧
    skip (S "/// doc") 0 = 0 ∧
    skip [239, 187, 191, 32, 120] 0 = 4 ∧
    skip (S "  +") 0 = 2 ∧
    skip (S "// c") 0 = 4 := by
  have ws_le : ∀ xs : Str, wsScan xs ≤ xs.length := by
    intro xs
    induction xs with
    | nil => simp [wsScan]
    | cons c cs ih =>
        unfold wsScan
        by_cases h : spaceCode c = true
        · rw [ite_eq_left h]; simp only [List.length_cons]; omega
        · rw [ite_eq_right h]; omega
  have ws_all : ∀ xs : Str, (∀ x ∈ xs, spaceCode x = true) →
      wsScan xs = xs.length := by
    intro xs h
    induction xs with
    | nil => simp [wsScan]
    | cons c cs ih =>
        have hc : spaceCode c = true := h c (by simp)
        have hcs : ∀ x ∈ cs, spaceCode x = true :=
          fun x hx => h x (by simp [hx])
        unfold wsScan
        rw [ite_eq_left hc, ih hcs]
        simp
        omega
  have lcs_le : ∀ xs : Str, lineCommentScan xs ≤ xs.length := by
    intro xs
    induction xs with
    | nil => simp [lineCommentScan]
    | cons c cs ih =>
        unfold lineCommentScan
        by_cases h : c = 10
        · rw [ite_eq_left h]; omega
        · rw [ite_eq_right h]; simp only [List.length_cons]; omega
  have lcs_prefix2 : ∀ (third : Nat) (rest : Str),
      2 ≤ lineCommentScan (47 :: 47 :: third :: rest) := by
    intro third rest
    have h47 : ¬ ((47 : Nat) = 10) := by decide
    cases rest with
    | nil =>
        have : lineCommentScan ([47, 47, third] : Str) =
            2 + lineCommentScan [third] := by
          rw [lineCommentScan.eq_2, lineCommentScan.eq_2]
          rw [ite_eq_right h47, ite_eq_right h47]
          omega
        rw [show (47 :: 47 :: third :: ([] : Str)) = [47, 47, third] by rfl, this]
        omega
    | cons r rs =>
        have : lineCommentScan (47 :: 47 :: third :: r :: rs) =
            2 + lineCommentScan (third :: r :: rs) := by
          rw [lineCommentScan.eq_2, lineCommentScan.eq_2]
          rw [ite_eq_right h47, ite_eq_right h47]
          omega
        rw [this]
        omega
  have lcs_pair : 2 ≤ lineCommentScan [47, 47] := by decide
  have lcs_prefix2_any : ∀ tail : Str, 2 ≤ lineCommentScan (47 :: 47 :: tail) := by
    intro tail
    cases tail with
    | nil => exact lcs_pair
    | cons third rest => exact lcs_prefix2 third rest
  have isCommentStart_true : ∀ rest : Str, isCommentStart rest = true →
      ∃ tail, rest = 47 :: 47 :: tail := by
    intro rest h
    cases rest with
    | nil => simp [isCommentStart] at h
    | cons c cs =>
      cases cs with
      | nil => simp [isCommentStart] at h
      | cons x xs =>
        by_cases hc : c = 47
        · subst hc
          by_cases hx : x = 47
          · subst hx; exact ⟨xs, rfl⟩
          · simp [isCommentStart, hx] at h
        · simp [isCommentStart, hc] at h
  have skipFuel_le : ∀ (source : Str) (fuel : Nat) (rest : Str),
      skipFuel source fuel rest ≤ rest.length := by
    intro source fuel
    induction fuel with
    | zero => intro rest; simp [skipFuel]
    | succ fuel ih =>
      intro rest
      cases rest with
      | nil => simp [skipFuel]
      | cons c cs =>
        rw [skipFuel.eq_3]
        by_cases hs : spaceCode c = true
        · rw [ite_eq_left hs]
          simp only [List.length_cons]
          have := ih cs; omega
        · rw [ite_eq_right hs]
          by_cases hcomm : isCommentStart (c :: cs) = true
          · rw [ite_eq_left hcomm]
            by_cases hdoc : isDocMarker (c :: cs) = true
            · rw [ite_eq_left hdoc]; omega
            · rw [ite_eq_right hdoc]
              dsimp only
              have hk := lcs_le (c :: cs)
              have hdrop := ih ((c :: cs).drop (lineCommentScan (c :: cs)))
              rw [List.length_drop] at hdrop
              omega
          · rw [ite_eq_right hcomm]
            simp
  have skipRel_le : ∀ (source rest : Str),
      skipRel source rest ≤ rest.length := by
    intro source rest
    unfold skipRel
    exact skipFuel_le source (rest.length + 1) rest
  have skipStop_cons_nonspace : ∀ (c : Nat) (cs : Str),
      spaceCode c = false →
      skipStop (c :: cs) =
        (if isCommentStart (c :: cs) then isDocMarker (c :: cs) else true) := by
    intro c cs hs
    rw [skipStop]
    rw [ite_eq_right (by simp [hs] : ¬ (spaceCode c = true))]
  have skipFuel_zero_of_stop : ∀ (source : Str) (fuel : Nat) (rest : Str),
      rest.length < fuel → skipStop rest = true → skipFuel source fuel rest = 0 := by
    intro source fuel
    induction fuel with
    | zero => intro rest hlt hstop; omega
    | succ fuel ih =>
      intro rest hlt hstop
      cases rest with
      | nil => simp [skipFuel]
      | cons c cs =>
        rw [skipFuel.eq_3]
        by_cases hs : spaceCode c = true
        · rw [ite_eq_left hs]
          have hsc : skipStop (c :: cs) = false := by
            rw [skipStop]
            rw [ite_eq_left hs]
          rw [hsc] at hstop; simp at hstop
        · rw [ite_eq_right hs]
          by_cases hcomm : isCommentStart (c :: cs) = true
          · rw [ite_eq_left hcomm]
            have hcf : spaceCode c = false := by
              cases h : spaceCode c <;> simp_all
            have hdoc : isDocMarker (c :: cs) = true := by
              have hsc := skipStop_cons_nonspace c cs hcf
              rw [hcomm] at hsc
              simp only at hsc
              rw [hsc] at hstop; exact hstop
            rw [ite_eq_left hdoc]
          · rw [ite_eq_right hcomm]
  have skipFuel_stop : ∀ (source : Str) (fuel : Nat) (rest : Str),
      rest.length < fuel → skipStop (rest.drop (skipFuel source fuel rest)) = true := by
    intro source fuel
    induction fuel with
    | zero => intro rest hlt; omega
    | succ fuel ih =>
      intro rest hlt
      cases rest with
      | nil => simp [skipFuel, skipStop]
      | cons c cs =>
        rw [skipFuel.eq_3]
        by_cases hs : spaceCode c = true
        · rw [ite_eq_left hs]
          have hcs : cs.length < fuel := by simp at hlt; omega
          have hih := ih cs hcs
          rw [show 1 + skipFuel source fuel cs = skipFuel source fuel cs + 1 by omega,
              List.drop_succ_cons]
          exact hih
        · rw [ite_eq_right hs]
          by_cases hcomm : isCommentStart (c :: cs) = true
          · rw [ite_eq_left hcomm]
            by_cases hdoc : isDocMarker (c :: cs) = true
            · rw [ite_eq_left hdoc]
              simp only [List.drop_zero]
              have hspf : spaceCode c = false := by
                cases h : spaceCode c <;> simp_all
              have hsc : skipStop (c :: cs) = true := by
                rw [skipStop_cons_nonspace c cs hspf]
                simp [hcomm, hdoc]
              exact hsc
            · rw [ite_eq_right hdoc]
              dsimp only
              have hk2 : 2 ≤ lineCommentScan (c :: cs) := by
                rcases isCommentStart_true (c :: cs) hcomm with ⟨tail, htail⟩
                rw [htail]
                exact lcs_prefix2_any tail
              have hdrop : ((c :: cs).drop (lineCommentScan (c :: cs))).length < fuel := by
                rw [List.length_drop]
                simp only [List.length_cons] at hlt ⊢
                omega
              have hih := ih ((c :: cs).drop (lineCommentScan (c :: cs))) hdrop
              rw [show lineCommentScan (c :: cs) +
                    skipFuel source fuel ((c :: cs).drop (lineCommentScan (c :: cs)))
                  = skipFuel source fuel ((c :: cs).drop (lineCommentScan (c :: cs))) +
                    lineCommentScan (c :: cs) by omega,
                  show skipFuel source fuel ((c :: cs).drop (lineCommentScan (c :: cs))) +
                    lineCommentScan (c :: cs)
                  = lineCommentScan (c :: cs) +
                    skipFuel source fuel ((c :: cs).drop (lineCommentScan (c :: cs))) by omega,
                  ← List.drop_drop]
              exact hih
          · rw [ite_eq_right hcomm]
            simp only [List.drop_zero]
            have hspf : spaceCode c = false := by
              cases h : spaceCode c <;> simp_all
            have hcf : isCommentStart (c :: cs) = false := by
              cases h : isCommentStart (c :: cs) <;> simp_all
            have hsc : skipStop (c :: cs) = true := by
              rw [skipStop_cons_nonspace c cs hspf]
              simp [hcf]
            exact hsc
  have skipRel_stop : ∀ (source rest : Str),
      skipStop (rest.drop (skipRel source rest)) = true := by
    intro source rest
    unfold skipRel
    exact skipFuel_stop source (rest.length + 1) rest (by omega)
  have skipRel_drop_zero : ∀ (source rest : Str),
      skipRel source (rest.drop (skipRel source rest)) = 0 := by
    intro source rest
    unfold skipRel
    have hstop := skipFuel_stop source (rest.length + 1) rest (by omega)
    have hlen : (rest.drop (skipFuel source (rest.length + 1) rest)).length <
        (rest.drop (skipFuel source (rest.length + 1) rest)).length + 1 := by omega
    exact skipFuel_zero_of_stop source _ _ hlen hstop
  have skip_le : ∀ source start, start ≤ source.length →
      start ≤ skip source start ∧ skip source start ≤ source.length := by
    intro source start hle
    unfold skip
    by_cases hb : start = 0 ∧ startsBom source = true
    · rw [ite_eq_left hb]
      have hb2 : startsBom source = true := hb.2
      have hlen : 3 ≤ source.length := by
        rcases (bom_laws.1 source).1 hb2 with ⟨rest, hrest⟩
        rw [hrest]; simp
      have hr := skipRel_le source (source.drop 3)
      rw [List.length_drop] at hr
      omega
    · rw [ite_eq_right hb]
      have hr := skipRel_le source (source.drop start)
      rw [List.length_drop] at hr
      omega
  have skip_idem : ∀ source start, start ≤ source.length →
      skip source (skip source start) = skip source start := by
    intro source start hle
    unfold skip
    by_cases hb : start = 0 ∧ startsBom source = true
    · rw [ite_eq_left hb]
      have hk : 3 + skipRel source (source.drop 3) ≠ 0 := by omega
      rw [ite_eq_right (show ¬ ((3 + skipRel source (source.drop 3) = 0) ∧
          startsBom source = true) from fun h => hk h.1)]
      rw [show source.drop (3 + skipRel source (source.drop 3)) =
          (source.drop 3).drop (skipRel source (source.drop 3)) by
        rw [List.drop_drop]]
      rw [skipRel_drop_zero source (source.drop 3)]
      omega
    · rw [ite_eq_right hb]
      by_cases hk0 : start + skipRel source (source.drop start) = 0
      · have hs0 : start = 0 := by omega
        subst hs0
        have hr0 : skipRel source (source.drop 0) = 0 := by omega
        have hbf : startsBom source = false := by
          cases h : startsBom source <;> simp_all
        rw [ite_eq_right (show ¬ (0 + skipRel source (source.drop 0) = 0 ∧
            startsBom source = true) by simp [hbf])]
        simp at hr0
        simp [hr0]
      · rw [ite_eq_right (show ¬ (start + skipRel source (source.drop start) = 0 ∧
          startsBom source = true) from fun h => hk0 h.1)]
        rw [show source.drop (start + skipRel source (source.drop start)) =
            (source.drop start).drop (skipRel source (source.drop start)) by
          rw [List.drop_drop]]
        rw [skipRel_drop_zero source (source.drop start)]
        omega
  have stop_head : ∀ (cs : Str), skipStop cs = true →
      ∀ (c : Nat) (rest : Str), cs = c :: rest → spaceCode c = false := by
    intro cs hst c rest hcs
    rw [hcs] at hst
    by_cases hs : spaceCode c = true
    · have hfalse : skipStop (c :: rest) = false := by
        rw [skipStop]
        rw [ite_eq_left hs]
      rw [hfalse] at hst; simp at hst
    · cases h : spaceCode c <;> simp_all
  have skip_stop_drop : ∀ source start, start ≤ source.length →
      skip source start < source.length →
      ∀ (c : Nat) (rest : Str),
        source.drop (skip source start) = c :: rest → spaceCode c = false := by
    intro source start hle hlt c rest hdrop
    unfold skip at hdrop
    by_cases hb : start = 0 ∧ startsBom source = true
    · rw [ite_eq_left hb] at hdrop
      have hstop := skipRel_stop source (source.drop 3)
      have hd : (source.drop 3).drop (skipRel source (source.drop 3)) =
          source.drop (3 + skipRel source (source.drop 3)) := by
        rw [List.drop_drop]
      rw [← hd] at hdrop
      rw [hdrop] at hstop
      exact stop_head (c :: rest) hstop c rest rfl
    · rw [ite_eq_right hb] at hdrop
      have hstop := skipRel_stop source (source.drop start)
      have hd : (source.drop start).drop (skipRel source (source.drop start)) =
          source.drop (start + skipRel source (source.drop start)) := by
        rw [List.drop_drop]
      rw [← hd] at hdrop
      rw [hdrop] at hstop
      exact stop_head (c :: rest) hstop c rest rfl
  have bom_skip : ∀ source, startsBom source = true →
      skip source 0 = skip source 3 ∧ 3 ≤ skip source 0 := by
    intro source hb
    have h0 : skip source 0 = 3 + skipRel source (source.drop 3) := by
      unfold skip
      rw [ite_eq_left (show (0 = 0 ∧ startsBom source = true) by simp [hb])]
    have h3 : skip source 3 = 3 + skipRel source (source.drop 3) := by
      unfold skip
      rw [ite_eq_right (show ¬ ((3 = 0) ∧ startsBom source = true) by omega)]
    refine ⟨by rw [h0, h3], by omega⟩
  refine ⟨ws_le, ws_all, ?_, skipRel_le, skipRel_stop, skipRel_drop_zero,
    skip_le, skip_idem, skip_stop_drop, bom_skip,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  intro source start hstart
  unfold skipWhitespaceOnly
  have hdrop := ws_le (source.drop start)
  rw [List.length_drop] at hdrop
  constructor <;> omega

/-- `zigast_skip_has_newline` model: leading spaces/tabs/CR, or a `//`
    comment whose body contains a newline, yields true. -/
def hasNewline : Str → Bool
  | [] => false
  | c :: cs => if c = 10 then true else hasNewline cs

def skipHasNewline : Str → Bool
  | [] => false
  | 10 :: _ => true
  | 32 :: cs => skipHasNewline cs
  | 9 :: cs => skipHasNewline cs
  | 13 :: cs => skipHasNewline cs
  | 47 :: 47 :: rest => hasNewline rest
  | _ => false

theorem skipHasNewline_laws :
    (∀ xs : Str, hasNewline xs = true ↔ 10 ∈ xs) ∧
    skipHasNewline [] = false ∧
    (∀ rest : Str, skipHasNewline (10 :: rest) = true) ∧
    (∀ rest : Str, skipHasNewline (32 :: rest) = skipHasNewline rest) ∧
    (∀ rest : Str, skipHasNewline (9 :: rest) = skipHasNewline rest) ∧
    (∀ rest : Str, skipHasNewline (13 :: rest) = skipHasNewline rest) ∧
    (∀ rest : Str, skipHasNewline (47 :: 47 :: rest) = hasNewline rest) ∧
    (∀ rest : Str, skipHasNewline (47 :: rest) =
      (match rest with | 47 :: r2 => hasNewline r2 | _ => false)) ∧
    (∀ source : Str, skipHasNewline source = true → 10 ∈ source) ∧
    skipHasNewline (S "  \n x") = true ∧
    skipHasNewline (S "  \t x") = false ∧
    skipHasNewline (S "// c\nx") = true ∧
    skipHasNewline (S "// c") = false ∧
    skipHasNewline (S "/// doc\nx") = true ∧
    skipHasNewline (S "/x") = false ∧
    skipHasNewline (S "x\ny") = false ∧
    skipHasNewline [239, 187, 191, 10] = false ∧
    skipHasNewline (S "//a\r\nb") = true := by
  have mem_iff : ∀ xs : Str, hasNewline xs = true ↔ 10 ∈ xs := by
    intro xs
    induction xs with
    | nil => simp [hasNewline]
    | cons c cs ih =>
        unfold hasNewline
        by_cases h : c = 10
        · subst h
          simp
        · rw [ite_eq_right h, List.mem_cons]
          constructor
          · intro hh; exact Or.inr ((ih).1 hh)
          · rintro (hc | hcs)
            · exact absurd hc.symm h
            · exact (ih).2 hcs
  have skip_cons : ∀ (c : Nat) (cs : Str), c ≠ 10 → c ≠ 32 → c ≠ 9 →
      c ≠ 13 → c ≠ 47 → skipHasNewline (c :: cs) = false := by
    intro c cs h10 h32 h9 h13 h47
    unfold skipHasNewline
    by_cases hc10 : c = 10
    · exact absurd hc10 h10
    · by_cases hc32 : c = 32
      · exact absurd hc32 h32
      · by_cases hc9 : c = 9
        · exact absurd hc9 h9
        · by_cases hc13 : c = 13
          · exact absurd hc13 h13
          · by_cases hc47 : c = 47
            · exact absurd hc47 h47
            · simp [hc10, hc32, hc9, hc13, hc47]
  have skip_47 : ∀ (c : Nat) (cs : Str), c ≠ 47 →
      skipHasNewline (47 :: c :: cs) = false := by
    intro c cs hc
    unfold skipHasNewline
    by_cases h : c = 47
    · exact absurd h hc
    · simp [h]
  have mem_imp : ∀ source : Str, skipHasNewline source = true → 10 ∈ source := by
    have key : ∀ n : Nat, ∀ source : Str, source.length = n →
        skipHasNewline source = true → 10 ∈ source := by
      intro n
      induction n using Nat.strongRecOn with
      | ind n ih =>
        intro source hlen h
        cases source with
        | nil => simp [skipHasNewline] at h
        | cons c cs =>
          by_cases h10 : c = 10
          · subst h10; simp
          · by_cases h32 : c = 32
            · subst h32
              have h' : skipHasNewline cs = true := by simpa [skipHasNewline] using h
              have hlt : cs.length < n := by
                rw [← hlen]; simp
              have hm := ih cs.length hlt cs rfl h'
              simp [hm]
            · by_cases h9 : c = 9
              · subst h9
                have h' : skipHasNewline cs = true := by simpa [skipHasNewline] using h
                have hlt : cs.length < n := by
                  rw [← hlen]; simp
                have hm := ih cs.length hlt cs rfl h'
                simp [hm]
              · by_cases h13 : c = 13
                · subst h13
                  have h' : skipHasNewline cs = true := by simpa [skipHasNewline] using h
                  have hlt : cs.length < n := by
                    rw [← hlen]; simp
                  have hm := ih cs.length hlt cs rfl h'
                  simp [hm]
                · by_cases h47 : c = 47
                  · subst h47
                    cases cs with
                    | nil => simp [skipHasNewline] at h
                    | cons d ds =>
                      by_cases hd : d = 47
                      · subst hd
                        have h' : hasNewline ds = true := by
                          simpa [skipHasNewline] using h
                        have hm := (mem_iff ds).1 h'
                        simp [hm]
                      · have hfalse := skip_47 d ds hd
                        rw [hfalse] at h; simp at h
                  · have hfalse := skip_cons c cs h10 h32 h9 h13 h47
                    rw [hfalse] at h; simp at h
    intro source h
    exact key source.length source rfl h
  refine ⟨mem_iff, by decide, ?_, ?_, ?_, ?_, ?_, ?_, mem_imp,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro rest; simp [skipHasNewline]
  · intro rest; simp [skipHasNewline]
  · intro rest; simp [skipHasNewline]
  · intro rest; simp [skipHasNewline]
  · intro rest; simp [skipHasNewline]
  · intro rest
    cases rest with
    | nil => simp [skipHasNewline]
    | cons d ds =>
      by_cases hd : d = 47
      · subst hd; simp [skipHasNewline]
      · have hf := skip_47 d ds hd
        have hm : (match d :: ds with
            | 47 :: r2 => hasNewline r2 | _ => false) = false := by
          simp [hd]
        rw [hf]; exact hm.symm

/-- `zigast_tokens_on_same_line`: no byte 10 in `[first, second)`. -/
def tokensOnSameLine (source : Str) (first second : Nat) : Bool :=
  if first ≤ second then
    decide (10 ∉ (source.drop first).take (second - first))
  else true

theorem tokensOnSameLine_iff :
    (∀ source first second, first ≤ second →
      (tokensOnSameLine source first second = true ↔
        10 ∉ (source.drop first).take (second - first))) ∧
    (∀ source first second, second < first →
      tokensOnSameLine source first second = true) ∧
    (∀ source first, tokensOnSameLine source first first = true) ∧
    (∀ source first second, first ≤ second →
      (tokensOnSameLine source first second = false ↔
        10 ∈ (source.drop first).take (second - first))) ∧
    tokensOnSameLine [97, 98, 10, 99, 100] 0 2 = true ∧
    tokensOnSameLine [97, 98, 10, 99, 100] 0 3 = false ∧
    tokensOnSameLine [97, 98, 10, 99, 100] 0 5 = false ∧
    tokensOnSameLine [97, 98, 10, 99, 100] 3 5 = true ∧
    tokensOnSameLine [97, 98, 10, 99, 100] 2 2 = true ∧
    tokensOnSameLine [97, 98, 10, 99, 100] 5 3 = true := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  · intro source first second h
    unfold tokensOnSameLine
    rw [ite_eq_left h]
    simp
  · intro source first second h
    unfold tokensOnSameLine
    have hle : ¬ first ≤ second := by omega
    rw [ite_eq_right hle]
  · intro source first
    unfold tokensOnSameLine
    rw [ite_eq_left (Nat.le_refl first)]
    simp
  · intro source first second h
    unfold tokensOnSameLine
    rw [ite_eq_left h]
    simp

/-- `zigast_char_at`: `-1` out of bounds, otherwise the character code. -/
def charAt (source : Str) (pos : Int) : Int :=
  if pos < 0 then -1
  else
    match source[pos.toNat]? with
    | some c => (c : Int)
    | none => -1

def firstCharCode (source : Str) : Int :=
  charAt source (skip source 0 : Int)

theorem charAtAndFirstChar_laws :
    (∀ (source : Str) (pos : Int), pos < 0 → charAt source pos = -1) ∧
    (∀ (source : Str) (pos : Int), (source.length : Int) ≤ pos →
      charAt source pos = -1) ∧
    (∀ (source : Str) (pos : Int) (c : Nat), 0 ≤ pos →
      source[pos.toNat]? = some c → charAt source pos = (c : Int)) ∧
    (∀ source : Str, firstCharCode source = charAt source (skip source 0 : Int)) ∧
    (∀ source : Str, skip source 0 ≥ source.length →
      firstCharCode source = -1) ∧
    (∀ (source : Str) (pos : Nat) (c : Nat), skip source 0 = pos →
      pos < source.length → source[pos]? = some c →
      firstCharCode source = (c : Int)) ∧
    firstCharCode [] = -1 ∧
    firstCharCode (S "  x") = 120 ∧
    firstCharCode (S "// c\nx") = 120 ∧
    firstCharCode (S "/// d") = 47 ∧
    firstCharCode (S "   ") = -1 ∧
    charAt (S "abc") (-1) = -1 ∧
    charAt (S "abc") 1 = 98 ∧
    charAt (S "abc") 3 = -1 ∧
    charAt (S "abc") 99 = -1 := by
  have ca_neg : ∀ (source : Str) (pos : Int), pos < 0 → charAt source pos = -1 := by
    intro source pos h
    unfold charAt
    rw [ite_eq_left h]
  have ca_oob : ∀ (source : Str) (pos : Int), (source.length : Int) ≤ pos →
      charAt source pos = -1 := by
    intro source pos h
    unfold charAt
    by_cases hneg : pos < 0
    · rw [ite_eq_left hneg]
    · rw [ite_eq_right hneg]
      have hlen : source.length ≤ pos.toNat := by omega
      rw [List.getElem?_eq_none hlen]
  have ca_get : ∀ (source : Str) (pos : Int) (c : Nat), 0 ≤ pos →
      source[pos.toNat]? = some c → charAt source pos = (c : Int) := by
    intro source pos c hnonneg hget
    unfold charAt
    have hnotneg : ¬ pos < 0 := by omega
    rw [ite_eq_right hnotneg]
    simp only [hget]
  refine ⟨ca_neg, ca_oob, ca_get, ?_, ?_, ?_, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro source; rfl
  · intro source h
    unfold firstCharCode
    apply ca_oob
    omega
  · intro source pos c hp hlt hget
    unfold firstCharCode
    rw [hp]
    apply ca_get
    · omega
    · simpa using hget

structure SourceLocation where
  line : Nat
  column : Nat
  lineStart : Nat
  deriving DecidableEq, Repr

def newlineCount : Str → Nat
  | [] => 0
  | c :: cs => if c = 10 then 1 + newlineCount cs else newlineCount cs

def locScan (idx line col lineStart : Nat) : Str → SourceLocation
  | [] => ⟨line, col, lineStart⟩
  | c :: cs =>
      if c = 10 then locScan (idx + 1) (line + 1) 1 (idx + 1) cs
      else locScan (idx + 1) line (col + 1) lineStart cs

def locLimit (n : Nat) (offset : Int) : Nat :=
  if offset < 0 then 0
  else if offset < (n : Int) then offset.toNat else n

def sourceLocation (source : Str) (offset : Int) : SourceLocation :=
  locScan 0 1 1 0 (source.take (locLimit source.length offset))

theorem sourceLocation_laws :
    (∀ xs : Str, newlineCount xs ≤ xs.length) ∧
    (∀ (idx line col ls : Nat) (xs : Str),
      (locScan idx line col ls xs).line = line + newlineCount xs) ∧
    (∀ (idx line col ls : Nat) (xs : Str), 1 ≤ col →
      1 ≤ (locScan idx line col ls xs).column) ∧
    (∀ xs : Str, (∀ x ∈ xs, x ≠ 10) →
      locScan 0 1 1 0 xs = ⟨1, 1 + xs.length, 0⟩) ∧
    (∀ pre rest : Str, (∀ x ∈ pre, x ≠ 10) → (∀ x ∈ rest, x ≠ 10) →
      locScan 0 1 1 0 (pre ++ 10 :: rest) =
        ⟨2, 1 + rest.length, pre.length + 1⟩) ∧
    (∀ source offset,
      sourceLocation source offset =
        locScan 0 1 1 0 (source.take (locLimit source.length offset))) ∧
    sourceLocation [97, 98, 10, 99, 100] 0 = ⟨1, 1, 0⟩ ∧
    sourceLocation [97, 98, 10, 99, 100] 1 = ⟨1, 2, 0⟩ ∧
    sourceLocation [97, 98, 10, 99, 100] 2 = ⟨1, 3, 0⟩ ∧
    sourceLocation [97, 98, 10, 99, 100] 3 = ⟨2, 1, 3⟩ ∧
    sourceLocation [97, 98, 10, 99, 100] 4 = ⟨2, 2, 3⟩ ∧
    sourceLocation [97, 98, 10, 99, 100] 10 = ⟨2, 3, 3⟩ ∧
    sourceLocation [97, 98, 10, 99, 100] (-1) = ⟨1, 1, 0⟩ := by
  have nl_le : ∀ xs : Str, newlineCount xs ≤ xs.length := by
    intro xs
    induction xs with
    | nil => simp [newlineCount]
    | cons c cs ih =>
        rw [newlineCount.eq_2]
        by_cases h : c = 10
        · rw [ite_eq_left h]; simp only [List.length_cons]; omega
        · rw [ite_eq_right h]; simp only [List.length_cons]; omega
  have line_law : ∀ (idx line col ls : Nat) (xs : Str),
      (locScan idx line col ls xs).line = line + newlineCount xs := by
    intro idx line col ls xs
    induction xs generalizing idx line col ls with
    | nil => simp [locScan, newlineCount]
    | cons c cs ih =>
        unfold locScan
        by_cases h : c = 10
        · rw [ite_eq_left h]
          rw [ih]
          rw [newlineCount.eq_2, ite_eq_left h]
          omega
        · rw [ite_eq_right h]
          rw [ih]
          rw [newlineCount.eq_2, ite_eq_right h]
  have col_ge : ∀ (idx line col ls : Nat) (xs : Str), 1 ≤ col →
      1 ≤ (locScan idx line col ls xs).column := by
    intro idx line col ls xs hcol
    induction xs generalizing idx line col ls with
    | nil => simp [locScan]; omega
    | cons c cs ih =>
        unfold locScan
        by_cases h : c = 10
        · rw [ite_eq_left h]; exact ih (idx+1) (line+1) 1 (idx+1) (by omega)
        · rw [ite_eq_right h]; exact ih (idx+1) line (col+1) ls (by omega)
  have sl_ext : ∀ a b : SourceLocation, a.line = b.line →
      a.column = b.column → a.lineStart = b.lineStart → a = b := by
    intro a b h1 h2 h3
    cases a with
    | mk l1 c1 s1 =>
      cases b with
      | mk l2 c2 s2 => simp_all
  have noNL : ∀ (idx line col ls : Nat) (xs : Str),
      (∀ x ∈ xs, x ≠ 10) →
      locScan idx line col ls xs = ⟨line, col + xs.length, ls⟩ := by
    intro idx line col ls xs h
    induction xs generalizing idx line col ls with
    | nil => simp [locScan]
    | cons c cs ih =>
        have hc : c ≠ 10 := h c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ 10 := fun x hx => h x (by simp [hx])
        unfold locScan
        rw [ite_eq_right hc, ih (idx+1) line (col+1) ls hcs]
        simp only [List.length_cons]
        apply sl_ext <;> simp <;> omega
  have newlineLaw : ∀ (idx line col ls : Nat) (pre rest : Str),
      (∀ x ∈ pre, x ≠ 10) → (∀ x ∈ rest, x ≠ 10) →
      locScan idx line col ls (pre ++ 10 :: rest) =
        ⟨line + 1, 1 + rest.length, idx + pre.length + 1⟩ := by
    intro idx line col ls pre rest hp hr
    induction pre generalizing idx line col ls with
    | nil =>
        simp only [List.nil_append]
        unfold locScan
        rw [ite_eq_left (show (10 : Nat) = 10 from rfl)]
        have hrest := noNL (idx+1) (line+1) 1 (idx+1) rest hr
        rw [hrest]
        apply sl_ext <;> simp <;> omega
    | cons c cs ih =>
        have hc : c ≠ 10 := hp c (by simp)
        have hcs : ∀ x ∈ cs, x ≠ 10 := fun x hx => hp x (by simp [hx])
        simp only [List.cons_append]
        have hne : ¬ ((c : Nat) = 10) := hc
        unfold locScan
        rw [ite_eq_right hne]
        have hrec := ih (idx+1) line (col+1) ls hcs
        rw [hrec]
        simp only [List.length_cons]
        apply sl_ext <;> simp <;> omega
  refine ⟨nl_le, line_law, col_ge, ?_, ?_, (fun _ _ => rfl),
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro xs h
    have := noNL 0 1 1 0 xs h
    simpa using this
  · intro pre rest hp hr
    have := newlineLaw 0 1 1 0 pre rest hp hr
    simpa using this

/-- `zigast_get_node_source` clamps and slices `source[start..stop]`. -/
def clampStart (start : Int) : Nat :=
  if start < 0 then 0 else start.toNat

def clampStop (n : Nat) (stop : Int) : Nat :=
  if stop < 0 then 0
  else if stop > (n : Int) then n
  else stop.toNat

def getNodeSource (source : Str) (start stop : Int) : Str :=
  let s := clampStart start
  let e := clampStop source.length stop
  if s ≥ e then [] else (source.drop s).take (e - s)

theorem getNodeSource_laws :
    (∀ source start stop, stop ≤ start → getNodeSource source start stop = []) ∧
    (∀ source start stop, stop ≤ 0 → getNodeSource source start stop = []) ∧
    (∀ source start stop, 0 ≤ start → start ≤ stop →
      stop ≤ (source.length : Int) →
      getNodeSource source start stop =
        (source.drop start.toNat).take (stop.toNat - start.toNat)) ∧
    (∀ source start stop, 0 ≤ start → start ≤ stop →
      stop ≤ (source.length : Int) →
      (getNodeSource source start stop).length =
        stop.toNat - start.toNat) ∧
    (∀ source start stop, (getNodeSource source start stop).length ≤
      source.length) ∧
    (∀ source stop, getNodeSource source (-3) stop =
      getNodeSource source 0 stop) ∧
    (∀ source start,
      getNodeSource source start ((source.length : Int) + 5) =
        getNodeSource source start (source.length : Int)) ∧
    getNodeSource (S "abcdef") 0 3 = S "abc" ∧
    getNodeSource (S "abcdef") (-5) 3 = S "abc" ∧
    getNodeSource (S "abcdef") 2 99 = S "cdef" ∧
    getNodeSource (S "abcdef") 5 2 = [] ∧
    getNodeSource (S "abcdef") 7 9 = [] ∧
    getNodeSource (S "abcdef") 0 0 = [] ∧
    getNodeSource (S "abcdef") (-2) (-1) = [] := by
  have cs_eq : ∀ a : Int, 0 ≤ a → clampStart a = a.toNat := by
    intro a h
    unfold clampStart
    rw [ite_eq_right (by omega : ¬ a < 0)]
  have ce_eq : ∀ (n : Nat) (b : Int), 0 ≤ b → b ≤ (n : Int) →
      clampStop n b = b.toNat := by
    intro n b h0 hle
    unfold clampStop
    rw [ite_eq_right (by omega : ¬ b < 0)]
    rw [ite_eq_right (by omega : ¬ b > (n : Int))]
  have ce_zero : ∀ (n : Nat) (b : Int), b ≤ 0 → clampStop n b = 0 := by
    intro n b h
    unfold clampStop
    by_cases hb : b < 0
    · rw [ite_eq_left hb]
    · rw [ite_eq_right hb]
      have hb0 : b = 0 := by omega
      subst hb0
      rw [ite_eq_right (by omega : ¬ (0 : Int) > (n : Int))]
      rfl
  have valid_eq : ∀ source start stop, 0 ≤ start → start ≤ stop →
      stop ≤ (source.length : Int) →
      getNodeSource source start stop =
        (source.drop start.toNat).take (stop.toNat - start.toNat) := by
    intro source start stop h0 hle hbound
    have hs := cs_eq start h0
    have he := ce_eq source.length stop (by omega) (by omega)
    unfold getNodeSource
    dsimp only
    rw [hs, he]
    by_cases hge : start.toNat ≥ stop.toNat
    · have hst : stop.toNat ≤ start.toNat := by omega
      have heq : start.toNat = stop.toNat := by omega
      rw [ite_eq_left hge, heq]
      simp
    · rw [ite_eq_right hge]
  refine ⟨?_, ?_, valid_eq, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro source start stop h
    unfold getNodeSource
    dsimp only
    have hse : clampStart start ≥ clampStop source.length stop := by
      by_cases hs : start < 0
      · have hneg : stop < 0 := by omega
        have hcs : clampStart start = 0 := by
          unfold clampStart; rw [ite_eq_left hs]
        rw [hcs, ce_zero source.length stop (by omega)]
        exact Nat.zero_le _
      · have hs0 : 0 ≤ start := by omega
        rw [cs_eq start hs0]
        by_cases hstop : stop < 0
        · rw [ce_zero source.length stop (by omega)]
          exact Nat.zero_le _
        · have hstop0 : 0 ≤ stop := by omega
          by_cases hgt : stop > (source.length : Int)
          · have he : clampStop source.length stop = source.length := by
              unfold clampStop
              rw [ite_eq_right (by omega), ite_eq_left hgt]
            have hgtn : source.length < stop.toNat := Int.lt_toNat.2 hgt
            have hst : stop.toNat ≤ start.toNat := Int.toNat_le_toNat h
            rw [he]; omega
          · have he := ce_eq source.length stop hstop0 (by omega)
            have hst : stop.toNat ≤ start.toNat := Int.toNat_le_toNat h
            rw [he]; exact hst
    rw [ite_eq_left hse]
  · intro source start stop h
    unfold getNodeSource
    dsimp only
    rw [ce_zero source.length stop h]
    have hse : clampStart start ≥ 0 := Nat.zero_le _
    rw [ite_eq_left hse]
  · intro source start stop h0 hle hbound
    rw [valid_eq source start stop h0 hle hbound]
    simp only [List.length_take, List.length_drop]
    have h1 : stop.toNat - start.toNat ≤ source.length - start.toNat := by
      omega
    rw [Nat.min_eq_left h1]
  · intro source start stop
    unfold getNodeSource
    dsimp only
    by_cases hse : clampStart start ≥ clampStop source.length stop
    · rw [ite_eq_left hse]; simp
    · rw [ite_eq_right hse]
      simp only [List.length_take, List.length_drop]
      have hmin := Nat.min_le_right
        (clampStop source.length stop - clampStart start)
        (source.length - clampStart start)
      have hsub := Nat.sub_le source.length (clampStart start)
      omega
  · intro source stop
    simp [getNodeSource, clampStart]
  · intro source start
    unfold getNodeSource
    have he1 : clampStop source.length ((source.length : Int) + 5) =
        source.length := by
      unfold clampStop
      rw [ite_eq_right (by omega : ¬ ((source.length : Int) + 5) < 0)]
      rw [ite_eq_left (by omega : ((source.length : Int) + 5) >
        (source.length : Int))]
    have he2 : clampStop source.length (source.length : Int) =
        source.length := by
      unfold clampStop
      rw [ite_eq_right (by omega : ¬ (source.length : Int) < 0)]
      rw [ite_eq_right (by omega : ¬ (source.length : Int) >
        (source.length : Int))]
      simp
    simp only [he1, he2]

/-- `zigast_error_offset` model over token (tag, start) pairs: tracks
    independent delimiter counters and reports the first unmatched closing
    delimiter, or length for leftover opens, or -1 when balanced. -/
def errorOffsetScan (sourceLen : Nat) :
    List (Str × Nat) → Nat → Nat → Nat → Int
  | [], dp, db, dc =>
      if dp ≠ 0 ∨ db ≠ 0 ∨ dc ≠ 0 then (sourceLen : Int) else -1
  | (tag, st) :: rest, dp, db, dc =>
      if tag = S "l_paren" then
        errorOffsetScan sourceLen rest (dp + 1) db dc
      else if tag = S "r_paren" then
        if dp = 0 then (st : Int)
        else errorOffsetScan sourceLen rest (dp - 1) db dc
      else if tag = S "l_bracket" then
        errorOffsetScan sourceLen rest dp (db + 1) dc
      else if tag = S "r_bracket" then
        if db = 0 then (st : Int)
        else errorOffsetScan sourceLen rest dp (db - 1) dc
      else if tag = S "l_brace" then
        errorOffsetScan sourceLen rest dp db (dc + 1)
      else if tag = S "r_brace" then
        if dc = 0 then (st : Int)
        else errorOffsetScan sourceLen rest dp db (dc - 1)
      else
        errorOffsetScan sourceLen rest dp db dc

def errorOffset (source : Str) (tokens : List (Str × Nat)) : Int :=
  errorOffsetScan source.length tokens 0 0 0

theorem errorOffsetScan_laws :
    (∀ (len : Nat) (dp db dc : Nat),
      errorOffsetScan len [] dp db dc =
        if dp ≠ 0 ∨ db ≠ 0 ∨ dc ≠ 0 then (len : Int) else -1) ∧
    (∀ (len : Nat) (rest : List (Str × Nat)) (st : Nat) (dp db dc : Nat),
      errorOffsetScan len ((S "l_paren", st) :: rest) dp db dc =
        errorOffsetScan len rest (dp + 1) db dc) ∧
    (∀ (len : Nat) (rest : List (Str × Nat)) (st : Nat) (_dp db dc : Nat),
      errorOffsetScan len ((S "r_paren", st) :: rest) 0 db dc = (st : Int)) ∧
    (∀ (len : Nat) (rest : List (Str × Nat)) (st : Nat) (dp db dc : Nat),
      errorOffsetScan len ((S "r_paren", st) :: rest) (dp + 1) db dc =
        errorOffsetScan len rest dp db dc) ∧
    (∀ (len : Nat) (rest : List (Str × Nat)) (st : Nat) (dp _db dc : Nat),
      errorOffsetScan len ((S "r_bracket", st) :: rest) dp 0 dc = (st : Int)) ∧
    (∀ (len : Nat) (rest : List (Str × Nat)) (st : Nat) (dp db _dc : Nat),
      errorOffsetScan len ((S "r_brace", st) :: rest) dp db 0 = (st : Int)) ∧
    (∀ (len : Nat) (tag : Str) (st : Nat) (rest : List (Str × Nat))
        (dp db dc : Nat),
      tag ≠ S "l_paren" → tag ≠ S "r_paren" → tag ≠ S "l_bracket" →
      tag ≠ S "r_bracket" → tag ≠ S "l_brace" → tag ≠ S "r_brace" →
      errorOffsetScan len ((tag, st) :: rest) dp db dc =
        errorOffsetScan len rest dp db dc) ∧
    errorOffsetScan 100 [] 0 0 0 = -1 ∧
    errorOffsetScan 100 [] 1 0 0 = 100 ∧
    errorOffsetScan 100 [] 0 2 0 = 100 ∧
    errorOffsetScan 100 [(S "l_paren", 1), (S "r_paren", 2)] 0 0 0 = -1 ∧
    errorOffsetScan 100 [(S "l_paren", 1), (S "l_bracket", 2),
      (S "r_paren", 3), (S "r_bracket", 4)] 0 0 0 = -1 ∧
    errorOffsetScan 100 [(S "l_brace", 1), (S "l_bracket", 2),
      (S "r_bracket", 3), (S "r_brace", 4)] 0 0 0 = -1 ∧
    errorOffsetScan 100 [(S "l_paren", 1), (S "r_brace", 2)] 0 0 0 = 2 ∧
    errorOffsetScan 100 [(S "r_paren", 5)] 0 0 0 = 5 ∧
    errorOffsetScan 100 [(S "l_paren", 1)] 0 0 0 = 100 ∧
    errorOffsetScan 100 [(S "l_paren", 1), (S "r_paren", 2),
      (S "r_paren", 3)] 0 0 0 = 3 ∧
    errorOffsetScan 100 [(S "identifier", 0), (S "l_paren", 4),
      (S "r_paren", 7)] 0 0 0 = -1 ∧
    errorOffset (S "abcd") [(S "l_paren", 1)] = 4 ∧
    errorOffset (S "abcd") [(S "r_paren", 2)] = 2 := by
  refine ⟨(fun len dp db dc => rfl), ?_, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro len rest st dp db dc
    simp [errorOffsetScan, S]
  · intro len rest st dp db dc
    simp [errorOffsetScan, S]
  · intro len rest st dp db dc
    simp [errorOffsetScan, S]
  · intro len rest st dp db dc
    simp [errorOffsetScan, S]
  · intro len rest st dp db dc
    simp [errorOffsetScan, S]
  · intro len tag st rest dp db dc h1 h2 h3 h4 h5 h6
    unfold errorOffsetScan
    rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3,
        ite_eq_right h4, ite_eq_right h5, ite_eq_right h6]
    rw [errorOffsetScan.eq_def]

/-- `zigast_scan_token` model: classify one token at `start` (no skipping). -/
def opToken (source : Str) (start : Nat) : ZToken :=
  let tag := operatorTag source start
  ⟨tag, start, start + operatorLength tag⟩

def csStartsWith92 : Str → Bool
  | 92 :: _ => true
  | _ => false

def scanToken (source : Str) (start : Nat) : ZToken :=
  match source.drop start with
  | [] => ⟨S "eof", start, start⟩
  | c :: cs =>
      if c = 34 then
        ⟨S "string_literal", start, scanStringEnd source start⟩
      else if c = 39 then
        ⟨S "char_literal", start, scanCharEnd source start⟩
      else if c == 92 && csStartsWith92 cs then
        ⟨S "multiline_string_literal_line", start,
          start + lineCommentScan (source.drop start)⟩
      else if c = 64 then
        match cs with
        | c2 :: _ =>
            if identStartCode (c2 : Int) = true then
              ⟨S "builtin", start, scanIdent source (start + 1)⟩
            else opToken source start
        | [] => opToken source start
      else if c = 47 then
        match cs with
        | 47 :: [] => ⟨S "comment", start, lineCommentEnd source start⟩
        | 47 :: third :: _ =>
            let stop := lineCommentEnd source start
            if isDocCommentStart source start = true then
              if third = 33 then
                ⟨S "container_doc_comment", start, stop⟩
              else ⟨S "doc_comment", start, stop⟩
            else ⟨S "comment", start, stop⟩
        | _ => opToken source start
      else if (48 ≤ c ∧ c ≤ 57) then
        ⟨S "number_literal", start, scanNumber source start⟩
      else if identStartCode (c : Int) = true then
        let stop := scanIdent source start
        let text := (source.drop start).take (stop - start)
        ⟨zigastKeywordTag text, start, stop⟩
      else opToken source start

theorem scanToken_laws :
    (∀ (source : Str) (start : Nat), source.drop start = [] →
      scanToken source start = ⟨S "eof", start, start⟩) ∧
    (∀ (source : Str) (start : Nat) (rest : Str),
      source.drop start = 34 :: rest →
      (scanToken source start).tag = S "string_literal" ∧
      (scanToken source start).stop = scanStringEnd source start) ∧
    (∀ (source : Str) (start : Nat) (rest : Str),
      source.drop start = 39 :: rest →
      (scanToken source start).tag = S "char_literal" ∧
      (scanToken source start).stop = scanCharEnd source start) ∧
    (∀ (source : Str) (start : Nat) (rest : Str),
      source.drop start = 92 :: 92 :: rest →
      (scanToken source start).tag = S "multiline_string_literal_line" ∧
      (scanToken source start).stop =
        start + lineCommentScan (source.drop start)) ∧
    (∀ (source : Str) (start : Nat) (c2 : Nat) (rest : Str),
      source.drop start = 64 :: c2 :: rest →
      identStartCode (c2 : Int) = true →
      (scanToken source start).tag = S "builtin" ∧
      (scanToken source start).stop = scanIdent source (start + 1)) ∧
    (∀ (source : Str) (start : Nat) (_rest : Str),
      source.drop start = 47 :: 47 :: [] →
      (scanToken source start).tag = S "comment" ∧
      (scanToken source start).stop = lineCommentEnd source start) ∧
    (∀ (source : Str) (start : Nat) (third : Nat) (rest : Str),
      source.drop start = 47 :: 47 :: third :: rest →
      (scanToken source start).stop = lineCommentEnd source start ∧
      (third = 33 → (scanToken source start).tag = S "container_doc_comment") ∧
      (third = 47 → (scanToken source start).tag = S "doc_comment") ∧
      (third ≠ 33 → third ≠ 47 → (scanToken source start).tag = S "comment")) ∧
    (∀ (source : Str) (start : Nat) (c : Nat) (rest : Str),
      source.drop start = c :: rest → 48 ≤ c → c ≤ 57 →
      (scanToken source start).tag = S "number_literal" ∧
      (scanToken source start).stop = scanNumber source start) ∧
    (∀ (source : Str) (start : Nat) (c : Nat) (rest : Str),
      identStartCode (c : Int) = true → source.drop start = c :: rest →
      (scanToken source start).tag =
        zigastKeywordTag ((source.drop start).take (scanIdent source start - start)) ∧
      (scanToken source start).stop = scanIdent source start) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro source start h
    simp [scanToken, h]
  · intro source start rest h
    simp [scanToken, h]
  · intro source start rest h
    simp [scanToken, h]
  · intro source start rest h
    simp [scanToken, h, csStartsWith92]
  · intro source start c2 rest h hc
    simp [scanToken, h, hc]
  · intro source start rest h
    simp [scanToken, h]
  · intro source start third rest h
    have hstop : (scanToken source start).stop = lineCommentEnd source start := by
      simp [scanToken, h]
      by_cases hdoc : isDocCommentStart source start = true
      · rw [ite_eq_left hdoc]
        by_cases h33 : third = 33
        · rw [ite_eq_left h33]
        · rw [ite_eq_right h33]
      · rw [ite_eq_right hdoc]
    refine ⟨hstop, ?_, ?_, ?_⟩
    · intro h33
      subst h33
      have hdoc : isDocCommentStart source start = true := by
        simp [isDocCommentStart, h]
      simp [scanToken, h, hdoc]
    · intro h47
      subst h47
      have hdoc : isDocCommentStart source start = true := by
        simp [isDocCommentStart, h]
      have hne : (47 : Nat) ≠ 33 := by decide
      simp [scanToken, h, hdoc, hne]
    · intro h33 h47
      have hnd : isDocCommentStart source start = false := by
        simp [isDocCommentStart, h, h33, h47]
      simp [scanToken, h, hnd]
  · intro source start c rest h hlo hhi
    have hd : 48 ≤ c ∧ c ≤ 57 := ⟨hlo, hhi⟩
    have h34 : c ≠ 34 := by omega
    have h39 : c ≠ 39 := by omega
    have h92 : c ≠ 92 := by omega
    have h64 : c ≠ 64 := by omega
    have h47 : c ≠ 47 := by omega
    simp [scanToken, h, hd, h34, h39, h92, h64, h47]
  · intro source start c rest hident h
    have hs : ((65 ≤ (c : Int) ∧ (c : Int) ≤ 90) ∨
        (97 ≤ (c : Int) ∧ (c : Int) ≤ 122)) ∨ (c : Int) = 95 := by
      simpa [identStartCode] using hident
    have hnotdigit : ¬ (48 ≤ c ∧ c ≤ 57) := by
      rintro ⟨hlo, hhi⟩
      rcases hs with (h | h) | h <;> omega
    have h34 : c ≠ 34 := by
      intro hc; rcases hs with (h | h) | h <;> omega
    have h39 : c ≠ 39 := by
      intro hc; rcases hs with (h | h) | h <;> omega
    have h92 : c ≠ 92 := by
      intro hc; rcases hs with (h | h) | h <;> omega
    have h64 : c ≠ 64 := by
      intro hc; rcases hs with (h | h) | h <;> omega
    have h47 : c ≠ 47 := by
      intro hc; rcases hs with (h | h) | h <;> omega
    simp [scanToken, h, hident, hnotdigit, h34, h39, h92, h64, h47]
theorem scanToken_examples :
    scanToken [] 0 = ⟨S "eof", 0, 0⟩ ∧
    scanToken (S "abc") 0 = ⟨S "identifier", 0, 3⟩ ∧
    scanToken (S "pub") 0 = ⟨S "keyword_pub", 0, 3⟩ ∧
    scanToken (S "@add") 0 = ⟨S "builtin", 0, 4⟩ ∧
    scanToken (S "123;") 0 = ⟨S "number_literal", 0, 3⟩ ∧
    scanToken (S "\"hi\"") 0 = ⟨S "string_literal", 0, 4⟩ ∧
    scanToken [39, 120, 39] 0 = ⟨S "char_literal", 0, 3⟩ ∧
    scanToken [92, 92, 108, 105, 110, 101, 10] 0 =
      ⟨S "multiline_string_literal_line", 0, 6⟩ ∧
    scanToken (S "// hi\nx") 0 = ⟨S "comment", 0, 5⟩ ∧
    scanToken (S "/// d\nx") 0 = ⟨S "doc_comment", 0, 5⟩ ∧
    scanToken (S "//! d\nx") 0 = ⟨S "container_doc_comment", 0, 5⟩ ∧
    scanToken (S "<<") 0 = ⟨S "angle_bracket_angle_bracket_left", 0, 2⟩ ∧
    scanToken (S "@") 0 = ⟨S "invalid", 0, 1⟩ ∧
    scanToken (S "+") 0 = ⟨S "plus", 0, 1⟩ := by
  decide

/-- `zigast_scan_token_skipping_comments`: skip leading whitespace/comments and
    skip `comment` tokens (but not doc comments). -/
def nextSigFuel (source : Str) : Nat → Nat → ZToken
  | 0, _ => ⟨S "eof", source.length, source.length⟩
  | fuel + 1, pos =>
      let p := skip source pos
      if p < source.length then
        let t := scanToken source p
        if t.tag = S "comment" then
          nextSigFuel source fuel (skip source t.stop)
        else t
      else ⟨S "eof", source.length, source.length⟩

def nextSignificant (source : Str) (pos : Nat) : ZToken :=
  nextSigFuel source (source.length + 1) pos

def tokenizeAux (source : Str) : Nat → Nat → List ZToken
  | 0, _ => []
  | fuel + 1, pos =>
      if pos < source.length then
        let t := nextSignificant source pos
        let e := if t.stop ≤ pos then pos + 1 else t.stop
        ⟨t.tag, t.start, e⟩ :: tokenizeAux source fuel e
      else []

def tokenize (source : Str) : List ZToken :=
  tokenizeAux source (source.length + 1) 0

def tokenTags (source : Str) : List Str :=
  (tokenize source).map (fun t => t.tag)

theorem tokenize_laws :
    tokenize [] = [] ∧
    (∀ source : Str, tokenize source = [] ↔ source = []) ∧
    (∀ source : Str, tokenTags source = (tokenize source).map (fun t => t.tag)) ∧
    tokenTags (S "a+b") = [S "identifier", S "plus", S "identifier"] ∧
    tokenTags (S "(]") = [S "l_paren", S "r_bracket"] ∧
    tokenTags (S "// c\nx") = [S "identifier"] ∧
    tokenTags (S "/// d\nx") = [S "doc_comment", S "identifier"] ∧
    tokenTags (S "fn f() {}") =
      [S "keyword_fn", S "identifier", S "l_paren", S "r_paren",
       S "l_brace", S "r_brace"] ∧
    tokenTags (S " ") = [S "eof"] := by
  refine ⟨by decide, ?_, (fun _ => rfl), by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  intro source
  constructor
  · intro h
    by_cases hne : source = []
    · exact hne
    · exfalso
      have hlen : 0 < source.length := by
        cases source with
        | nil => exact absurd rfl hne
        | cons _ _ => simp
      unfold tokenize at h
      have hstep : tokenizeAux source (source.length + 1) 0 =
          (let t := nextSignificant source 0
           let e := if t.stop ≤ 0 then 0 + 1 else t.stop
           ⟨t.tag, t.start, e⟩ :: tokenizeAux source source.length e) := by
        rw [show source.length + 1 = Nat.succ source.length from rfl,
            tokenizeAux.eq_2]
        rw [ite_eq_left hlen]
      rw [hstep] at h
      dsimp only at h
      exact List.cons_ne_nil _ _ h
  · intro h
    rw [h]
    decide

/-- Stack model of `zigast_balanced`: push expected closing tag on openers,
    pop on matching closers, reject mismatches/underflow, end on empty stack. -/
def closeForOpen (tag : Str) : Option Str :=
  if tag = S "l_paren" then some (S "r_paren")
  else if tag = S "l_bracket" then some (S "r_bracket")
  else if tag = S "l_brace" then some (S "r_brace")
  else none

def isCloser (tag : Str) : Bool :=
  (tag == S "r_paren") || (tag == S "r_bracket") || (tag == S "r_brace")

def stackStep (tag : Str) (stack : List Str) : Option (List Str) :=
  match closeForOpen tag with
  | some close => some (close :: stack)
  | none =>
      if isCloser tag then
        match stack with
        | top :: rest => if top = tag then some rest else none
        | [] => none
      else some stack

def runTagStack : List Str → List Str → Option (List Str)
  | [], stack => some stack
  | tag :: rest, stack =>
      match stackStep tag stack with
      | some st => runTagStack rest st
      | none => none

def balancedTags (tags : List Str) : Bool :=
  match runTagStack tags [] with
  | some [] => true
  | _ => false

def balancedSource (source : Str) : Bool := balancedTags (tokenTags source)

theorem balanced_laws :
    closeForOpen (S "l_paren") = some (S "r_paren") ∧
    closeForOpen (S "l_bracket") = some (S "r_bracket") ∧
    closeForOpen (S "l_brace") = some (S "r_brace") ∧
    closeForOpen (S "identifier") = none ∧
    (∀ tag : Str, isCloser tag = true ↔
      tag = S "r_paren" ∨ tag = S "r_bracket" ∨ tag = S "r_brace") ∧
    (∀ (tag : Str) (stack : List Str),
      closeForOpen tag = none → isCloser tag = false →
      stackStep tag stack = some stack) ∧
    (∀ (a b : List Str) (stack : List Str),
      runTagStack (a ++ b) stack =
        match runTagStack a stack with
        | some st => runTagStack b st
        | none => none) ∧
    balancedTags [] = true ∧
    (∀ a b : List Str, balancedTags a = true → balancedTags b = true →
      balancedTags (a ++ b) = true) ∧
    balancedTags [S "l_paren", S "r_paren"] = true ∧
    balancedTags [S "l_paren", S "l_bracket", S "r_bracket", S "r_paren"] = true ∧
    balancedTags [S "l_brace", S "identifier", S "r_brace"] = true ∧
    balancedTags [S "l_paren", S "r_bracket"] = false ∧
    balancedTags [S "r_paren"] = false ∧
    balancedTags [S "l_paren"] = false ∧
    balancedTags [S "l_paren", S "l_bracket", S "r_paren", S "r_bracket"] = false ∧
    balancedSource (S "()") = true ∧
    balancedSource (S "([{}])") = true ∧
    balancedSource (S "([)]") = false ∧
    balancedSource (S "// )\n()") = true ∧
    balancedSource (S "(") = false := by
  have closerLaw : ∀ tag : Str, isCloser tag = true ↔
      tag = S "r_paren" ∨ tag = S "r_bracket" ∨ tag = S "r_brace" := by
    intro tag
    unfold isCloser
    simp only [Bool.or_eq_true, beq_iff_eq]
    constructor
    · rintro ((h | h) | h)
      · exact Or.inl h
      · exact Or.inr (Or.inl h)
      · exact Or.inr (Or.inr h)
    · rintro (h | h | h)
      · exact Or.inl (Or.inl h)
      · exact Or.inl (Or.inr h)
      · exact Or.inr h
  have stepUnknown : ∀ (tag : Str) (stack : List Str),
      closeForOpen tag = none → isCloser tag = false →
      stackStep tag stack = some stack := by
    intro tag stack hopen hcloser
    unfold stackStep
    rw [hopen]
    simp [hcloser]
  have appendLaw : ∀ (a b : List Str) (stack : List Str),
      runTagStack (a ++ b) stack =
        match runTagStack a stack with
        | some st => runTagStack b st
        | none => none := by
    intro a b stack
    induction a generalizing stack with
    | nil => simp [runTagStack]
    | cons t rest ih =>
        simp only [List.cons_append]
        rw [runTagStack.eq_2]
        cases hs : stackStep t stack with
        | none =>
            rw [runTagStack.eq_2]
            simp [hs]
        | some st =>
            rw [runTagStack.eq_2]
            simp [hs, ih st]
  have balancedNil : balancedTags [] = true := by decide
  have balancedAppend : ∀ a b : List Str, balancedTags a = true →
      balancedTags b = true → balancedTags (a ++ b) = true := by
    intro a b ha hb
    unfold balancedTags
    rw [appendLaw a b []]
    have ha' : runTagStack a [] = some [] := by
      unfold balancedTags at ha
      cases hra : runTagStack a [] with
      | none => rw [hra] at ha; simp at ha
      | some st =>
          cases st with
          | nil => rfl
          | cons x xs => rw [hra] at ha; simp at ha
    rw [ha']
    have hb' : runTagStack b [] = some [] := by
      unfold balancedTags at hb
      cases hrb : runTagStack b [] with
      | none => rw [hrb] at hb; simp at hb
      | some st =>
          cases st with
          | nil => rfl
          | cons x xs => rw [hrb] at hb; simp at hb
    simp [hb']
  refine ⟨by decide, by decide, by decide, by decide, closerLaw,
    stepUnknown, appendLaw, balancedNil, balancedAppend,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide⟩

/-- `zigast_parse_source` / `zigast_parse_tokens` / `zigast_render` model. -/
structure ZigAstModel where
  source : Str
  tokens : List ZToken
  balanced : Bool
  deriving DecidableEq, Repr

def parseSource (source : Str) : ZigAstModel :=
  ⟨source, tokenize source, balancedSource source⟩

def parseTokens (source : Str) : List ZToken := tokenize source

def parseAst (source : Str) : ZigAstModel := parseSource source

def renderAst (tree : ZigAstModel) : Str := tree.source

def renderAstAlloc (tree : ZigAstModel) : Str := tree.source

theorem astRenderAndParse_laws :
    (∀ source : Str,
      (parseSource source).source = source ∧
      (parseSource source).tokens = tokenize source ∧
      (parseSource source).balanced = balancedSource source) ∧
    (∀ source : Str, parseTokens source = tokenize source) ∧
    (∀ source : Str, parseAst source = parseSource source) ∧
    (∀ tree : ZigAstModel, renderAst tree = tree.source ∧
      renderAstAlloc tree = tree.source) ∧
    parseSource (S "x") = ⟨S "x", tokenize (S "x"), true⟩ ∧
    renderAst (parseSource (S "abc")) = S "abc" ∧
    renderAstAlloc (parseSource (S "abc")) = S "abc" ∧
    (parseSource (S "()")).balanced = true ∧
    (parseSource (S "(")).balanced = false := by
  refine ⟨?_, (fun _ => rfl), (fun _ => rfl), ?_, rfl, rfl, rfl,
    by decide, by decide⟩
  · intro source
    simp [parseSource]
  · intro tree
    simp [renderAst, renderAstAlloc]

/-! ## zigast.x — parser recognition predicates and literal wrappers -/

def matchLiteral (source : Str) (literal : Str) : Bool :=
  matchOp source (skip source 0) literal

def matchLiteralWord (source : Str) (literal : Str) : Bool :=
  let pos := skip source 0
  if !(matchOp source pos literal) then false
  else
    let after := pos + literal.length
    match source[after]? with
    | some c => !identContinueCode (c : Int)
    | none => true

def tokenAt (source : Str) (start : Nat) : ZToken :=
  scanToken source (skip source start)

def tokenTag (source : Str) : Str := (tokenAt source 0).tag

def tokenStart (source : Str) : Nat := (tokenAt source 0).start

def tokenPositionTag (source : Str) (tag : Str) : Bool :=
  tokenTag source == tag

def startsWithStr (pre s : Str) : Bool :=
  (s.take pre.length) == pre

def parseKeywordImpl (source : Str) : Bool :=
  startsWithStr (S "keyword_") (tokenTag source)

def expMarkerI (code : Int) : Bool :=
  (code == 101) || (code == 69) || (code == 112) || (code == 80)

def parseDigitImpl (source : Str) : Bool :=
  isDigitChar (firstCharCode source)

def parseDigitIntImpl (source : Str) : Bool :=
  isDigitChar (firstCharCode source) || expMarkerI (firstCharCode source)

def parseDigitFloatImpl (source : Str) : Bool :=
  parseDigitIntImpl source

def parseCharCharImpl (source : Str) : Bool :=
  let code := firstCharCode source
  decide (0 ≤ code) && (code != 39) && (code != 10) && (code != 13)

def parseNonControlAsciiImpl (source : Str) : Bool :=
  let code := firstCharCode source
  decide (32 ≤ code) && decide (code ≤ 126)

def parseNonControlUtf8Impl (source : Str) : Bool :=
  decide (32 ≤ firstCharCode source)

def parseMultibyteUtf8Impl (source : Str) : Bool :=
  decide (128 ≤ firstCharCode source)

def parseUtf8Range (source : Str) (low high : Int) : Bool :=
  utf8Range (firstCharCode source) low high

def parseOx80_8F (source : Str) : Bool := parseUtf8Range source 128 143
def parseOx80_9F (source : Str) : Bool := parseUtf8Range source 128 159
def parseOx80_BF (source : Str) : Bool := parseUtf8Range source 128 191
def parseOx90_0xBF (source : Str) : Bool := parseUtf8Range source 144 191
def parseOxA0_oxBF (source : Str) : Bool := parseUtf8Range source 160 191
def parseOxC2_oxDF (source : Str) : Bool := parseUtf8Range source 194 223
def parseOxE0 (source : Str) : Bool := parseUtf8Range source 224 224
def parseOxE1_oxEC (source : Str) : Bool := parseUtf8Range source 225 236
def parseOxED (source : Str) : Bool := parseUtf8Range source 237 237
def parseOxEE_oxEF (source : Str) : Bool := parseUtf8Range source 238 239
def parseOxF0 (source : Str) : Bool := parseUtf8Range source 240 240
def parseOxF1_oxF3 (source : Str) : Bool := parseUtf8Range source 241 243
def parseOxF4 (source : Str) : Bool := parseUtf8Range source 244 244

def stringBodyOk : Str → Bool
  | [] => false
  | c :: cs =>
      if c = 34 then true
      else if c = 92 then stringEscapeOk cs
      else if c = 10 ∨ c = 13 ∨ c < 32 ∨ c = 127 then false
      else stringBodyOk cs
where
  stringEscapeOk : Str → Bool
    | [] => false
    | d :: ds => if d = 10 ∨ d = 13 then false else stringBodyOk ds

def parseStringHead : Str → Bool
  | [] => false
  | c :: rest => if c = 34 then stringBodyOk rest else false

def parseStringImpl (source : Str) : Bool :=
  parseStringHead (source.drop (skip source 0))

def stringCharEscape : Str → Bool
  | [] => false
  | next :: _ => (next != 10) && (next != 13)

def parseStringCharHead : Str → Bool
  | [] => false
  | c :: rest =>
      if c = 92 then stringCharEscape rest
      else (c != 34) && decide (32 ≤ c) && (c != 127)

def parseStringCharImpl (source : Str) : Bool :=
  parseStringCharHead (source.drop (skip source 0))

def lineStringCR : Str → Bool
  | [] => false
  | c :: _ => decide (c = 10)

def lineStringBodyOk : Str → Bool
  | [] => true
  | c :: cs =>
      if c = 10 then true
      else if c = 13 then lineStringCR cs
      else if c < 32 ∨ c = 127 then false
      else lineStringBodyOk cs

def parseLineStringRest : Str → Bool
  | [] => false
  | d :: ds => if d = 92 then lineStringBodyOk ds else false

def parseLineStringHead : Str → Bool
  | [] => false
  | c :: rest => if c = 92 then parseLineStringRest rest else false

def parseLineStringImpl (source : Str) : Bool :=
  parseLineStringHead (source.drop (skip source 0))

def hspaceScan : Str → Nat
  | [] => 0
  | c :: cs =>
      if c = 32 ∨ c = 9 ∨ c = 13 then 1 + hspaceScan cs else 0

def parseLineCommentImpl (source : Str) : Bool :=
  decide (0 ≤ lineCommentMatchEnd source (skipWhitespaceOnly source 0))

def parseDocCommentHead : Str → Bool
  | 47 :: 47 :: 47 :: _ => true
  | _ => false

def parseDocCommentImpl (source : Str) : Bool :=
  parseDocCommentHead (source.drop (skip source 0))

def parseContainerDocCommentHead : Str → Bool
  | 47 :: 47 :: 33 :: _ => true
  | _ => false

def parseContainerDocCommentImpl (source : Str) : Bool :=
  parseContainerDocCommentHead (source.drop (skip source 0))

def parseEndOfWordHead : Str → Bool
  | [] => true
  | c :: _ => !identContinueCode (c : Int)

def parseEndOfWordImpl (source : Str) : Bool :=
  parseEndOfWordHead (source.drop (skip source 0))

def parseEofImpl (source : Str) : Bool :=
  decide (source.length ≤ skip source 0)

def parseNewlineHead : Str → Bool
  | [] => true
  | c :: rest =>
      if c = 10 then true
      else if c = 13 then
        (match rest with | 10 :: _ => true | _ => false)
      else false

def parseNewlineImpl (source : Str) : Bool :=
  parseNewlineHead (source.drop (skip source 0))

def parseSkipRequireNewlineImpl (source : Str) : Bool :=
  let pos := hspaceScan source
  if pos < source.length then
    (source[pos]? == some 10) ||
      ((source[pos]? == some 47) &&
        decide (0 ≤ lineCommentMatchEnd source pos))
  else false

def parseSofImpl (_source : Str) : Bool := true

def parseReturnTrue (_source : Str) : Bool := true

/-- Representative literal/word parser wrappers from `zigast.x` (the source
    has many thin wrappers of the same two shapes). -/
def parsePLUS (s : Str) : Bool := matchLiteral s (S "+")
def parsePLUS2 (s : Str) : Bool := matchLiteral s (S "++")
def parsePLUSEQUAL (s : Str) : Bool := matchLiteral s (S "+=")
def parsePLUSPERCENT (s : Str) : Bool := matchLiteral s (S "+%")
def parsePLUSPERCENTEQUAL (s : Str) : Bool := matchLiteral s (S "+%=")
def parsePLUSPIPE (s : Str) : Bool := matchLiteral s (S "+|")
def parsePLUSPIPEEQUAL (s : Str) : Bool := matchLiteral s (S "+|=")
def parseLARROW2PIPEEQUAL (s : Str) : Bool := matchLiteral s (S "<<|=")
def parseDOT (s : Str) : Bool := matchLiteral s (S ".")
def parseDOT2 (s : Str) : Bool := matchLiteral s (S "..")
def parseDOT3 (s : Str) : Bool := matchLiteral s (S "...")
def parseDOTASTERISK (s : Str) : Bool := matchLiteral s (S ".*")
def parseKEYWORD_if (s : Str) : Bool := matchLiteralWord s (S "if")
def parseKEYWORD_fn (s : Str) : Bool := matchLiteralWord s (S "fn")
def parseKEYWORD_pub (s : Str) : Bool := matchLiteralWord s (S "pub")
def parseKEYWORD_while (s : Str) : Bool := matchLiteralWord s (S "while")
def parseKEYWORD_struct (s : Str) : Bool := matchLiteralWord s (S "struct")

def parseBUILTINIDENTIFIER (s : Str) : Bool := tokenPositionTag s (S "builtin")
def parseIDENTIFIER (s : Str) : Bool := tokenPositionTag s (S "identifier")
def parseSTRINGLITERAL (s : Str) : Bool := tokenPositionTag s (S "string_literal")
def parseNUMBERLITERAL (s : Str) : Bool := tokenPositionTag s (S "number_literal")
def parseCHAR_LITERAL (s : Str) : Bool := tokenPositionTag s (S "char_literal")
def parseLBRACE (s : Str) : Bool := tokenPositionTag s (S "l_brace")
def parseRBRACE (s : Str) : Bool := tokenPositionTag s (S "r_brace")
def parseLPAREN (s : Str) : Bool := tokenPositionTag s (S "l_paren")
def parseRPAREN (s : Str) : Bool := tokenPositionTag s (S "r_paren")
def parseSEMICOLON (s : Str) : Bool := tokenPositionTag s (S "semicolon")
def parseQUESTIONMARK (s : Str) : Bool := tokenPositionTag s (S "question_mark")
def parseTILDE (s : Str) : Bool := tokenPositionTag s (S "tilde")

theorem parseDigitAndChar_laws :
    (∀ source : Str, parseDigitImpl source = isDigitChar (firstCharCode source)) ∧
    (∀ source : Str, parseDigitIntImpl source =
      (isDigitChar (firstCharCode source) || expMarkerI (firstCharCode source))) ∧
    (∀ source : Str, parseDigitFloatImpl source = parseDigitIntImpl source) ∧
    (∀ source : Str, parseCharCharImpl source = true ↔
      0 ≤ firstCharCode source ∧ firstCharCode source ≠ 39 ∧
        firstCharCode source ≠ 10 ∧ firstCharCode source ≠ 13) ∧
    (∀ source : Str, parseNonControlAsciiImpl source = true ↔
      32 ≤ firstCharCode source ∧ firstCharCode source ≤ 126) ∧
    (∀ source : Str, parseNonControlUtf8Impl source = true ↔
      32 ≤ firstCharCode source) ∧
    (∀ source : Str, parseMultibyteUtf8Impl source = true ↔
      128 ≤ firstCharCode source) ∧
    (∀ source : Str, ∀ low high : Int,
      parseUtf8Range source low high = true ↔
        low ≤ firstCharCode source ∧ firstCharCode source ≤ high) ∧
    (∀ source : Str,
      parseOx80_8F source = ox80_8F (firstCharCode source) ∧
      parseOx80_9F source = ox80_9F (firstCharCode source) ∧
      parseOx80_BF source = ox80_BF (firstCharCode source) ∧
      parseOx90_0xBF source = ox90_BF (firstCharCode source) ∧
      parseOxA0_oxBF source = oxA0_BF (firstCharCode source) ∧
      parseOxC2_oxDF source = oxC2_DF (firstCharCode source) ∧
      parseOxE0 source = oxE0 (firstCharCode source) ∧
      parseOxE1_oxEC source = oxE1_EC (firstCharCode source) ∧
      parseOxED source = oxED (firstCharCode source) ∧
      parseOxEE_oxEF source = oxEE_EF (firstCharCode source) ∧
      parseOxF0 source = oxF0 (firstCharCode source) ∧
      parseOxF1_oxF3 source = oxF1_F3 (firstCharCode source) ∧
      parseOxF4 source = oxF4 (firstCharCode source)) ∧
    parseDigitImpl (S "42") = true ∧
    parseDigitImpl (S "e") = false ∧
    parseDigitImpl (S "E") = false ∧
    parseDigitImpl (S "p") = false ∧
    parseDigitImpl (S "P") = false ∧
    parseDigitImpl (S "x") = true ∧
    parseDigitImpl (S "_") = true ∧
    parseDigitImpl (S " ") = false ∧
    parseDigitIntImpl (S "e") = true ∧
    parseDigitFloatImpl (S "p") = true ∧
    parseCharCharImpl (S "a") = true ∧
    parseCharCharImpl [] = false ∧
    parseCharCharImpl (S "'") = false ∧
    parseCharCharImpl (S "  x") = true ∧
    parseNonControlAsciiImpl (S "a") = true ∧
    parseNonControlAsciiImpl (S "~") = true ∧
    parseNonControlAsciiImpl [127] = false ∧
    parseNonControlAsciiImpl [31] = false ∧
    parseNonControlAsciiImpl [128] = false ∧
    parseNonControlUtf8Impl [128] = true ∧
    parseNonControlUtf8Impl [31] = false ∧
    parseMultibyteUtf8Impl [128] = true ∧
    parseMultibyteUtf8Impl (S "a") = false ∧
    parseOx80_8F [128] = true ∧
    parseOx80_8F [143] = true ∧
    parseOx80_8F [144] = false ∧
    parseOx90_0xBF [144] = true ∧
    parseOxC2_oxDF [194] = true ∧
    parseOxE0 [224] = true ∧
    parseOxED [237] = true ∧
    parseOxF4 [244] = true ∧
    parseOxF4 [245] = false ∧
    parseUtf8Range [65] 65 90 = true := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro source; rfl
  · intro source; rfl
  · intro source; rfl
  · intro source
    unfold parseCharCharImpl
    simp only [Bool.and_eq_true, decide_eq_true_eq, bne_iff_ne]
    constructor
    · rintro ⟨⟨⟨h0, h1⟩, h2⟩, h3⟩
      exact ⟨h0, h1, h2, h3⟩
    · rintro ⟨h0, h1, h2, h3⟩
      exact ⟨⟨⟨h0, h1⟩, h2⟩, h3⟩
  · intro source
    unfold parseNonControlAsciiImpl
    simp only [Bool.and_eq_true, decide_eq_true_eq]
  · intro source
    unfold parseNonControlUtf8Impl
    simp only [decide_eq_true_eq]
  · intro source
    unfold parseMultibyteUtf8Impl
    simp only [decide_eq_true_eq]
  · intro source low high
    unfold parseUtf8Range
    exact utf8RangePredicates_laws.1 (firstCharCode source) low high
  · intro source
    simp [parseOx80_8F, parseOx80_9F, parseOx80_BF, parseOx90_0xBF,
      parseOxA0_oxBF, parseOxC2_oxDF, parseOxE0, parseOxE1_oxEC, parseOxED,
      parseOxEE_oxEF, parseOxF0, parseOxF1_oxF3, parseOxF4, parseUtf8Range,
      ox80_8F, ox80_9F, ox80_BF, ox90_BF, oxA0_BF, oxC2_DF, oxE0, oxE1_EC,
      oxED, oxEE_EF, oxF0, oxF1_F3, oxF4]

theorem parseStringAndLineString_laws :
    (∀ rest : Str, stringBodyOk (34 :: rest) = true) ∧
    stringBodyOk [] = false ∧
    stringBodyOk (92 :: []) = false ∧
    (∀ (c : Nat) (cs : Str), (c = 10 ∨ c = 13) →
      stringBodyOk (92 :: c :: cs) = false) ∧
    (∀ (c : Nat) (cs : Str), ¬ (c = 10 ∨ c = 13) →
      stringBodyOk (92 :: c :: cs) = stringBodyOk cs) ∧
    (∀ (c : Nat) (cs : Str), (c = 10 ∨ c = 13 ∨ c < 32 ∨ c = 127) →
      stringBodyOk (c :: cs) = false) ∧
    (∀ (c : Nat) (cs : Str), ¬ (c = 10 ∨ c = 13 ∨ c < 32 ∨ c = 127) →
      c ≠ 34 → c ≠ 92 → stringBodyOk (c :: cs) = stringBodyOk cs) ∧
    (∀ source : Str, parseStringImpl source = true ↔
      ∃ rest : Str, source.drop (skip source 0) = 34 :: rest ∧
        stringBodyOk rest = true) ∧
    (∀ source : Str, parseStringCharImpl source = true ↔
      (∃ rest : Str, source.drop (skip source 0) = 92 :: rest ∧
        ∃ (next : Nat) (tail : Str), rest = next :: tail ∧
          next ≠ 10 ∧ next ≠ 13) ∨
      (∃ (c : Nat) (rest : Str), source.drop (skip source 0) = c :: rest ∧
        c ≠ 92 ∧ c ≠ 34 ∧ 32 ≤ c ∧ c ≠ 127)) ∧
    lineStringBodyOk [] = true ∧
    (∀ rest : Str, lineStringBodyOk (10 :: rest) = true) ∧
    (∀ rest : Str, lineStringBodyOk (13 :: 10 :: rest) = true) ∧
    (∀ (c : Nat) (cs : Str), c ≠ 10 → c ≠ 13 →
      (c < 32 ∨ c = 127) → lineStringBodyOk (c :: cs) = false) ∧
    (∀ (c : Nat) (cs : Str), c ≠ 10 → c ≠ 13 →
      ¬ (c < 32 ∨ c = 127) → lineStringBodyOk (c :: cs) = lineStringBodyOk cs) ∧
    (∀ (c : Nat) (cs : Str), c ≠ 10 → lineStringBodyOk (13 :: c :: cs) = false) ∧
    (∀ source : Str, parseLineStringImpl source = true ↔
      ∃ rest : Str, source.drop (skip source 0) = 92 :: 92 :: rest ∧
        lineStringBodyOk rest = true) ∧
    stringBodyOk [97, 98, 99, 34] = true ∧
    stringBodyOk [97, 98] = false ∧
    stringBodyOk [97, 10, 98, 34] = false ∧
    stringBodyOk [97, 92, 10, 34] = false ∧
    stringBodyOk [97, 92, 34, 34] = true ∧
    stringBodyOk [97, 127, 34] = false ∧
    stringBodyOk [97, 31, 34] = false ∧
    parseStringImpl [34, 97, 98, 34] = true ∧
    parseStringImpl [32, 32, 34, 97, 34] = true ∧
    parseStringImpl [47, 47, 32, 99, 10, 34, 97, 34] = true ∧
    parseStringImpl [97, 34] = false ∧
    parseStringImpl [34, 97, 10, 98, 34] = false ∧
    parseStringImpl [34, 97, 92, 34, 34] = true ∧
    parseStringImpl [34, 97, 92] = false ∧
    parseStringCharImpl [97] = true ∧
    parseStringCharImpl [] = false ∧
    parseStringCharImpl [39] = true ∧
    parseStringCharImpl [92, 110] = true ∧
    parseStringCharImpl [92] = false ∧
    parseStringCharImpl [92, 10] = false ∧
    parseStringCharImpl [92, 13] = false ∧
    parseStringCharImpl [31] = false ∧
    parseStringCharImpl [127] = false ∧
    parseStringCharImpl [34] = false ∧
    parseStringCharImpl [128] = true ∧
    lineStringBodyOk [97, 98] = true ∧
    lineStringBodyOk [97, 10, 1] = true ∧
    lineStringBodyOk [97, 1, 10] = false ∧
    lineStringBodyOk [97, 13, 10] = true ∧
    lineStringBodyOk [97, 13, 98] = false ∧
    lineStringBodyOk [97, 127] = false ∧
    lineStringBodyOk [97, 9] = false ∧
    parseLineStringImpl [92, 92, 97, 10] = true ∧
    parseLineStringImpl [92, 92, 97, 98] = true ∧
    parseLineStringImpl [92, 92] = true ∧
    parseLineStringImpl [92] = false ∧
    parseLineStringImpl [97] = false ∧
    parseLineStringImpl [32, 92, 92, 97] = true ∧
    parseLineStringImpl [92, 92, 97, 1] = false ∧
    parseLineStringImpl [92, 97] = false := by
  refine ⟨?_, by decide, ?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, ?_, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide, by decide⟩
  · intro rest; rw [stringBodyOk.eq_2]; simp
  · rw [stringBodyOk.eq_2]
    simp [stringBodyOk.stringEscapeOk.eq_1]
  · intro c cs h
    have bs : stringBodyOk (92 :: c :: cs) = stringBodyOk.stringEscapeOk (c :: cs) := by
      rw [stringBodyOk.eq_2]; simp
    rw [bs, stringBodyOk.stringEscapeOk.eq_2, ite_eq_left h]
  · intro c cs h
    have hnot : ¬ (c = 10 ∨ c = 13) := h
    have bs : stringBodyOk (92 :: c :: cs) = stringBodyOk.stringEscapeOk (c :: cs) := by
      rw [stringBodyOk.eq_2]; simp
    rw [bs, stringBodyOk.stringEscapeOk.eq_2, ite_eq_right hnot]
  · intro c cs h
    have hne34 : c ≠ 34 := by rcases h with h | h | h | h <;> omega
    have hne92 : c ≠ 92 := by rcases h with h | h | h | h <;> omega
    rw [stringBodyOk.eq_2, ite_eq_right hne34, ite_eq_right hne92, ite_eq_left h]
  · intro c cs hnot h34 h92
    rw [stringBodyOk.eq_2, ite_eq_right h34, ite_eq_right h92, ite_eq_right hnot]
  · intro source
    constructor
    · intro h
      unfold parseStringImpl at h
      cases hd : source.drop (skip source 0) with
      | nil =>
          rw [hd] at h
          change parseStringHead [] = true at h
          simp [parseStringHead] at h
      | cons c cs =>
          rw [hd] at h
          change parseStringHead (c :: cs) = true at h
          rw [parseStringHead.eq_2] at h
          by_cases hc : c = 34
          · rw [ite_eq_left hc] at h
            exact ⟨cs, by rw [hc], h⟩
          · rw [ite_eq_right hc] at h
            simp at h
    · rintro ⟨rest, hd, hbody⟩
      unfold parseStringImpl
      change parseStringHead (source.drop (skip source 0)) = true
      rw [hd]
      change parseStringHead (34 :: rest) = true
      rw [parseStringHead.eq_2]
      simp [hbody]
  · intro source
    constructor
    · intro h
      unfold parseStringCharImpl at h
      cases hd : source.drop (skip source 0) with
      | nil =>
          rw [hd] at h
          change parseStringCharHead [] = true at h
          simp [parseStringCharHead] at h
      | cons c cs =>
          rw [hd] at h
          change parseStringCharHead (c :: cs) = true at h
          rw [parseStringCharHead.eq_2] at h
          by_cases hc : c = 92
          · rw [ite_eq_left hc] at h
            cases cs with
            | nil => simp [stringCharEscape] at h
            | cons next tail =>
                rw [stringCharEscape.eq_2] at h
                simp only [Bool.and_eq_true, bne_iff_ne] at h
                exact Or.inl ⟨next :: tail, by rw [hc], next, tail, rfl, h.1, h.2⟩
          · rw [ite_eq_right hc] at h
            have hb := h
            simp only [Bool.and_eq_true, bne_iff_ne, decide_eq_true_eq] at hb
            exact Or.inr ⟨c, cs, rfl, hc, hb.1.1, hb.1.2, hb.2⟩
    · rintro (⟨rest, hd, next, tail, hrest, h10, h13⟩ |
        ⟨c, rest, hd, h92, h34, h32, h127⟩)
      · unfold parseStringCharImpl
        change parseStringCharHead (source.drop (skip source 0)) = true
        rw [hd]
        have hrest' : rest = next :: tail := hrest
        change parseStringCharHead (92 :: rest) = true
        rw [parseStringCharHead.eq_2]
        rw [ite_eq_left (by decide : ((92 : Nat) = 92))]
        change stringCharEscape rest = true
        rw [hrest', stringCharEscape.eq_2]
        have hne10 : next ≠ 10 := h10
        have hne13 : next ≠ 13 := h13
        simp [hne10, hne13]
      · unfold parseStringCharImpl
        change parseStringCharHead (source.drop (skip source 0)) = true
        rw [hd]
        change parseStringCharHead (c :: rest) = true
        rw [parseStringCharHead.eq_2]
        have hne92 : ¬ (c = 92) := by simpa using h92
        rw [ite_eq_right hne92]
        have hne34 : c ≠ 34 := h34
        have hge : 32 ≤ c := h32
        have hne127 : c ≠ 127 := h127
        simp [hne34, hge, hne127]
  · intro rest; rw [lineStringBodyOk.eq_2]; simp
  · intro rest
    rw [lineStringBodyOk.eq_2, ite_eq_right (by decide : ¬ ((13 : Nat) = 10)),
      ite_eq_left (by decide : ((13 : Nat) = 13))]
    change lineStringCR (10 :: rest) = true
    rw [lineStringCR.eq_2]
    simp
  · intro c cs h10 h13 hsmall
    rw [lineStringBodyOk.eq_2, ite_eq_right h10, ite_eq_right h13, ite_eq_left hsmall]
  · intro c cs h10 h13 hnot
    rw [lineStringBodyOk.eq_2, ite_eq_right h10, ite_eq_right h13, ite_eq_right hnot]
  · intro c cs h10
    rw [lineStringBodyOk.eq_2, ite_eq_right (by decide : ¬ ((13 : Nat) = 10)),
      ite_eq_left (by decide : ((13 : Nat) = 13))]
    change lineStringCR (c :: cs) = false
    rw [lineStringCR.eq_2]
    simp [h10]
  · intro source
    constructor
    · intro h
      unfold parseLineStringImpl at h
      cases hd : source.drop (skip source 0) with
      | nil =>
          rw [hd] at h
          change parseLineStringHead [] = true at h
          simp [parseLineStringHead] at h
      | cons c cs =>
          rw [hd] at h
          change parseLineStringHead (c :: cs) = true at h
          rw [parseLineStringHead.eq_2] at h
          by_cases hc : c = 92
          · rw [ite_eq_left hc] at h
            change parseLineStringRest cs = true at h
            cases cs with
            | nil => simp [parseLineStringRest] at h
            | cons d ds =>
                rw [parseLineStringRest.eq_2] at h
                by_cases hd' : d = 92
                · rw [ite_eq_left hd'] at h
                  exact ⟨ds, by rw [hc, hd'], h⟩
                · rw [ite_eq_right hd'] at h
                  simp at h
          · rw [ite_eq_right hc] at h
            simp at h
    · rintro ⟨rest, hd, hbody⟩
      unfold parseLineStringImpl
      change parseLineStringHead (source.drop (skip source 0)) = true
      rw [hd]
      change parseLineStringHead (92 :: 92 :: rest) = true
      rw [parseLineStringHead.eq_2]
      rw [ite_eq_left (by decide : ((92 : Nat) = 92))]
      change parseLineStringRest (92 :: rest) = true
      rw [parseLineStringRest.eq_2]
      rw [ite_eq_left (by decide : ((92 : Nat) = 92))]
      exact hbody

theorem parseLiteralAndWord_laws :
    (∀ source : Str, ∀ literal : Str,
      matchLiteral source literal = matchOp source (skip source 0) literal) ∧
    (∀ source : Str, ∀ literal : Str,
      matchLiteral source literal = true ↔
        skip source 0 + literal.length ≤ source.length ∧
          (source.drop (skip source 0)).take literal.length = literal) ∧
    (∀ source : Str, ∀ literal : Str,
      matchLiteralWord source literal = true ↔
        matchOp source (skip source 0) literal = true ∧
          ∀ (c : Nat),
            source[skip source 0 + literal.length]? = some c →
              identContinueCode (c : Int) = false) ∧
    (∀ source : Str, ∀ literal : Str,
      matchLiteralWord source literal = true →
        matchLiteral source literal = true) ∧
    (∀ s : Str, parsePLUS s = matchLiteral s (S "+")) ∧
    (∀ s : Str, parsePLUS2 s = matchLiteral s (S "++")) ∧
    (∀ s : Str, parsePLUSEQUAL s = matchLiteral s (S "+=")) ∧
    (∀ s : Str, parsePLUSPERCENT s = matchLiteral s (S "+%")) ∧
    (∀ s : Str, parsePLUSPERCENTEQUAL s = matchLiteral s (S "+%=")) ∧
    (∀ s : Str, parsePLUSPIPE s = matchLiteral s (S "+|")) ∧
    (∀ s : Str, parsePLUSPIPEEQUAL s = matchLiteral s (S "+|=")) ∧
    (∀ s : Str, parseLARROW2PIPEEQUAL s = matchLiteral s (S "<<|=")) ∧
    (∀ s : Str, parseDOT s = matchLiteral s (S ".")) ∧
    (∀ s : Str, parseDOT2 s = matchLiteral s (S "..")) ∧
    (∀ s : Str, parseDOT3 s = matchLiteral s (S "...")) ∧
    (∀ s : Str, parseDOTASTERISK s = matchLiteral s (S ".*")) ∧
    (∀ s : Str, parseKEYWORD_if s = matchLiteralWord s (S "if")) ∧
    (∀ s : Str, parseKEYWORD_fn s = matchLiteralWord s (S "fn")) ∧
    (∀ s : Str, parseKEYWORD_pub s = matchLiteralWord s (S "pub")) ∧
    (∀ s : Str, parseKEYWORD_while s = matchLiteralWord s (S "while")) ∧
    (∀ s : Str, parseKEYWORD_struct s = matchLiteralWord s (S "struct")) ∧
    matchLiteral (S "  +=") (S "+=") = true ∧
    matchLiteral (S "+=") (S "+") = true ∧
    matchLiteral (S "x") (S "y") = false ∧
    matchLiteral (S "// c\n+") (S "+") = true ∧
    matchLiteralWord (S "if x") (S "if") = true ∧
    matchLiteralWord (S "ifx") (S "if") = false ∧
    matchLiteralWord (S "iffy") (S "if") = false ∧
    matchLiteralWord (S "if") (S "if") = true ∧
    matchLiteralWord (S "if_") (S "if") = false ∧
    matchLiteralWord (S "if(") (S "if") = true ∧
    matchLiteralWord (S "  if  ") (S "if") = true ∧
    matchLiteralWord (S "// c\nif") (S "if") = true ∧
    parsePLUS (S " +") = true ∧
    parsePLUSPERCENTEQUAL (S "+%=") = true ∧
    parseDOT3 (S "...") = true ∧
    parseKEYWORD_if (S "if x") = true ∧
    parseKEYWORD_if (S "iffy") = false ∧
    parseKEYWORD_fn (S "fn f") = true ∧
    parseKEYWORD_pub (S "pub") = true ∧
    parseKEYWORD_while (S "while") = true ∧
    parseKEYWORD_struct (S "structs") = false := by
  have wordLaw : ∀ source : Str, ∀ literal : Str,
      matchLiteralWord source literal = true ↔
        matchOp source (skip source 0) literal = true ∧
          ∀ (c : Nat),
            source[skip source 0 + literal.length]? = some c →
              identContinueCode (c : Int) = false := by
    intro source literal
    unfold matchLiteralWord
    dsimp only
    by_cases hm : matchOp source (skip source 0) literal = true
    · have hcond : ¬ ((!matchOp source (skip source 0) literal) = true) := by
        simp [hm]
      rw [ite_eq_right hcond]
      cases hget : source[skip source 0 + literal.length]? with
      | none => simp [hget, hm]
      | some c =>
          by_cases hc : identContinueCode (c : Int) = true
          · simp [hget, hm, hc]
          · have hcf : identContinueCode (c : Int) = false := by
              cases h : identContinueCode (c : Int) <;> simp_all
            simp [hget, hm, hcf]
    · have hcond : (!matchOp source (skip source 0) literal) = true := by
        simp [hm]
      rw [ite_eq_left hcond]
      simp [hm]
  refine ⟨(fun _ _ => rfl), ?_, wordLaw, ?_, (fun _ => rfl),
    (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl),
    (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl),
    (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro source literal
    unfold matchLiteral
    exact matchOp_laws.1 source (skip source 0) literal
  · intro source literal h
    have hw := (wordLaw source literal).1 h
    unfold matchLiteral
    exact hw.1

theorem tokenPositionTag_laws :
    (∀ source start, tokenAt source start =
      scanToken source (skip source start)) ∧
    (∀ source : Str, tokenTag source = (tokenAt source 0).tag) ∧
    (∀ source : Str, tokenStart source = (tokenAt source 0).start) ∧
    (∀ source : Str, ∀ tag : Str,
      tokenPositionTag source tag = true ↔ tokenTag source = tag) ∧
    (∀ pre s : Str, startsWithStr pre s = true ↔ s.take pre.length = pre) ∧
    (∀ source : Str, parseKeywordImpl source =
      startsWithStr (S "keyword_") (tokenTag source)) ∧
    (∀ s : Str, parseBUILTINIDENTIFIER s = tokenPositionTag s (S "builtin")) ∧
    (∀ s : Str, parseIDENTIFIER s = tokenPositionTag s (S "identifier")) ∧
    (∀ s : Str, parseSTRINGLITERAL s =
      tokenPositionTag s (S "string_literal")) ∧
    (∀ s : Str, parseNUMBERLITERAL s =
      tokenPositionTag s (S "number_literal")) ∧
    (∀ s : Str, parseCHAR_LITERAL s = tokenPositionTag s (S "char_literal")) ∧
    (∀ s : Str, parseLBRACE s = tokenPositionTag s (S "l_brace")) ∧
    (∀ s : Str, parseRBRACE s = tokenPositionTag s (S "r_brace")) ∧
    (∀ s : Str, parseLPAREN s = tokenPositionTag s (S "l_paren")) ∧
    (∀ s : Str, parseRPAREN s = tokenPositionTag s (S "r_paren")) ∧
    (∀ s : Str, parseSEMICOLON s = tokenPositionTag s (S "semicolon")) ∧
    (∀ s : Str, parseQUESTIONMARK s =
      tokenPositionTag s (S "question_mark")) ∧
    (∀ s : Str, parseTILDE s = tokenPositionTag s (S "tilde")) ∧
    tokenTag (S "abc") = S "identifier" ∧
    tokenTag (S "  // c\nfn") = S "keyword_fn" ∧
    tokenTag (S "\"hi\"") = S "string_literal" ∧
    tokenStart (S "  x") = 2 ∧
    tokenPositionTag (S "abc") (S "identifier") = true ∧
    tokenPositionTag (S "abc") (S "keyword_if") = false ∧
    parseKeywordImpl (S "if") = true ∧
    parseKeywordImpl (S "ifx") = false ∧
    parseKeywordImpl (S "// c\nfn") = true ∧
    parseKeywordImpl (S "123") = false ∧
    parseKeywordImpl (S "\"hi\"") = false ∧
    parseBUILTINIDENTIFIER (S "@add") = true ∧
    parseBUILTINIDENTIFIER (S "abc") = false ∧
    parseIDENTIFIER (S "abc") = true ∧
    parseSTRINGLITERAL (S "\"hi\"") = true ∧
    parseNUMBERLITERAL (S "42") = true ∧
    parseCHAR_LITERAL (S "'a'") = true ∧
    parseLBRACE (S "{") = true ∧
    parseRBRACE (S "}") = true ∧
    parseLPAREN (S "(") = true ∧
    parseRPAREN (S ")") = true ∧
    parseSEMICOLON (S ";") = true ∧
    parseQUESTIONMARK (S "?") = true ∧
    parseTILDE (S "~") = true := by
  refine ⟨(fun _ _ => rfl), (fun _ => rfl), (fun _ => rfl), ?_, ?_,
    (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl),
    (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl),
    (fun _ => rfl), by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro source tag
    unfold tokenPositionTag
    simp [beq_iff_eq]
  · intro pre s
    unfold startsWithStr
    simp [beq_iff_eq]

theorem parseWhitespacePredicates_laws :
    (∀ source : Str, parseEofImpl source = true ↔
      source.length ≤ skip source 0) ∧
    (∀ source : Str, parseNewlineImpl source = parseEofImpl source) ∧
    (∀ source : Str, parseEndOfWordImpl source = true ↔
      source.drop (skip source 0) = [] ∨
        ∃ (c : Nat) (rest : Str),
          source.drop (skip source 0) = c :: rest ∧
            identContinueCode (c : Int) = false) ∧
    (∀ source : Str, parseDocCommentImpl source = true ↔
      ∃ rest : Str, source.drop (skip source 0) = 47 :: 47 :: 47 :: rest) ∧
    (∀ source : Str, parseContainerDocCommentImpl source = true ↔
      ∃ rest : Str, source.drop (skip source 0) = 47 :: 47 :: 33 :: rest) ∧
    (∀ source : Str, parseLineCommentImpl source = true ↔
      0 ≤ lineCommentMatchEnd source (skipWhitespaceOnly source 0)) ∧
    parseSofImpl [] = true ∧
    parseSofImpl (S "x") = true ∧
    parseReturnTrue [] = true ∧
    parseReturnTrue (S "x") = true ∧
    parseEofImpl (S "  \n") = true ∧
    parseEofImpl (S "x") = false ∧
    parseEofImpl (S "// c") = true ∧
    parseEofImpl (S "  x") = false ∧
    parseNewlineImpl (S "  \n") = true ∧
    parseNewlineImpl (S "x") = false ∧
    parseNewlineImpl (S "\r\n") = true ∧
    parseNewlineImpl (S "\n ") = true ∧
    parseNewlineImpl (S "\rx") = false ∧
    parseEndOfWordImpl [] = true ∧
    parseEndOfWordImpl (S "  ") = true ∧
    parseEndOfWordImpl (S "x") = false ∧
    parseEndOfWordImpl (S ";") = true ∧
    parseEndOfWordImpl (S "(x") = true ∧
    parseEndOfWordImpl (S "x(") = false ∧
    parseEndOfWordImpl (S "// c") = true ∧
    parseDocCommentImpl (S "/// d") = true ∧
    parseDocCommentImpl (S "//! d") = false ∧
    parseDocCommentImpl (S "// d") = false ∧
    parseDocCommentImpl (S "  ///") = true ∧
    parseContainerDocCommentImpl (S "//! d") = true ∧
    parseContainerDocCommentImpl (S "/// d") = false ∧
    parseLineCommentImpl (S "// hi\nx") = true ∧
    parseLineCommentImpl (S "  // hi") = true ∧
    parseLineCommentImpl (S "/// doc") = false ∧
    parseLineCommentImpl (S "//! doc") = false ∧
    parseLineCommentImpl (S "//") = true ∧
    parseLineCommentImpl (S "x//") = false ∧
    parseLineCommentImpl [47, 47, 97, 1] = false ∧
    parseLineCommentImpl [] = false := by
  have docIff : ∀ rest : Str, parseDocCommentHead rest = true ↔
      ∃ tail : Str, rest = 47 :: 47 :: 47 :: tail := by
    intro rest
    cases rest with
    | nil => simp [parseDocCommentHead]
    | cons a r =>
      cases r with
      | nil => simp [parseDocCommentHead]
      | cons b r2 =>
        cases r2 with
        | nil => simp [parseDocCommentHead]
        | cons c r3 =>
          by_cases ha : a = 47
          · subst ha
            by_cases hb : b = 47
            · subst hb
              by_cases hc : c = 47
              · subst hc
                simp [parseDocCommentHead]
              · simp [parseDocCommentHead, hc]
            · simp [parseDocCommentHead, hb]
          · simp [parseDocCommentHead, ha]
  have contIff : ∀ rest : Str, parseContainerDocCommentHead rest = true ↔
      ∃ tail : Str, rest = 47 :: 47 :: 33 :: tail := by
    intro rest
    cases rest with
    | nil => simp [parseContainerDocCommentHead]
    | cons a r =>
      cases r with
      | nil => simp [parseContainerDocCommentHead]
      | cons b r2 =>
        cases r2 with
        | nil => simp [parseContainerDocCommentHead]
        | cons c r3 =>
          by_cases ha : a = 47
          · subst ha
            by_cases hb : b = 47
            · subst hb
              by_cases hc : c = 33
              · subst hc
                simp [parseContainerDocCommentHead]
              · simp [parseContainerDocCommentHead, hc]
            · simp [parseContainerDocCommentHead, hb]
          · simp [parseContainerDocCommentHead, ha]
  have endIff : ∀ rest : Str, parseEndOfWordHead rest = true ↔
      rest = [] ∨ ∃ (c : Nat) (tail : Str), rest = c :: tail ∧
        identContinueCode (c : Int) = false := by
    intro rest
    cases rest with
    | nil => simp [parseEndOfWordHead]
    | cons c cs =>
        rw [parseEndOfWordHead.eq_2]
        by_cases hb : identContinueCode (c : Int) = true
        · have hnot : (!identContinueCode (c : Int)) = false := by simp [hb]
          rw [hnot]
          constructor
          · intro h; simp at h
          · rintro (h | ⟨c', t, heq, hc'⟩)
            · cases h
            · injection heq with h1 h2
              subst h1
              rw [hb] at hc'; simp at hc'
        · have hcf : identContinueCode (c : Int) = false := by
            cases h : identContinueCode (c : Int) <;> simp_all
          have hnot : (!identContinueCode (c : Int)) = true := by simp [hcf]
          rw [hnot]
          constructor
          · intro _; exact Or.inr ⟨c, cs, rfl, hcf⟩
          · intro _; rfl
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro source
    simp [parseEofImpl]
  · intro source
    unfold parseNewlineImpl parseEofImpl
    cases hd : source.drop (skip source 0) with
    | nil =>
        have hle : source.length ≤ skip source 0 := List.drop_eq_nil_iff.1 hd
        have hb : decide (source.length ≤ skip source 0) = true :=
          decide_eq_true hle
        simp [parseNewlineHead, hb]
    | cons c rest =>
        have hk : skip source 0 < source.length := by
          have hlen := congrArg List.length hd
          rw [List.length_drop] at hlen
          simp at hlen
          omega
        have hsp := skip_laws.2.2.2.2.2.2.2.2.1 source 0 (Nat.zero_le _) hk c rest hd
        have scI : ∀ code : Int, spaceCodeI code = true ↔
            code = 32 ∨ code = 10 ∨ code = 13 ∨ code = 9 := by
          intro code; unfold spaceCodeI; simp [beq_iff_eq, or_assoc]
        have sc : ∀ x : Nat, spaceCode x = true ↔
            x = 32 ∨ x = 10 ∨ x = 13 ∨ x = 9 := by
          intro x; unfold spaceCode
          constructor
          · intro h; have h' := (scI (x : Int)).1 h; omega
          · intro h; apply (scI (x : Int)).2; omega
        have h10 : c ≠ 10 := by
          intro hc
          have ht : spaceCode c = true := (sc c).2 (Or.inr (Or.inl hc))
          rw [hsp] at ht; simp at ht
        have h13 : c ≠ 13 := by
          intro hc
          have ht : spaceCode c = true :=
            (sc c).2 (Or.inr (Or.inr (Or.inl hc)))
          rw [hsp] at ht; simp at ht
        have hle : ¬ source.length ≤ skip source 0 := by omega
        have hb : decide (source.length ≤ skip source 0) = false :=
          decide_eq_false hle
        unfold parseNewlineHead
        rw [ite_eq_right h10, ite_eq_right h13, hb]
  · intro source
    unfold parseEndOfWordImpl
    exact endIff (source.drop (skip source 0))
  · intro source
    unfold parseDocCommentImpl
    exact docIff (source.drop (skip source 0))
  · intro source
    unfold parseContainerDocCommentImpl
    exact contIff (source.drop (skip source 0))
  · intro source
    simp [parseLineCommentImpl]

theorem parseSkipRequireNewline_laws :
    (∀ xs : Str, hspaceScan xs ≤ xs.length) ∧
    (∀ xs : Str, (∀ x ∈ xs, x = 32 ∨ x = 9 ∨ x = 13) →
      hspaceScan xs = xs.length) ∧
    (∀ source : Str, parseSkipRequireNewlineImpl source = true ↔
      let pos := hspaceScan source
      pos < source.length ∧
        (source[pos]? = some 10 ∨
          (source[pos]? = some 47 ∧
            0 ≤ lineCommentMatchEnd source pos))) ∧
    parseSkipRequireNewlineImpl (S "\n") = true ∧
    parseSkipRequireNewlineImpl (S "   \n") = true ∧
    parseSkipRequireNewlineImpl (S "   \r\n") = true ∧
    parseSkipRequireNewlineImpl (S "   x") = false ∧
    parseSkipRequireNewlineImpl (S "// c\n") = true ∧
    parseSkipRequireNewlineImpl (S "  // c") = true ∧
    parseSkipRequireNewlineImpl (S "/// d") = false ∧
    parseSkipRequireNewlineImpl (S "//! d") = false ∧
    parseSkipRequireNewlineImpl [] = false ∧
    parseSkipRequireNewlineImpl (S "   ") = false := by
  have hs_le : ∀ xs : Str, hspaceScan xs ≤ xs.length := by
    intro xs
    induction xs with
    | nil => simp [hspaceScan]
    | cons c cs ih =>
        rw [hspaceScan.eq_2]
        by_cases h : c = 32 ∨ c = 9 ∨ c = 13
        · rw [ite_eq_left h]; simp only [List.length_cons]; omega
        · rw [ite_eq_right h]; omega
  have hs_all : ∀ xs : Str, (∀ x ∈ xs, x = 32 ∨ x = 9 ∨ x = 13) →
      hspaceScan xs = xs.length := by
    intro xs h
    induction xs with
    | nil => simp [hspaceScan]
    | cons c cs ih =>
        have hc : c = 32 ∨ c = 9 ∨ c = 13 := h c (by simp)
        have hcs : ∀ x ∈ cs, x = 32 ∨ x = 9 ∨ x = 13 :=
          fun x hx => h x (by simp [hx])
        rw [hspaceScan.eq_2, ite_eq_left hc, ih hcs]
        simp
        omega
  refine ⟨hs_le, hs_all, ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  intro source
  unfold parseSkipRequireNewlineImpl
  dsimp only
  by_cases hp : hspaceScan source < source.length
  · rw [ite_eq_left hp]
    change ((source[hspaceScan source]? == some 10) ||
      ((source[hspaceScan source]? == some 47) &&
        decide (0 ≤ lineCommentMatchEnd source (hspaceScan source)))) = true ↔
      (hspaceScan source < source.length ∧
        (source[hspaceScan source]? = some 10 ∨
          (source[hspaceScan source]? = some 47 ∧
            0 ≤ lineCommentMatchEnd source (hspaceScan source))))
    cases hget : source[hspaceScan source]? with
    | none => simp [hget, hp]
    | some c =>
        by_cases hc10 : c = 10
        · subst hc10
          simp [hget, hp]
        · by_cases hc47 : c = 47
          · subst hc47
            simp [hget, hc10, hp]
          · simp [hget, hc10, hc47, hp]
  · rw [ite_eq_right hp]
    simp [hp]

/-! ## zigio3.x — complementary pure adapter contracts (not covered by StdlibIO2) -/

/-- `zigio3_file_supports_ansi_escape_codes` and `_file_enable_ansi_...`:
    handles 1/2 always support ANSI; other handles query `WT_SESSION` on
    Windows and `TERM` elsewhere (environment lookups abstracted to booleans). -/
def zigio3SupportsAnsi (isWindows wtSession termExists : Bool) (handle : Int) : Bool :=
  if handle = 1 ∨ handle = 2 then true
  else if isWindows then wtSession
  else termExists

def zigio3FileEnableAnsi (isWindows wtSession termExists : Bool) (handle : Int) : Bool :=
  zigio3SupportsAnsi isWindows wtSession termExists handle

/-- `zigio3_file_is_tty`: 0/1/2 delegate to the ANSI-support query, others false. -/
def zigio3IsTty (supports : Int → Bool) (handle : Int) : Bool :=
  if handle = 0 ∨ handle = 1 ∨ handle = 2 then supports handle else false

theorem zigio3FileAnsi_laws :
    (∀ (isWindows wtSession termExists : Bool) (handle : Int),
      (handle = 1 ∨ handle = 2) →
      zigio3SupportsAnsi isWindows wtSession termExists handle = true) ∧
    (∀ (wtSession termExists : Bool) (handle : Int),
      handle ≠ 1 → handle ≠ 2 →
      zigio3SupportsAnsi true wtSession termExists handle = wtSession) ∧
    (∀ (wtSession termExists : Bool) (handle : Int),
      handle ≠ 1 → handle ≠ 2 →
      zigio3SupportsAnsi false wtSession termExists handle = termExists) ∧
    (∀ (isWindows wtSession termExists : Bool) (handle : Int),
      zigio3FileEnableAnsi isWindows wtSession termExists handle =
        zigio3SupportsAnsi isWindows wtSession termExists handle) ∧
    zigio3SupportsAnsi false false false 0 = false ∧
    zigio3SupportsAnsi false false true 0 = true ∧
    zigio3SupportsAnsi true true false 0 = true ∧
    zigio3SupportsAnsi true false true 0 = false ∧
    zigio3SupportsAnsi true false false 1 = true ∧
    zigio3SupportsAnsi false false false 2 = true ∧
    zigio3SupportsAnsi true false false 3 = false ∧
    zigio3SupportsAnsi false false true 3 = true ∧
    zigio3FileEnableAnsi true false true 0 = false ∧
    zigio3FileEnableAnsi true false true 2 = true := by
  refine ⟨?_, ?_, ?_, (fun _ _ _ _ => rfl),
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  · intro isWindows wtSession termExists handle h12
    unfold zigio3SupportsAnsi
    rw [ite_eq_left h12]
  · intro wtSession termExists handle h1 h2
    have h12 : ¬ (handle = 1 ∨ handle = 2) := by omega
    unfold zigio3SupportsAnsi
    rw [ite_eq_right h12]
    simp
  · intro wtSession termExists handle h1 h2
    have h12 : ¬ (handle = 1 ∨ handle = 2) := by omega
    unfold zigio3SupportsAnsi
    rw [ite_eq_right h12]
    simp

theorem zigio3FileIsTty_laws :
    (∀ (supports : Int → Bool) (handle : Int),
      (handle = 0 ∨ handle = 1 ∨ handle = 2) →
      zigio3IsTty supports handle = supports handle) ∧
    (∀ (supports : Int → Bool) (handle : Int),
      handle ≠ 0 → handle ≠ 1 → handle ≠ 2 →
      zigio3IsTty supports handle = false) ∧
    zigio3IsTty (zigio3SupportsAnsi false false false) 0 = false ∧
    zigio3IsTty (zigio3SupportsAnsi false false true) 0 = true ∧
    zigio3IsTty (zigio3SupportsAnsi true true false) 0 = true ∧
    zigio3IsTty (zigio3SupportsAnsi true false false) 1 = true ∧
    zigio3IsTty (zigio3SupportsAnsi true false false) 2 = true ∧
    zigio3IsTty (zigio3SupportsAnsi false false true) 3 = false ∧
    zigio3IsTty (fun _ => true) 4 = false ∧
    (∀ (isWindows wtSession termExists : Bool) (handle : Int),
      zigio3IsTty (zigio3SupportsAnsi isWindows wtSession termExists) handle =
        if handle = 0 ∨ handle = 1 ∨ handle = 2 then
          zigio3SupportsAnsi isWindows wtSession termExists handle
        else false) := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, (fun _ _ _ _ => rfl)⟩
  · intro supports handle h012
    unfold zigio3IsTty
    rw [ite_eq_left h012]
  · intro supports handle h0 h1 h2
    have h012 : ¬ (handle = 0 ∨ handle = 1 ∨ handle = 2) := by omega
    unfold zigio3IsTty
    rw [ite_eq_right h012]

inductive IoRes (α : Type) where
  | ok (value : α)
  | err (kind : Str)
  deriving DecidableEq, Repr

/-- Control flow of `zigio3_dir_update_file`: read errors propagate, write
    errors propagate, and success reports whether the destination was new.
    The `create_directories` result is ignored by the source and abstracted. -/
def zigio3DirUpdateStep (readRes : IoRes Bytes) (existed : Bool)
    (writeRes : IoRes Unit) : IoRes Bool :=
  match readRes with
  | .err k => .err k
  | .ok _ =>
      match writeRes with
      | .err k => .err k
      | .ok _ => .ok (!existed)

structure Zigio3AtomicFile where
  path : Str
  linked : Bool
  deriving DecidableEq, Repr

/-- `zigio3_atomic_deinit`: the returned path/link flag plus whether the source
    requested removal of an unlinked nonempty path. -/
def zigio3AtomicDeinit (file : Zigio3AtomicFile) : Zigio3AtomicFile × Bool :=
  (⟨file.path, false⟩, (!file.linked) && (file.path ≠ []))

/-- `zigio3_atomic_link`: link errors propagate without removal; success
    removes the source path (ignored result) and returns unit. -/
def zigio3AtomicLinkStep (linkRes : IoRes Unit) : IoRes Unit × Bool :=
  match linkRes with
  | .err k => (.err k, false)
  | .ok _ => (.ok (), true)

theorem zigio3DirUpdate_laws :
    (∀ (k : Str) (existed : Bool) (writeRes : IoRes Unit),
      zigio3DirUpdateStep (.err k) existed writeRes = .err k) ∧
    (∀ (data : Bytes) (k : Str) (existed : Bool),
      zigio3DirUpdateStep (.ok data) existed (.err k) = .err k) ∧
    (∀ (data : Bytes) (existed : Bool),
      zigio3DirUpdateStep (.ok data) existed (.ok ()) = .ok (!existed)) ∧
    (∀ data : Bytes,
      zigio3DirUpdateStep (.ok data) false (.ok ()) = .ok true) ∧
    (∀ data : Bytes,
      zigio3DirUpdateStep (.ok data) true (.ok ()) = .ok false) ∧
    zigio3DirUpdateStep (.ok [1, 2]) false (.ok ()) = .ok true ∧
    zigio3DirUpdateStep (.ok [1, 2]) true (.ok ()) = .ok false ∧
    zigio3DirUpdateStep (.err (S "read")) true (.ok ()) = .err (S "read") ∧
    zigio3DirUpdateStep (.ok [1]) true (.err (S "write")) = .err (S "write") := by
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro k existed writeRes; rfl
  · intro data k existed; rfl
  · intro data existed; rfl
  · intro data; rfl
  · intro data; rfl

theorem zigio3Atomic_laws :
    (∀ file : Zigio3AtomicFile,
      (zigio3AtomicDeinit file).1.path = file.path ∧
      (zigio3AtomicDeinit file).1.linked = false ∧
      ((zigio3AtomicDeinit file).2 = true ↔
        file.linked = false ∧ file.path ≠ [])) ∧
    (∀ file : Zigio3AtomicFile, file.linked = true →
      (zigio3AtomicDeinit file).2 = false) ∧
    (∀ file : Zigio3AtomicFile, file.path = [] →
      (zigio3AtomicDeinit file).2 = false) ∧
    (∀ (k : Str),
      zigio3AtomicLinkStep (.err k) = (.err k, false)) ∧
    (∀ u : Unit,
      zigio3AtomicLinkStep (.ok u) = (.ok (), true)) ∧
    (zigio3AtomicDeinit ⟨S "a", false⟩).1 = ⟨S "a", false⟩ ∧
    (zigio3AtomicDeinit ⟨S "a", false⟩).2 = true ∧
    (zigio3AtomicDeinit ⟨S "a", true⟩).2 = false ∧
    (zigio3AtomicDeinit ⟨[], false⟩).2 = false ∧
    zigio3AtomicLinkStep (.err (S "exists")) = (.err (S "exists"), false) ∧
    zigio3AtomicLinkStep (.ok ()) = (.ok (), true) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro file
    refine ⟨rfl, rfl, ?_⟩
    unfold zigio3AtomicDeinit
    by_cases hlink : file.linked = false
    · by_cases hpath : file.path = []
      · simp [hlink, hpath]
      · have hne : file.path ≠ [] := hpath
        simp [hlink, hne]
    · have hlinked : file.linked = true := by
        cases h : file.linked <;> simp_all
      simp [hlinked]
  · intro file hlinked
    unfold zigio3AtomicDeinit
    simp [hlinked]
  · intro file hpath
    unfold zigio3AtomicDeinit
    simp [hpath]
  · intro k; rfl
  · intro u; rfl

/-- `zigio3_host_name_connect_many`: resolve error propagates; success returns
    the address count. -/
def zigio3HostConnectStep (resolveRes : IoRes (List Str)) : IoRes Nat :=
  match resolveRes with
  | .err k => .err k
  | .ok addrs => .ok addrs.length

theorem zigio3HostConnect_laws :
    (∀ (k : Str), zigio3HostConnectStep (.err k) = .err k) ∧
    (∀ (addrs : List Str),
      zigio3HostConnectStep (.ok addrs) = .ok addrs.length) ∧
    zigio3HostConnectStep (.ok []) = .ok 0 ∧
    zigio3HostConnectStep (.ok [S "a", S "b"]) = .ok 2 ∧
    zigio3HostConnectStep (.err (S "dns")) = .err (S "dns") := by
  refine ⟨?_, ?_, by decide, by decide, by decide⟩
  · intro k; rfl
  · intro addrs; rfl

/-- The timeout wrappers around receive/send: the timeout setter result is
    ignored and the stream operation result is returned unchanged. -/
def zigio3SocketReceiveTimeoutStep (timeoutRes : IoRes Unit)
    (readRes : IoRes Bytes) : IoRes Bytes :=
  let _ := timeoutRes
  readRes

def zigio3SocketSendTimeoutStep (timeoutRes : IoRes Unit)
    (sendRes : IoRes Nat) : IoRes Nat :=
  let _ := timeoutRes
  sendRes

theorem zigio3SocketTimeout_laws :
    (∀ (timeoutRes : IoRes Unit) (readRes : IoRes Bytes),
      zigio3SocketReceiveTimeoutStep timeoutRes readRes = readRes) ∧
    (∀ (timeoutRes : IoRes Unit) (sendRes : IoRes Nat),
      zigio3SocketSendTimeoutStep timeoutRes sendRes = sendRes) ∧
    (∀ (readRes : IoRes Bytes),
      zigio3SocketReceiveTimeoutStep (.ok ()) readRes = readRes) ∧
    (∀ (readRes : IoRes Bytes),
      zigio3SocketReceiveTimeoutStep (.err (S "timeout")) readRes = readRes) ∧
    zigio3SocketReceiveTimeoutStep (.ok ()) (.ok [1, 2]) = .ok [1, 2] ∧
    zigio3SocketSendTimeoutStep (.ok ()) (.ok 7) = .ok 7 ∧
    zigio3SocketSendTimeoutStep (.err (S "bad")) (.err (S "write")) =
      .err (S "write") := by
  refine ⟨(fun _ _ => rfl), (fun _ _ => rfl), (fun _ => rfl),
    (fun _ => rfl), by decide, by decide, by decide⟩


/-- `zigio3_stream_reader_control_*`: constant control answers (0, empty
    iterator, empty slice from `bytes.new(0)`). -/
def zigio3StreamControlClear (_handle : Int) : Int := 0
def zigio3StreamControlIterator (_handle : Int) : List Int := []
def zigio3StreamControlSlice (_handle : Int) : Bytes := []

theorem zigio3StreamControl_laws :
    (∀ handle : Int, zigio3StreamControlClear handle = 0) ∧
    (∀ handle : Int, zigio3StreamControlIterator handle = []) ∧
    (∀ handle : Int, zigio3StreamControlSlice handle = []) ∧
    zigio3StreamControlClear 0 = 0 ∧
    zigio3StreamControlClear 7 = 0 ∧
    zigio3StreamControlIterator 0 = [] ∧
    zigio3StreamControlIterator 2 = [] ∧
    zigio3StreamControlSlice 0 = [] ∧
    zigio3StreamControlSlice 9 = [] := by
  refine ⟨(fun _ => rfl), (fun _ => rfl), (fun _ => rfl), by decide,
    by decide, by decide, by decide, by decide, by decide⟩

/-- Decimal rendering model for `format.integer` on nonnegative values
    (negative values get a leading `-`). -/
def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

def fmtIntModel (code : Int) : Str :=
  if code < 0 then 45 :: decNat (-code).toNat
  else decNat code.toNat

/-- `zigio3_threaded_errno_bug`: `"errno=" ++ format.integer(code)`. -/
def zigio3ThreadedErrnoBug (code : Int) : Str :=
  S "errno=" ++ fmtIntModel code

theorem zigio3ThreadedErrnoBug_laws :
    (∀ code : Int, zigio3ThreadedErrnoBug code =
      S "errno=" ++ fmtIntModel code) ∧
    (∀ code : Int, ∃ rest : Str,
      zigio3ThreadedErrnoBug code = S "errno=" ++ rest) ∧
    (∀ code : Int,
      (zigio3ThreadedErrnoBug code).take (S "errno=").length =
        S "errno=") ∧
    fmtIntModel 0 = S "0" ∧
    fmtIntModel 11 = S "11" ∧
    zigio3ThreadedErrnoBug 0 = S "errno=0" ∧
    zigio3ThreadedErrnoBug 4 = S "errno=4" ∧
    zigio3ThreadedErrnoBug 11 = S "errno=11" ∧
    zigio3ThreadedErrnoBug 32 = S "errno=32" ∧
    zigio3ThreadedErrnoBug (-5) = S "errno=-5" := by
  refine ⟨(fun _ => rfl), (fun code => ⟨fmtIntModel code, rfl⟩), ?_,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  intro code
  unfold zigio3ThreadedErrnoBug
  have hpre : (S "errno=").length ≤ (S "errno=").length := Nat.le_refl _
  rw [List.take_append_of_le_length hpre]
  simp

/-- Windows/UTF-16 identity path adapters and the space-span equivalence
    (`bytes.from_string path` abstracted as code units). -/
def zigio3ThreadedPathOpenDirWindows (path : Str) : Str := path
def zigio3ThreadedDirOpenFileWtf16 (path : Str) : Str := path
def zigio3ThreadedWindowsPathSpaceString (path : Str) : Str := path
def zigio3ThreadedDirOpenDirWindows (path : Str) : Str := path
def zigio3ThreadedWindowsPathSpaceSpan (path : Str) : Bytes := path

theorem zigio3ThreadedPathIdentity_laws :
    (∀ path : Str, zigio3ThreadedPathOpenDirWindows path = path) ∧
    (∀ path : Str, zigio3ThreadedDirOpenFileWtf16 path = path) ∧
    (∀ path : Str, zigio3ThreadedWindowsPathSpaceString path = path) ∧
    (∀ path : Str, zigio3ThreadedDirOpenDirWindows path = path) ∧
    (∀ path : Str, zigio3ThreadedWindowsPathSpaceSpan path = path) ∧
    (∀ path : Str, zigio3ThreadedPathOpenDirWindows path =
      zigio3ThreadedDirOpenDirWindows path) ∧
    (∀ path : Str, zigio3ThreadedWindowsPathSpaceString path =
      zigio3ThreadedWindowsPathSpaceSpan path) ∧
    zigio3ThreadedPathOpenDirWindows (S "C:\\x") = S "C:\\x" ∧
    zigio3ThreadedDirOpenFileWtf16 [] = [] ∧
    zigio3ThreadedWindowsPathSpaceString (S "a/b") = S "a/b" ∧
    zigio3ThreadedDirOpenDirWindows (S "dir") = S "dir" ∧
    zigio3ThreadedWindowsPathSpaceSpan [92, 97] = [92, 97] := by
  refine ⟨(fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl),
    (fun _ => rfl), (fun _ => rfl), (fun _ => rfl), by decide, by decide,
    by decide, by decide, by decide⟩

structure Zigio3DispatchState where
  name : Str
  initialized : Bool
  deriving DecidableEq, Repr

structure Zigio3Engine where
  name : Str
  initialized : Bool
  supported : Bool
  capacity : Int
  deriving DecidableEq, Repr

def zigio3DispatchAllocator (state : Zigio3DispatchState) : Str := state.name
def zigio3UringAllocator (engine : Zigio3Engine) : Str := engine.name

def zigio3UringDeinit (engine : Zigio3Engine) : Zigio3Engine :=
  ⟨engine.name, false, engine.supported, engine.capacity⟩

def zigio3KqueueDeinit (engine : Zigio3Engine) : Zigio3Engine :=
  ⟨engine.name, false, engine.supported, engine.capacity⟩

theorem zigio3AllocatorName_laws :
    (∀ state : Zigio3DispatchState,
      zigio3DispatchAllocator state = state.name) ∧
    (∀ engine : Zigio3Engine,
      zigio3UringAllocator engine = engine.name) ∧
    (∀ engine : Zigio3Engine,
      (zigio3UringDeinit engine).name = engine.name ∧
      (zigio3UringDeinit engine).initialized = false ∧
      (zigio3UringDeinit engine).supported = engine.supported ∧
      (zigio3UringDeinit engine).capacity = engine.capacity) ∧
    (∀ engine : Zigio3Engine,
      (zigio3KqueueDeinit engine).name = engine.name ∧
      (zigio3KqueueDeinit engine).initialized = false ∧
      (zigio3KqueueDeinit engine).supported = engine.supported ∧
      (zigio3KqueueDeinit engine).capacity = engine.capacity) ∧
    zigio3DispatchAllocator ⟨S "dispatch", true⟩ = S "dispatch" ∧
    zigio3UringAllocator ⟨S "uring", true, true, 64⟩ = S "uring" ∧
    (zigio3UringDeinit ⟨S "uring", true, true, 64⟩).initialized = false ∧
    (zigio3UringDeinit ⟨S "uring", true, true, 64⟩).capacity = 64 ∧
    (zigio3KqueueDeinit ⟨S "kqueue", true, false, 8⟩).name = S "kqueue" ∧
    (zigio3KqueueDeinit ⟨S "kqueue", true, false, 8⟩).supported = false := by
  refine ⟨(fun _ => rfl), (fun _ => rfl), (fun _ => by simp [zigio3UringDeinit]),
    (fun _ => by simp [zigio3KqueueDeinit]), by decide, by decide,
    by decide, by decide, by decide, by decide⟩

/-- `zigio3_operation_*_index` identity wrappers and empty operation list. -/
def zigio3OperationListEmpty : List Str := []

def zigio3OperationOptionalIndexFromIndex (index : Int) : Int := index

def zigio3OperationOptionalIndexToIndex (index : Int) : Int := index

theorem zigio3OperationOptionalIndex_laws :
    (∀ index : Int,
      zigio3OperationOptionalIndexFromIndex index = index) ∧
    (∀ index : Int,
      zigio3OperationOptionalIndexToIndex index = index) ∧
    (∀ index : Int,
      zigio3OperationOptionalIndexToIndex
        (zigio3OperationOptionalIndexFromIndex index) = index) ∧
    (∀ index : Int,
      zigio3OperationOptionalIndexFromIndex
        (zigio3OperationOptionalIndexToIndex index) = index) ∧
    zigio3OperationListEmpty = [] ∧
    zigio3OperationOptionalIndexFromIndex 5 = 5 ∧
    zigio3OperationOptionalIndexToIndex (-3) = -3 ∧
    zigio3OperationOptionalIndexToIndex
      (zigio3OperationOptionalIndexFromIndex 9) = 9 ∧
    zigio3OperationOptionalIndexFromIndex
      (zigio3OperationOptionalIndexToIndex 9) = 9 ∧
    zigio3OperationListEmpty.length = 0 := by
  refine ⟨(fun _ => rfl), (fun _ => rfl), (fun _ => rfl), (fun _ => rfl),
    rfl, by decide, by decide, by decide, by decide, by decide⟩

structure Zigio3Argv0 where
  value : Str
  deriving DecidableEq, Repr

structure Zigio3FileTimestamp where
  accessNs : Int
  modifyNs : Int
  deriving DecidableEq, Repr

def zigio3ThreadedArgv0Empty : Zigio3Argv0 := ⟨[]⟩
def zigio3ThreadedArgv0Init (value : Str) : Zigio3Argv0 := ⟨value⟩

def zigio3FileSetTimestampInit (accessNs modifyNs : Int) :
    Zigio3FileTimestamp :=
  ⟨accessNs, modifyNs⟩

/-- Delegation shapes: `file_set_timestamps_now` calls the directory helper
    and the uncancelable mutex wrapper calls the ordinary lock. -/
def zigio3FileSetTimestampsNowModel (dirNow : Str → IoRes Unit) :
    Str → IoRes Unit :=
  dirNow

def zigio3ThreadedMutexLockUncancelableModel
    (lockFn : Nat → IoRes Unit) (mutex : Nat) : IoRes Unit :=
  lockFn mutex

theorem zigio3ThreadedArgv0_laws :
    zigio3ThreadedArgv0Empty.value = [] ∧
    (∀ value : Str, (zigio3ThreadedArgv0Init value).value = value) ∧
    (∀ accessNs modifyNs : Int,
      (zigio3FileSetTimestampInit accessNs modifyNs).accessNs = accessNs ∧
      (zigio3FileSetTimestampInit accessNs modifyNs).modifyNs = modifyNs) ∧
    (∀ (dirNow : Str → IoRes Unit) (path : Str),
      zigio3FileSetTimestampsNowModel dirNow path = dirNow path) ∧
    (∀ (lockFn : Nat → IoRes Unit) (mutex : Nat),
      zigio3ThreadedMutexLockUncancelableModel lockFn mutex =
        lockFn mutex) ∧
    (zigio3ThreadedArgv0Init (S "prog")).value = S "prog" ∧
    (zigio3FileSetTimestampInit 7 9).accessNs = 7 ∧
    (zigio3FileSetTimestampInit 7 9).modifyNs = 9 ∧
    zigio3FileSetTimestampsNowModel (fun _ => IoRes.ok ()) (S "a") =
      IoRes.ok () ∧
    zigio3ThreadedMutexLockUncancelableModel (fun _ => IoRes.ok ()) 3 =
      IoRes.ok () := by
  refine ⟨rfl, (fun _ => rfl), (fun _ _ => by simp [zigio3FileSetTimestampInit]),
    (fun _ _ => rfl), (fun _ _ => rfl), by decide, by decide, by decide,
    rfl, rfl⟩


end XDesign.Stdlib.CompatZigMoreI
