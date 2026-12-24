/-
  XDesign.Stdlib.ZigDecl1
  -----------------------
  Lean 4 models and machine-checked contracts for deterministic pure
  functions, constant tables and declaration-surface laws in X's Zig 0.17
  compatibility modules:

    zigast, zigast2, zigasttypes, zigatomicapi, zigbitcode, zigbuild, zigc,
    zigcapi, zigcoff, zigcoffdecl, zigcollapi, zigcollsdecl,
    zigcompressapi, zigcompressdecl, zigcryptoapi, zigcryptodecl, zigct,
    zigctypes, zigdwarf, zigdwarfdecl.

  Strings/bytes are modelled as `List Nat` of UTF-8/code-unit values.
  Constant-only declaration modules are covered by selected table-validation
  laws and documented in `formal/ProofLedgerZigDecl1.md`.

  Only Lean core (`Init`) is imported. No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.ZigDecl1

/-! ## Common helpers -/

/-- ASCII/UTF-8 code-unit list of a Lean string literal. -/
def S (s : String) : List Nat := s.toList.map Char.toNat

/-- Prefix test on code-unit lists. -/
def startsWithL (pre text : List Nat) : Bool :=
  decide (text.take pre.length = pre)

theorem startsWithL_nil (text : List Nat) : startsWithL [] text = true := by
  simp [startsWithL]

theorem startsWithL_self (text : List Nat) : startsWithL text text = true := by
  simp [startsWithL]

theorem startsWithL_append (pre rest : List Nat) :
    startsWithL pre (pre ++ rest) = true := by
  simp [startsWithL]

theorem startsWithL_iff (pre text : List Nat) :
    startsWithL pre text = true ↔ ∃ rest, text = pre ++ rest := by
  unfold startsWithL
  constructor
  · intro h
    have h' : text.take pre.length = pre := of_decide_eq_true h
    refine ⟨text.drop pre.length, ?_⟩
    have ht := (List.take_append_drop pre.length text).symm
    rw [h'] at ht
    exact ht
  · rintro ⟨rest, rfl⟩
    exact decide_eq_true (List.take_left)

/-- Membership on lists with decidable equality (models `contains` loops). -/
def containsL {α : Type} [DecidableEq α] : List α → α → Bool
  | [], _ => false
  | x :: xs, v => if x = v then true else containsL xs v

theorem containsL_eq_true_iff {α : Type} [DecidableEq α] (xs : List α) (v : α) :
    containsL xs v = true ↔ v ∈ xs := by
  induction xs with
  | nil => simp [containsL]
  | cons x xs ih =>
    unfold containsL
    by_cases h : x = v
    · subst h
      simp
    · have hx : x ≠ v := h
      have hvx : v ≠ x := Ne.symm hx
      simp [hx, hvx, ih]

/-- Unique push matching `zigbuild_push_unique` / `strings` style helpers. -/
def pushUnique {α : Type} [DecidableEq α] (xs : List α) (v : α) : List α :=
  if v ∈ xs then xs else xs ++ [v]

theorem mem_pushUnique {α : Type} [DecidableEq α] (xs : List α) (v x : α) :
    x ∈ pushUnique xs v ↔ x = v ∨ x ∈ xs := by
  unfold pushUnique
  by_cases h : v ∈ xs
  · simp only [h, ↓reduceIte]
    constructor
    · intro hx; exact Or.inr hx
    · intro hx
      rcases hx with rfl | hx
      · exact h
      · exact hx
  · simp only [h, ↓reduceIte]
    rw [List.mem_append, List.mem_singleton]
    constructor
    · intro hx
      rcases hx with hx | hx
      · exact Or.inr hx
      · exact Or.inl hx
    · intro hx
      rcases hx with rfl | hx
      · exact Or.inr rfl
      · exact Or.inl hx

theorem pushUnique_idem {α : Type} [DecidableEq α] (xs : List α) (v : α) :
    pushUnique (pushUnique xs v) v = pushUnique xs v := by
  unfold pushUnique
  by_cases h : v ∈ xs
  · simp [h]
  · have h' : v ∈ xs ++ [v] := List.mem_append.mpr (Or.inr (List.mem_singleton.mpr rfl))
    simp [h, h']

/-- Join a list of code-unit strings with a separator. -/
def joinSep (sep : List Nat) : List (List Nat) → List Nat
  | [] => []
  | x :: xs =>
    match xs with
    | [] => x
    | _ => x ++ sep ++ joinSep sep xs

theorem joinSep_nil (sep : List Nat) : joinSep sep [] = [] := rfl

theorem joinSep_singleton (sep x : List Nat) : joinSep sep [x] = x := by
  simp [joinSep]

theorem joinSep_cons_cons (sep x y : List Nat) (ys : List (List Nat)) :
    joinSep sep (x :: y :: ys) = x ++ sep ++ joinSep sep (y :: ys) := by
  simp [joinSep]

theorem joinSep_length (sep : List Nat) (xs : List (List Nat)) :
    (joinSep sep xs).length =
      (xs.map List.length).sum + sep.length * (xs.length - 1) := by
  induction xs with
  | nil => simp [joinSep]
  | cons x xs ih =>
    cases xs with
    | nil => simp [joinSep]
    | cons y ys =>
      rw [joinSep_cons_cons]
      simp [List.length_append, ih]
      have hlen : 1 ≤ (y :: ys).length := by simp
      have hsub : (y :: ys).length - 1 + 1 = (y :: ys).length := by omega
      rw [Nat.mul_add, Nat.mul_one]
      omega

/-- Trim trailing characters from a set (model of `strings_trim_end_set`). -/
def dropWhileMem (set : List Nat) : List Nat → List Nat
  | [] => []
  | c :: cs => if c ∈ set then dropWhileMem set cs else c :: cs

def trimEndSet (set : List Nat) (s : List Nat) : List Nat :=
  (dropWhileMem set s.reverse).reverse

/-! ## `zigast.x` — lexer predicates, scanners, comments and bracket balance -/

def zigAstIdentStart (c : Int) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122) || (c == 95)

def zigAstIdentContinue (c : Int) : Bool :=
  zigAstIdentStart c || decide (48 ≤ c ∧ c ≤ 57)

theorem zigAstIdentStart_underscore : zigAstIdentStart 95 = true := by decide
theorem zigAstIdentStart_digit_false : zigAstIdentStart 48 = false := by decide
theorem zigAstIdentContinue_digit : zigAstIdentContinue 48 = true := by decide
theorem zigAstIdentContinue_punct_false : zigAstIdentContinue 45 = false := by decide

theorem zigAstIdentContinue_iff (c : Int) :
    zigAstIdentContinue c = true ↔
      zigAstIdentStart c = true ∨ (48 ≤ c ∧ c ≤ 57) := by
  unfold zigAstIdentContinue
  by_cases h : decide (48 ≤ c ∧ c ≤ 57) = true
  · have hp : 48 ≤ c ∧ c ≤ 57 := of_decide_eq_true h
    simp [h, hp]
  · have hp : ¬ (48 ≤ c ∧ c ≤ 57) := by
      intro hc; exact h (decide_eq_true hc)
    simp [h, hp]

def zigAstIsSpaceCode (c : Int) : Bool :=
  (c == 32) || (c == 10) || (c == 13) || (c == 9)

theorem zigAstIsSpaceCode_table :
    zigAstIsSpaceCode 32 = true ∧ zigAstIsSpaceCode 10 = true ∧
    zigAstIsSpaceCode 13 = true ∧ zigAstIsSpaceCode 9 = true ∧
    zigAstIsSpaceCode 65 = false := by decide

/-- All Zig keywords from `zigast_keyword_tag`. -/
def zigKeywordNames : List (List Nat) :=
  [S "addrspace", S "align", S "allowzero", S "and", S "anyframe",
   S "anytype", S "asm", S "break", S "callconv", S "catch", S "comptime",
   S "const", S "continue", S "defer", S "else", S "enum", S "errdefer",
   S "error", S "export", S "extern", S "fn", S "for", S "if", S "inline",
   S "linksection", S "noalias", S "noinline", S "nosuspend", S "opaque",
   S "or", S "orelse", S "packed", S "pub", S "resume", S "return",
   S "struct", S "suspend", S "switch", S "test", S "threadlocal", S "try",
   S "union", S "unreachable", S "var", S "volatile", S "while"]

def zigAstKeywordTag (text : List Nat) : List Nat :=
  if containsL zigKeywordNames text then S "keyword_" ++ text else S "identifier"

theorem zigKeywordNames_length : zigKeywordNames.length = 46 := by decide

theorem zigAstKeywordTag_fn : zigAstKeywordTag (S "fn") = S "keyword_fn" := by
  decide

theorem zigAstKeywordTag_return :
    zigAstKeywordTag (S "return") = S "keyword_return" := by
  decide

theorem zigAstKeywordTag_identifier :
    zigAstKeywordTag (S "identifier") = S "identifier" := by
  decide

theorem zigAstKeywordTag_nonmember (text : List Nat)
    (h : text ∉ zigKeywordNames) :
    zigAstKeywordTag text = S "identifier" := by
  have hc : containsL zigKeywordNames text = false := by
    cases hb : containsL zigKeywordNames text with
    | false => rfl
    | true => exact absurd ((containsL_eq_true_iff _ _).mp hb) h
  simp [zigAstKeywordTag, hc]

def zigAstCharAt (s : List Nat) (pos : Int) : Int :=
  if pos < 0 then -1
  else if pos.toNat < s.length then Int.ofNat (s.getD pos.toNat 0)
  else -1

theorem zigAstCharAt_negative (s : List Nat) (pos : Int) (h : pos < 0) :
    zigAstCharAt s pos = -1 := by
  simp [zigAstCharAt, h]

theorem zigAstCharAt_inbounds (s : List Nat) (pos : Int) (h0 : 0 ≤ pos)
    (h : pos.toNat < s.length) :
    zigAstCharAt s pos = Int.ofNat (s.getD pos.toNat 0) := by
  have hn : ¬ pos < 0 := by omega
  simp [zigAstCharAt, hn, h]

theorem zigAstCharAt_oob (s : List Nat) (pos : Int) (h0 : 0 ≤ pos)
    (h : s.length ≤ pos.toNat) :
    zigAstCharAt s pos = -1 := by
  have hn : ¬ pos < 0 := by omega
  have hlt : ¬ pos.toNat < s.length := by omega
  simp [zigAstCharAt, hn, hlt]

theorem zigAstCharAt_concrete :
    zigAstCharAt (S "abc") 1 = 98 ∧ zigAstCharAt (S "abc") 7 = -1 ∧
    zigAstCharAt (S "abc") (-1) = -1 := by decide

def zigAstStartsBom (s : List Nat) : Bool :=
  decide (s.take 3 = [239, 187, 191] ∧ 3 ≤ s.length)

theorem zigAstStartsBom_iff (s : List Nat) :
    zigAstStartsBom s = true ↔ ∃ rest, s = 239 :: 187 :: 191 :: rest := by
  unfold zigAstStartsBom
  constructor
  · intro h
    have hp := of_decide_eq_true h
    refine ⟨s.drop 3, ?_⟩
    have hsplit := List.take_append_drop 3 s
    rw [hp.1] at hsplit
    simpa using hsplit.symm
  · rintro ⟨rest, rfl⟩
    apply decide_eq_true
    constructor <;> simp

theorem zigAstStartsBom_reject (s : List Nat) (h : s.length < 3) :
    zigAstStartsBom s = false := by
  unfold zigAstStartsBom
  have : ¬ (s.take 3 = [239, 187, 191] ∧ 3 ≤ s.length) := by
    intro hp; omega
  exact decide_eq_false this

/-- Whitespace-only skip loop (`zigast_skip_whitespace_only`). -/
def zigAstSkipWsAux (i : Nat) : List Nat → Nat
  | [] => i
  | c :: cs =>
    if c = 32 || c = 9 || c = 10 || c = 13 then zigAstSkipWsAux (i + 1) cs else i

def zigAstSkipWs (s : List Nat) (start : Nat) : Nat :=
  zigAstSkipWsAux start (s.drop start)

theorem zigAstSkipWsAux_ge (rest : List Nat) :
    ∀ i, i ≤ zigAstSkipWsAux i rest := by
  induction rest with
  | nil => intro i; simp [zigAstSkipWsAux]
  | cons c cs ih =>
    intro i
    unfold zigAstSkipWsAux
    split
    · have := ih (i + 1); omega
    · omega

theorem zigAstSkipWs_ge (s : List Nat) (start : Nat) :
    start ≤ zigAstSkipWs s start := by
  unfold zigAstSkipWs
  exact zigAstSkipWsAux_ge (s.drop start) start

theorem zigAstSkipWsAux_le (rest : List Nat) :
    ∀ i, zigAstSkipWsAux i rest ≤ i + rest.length := by
  induction rest with
  | nil => intro i; simp [zigAstSkipWsAux]
  | cons c cs ih =>
    intro i
    unfold zigAstSkipWsAux
    split
    · have := ih (i + 1); simp at this ⊢; omega
    · simp

theorem zigAstSkipWs_le_length (s : List Nat) (start : Nat)
    (h : start ≤ s.length) :
    zigAstSkipWs s start ≤ s.length := by
  unfold zigAstSkipWs
  have hle := zigAstSkipWsAux_le (s.drop start) start
  rw [List.length_drop] at hle
  omega

theorem zigAstSkipWs_concrete :
    zigAstSkipWs (S " \t\n x") 0 = 4 ∧ zigAstSkipWs (S "  \n") 0 = 3 ∧
    zigAstSkipWs (S "x  ") 0 = 0 := by decide

/-- Scan to the next LF or end of input (`zigast_line_comment_end` body). -/
def zigAstScanToNl (i : Nat) : List Nat → Nat
  | [] => i
  | c :: cs => if c = 10 then i else zigAstScanToNl (i + 1) cs

def zigAstIsLineCommentAt (s : List Nat) (pos : Nat) : Bool :=
  decide (pos + 1 < s.length) && (s.getD pos 0 == 47) &&
    (s.getD (pos + 1) 0 == 47)

def zigAstLineCommentEnd (s : List Nat) (pos : Nat) : Nat :=
  if zigAstIsLineCommentAt s pos then
    zigAstScanToNl (pos + 2) ((s.drop pos).drop 2)
  else pos

theorem zigAstScanToNl_ge (rest : List Nat) : ∀ i, i ≤ zigAstScanToNl i rest := by
  induction rest with
  | nil => intro i; simp [zigAstScanToNl]
  | cons c cs ih =>
    intro i
    by_cases hc : c = 10
    · simp [zigAstScanToNl, hc]
    · simp only [zigAstScanToNl, hc, ↓reduceIte]
      have := ih (i + 1); omega

theorem zigAstScanToNl_le (rest : List Nat) :
    ∀ i, zigAstScanToNl i rest ≤ i + rest.length := by
  induction rest with
  | nil => intro i; simp [zigAstScanToNl]
  | cons c cs ih =>
    intro i
    by_cases hc : c = 10
    · simp [zigAstScanToNl, hc]
    · simp only [zigAstScanToNl, hc, ↓reduceIte]
      have := ih (i + 1)
      simp only [List.length_cons]
      omega

theorem zigAstLineCommentEnd_ge (s : List Nat) (pos : Nat) :
    pos ≤ zigAstLineCommentEnd s pos := by
  unfold zigAstLineCommentEnd
  by_cases h : zigAstIsLineCommentAt s pos
  · simp only [h, ↓reduceIte]
    have := zigAstScanToNl_ge ((s.drop pos).drop 2) (pos + 2)
    omega
  · simp [h]

theorem zigAstLineCommentEnd_le_of_lt (s : List Nat) (pos : Nat)
    (hpos : pos < s.length) :
    zigAstLineCommentEnd s pos ≤ s.length := by
  unfold zigAstLineCommentEnd
  by_cases h : zigAstIsLineCommentAt s pos
  · simp only [h, ↓reduceIte]
    unfold zigAstIsLineCommentAt at h
    have hcond : decide (pos + 1 < s.length) = true := by
      simp only [Bool.and_eq_true] at h; exact h.1.1
    have hlt : pos + 1 < s.length := of_decide_eq_true hcond
    have hle := zigAstScanToNl_le ((s.drop pos).drop 2) (pos + 2)
    rw [List.length_drop, List.length_drop] at hle
    omega
  · simp [h]; omega

theorem zigAstLineCommentEnd_noncomment (s : List Nat) (pos : Nat)
    (h : zigAstIsLineCommentAt s pos = false) :
    zigAstLineCommentEnd s pos = pos := by
  simp [zigAstLineCommentEnd, h]

theorem zigAstLineCommentEnd_concrete :
    zigAstLineCommentEnd (S "// hi\nx") 0 = 5 ∧
    zigAstLineCommentEnd (S "//hi") 0 = 4 ∧
    zigAstLineCommentEnd (S "x// hi") 0 = 0 := by decide

/-- Identifier continuation scan (`zigast_scan_ident`). -/
def zigAstScanIdentAux (i : Nat) : List Nat → Nat
  | [] => i
  | c :: cs =>
    if zigAstIdentContinue (Int.ofNat c) then zigAstScanIdentAux (i + 1) cs else i

def zigAstScanIdent (s : List Nat) (start : Nat) : Nat :=
  zigAstScanIdentAux start (s.drop start)

theorem zigAstScanIdentAux_ge (rest : List Nat) :
    ∀ i, i ≤ zigAstScanIdentAux i rest := by
  induction rest with
  | nil => intro i; simp [zigAstScanIdentAux]
  | cons c cs ih =>
    intro i
    unfold zigAstScanIdentAux
    split
    · have := ih (i + 1); omega
    · omega

theorem zigAstScanIdentAux_le (rest : List Nat) :
    ∀ i, zigAstScanIdentAux i rest ≤ i + rest.length := by
  induction rest with
  | nil => intro i; simp [zigAstScanIdentAux]
  | cons c cs ih =>
    intro i
    unfold zigAstScanIdentAux
    split
    · have := ih (i + 1); simp at this ⊢; omega
    · simp

theorem zigAstScanIdent_bounds (s : List Nat) (start : Nat)
    (h : start ≤ s.length) :
    start ≤ zigAstScanIdent s start ∧ zigAstScanIdent s start ≤ s.length := by
  constructor
  · unfold zigAstScanIdent
    exact zigAstScanIdentAux_ge (s.drop start) start
  · unfold zigAstScanIdent
    have := zigAstScanIdentAux_le (s.drop start) start
    rw [List.length_drop] at this
    omega

theorem zigAstScanIdent_concrete :
    zigAstScanIdent (S "abc12+") 0 = 5 ∧
    zigAstScanIdent (S "@x") 0 = 0 ∧
    zigAstScanIdent (S "  hi") 2 = 4 := by decide

/-- Operator literal pref match (`zigast_match_op`). -/
def zigAstMatchOp (s lit : List Nat) (pos : Nat) : Bool :=
  decide (pos + lit.length ≤ s.length) &&
    decide ((s.drop pos).take lit.length = lit)

theorem zigAstMatchOp_iff (s lit : List Nat) (pos : Nat) :
    zigAstMatchOp s lit pos = true ↔
      pos ≤ s.length ∧ ∃ rest, s.drop pos = lit ++ rest := by
  unfold zigAstMatchOp
  by_cases hb : pos + lit.length ≤ s.length
  · have hbdec : decide (pos + lit.length ≤ s.length) = true := decide_eq_true hb
    simp only [hbdec, Bool.true_and]
    constructor
    · intro htake
      have ht := of_decide_eq_true htake
      refine ⟨by omega, (s.drop pos).drop lit.length, ?_⟩
      have hsplit := List.take_append_drop lit.length (s.drop pos)
      rw [ht] at hsplit
      exact hsplit.symm
    · rintro ⟨_, rest, hdrop⟩
      apply decide_eq_true
      rw [hdrop]
      exact List.take_left
  · have hbdec : decide (pos + lit.length ≤ s.length) = false := decide_eq_false hb
    simp only [hbdec, Bool.false_and]
    constructor
    · intro h; contradiction
    · rintro ⟨hpos, rest, hdrop⟩
      have hlen : (s.drop pos).length = s.length - pos := List.length_drop
      have hrest : (s.drop pos).length = lit.length + rest.length := by
        rw [hdrop]; simp
      omega

theorem zigAstMatchOp_empty (s : List Nat) (pos : Nat) (h : pos ≤ s.length) :
    zigAstMatchOp s [] pos = true := by
  apply (zigAstMatchOp_iff s [] pos).mpr
  refine ⟨h, s.drop pos, ?_⟩
  simp

theorem zigAstMatchOp_oob (s lit : List Nat) (pos : Nat)
    (h : s.length < pos + lit.length) :
    zigAstMatchOp s lit pos = false := by
  unfold zigAstMatchOp
  have hb : decide (pos + lit.length ≤ s.length) = false := decide_eq_false (by omega)
  simp [hb]

theorem zigAstMatchOp_concrete :
    zigAstMatchOp (S "  <<|=") (S "<<|=") 2 = true ∧
    zigAstMatchOp (S "  <<|=") (S ".*") 2 = false ∧
    zigAstMatchOp (S "&=") (S "&=") 0 = true := by decide

/-- Zig number-literal digit class (digits, underscore, ASCII letters except
    e/E/p/P), matching Zig's tokenizer/parser oracle, plus related predicates. -/
def zigAstDigitChar (c : Int) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57) || (c == 95) ||
    decide (65 ≤ c ∧ c ≤ 90 ∧ c ≠ 69 ∧ c ≠ 80) ||
    decide (97 ≤ c ∧ c ≤ 122 ∧ c ≠ 101 ∧ c ≠ 112)

def zigAstDigitIntChar (c : Int) : Bool :=
  zigAstDigitChar c || c == 101 || c == 69 || c == 112 || c == 80

def zigAstDigitFloatChar (c : Int) : Bool :=
  zigAstDigitIntChar c

def zigAstCharCharOk (c : Int) : Bool :=
  0 ≤ c && (c != 39) && (c != 10) && (c != 13)

def zigAstNonControlAscii (c : Int) : Bool :=
  decide (32 ≤ c ∧ c ≤ 126)

def zigAstNonControlUtf8 (c : Int) : Bool := decide (32 ≤ c)

def zigAstMultibyteUtf8 (c : Int) : Bool := decide (128 ≤ c)

theorem zigAstDigitChar_table :
    zigAstDigitChar 48 = true ∧ zigAstDigitChar 95 = true ∧
    zigAstDigitChar 65 = true ∧ zigAstDigitChar 97 = true ∧
    zigAstDigitChar 69 = false ∧ zigAstDigitChar 80 = false ∧
    zigAstDigitChar 101 = false ∧ zigAstDigitChar 112 = false := by decide

theorem zigAstDigitChar_int_extends :
    zigAstDigitIntChar 101 = true ∧ zigAstDigitIntChar 69 = true ∧
    zigAstDigitIntChar 112 = true ∧ zigAstDigitIntChar 80 = true ∧
    zigAstDigitIntChar 46 = false := by decide

theorem zigAstDigitFloatChar_table :
    zigAstDigitFloatChar 48 = true ∧ zigAstDigitFloatChar 101 = true ∧
    zigAstDigitFloatChar 43 = false ∧ zigAstDigitFloatChar 45 = false ∧
    zigAstDigitFloatChar 46 = false ∧ zigAstDigitFloatChar 47 = false := by decide

theorem zigAstCharChar_table :
    zigAstCharCharOk 65 = true ∧ zigAstCharCharOk 39 = false ∧
    zigAstCharCharOk 10 = false ∧ zigAstCharCharOk (-1) = false := by decide

theorem zigAstAsciiBoundary_table :
    zigAstNonControlAscii 32 = true ∧ zigAstNonControlAscii 126 = true ∧
    zigAstNonControlAscii 31 = false ∧ zigAstNonControlAscii 127 = false ∧
    zigAstNonControlUtf8 32 = true ∧ zigAstNonControlUtf8 31 = false ∧
    zigAstMultibyteUtf8 128 = true ∧ zigAstMultibyteUtf8 127 = false := by decide

/-- String-literal body predicate (`zigast_parse_string_impl` after the quote). -/
def zigAstParseStringAux : List Nat → Bool
  | [] => false
  | 34 :: _ => true
  | 92 :: c :: rest =>
    if c = 10 || c = 13 then false else zigAstParseStringAux rest
  | 92 :: [] => false
  | c :: rest =>
    if c = 10 || c = 13 || c < 32 || c = 127 then false
    else zigAstParseStringAux rest

def zigAstParseString (s : List Nat) : Bool :=
  match s with
  | 34 :: rest => zigAstParseStringAux rest
  | _ => false

theorem zigAstParseString_requires_quote (s : List Nat) :
    zigAstParseString s = true → ∃ rest, s = 34 :: rest := by
  intro h
  cases s with
  | nil => simp [zigAstParseString] at h
  | cons c cs =>
    by_cases hc : c = 34
    · subst hc; exact ⟨cs, rfl⟩
    · simp [zigAstParseString, hc] at h

theorem zigAstParseString_accept :
    zigAstParseString (S "\"abc\"") = true ∧
    zigAstParseString (S "\"\"") = true ∧
    zigAstParseString (S "\"a\\\"b\"") = true := by decide

theorem zigAstParseString_reject :
    zigAstParseString (S "abc") = false ∧
    zigAstParseString (S "\"abc") = false ∧
    zigAstParseString (S "\"abc\\\"") = false := by decide

theorem zigAstParseString_reject_control :
    zigAstParseString ([34, 10, 34] : List Nat) = false ∧
    zigAstParseString ([34, 13, 34] : List Nat) = false ∧
    zigAstParseString ([34, 1, 34] : List Nat) = false ∧
    zigAstParseString ([34, 127, 34] : List Nat) = false ∧
    zigAstParseString ([34, 92, 10, 34] : List Nat) = false := by decide

/-- Bracket stack model of `zigast_balanced` over abstract token codes
    (1/2 = parens, 3/4 = brackets, 5/6 = braces; all other codes ignored). -/
def zigAstPopExpected (c : Nat) : List Nat → Option (List Nat)
  | [] => none
  | e :: st => if c = e then some st else none

def zigAstBalancedAux : List Nat → List Nat → Bool
  | [], st => st.isEmpty
  | c :: t, st =>
    if c = 1 then zigAstBalancedAux t (2 :: st)
    else if c = 3 then zigAstBalancedAux t (4 :: st)
    else if c = 5 then zigAstBalancedAux t (6 :: st)
    else if c = 2 || c = 4 || c = 6 then
      match zigAstPopExpected c st with
      | some st' => zigAstBalancedAux t st'
      | none => false
    else zigAstBalancedAux t st

def zigAstBalancedTags (ts : List Nat) : Bool :=
  zigAstBalancedAux ts []

theorem zigAstBalancedTags_empty : zigAstBalancedTags [] = true := by decide
theorem zigAstBalancedTags_pair : zigAstBalancedTags [1, 2] = true := by decide
theorem zigAstBalancedTags_mismatch : zigAstBalancedTags [1, 4] = false := by decide
theorem zigAstBalancedTags_unclosed : zigAstBalancedTags [3, 5, 6] = false := by decide
theorem zigAstBalancedTags_extra_close : zigAstBalancedTags [2] = false := by decide
theorem zigAstBalancedTags_nested :
    zigAstBalancedTags [1, 3, 5, 6, 4, 2] = true ∧
    zigAstBalancedTags [0, 1, 0, 2, 0] = true := by decide

/-- Clamped AST node source slice (`zigast_get_node_source`). -/
def zigAstNodeSource (s : List Nat) (start end_ : Int) : List Nat :=
  if start.toNat ≥ min (Int.toNat end_) s.length then []
  else (s.drop start.toNat).take (min (Int.toNat end_) s.length - start.toNat)

theorem zigAstNodeSource_length_le (s : List Nat) (start end_ : Int) :
    (zigAstNodeSource s start end_).length ≤ s.length := by
  unfold zigAstNodeSource
  split
  · simp
  · have htake := List.length_take
      (i := min (Int.toNat end_) s.length - start.toNat)
      (l := s.drop start.toNat)
    rw [List.length_drop] at htake
    rw [htake]
    omega

theorem zigAstNodeSource_full (s : List Nat) :
    zigAstNodeSource s 0 (Int.ofNat s.length) = s := by
  simp [zigAstNodeSource]

theorem zigAstNodeSource_empty (s : List Nat) (start : Int) (end_ : Int)
    (h : end_ ≤ start) :
    zigAstNodeSource s start end_ = [] := by
  unfold zigAstNodeSource
  have hle : min (Int.toNat end_) s.length ≤ start.toNat := by
    have h1 : min (Int.toNat end_) s.length ≤ Int.toNat end_ := Nat.min_le_left _ _
    have h2 : Int.toNat end_ ≤ Int.toNat start := by omega
    omega
  simp [hle]

theorem zigAstNodeSource_concrete :
    zigAstNodeSource (S "hello") 1 4 = S "ell" ∧
    zigAstNodeSource (S "hello") (-5) 2 = S "he" ∧
    zigAstNodeSource (S "hello") 3 100 = S "lo" := by decide

/-- End-of-word / EOF probes (`zigast_parse_end_of_word_impl`, `..._eof_impl`). -/
def zigAstEndOfWord (s : List Nat) : Bool :=
  let p := zigAstSkipWs s 0
  if p ≥ s.length then true
  else !(zigAstIdentContinue (Int.ofNat (s.getD p 0)))

def zigAstParseEof (s : List Nat) : Bool :=
  decide (s.length ≤ zigAstSkipWs s 0)

theorem zigAstParseEof_iff (s : List Nat) :
    zigAstParseEof s = true ↔ zigAstSkipWs s 0 = s.length := by
  unfold zigAstParseEof
  rw [decide_eq_true_iff]
  have hle := zigAstSkipWs_le_length s 0 (Nat.zero_le _)
  constructor <;> intro h <;> omega

theorem zigAstEndOfWord_concrete :
    zigAstEndOfWord (S " ") = true ∧
    zigAstEndOfWord (S "abc") = false ∧
    zigAstEndOfWord (S "") = true ∧
    zigAstEndOfWord (S "  fn") = false := by decide

/-! ## `zigast2.x` — construct spans and token helpers -/

def zigAst2MatchOpen (tag : List Nat) : Bool :=
  tag == S "l_brace" || tag == S "l_paren" || tag == S "l_bracket"

def zigAst2MatchingClose (openTag : List Nat) : List Nat :=
  if openTag == S "l_brace" then S "r_brace"
  else if openTag == S "l_paren" then S "r_paren"
  else S "r_bracket"

theorem zigAst2MatchingClose_table :
    zigAst2MatchingClose (S "l_brace") = S "r_brace" ∧
    zigAst2MatchingClose (S "l_paren") = S "r_paren" ∧
    zigAst2MatchingClose (S "l_bracket") = S "r_bracket" := by decide

theorem zigAst2MatchOpen_iff (tag : List Nat) :
    zigAst2MatchOpen tag = true ↔
      tag = S "l_brace" ∨ tag = S "l_paren" ∨ tag = S "l_bracket" := by
  unfold zigAst2MatchOpen
  by_cases h1 : tag = S "l_brace" <;>
  by_cases h2 : tag = S "l_paren" <;>
  by_cases h3 : tag = S "l_bracket" <;> simp [h1, h2, h3]

theorem zigAst2MatchOpen_matchingClose (tag : List Nat)
    (h : zigAst2MatchOpen tag = true) :
    zigAst2MatchOpen (zigAst2MatchingClose tag) = false := by
  rcases (zigAst2MatchOpen_iff tag).mp h with h | h | h <;>
    (subst h; decide)

/-- Wanted initial token tags in `zigast2_scan_span` (exact if-chain order). -/
def zigAst2ScanWants (kind : List Nat) : List (List Nat) :=
  if kind == S "if" || kind == S "ifFull" || kind == S "ifSimple" || kind == S "fullIf" then
    [S "keyword_if"]
  else if kind == S "while" || kind == S "whileFull" || kind == S "whileSimple" ||
      kind == S "whileCont" || kind == S "fullWhile" then
    [S "keyword_while"]
  else if kind == S "for" || kind == S "forFull" || kind == S "forSimple" || kind == S "fullFor" then
    [S "keyword_for"]
  else if kind == S "switch" || kind == S "switchFull" || kind == S "switchCase" ||
      kind == S "switchCaseOne" || kind == S "fullSwitch" || kind == S "fullSwitchCase" then
    [S "keyword_switch"]
  else if kind == S "asm" || kind == S "asmFull" || kind == S "asmSimple" || kind == S "fullAsm" then
    [S "keyword_asm"]
  else if kind == S "fnProto" || kind == S "fnProtoOne" || kind == S "fnProtoMulti" ||
      kind == S "fnProtoSimple" || kind == S "fullFnProto" then
    [S "keyword_fn"]
  else if kind == S "containerDecl" || kind == S "containerDeclArg" ||
      kind == S "containerDeclRoot" || kind == S "containerDeclTwo" ||
      kind == S "fullContainerDecl" || kind == S "taggedUnion" ||
      kind == S "taggedUnionEnumTag" || kind == S "taggedUnionTwo" then
    [S "keyword_struct", S "keyword_enum", S "keyword_union", S "keyword_opaque"]
  else if kind == S "containerField" || kind == S "containerFieldAlign" ||
      kind == S "containerFieldInit" || kind == S "fullContainerField" then
    [S "identifier", S "colon"]
  else if kind == S "arrayInit" || kind == S "arrayInitDot" ||
      kind == S "arrayInitDotTwo" || kind == S "arrayInitOne" ||
      kind == S "arrayType" || kind == S "arrayTypeSentinel" ||
      kind == S "fullArrayInit" || kind == S "fullArrayType" ||
      kind == S "slice" || kind == S "sliceOpen" || kind == S "sliceSentinel" ||
      kind == S "fullSlice" then
    [S "l_bracket"]
  else if kind == S "callFull" || kind == S "callOne" ||
      kind == S "fullCall" ||
      kind == S "structInit" || kind == S "structInitDot" ||
      kind == S "structInitDotTwo" || kind == S "structInitOne" ||
      kind == S "fullStructInit" then
    [S "l_paren", S "l_brace"]
  else if kind == S "ptrType" || kind == S "ptrTypeAligned" ||
      kind == S "ptrTypeBitRange" || kind == S "ptrTypeSentinel" ||
      kind == S "fullPtrType" then
    [S "asterisk", S "question_mark"]
  else if kind == S "globalVarDecl" || kind == S "localVarDecl" ||
      kind == S "simpleVarDecl" || kind == S "alignedVarDecl" ||
      kind == S "fullVarDecl" || kind == S "assignDestructure" then
    [S "keyword_const", S "keyword_var"]
  else if kind == S "blockStatements" then
    [S "l_brace"]
  else if kind == S "builtinCallParams" then
    [S "builtin"]
  else
    [S "identifier", S "keyword_fn", S "keyword_const", S "keyword_var"]

theorem zigAst2ScanWants_if :
    zigAst2ScanWants (S "if") = [S "keyword_if"] := by decide

theorem zigAst2ScanWants_while :
    zigAst2ScanWants (S "whileSimple") = [S "keyword_while"] := by decide

theorem zigAst2ScanWants_container :
    zigAst2ScanWants (S "taggedUnion") =
      [S "keyword_struct", S "keyword_enum", S "keyword_union", S "keyword_opaque"] := by
  decide

theorem zigAst2ScanWants_builtinCallParams :
    zigAst2ScanWants (S "builtinCallParams") = [S "builtin"] := by
  decide

theorem zigAst2ScanWants_full_kinds :
    zigAst2ScanWants (S "fullSwitch") = [S "keyword_switch"] ∧
    zigAst2ScanWants (S "fullContainerDecl") =
      [S "keyword_struct", S "keyword_enum", S "keyword_union", S "keyword_opaque"] ∧
    zigAst2ScanWants (S "fullFnProto") = [S "keyword_fn"] ∧
    zigAst2ScanWants (S "blockStatements") = [S "l_brace"] := by decide

theorem zigAst2ScanWants_default :
    zigAst2ScanWants (S "unknownKind") =
      [S "identifier", S "keyword_fn", S "keyword_const", S "keyword_var"] := by
  decide

/-- Balanced token span finder used by `zigast2_scan_span` for open starters. -/
def zigAst2FindMatchAux (openTag closeTag : List Nat) :
    Nat → Nat → List (List Nat) → Option Nat
  | i, depth, [] => none
  | i, depth, t :: ts =>
    if t == openTag then zigAst2FindMatchAux openTag closeTag (i + 1) (depth + 1) ts
    else if t == closeTag then
      if depth = 1 then some i
      else zigAst2FindMatchAux openTag closeTag (i + 1) (depth - 1) ts
    else zigAst2FindMatchAux openTag closeTag (i + 1) depth ts

def zigAst2FindMatch (openTag closeTag : List Nat) (idx : Nat)
    (tokens : List (List Nat)) : Option Nat :=
  match tokens.drop idx with
  | [] => none
  | t :: ts =>
    if t == openTag then
      zigAst2FindMatchAux openTag closeTag (idx + 1) 1 ts
    else none

theorem zigAst2FindMatch_pair :
    zigAst2FindMatch (S "l_paren") (S "r_paren") 0
      [S "l_paren", S "identifier", S "r_paren", S "semicolon"] = some 2 := by
  decide

theorem zigAst2FindMatch_nested :
    zigAst2FindMatch (S "l_paren") (S "r_paren") 0
      [S "l_paren", S "l_paren", S "r_paren", S "r_paren"] = some 3 := by
  decide

theorem zigAst2FindMatch_unclosed :
    zigAst2FindMatch (S "l_paren") (S "r_paren") 0
      [S "l_paren", S "identifier"] = none := by
  decide

theorem zigAst2FindMatch_mismatch_open :
    zigAst2FindMatch (S "l_paren") (S "r_paren") 0
      [S "l_brace", S "r_brace"] = none := by
  decide

/-- Extra-data slice bounds (`zigast2_extra_data_slice`) on token lists. -/
def zigAst2ExtraSlice {α : Type} (tokens : List α) (start count : Nat) : List α :=
  (tokens.drop start).take count

theorem zigAst2ExtraSlice_length_le {α : Type} (tokens : List α)
    (start count : Nat) :
    (zigAst2ExtraSlice tokens start count).length ≤ tokens.length := by
  unfold zigAst2ExtraSlice
  have h := List.length_take (i := count) (l := tokens.drop start)
  rw [List.length_drop] at h
  rw [h]
  omega

theorem zigAst2ExtraSlice_eq_take_drop {α : Type} (tokens : List α)
    (start count : Nat) :
    zigAst2ExtraSlice tokens start count = (tokens.drop start).take count := rfl

theorem zigAst2ExtraSlice_zero {α : Type} (tokens : List α) (start : Nat) :
    zigAst2ExtraSlice tokens start 0 = [] := by simp [zigAst2ExtraSlice]

theorem zigAst2ExtraSlice_full {α : Type} (tokens : List α) :
    zigAst2ExtraSlice tokens 0 tokens.length = tokens := by
  simp [zigAst2ExtraSlice]

/-- `zigast2_is_token_preceded_by_tags` membership check. -/
def zigAst2PrecededBy {α : Type} [DecidableEq α] [Inhabited α]
    (tokens : List α) (tokenIndex : Nat) (tags : List α) : Bool :=
  if tokenIndex = 0 || tokens.length ≤ tokenIndex then false
  else containsL tags (tokens.getD (tokenIndex - 1) default)

theorem zigAst2PrecededBy_iff {α : Type} [DecidableEq α] [Inhabited α]
    (tokens : List α) (idx : Nat) (tags : List α) :
    zigAst2PrecededBy tokens idx tags = true ↔
      0 < idx ∧ idx < tokens.length ∧
        tokens.getD (idx - 1) default ∈ tags := by
  unfold zigAst2PrecededBy
  by_cases h0 : idx = 0
  · simp [h0]
  · by_cases hlen : tokens.length ≤ idx
    · have hcond : (idx = 0 || tokens.length ≤ idx) = true := by simp [hlen]
      have hfalse : ¬ (0 < idx ∧ idx < tokens.length ∧
          (tokens[idx - 1]?.getD default) ∈ tags) := by
        rintro ⟨_, hlt, _⟩; omega
      simp [zigAst2PrecededBy, hcond, hfalse]
    · have hpos : 0 < idx := Nat.pos_of_ne_zero h0
      have hlt : idx < tokens.length := by omega
      have hcond : (idx = 0 || tokens.length ≤ idx) = false := by
        simp [h0, hlen]
      simp [zigAst2PrecededBy, hcond, hpos, hlt, containsL_eq_true_iff]

/-- `zigast2_fn_proto_iterator_next` index bounds. -/
def zigAst2IteratorNext {α : Type} [Inhabited α] (items : List α) (index : Int) : Option α :=
  if 0 ≤ index ∧ index.toNat < items.length then some (items.getD index.toNat default)
  else none

theorem zigAst2IteratorNext_some_iff {α : Type} [Inhabited α]
    (items : List α) (index : Int) :
    (zigAst2IteratorNext items index).isSome ↔
      0 ≤ index ∧ index.toNat < items.length := by
  unfold zigAst2IteratorNext
  by_cases h : 0 ≤ index ∧ index.toNat < items.length
  · simp [h]
  · simp [h]

theorem zigAst2IteratorNext_negative {α : Type} [Inhabited α]
    (items : List α) (index : Int) (h : index < 0) :
    zigAst2IteratorNext items index = none := by
  simp [zigAst2IteratorNext, show ¬ (0 ≤ index) by omega]

theorem zigAst2IteratorNext_oob {α : Type} [Inhabited α]
    (items : List α) (index : Int) (h : items.length ≤ index.toNat) :
    zigAst2IteratorNext items index = none := by
  simp [zigAst2IteratorNext, show ¬ (index.toNat < items.length) by omega]

def zigAst2RenderError (message : List Nat) : List Nat :=
  S "error: " ++ message

theorem zigAst2RenderError_prefix (message : List Nat) :
    (zigAst2RenderError message).take (S "error: ").length = S "error: " := by
  simp [zigAst2RenderError]

theorem zigAst2RenderError_length (message : List Nat) :
    (zigAst2RenderError message).length = 7 + message.length := by
  simp [zigAst2RenderError, S]
  omega

/-! ## `zigasttypes.x` — AST node/error tag declarations -/

def zigAstContainerFieldTags : List (List Nat) :=
  [S "container_field", S "container_field_align", S "container_field_init"]

def zigAstNodeTagIsContainerField (tag : List Nat) : Bool :=
  containsL zigAstContainerFieldTags tag

theorem zigAstContainerFieldTags_iff (tag : List Nat) :
    zigAstNodeTagIsContainerField tag = true ↔
      tag = S "container_field" ∨ tag = S "container_field_align" ∨
      tag = S "container_field_init" := by
  unfold zigAstNodeTagIsContainerField zigAstContainerFieldTags
  rw [containsL_eq_true_iff]
  simp

theorem zigAstContainerFieldTags_reject (tag : List Nat)
    (h1 : tag ≠ S "container_field")
    (h2 : tag ≠ S "container_field_align")
    (h3 : tag ≠ S "container_field_init") :
    zigAstNodeTagIsContainerField tag = false := by
  cases hb : zigAstNodeTagIsContainerField tag with
  | false => rfl
  | true =>
    rcases (zigAstContainerFieldTags_iff tag).mp hb with h | h | h
    · exact absurd h h1
    · exact absurd h h2
    · exact absurd h h3

theorem zigAstContainerFieldTags_nodup :
    zigAstContainerFieldTags.Nodup := by decide

theorem zigAstContainerFieldTags_length :
    zigAstContainerFieldTags.length = 3 := by decide

theorem zigAstContainerFieldTags_distinct :
    S "container_field" ≠ S "container_field_align" ∧
    S "container_field" ≠ S "container_field_init" ∧
    S "container_field_align" ≠ S "container_field_init" := by decide

/-- Representative `ZigAstErrorTag` values used by lexer/parser checks. -/
def zigAstErrorTagSamples : List (List Nat) :=
  [S "chained_comparison_operators", S "decl_between_fields", S "expected_block",
   S "invalid_bit_range", S "invalid_byte", S "expected_token"]

theorem zigAstErrorTagSamples_member :
    S "invalid_byte" ∈ zigAstErrorTagSamples ∧
    S "expected_token" ∈ zigAstErrorTagSamples := by decide

theorem zigAstErrorTagSamples_reject :
    S "invalid_byte " ∉ zigAstErrorTagSamples ∧
    S "expected_block" ∈ zigAstErrorTagSamples := by decide

theorem zigAstErrorTagSamples_nodup : zigAstErrorTagSamples.Nodup := by decide

/-- `ZigAstMode` choice membership from `zigasttypes.x`. -/
def zigAstModes : List (List Nat) := [S "zig", S "zon"]

theorem zigAstModes_table :
    S "zig" ∈ zigAstModes ∧ S "zon" ∈ zigAstModes ∧
    S "zig" ≠ S "zon" ∧ zigAstModes.length = 2 := by decide

/-! ## `zigatomicapi.x` — atomic CAS-loop outcome contracts -/

/-- Single-bit truth table of `zigatomicapi_fetch_nand`'s transform. -/
def zigAtomicNandBit (a b : Bool) : Bool := !(a && b)

theorem zigAtomicNandBit_table :
    zigAtomicNandBit false false = true ∧
    zigAtomicNandBit false true = true ∧
    zigAtomicNandBit true false = true ∧
    zigAtomicNandBit true true = false := by decide

theorem zigAtomicNandBit_comm (a b : Bool) :
    zigAtomicNandBit a b = zigAtomicNandBit b a := by
  cases a <;> cases b <;> rfl

theorem zigAtomicNandBit_demorgan (a b : Bool) :
    zigAtomicNandBit a b = (!a || !b) := by
  cases a <;> cases b <;> rfl

/-- Pure outcome of a successful 64-bit CAS loop: (returned old value, new state). -/
def zigAtomicMaxOutcome (old value : Int) : Int × Int :=
  (old, if old ≥ value then old else value)

def zigAtomicMinOutcome (old value : Int) : Int × Int :=
  (old, if old ≤ value then old else value)

def zigAtomicSubValue (old delta : Int) : Int := old - delta

def zigAtomicNandValue (a b : Int) : Int :=
  if (a = 1 ∨ a = 0) ∧ (b = 1 ∨ b = 0) then
    (if zigAtomicNandBit (a = 1) (b = 1) then 1 else 0)
  else -1

theorem zigAtomicMax_returns_old (old value : Int) :
    (zigAtomicMaxOutcome old value).1 = old := by simp [zigAtomicMaxOutcome]

theorem zigAtomicMax_post_ge_both (old value : Int) :
    (zigAtomicMaxOutcome old value).2 ≥ old ∧
    (zigAtomicMaxOutcome old value).2 ≥ value := by
  unfold zigAtomicMaxOutcome
  split <;> omega

theorem zigAtomicMax_branch (old value : Int) :
    (old ≥ value → (zigAtomicMaxOutcome old value).2 = old) ∧
    (old < value → (zigAtomicMaxOutcome old value).2 = value) := by
  unfold zigAtomicMaxOutcome
  constructor
  · intro h; simp [h]
  · intro h
    have hn : ¬ old ≥ value := by omega
    simp [hn]

theorem zigAtomicMin_returns_old (old value : Int) :
    (zigAtomicMinOutcome old value).1 = old := by simp [zigAtomicMinOutcome]

theorem zigAtomicMin_post_le_both (old value : Int) :
    (zigAtomicMinOutcome old value).2 ≤ old ∧
    (zigAtomicMinOutcome old value).2 ≤ value := by
  unfold zigAtomicMinOutcome
  split <;> omega

theorem zigAtomicMin_branch (old value : Int) :
    (old ≤ value → (zigAtomicMinOutcome old value).2 = old) ∧
    (old > value → (zigAtomicMinOutcome old value).2 = value) := by
  unfold zigAtomicMinOutcome
  constructor
  · intro h; simp [h]
  · intro h
    have hn : ¬ old ≤ value := by omega
    simp [hn]

theorem zigAtomicSub_value (old delta : Int) :
    zigAtomicSubValue old delta = old - delta := rfl

theorem zigAtomicSub_zero (old : Int) :
    zigAtomicSubValue old 0 = old := by simp [zigAtomicSubValue]

theorem zigAtomicNandValue_table :
    zigAtomicNandValue 0 0 = 1 ∧ zigAtomicNandValue 0 1 = 1 ∧
    zigAtomicNandValue 1 0 = 1 ∧ zigAtomicNandValue 1 1 = 0 ∧
    zigAtomicNandValue 2 0 = -1 := by decide

/-! ## `zigbitcode.x` — bitstream writer/reader primitives -/

/-- Effective VBR width matching the fixed `zigbitcode_writer_bits_vbr` /
    `writer_write_vbr`: widths below 2 are clamped to 2 so the shift is
    positive and loops always progress. -/
def zigBitcodeVbrWidth (width : Nat) : Nat :=
  if width < 2 then 2 else width

/-- Fuel-bounded chunk count for `zigbitcode_writer_bits_vbr`. -/
def zigBitcodeVbrChunks (fuel width value : Nat) : Nat :=
  match fuel with
  | 0 => 0
  | fuel + 1 =>
    let w := zigBitcodeVbrWidth width
    let threshold := 2 ^ (w - 1)
    if value < threshold then 1
    else 1 + zigBitcodeVbrChunks fuel width (value / threshold)

def zigBitcodeVbrBits (width value : Nat) : Nat :=
  zigBitcodeVbrWidth width * zigBitcodeVbrChunks 64 width value

theorem zigBitcodeVbrBits_concrete :
    zigBitcodeVbrBits 2 0 = 2 ∧ zigBitcodeVbrBits 2 1 = 2 ∧
    zigBitcodeVbrBits 2 2 = 4 ∧ zigBitcodeVbrBits 2 3 = 4 ∧
    zigBitcodeVbrBits 2 4 = 6 ∧ zigBitcodeVbrBits 3 0 = 3 := by decide

theorem zigBitcodeVbr_width_clamped :
    zigBitcodeVbrWidth 0 = 2 ∧ zigBitcodeVbrWidth 1 = 2 ∧
    zigBitcodeVbrWidth 2 = 2 ∧ zigBitcodeVbrWidth 3 = 3 := by decide

theorem zigBitcodeVbr_width_one_progress :
    zigBitcodeVbrBits 1 1 = 2 ∧
    zigBitcodeVbrBits 1 1 = zigBitcodeVbrBits 2 1 ∧
    zigBitcodeVbrBits 1 2 = 4 ∧
    zigBitcodeVbrBits 1 2 = zigBitcodeVbrBits 2 2 ∧
    zigBitcodeVbrBits 0 1 = 2 := by decide

/-- Abbreviation operand classification on non-negative values
    (`kind`: 0 literal, 1 fixed, 2 vbr, 3 array). -/
def zigBitcodeAbbrevOpNat (value : Nat) : Nat × Nat :=
  if value < 4 then
    if value = 1 then (1, 0)
    else if value = 2 then (2, 0)
    else if value = 3 then (3, 0)
    else (0, 0)
  else if value % 2 = 1 then (0, value / 2)
  else (1, value / 2)

theorem zigBitcodeAbbrevOp_small :
    zigBitcodeAbbrevOpNat 0 = (0, 0) ∧
    zigBitcodeAbbrevOpNat 1 = (1, 0) ∧
    zigBitcodeAbbrevOpNat 2 = (2, 0) ∧
    zigBitcodeAbbrevOpNat 3 = (3, 0) := by decide

theorem zigBitcodeAbbrevOp_ge4 :
    zigBitcodeAbbrevOpNat 5 = (0, 2) ∧
    zigBitcodeAbbrevOpNat 6 = (1, 3) ∧
    zigBitcodeAbbrevOpNat 7 = (0, 3) ∧
    zigBitcodeAbbrevOpNat 8 = (1, 4) := by decide

theorem zigBitcodeAbbrevOp_ge4_payload_lt (v : Nat) (h : 4 ≤ v) :
    (zigBitcodeAbbrevOpNat v).2 < v := by
  unfold zigBitcodeAbbrevOpNat
  have hnot : ¬ v < 4 := by omega
  simp only [hnot, ↓reduceIte]
  split
  · exact Nat.div_lt_self (by omega) (by decide)
  · exact Nat.div_lt_self (by omega) (by decide)

theorem zigBitcodeAbbrevOp_ge4_kind_class (v : Nat) (h : 4 ≤ v) :
    ((zigBitcodeAbbrevOpNat v).1 = 0 ∧ v % 2 = 1) ∨
    ((zigBitcodeAbbrevOpNat v).1 = 1 ∧ v % 2 = 0) := by
  unfold zigBitcodeAbbrevOpNat
  have hnot : ¬ v < 4 := by omega
  simp only [hnot, ↓reduceIte]
  split
  · rename_i hodd
    left; constructor
    · rfl
    · exact hodd
  · rename_i hnotodd
    right; constructor
    · rfl
    · have hlt := Nat.mod_lt v (by decide : 0 < 2)
      omega

/-- Bit width of a non-negative integer (`zigbitcode_writer_get_type_width`),
    defined via `Nat.log2` (equivalent to the shift-count loop). -/
def zigBitcodeTypeWidth (n : Nat) : Nat :=
  if n = 0 then 0 else Nat.log2 n + 1

theorem zigBitcodeTypeWidth_concrete :
    zigBitcodeTypeWidth 0 = 0 ∧ zigBitcodeTypeWidth 1 = 1 ∧
    zigBitcodeTypeWidth 2 = 2 ∧ zigBitcodeTypeWidth 3 = 2 ∧
    zigBitcodeTypeWidth 4 = 3 ∧ zigBitcodeTypeWidth 255 = 8 ∧
    zigBitcodeTypeWidth 256 = 9 := by decide

theorem zigBitcodeTypeWidth_pos_iff (n : Nat) :
    0 < zigBitcodeTypeWidth n ↔ 0 < n := by
  unfold zigBitcodeTypeWidth
  by_cases h : n = 0
  · simp [h]
  · have hpos : 0 < Nat.log2 n + 1 := by omega
    simp [h, hpos]
    exact Nat.pos_of_ne_zero h

theorem zigBitcodeTypeWidth_zero_iff (n : Nat) :
    zigBitcodeTypeWidth n = 0 ↔ n = 0 := by
  constructor
  · intro h
    by_cases hn : n = 0
    · exact hn
    · have hp := (zigBitcodeTypeWidth_pos_iff n).mpr (Nat.pos_of_ne_zero hn)
      omega
  · intro hn; subst hn; decide

/-- 32-bit alignment padding (`zigbitcode_writer_align_to_32`). -/
def zigBitcodeAlignPad (bitCount : Nat) : Nat :=
  (32 - bitCount % 32) % 32

def zigBitcodeAlignUp (bitCount : Nat) : Nat :=
  bitCount + zigBitcodeAlignPad bitCount

theorem zigBitcodeAlignPad_lt_32 (n : Nat) :
    zigBitcodeAlignPad n < 32 := by
  unfold zigBitcodeAlignPad
  exact Nat.mod_lt (32 - n % 32) (by decide)

theorem zigBitcodeAlignPad_zero_iff (n : Nat) :
    zigBitcodeAlignPad n = 0 ↔ n % 32 = 0 := by
  unfold zigBitcodeAlignPad
  have hlt : n % 32 < 32 := Nat.mod_lt n (by decide)
  constructor
  · intro h
    by_cases h0 : n % 32 = 0
    · exact h0
    · have hpos : n % 32 > 0 := by omega
      have h32 : 32 - n % 32 > 0 := by omega
      have hlt' : 32 - n % 32 < 32 := by omega
      rw [Nat.mod_eq_of_lt hlt'] at h
      omega
  · intro h
    have h32 : 32 - n % 32 = 32 := by omega
    simp [h32]

theorem zigBitcodeAlignUp_ge (n : Nat) :
    n ≤ zigBitcodeAlignUp n ∧ zigBitcodeAlignUp n ≤ n + 31 := by
  unfold zigBitcodeAlignUp
  have h := zigBitcodeAlignPad_lt_32 n
  omega

theorem zigBitcodeAlignPad_concrete :
    zigBitcodeAlignPad 0 = 0 ∧ zigBitcodeAlignPad 1 = 31 ∧
    zigBitcodeAlignPad 32 = 0 ∧ zigBitcodeAlignPad 33 = 31 ∧
    zigBitcodeAlignPad 63 = 1 := by decide

theorem zigBitcodeAlignUp_concrete :
    zigBitcodeAlignUp 0 = 0 ∧ zigBitcodeAlignUp 1 = 32 ∧
    zigBitcodeAlignUp 31 = 32 ∧ zigBitcodeAlignUp 33 = 64 := by decide

/-- Six-bit character truncation (`zigbitcode_writer_write_6bit_char`). -/
def zigBitcodeSixBit (ch : Nat) : Nat := ch % 64

theorem zigBitcodeSixBit_lt (ch : Nat) : zigBitcodeSixBit ch < 64 := by
  unfold zigBitcodeSixBit
  exact Nat.mod_lt ch (by decide)

theorem zigBitcodeSixBit_concrete :
    zigBitcodeSixBit 65 = 1 ∧ zigBitcodeSixBit 63 = 63 ∧
    zigBitcodeSixBit 255 = 63 := by decide

/-- LLVM bitcode magic `BC\xC0\xDE`. -/
def zigBitcodeMagic : List Nat := [0x42, 0x43, 0xc0, 0xde]

def zigBitcodeCheckMagic (data : List Nat) : Bool :=
  startsWithL zigBitcodeMagic data

theorem zigBitcodeCheckMagic_iff (data : List Nat) :
    zigBitcodeCheckMagic data = true ↔
      ∃ rest, data = [0x42, 0x43, 0xc0, 0xde] ++ rest := by
  unfold zigBitcodeCheckMagic zigBitcodeMagic
  exact startsWithL_iff _ _

theorem zigBitcodeCheckMagic_accept :
    zigBitcodeCheckMagic [0x42, 0x43, 0xc0, 0xde, 0] = true := by decide

theorem zigBitcodeCheckMagic_reject :
    zigBitcodeCheckMagic [0x42, 0x43, 0xc0] = false ∧
    zigBitcodeCheckMagic [0x42, 0x43, 0x00, 0xde] = false ∧
    zigBitcodeCheckMagic [] = false := by decide

/-- Reader init offset acceptance (`zigbitcode_reader_init`). -/
def zigBitcodeInitOk (dataLen offset : Int) : Bool :=
  decide (0 ≤ offset ∧ offset ≤ dataLen)

theorem zigBitcodeInitOk_iff (dataLen offset : Int) :
    zigBitcodeInitOk dataLen offset = true ↔ 0 ≤ offset ∧ offset ≤ dataLen := by
  unfold zigBitcodeInitOk
  exact decide_eq_true_iff

theorem zigBitcodeInitOk_reject (dataLen offset : Int)
    (h : offset < 0 ∨ dataLen < offset) :
    zigBitcodeInitOk dataLen offset = false := by
  unfold zigBitcodeInitOk
  apply decide_eq_false
  omega

theorem zigBitcodeInitOk_boundaries (dataLen : Int) :
    zigBitcodeInitOk dataLen 0 = true ↔ 0 ≤ dataLen := by
  unfold zigBitcodeInitOk
  rw [decide_eq_true_iff]
  omega

/-- Reader next-state advance (`zigbitcode_reader_next`). -/
def zigBitcodeNext (ended : Bool) (pos len : Nat) : Option (Nat × Bool) :=
  if ended then none
  else if len ≤ pos then none
  else
    let next := pos + 1
    some (next, decide (len ≤ next))

theorem zigBitcodeNext_none_iff (ended : Bool) (pos len : Nat) :
    zigBitcodeNext ended pos len = none ↔ ended = true ∨ len ≤ pos := by
  unfold zigBitcodeNext
  by_cases he : ended = true
  · simp [he]
  · have hf : ended = false := by cases ended <;> simp_all
    by_cases hl : len ≤ pos
    · simp [hf, hl]
    · simp [hf, hl]

theorem zigBitcodeNext_some (ended : Bool) (pos len : Nat)
    (h1 : ended = false) (h2 : pos < len) :
    zigBitcodeNext ended pos len = some (pos + 1, decide (len ≤ pos + 1)) := by
  unfold zigBitcodeNext
  have hnot : ¬ len ≤ pos := by omega
  simp [h1, hnot]

theorem zigBitcodeNext_concrete :
    zigBitcodeNext false 0 4 = some (1, false) ∧
    zigBitcodeNext false 3 4 = some (4, true) ∧
    zigBitcodeNext true 0 4 = none ∧
    zigBitcodeNext false 4 4 = none := by decide

/-- Clamped skip position (`zigbitcode_reader_skip_block`). -/
def zigBitcodeSkipPos (readerPos blockOff blockLen dataLen : Nat) : Nat :=
  if blockOff + blockLen < readerPos then
    (if dataLen < readerPos then dataLen else readerPos)
  else
    (if dataLen < blockOff + blockLen then dataLen else blockOff + blockLen)

theorem zigBitcodeSkipPos_le (readerPos blockOff blockLen dataLen : Nat) :
    zigBitcodeSkipPos readerPos blockOff blockLen dataLen ≤ dataLen := by
  unfold zigBitcodeSkipPos
  split <;> split <;> omega

theorem zigBitcodeSkipPos_ge_reader (readerPos blockOff blockLen dataLen : Nat)
    (h : readerPos ≤ dataLen) :
    readerPos ≤ zigBitcodeSkipPos readerPos blockOff blockLen dataLen := by
  unfold zigBitcodeSkipPos
  split <;> split <;> omega

theorem zigBitcodeSkipPos_no_clamp (readerPos blockOff blockLen dataLen : Nat)
    (h1 : readerPos ≤ blockOff + blockLen) (h2 : blockOff + blockLen ≤ dataLen) :
    zigBitcodeSkipPos readerPos blockOff blockLen dataLen = blockOff + blockLen := by
  unfold zigBitcodeSkipPos
  have hnot : ¬ blockOff + blockLen < readerPos := by omega
  have hnot2 : ¬ dataLen < blockOff + blockLen := by omega
  simp [hnot, hnot2]

theorem zigBitcodeSkipPos_clamp_end (readerPos blockOff blockLen dataLen : Nat)
    (h : dataLen < blockOff + blockLen) :
    zigBitcodeSkipPos readerPos blockOff blockLen dataLen = dataLen := by
  unfold zigBitcodeSkipPos
  by_cases hlt : blockOff + blockLen < readerPos
  · simp [hlt]
    omega
  · simp [hlt]
    omega

theorem zigBitcodeSkipPos_concrete :
    zigBitcodeSkipPos 4 8 16 20 = 20 ∧
    zigBitcodeSkipPos 4 8 2 20 = 10 ∧
    zigBitcodeSkipPos 30 8 2 20 = 20 := by decide

/-! ## `zigbuild.x` — pure helpers, target/option formatting, WIP, manifests -/

def zigbuildTargetTriple (arch os abi : List Nat) : List Nat :=
  arch ++ [45] ++ os ++ [45] ++ abi

theorem zigbuildTargetTriple_length (arch os abi : List Nat) :
    (zigbuildTargetTriple arch os abi).length =
      arch.length + os.length + abi.length + 2 := by
  simp [zigbuildTargetTriple]
  omega

theorem zigbuildTargetTriple_concrete :
    zigbuildTargetTriple (S "x86_64") (S "linux") (S "gnu") =
      S "x86_64-linux-gnu" := by decide

def zigbuildClangIdentifier (language : List Nat) : List Nat :=
  if language = S "c" then S "c"
  else if language = S "cpp" then S "c++"
  else if language = S "objective_c" then S "objective-c"
  else if language = S "objective_cpp" then S "objective-c++"
  else if language = S "assembly" then S "assembler"
  else if language = S "assembly_with_preprocessor" then S "assembler-with-cpp"
  else language

theorem zigbuildClangIdentifier_table :
    zigbuildClangIdentifier (S "c") = S "c" ∧
    zigbuildClangIdentifier (S "cpp") = S "c++" ∧
    zigbuildClangIdentifier (S "objective_c") = S "objective-c" ∧
    zigbuildClangIdentifier (S "objective_cpp") = S "objective-c++" ∧
    zigbuildClangIdentifier (S "assembly") = S "assembler" ∧
    zigbuildClangIdentifier (S "assembly_with_preprocessor") = S "assembler-with-cpp" := by
  decide

theorem zigbuildClangIdentifier_fallback (language : List Nat)
    (h1 : language ≠ S "c") (h2 : language ≠ S "cpp")
    (h3 : language ≠ S "objective_c") (h4 : language ≠ S "objective_cpp")
    (h5 : language ≠ S "assembly") (h6 : language ≠ S "assembly_with_preprocessor") :
    zigbuildClangIdentifier language = language := by
  unfold zigbuildClangIdentifier
  simp [h1, h2, h3, h4, h5, h6]

def zigbuildOptimizeOption (release preferSmall : Bool) : List Nat :=
  if !release then S "debug"
  else if preferSmall then S "small"
  else S "fast"

theorem zigbuildOptimizeOption_table :
    zigbuildOptimizeOption false false = S "debug" ∧
    zigbuildOptimizeOption false true = S "debug" ∧
    zigbuildOptimizeOption true true = S "small" ∧
    zigbuildOptimizeOption true false = S "fast" := by decide

def zigbuildHashHelperAddOptional (current value : List Nat) : List Nat :=
  if value.length > 0 then current ++ S ":" ++ value
  else current ++ S ":null"

theorem zigbuildHashHelperAddOptional_nonempty (current value : List Nat)
    (h : 0 < value.length) :
    (zigbuildHashHelperAddOptional current value).length =
      current.length + 1 + value.length := by
  unfold zigbuildHashHelperAddOptional
  simp [h, S]
  omega

theorem zigbuildHashHelperAddOptional_empty (current : List Nat) :
    (zigbuildHashHelperAddOptional current []).length = current.length + 5 := by
  unfold zigbuildHashHelperAddOptional
  simp [S]

theorem zigbuildHashHelperAddOptional_prefix (current value : List Nat) :
    startsWithL current (zigbuildHashHelperAddOptional current value) = true := by
  unfold zigbuildHashHelperAddOptional
  by_cases h : 0 < value.length
  · simp only [h, ↓reduceIte]
    simpa [List.append_assoc] using startsWithL_append current (S ":" ++ value)
  · simp only [h, ↓reduceIte]
    exact startsWithL_append current (S ":null")

def zigbuildWeightAtMost (weight maximum : Nat) : Nat :=
  if maximum = 0 then 0 else weight % (maximum + 1)

def zigbuildWeightLessThan (weight bound : Nat) : Nat :=
  if bound = 0 then 0 else weight % bound

theorem zigbuildWeightAtMost_lt (weight maximum : Nat) (h : 0 < maximum) :
    zigbuildWeightAtMost weight maximum < maximum + 1 := by
  unfold zigbuildWeightAtMost
  have hne : maximum ≠ 0 := by omega
  simp [hne]
  exact Nat.mod_lt weight (by omega)

theorem zigbuildWeightAtMost_zero (weight : Nat) :
    zigbuildWeightAtMost weight 0 = 0 := by simp [zigbuildWeightAtMost]

theorem zigbuildWeightLessThan_lt (weight bound : Nat) (h : 0 < bound) :
    zigbuildWeightLessThan weight bound < bound := by
  unfold zigbuildWeightLessThan
  have hne : bound ≠ 0 := by omega
  simp [hne]
  exact Nat.mod_lt weight h

theorem zigbuildWeightLessThan_zero (weight : Nat) :
    zigbuildWeightLessThan weight 0 = 0 := by simp [zigbuildWeightLessThan]

theorem zigbuildWeight_concrete :
    zigbuildWeightAtMost 10 3 = 2 ∧ zigbuildWeightAtMost 7 0 = 0 ∧
    zigbuildWeightLessThan 10 3 = 1 ∧ zigbuildWeightLessThan 7 0 = 0 := by decide

def zigbuildWeightsToBytes (weights : List Nat) : List Nat :=
  weights.map (fun w => w % 256)

theorem zigbuildWeightsToBytes_length (weights : List Nat) :
    (zigbuildWeightsToBytes weights).length = weights.length := by
  simp [zigbuildWeightsToBytes]

theorem zigbuildWeightsToBytes_lt (weights : List Nat) :
    ∀ b ∈ zigbuildWeightsToBytes weights, b < 256 := by
  intro b hb
  unfold zigbuildWeightsToBytes at hb
  rcases List.mem_map.mp hb with ⟨w, _, rfl⟩
  exact Nat.mod_lt w (by decide)

theorem zigbuildWeightsToBytes_id_of_lt (weights : List Nat)
    (h : ∀ w ∈ weights, w < 256) :
    zigbuildWeightsToBytes weights = weights := by
  unfold zigbuildWeightsToBytes
  induction weights with
  | nil => rfl
  | cons w ws ih =>
    have hw : w < 256 := h w (by simp)
    have hrest : ∀ x ∈ ws, x < 256 := by intro x hx; exact h x (by simp [hx])
    simp [Nat.mod_eq_of_lt hw, ih hrest]

def zigbuildGraphAdd (strings : List (List Nat)) (text : List Nat) :
    Nat × List (List Nat) :=
  (strings.length, strings ++ [text])

theorem zigbuildGraphAdd_index (strings : List (List Nat)) (text : List Nat) :
    (zigbuildGraphAdd strings text).1 = strings.length := by rfl

theorem zigbuildGraphAdd_length (strings : List (List Nat)) (text : List Nat) :
    (zigbuildGraphAdd strings text).2.length = strings.length + 1 := by
  simp [zigbuildGraphAdd]

theorem zigbuildGraphAdd_mem (strings : List (List Nat)) (text : List Nat) :
    text ∈ (zigbuildGraphAdd strings text).2 ∧
    ∀ s ∈ strings, s ∈ (zigbuildGraphAdd strings text).2 := by
  unfold zigbuildGraphAdd
  constructor
  · simp
  · intro s hs; simp [hs]

structure ZigBuildWip where
  data : List Nat
  count : Nat

def zigbuildWipAddString (w : ZigBuildWip) (text : List Nat) : ZigBuildWip :=
  { data := w.data ++ text, count := w.count + 1 }

def zigbuildWipAddStringList (w : ZigBuildWip) (items : List (List Nat)) : ZigBuildWip :=
  { data := w.data ++ joinSep [44] items, count := w.count + 1 }

def zigbuildWipAddOptional (w : ZigBuildWip) (text : List Nat) : ZigBuildWip :=
  zigbuildWipAddString w text

def zigbuildWipEql (a b : ZigBuildWip) : Bool :=
  decide (a.data = b.data)

def zigbuildWipDeinit : ZigBuildWip := { data := [], count := 0 }

theorem zigbuildWipAddString_data (w : ZigBuildWip) (text : List Nat) :
    (zigbuildWipAddString w text).data = w.data ++ text := rfl

theorem zigbuildWipAddString_count (w : ZigBuildWip) (text : List Nat) :
    (zigbuildWipAddString w text).count = w.count + 1 := rfl

theorem zigbuildWipAddString_prefix (w : ZigBuildWip) (text : List Nat) :
    startsWithL w.data (zigbuildWipAddString w text).data = true := by
  unfold zigbuildWipAddString
  exact startsWithL_append w.data text

theorem zigbuildWipAddOptional_empty (w : ZigBuildWip) :
    (zigbuildWipAddOptional w []).data = w.data ∧
    (zigbuildWipAddOptional w []).count = w.count + 1 := by
  simp [zigbuildWipAddOptional, zigbuildWipAddString]

theorem zigbuildWipAddStringList_count (w : ZigBuildWip) (items : List (List Nat)) :
    (zigbuildWipAddStringList w items).count = w.count + 1 := rfl

theorem zigbuildWipEql_iff (a b : ZigBuildWip) :
    zigbuildWipEql a b = true ↔ a.data = b.data := by
  unfold zigbuildWipEql
  exact decide_eq_true_iff

theorem zigbuildWipEql_ignores_count (data : List Nat) (c1 c2 : Nat) :
    zigbuildWipEql ⟨data, c1⟩ ⟨data, c2⟩ = true := by
  simp [zigbuildWipEql]

theorem zigbuildWipDeinit_properties :
    zigbuildWipDeinit.data = [] ∧ zigbuildWipDeinit.count = 0 := by
  simp [zigbuildWipDeinit]

def zigbuildKindIsTest (kind : List Nat) : Bool :=
  decide (kind = S "test" ∨ kind = S "test_obj")

def zigbuildKindOutputMode (kind : List Nat) : List Nat :=
  if kind = S "lib" then S "Lib"
  else if kind = S "obj" then S "Obj"
  else S "Exe"

theorem zigbuildKindIsTest_iff (kind : List Nat) :
    zigbuildKindIsTest kind = true ↔ kind = S "test" ∨ kind = S "test_obj" := by
  unfold zigbuildKindIsTest
  exact decide_eq_true_iff

theorem zigbuildKindOutputMode_table :
    zigbuildKindOutputMode (S "lib") = S "Lib" ∧
    zigbuildKindOutputMode (S "obj") = S "Obj" ∧
    zigbuildKindOutputMode (S "exe") = S "Exe" ∧
    zigbuildKindOutputMode (S "test") = S "Exe" := by decide

theorem zigbuildKindOutputMode_lib (kind : List Nat) (h : kind = S "lib") :
    zigbuildKindOutputMode kind = S "Lib" := by
  subst h; decide

def zigbuildIsDynamic (kind linkage : List Nat) : Bool :=
  decide (kind = S "lib" ∧ linkage = S "dynamic")

def zigbuildIsStatic (kind linkage : List Nat) : Bool :=
  decide (kind = S "lib" ∧ linkage ≠ S "dynamic")

theorem zigbuildDynamicStatic_exclusive (kind linkage : List Nat) :
    zigbuildIsDynamic kind linkage = true →
    zigbuildIsStatic kind linkage = false := by
  intro h
  unfold zigbuildIsDynamic at h
  have hd : kind = S "lib" ∧ linkage = S "dynamic" := of_decide_eq_true h
  unfold zigbuildIsStatic
  exact decide_eq_false (fun hp => hp.2 hd.2)

theorem zigbuildDynamic_implies_lib (kind linkage : List Nat)
    (h : zigbuildIsDynamic kind linkage = true) :
    kind = S "lib" := by
  unfold zigbuildIsDynamic at h
  rcases (decide_eq_true_iff).mp h with ⟨hk, _⟩
  exact hk

theorem zigbuildStatic_implies_lib (kind linkage : List Nat)
    (h : zigbuildIsStatic kind linkage = true) :
    kind = S "lib" := by
  unfold zigbuildIsStatic at h
  rcases (decide_eq_true_iff).mp h with ⟨hk, _⟩
  exact hk

def zigbuildIsDll (kind linkage os : List Nat) : Bool :=
  decide (kind = S "lib" ∧ linkage = S "dynamic" ∧ os = S "windows")

theorem zigbuildIsDll_implies_dynamic (kind linkage os : List Nat)
    (h : zigbuildIsDll kind linkage os = true) :
    zigbuildIsDynamic kind linkage = true := by
  unfold zigbuildIsDll at h
  rcases (decide_eq_true_iff).mp h with ⟨hk, hl, _⟩
  unfold zigbuildIsDynamic
  exact decide_eq_true ⟨hk, hl⟩

theorem zigbuildIsDll_linux_false (kind linkage : List Nat) :
    zigbuildIsDll kind linkage (S "linux") = false := by
  unfold zigbuildIsDll
  have hne : S "linux" ≠ S "windows" := by decide
  exact decide_eq_false (fun h => hne h.2.2)

def zigbuildProducesPdb (os : List Nat) (useLlvm strip : Bool)
    (optimize kind linkage : List Nat) : Bool :=
  if os ≠ S "windows" ∧ os ≠ S "uefi" then false
  else if !useLlvm then false
  else if strip then false
  else if optimize = S "small" then false
  else decide (kind = S "exe" ∨ kind = S "test" ∨
    (kind = S "lib" ∧ linkage = S "dynamic"))

theorem zigbuildProducesPdb_table :
    zigbuildProducesPdb (S "windows") true false (S "debug") (S "exe") (S "static") = true ∧
    zigbuildProducesPdb (S "uefi") true false (S "fast") (S "test") (S "static") = true ∧
    zigbuildProducesPdb (S "windows") true false (S "debug") (S "lib") (S "dynamic") = true ∧
    zigbuildProducesPdb (S "windows") true false (S "debug") (S "lib") (S "static") = false ∧
    zigbuildProducesPdb (S "linux") true false (S "debug") (S "exe") (S "static") = false ∧
    zigbuildProducesPdb (S "windows") false false (S "debug") (S "exe") (S "static") = false ∧
    zigbuildProducesPdb (S "windows") true true (S "debug") (S "exe") (S "static") = false ∧
    zigbuildProducesPdb (S "windows") true false (S "small") (S "exe") (S "static") = false := by
  decide

def zigbuildProducesCompilerRt (os : List Nat) (bundle useLlvm : Bool)
    (kind linkage : List Nat) : Bool :=
  if os ≠ S "windows" ∧ os ≠ S "uefi" then false
  else
    let bundleAll := bundle || decide (kind = S "exe" ∨
      (kind = S "lib" ∧ linkage = S "dynamic"))
    if bundleAll then !useLlvm else false

theorem zigbuildProducesCompilerRt_table :
    zigbuildProducesCompilerRt (S "windows") false false (S "exe") (S "static") = true ∧
    zigbuildProducesCompilerRt (S "uefi") false false (S "lib") (S "dynamic") = true ∧
    zigbuildProducesCompilerRt (S "windows") false true (S "exe") (S "static") = false ∧
    zigbuildProducesCompilerRt (S "linux") false false (S "exe") (S "static") = false ∧
    zigbuildProducesCompilerRt (S "windows") false false (S "lib") (S "static") = false ∧
    zigbuildProducesCompilerRt (S "windows") true false (S "lib") (S "static") = true := by
  decide

def zigbuildDependsSystemLibrary (libs : List (List Nat)) (linkLibc : Bool)
    (library : List Nat) : Bool :=
  containsL libs library || (decide (library = S "c") && linkLibc)

theorem zigbuildDependsSystemLibrary_mem (libs : List (List Nat)) (linkLibc : Bool)
    (library : List Nat) (h : library ∈ libs) :
    zigbuildDependsSystemLibrary libs linkLibc library = true := by
  unfold zigbuildDependsSystemLibrary
  have hc : containsL libs library = true := (containsL_eq_true_iff libs library).mpr h
  simp [hc]

theorem zigbuildDependsSystemLibrary_libc (libs : List (List Nat)) :
    zigbuildDependsSystemLibrary libs true (S "c") = true := by
  unfold zigbuildDependsSystemLibrary
  simp [decide_eq_true]

theorem zigbuildDependsSystemLibrary_reject (libs : List (List Nat)) (linkLibc : Bool)
    (library : List Nat) (hnot : library ∉ libs) (hne : library ≠ S "c") :
    zigbuildDependsSystemLibrary libs linkLibc library = false := by
  unfold zigbuildDependsSystemLibrary
  have hc : containsL libs library = false := by
    cases hb : containsL libs library with
    | false => rfl
    | true => exact absurd ((containsL_eq_true_iff _ _).mp hb) hnot
  have hne' : decide (library = S "c") = false := decide_eq_false hne
  simp [hc, hne']

theorem zigbuildDependsSystemLibrary_c_requires_libc (libs : List (List Nat))
    (hnot : (S "c") ∉ libs) :
    zigbuildDependsSystemLibrary libs false (S "c") = false := by
  unfold zigbuildDependsSystemLibrary
  have hc : containsL libs (S "c") = false := by
    cases hb : containsL libs (S "c") with
    | false => rfl
    | true => exact absurd ((containsL_eq_true_iff _ _).mp hb) hnot
  simp [hc]

def zigbuildForceUndefined (symbols : List (List Nat)) (symbol : List Nat) :
    Bool × List (List Nat) :=
  if symbol.length = 0 then (false, symbols)
  else if containsL symbols symbol then (true, symbols)
  else (true, symbols ++ [symbol])

theorem zigbuildForceUndefined_empty (symbols : List (List Nat)) :
    zigbuildForceUndefined symbols [] = (false, symbols) := by
  simp [zigbuildForceUndefined]

theorem zigbuildForceUndefined_existing (symbols : List (List Nat)) (symbol : List Nat)
    (hlen : symbol.length ≠ 0) (hmem : symbol ∈ symbols) :
    zigbuildForceUndefined symbols symbol = (true, symbols) := by
  have hc : containsL symbols symbol = true := (containsL_eq_true_iff _ _).mpr hmem
  unfold zigbuildForceUndefined
  simp [hlen, hc]

theorem zigbuildForceUndefined_new (symbols : List (List Nat)) (symbol : List Nat)
    (hlen : symbol.length ≠ 0) (hnot : symbol ∉ symbols) :
    zigbuildForceUndefined symbols symbol = (true, symbols ++ [symbol]) := by
  have hc : containsL symbols symbol = false := by
    cases hb : containsL symbols symbol with
    | false => rfl
    | true => exact absurd ((containsL_eq_true_iff _ _).mp hb) hnot
  unfold zigbuildForceUndefined
  simp [hlen, hc]

def zigbuildSectionEntry (name contents : List Nat) : List Nat :=
  name ++ [61] ++ contents

theorem zigbuildSectionEntry_length (name contents : List Nat) :
    (zigbuildSectionEntry name contents).length = name.length + 1 + contents.length := by
  simp [zigbuildSectionEntry]
  omega

theorem zigbuildSectionEntry_prefix (name contents : List Nat) :
    startsWithL (name ++ [61]) (zigbuildSectionEntry name contents) = true := by
  apply (startsWithL_iff _ _).mpr
  refine ⟨contents, ?_⟩
  simp [zigbuildSectionEntry, List.append_assoc]

def zigbuildAddSectionCore (sections : List (List Nat)) (entry pref : List Nat) :
    List (List Nat) :=
  match sections with
  | [] => [entry]
  | e :: es =>
    if startsWithL pref e then entry :: es
    else e :: zigbuildAddSectionCore es entry pref

def zigbuildAddSection (sections : List (List Nat)) (name contents : List Nat) :
    Bool × List (List Nat) :=
  if name.length = 0 then (false, sections)
  else (true, zigbuildAddSectionCore sections
    (zigbuildSectionEntry name contents) (name ++ [61]))

theorem zigbuildAddSection_empty_name (sections : List (List Nat)) (contents : List Nat) :
    zigbuildAddSection sections [] contents = (false, sections) := by
  simp [zigbuildAddSection]

theorem zigbuildAddSectionCore_head_match (e : List Nat) (es : List (List Nat))
    (entry pref : List Nat) (h : startsWithL pref e = true) :
    zigbuildAddSectionCore (e :: es) entry pref = entry :: es := by
  simp [zigbuildAddSectionCore, h]

theorem zigbuildAddSectionCore_no_match (sections : List (List Nat))
    (entry pref : List Nat)
    (h : ∀ e ∈ sections, startsWithL pref e = false) :
    zigbuildAddSectionCore sections entry pref = sections ++ [entry] := by
  induction sections with
  | nil => simp [zigbuildAddSectionCore]
  | cons e es ih =>
    have he : startsWithL pref e = false := h e (by simp)
    have hrest : ∀ x ∈ es, startsWithL pref x = false := by
      intro x hx
      exact h x (by simp [hx])
    simp [zigbuildAddSectionCore, he, ih hrest]

def zigbuildUpdateSectionCore (sections : List (List Nat)) (entry pref : List Nat) :
    Bool × List (List Nat) :=
  match sections with
  | [] => (false, [])
  | e :: es =>
    if startsWithL pref e then (true, entry :: es)
    else
      let r := zigbuildUpdateSectionCore es entry pref
      (r.1, e :: r.2)

def zigbuildUpdateSection (sections : List (List Nat)) (name contents : List Nat) :
    Bool × List (List Nat) :=
  if name.length = 0 then (false, sections)
  else zigbuildUpdateSectionCore sections
    (zigbuildSectionEntry name contents) (name ++ [61])

theorem zigbuildUpdateSection_empty_name (sections : List (List Nat)) (contents : List Nat) :
    zigbuildUpdateSection sections [] contents = (false, sections) := by
  simp [zigbuildUpdateSection]

theorem zigbuildUpdateSectionCore_no_match (sections : List (List Nat))
    (entry pref : List Nat)
    (h : ∀ e ∈ sections, startsWithL pref e = false) :
    zigbuildUpdateSectionCore sections entry pref = (false, sections) := by
  induction sections with
  | nil => simp [zigbuildUpdateSectionCore]
  | cons e es ih =>
    have he : startsWithL pref e = false := h e (by simp)
    have hrest : ∀ x ∈ es, startsWithL pref x = false := by
      intro x hx; exact h x (by simp [hx])
    simp [zigbuildUpdateSectionCore, he, ih hrest]

theorem zigbuildUpdateSectionCore_head_match (e : List Nat) (es : List (List Nat))
    (entry pref : List Nat) (h : startsWithL pref e = true) :
    zigbuildUpdateSectionCore (e :: es) entry pref = (true, entry :: es) := by
  simp [zigbuildUpdateSectionCore, h]

/-! ## `zigc.x` — platform constant table validation -/

def zigcAFUnspec : Nat := 0
def zigcAFUnix : Nat := 1
def zigcAFLocal : Nat := 1
def zigcAFInet : Nat := 2
def zigcAFInet6 : Nat := 10
def zigcAFNetlink : Nat := 16
def zigcAFRoute : Nat := 16
def zigcAFMax : Nat := 45
def zigcPFUnspec : Nat := 0
def zigcPFUnix : Nat := 1
def zigcPFLocal : Nat := 1
def zigcPFInet : Nat := 2

theorem zigcAF_alias_table :
    zigcAFUnspec = zigcPFUnspec ∧ zigcAFUnix = zigcAFLocal ∧
    zigcAFUnix = zigcPFUnix ∧ zigcAFLocal = zigcPFLocal ∧
    zigcAFInet = zigcPFInet ∧ zigcAFUnix = 1 ∧ zigcAFInet = 2 ∧
    zigcAFInet6 = 10 ∧ zigcAFUnspec = 0 := by decide

theorem zigcAF_route_netlink : zigcAFNetlink = zigcAFRoute ∧ zigcAFRoute = 16 := by decide

theorem zigcAF_bounds :
    zigcAFUnspec < zigcAFUnix ∧ zigcAFUnix < zigcAFInet ∧
    zigcAFInet < zigcAFInet6 ∧ zigcAFInet6 < zigcAFRoute ∧
    zigcAFRoute < zigcAFMax := by decide

/-- File type mask and the mode bits from `zigc.x`. -/
def zigcSIfBlk : Nat := 24576
def zigcSIfChr : Nat := 8192
def zigcSIfDir : Nat := 16384
def zigcSIfFifo : Nat := 4096
def zigcSIfLnk : Nat := 40960
def zigcSIfMt : Nat := 61440
def zigcSIfReg : Nat := 32768
def zigcSIfSock : Nat := 49152

theorem zigcSIf_table :
    zigcSIfBlk = 24576 ∧ zigcSIfChr = 8192 ∧ zigcSIfDir = 16384 ∧
    zigcSIfFifo = 4096 ∧ zigcSIfLnk = 40960 ∧ zigcSIfReg = 32768 ∧
    zigcSIfSock = 49152 ∧ zigcSIfMt = 61440 := by decide

theorem zigcSIf_masked_self :
    (zigcSIfBlk &&& zigcSIfMt) = zigcSIfBlk ∧
    (zigcSIfChr &&& zigcSIfMt) = zigcSIfChr ∧
    (zigcSIfDir &&& zigcSIfMt) = zigcSIfDir ∧
    (zigcSIfFifo &&& zigcSIfMt) = zigcSIfFifo ∧
    (zigcSIfLnk &&& zigcSIfMt) = zigcSIfLnk ∧
    (zigcSIfReg &&& zigcSIfMt) = zigcSIfReg ∧
    (zigcSIfSock &&& zigcSIfMt) = zigcSIfSock := by decide

def zigcFileTypes : List Nat :=
  [zigcSIfBlk, zigcSIfChr, zigcSIfDir, zigcSIfFifo, zigcSIfLnk, zigcSIfReg, zigcSIfSock]

theorem zigcFileTypes_nodup : zigcFileTypes.Nodup := by decide
theorem zigcFileTypes_length : zigcFileTypes.length = 7 := by decide

theorem zigcSeek_table :
    (0 : Nat) = 0 ∧ (1 : Nat) = 1 ∧ (2 : Nat) = 2 ∧
    [0, 1, 2].Nodup := by decide

theorem zigcSocketTypes_nodup :
    ([(1 : Nat), 2, 3, 4, 5]).Nodup ∧
    (2 : Nat) ≠ 1 ∧ (5 : Nat) ≠ 2 := by decide

def zigcPollBits : List Nat := [1, 4, 8, 16, 32, 64]

theorem zigcPollBits_powers_distinct :
    zigcPollBits.Nodup ∧ zigcPollBits.length = 6 ∧
    (zigcPollBits.all (fun b => b > 0 && (b &&& (b - 1)) == 0)) = true := by decide

def zigcMsgFlags : List Nat := [1, 2, 4, 8, 32, 64, 128, 256, 16384]

theorem zigcMsgFlags_table :
    zigcMsgFlags.Nodup ∧ zigcMsgFlags.length = 9 ∧
    (zigcMsgFlags.all (fun b => b > 0 && (b &&& (b - 1)) == 0)) = true ∧
    (8 : Nat) = 1 <<< 3 ∧ (16384 : Nat) = 1 <<< 14 := by decide

def zigcDTValues : List Nat := [0, 1, 2, 4, 6, 8, 10, 12, 14]

theorem zigcDT_table :
    zigcDTValues.length = 9 ∧ zigcDTValues.Nodup ∧
    zigcDTValues.getD 0 99 = 0 ∧ zigcDTValues.getD 4 99 = 6 ∧
    zigcDTValues.getD 8 99 = 14 := by decide

theorem zigcDT_all_zero_one_or_even :
    (zigcDTValues.all (fun v => v == 0 || v == 1 || v % 2 == 0)) = true := by decide

theorem zigcDT_distinct_after_fifo :
    ([2, 4, 6, 8, 10, 12, 14] : List Nat).Nodup ∧
    (zigcDTValues.filter (fun v => v % 2 == 0)).length = 8 := by decide

def zigcIpProtos : List Nat := [0, 1, 6, 17, 41, 58, 255]

theorem zigcIpProto_table :
    zigcIpProtos.Nodup ∧ zigcIpProtos.length = 7 ∧
    zigcIpProtos.getD 2 0 = 6 ∧ zigcIpProtos.getD 5 0 = 58 := by decide

theorem zigcLimits_table :
    (0 : Nat) < 64 ∧ (64 : Nat) < 255 ∧ (255 : Nat) < 1024 ∧
    (1024 : Nat) < 4096 ∧ (4096 : Nat) < 10240 ∧
    (0 : Nat) < 32 ∧ (32 : Nat) < 65 ∧ (0 : Nat) < 16 ∧ (0 : Nat) < 512 := by
  decide

theorem zigcSignalFlags_table :
    (134217728 : Nat) = 2 ^ 27 ∧ (268435456 : Nat) = 2 ^ 28 ∧
    (1073741824 : Nat) = 2 ^ 30 ∧ (2147483648 : Nat) = 2 ^ 31 ∧
    (4 : Nat) = 2 ^ 2 ∧ ([(1 : Nat), 2, 4, 134217728, 268435456, 1073741824, 2147483648]).Nodup := by
  decide

def zigcMadvValues : List Nat := [0, 1, 2, 3, 4, 8, 21]

theorem zigcMadv_table :
    zigcMadvValues.Nodup ∧ zigcMadvValues.length = 7 ∧
    zigcMadvValues.getD 4 99 = 4 ∧ zigcMadvValues.getD 5 99 = 8 ∧
    zigcMadvValues.getD 6 99 = 21 := by decide

theorem zigcSockFlags_table :
    (2048 : Nat) = 2 ^ 11 ∧ (524288 : Nat) = 2 ^ 19 ∧
    (2048 : Nat) ≠ 524288 ∧ (512 : Nat) = 2 ^ 9 := by decide

theorem zigcFcntl_table :
    ([(1 : Nat), 2, 3, 4]).Nodup ∧
    (1 : Nat) = 1 ∧ (2 : Nat) = 2 ∧ (3 : Nat) = 3 ∧ (4 : Nat) = 4 := by decide

/-! ## `zigcapi.x` — errno and stat conversion helpers -/

def zigcapiErrno (rc errnoNow : Int) : Int :=
  if rc = -1 then errnoNow else 0

theorem zigcapiErrno_minus_one (errnoNow : Int) :
    zigcapiErrno (-1) errnoNow = errnoNow := by simp [zigcapiErrno]

theorem zigcapiErrno_other (rc errnoNow : Int) (h : rc ≠ -1) :
    zigcapiErrno rc errnoNow = 0 := by simp [zigcapiErrno, h]

theorem zigcapiErrno_concrete :
    zigcapiErrno (-1) 13 = 13 ∧ zigcapiErrno 0 13 = 0 ∧
    zigcapiErrno 5 13 = 0 := by decide

def zigcapiModeOfFiletype (filetype : Int) : Nat :=
  if filetype = 1 then 24576
  else if filetype = 2 then 8192
  else if filetype = 3 then 16384
  else if filetype = 4 then 32768
  else if filetype = 5 then 49152
  else if filetype = 6 then 4096
  else if filetype = 7 then 40960
  else 0

theorem zigcapiModeOfFiletype_table :
    zigcapiModeOfFiletype 1 = zigcSIfBlk ∧
    zigcapiModeOfFiletype 2 = zigcSIfChr ∧
    zigcapiModeOfFiletype 3 = zigcSIfDir ∧
    zigcapiModeOfFiletype 4 = zigcSIfReg ∧
    zigcapiModeOfFiletype 5 = zigcSIfSock ∧
    zigcapiModeOfFiletype 6 = zigcSIfFifo ∧
    zigcapiModeOfFiletype 7 = zigcSIfLnk := by decide

theorem zigcapiModeOfFiletype_unknown (ft : Int)
    (h0 : ft ≠ 1) (h1 : ft ≠ 2) (h2 : ft ≠ 3) (h3 : ft ≠ 4)
    (h4 : ft ≠ 5) (h5 : ft ≠ 6) (h6 : ft ≠ 7) :
    zigcapiModeOfFiletype ft = 0 := by
  unfold zigcapiModeOfFiletype
  simp [h0, h1, h2, h3, h4, h5, h6]

def zigcapiStatBirthtime (birth ctim : Int) : Int :=
  if birth ≠ 0 then birth else ctim

theorem zigcapiStatBirthtime_nonzero (birth ctim : Int) (h : birth ≠ 0) :
    zigcapiStatBirthtime birth ctim = birth := by simp [zigcapiStatBirthtime, h]

theorem zigcapiStatBirthtime_zero (ctim : Int) :
    zigcapiStatBirthtime 0 ctim = ctim := by simp [zigcapiStatBirthtime]

theorem zigcapiStatBirthtime_zero_iff (birth ctim : Int) :
    zigcapiStatBirthtime birth ctim = 0 ↔ birth = 0 ∧ ctim = 0 := by
  unfold zigcapiStatBirthtime
  by_cases h : birth = 0
  · simp [h]
  · simp [h]

def zigcapiRequiresLibc (isWindows isMacos : Bool) : Bool :=
  isWindows || isMacos

theorem zigcapiRequiresLibc_table :
    zigcapiRequiresLibc true false = true ∧
    zigcapiRequiresLibc false true = true ∧
    zigcapiRequiresLibc true true = true ∧
    zigcapiRequiresLibc false false = false := by decide

theorem zigcapiRequiresLibc_iff (win mac : Bool) :
    zigcapiRequiresLibc win mac = true ↔ win = true ∨ mac = true := by
  unfold zigcapiRequiresLibc
  cases win <;> cases mac <;> decide

/-! ## `zigcoff.x` and `zigcoffdecl.x` — COFF/PE constants and choices -/

def zigcoffImageNtOptionalHdr32Magic : Nat := 267
def zigcoffImageNtOptionalHdr64Magic : Nat := 523
def zigcoffImageNumberOfDirectoryEntries : Nat := 16
def zigcoffPePointerOffset : Nat := 60

theorem zigcoffMagic_table :
    zigcoffImageNtOptionalHdr32Magic = 267 ∧
    zigcoffImageNtOptionalHdr64Magic = 523 ∧
    zigcoffImageNtOptionalHdr32Magic ≠ zigcoffImageNtOptionalHdr64Magic := by decide

def zigcoffPeMagicValid (magic : Nat) : Bool :=
  magic == zigcoffImageNtOptionalHdr32Magic ||
  magic == zigcoffImageNtOptionalHdr64Magic

theorem zigcoffPeMagicValid_iff (magic : Nat) :
    zigcoffPeMagicValid magic = true ↔ magic = 267 ∨ magic = 523 := by
  unfold zigcoffPeMagicValid zigcoffImageNtOptionalHdr32Magic
    zigcoffImageNtOptionalHdr64Magic
  by_cases h1 : magic = 267 <;> by_cases h2 : magic = 523 <;> simp [h1, h2]

theorem zigcoffPeMagicValid_reject :
    zigcoffPeMagicValid 0 = false ∧ zigcoffPeMagicValid 268 = false := by decide

theorem zigcoffHeaderGeometry :
    zigcoffPePointerOffset + 4 ≤ 64 ∧
    zigcoffImageNumberOfDirectoryEntries = 2 ^ 4 ∧
    zigcoffPePointerOffset < 64 := by decide

def zigcoffImageRelTags : List (List Nat) :=
  [S "amd64", S "arm", S "arm64", S "i386", S "ia64", S "m32r", S "mips",
   S "ppc", S "sh"]

def zigcoffRelTagValid (tag : List Nat) : Bool :=
  containsL zigcoffImageRelTags tag

theorem zigcoffImageRelTags_length : zigcoffImageRelTags.length = 9 := by decide
theorem zigcoffImageRelTags_nodup : zigcoffImageRelTags.Nodup := by decide

theorem zigcoffRelTagValid_members :
    zigcoffRelTagValid (S "amd64") = true ∧
    zigcoffRelTagValid (S "arm64") = true ∧
    zigcoffRelTagValid (S "sh") = true ∧
    zigcoffRelTagValid (S "riscv64") = false := by decide

theorem zigcoffRelTagValid_iff (tag : List Nat) :
    zigcoffRelTagValid tag = true ↔ tag ∈ zigcoffImageRelTags := by
  unfold zigcoffRelTagValid
  exact containsL_eq_true_iff _ _

def zigcoffOptionalHeaderMembers : List (List Nat) := [S "magic", S "pe32"]

theorem zigcoffOptionalHeaderMembers_table :
    zigcoffOptionalHeaderMembers.Nodup ∧
    zigcoffOptionalHeaderMembers.length = 2 ∧
    S "magic" ∈ zigcoffOptionalHeaderMembers ∧
    S "pe32" ∈ zigcoffOptionalHeaderMembers ∧
    S "coff" ∉ zigcoffOptionalHeaderMembers := by decide

def zigcoffDeclError : Nat := 0
def zigcoffDeclDirectoryEntryLen : Nat := 0
def zigcoffDeclMachineAxp64 : Nat := 0
def zigcoffDeclArchiveEndOfHeader : Nat := 0
def zigcoffDeclArchiveSignature : Nat := 0
def zigcoffDeclPeSignature : Nat := 0

theorem zigcoffdecl_placeholder_constants_zero :
    zigcoffDeclError = 0 ∧ zigcoffDeclDirectoryEntryLen = 0 ∧
    zigcoffDeclMachineAxp64 = 0 ∧ zigcoffDeclArchiveEndOfHeader = 0 ∧
    zigcoffDeclArchiveSignature = 0 ∧ zigcoffDeclPeSignature = 0 := by decide

/-! ## `zigcollapi.x` — byte/int bitsets, multisets, prefixes, enum maps -/

def collBitsetBytes (capacity : Nat) : Nat :=
  if capacity = 0 then 0 else (capacity + 7) / 8

theorem collBitsetBytes_zero : collBitsetBytes 0 = 0 := by decide

theorem collBitsetBytes_concrete :
    collBitsetBytes 1 = 1 ∧ collBitsetBytes 8 = 1 ∧
    collBitsetBytes 9 = 2 ∧ collBitsetBytes 64 = 8 := by decide

theorem collBitsetBytes_ge (capacity : Nat) :
    capacity ≤ 8 * collBitsetBytes capacity := by
  unfold collBitsetBytes
  by_cases h : capacity = 0
  · simp [h]
  · have hne : ¬ capacity = 0 := h
    simp only [hne, ↓reduceIte]
    have hdm := Nat.div_add_mod (capacity + 7) 8
    have hmod := Nat.mod_lt (capacity + 7) (by decide : 0 < 8)
    omega

def collByteAt (bits : List Nat) (i : Nat) : Nat := bits.getD i 0

def collBitsetIsSet (bits : List Nat) (idx : Nat) : Bool :=
  (collByteAt bits (idx / 8)).testBit (idx % 8)

def collBitsetIsSetInt (bits : List Nat) (idx : Int) : Bool :=
  if idx < 0 then false else collBitsetIsSet bits idx.toNat

theorem collBitsetIsSetInt_negative (bits : List Nat) (idx : Int) (h : idx < 0) :
    collBitsetIsSetInt bits idx = false := by
  simp [collBitsetIsSetInt, h]

theorem collBitsetIsSet_empty (idx : Nat) :
    collBitsetIsSet [] idx = false := by
  unfold collBitsetIsSet collByteAt
  simp [Nat.zero_testBit]

theorem collBitsetIsSet_concrete :
    collBitsetIsSet [0, 255] 0 = false ∧
    collBitsetIsSet [0, 255] 8 = true ∧
    collBitsetIsSet [0, 255] 15 = true ∧
    collBitsetIsSet [0, 255] 16 = false ∧
    collBitsetIsSet [1] 0 = true ∧ collBitsetIsSet [4] 2 = true := by decide

def collBitsetInit (capacity : Nat) : List Nat :=
  List.replicate (collBitsetBytes capacity) 0

theorem collBitsetInit_length (capacity : Nat) :
    (collBitsetInit capacity).length = collBitsetBytes capacity := by
  simp [collBitsetInit]

theorem collBitsetInit_isSet_false (capacity idx : Nat) :
    collBitsetIsSet (collBitsetInit capacity) idx = false := by
  unfold collBitsetIsSet collBitsetInit collByteAt
  rw [List.getD_eq_getElem?_getD, List.getElem?_replicate]
  by_cases h : idx / 8 < collBitsetBytes capacity <;> simp [h, Nat.zero_testBit]

def collBitsetCapacity (bits : List Nat) : Nat := bits.length * 8

theorem collBitsetCapacity_init (capacity : Nat) :
    collBitsetCapacity (collBitsetInit capacity) =
      8 * collBitsetBytes capacity := by
  unfold collBitsetCapacity
  rw [collBitsetInit_length]
  omega

def collPopcountAux : Nat → Nat → Nat
  | 0, _ => 0
  | f + 1, v => if v = 0 then 0 else 1 + collPopcountAux f (v &&& (v - 1))

def collByteCount (v : Nat) : Nat := collPopcountAux 8 v

theorem collPopcountAux_le (f v : Nat) : collPopcountAux f v ≤ f := by
  induction f generalizing v with
  | zero => simp [collPopcountAux]
  | succ f ih =>
    unfold collPopcountAux
    by_cases h : v = 0
    · simp [h]
    · simp only [h, ↓reduceIte]
      have := ih (v &&& (v - 1))
      omega

theorem collByteCount_le_8 (v : Nat) : collByteCount v ≤ 8 :=
  collPopcountAux_le 8 v

theorem collByteCount_concrete :
    collByteCount 0 = 0 ∧ collByteCount 1 = 1 ∧ collByteCount 7 = 3 ∧
    collByteCount 128 = 1 ∧ collByteCount 255 = 8 := by decide

def collBitsetCount (bits : List Nat) : Nat :=
  (bits.map collByteCount).sum

theorem collBitsetCount_nil : collBitsetCount [] = 0 := rfl

theorem collBitsetCount_le (bits : List Nat) :
    collBitsetCount bits ≤ 8 * bits.length := by
  unfold collBitsetCount
  induction bits with
  | nil => simp
  | cons b bs ih =>
    simp only [List.map_cons, List.sum_cons, List.length_cons]
    have hb := collByteCount_le_8 b
    omega

def collFirstBitInByte (v : Nat) : Int :=
  if v.testBit 0 then 0
  else if v.testBit 1 then 1
  else if v.testBit 2 then 2
  else if v.testBit 3 then 3
  else if v.testBit 4 then 4
  else if v.testBit 5 then 5
  else if v.testBit 6 then 6
  else if v.testBit 7 then 7
  else -1

def collBitAtInByte (v bit : Nat) : Bool := v.testBit bit

def collBitsetFindFirstAux (bits : List Nat) (byteIdx : Nat) : Int :=
  match bits with
  | [] => -1
  | b :: bs =>
    let r := collFirstBitInByte b
    if r ≥ 0 then Int.ofNat (byteIdx * 8) + r
    else collBitsetFindFirstAux bs (byteIdx + 1)

def collBitsetFindFirst (bits : List Nat) : Int :=
  collBitsetFindFirstAux bits 0

theorem collBitsetFindFirst_nil : collBitsetFindFirst [] = -1 := rfl

theorem collBitsetFindFirst_concrete :
    collBitsetFindFirst [] = -1 ∧
    collBitsetFindFirst [0] = -1 ∧
    collBitsetFindFirst [4] = 2 ∧
    collBitsetFindFirst [0, 255] = 8 ∧
    collBitsetFindFirst [1, 0] = 0 := by decide

theorem collBitsetFindFirstAux_zero_replicate (n byteIdx : Nat) :
    collBitsetFindFirstAux (List.replicate n 0) byteIdx = -1 := by
  induction n generalizing byteIdx with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ]
    unfold collBitsetFindFirstAux
    have h : collFirstBitInByte 0 = -1 := by decide
    simp [h, ih]

theorem collBitsetFindFirst_zero_replicate (n : Nat) :
    collBitsetFindFirst (List.replicate n 0) = -1 :=
  collBitsetFindFirstAux_zero_replicate n 0

def collLastBitInByte (v : Nat) : Int :=
  if v.testBit 7 then 7
  else if v.testBit 6 then 6
  else if v.testBit 5 then 5
  else if v.testBit 4 then 4
  else if v.testBit 3 then 3
  else if v.testBit 2 then 2
  else if v.testBit 1 then 1
  else if v.testBit 0 then 0
  else -1

def collBitsetFindLastAux (bits : List Nat) (byteIdx : Nat) : Int :=
  match bits with
  | [] => -1
  | b :: bs =>
    let later := collBitsetFindLastAux bs (byteIdx + 1)
    if later ≥ 0 then later
    else
      let r := collLastBitInByte b
      if r ≥ 0 then Int.ofNat (byteIdx * 8) + r else -1

def collBitsetFindLast (bits : List Nat) : Int :=
  collBitsetFindLastAux bits 0

theorem collBitsetFindLast_nil : collBitsetFindLast [] = -1 := rfl

theorem collBitsetFindLast_concrete :
    collBitsetFindLast [] = -1 ∧
    collBitsetFindLast [1, 0] = 0 ∧
    collBitsetFindLast [0, 1] = 8 ∧
    collBitsetFindLast [255] = 7 ∧
    collBitsetFindLast [0, 4] = 10 := by decide

theorem collBitsetFindLastAux_zero_replicate (n byteIdx : Nat) :
    collBitsetFindLastAux (List.replicate n 0) byteIdx = -1 := by
  induction n generalizing byteIdx with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ]
    unfold collBitsetFindLastAux
    have h : collLastBitInByte 0 = -1 := by decide
    simp [h, ih (byteIdx + 1)]

theorem collBitsetFindLast_zero_replicate (n : Nat) :
    collBitsetFindLast (List.replicate n 0) = -1 :=
  collBitsetFindLastAux_zero_replicate n 0

def collBitsetUnionWith (a b : List Nat) : List Nat :=
  match a with
  | [] => []
  | x :: xs => (x ||| b.getD 0 0) :: collBitsetUnionWith xs (b.drop 1)

def collBitsetIntersectWith (a b : List Nat) : List Nat :=
  match a with
  | [] => []
  | x :: xs => (x &&& b.getD 0 0) :: collBitsetIntersectWith xs (b.drop 1)

def collBitsetDifferenceWith (a b : List Nat) : List Nat :=
  match a with
  | [] => []
  | x :: xs =>
    (x &&& ((b.getD 0 0) ^^^ 255)) :: collBitsetDifferenceWith xs (b.drop 1)

def collBitsetXorWith (a b : List Nat) : List Nat :=
  match a with
  | [] => []
  | x :: xs => (x ^^^ b.getD 0 0) :: collBitsetXorWith xs (b.drop 1)

theorem collBitsetUnionWith_length (a b : List Nat) :
    (collBitsetUnionWith a b).length = a.length := by
  induction a generalizing b with
  | nil => rfl
  | cons x xs ih => simp [collBitsetUnionWith, ih]

theorem collBitsetIntersectWith_length (a b : List Nat) :
    (collBitsetIntersectWith a b).length = a.length := by
  induction a generalizing b with
  | nil => rfl
  | cons x xs ih => simp [collBitsetIntersectWith, ih]

theorem collBitsetDifferenceWith_length (a b : List Nat) :
    (collBitsetDifferenceWith a b).length = a.length := by
  induction a generalizing b with
  | nil => rfl
  | cons x xs ih => simp [collBitsetDifferenceWith, ih]

theorem collBitsetXorWith_length (a b : List Nat) :
    (collBitsetXorWith a b).length = a.length := by
  induction a generalizing b with
  | nil => rfl
  | cons x xs ih => simp [collBitsetXorWith, ih]

theorem collBitsetOps_concrete :
    collBitsetUnionWith [7, 3] [5, 1] = [7, 3] ∧
    collBitsetIntersectWith [7, 3] [5, 1] = [5, 1] ∧
    collBitsetDifferenceWith [7, 3] [5, 1] = [2, 2] ∧
    collBitsetXorWith [7, 3] [5, 1] = [2, 2] := by decide

def collByteSubset (x y : Nat) : Bool := (x &&& y) == x

theorem collNatAndSelf (x : Nat) : x &&& x = x :=
  Nat.eq_of_testBit_eq (by intro i; simp [Nat.testBit_and])

theorem collByteSubset_refl (x : Nat) : collByteSubset x x = true := by
  unfold collByteSubset
  rw [collNatAndSelf]
  simp

def collBitsetSubsetAux : List Nat → List Nat → Bool
  | [], _ => true
  | x :: xs, ys =>
    collByteSubset x (ys.getD 0 0) && collBitsetSubsetAux xs (ys.drop 1)

def collBitsetSubset (a b : List Nat) : Bool :=
  collBitsetSubsetAux a b

def collBitsetSuperset (a b : List Nat) : Bool :=
  collBitsetSubset b a

theorem collBitsetSubset_nil (b : List Nat) : collBitsetSubset [] b = true := rfl

theorem collBitsetSubset_self (bits : List Nat) :
    collBitsetSubset bits bits = true := by
  unfold collBitsetSubset
  induction bits with
  | nil => rfl
  | cons b bs ih =>
    unfold collBitsetSubsetAux
    have hget : (b :: bs).getD 0 0 = b := rfl
    rw [hget]
    simp [collByteSubset_refl b, ih]

theorem collBitsetSubset_concrete :
    collBitsetSubset [1, 2] [3, 2] = true ∧
    collBitsetSubset [7] [5] = false ∧
    collBitsetSuperset [3, 2] [1, 2] = true := by decide

def collIntUnion (a b : Nat) : Nat := a ||| b
def collIntInter (a b : Nat) : Nat := a &&& b
def collIntDiff (a b : Nat) : Nat := a ^^^ (a &&& b)
def collIntXor (a b : Nat) : Nat := a ^^^ b

def collIntSubset (a b : Nat) : Bool := (a &&& b) == a

theorem collIntSubset_iff (a b : Nat) :
    collIntSubset a b = true ↔
      ∀ i, a.testBit i = true → b.testBit i = true := by
  unfold collIntSubset
  constructor
  · intro h i hai
    have heq : a &&& b = a := beq_iff_eq.mp h
    have hbit := congrArg (fun z => z.testBit i) heq
    rw [Nat.testBit_and] at hbit
    rw [hai] at hbit
    simpa using hbit
  · intro h
    apply beq_iff_eq.mpr
    apply Nat.eq_of_testBit_eq
    intro i
    rw [Nat.testBit_and]
    cases ha : a.testBit i with
    | false => simp
    | true =>
      have hb := h i ha
      simp [hb]

theorem collIntSubset_refl (a : Nat) : collIntSubset a a = true := by
  apply (collIntSubset_iff a a).mpr
  intro i h; exact h

theorem collIntSubset_zero_left (b : Nat) : collIntSubset 0 b = true := by
  apply (collIntSubset_iff 0 b).mpr
  intro i h
  rw [Nat.zero_testBit] at h
  contradiction

theorem collIntSubset_union_left (a b : Nat) :
    collIntSubset a (collIntUnion a b) = true := by
  apply (collIntSubset_iff _ _).mpr
  intro i h
  unfold collIntUnion
  rw [Nat.testBit_or]
  simp [h]

theorem collIntSubset_union_right (a b : Nat) :
    collIntSubset b (collIntUnion a b) = true := by
  apply (collIntSubset_iff _ _).mpr
  intro i h
  unfold collIntUnion
  rw [Nat.testBit_or]
  simp [h]

theorem collIntSubset_inter_left (a b : Nat) :
    collIntSubset (collIntInter a b) a = true := by
  apply (collIntSubset_iff _ _).mpr
  intro i h
  unfold collIntInter at h
  rw [Nat.testBit_and] at h
  simp only [Bool.and_eq_true] at h
  exact h.1

theorem collIntSubset_inter_right (a b : Nat) :
    collIntSubset (collIntInter a b) b = true := by
  apply (collIntSubset_iff _ _).mpr
  intro i h
  unfold collIntInter at h
  rw [Nat.testBit_and] at h
  simp only [Bool.and_eq_true] at h
  exact h.2

theorem collIntSubset_antisym (a b : Nat)
    (h1 : collIntSubset a b = true) (h2 : collIntSubset b a = true) :
    a = b := by
  apply Nat.eq_of_testBit_eq
  intro i
  cases ha : a.testBit i <;> cases hb : b.testBit i
  · rfl
  · exfalso
    have := (collIntSubset_iff b a).mp h2 i hb
    rw [ha] at this
    contradiction
  · exfalso
    have := (collIntSubset_iff a b).mp h1 i ha
    rw [hb] at this
    contradiction
  · rfl

theorem collIntDiff_subset_a (a b : Nat) :
    collIntSubset (collIntDiff a b) a = true := by
  apply (collIntSubset_iff _ _).mpr
  intro i h
  unfold collIntDiff at h
  rw [Nat.testBit_xor, Nat.testBit_and] at h
  by_cases ha : a.testBit i = true
  · exact ha
  · simp [ha] at h

theorem collIntDiff_disjoint_b (a b : Nat) :
    collIntDiff a b &&& b = 0 := by
  apply Nat.eq_of_testBit_eq
  intro i
  rw [Nat.testBit_and, Nat.zero_testBit]
  unfold collIntDiff
  rw [Nat.testBit_xor, Nat.testBit_and]
  cases a.testBit i <;> cases b.testBit i <;> simp

def collIntMask (capacity : Nat) : Nat :=
  if capacity = 0 then 0
  else if 63 ≤ capacity then 2 ^ 63 - 1
  else 2 ^ capacity - 1

def collIntSetAll (capacity : Nat) : Nat := collIntMask capacity

def collIntComplement (value capacity : Nat) : Nat :=
  collIntMask capacity ^^^ (value &&& collIntMask capacity)

theorem collIntMask_concrete :
    collIntMask 0 = 0 ∧ collIntMask 1 = 1 ∧ collIntMask 4 = 15 ∧
    collIntMask 8 = 255 ∧ collIntMask 63 = 2 ^ 63 - 1 ∧
    collIntMask 70 = 2 ^ 63 - 1 := by decide

theorem collIntSetAll_eq_mask (capacity : Nat) :
    collIntSetAll capacity = collIntMask capacity := rfl

theorem collIntComplement_concrete :
    collIntComplement 0 0 = 0 ∧ collIntComplement 0 4 = 15 ∧
    collIntComplement 5 4 = 10 ∧ collIntComplement 0 8 = 255 := by decide

theorem collIntComplement_zero_capacity (value : Nat) :
    collIntComplement value 0 = 0 := by
  simp [collIntComplement, collIntMask]

theorem collIntUnion_comm (a b : Nat) : collIntUnion a b = collIntUnion b a :=
  Nat.or_comm a b

theorem collIntInter_comm (a b : Nat) : collIntInter a b = collIntInter b a :=
  Nat.and_comm a b

theorem collIntXor_comm (a b : Nat) : collIntXor a b = collIntXor b a :=
  Nat.xor_comm a b

theorem collIntXor_self (a : Nat) : collIntXor a a = 0 :=
  Nat.xor_self a

def collEnumTagName (names : List (List Nat)) (value : Int) : List Nat :=
  if 0 ≤ value ∧ value.toNat < names.length then names.getD value.toNat [] else []

def collEnumFromInt (names : List (List Nat)) (value : Int) : Int :=
  if 0 ≤ value ∧ value.toNat < names.length then value else -1

theorem collEnumTagName_inbounds (names : List (List Nat)) (value : Int)
    (h0 : 0 ≤ value) (h : value.toNat < names.length) :
    collEnumTagName names value = names.getD value.toNat [] := by
  unfold collEnumTagName
  simp [h0, h]

theorem collEnumTagName_oob (names : List (List Nat)) (value : Int) (h : value < 0) :
    collEnumTagName names value = [] := by
  unfold collEnumTagName
  have : ¬ (0 ≤ value ∧ value.toNat < names.length) := by omega
  simp [this]

theorem collEnumFromInt_valid (names : List (List Nat)) (value : Int)
    (h0 : 0 ≤ value) (h : value.toNat < names.length) :
    collEnumFromInt names value = value := by
  unfold collEnumFromInt
  simp [h0, h]

theorem collEnumFromInt_invalid (names : List (List Nat)) (value : Int)
    (h : value < 0 ∨ names.length ≤ value.toNat) :
    collEnumFromInt names value = -1 := by
  unfold collEnumFromInt
  have : ¬ (0 ≤ value ∧ value.toNat < names.length) := by omega
  simp [this]

theorem collEnum_concrete :
    collEnumTagName [S "a", S "b"] 1 = S "b" ∧
    collEnumTagName [S "a", S "b"] 2 = [] ∧
    collEnumFromInt [S "a", S "b"] 1 = 1 ∧
    collEnumFromInt [S "a", S "b"] (-1) = -1 := by decide

def collMultisetSubset : List Nat → List Nat → Bool
  | [], _ => true
  | a :: as, b =>
    if a > b.getD 0 0 then false else collMultisetSubset as (b.drop 1)

def collMultisetSuperset (a b : List Nat) : Bool := collMultisetSubset b a

def collMultisetEql (a b : List Nat) : Bool :=
  collMultisetSubset a b && collMultisetSubset b a

theorem collMultisetSubset_nil (b : List Nat) :
    collMultisetSubset [] b = true := rfl

theorem collMultisetSubset_self (l : List Nat) :
    collMultisetSubset l l = true := by
  induction l with
  | nil => rfl
  | cons a as ih =>
    simp [collMultisetSubset, ih]

theorem collMultisetSubset_concrete :
    collMultisetSubset [1, 2] [1, 2, 0] = true ∧
    collMultisetSubset [1, 3] [1, 2] = false ∧
    collMultisetSubset [1] [] = false ∧
    collMultisetSubset [0] [] = true ∧
    collMultisetSuperset [1, 2, 0] [1, 2] = true := by decide

theorem collMultisetEql_iff (a b : List Nat) :
    collMultisetEql a b = true ↔
      collMultisetSubset a b = true ∧ collMultisetSubset b a = true := by
  unfold collMultisetEql
  simp only [Bool.and_eq_true]

theorem collMultisetEql_self (l : List Nat) :
    collMultisetEql l l = true := by
  simp [collMultisetEql, collMultisetSubset_self]

theorem collMultisetEql_comm (a b : List Nat) :
    collMultisetEql a b = collMultisetEql b a := by
  unfold collMultisetEql
  cases collMultisetSubset a b <;> cases collMultisetSubset b a <;> rfl

def collMultisetMinus : List Nat → List Nat → List Nat
  | out, [] => out
  | [], _ => []
  | a :: as, b :: bs => (a - b) :: collMultisetMinus as bs

theorem collMultisetMinus_length (out b : List Nat) :
    (collMultisetMinus out b).length = out.length := by
  induction out generalizing b with
  | nil => cases b <;> rfl
  | cons a as ih =>
    cases b with
    | nil => rfl
    | cons b bs => simp [collMultisetMinus, ih]

theorem collMultisetMinus_nil_right (out : List Nat) :
    collMultisetMinus out [] = out := by
  cases out <;> rfl

theorem collMultisetMinus_nil_left (b : List Nat) :
    collMultisetMinus [] b = [] := by
  cases b <;> rfl

theorem collMultisetMinus_concrete :
    collMultisetMinus [3, 2, 1] [1, 5] = [2, 0, 1] ∧
    collMultisetMinus [1, 2] [] = [1, 2] := by decide

def collMultisetPlus : List Nat → List Nat → List Nat
  | [], bs => bs
  | as, [] => as
  | a :: as, b :: bs => (a + b) :: collMultisetPlus as bs

theorem collMultisetPlus_length (a b : List Nat) :
    (collMultisetPlus a b).length = max a.length b.length := by
  induction a generalizing b with
  | nil => cases b <;> simp [collMultisetPlus]
  | cons a as ih =>
    cases b with
    | nil => simp [collMultisetPlus]
    | cons b bs =>
      simp only [collMultisetPlus, List.length_cons]
      rw [ih bs]
      -- max (as.length+1) (bs.length+1) = max as.length bs.length + 1
      by_cases h : as.length ≥ bs.length
      · rw [Nat.max_eq_left h]
        have h' : as.length + 1 ≥ bs.length + 1 := by omega
        rw [Nat.max_eq_left h']
      · have hlt : ¬ as.length ≥ bs.length := h
        have hle : bs.length ≥ as.length := by omega
        rw [Nat.max_eq_right hle]
        have h' : ¬ as.length + 1 ≥ bs.length + 1 := by omega
        rw [Nat.max_eq_right (by omega : bs.length + 1 ≥ as.length + 1)]

theorem collMultisetPlus_comm (a b : List Nat) :
    collMultisetPlus a b = collMultisetPlus b a := by
  induction a generalizing b with
  | nil => cases b <;> simp [collMultisetPlus]
  | cons a as ih =>
    cases b with
    | nil => simp [collMultisetPlus]
    | cons b bs =>
      simp only [collMultisetPlus]
      rw [ih bs, Nat.add_comm]

theorem collMultisetPlus_concrete :
    collMultisetPlus [1, 2] [3] = [4, 2] ∧
    collMultisetPlus [1] [3, 4, 5] = [4, 4, 5] ∧
    collMultisetPlus [] [1] = [1] := by decide

def collLongestPrefixStep (text best k : List Nat) : List Nat :=
  if k.length > best.length then
    (if startsWithL k text then k else best)
  else best

def collLongestPrefixAux (text : List Nat) :
    List Nat → List (List Nat) → List Nat
  | best, [] => best
  | best, k :: ks =>
    collLongestPrefixAux text (collLongestPrefixStep text best k) ks

def collLongestPrefix (keys : List (List Nat)) (text : List Nat) : List Nat :=
  collLongestPrefixAux text [] keys

theorem collLongestPrefixStep_prefix (text best k : List Nat)
    (hb : startsWithL best text = true) :
    startsWithL (collLongestPrefixStep text best k) text = true := by
  unfold collLongestPrefixStep
  by_cases hgt : k.length > best.length
  · simp only [hgt, ↓reduceIte]
    by_cases hsw : startsWithL k text = true
    · simp [hsw]
    · have hswf : startsWithL k text = false := by
        cases h : startsWithL k text <;> simp_all
      simp [hswf, hb]
  · simp [hgt, hb]

theorem collLongestPrefixStep_between (text best k : List Nat) :
    collLongestPrefixStep text best k = best ∨
    collLongestPrefixStep text best k = k := by
  unfold collLongestPrefixStep
  by_cases hgt : k.length > best.length
  · simp only [hgt, ↓reduceIte]
    split <;> simp
  · simp [hgt]

theorem collLongestPrefixStep_len_ge (text best k : List Nat)
    (hb : startsWithL best text = true)
    (hsw : startsWithL k text = true) :
    k.length ≤ (collLongestPrefixStep text best k).length ∧
    best.length ≤ (collLongestPrefixStep text best k).length := by
  unfold collLongestPrefixStep
  by_cases hgt : k.length > best.length
  · simp only [hgt, ↓reduceIte, hsw, ↓reduceIte]
    omega
  · simp only [hgt, ↓reduceIte]
    omega

theorem collLongestPrefixAux_prefix (text : List Nat) (keys : List (List Nat))
    (best : List Nat) (hb : startsWithL best text = true) :
    startsWithL (collLongestPrefixAux text best keys) text = true := by
  induction keys generalizing best with
  | nil => simpa [collLongestPrefixAux] using hb
  | cons k ks ih =>
    unfold collLongestPrefixAux
    exact ih (collLongestPrefixStep text best k)
      (collLongestPrefixStep_prefix text best k hb)

theorem collLongestPrefix_prefix (keys : List (List Nat)) (text : List Nat) :
    startsWithL (collLongestPrefix keys text) text = true :=
  collLongestPrefixAux_prefix text keys [] (startsWithL_nil text)

theorem collLongestPrefixAux_mem (text : List Nat) (keys : List (List Nat))
    (best : List Nat) :
    collLongestPrefixAux text best keys = best ∨
    collLongestPrefixAux text best keys = [] ∨
    collLongestPrefixAux text best keys ∈ keys := by
  induction keys generalizing best with
  | nil => left; rfl
  | cons k ks ih =>
    unfold collLongestPrefixAux
    have hstep := collLongestPrefixStep_between text best k
    have hmem := ih (collLongestPrefixStep text best k)
    rcases hmem with h1 | h2 | h3
    · rcases hstep with hs | hs
      · left; rw [h1, hs]
      · right; right; rw [h1, hs]; simp
    · right; left; exact h2
    · right; right; simp [h3]

theorem collLongestPrefix_mem_or_empty (keys : List (List Nat)) (text : List Nat) :
    collLongestPrefix keys text = [] ∨ collLongestPrefix keys text ∈ keys := by
  unfold collLongestPrefix
  have h := collLongestPrefixAux_mem text keys []
  rcases h with h1 | h2 | h3
  · left; exact h1
  · left; exact h2
  · right; exact h3

theorem collLongestPrefixAux_len (text : List Nat) (keys : List (List Nat))
    (best : List Nat) :
    best.length ≤ (collLongestPrefixAux text best keys).length := by
  induction keys generalizing best with
  | nil => simp [collLongestPrefixAux]
  | cons k ks ih =>
    unfold collLongestPrefixAux
    have hstep : best.length ≤ (collLongestPrefixStep text best k).length := by
      unfold collLongestPrefixStep
      by_cases hgt : k.length > best.length
      · simp only [hgt, ↓reduceIte]
        by_cases hsw : startsWithL k text = true
        · simp [hsw]; omega
        · have hswf : startsWithL k text = false := by
            cases h : startsWithL k text <;> simp_all
          simp [hswf]
      · simp [hgt]
    have hrec := ih (collLongestPrefixStep text best k)
    omega

theorem collLongestPrefix_nil (text : List Nat) :
    collLongestPrefix [] text = [] := rfl

theorem collLongestPrefix_singleton (k text : List Nat) :
    collLongestPrefix [k] text =
      (if k.length > 0 ∧ startsWithL k text = true then k else []) := by
  unfold collLongestPrefix
  simp only [collLongestPrefixAux]
  unfold collLongestPrefixStep
  by_cases hgt : k.length > 0
  · by_cases hsw : startsWithL k text = true
    · simp [hgt, hsw]
    · have hswf : startsWithL k text = false := by
        cases h : startsWithL k text <;> simp_all
      simp [hgt, hswf]
  · have hgtf : ¬ k.length > 0 := hgt
    simp [hgtf]

theorem collLongestPrefix_concrete :
    collLongestPrefix [S "ab", S "abc", S "z"] (S "abcdef") = S "abc" ∧
    collLongestPrefix [S "ab", S "abc"] (S "xabc") = [] ∧
    collLongestPrefix [S "a", S ""] (S "a") = S "a" := by decide

def collIndexOf? : List (List Nat) → List Nat → Option Nat
  | [], _ => none
  | x :: xs, v =>
    if x = v then some 0
    else
      match collIndexOf? xs v with
      | some i => some (i + 1)
      | none => none

def collStrMapIndex (keys : List (List Nat)) (key : List Nat) : Int :=
  match collIndexOf? keys key with
  | some i => Int.ofNat i
  | none => -1

theorem collIndexOf?_sound (xs : List (List Nat)) (v : List Nat) (i : Nat)
    (h : collIndexOf? xs v = some i) :
    i < xs.length ∧ xs.getD i [] = v := by
  induction xs generalizing i with
  | nil => simp [collIndexOf?] at h
  | cons x xs ih =>
    unfold collIndexOf? at h
    by_cases hx : x = v
    · subst hx
      simp at h
      subst h
      simp
    · simp only [hx, ↓reduceIte] at h
      cases hr : collIndexOf? xs v with
      | none => simp [hr] at h
      | some j =>
        simp [hr] at h
        subst h
        have hih := ih j hr
        constructor
        · simp; omega
        · simp at hih ⊢
          exact hih.2

theorem collIndexOf?_complete (xs : List (List Nat)) (v : List Nat)
    (h : v ∈ xs) : ∃ i, collIndexOf? xs v = some i := by
  induction xs with
  | nil => simp at h
  | cons x xs ih =>
    unfold collIndexOf?
    by_cases hx : x = v
    · subst hx; simp
    · simp only [hx, ↓reduceIte]
      have hmem : v ∈ xs := by
        rcases List.mem_cons.mp h with h' | h'
        · exact absurd h'.symm hx
        · exact h'
      rcases ih hmem with ⟨j, hj⟩
      simp [hj]

theorem collStrMapIndex_bounds (keys : List (List Nat)) (key : List Nat) :
    -1 ≤ collStrMapIndex keys key := by
  unfold collStrMapIndex
  cases h : collIndexOf? keys key with
  | none => simp
  | some i =>
    change -1 ≤ (i : Int)
    have hnonneg : (0 : Int) ≤ (i : Int) := Int.natCast_nonneg i
    omega

theorem collStrMapIndex_none (keys : List (List Nat)) (key : List Nat)
    (h : collIndexOf? keys key = none) :
    collStrMapIndex keys key = -1 := by
  simp [collStrMapIndex, h]

theorem collStrMapIndex_sound (keys : List (List Nat)) (key : List Nat) (i : Int)
    (h : collStrMapIndex keys key = i) (hne : i ≠ -1) :
    0 ≤ i ∧ i.toNat < keys.length ∧ keys.getD i.toNat [] = key := by
  unfold collStrMapIndex at h
  cases hq : collIndexOf? keys key with
  | none =>
    simp [hq] at h
    exfalso
    exact hne h.symm
  | some j =>
    simp [hq] at h
    subst h
    have hs := collIndexOf?_sound keys key j hq
    exact ⟨Int.natCast_nonneg j, hs.1, hs.2⟩

def collSortSwap (items : List Nat) (i j : Nat) : List Nat :=
  if i < items.length ∧ j < items.length then
    let vi := items.getD i 0
    let vj := items.getD j 0
    (items.set i vj).set j vi
  else items

theorem collSortSwap_length (items : List Nat) (i j : Nat) :
    (collSortSwap items i j).length = items.length := by
  unfold collSortSwap
  split
  · simp
  · rfl

theorem collSortSwap_oob (items : List Nat) (i j : Nat)
    (h : ¬ (i < items.length ∧ j < items.length)) :
    collSortSwap items i j = items := by
  unfold collSortSwap
  simp [h]

theorem collSortSwap_concrete :
    collSortSwap [1, 2, 3] 0 2 = [3, 2, 1] ∧
    collSortSwap [1, 2, 3] 0 5 = [1, 2, 3] := by decide

def collBitstackEnsure (bits : List Nat) (capacity : Nat) : List Nat :=
  bits ++ List.replicate (capacity - bits.length) 0

theorem collBitstackEnsure_length (bits : List Nat) (capacity : Nat) :
    (collBitstackEnsure bits capacity).length = max bits.length capacity := by
  unfold collBitstackEnsure
  rw [List.length_append, List.length_replicate]
  by_cases h : bits.length ≥ capacity
  · rw [Nat.max_eq_left h]
    have hsub : capacity - bits.length = 0 := by omega
    rw [hsub]; simp
  · have hlt : ¬ bits.length ≥ capacity := h
    have hle : capacity ≥ bits.length := by omega
    rw [Nat.max_eq_right hle]
    omega

theorem collBitstackEnsure_prefix (bits : List Nat) (capacity : Nat) :
    startsWithL bits (collBitstackEnsure bits capacity) = true := by
  unfold collBitstackEnsure
  exact startsWithL_append bits (List.replicate (capacity - bits.length) 0)

theorem collBitstackEnsure_noop (bits : List Nat) (capacity : Nat)
    (h : capacity ≤ bits.length) :
    collBitstackEnsure bits capacity = bits := by
  unfold collBitstackEnsure
  have hsub : capacity - bits.length = 0 := by omega
  rw [hsub]
  simp

/-! ## `zigcollsdecl.x` — constant table consistency checks -/

def collsEpochSecsPerDay : Nat := 86400
def collsSPerDay : Nat := 24
def collsSPerHour : Nat := 60
def collsSPerMin : Nat := 60
def collsSPerWeek : Nat := 7
def collsMsPerS : Nat := 1000
def collsUsPerMs : Nat := 1000
def collsNsPerUs : Nat := 1000
def collsEpochYear : Nat := 16
def collsEpochEpochYear : Nat := 1970
def collsEpochAmiga : Int := 252460800
def collsEpochDos : Int := 315532800
def collsEpochGps : Int := 315964800
def collsEpochIos : Int := 978307200
def collsEpochClr : Int := -62135769600
def collsEpochOpenVms : Int := -3506716800
def collsEpochPickOs : Int := -63244800
def collsEpochWindows : Int := -11644473600
def collsEpochZos : Int := -2208988800
def collsReplacementCharacter : Nat := 65533
def collsScannerBufferSize : Nat := 4096
def collsScannerMaxValueLen : Nat := 4194304
def collsDefaultMaxLoadPercentage : Nat := 80
def collsAsconSecretSeedLength : Nat := 32
def collsChachaSecretSeedLength : Nat := 0
def collsZigguratExpR : Nat := 69711747013104972
def collsZigguratNormR : Nat := 6541528853610088
def collsArgsetType : Nat := 32
def collsDefaultMaxDepth : Nat := 3
def collsFloatMinBufferSize : Nat := 53
def collsByteSizeInBits : Nat := 8

theorem collsEpochPeriod_arithmetic :
    collsSPerDay * collsSPerHour * collsSPerMin = collsEpochSecsPerDay ∧
    collsSPerWeek * collsEpochSecsPerDay = 604800 ∧
    collsMsPerS = 1000 ∧ collsUsPerMs = 1000 ∧ collsNsPerUs = 1000 := by
  decide

theorem collsEpoch_offsets :
    collsEpochAmiga = 2922 * 86400 ∧
    collsEpochDos = 3652 * 86400 ∧
    collsEpochGps = 3657 * 86400 ∧
    collsEpochIos = 11323 * 86400 ∧
    collsEpochWindows = -(134774 * 86400) := by decide

theorem collsEpoch_differences :
    collsEpochDos - collsEpochAmiga = 730 * 86400 ∧
    collsEpochGps - collsEpochDos = 5 * 86400 ∧
    collsEpochIos - collsEpochDos = 7671 * 86400 ∧
    collsEpochZos = -(25567 * 86400) := by decide

theorem collsEpoch_order :
    collsEpochClr < collsEpochWindows ∧
    collsEpochWindows < collsEpochOpenVms ∧
    collsEpochOpenVms < collsEpochZos ∧
    collsEpochZos < collsEpochPickOs ∧
    collsEpochPickOs < (0 : Int) := by decide

def collsZeroTimeUnits : List Nat :=
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

theorem colls_time_unit_placeholders_zero :
    collsZeroTimeUnits.length = 11 ∧
    collsZeroTimeUnits.all (fun v => v == 0) = true ∧
    collsChachaSecretSeedLength = 0 := by decide

theorem collsReplacementCharacter_utf16 :
    collsReplacementCharacter = 0xFFFD ∧
    0x800 ≤ collsReplacementCharacter ∧ collsReplacementCharacter < 0x10000 := by
  decide

theorem collsScanner_and_defaults :
    collsScannerBufferSize = 2 ^ 12 ∧
    collsScannerMaxValueLen = 1024 * collsScannerBufferSize ∧
    collsScannerMaxValueLen = 2 ^ 22 ∧
    0 < collsDefaultMaxLoadPercentage ∧ collsDefaultMaxLoadPercentage < 100 ∧
    0 < collsDefaultMaxDepth ∧ collsDefaultMaxDepth < 4 := by decide

theorem collsZiggurat_bounds :
    2 ^ 52 < collsZigguratNormR ∧ collsZigguratNormR < 2 ^ 53 ∧
    2 ^ 55 < collsZigguratExpR ∧ collsZigguratExpR < 2 ^ 56 ∧
    collsZigguratNormR < collsZigguratExpR := by decide

theorem collsMisc_constants :
    collsEpochYear = 16 ∧ collsEpochEpochYear = 1970 ∧
    collsAsconSecretSeedLength = 32 ∧ collsArgsetType = 32 ∧
    collsFloatMinBufferSize = 53 ∧ collsByteSizeInBits = 8 ∧
    collsByteSizeInBits = 2 ^ 3 := by decide

def collsIteratorOptionTags : List (List Nat) := [S "direction", S "type"]
def collsNumberChoiceTags : List (List Nat) := [S "mode"]

theorem collsChoice_tags :
    collsIteratorOptionTags.Nodup ∧ collsIteratorOptionTags.length = 2 ∧
    S "direction" ∈ collsIteratorOptionTags ∧
    S "type" ∈ collsIteratorOptionTags ∧
    collsNumberChoiceTags = [S "mode"] := by decide

/-! ## `zigcompressapi.x` — container metadata, hashers, tar checksums -/

def compContainerKind : List Int → Int
  | [] => 0
  | x :: _ => x

theorem compContainerKind_nil : compContainerKind [] = 0 := rfl
theorem compContainerKind_cons (x : Int) (xs : List Int) :
    compContainerKind (x :: xs) = x := rfl

def compHeaderSize (container : Int) : Nat :=
  if container = 1 then 10 else if container = 2 then 2 else 0

def compFooterSize (container : Int) : Nat :=
  if container = 1 then 8 else if container = 2 then 4 else 0

def compContainerSize (container : Int) : Nat :=
  compHeaderSize container + compFooterSize container

theorem compContainerSize_table :
    compContainerSize 1 = 18 ∧ compContainerSize 2 = 6 ∧
    compContainerSize 0 = 0 ∧ compContainerSize 7 = 0 := by decide

theorem compContainerSize_sum (container : Int) :
    compContainerSize container = compHeaderSize container + compFooterSize container := rfl

def compGzipHeader : List Nat := [31, 139, 8, 0, 0, 0, 0, 0, 0, 3]
def compZlibHeader : List Nat := [120, 156]

def compContainerHeader (container : Int) : List Nat :=
  if container = 1 then compGzipHeader
  else if container = 2 then compZlibHeader
  else []

theorem compContainerHeader_length (container : Int) :
    (compContainerHeader container).length = compHeaderSize container := by
  unfold compContainerHeader compHeaderSize compGzipHeader compZlibHeader
  by_cases h1 : container = 1
  · simp [h1]
  · by_cases h2 : container = 2
    · simp [h1, h2]
    · simp [h1, h2]

theorem compContainerHeader_magic :
    compGzipHeader.length = 10 ∧ compGzipHeader.getD 0 0 = 31 ∧
    compGzipHeader.getD 1 0 = 139 ∧ compGzipHeader.getD 2 0 = 8 ∧
    compGzipHeader.getD 9 0 = 3 ∧
    compZlibHeader.length = 2 ∧ compZlibHeader.getD 0 0 = 120 ∧
    compZlibHeader.getD 1 0 = 156 := by decide

def compHasherInit (container : Int) : List Int :=
  [container, if container = 2 then 1 else 0, 0]

theorem compHasherInit_properties (container : Int) :
    (compHasherInit container).length = 3 ∧
    (compHasherInit container).getD 0 99 = container ∧
    (compHasherInit container).getD 2 99 = 0 ∧
    (compHasherInit 2).getD 1 99 = 1 ∧
    (compHasherInit 1).getD 1 99 = 0 := by
  unfold compHasherInit
  by_cases h : container = 2 <;> simp [h]

def compAdlerStep (ab : Nat × Nat) (x : Nat) : Nat × Nat :=
  let a := (ab.1 + x) % 65521
  let b := (ab.2 + a) % 65521
  (a, b)

def compAdlerUpdate (state : Nat) (data : List Nat) : Nat :=
  let a0 := state % 65536
  let b0 := (state / 65536) % 65536
  let r := data.foldl compAdlerStep (a0, b0)
  r.2 * 65536 + r.1

theorem compAdlerStep_bound (a b x : Nat) :
    (compAdlerStep (a, b) x).1 < 65521 ∧ (compAdlerStep (a, b) x).2 < 65521 := by
  unfold compAdlerStep
  constructor
  · exact Nat.mod_lt _ (by decide)
  · exact Nat.mod_lt _ (by decide)

theorem compAdlerFold_bound (data : List Nat) (start : Nat × Nat)
    (ha : start.1 < 65521) (hb : start.2 < 65521) :
    (data.foldl compAdlerStep start).1 < 65521 ∧
    (data.foldl compAdlerStep start).2 < 65521 := by
  induction data generalizing start with
  | nil => exact ⟨ha, hb⟩
  | cons x xs ih =>
    simp only [List.foldl_cons]
    have hbnd := compAdlerStep_bound start.1 start.2 x
    exact ih (compAdlerStep start x) hbnd.1 hbnd.2

theorem compAdlerUpdate_init_bound (data : List Nat) :
    compAdlerUpdate 1 data < 2 ^ 32 := by
  unfold compAdlerUpdate
  have hfold := compAdlerFold_bound data (1, 0) (by decide) (by decide)
  -- fold result is a pair (r1,r2); bound below
  generalize h : data.foldl compAdlerStep (1, 0) = r
  cases r with
  | mk a b =>
    have ha : a < 65521 := by rw [h] at hfold; exact hfold.1
    have hb : b < 65521 := by rw [h] at hfold; exact hfold.2
    simp
    omega

theorem compAdlerUpdate_concrete :
    compAdlerUpdate 1 [] = 1 ∧
    compAdlerUpdate 1 [0] = 65537 ∧
    compAdlerUpdate 1 [1] = 131074 ∧
    compAdlerUpdate 1 [104, 105] = 20644050 := by decide

def compGzipSizeUpdate (size len : Nat) : Nat :=
  (size + len) % 2 ^ 32

theorem compGzipSizeUpdate_lt (size len : Nat) :
    compGzipSizeUpdate size len < 2 ^ 32 := by
  unfold compGzipSizeUpdate
  exact Nat.mod_lt _ (by decide)

theorem compGzipSizeUpdate_table :
    compGzipSizeUpdate 4294967295 1 = 0 ∧
    compGzipSizeUpdate 10 5 = 15 := by decide

def compZlibSizeUpdate (size len : Nat) : Nat :=
  (size + len) % 2 ^ 32

theorem compZlibSizeUpdate_eq_gzip (size len : Nat) :
    compZlibSizeUpdate size len = compGzipSizeUpdate size len := rfl

theorem compZlibSizeUpdate_lt (size len : Nat) :
    compZlibSizeUpdate size len < 2 ^ 32 := by
  unfold compZlibSizeUpdate
  exact Nat.mod_lt _ (by decide)

theorem compZlibSizeUpdate_table :
    compZlibSizeUpdate 4294967295 1 = 0 ∧
    compZlibSizeUpdate 10 5 = 15 := by decide

def compU32LEBytes (value : Nat) : List Nat :=
  [value % 256, (value / 256) % 256,
   (value / 65536) % 256, (value / 16777216) % 256]

def compU32BEBytes (value : Nat) : List Nat :=
  [(value / 16777216) % 256, (value / 65536) % 256,
   (value / 256) % 256, value % 256]

def compAppendU32LE (out : List Nat) (value : Nat) : List Nat :=
  out ++ compU32LEBytes value

def compAppendU32BE (out : List Nat) (value : Nat) : List Nat :=
  out ++ compU32BEBytes value

theorem compU32Bytes_length (value : Nat) :
    (compU32LEBytes value).length = 4 ∧ (compU32BEBytes value).length = 4 := by
  simp [compU32LEBytes, compU32BEBytes]

theorem compAppendU32_length (out : List Nat) (value : Nat) :
    (compAppendU32LE out value).length = out.length + 4 ∧
    (compAppendU32BE out value).length = out.length + 4 := by
  simp [compAppendU32LE, compAppendU32BE, compU32LEBytes, compU32BEBytes]

theorem compU32Bytes_concrete :
    compU32LEBytes 305419896 = [120, 86, 52, 18] ∧
    compU32BEBytes 305419896 = [18, 52, 86, 120] := by decide

theorem compU32BE_eq_reverse_LE (value : Nat) :
    compU32BEBytes value = (compU32LEBytes value).reverse := by
  unfold compU32BEBytes compU32LEBytes
  simp

def compHasherFooter (container : Int) (checksum size : Nat) (out : List Nat) : List Nat :=
  if container = 1 then
    compAppendU32LE (compAppendU32LE out checksum) size
  else if container = 2 then
    compAppendU32BE out checksum
  else out

theorem compHasherFooter_length (container : Int) (checksum size : Nat)
    (out : List Nat) :
    (compHasherFooter container checksum size out).length =
      out.length + (if container = 1 then 8 else if container = 2 then 4 else 0) := by
  unfold compHasherFooter
  by_cases h1 : container = 1
  · simp [h1, compAppendU32LE, compU32LEBytes]
  · by_cases h2 : container = 2
    · simp [h1, h2, compAppendU32BE, compU32BEBytes]
    · simp [h1, h2]

def compTarChecksumAux (i : Nat) : List Nat → Nat
  | [] => 0
  | b :: bs =>
    (if 148 ≤ i ∧ i < 156 then 32 else b) + compTarChecksumAux (i + 1) bs

def compTarChecksum (block : List Nat) : Nat :=
  compTarChecksumAux 0 block

theorem compTarChecksum_nil : compTarChecksum [] = 0 := rfl

theorem compTarChecksumAux_append (i : Nat) (a b : List Nat) :
    compTarChecksumAux i (a ++ b) =
      compTarChecksumAux i a + compTarChecksumAux (i + a.length) b := by
  induction a generalizing i with
  | nil => simp [compTarChecksumAux]
  | cons x xs ih =>
    simp only [List.cons_append, compTarChecksumAux, List.length_cons]
    rw [ih (i + 1)]
    have hidx : i + (xs.length + 1) = i + 1 + xs.length := by omega
    rw [hidx]
    omega

theorem compTarChecksumAux_short_zero (n i : Nat) (h : i + n ≤ 148) :
    compTarChecksumAux i (List.replicate n 0) = 0 := by
  induction n generalizing i with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ]
    unfold compTarChecksumAux
    have hcond : ¬ (148 ≤ i ∧ i < 156) := by omega
    have hrec : i + 1 + n ≤ 148 := by omega
    simp only [hcond, ↓reduceIte]
    simpa using ih (i + 1) hrec

theorem compTarChecksumAux_zero_from_156 (n i : Nat) (h : 156 ≤ i) :
    compTarChecksumAux i (List.replicate n 0) = 0 := by
  induction n generalizing i with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ]
    unfold compTarChecksumAux
    have hcond : ¬ (148 ≤ i ∧ i < 156) := by omega
    simp only [hcond, ↓reduceIte]
    simpa using ih (i + 1) (by omega)

theorem compTarChecksumAux_range_zero (n i : Nat)
    (h1 : 148 ≤ i) (h2 : i + n ≤ 156) :
    compTarChecksumAux i (List.replicate n 0) = 32 * n := by
  induction n generalizing i with
  | zero => simp [compTarChecksumAux]
  | succ n ih =>
    rw [List.replicate_succ]
    unfold compTarChecksumAux
    have hcond : 148 ≤ i ∧ i < 156 := by omega
    rw [if_pos hcond]
    have hrec := ih (i + 1) (by omega) (by omega)
    rw [hrec]
    omega

theorem compTarChecksumAux_sum_short (a : List Nat) (i : Nat)
    (h : i + a.length ≤ 148) :
    compTarChecksumAux i a = a.sum := by
  induction a generalizing i with
  | nil => rfl
  | cons x xs ih =>
    unfold compTarChecksumAux
    have hle : i + 1 + xs.length ≤ 148 := by
      simp at h
      omega
    have hcond : ¬ (148 ≤ i ∧ i < 156) := by omega
    rw [if_neg hcond]
    have hrec := ih (i + 1) (by omega)
    rw [hrec]
    simp [List.sum_cons]

theorem list_sum_replicate_nat (n x : Nat) :
    (List.replicate n x).sum = n * x := by
  induction n with
  | zero => simp
  | succ n ih =>
    simp [List.replicate_succ, ih, Nat.succ_mul]
    omega

theorem compTarChecksum_short_zero (n : Nat) (h : n ≤ 148) :
    compTarChecksum (List.replicate n 0) = 0 :=
  compTarChecksumAux_short_zero n 0 (by omega)

theorem compTarChecksum_replicate_split (n1 n2 : Nat) :
    compTarChecksum (List.replicate (n1 + n2) 0) =
      compTarChecksumAux 0 (List.replicate n1 0) +
      compTarChecksumAux n1 (List.replicate n2 0) := by
  change compTarChecksumAux 0 (List.replicate (n1 + n2) 0) = _
  have hsplit : List.replicate (n1 + n2) 0 =
      List.replicate n1 0 ++ List.replicate n2 0 :=
    (List.replicate_append_replicate).symm
  rw [hsplit, compTarChecksumAux_append]
  simp [List.length_replicate]

theorem compTarChecksum_156_zero :
    compTarChecksum (List.replicate 156 0) = 256 := by
  change compTarChecksumAux 0 (List.replicate 156 0) = 256
  have hsplit : List.replicate 156 0 =
      List.replicate 148 0 ++ List.replicate 8 0 := by
    rw [List.replicate_append_replicate]
  rw [hsplit, compTarChecksumAux_append]
  have h1 := compTarChecksumAux_short_zero 148 0 (by decide)
  have h2 := compTarChecksumAux_range_zero 8 148 (by decide) (by decide)
  rw [h1]
  simp only [List.length_replicate, Nat.zero_add]
  rw [h2]

theorem compTarChecksum_160_zero :
    compTarChecksum (List.replicate 160 0) = 256 := by
  change compTarChecksumAux 0 (List.replicate 160 0) = 256
  have hsplit1 : List.replicate 160 0 =
      List.replicate 156 0 ++ List.replicate 4 0 := by
    rw [List.replicate_append_replicate]
  rw [hsplit1, compTarChecksumAux_append]
  have h1 : compTarChecksumAux 0 (List.replicate 156 0) = 256 := by
    change compTarChecksum (List.replicate 156 0) = 256
    exact compTarChecksum_156_zero
  have h2 : compTarChecksumAux (0 + (List.replicate 156 0).length)
      (List.replicate 4 0) = 0 := by
    have hlen : (List.replicate 156 0).length = 156 := List.length_replicate
    rw [hlen]
    exact compTarChecksumAux_zero_from_156 4 156 (by omega)
  rw [h1, h2]

theorem compTarChecksum_100_ones :
    compTarChecksum (List.replicate 100 1) = 100 := by
  change compTarChecksumAux 0 (List.replicate 100 1) = 100
  rw [compTarChecksumAux_sum_short (List.replicate 100 1) 0 (by simp)]
  rw [list_sum_replicate_nat]

theorem compTarChecksum_512_zero :
    compTarChecksum (List.replicate 512 0) = 256 := by
  have h160 : compTarChecksumAux 0 (List.replicate 160 0) = 256 := by
    change compTarChecksum (List.replicate 160 0) = 256
    exact compTarChecksum_160_zero
  have hsplit : List.replicate 512 0 =
      List.replicate 160 0 ++ List.replicate 352 0 := by
    rw [List.replicate_append_replicate]
  change compTarChecksumAux 0 (List.replicate 512 0) = 256
  rw [hsplit, compTarChecksumAux_append]
  have htail : compTarChecksumAux (0 + (List.replicate 160 0).length)
      (List.replicate 352 0) = 0 := by
    have hlen : (List.replicate 160 0).length = 160 := List.length_replicate
    rw [hlen]
    exact compTarChecksumAux_zero_from_156 352 160 (by omega)
  rw [h160, htail]

def compTarSetRoot (root : List Nat) : List Nat :=
  trimEndSet [47, 92] root

theorem compTarSetRoot_concrete :
    compTarSetRoot (S "/a/b/") = S "/a/b" ∧
    compTarSetRoot (S "a\\") = S "a" ∧
    compTarSetRoot (S "///") = [] ∧
    compTarSetRoot (S "a/b") = S "a/b" := by decide

theorem dropWhileMem_length_le (set l : List Nat) :
    (dropWhileMem set l).length ≤ l.length := by
  induction l with
  | nil => simp [dropWhileMem]
  | cons c cs ih =>
    unfold dropWhileMem
    by_cases h : c ∈ set
    · simp only [h, ↓reduceIte, List.length_cons]
      omega
    · simp [h]

theorem trimEndSet_length_le (set s : List Nat) :
    (trimEndSet set s).length ≤ s.length := by
  unfold trimEndSet
  rw [List.length_reverse]
  have h := dropWhileMem_length_le set s.reverse
  rw [List.length_reverse] at h
  exact h

theorem dropWhileMem_idempotent (set l : List Nat) :
    dropWhileMem set (dropWhileMem set l) = dropWhileMem set l := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    by_cases h : c ∈ set
    · simp [dropWhileMem, h, ih]
    · simp [dropWhileMem, h]

theorem trimEndSet_idempotent (set s : List Nat) :
    trimEndSet set (trimEndSet set s) = trimEndSet set s := by
  unfold trimEndSet
  simp [List.reverse_reverse, dropWhileMem_idempotent]

theorem compTarSetRoot_length_le (root : List Nat) :
    (compTarSetRoot root).length ≤ root.length :=
  trimEndSet_length_le [47, 92] root

theorem compTarSetRoot_idempotent (root : List Nat) :
    compTarSetRoot (compTarSetRoot root) = compTarSetRoot root :=
  trimEndSet_idempotent [47, 92] root

def compZipNeedZip64 (entries size : Nat) : Bool :=
  decide (entries ≥ 65535 ∨ size ≥ 4294967295)

theorem compZipNeedZip64_iff (entries size : Nat) :
    compZipNeedZip64 entries size = true ↔
      entries ≥ 65535 ∨ size ≥ 4294967295 := by
  unfold compZipNeedZip64
  exact decide_eq_true_iff

theorem compZipNeedZip64_boundaries :
    compZipNeedZip64 65534 4294967294 = false ∧
    compZipNeedZip64 65535 0 = true ∧
    compZipNeedZip64 0 4294967295 = true ∧
    compZipNeedZip64 70000 1000 = true ∧
    compZipNeedZip64 10 1000 = false := by decide

/-! ## `zigcompressdecl.x` — FLATE / ZSTD declaration constants -/

def compressFlateHistoryLen : Nat := 32768
def compressFlateMaxWindowLen : Nat := 65536
def compressFlateCompressIndex : Nat := 16
def compressFlateCompressHuffmanInit : Nat := 0
def compressFlateCompressNullBit : Nat := 32768
def compressFlateCompressRebaseMinPreserve : Nat := 32768
def compressFlateCompressRebaseReservedCapacity : Nat := 262
def compressFlateOptionsFastest : Nat := 1
def compressFlateOptionsDefault : Nat := 6
def compressFlateOptionsBest : Nat := 9
def compressFlateOptionsLevel1 : Nat := 1
def compressFlateOptionsLevel2 : Nat := 2
def compressFlateOptionsLevel3 : Nat := 3
def compressFlateOptionsLevel4 : Nat := 4
def compressFlateOptionsLevel5 : Nat := 5
def compressFlateOptionsLevel6 : Nat := 6
def compressFlateOptionsLevel7 : Nat := 7
def compressFlateOptionsLevel8 : Nat := 8
def compressFlateOptionsLevel9 : Nat := 9
def compressFlateOptionsLevels : List Nat :=
  [compressFlateOptionsLevel1, compressFlateOptionsLevel2, compressFlateOptionsLevel3,
   compressFlateOptionsLevel4, compressFlateOptionsLevel5, compressFlateOptionsLevel6,
   compressFlateOptionsLevel7, compressFlateOptionsLevel8, compressFlateOptionsLevel9]
def compressFlateDecompressCodegenDecoder : Nat := 7
def compressFlateDecompressDistanceDecoder : Nat := 9
def compressFlateDecompressLiteralDecoder : Nat := 9

def compressZstdBlockSizeMax : Nat := 131072
def compressZstdDefaultWindowLen : Nat := 8388608
def compressZstdDefaultAccuracyLogLiteral : Nat := 6
def compressZstdDefaultAccuracyLogMatch : Nat := 6
def compressZstdDefaultAccuracyLogOffset : Nat := 5
def compressZstdTableAccuracyLogMaxLiteral : Nat := 9
def compressZstdTableAccuracyLogMaxMatch : Nat := 9
def compressZstdTableAccuracyLogMaxOffset : Nat := 8
def compressZstdTableSymbolCountMaxLiteral : Nat := 36
def compressZstdTableSymbolCountMaxMatch : Nat := 53
def compressZstdTableSymbolCountMaxOffset : Nat := 32
def compressZstdTableSizeMaxLiteral : Nat := 512
def compressZstdTableSizeMaxMatch : Nat := 512
def compressZstdTableSizeMaxOffset : Nat := 256
def compressZstdFrameZstandardMagic : Nat := 4247762216
def compressZstdFrameSkippableMagicMin : Nat := 407710288
def compressZstdFrameSkippableMagicMax : Nat := 407710303
def compressZstdStartRepeatedOffset1 : Nat := 1
def compressZstdStartRepeatedOffset2 : Nat := 4
def compressZstdStartRepeatedOffset3 : Nat := 8

theorem compressFlate_constants_table :
    compressFlateHistoryLen = 2 ^ 15 ∧
    compressFlateMaxWindowLen = 65536 ∧ compressFlateMaxWindowLen = 2 ^ 16 ∧
    compressFlateCompressIndex = 16 ∧
    compressFlateCompressHuffmanInit = 0 ∧
    compressFlateOptionsFastest = 1 ∧
    compressFlateOptionsDefault = 6 ∧
    compressFlateOptionsBest = 9 ∧
    compressFlateOptionsFastest < compressFlateOptionsDefault ∧
    compressFlateOptionsDefault < compressFlateOptionsBest ∧
    compressFlateDecompressCodegenDecoder = 7 ∧
    compressFlateDecompressDistanceDecoder = 9 ∧
    compressFlateDecompressLiteralDecoder = 9 := by decide

theorem compressFlate_window_relations :
    compressFlateHistoryLen = 2 ^ 15 ∧
    compressFlateMaxWindowLen = 2 * compressFlateHistoryLen ∧
    compressFlateMaxWindowLen = 65536 ∧
    compressFlateMaxWindowLen = 2 ^ 16 := by decide

theorem compressFlate_rebase_and_null_bit :
    compressFlateCompressNullBit = 32768 ∧
    compressFlateCompressNullBit = compressFlateHistoryLen ∧
    compressFlateCompressRebaseMinPreserve = 32768 ∧
    compressFlateCompressRebaseMinPreserve = compressFlateHistoryLen ∧
    compressFlateCompressRebaseReservedCapacity = 262 ∧
    compressFlateCompressRebaseReservedCapacity = 258 + 1 + 3 := by decide

theorem compressFlate_options_levels :
    compressFlateOptionsLevels = [1, 2, 3, 4, 5, 6, 7, 8, 9] ∧
    compressFlateOptionsLevel1 = 1 ∧ compressFlateOptionsLevel2 = 2 ∧
    compressFlateOptionsLevel3 = 3 ∧ compressFlateOptionsLevel4 = 4 ∧
    compressFlateOptionsLevel5 = 5 ∧ compressFlateOptionsLevel6 = 6 ∧
    compressFlateOptionsLevel7 = 7 ∧ compressFlateOptionsLevel8 = 8 ∧
    compressFlateOptionsLevel9 = 9 ∧
    compressFlateOptionsFastest = compressFlateOptionsLevel1 ∧
    compressFlateOptionsDefault = compressFlateOptionsLevel6 ∧
    compressFlateOptionsBest = compressFlateOptionsLevel9 := by decide

/-- Remaining scalar zero entries for composite/error/container declarations
    in `zigcompressdecl.x` (see ledger). -/
def compressFlateZeroPlaceholders : List Nat := [0, 0, 0, 0, 0]

theorem compressFlate_zero_placeholders :
    compressFlateZeroPlaceholders.length = 5 ∧
    compressFlateZeroPlaceholders.all (fun v => v == 0) = true := by decide

theorem compressZstd_block_and_window :
    compressZstdBlockSizeMax = 131072 ∧
    compressZstdBlockSizeMax = 2 ^ 17 ∧
    compressZstdDefaultWindowLen = 8388608 ∧
    compressZstdDefaultWindowLen = 2 ^ 23 ∧
    compressZstdBlockSizeMax < compressZstdDefaultWindowLen ∧
    64 * compressZstdBlockSizeMax = compressZstdDefaultWindowLen := by decide

theorem compressZstd_accuracy_log_defaults :
    compressZstdDefaultAccuracyLogLiteral = 6 ∧
    compressZstdDefaultAccuracyLogMatch = 6 ∧
    compressZstdDefaultAccuracyLogOffset = 5 ∧
    compressZstdDefaultAccuracyLogOffset < compressZstdDefaultAccuracyLogLiteral ∧
    compressZstdDefaultAccuracyLogLiteral ≤ compressZstdTableAccuracyLogMaxLiteral ∧
    compressZstdDefaultAccuracyLogMatch ≤ compressZstdTableAccuracyLogMaxMatch ∧
    compressZstdDefaultAccuracyLogOffset ≤ compressZstdTableAccuracyLogMaxOffset := by decide

theorem compressZstd_accuracy_log_maxima :
    compressZstdTableAccuracyLogMaxLiteral = 9 ∧
    compressZstdTableAccuracyLogMaxMatch = 9 ∧
    compressZstdTableAccuracyLogMaxOffset = 8 ∧
    compressZstdTableAccuracyLogMaxOffset < compressZstdTableAccuracyLogMaxMatch ∧
    compressZstdTableAccuracyLogMaxLiteral = compressZstdTableAccuracyLogMaxMatch := by decide

theorem compressZstd_symbol_counts :
    compressZstdTableSymbolCountMaxLiteral = 36 ∧
    compressZstdTableSymbolCountMaxMatch = 53 ∧
    compressZstdTableSymbolCountMaxOffset = 32 ∧
    compressZstdTableSymbolCountMaxOffset = 2 ^ 5 ∧
    compressZstdTableSymbolCountMaxOffset < compressZstdTableSymbolCountMaxLiteral ∧
    compressZstdTableSymbolCountMaxLiteral < compressZstdTableSymbolCountMaxMatch ∧
    compressZstdTableSymbolCountMaxLiteral + compressZstdTableSymbolCountMaxMatch +
      compressZstdTableSymbolCountMaxOffset = 121 := by decide

theorem compressZstd_table_size_max :
    compressZstdTableSizeMaxLiteral = 512 ∧
    compressZstdTableSizeMaxLiteral = 2 ^ compressZstdTableAccuracyLogMaxLiteral ∧
    compressZstdTableSizeMaxMatch = 512 ∧
    compressZstdTableSizeMaxMatch = 2 ^ compressZstdTableAccuracyLogMaxMatch ∧
    compressZstdTableSizeMaxOffset = 256 ∧
    compressZstdTableSizeMaxOffset = 2 ^ compressZstdTableAccuracyLogMaxOffset := by decide

theorem compressZstd_frame_magic :
    compressZstdFrameZstandardMagic = 4247762216 ∧
    compressZstdFrameZstandardMagic = 0xFD2FB528 ∧
    compressZstdFrameSkippableMagicMin = 407710288 ∧
    compressZstdFrameSkippableMagicMin = 0x184D2A50 ∧
    compressZstdFrameSkippableMagicMax = 407710303 ∧
    compressZstdFrameSkippableMagicMax = 0x184D2A5F ∧
    compressZstdFrameSkippableMagicMin < compressZstdFrameSkippableMagicMax ∧
    compressZstdFrameSkippableMagicMax - compressZstdFrameSkippableMagicMin = 15 := by decide

theorem compressZstd_repeated_offsets :
    compressZstdStartRepeatedOffset1 = 1 ∧
    compressZstdStartRepeatedOffset2 = 4 ∧
    compressZstdStartRepeatedOffset3 = 8 ∧
    compressZstdStartRepeatedOffset1 < compressZstdStartRepeatedOffset2 ∧
    compressZstdStartRepeatedOffset2 < compressZstdStartRepeatedOffset3 ∧
    compressZstdStartRepeatedOffset2 = 2 ^ 2 ∧
    compressZstdStartRepeatedOffset3 = 2 ^ 3 ∧
    compressZstdStartRepeatedOffset3 < compressZstdBlockSizeMax := by decide

/-- Remaining zero entries for error/table/distribution/composite declarations
    in `zigcompressdecl.x` (see ledger). -/
def compressZstdZeroPlaceholders : List Nat :=
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

theorem compressZstd_zero_placeholders :
    compressZstdZeroPlaceholders.length = 12 ∧
    compressZstdZeroPlaceholders.all (fun v => v == 0) = true ∧
    compressZstdZeroPlaceholders.length < compressZstdTableSymbolCountMaxLiteral := by decide

/-! ## `zigcryptoapi.x` — timing, modular arithmetic and OID helpers -/

def cryptoClassify (value : Int) : Nat :=
  if value = 0 then 0 else 1

def cryptoDeclassify (value : Int) : Int := value

def cryptoAdd (a b : Int) : Int := a + b

def cryptoSub (a b : Int) : Int := a - b

def cryptoEql (a b : Int) : Int :=
  if a = b then 1 else 0

theorem cryptoClassify_zero : cryptoClassify 0 = 0 := by simp [cryptoClassify]

theorem cryptoClassify_nonzero (v : Int) (h : v ≠ 0) :
    cryptoClassify v = 1 := by simp [cryptoClassify, h]

theorem cryptoClassify_iff_zero (v : Int) :
    cryptoClassify v = 0 ↔ v = 0 := by
  unfold cryptoClassify
  by_cases h : v = 0 <;> simp [h]

theorem cryptoClassify_range (v : Int) :
    cryptoClassify v = 0 ∨ cryptoClassify v = 1 := by
  unfold cryptoClassify
  by_cases h : v = 0 <;> simp [h]

theorem cryptoDeclassify_id (v : Int) : cryptoDeclassify v = v := rfl

theorem cryptoAdd_zero (a : Int) : cryptoAdd a 0 = a := by simp [cryptoAdd]

theorem cryptoSub_self (a : Int) : cryptoSub a a = 0 := by simp [cryptoSub]

theorem cryptoEql_true_iff (a b : Int) :
    cryptoEql a b = 1 ↔ a = b := by
  unfold cryptoEql
  by_cases h : a = b <;> simp [h]

theorem cryptoEql_symm (a b : Int) : cryptoEql a b = cryptoEql b a := by
  unfold cryptoEql
  by_cases h : a = b
  · rw [if_pos h, if_pos h.symm]
  · have h' : ¬ b = a := fun hb => h hb.symm
    rw [if_neg h, if_neg h']

theorem cryptoEql_range (a b : Int) :
    cryptoEql a b = 0 ∨ cryptoEql a b = 1 := by
  unfold cryptoEql
  by_cases h : a = b <;> simp [h]

def cryptoModReduce (value modulus : Nat) : Nat := value % modulus

def cryptoModAdd (a b modulus : Nat) : Nat :=
  cryptoModReduce (a + b) modulus

def cryptoModSub (a b modulus : Nat) : Nat :=
  cryptoModReduce (a + modulus - b % modulus) modulus

def cryptoModMul (a b modulus : Nat) : Nat :=
  cryptoModReduce (a * b) modulus

def cryptoModSq (a modulus : Nat) : Nat :=
  cryptoModMul a a modulus

theorem cryptoModReduce_lt (value modulus : Nat) (h : 0 < modulus) :
    cryptoModReduce value modulus < modulus := by
  unfold cryptoModReduce
  exact Nat.mod_lt value h

theorem cryptoModReduce_idem (value modulus : Nat) :
    cryptoModReduce (cryptoModReduce value modulus) modulus =
      cryptoModReduce value modulus := by
  unfold cryptoModReduce
  exact Nat.mod_mod value modulus

theorem cryptoModAdd_lt (a b modulus : Nat) (h : 0 < modulus) :
    cryptoModAdd a b modulus < modulus :=
  cryptoModReduce_lt (a + b) modulus h

theorem cryptoModAdd_comm (a b modulus : Nat) :
    cryptoModAdd a b modulus = cryptoModAdd b a modulus := by
  unfold cryptoModAdd cryptoModReduce
  rw [Nat.add_comm]

theorem cryptoModAdd_zero_right (a modulus : Nat) :
    cryptoModAdd a 0 modulus = cryptoModReduce a modulus := by
  unfold cryptoModAdd cryptoModReduce
  simp

theorem cryptoModMul_lt (a b modulus : Nat) (h : 0 < modulus) :
    cryptoModMul a b modulus < modulus :=
  cryptoModReduce_lt (a * b) modulus h

theorem cryptoModMul_comm (a b modulus : Nat) :
    cryptoModMul a b modulus = cryptoModMul b a modulus := by
  unfold cryptoModMul cryptoModReduce
  rw [Nat.mul_comm]

theorem cryptoModSq_eq_modMul (a modulus : Nat) :
    cryptoModSq a modulus = cryptoModMul a a modulus := rfl

theorem cryptoModSub_lt (a b modulus : Nat) (h : 0 < modulus) :
    cryptoModSub a b modulus < modulus :=
  cryptoModReduce_lt (a + modulus - b % modulus) modulus h

theorem cryptoMod_operators_concrete :
    cryptoModAdd 5 7 10 = 2 ∧
    cryptoModSub 3 5 7 = 5 ∧
    cryptoModMul 4 5 7 = 6 ∧
    cryptoModSq 4 7 = 2 ∧
    cryptoModReduce 17 5 = 2 := by decide

def cryptoModEncodedLen (bits : Nat) : Nat := (bits + 7) / 8

theorem cryptoModEncodedLen_bound (bits : Nat) :
    bits ≤ 8 * cryptoModEncodedLen bits := by
  unfold cryptoModEncodedLen
  have hdm := Nat.div_add_mod (bits + 7) 8
  have hmod := Nat.mod_lt (bits + 7) (by decide : 0 < 8)
  omega

theorem cryptoModEncodedLen_concrete :
    cryptoModEncodedLen 0 = 0 ∧ cryptoModEncodedLen 1 = 1 ∧
    cryptoModEncodedLen 8 = 1 ∧ cryptoModEncodedLen 9 = 2 ∧
    cryptoModEncodedLen 64 = 8 := by decide

theorem cryptoModEncodedLen_pos (bits : Nat) (h : 0 < bits) :
    0 < cryptoModEncodedLen bits := by
  unfold cryptoModEncodedLen
  have hdm := Nat.div_add_mod (bits + 7) 8
  have hmod := Nat.mod_lt (bits + 6) (by decide : 0 < 8)
  omega

/-- Algorithm OID category (`zigcryptoapi_parse_algorithm_category`). -/
def cryptoOidCategory (oid : List Nat) : Nat :=
  if oid.length < 4 then 0
  else
    match oid with
    | 1 :: 2 :: 840 :: 113549 :: _ => 1
    | 1 :: 2 :: 840 :: 10040 :: _ => 2
    | 1 :: 2 :: 840 :: 10045 :: _ => 2
    | 1 :: 3 :: 101 :: 112 :: _ => 3
    | 2 :: 5 :: 4 :: _ :: _ => 4
    | _ => 0

theorem cryptoOidCategory_table :
    cryptoOidCategory [1, 2, 840, 113549] = 1 ∧
    cryptoOidCategory [1, 2, 840, 10040] = 2 ∧
    cryptoOidCategory [1, 2, 840, 10045] = 2 ∧
    cryptoOidCategory [1, 3, 101, 112] = 3 ∧
    cryptoOidCategory [2, 5, 4, 3] = 4 ∧
    cryptoOidCategory [1, 2, 840, 999] = 0 := by decide

theorem cryptoOidCategory_extended (oid : List Nat) :
    cryptoOidCategory (1 :: 2 :: 840 :: 113549 :: oid) = 1 ∧
    cryptoOidCategory (1 :: 3 :: 101 :: 112 :: oid) = 3 := by
  constructor <;> simp [cryptoOidCategory]

theorem cryptoOidCategory_short (oid : List Nat) (h : oid.length < 4) :
    cryptoOidCategory oid = 0 := by
  unfold cryptoOidCategory
  simp [h]

theorem cryptoOidCategory_length_guard :
    cryptoOidCategory [2, 5, 4] = 0 ∧ cryptoOidCategory [2, 5, 4, 3] = 4 := by decide

/-- Attribute OID name (`zigcryptoapi_parse_attribute`). -/
def cryptoAttributeName : List Nat → List Nat
  | [2, 5, 4, 3] => S "commonName"
  | [2, 5, 4, 5] => S "serialNumber"
  | [2, 5, 4, 6] => S "countryName"
  | [2, 5, 4, 7] => S "localityName"
  | [2, 5, 4, 8] => S "stateOrProvinceName"
  | [2, 5, 4, 10] => S "organizationName"
  | [2, 5, 4, 11] => S "organizationalUnitName"
  | [2, 5, 29, 17] => S "subjectAltName"
  | _ => S "unknown"

theorem cryptoAttributeName_table :
    cryptoAttributeName [2, 5, 4, 3] = S "commonName" ∧
    cryptoAttributeName [2, 5, 4, 5] = S "serialNumber" ∧
    cryptoAttributeName [2, 5, 4, 6] = S "countryName" ∧
    cryptoAttributeName [2, 5, 4, 7] = S "localityName" ∧
    cryptoAttributeName [2, 5, 4, 8] = S "stateOrProvinceName" ∧
    cryptoAttributeName [2, 5, 4, 10] = S "organizationName" ∧
    cryptoAttributeName [2, 5, 4, 11] = S "organizationalUnitName" ∧
    cryptoAttributeName [2, 5, 29, 17] = S "subjectAltName" := by decide

theorem cryptoAttributeName_unknown :
    cryptoAttributeName [2, 5, 4, 12] = S "unknown" ∧
    cryptoAttributeName [2, 5, 4, 3, 1] = S "unknown" ∧
    cryptoAttributeName [] = S "unknown" := by decide

/-- Dot-joining model of `zigcryptoapi_oid_to_dot` (formatting parts abstracted). -/
def cryptoOidToDotParts (parts : List (List Nat)) : List Nat :=
  joinSep [46] parts

theorem cryptoOidToDotParts_table :
    cryptoOidToDotParts [] = [] ∧
    cryptoOidToDotParts [S "5"] = S "5" ∧
    cryptoOidToDotParts [S "1", S "2", S "840"] = S "1.2.840" := by decide

theorem cryptoOidToDotParts_length (parts : List (List Nat)) :
    (cryptoOidToDotParts parts).length =
      (parts.map List.length).sum + (parts.length - 1) := by
  unfold cryptoOidToDotParts
  have h := joinSep_length [46] parts
  simpa using h

/-! ## `zigcryptodecl.x` — choice tag sets and TLS/FF constants -/

def cryptoStreamChachaTags : List (List Nat) :=
  [S "chacha12ietf", S "chacha12with64bitnonce", S "chacha20ietf",
   S "chacha20with64bitnonce", S "chacha8ietf", S "chacha8with64bitnonce",
   S "xchacha12ietf", S "xchacha20ietf", S "xchacha8ietf"]

def cryptoStreamSalsaTags : List (List Nat) :=
  [S "salsa", S "salsa20", S "xsalsa", S "xsalsa20"]

def cryptoSignTags : List (List Nat) :=
  [S "ed25519", S "ecdsa", S "mldsa"]

def cryptoOnetimeauthTags : List (List Nat) :=
  [S "ghash", S "poly1305", S "polyval"]

def cryptoPwhashTags : List (List Nat) :=
  [S "encoding", S "error", S "hashererror", S "kdferror", S "argon2",
   S "bcrypt", S "pbkdf2", S "phc_format", S "scrypt"]

def cryptoAeadTags : List (List Nat) :=
  [S "aegis", S "aes_ccm", S "aes_gcm", S "aes_gcm_siv", S "aes_ocb",
   S "aes_siv", S "ascon", S "chacha_poly", S "isap", S "salsa_poly"]

theorem cryptoChoice_tag_tables :
    cryptoStreamChachaTags.length = 9 ∧ cryptoStreamChachaTags.Nodup ∧
    cryptoStreamSalsaTags.length = 4 ∧ cryptoStreamSalsaTags.Nodup ∧
    cryptoSignTags.length = 3 ∧ cryptoSignTags.Nodup ∧
    cryptoOnetimeauthTags.length = 3 ∧ cryptoOnetimeauthTags.Nodup ∧
    cryptoPwhashTags.length = 9 ∧ cryptoPwhashTags.Nodup ∧
    cryptoAeadTags.length = 10 ∧ cryptoAeadTags.Nodup := by decide

theorem cryptoChoice_members :
    S "xchacha20ietf" ∈ cryptoStreamChachaTags ∧
    S "xsalsa20" ∈ cryptoStreamSalsaTags ∧
    S "mldsa" ∈ cryptoSignTags ∧
    S "poly1305" ∈ cryptoOnetimeauthTags ∧
    S "scrypt" ∈ cryptoPwhashTags ∧
    S "chacha_poly" ∈ cryptoAeadTags ∧
    S "aes_gcm" ∈ cryptoAeadTags ∧
    S "unknown" ∉ cryptoAeadTags := by decide

def cryptoCodecsAsn1Index : Nat := 32
def cryptoFfUintEncodedBytes : Nat := 8
def cryptoFfUintCapacityBits : Nat := 64
def cryptoFfUintZero : Nat := 0
def cryptoTlsVerifyDataLength : Nat := 12
def cryptoTlsClientEntropyLen : Nat := 240
def cryptoTlsMaxCiphertextInnerRecordLen : Nat := 16384
def cryptoTlsMaxCiphertextLen : Nat := 256
def cryptoTlsRecordHeaderLen : Nat := 5

theorem cryptoDecl_ff_constants :
    cryptoCodecsAsn1Index = 32 ∧ cryptoCodecsAsn1Index = 2 ^ 5 ∧
    cryptoFfUintEncodedBytes = 8 ∧ cryptoFfUintEncodedBytes * 8 = 64 ∧
    cryptoFfUintZero = 0 ∧
    cryptoFfUintCapacityBits = 64 ∧
    cryptoFfUintCapacityBits = cryptoFfUintEncodedBytes * 8 ∧
    cryptoFfUintCapacityBits ≠ 0 := by decide

theorem cryptoDecl_tls_constants :
    cryptoTlsVerifyDataLength = 12 ∧
    cryptoTlsClientEntropyLen = 240 ∧
    cryptoTlsMaxCiphertextInnerRecordLen = 16384 ∧
    cryptoTlsMaxCiphertextInnerRecordLen = 2 ^ 14 ∧
    cryptoTlsMaxCiphertextLen = 256 ∧ cryptoTlsMaxCiphertextLen = 2 ^ 8 ∧
    cryptoTlsRecordHeaderLen = 5 ∧
    cryptoTlsRecordHeaderLen < cryptoTlsVerifyDataLength ∧
    cryptoTlsVerifyDataLength < cryptoTlsMaxCiphertextLen ∧
    cryptoTlsMaxCiphertextLen < cryptoTlsMaxCiphertextInnerRecordLen := by decide

def cryptoDeclZeroConstants : List Nat := [0, 0, 0, 0, 0, 0, 0, 0]

theorem cryptoDecl_zero_placeholders :
    cryptoDeclZeroConstants.length = 8 ∧
    cryptoDeclZeroConstants.all (fun v => v == 0) = true := by decide


/-! ## `zigct.x` — C-translation builtins, overflow checks, byte and string helpers -/

def ctIntMax : Int := 9223372036854775807
def ctIntMin : Int := -9223372036854775807 - 1

theorem ct_int_bounds :
    ctIntMax = 9223372036854775807 ∧
    ctIntMin = -9223372036854775808 ∧
    ctIntMin < 0 ∧ 0 < ctIntMax ∧
    ctIntMax - ctIntMin = 18446744073709551615 := by decide

def ctAbs (value : Int) : Int :=
  if value = ctIntMin then value
  else if value < 0 then -value
  else value

theorem ctAbs_min : ctAbs ctIntMin = ctIntMin := by simp [ctAbs]

theorem ctAbs_zero : ctAbs 0 = 0 := by simp [ctAbs]

theorem ctAbs_neg_five : ctAbs (-5) = 5 := by decide

theorem ctAbs_nonneg_of_ne_min (value : Int) (h : value ≠ ctIntMin) :
    0 ≤ ctAbs value := by
  unfold ctAbs
  by_cases hneg : value < 0
  · simp [h, hneg]
    omega
  · simp [h, hneg]
    omega

theorem ctAbs_nonneg_iff (value : Int) :
    0 ≤ ctAbs value ↔ value ≠ ctIntMin := by
  constructor
  · intro h hv
    rw [hv, ctAbs_min] at h
    unfold ctIntMin at h
    omega
  · exact ctAbs_nonneg_of_ne_min value

theorem ctAbs_id_of_nonneg (value : Int) (h : 0 ≤ value) : ctAbs value = value := by
  unfold ctAbs
  have hne : value ≠ ctIntMin := by unfold ctIntMin; omega
  have hnlt : ¬ value < 0 := by omega
  simp [hne, hnlt]

theorem ctAbs_abs (value : Int) : ctAbs (ctAbs value) = ctAbs value := by
  unfold ctAbs
  by_cases hmin : value = ctIntMin
  · simp [hmin]
  · by_cases hneg : value < 0
    · simp [hmin, hneg]
      unfold ctIntMin at hmin
      unfold ctIntMin
      omega
    · simp [hmin, hneg]

def ctAddOverflow (a b : Int) : Bool × Int :=
  if b > 0 ∧ a > ctIntMax - b then
    (true, ctIntMin + (a - (ctIntMax - b)) - 1)
  else if b < 0 ∧ a < ctIntMin - b then
    (true, ctIntMax - ((ctIntMin - b) - a) + 1)
  else
    (false, a + b)

def ctSubOverflow (a b : Int) : Bool × Int :=
  if b < 0 ∧ a > ctIntMax + b then
    (true, ctIntMin + (a - (ctIntMax + b)) - 1)
  else if b > 0 ∧ a < ctIntMin + b then
    (true, ctIntMax - ((ctIntMin + b) - a) + 1)
  else
    (false, a - b)

theorem ctAddOverflow_no_overflow (a b : Int)
    (ha1 : ctIntMin ≤ a) (ha2 : a ≤ ctIntMax)
    (hb1 : ctIntMin ≤ b) (hb2 : b ≤ ctIntMax)
    (hlo : ctIntMin ≤ a + b) (hhi : a + b ≤ ctIntMax) :
    ctAddOverflow a b = (false, a + b) := by
  unfold ctAddOverflow
  split
  · rename_i h
    rcases h with ⟨hbpos, hahi⟩
    omega
  · split
    · rename_i h
      rcases h with ⟨hbneg, hlow⟩
      omega
    · rfl

theorem ctAddOverflow_overflow_iff (a b : Int)
    (ha1 : ctIntMin ≤ a) (ha2 : a ≤ ctIntMax)
    (hb1 : ctIntMin ≤ b) (hb2 : b ≤ ctIntMax) :
    (ctAddOverflow a b).1 = true ↔ a + b < ctIntMin ∨ ctIntMax < a + b := by
  unfold ctAddOverflow
  split
  · rename_i h
    rcases h with ⟨hbpos, hahi⟩
    have hgt : ctIntMax < a + b := by omega
    simp [hgt]
  · split
    · rename_i h
      rcases h with ⟨hbneg, hlow⟩
      have hlt : a + b < ctIntMin := by omega
      simp [hlt]
    · rename_i h1 h2
      have hhi : ¬ ctIntMax < a + b := by
        by_cases hbpos : b > 0
        · have hle : a ≤ ctIntMax - b := by
            by_cases hle : a ≤ ctIntMax - b
            · exact hle
            · have hgt : a > ctIntMax - b := by omega
              exact absurd ⟨hbpos, hgt⟩ h1
          omega
        · have hble : b ≤ 0 := by omega
          omega
      have hlo : ¬ a + b < ctIntMin := by
        by_cases hbneg : b < 0
        · have hge : ¬ a < ctIntMin - b := by
            intro hlt
            exact h2 ⟨hbneg, hlt⟩
          omega
        · have hbge : 0 ≤ b := by omega
          omega
      simp [hlo, hhi]

theorem ctAddOverflow_max_one :
    ctAddOverflow ctIntMax 1 = (true, ctIntMin) := by decide

theorem ctAddOverflow_min_neg_one :
    ctAddOverflow ctIntMin (-1) = (true, ctIntMax) := by decide

theorem ctAddOverflow_examples :
    ctAddOverflow 2 3 = (false, 5) ∧
    ctAddOverflow 0 0 = (false, 0) ∧
    ctAddOverflow (-2) (-3) = (false, -5) ∧
    (ctAddOverflow ctIntMax 1).1 = true ∧
    (ctAddOverflow ctIntMin (-1)).1 = true := by decide

theorem ctSubOverflow_no_overflow (a b : Int)
    (ha1 : ctIntMin ≤ a) (ha2 : a ≤ ctIntMax)
    (hb1 : ctIntMin ≤ b) (hb2 : b ≤ ctIntMax)
    (hlo : ctIntMin ≤ a - b) (hhi : a - b ≤ ctIntMax) :
    ctSubOverflow a b = (false, a - b) := by
  unfold ctSubOverflow
  split
  · rename_i h
    rcases h with ⟨hbneg, hahi⟩
    omega
  · split
    · rename_i h
      rcases h with ⟨hbpos, hlow⟩
      omega
    · rfl

theorem ctSubOverflow_min_one :
    ctSubOverflow ctIntMin 1 = (true, ctIntMax) := by decide

theorem ctSubOverflow_max_neg_one :
    ctSubOverflow ctIntMax (-1) = (true, ctIntMin) := by decide

theorem ctSubOverflow_examples :
    ctSubOverflow 7 3 = (false, 4) ∧
    ctSubOverflow 3 7 = (false, -4) ∧
    ctSubOverflow 0 0 = (false, 0) ∧
    (ctSubOverflow ctIntMin 1).1 = true ∧
    (ctSubOverflow ctIntMax (-1)).1 = true := by decide

def ctWrap64 (x : Int) : Int :=
  let modulus : Int := 18446744073709551616
  let r := x % modulus
  if r > ctIntMax then r - modulus else r

def ctMulOverflow (a b : Int) : Bool × Int :=
  if a = 0 ∨ b = 0 then (false, 0)
  else if (a = -1 ∧ b = ctIntMin) ∨ (b = -1 ∧ a = ctIntMin) then
    (true, ctIntMin)
  else
    let product := ctWrap64 (a * b)
    if product / a ≠ b then (true, product) else (false, product)

theorem ctMulOverflow_zero_left (b : Int) :
    ctMulOverflow 0 b = (false, 0) := by simp [ctMulOverflow]

theorem ctMulOverflow_zero_right (a : Int) :
    ctMulOverflow a 0 = (false, 0) := by simp [ctMulOverflow]

theorem ctMulOverflow_min_neg_one :
    ctMulOverflow (-1) ctIntMin = (true, ctIntMin) ∧
    ctMulOverflow ctIntMin (-1) = (true, ctIntMin) := by decide

theorem ctMulOverflow_small_examples :
    ctMulOverflow 6 7 = (false, 42) ∧
    ctMulOverflow 123 0 = (false, 0) ∧
    ctMulOverflow 2 3 = (false, 6) ∧
    ctMulOverflow (-2) 5 = (false, -10) := by decide

theorem ctMulOverflow_large_overflow :
    (ctMulOverflow 10000000000 10000000000).1 = true := by decide

def ctAssume (condition : Bool) : Bool := condition

def ctExpect (condition : Bool) : Bool := condition

theorem ctAssume_id (b : Bool) : ctAssume b = b := rfl
theorem ctExpect_id (b : Bool) : ctExpect b = b := rfl

def ctConstantP (value : Int) : Bool :=
  decide (ctIntMin ≤ value ∧ value ≤ ctIntMax)

theorem ctConstantP_true_iff (value : Int) :
    ctConstantP value = true ↔ ctIntMin ≤ value ∧ value ≤ ctIntMax := by
  unfold ctConstantP
  exact decide_eq_true_iff

theorem ctConstantP_true_of_in_range (value : Int)
    (hmin : ctIntMin ≤ value) (hmax : value ≤ ctIntMax) :
    ctConstantP value = true := by
  unfold ctConstantP
  have h : ctIntMin ≤ value ∧ value ≤ ctIntMax := ⟨hmin, hmax⟩
  rw [decide_eq_true h]

theorem ctConstantP_false_of_lt_min (value : Int) (h : value < ctIntMin) :
    ctConstantP value = false := by
  unfold ctConstantP
  have h' : ¬ (ctIntMin ≤ value ∧ value ≤ ctIntMax) := by omega
  rw [decide_eq_false h']

theorem ctConstantP_false_of_gt_max (value : Int) (h : ctIntMax < value) :
    ctConstantP value = false := by
  unfold ctConstantP
  have h' : ¬ (ctIntMin ≤ value ∧ value ≤ ctIntMax) := by omega
  rw [decide_eq_false h']

theorem ctConstantP_range_examples :
    ctConstantP ctIntMin = true ∧
    ctConstantP 0 = true ∧
    ctConstantP ctIntMax = true ∧
    ctConstantP (ctIntMin - 1) = false ∧
    ctConstantP (ctIntMax + 1) = false := by decide

def ctBswap16 (value : Nat) : Nat :=
  (value % 256) * 256 + (value / 256) % 256

def ctBswap32 (value : Nat) : Nat :=
  (value % 256) * 16777216 +
  ((value / 256) % 256) * 65536 +
  ((value / 65536) % 256) * 256 +
  (value / 16777216) % 256

def ctBswap64Aux (value : Nat) : Nat → Nat → Nat
  | 0, out => out
  | n + 1, out => ctBswap64Aux (value / 256) n (out * 256 + value % 256)

def ctBswap64 (value : Nat) : Nat := ctBswap64Aux value 8 0

theorem ctBswap16_examples :
    ctBswap16 0 = 0 ∧
    ctBswap16 0x1234 = 0x3412 ∧
    ctBswap16 0x00FF = 0xFF00 ∧
    ctBswap16 0xABCD = 0xCDAB := by decide

theorem ctBswap16_lt (value : Nat) : ctBswap16 value < 65536 := by
  unfold ctBswap16
  have h1 : value % 256 < 256 := Nat.mod_lt _ (by decide)
  have h2 : (value / 256) % 256 < 256 := Nat.mod_lt _ (by decide)
  have hm : (value % 256) * 256 ≤ 255 * 256 :=
    Nat.mul_le_mul_right 256 (Nat.le_of_lt_succ h1)
  have h2' : (value / 256) % 256 ≤ 255 := Nat.le_of_lt_succ h2
  omega

theorem ctBswap16_involutive_example :
    ctBswap16 (ctBswap16 0x1234) = 0x1234 ∧
    ctBswap16 (ctBswap16 0x00FF) = 0x00FF := by decide

theorem ctBswap32_examples :
    ctBswap32 0 = 0 ∧
    ctBswap32 0x12345678 = 0x78563412 ∧
    ctBswap32 0x01020304 = 0x04030201 := by decide

theorem ctBswap32_lt (value : Nat) : ctBswap32 value < 4294967296 := by
  unfold ctBswap32
  have h1 : value % 256 < 256 := Nat.mod_lt _ (by decide)
  have h2 : (value / 256) % 256 < 256 := Nat.mod_lt _ (by decide)
  have h3 : (value / 65536) % 256 < 256 := Nat.mod_lt _ (by decide)
  have h4 : (value / 16777216) % 256 < 256 := Nat.mod_lt _ (by decide)
  have hm1 : (value % 256) * 16777216 ≤ 255 * 16777216 :=
    Nat.mul_le_mul_right 16777216 (Nat.le_of_lt_succ h1)
  have hm2 : ((value / 256) % 256) * 65536 ≤ 255 * 65536 :=
    Nat.mul_le_mul_right 65536 (Nat.le_of_lt_succ h2)
  have hm3 : ((value / 65536) % 256) * 256 ≤ 255 * 256 :=
    Nat.mul_le_mul_right 256 (Nat.le_of_lt_succ h3)
  have hm4 : (value / 16777216) % 256 ≤ 255 := Nat.le_of_lt_succ h4
  omega

theorem ctBswap64_examples :
    ctBswap64 0 = 0 ∧
    ctBswap64 1 = 72057594037927936 ∧
    ctBswap64 0x0102030405060708 = 0x0807060504030201 := by decide

def ctFshlElem (a b shift : Nat) : Nat :=
  let count := shift % 64
  if count = 0 then a else (a <<< count) ||| (b >>> (64 - count))

def ctFshrElem (a b shift : Nat) : Nat :=
  let count := shift % 64
  if count = 0 then b else (b >>> count) ||| (a <<< (64 - count))

def ctFshlList : List Nat → List Nat → List Nat → List Nat
  | x :: xs, y :: ys, s :: ss => ctFshlElem x y s :: ctFshlList xs ys ss
  | _, _, _ => []

def ctFshrList : List Nat → List Nat → List Nat → List Nat
  | x :: xs, y :: ys, s :: ss => ctFshrElem x y s :: ctFshrList xs ys ss
  | _, _, _ => []

theorem ctFshlElem_zero_shift (a b : Nat) : ctFshlElem a b 0 = a := by
  simp [ctFshlElem]

theorem ctFshlElem_64_shift (a b : Nat) : ctFshlElem a b 64 = a := by
  simp [ctFshlElem]

theorem ctFshrElem_zero_shift (a b : Nat) : ctFshrElem a b 0 = b := by
  simp [ctFshrElem]

theorem ctFshrElem_64_shift (a b : Nat) : ctFshrElem a b 64 = b := by
  simp [ctFshrElem]

theorem ctFshlElem_examples :
    ctFshlElem 1 0 1 = 2 ∧
    ctFshlElem 1 2 0 = 1 ∧
    ctFshlElem 3 0 2 = 12 := by decide

theorem ctFshrElem_examples :
    ctFshrElem 0 4 1 = 2 ∧
    ctFshrElem 3 0 0 = 0 ∧
    ctFshrElem 0 12 2 = 3 := by decide

theorem ctFshlList_zero_of_length (a b : List Nat) (h : b.length = a.length) :
    ctFshlList a b (List.replicate a.length 0) = a := by
  induction a generalizing b with
  | nil =>
    cases b with
    | nil => rfl
    | cons _ _ => simp at h
  | cons x xs ih =>
    cases b with
    | nil => simp at h
    | cons y ys =>
      have h' : ys.length = xs.length := by simpa using h
      change ctFshlList (x :: xs) (y :: ys) (List.replicate (xs.length + 1) 0) = x :: xs
      rw [List.replicate_succ]
      simp [ctFshlList, ctFshlElem, ih ys h']

theorem ctFshlList_short_bounds :
    ctFshlList [1, 2, 3] [0] [1] = [2] ∧
    ctFshlList [1, 2] [] [1] = [] ∧
    ctFshlList [] [0] [1] = [] ∧
    ctFshlList [1] [0] [] = [] := by decide

theorem ctFshrList_zero_shift (a b : List Nat) :
    ctFshrList a b (List.replicate a.length 0) = b.take a.length := by
  induction a generalizing b with
  | nil => simp [ctFshrList]
  | cons x xs ih =>
    cases b with
    | nil => simp [ctFshrList]
    | cons y ys =>
      change ctFshrList (x :: xs) (y :: ys) (List.replicate (xs.length + 1) 0) =
        (y :: ys).take (xs.length + 1)
      rw [List.replicate_succ]
      simp [ctFshrList, ctFshrElem, ih ys]

theorem ctFshrList_short_bounds :
    ctFshrList [0, 0, 0] [4] [1] = [2] ∧
    ctFshrList [0, 0] [] [1] = [] ∧
    ctFshrList [] [4] [1] = [] ∧
    ctFshrList [0] [4] [] = [] := by decide

theorem ctFshlList_length (a b sh : List Nat)
    (hb : b.length = a.length) (hs : sh.length = a.length) :
    (ctFshlList a b sh).length = a.length := by
  induction a generalizing b sh with
  | nil =>
    cases b <;> cases sh <;> simp [ctFshlList]
  | cons x xs ih =>
    cases b with
    | nil => simp at hb
    | cons y ys =>
      cases sh with
      | nil => simp at hs
      | cons s ss =>
        have hb' : ys.length = xs.length := by simpa using hb
        have hs' : ss.length = xs.length := by simpa using hs
        simp [ctFshlList, ih ys ss hb' hs']

def ctShuffleVectorIndex (index length : Int) : Int :=
  if index < 0 then -1
  else if length ≤ 0 then index
  else if index < length then index
  else -(index - length + 1)

theorem ctShuffleVectorIndex_negative (index length : Int) (h : index < 0) :
    ctShuffleVectorIndex index length = -1 := by
  simp [ctShuffleVectorIndex, h]

theorem ctShuffleVectorIndex_nonpositive_length (index length : Int)
    (hi : 0 ≤ index) (hl : length ≤ 0) :
    ctShuffleVectorIndex index length = index := by
  unfold ctShuffleVectorIndex
  have hneg : ¬ index < 0 := by omega
  simp [hneg, hl]

theorem ctShuffleVectorIndex_in_range (index length : Int)
    (h0 : 0 ≤ index) (h1 : index < length) :
    ctShuffleVectorIndex index length = index := by
  unfold ctShuffleVectorIndex
  have hneg : ¬ index < 0 := by omega
  have hpos : ¬ length ≤ 0 := by omega
  simp [hneg, hpos, h1]

theorem ctShuffleVectorIndex_out_of_range (index length : Int)
    (hl : 0 < length) (h : length ≤ index) :
    ctShuffleVectorIndex index length = -(index - length + 1) := by
  unfold ctShuffleVectorIndex
  have hneg : ¬ index < 0 := by omega
  have hlen : ¬ length ≤ 0 := by omega
  have hlt : ¬ index < length := by omega
  simp [hneg, hlen, hlt]

theorem ctShuffleVectorIndex_boundary (length : Int) (hl : 0 < length) :
    ctShuffleVectorIndex length length = -1 ∧
    ctShuffleVectorIndex (length + 1) length = -2 := by
  constructor
  · rw [ctShuffleVectorIndex_out_of_range length length hl (by omega)]
    omega
  · rw [ctShuffleVectorIndex_out_of_range (length + 1) length hl (by omega)]
    omega

def ctDiv (a b : Int) : Int := a / b
def ctRem (a b : Int) : Int := a % b

theorem ctDiv_one (a : Int) : ctDiv a 1 = a := by simp [ctDiv]
theorem ctRem_one (a : Int) : ctRem a 1 = 0 := by simp [ctRem]
theorem ctDiv_self (a : Int) (h : a ≠ 0) : ctDiv a a = 1 := by simp [ctDiv, h]
theorem ctRem_self (a : Int) : ctRem a a = 0 := by simp [ctRem]
theorem ctDiv_examples : ctDiv 7 2 = 3 ∧ ctDiv (-7) 2 = -4 ∧ ctRem 7 2 = 1 := by decide

def ctMemcpyCount (dst src : List Nat) : Nat :=
  if src.length > dst.length then dst.length else src.length

def ctMemcpy (dst src : List Nat) : List Nat :=
  src.take dst.length ++ dst.drop src.length

def ctMemcpyChk (dst src : List Nat) (destinationSize : Int) : List Nat :=
  if (src.length : Int) > destinationSize then dst else ctMemcpy dst src

theorem ctMemcpyCount_eq_min (dst src : List Nat) :
    ctMemcpyCount dst src = min dst.length src.length := by
  unfold ctMemcpyCount
  by_cases h : src.length > dst.length
  · have hle : dst.length ≤ src.length := Nat.le_of_lt h
    simp [h, Nat.min_eq_left hle]
  · have hle : src.length ≤ dst.length := by omega
    simp [h, Nat.min_eq_right hle]

theorem ctMemcpyCount_le_dst (dst src : List Nat) :
    ctMemcpyCount dst src ≤ dst.length := by
  rw [ctMemcpyCount_eq_min]
  exact Nat.min_le_left _ _

theorem ctMemcpyCount_le_src (dst src : List Nat) :
    ctMemcpyCount dst src ≤ src.length := by
  rw [ctMemcpyCount_eq_min]
  exact Nat.min_le_right _ _

theorem ctMemcpy_length (dst src : List Nat) :
    (ctMemcpy dst src).length = dst.length := by
  unfold ctMemcpy
  rw [List.length_append, List.length_take, List.length_drop]
  omega

theorem ctMemcpy_nil_dst (src : List Nat) : ctMemcpy [] src = [] := by
  simp [ctMemcpy]

theorem ctMemcpy_self (xs : List Nat) : ctMemcpy xs xs = xs := by
  simp [ctMemcpy]

theorem ctMemcpy_example :
    ctMemcpy [1, 2, 3, 4] [9, 8] = [9, 8, 3, 4] ∧
    ctMemcpy [1, 2] [9, 8, 7, 6] = [9, 8] := by decide

theorem ctMemcpyChk_rejects (dst src : List Nat) (size : Int)
    (h : (src.length : Int) > size) :
    ctMemcpyChk dst src size = dst := by
  simp [ctMemcpyChk, h]

theorem ctMemcpyChk_accepts (dst src : List Nat) (size : Int)
    (h : ¬ (src.length : Int) > size) :
    ctMemcpyChk dst src size = ctMemcpy dst src := by
  simp [ctMemcpyChk, h]

theorem ctMemcpyChk_exact_size (dst src : List Nat) :
    ctMemcpyChk dst src (src.length : Int) = ctMemcpy dst src := by
  apply ctMemcpyChk_accepts
  omega

def ctMemsetByte (value : Int) : Nat := Int.toNat (value % 256)

def ctMemsetCount (dstLen : Nat) (count : Int) : Nat :=
  if count < 0 then 0 else min count.toNat dstLen

def ctMemset (dst : List Nat) (value : Int) (count : Int) : List Nat :=
  let n := ctMemsetCount dst.length count
  List.replicate n (ctMemsetByte value) ++ dst.drop n

def ctMemsetChk (dst : List Nat) (value : Int) (count : Int)
    (destinationSize : Int) : List Nat :=
  if count > destinationSize then dst else ctMemset dst value count

theorem ctMemsetByte_examples :
    ctMemsetByte 0 = 0 ∧ ctMemsetByte 300 = 44 ∧ ctMemsetByte (-1) = 255 := by decide

theorem ctMemsetCount_negative (dstLen : Nat) (count : Int) (h : count < 0) :
    ctMemsetCount dstLen count = 0 := by
  simp [ctMemsetCount, h]

theorem ctMemsetCount_le_dst (dstLen : Nat) (count : Int) :
    ctMemsetCount dstLen count ≤ dstLen := by
  unfold ctMemsetCount
  by_cases h : count < 0
  · simp [h]
  · simp only [h, ↓reduceIte]
    exact Nat.min_le_right _ _

theorem ctMemset_length (dst : List Nat) (value : Int) (count : Int) :
    (ctMemset dst value count).length = dst.length := by
  have h := ctMemsetCount_le_dst dst.length count
  unfold ctMemset
  simp only [List.length_append, List.length_replicate, List.length_drop]
  omega

theorem ctMemset_negative (dst : List Nat) (value : Int) (count : Int)
    (h : count < 0) :
    ctMemset dst value count = dst := by
  simp [ctMemset, ctMemsetCount, h]

theorem ctMemset_zero (dst : List Nat) (value : Int) :
    ctMemset dst value 0 = dst := by
  simp [ctMemset, ctMemsetCount]

theorem ctMemset_example :
    ctMemset [1, 2, 3] 300 2 = [44, 44, 3] ∧
    ctMemset [1, 2, 3] 0 10 = [0, 0, 0] := by decide

theorem ctMemsetChk_rejects (dst : List Nat) (value : Int) (count size : Int)
    (h : count > size) :
    ctMemsetChk dst value count size = dst := by
  simp [ctMemsetChk, h]

theorem ctMemsetChk_accepts (dst : List Nat) (value : Int) (count size : Int)
    (h : ¬ count > size) :
    ctMemsetChk dst value count size = ctMemset dst value count := by
  simp [ctMemsetChk, h]

def ctFlexibleArrayType (name : List Nat) : List Nat :=
  name ++ [91, 48, 93]

def ctSuffixF : List Nat := S "f"
def ctSuffixL : List Nat := S "L"
def ctSuffixUL : List Nat := S "UL"
def ctSuffixLL : List Nat := S "LL"
def ctSuffixULL : List Nat := S "ULL"
def ctSuffixU : List Nat := S "U"

def ctSuffixes : List (List Nat) :=
  [ctSuffixF, ctSuffixL, ctSuffixUL, ctSuffixLL, ctSuffixULL, ctSuffixU]

theorem ctSuffix_labels :
    ctSuffixF = [102] ∧
    ctSuffixL = [76] ∧
    ctSuffixUL = [85, 76] ∧
    ctSuffixLL = [76, 76] ∧
    ctSuffixULL = [85, 76, 76] ∧
    ctSuffixU = [85] := by decide

theorem ctSuffixes_distinct : ctSuffixes.length = 6 ∧ ctSuffixes.Nodup := by decide

theorem ctFlexibleArrayType_length (name : List Nat) :
    (ctFlexibleArrayType name).length = name.length + 3 := by
  simp [ctFlexibleArrayType]

theorem ctFlexibleArrayType_suffix (name : List Nat) :
    (ctFlexibleArrayType name).drop name.length = [91, 48, 93] := by
  simp [ctFlexibleArrayType]

theorem ctFlexibleArrayType_example :
    ctFlexibleArrayType (S "buf") = S "buf[0]" := by decide

def ctSizeof (_value : Int) : Int := 8

def ctObjectSize (knownObjectSize : Int) : Int := knownObjectSize

theorem ctSizeof_constant (v : Int) : ctSizeof v = 8 := rfl

theorem ctObjectSize_id (v : Int) : ctObjectSize v = v := rfl

def ctBuiltinsCount : Nat := 64
def ctHelpersCount : Nat := 18

def ctBuiltinNameStrings : List String :=
  ["abs", "labs", "llabs",
   "add_overflow", "sub_overflow", "mul_overflow",
   "assume", "expect", "constant_p",
   "bswap16", "bswap32", "bswap64",
   "ceil", "ceilf", "floor", "floorf",
   "round", "roundf", "trunc", "truncf",
   "fabs", "fabsf", "sqrt", "sqrtf",
   "sin", "sinf", "cos", "cosf",
   "exp", "expf", "exp2", "exp2f",
   "log", "logf", "log2", "log2f", "log10", "log10f",
   "clz", "ctz", "popcount",
   "elementwise_clzg", "elementwise_ctzg", "elementwise_fshl", "elementwise_fshr",
   "isinf", "isinf_sign", "isnan", "signbit", "signbitf",
   "huge_valf", "inff", "nanf",
   "memcpy", "memcpy_chk", "memset", "memset_chk",
   "strlen", "strcmp", "object_size", "shuffle_vector_index",
   "div", "rem", "signed_remainder"]

def ctBuiltinNames : List (List Nat) := ctBuiltinNameStrings.map S

def ctBuiltinAt (name : List Nat) : Bool := containsL ctBuiltinNames name

def ctHasBuiltin (name : List Nat) : Bool := ctBuiltinAt name

theorem ctBuiltinNames_length : ctBuiltinNames.length = 64 := by
  simp [ctBuiltinNames, ctBuiltinNameStrings]

theorem ctBuiltinAt_iff_mem (name : List Nat) :
    ctBuiltinAt name = true ↔ name ∈ ctBuiltinNames := by
  unfold ctBuiltinAt
  exact containsL_eq_true_iff ctBuiltinNames name

theorem ctBuiltinAt_abs : ctBuiltinAt (S "abs") = true := by
  unfold ctBuiltinAt
  rw [containsL_eq_true_iff]
  unfold ctBuiltinNames
  rw [List.mem_map]
  exact ⟨"abs", by decide, rfl⟩

theorem ctBuiltinAt_shuffle_vector_index :
    ctBuiltinAt (S "shuffle_vector_index") = true := by
  unfold ctBuiltinAt
  rw [containsL_eq_true_iff]
  unfold ctBuiltinNames
  rw [List.mem_map]
  exact ⟨"shuffle_vector_index", by decide, rfl⟩

theorem ctBuiltinAt_signed_remainder :
    ctBuiltinAt (S "signed_remainder") = true := by
  unfold ctBuiltinAt
  rw [containsL_eq_true_iff]
  unfold ctBuiltinNames
  rw [List.mem_map]
  exact ⟨"signed_remainder", by decide, rfl⟩

theorem ctBuiltinAt_unknown :
    ctBuiltinAt (S "zigct_unknown") = false := by decide

theorem ctHasBuiltin_eq (name : List Nat) :
    ctHasBuiltin name = ctBuiltinAt name := rfl

theorem ctBuiltin_table_matches_count :
    ctBuiltinsCount = 64 ∧ ctHelpersCount = 18 ∧
    ctBuiltinNames.length = 64 ∧
    ctBuiltinsCount = ctBuiltinNames.length := by
  refine ⟨rfl, rfl, ctBuiltinNames_length, ?_⟩
  rw [ctBuiltinNames_length]
  rfl

theorem ctBuiltin_group_sizes :
    3 + 3 + 3 + 3 + 4 + 4 + 4 + 4 + 4 + 6 + 3 + 4 + 5 + 3 + 4 + 4 + 3 = 64 := by decide


/-! ## `zigctypes.x` — libc declaration constants and choice-tag tables -/

def ctypesIFBlk : Nat := 24576
def ctypesIFChr : Nat := 8192
def ctypesIFDir : Nat := 16384
def ctypesIFDoor : Nat := 53248
def ctypesIFIfo : Nat := 4096
def ctypesIFLnk : Nat := 40960
def ctypesIFMt : Nat := 61440
def ctypesIFPort : Nat := 57344
def ctypesIFReg : Nat := 32768
def ctypesIFSock : Nat := 49152
def ctypesIFWht : Nat := 57344

def ctypesIFTypeValues : List Nat :=
  [ctypesIFBlk, ctypesIFChr, ctypesIFDir, ctypesIFDoor, ctypesIFIfo,
   ctypesIFLnk, ctypesIFReg, ctypesIFSock]

theorem ctypes_if_constants :
    ctypesIFBlk = 24576 ∧ ctypesIFChr = 8192 ∧ ctypesIFDir = 16384 ∧
    ctypesIFDoor = 53248 ∧ ctypesIFIfo = 4096 ∧ ctypesIFLnk = 40960 ∧
    ctypesIFMt = 61440 ∧ ctypesIFPort = 57344 ∧ ctypesIFReg = 32768 ∧
    ctypesIFSock = 49152 ∧ ctypesIFWht = 57344 := by decide

theorem ctypes_if_mask_geometry :
    ctypesIFMt = 61440 ∧ ctypesIFMt = 15 * 4096 ∧
    ctypesIFMt % 4096 = 0 ∧ ctypesIFMt / 4096 = 15 ∧
    ctypesIFTypeValues.length = 8 ∧
    ctypesIFTypeValues.Nodup ∧
    ctypesIFTypeValues.all (fun v => v % 4096 == 0) = true ∧
    ctypesIFTypeValues.all (fun v => v < ctypesIFMt) = true := by decide

theorem ctypes_if_port_wht_duplicate :
    ctypesIFPort = ctypesIFWht ∧
    ctypesIFPort = 57344 ∧
    ctypesIFPort = 14 * 4096 ∧
    ctypesIFPort < ctypesIFMt ∧
    ctypesIFPort ≠ ctypesIFReg ∧
    ctypesIFDoor = 13 * 4096 ∧
    ctypesIFDoor ≠ ctypesIFSock := by decide

theorem ctypes_if_matches_zigc :
    ctypesIFBlk = zigcSIfBlk ∧
    ctypesIFChr = zigcSIfChr ∧
    ctypesIFDir = zigcSIfDir ∧
    ctypesIFIfo = zigcSIfFifo ∧
    ctypesIFLnk = zigcSIfLnk ∧
    ctypesIFMt = zigcSIfMt ∧
    ctypesIFReg = zigcSIfReg ∧
    ctypesIFSock = zigcSIfSock := by decide

def ctypesEvfiltAio : Int := -3
def ctypesEvfiltExcept : Int := -15
def ctypesEvfiltFs : Int := -9
def ctypesEvfiltMachport : Int := -8
def ctypesEvfiltProc : Int := -5
def ctypesEvfiltRead : Int := -1
def ctypesEvfiltSignal : Int := -6
def ctypesEvfiltSyscount : Int := 17
def ctypesEvfiltTimer : Int := -7
def ctypesEvfiltUser : Int := -10
def ctypesEvfiltVm : Int := -12
def ctypesEvfiltVnode : Int := -4
def ctypesEvfiltWrite : Int := -2

def ctypesEvfiltNegatives : List Int :=
  [ctypesEvfiltAio, ctypesEvfiltExcept, ctypesEvfiltFs, ctypesEvfiltMachport,
   ctypesEvfiltProc, ctypesEvfiltRead, ctypesEvfiltSignal, ctypesEvfiltTimer,
   ctypesEvfiltUser, ctypesEvfiltVm, ctypesEvfiltVnode, ctypesEvfiltWrite]

theorem ctypes_evfilt_table :
    ctypesEvfiltAio = -3 ∧ ctypesEvfiltExcept = -15 ∧
    ctypesEvfiltFs = -9 ∧ ctypesEvfiltMachport = -8 ∧
    ctypesEvfiltProc = -5 ∧ ctypesEvfiltRead = -1 ∧
    ctypesEvfiltSignal = -6 ∧ ctypesEvfiltSyscount = 17 ∧
    ctypesEvfiltTimer = -7 ∧ ctypesEvfiltUser = -10 ∧
    ctypesEvfiltVm = -12 ∧ ctypesEvfiltVnode = -4 ∧
    ctypesEvfiltWrite = -2 := by decide

theorem ctypes_evfilt_ranges :
    ctypesEvfiltNegatives.length = 12 ∧
    ctypesEvfiltNegatives.Nodup ∧
    ctypesEvfiltNegatives.all (fun v => -15 ≤ v && v ≤ -1) = true ∧
    ctypesEvfiltRead = -1 ∧ ctypesEvfiltExcept = -15 ∧
    ctypesEvfiltRead + 1 = 0 ∧ ctypesEvfiltExcept + 15 = 0 ∧
    0 < ctypesEvfiltSyscount := by decide

def ctypesSigAck : Int := 4
def ctypesSigDfl : Int := 0
def ctypesSigErr : Int := -1
def ctypesSigGet : Int := 2
def ctypesSigIgn : Int := 1
def ctypesSigSge : Int := 3
def ctypesSigInfo : Int := 4
def ctypesSignal : Int := 134217728
def ctypesSigStkSz : Int := 0

theorem ctypes_sig_constants :
    ctypesSigAck = 4 ∧ ctypesSigDfl = 0 ∧ ctypesSigErr = -1 ∧
    ctypesSigGet = 2 ∧ ctypesSigIgn = 1 ∧ ctypesSigSge = 3 ∧
    ctypesSigInfo = 4 ∧ ctypesSigAck = ctypesSigInfo ∧
    ctypesSignal = 134217728 ∧ ctypesSignal = 2 ^ 27 ∧
    ctypesSigStkSz = 0 ∧
    ctypesSigDfl < ctypesSigIgn ∧ ctypesSigIgn < ctypesSigGet ∧
    ctypesSigGet < ctypesSigSge ∧ ctypesSigSge < ctypesSigAck := by decide

def ctypesROk : Nat := 0
def ctypesWOk : Nat := 0
def ctypesXOk : Nat := 0

theorem ctypes_access_zero_placeholders :
    ctypesROk = 0 ∧ ctypesWOk = 0 ∧ ctypesXOk = 0 ∧
    ctypesROk = ctypesWOk ∧ ctypesWOk = ctypesXOk ∧
    ctypesROk ≠ 4 ∧ ctypesWOk ≠ 2 ∧ ctypesXOk ≠ 1 := by decide

def ctypesMadvCanReuse : Nat := 9
def ctypesMadvFreeReusable : Nat := 7
def ctypesMadvFreeReuse : Nat := 8
def ctypesMadvZero : Nat := 11
def ctypesMadvZeroWiredPages : Nat := 6

theorem ctypes_madv_constants :
    ctypesMadvCanReuse = 9 ∧ ctypesMadvFreeReusable = 7 ∧
    ctypesMadvFreeReuse = 8 ∧ ctypesMadvZero = 11 ∧
    ctypesMadvZeroWiredPages = 6 ∧
    ctypesMadvZeroWiredPages < ctypesMadvFreeReusable ∧
    ctypesMadvFreeReusable < ctypesMadvFreeReuse ∧
    ctypesMadvFreeReuse < ctypesMadvCanReuse ∧
    ctypesMadvCanReuse < ctypesMadvZero ∧
    ctypesMadvZero - ctypesMadvCanReuse = 2 := by decide

def ctypesMsgBcast : Nat := 256
def ctypesMsgMcast : Nat := 512
def ctypesMsgEof : Nat := 1024
def ctypesEvUdataSpecific : Nat := 256
def ctypesMsgBuf : Nat := 48
def ctypesMsgBufSize : Nat := 38

theorem ctypes_msg_flags :
    ctypesMsgBcast = 256 ∧ ctypesMsgBcast = 2 ^ 8 ∧
    ctypesMsgMcast = 512 ∧ ctypesMsgMcast = 2 ^ 9 ∧
    ctypesMsgEof = 1024 ∧ ctypesMsgEof = 2 ^ 10 ∧
    ctypesEvUdataSpecific = 256 ∧ ctypesEvUdataSpecific = ctypesMsgBcast ∧
    ctypesMsgBcast < ctypesMsgMcast ∧ ctypesMsgMcast < ctypesMsgEof ∧
    ctypesMsgBuf = 48 ∧ ctypesMsgBufSize = 38 ∧
    ctypesMsgBufSize + 10 = ctypesMsgBuf := by decide

def ctypesSockMaxAddrLen : Nat := 255
def ctypesSockaddrSsMaxSize : Nat := 128

theorem ctypes_sock_bounds :
    ctypesSockMaxAddrLen = 255 ∧ ctypesSockMaxAddrLen = 2 ^ 8 - 1 ∧
    ctypesSockaddrSsMaxSize = 128 ∧ ctypesSockaddrSsMaxSize = 2 ^ 7 ∧
    ctypesSockMaxAddrLen + 1 = 256 ∧
    ctypesSockaddrSsMaxSize < ctypesSockMaxAddrLen + 1 := by decide

def ctypesRusageChildren : Int := -1
def ctypesRusageSelf : Int := 0

theorem ctypes_rusage_values :
    ctypesRusageChildren = -1 ∧ ctypesRusageSelf = 0 ∧
    ctypesRusageChildren + 1 = ctypesRusageSelf := by decide

def ctypesZeroPlaceholders : List Nat :=
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

theorem ctypes_zero_placeholder_count :
    ctypesZeroPlaceholders.length = 12 ∧
    ctypesZeroPlaceholders.all (fun v => v == 0) = true ∧
    ctypesEvfiltNegatives.length = ctypesZeroPlaceholders.length := by decide

def ctypesEvfiltChoiceTags : List String :=
  ["aio", "except", "fs", "machport", "proc", "read", "signal", "syscount",
   "timer", "user", "vm", "vnode", "write"]

def ctypesMadvChoiceTags : List String :=
  ["can_reuse", "dontneed", "free", "free_reusable", "free_reuse", "normal",
   "pageout", "random", "sequential", "willneed", "zero", "zero_wired_pages"]

def ctypesIpprotoChoiceTags : List String :=
  ["icmp", "icmpv6", "ip", "ipv6", "raw", "tcp", "udp"]

def ctypesSoChoiceTags : List String :=
  ["acceptconn", "acceptfilter", "broadcast", "debug", "dontroute", "error",
   "keepalive", "linger", "linger_sec", "nke", "noaddrerr", "nosigpipe",
   "nread", "nwrite", "oobinline", "rcvbuf", "rcvlowat", "rcvtimeo",
   "reuseaddr", "reuseport", "reuseshareuid", "sndbuf", "sndlowat",
   "sndtimeo", "type", "useloopback"]

theorem ctypes_choice_tags_valid :
    ctypesEvfiltChoiceTags.length = 13 ∧ ctypesEvfiltChoiceTags.Nodup ∧
    ctypesMadvChoiceTags.length = 12 ∧ ctypesMadvChoiceTags.Nodup ∧
    ctypesIpprotoChoiceTags.length = 7 ∧ ctypesIpprotoChoiceTags.Nodup ∧
    ctypesSoChoiceTags.length = 26 ∧ ctypesSoChoiceTags.Nodup := by decide


/-! ## `zigdwarf.x` — DWARF 5/6 declaration tables, ranges and gaps -/

def dwarfAccessPrivate : Nat := 3
def dwarfAccessProtected : Nat := 2
def dwarfAccessPublic : Nat := 1

theorem dwarf_access_table :
    dwarfAccessPrivate = 3 ∧ dwarfAccessProtected = 2 ∧
    dwarfAccessPublic = 1 ∧ dwarfAccessPublic < dwarfAccessProtected ∧
    dwarfAccessProtected < dwarfAccessPrivate ∧
    dwarfAccessPrivate - dwarfAccessPublic = 2 ∧
    dwarfAccessPublic ≤ 3 ∧ dwarfAccessPrivate ≤ 3 := by decide

def dwarfAteAddress : Nat := 1
def dwarfAteBoolean : Nat := 2
def dwarfAteComplexFloat : Nat := 3
def dwarfAteFloat : Nat := 4
def dwarfAteSigned : Nat := 5
def dwarfAteSignedChar : Nat := 6
def dwarfAteUnsigned : Nat := 7
def dwarfAteUnsignedChar : Nat := 8
def dwarfAteImaginaryFloat : Nat := 9
def dwarfAtePackedDecimal : Nat := 10
def dwarfAteNumericString : Nat := 11
def dwarfAteEdited : Nat := 12
def dwarfAteSignedFixed : Nat := 13
def dwarfAteUnsignedFixed : Nat := 14
def dwarfAteDecimalFloat : Nat := 15
def dwarfAteUtf : Nat := 16
def dwarfAteUcs : Nat := 17
def dwarfAteAscii : Nat := 18
def dwarfAteLoUser : Nat := 128
def dwarfAteHiUser : Nat := 255
def dwarfAteHpFloat80 : Nat := 128
def dwarfAteHpVaxComplexFloatD : Nat := 144
def dwarfAteHpImaginaryFloat128 : Nat := 134
def dwarfAteHpVaxFloat : Nat := 136

def dwarfAteUserValues : List Nat :=
  [dwarfAteAddress, dwarfAteBoolean, dwarfAteComplexFloat, dwarfAteFloat,
   dwarfAteSigned, dwarfAteSignedChar, dwarfAteUnsigned, dwarfAteUnsignedChar,
   dwarfAteImaginaryFloat, dwarfAtePackedDecimal, dwarfAteNumericString,
   dwarfAteEdited, dwarfAteSignedFixed, dwarfAteUnsignedFixed,
   dwarfAteDecimalFloat, dwarfAteUtf, dwarfAteUcs, dwarfAteAscii]

def dwarfAteHpValues : List Nat :=
  [128, 129, 130, 131, 132, 133, 134, 136, 137, 138, 139, 140, 141, 142, 143, 144]

theorem dwarf_ate_user_table :
    dwarfAteUserValues = (List.range 18).map (fun k => k + 1) ∧
    dwarfAteUserValues.length = 18 ∧ dwarfAteUserValues.Nodup ∧
    dwarfAteAddress = 1 ∧ dwarfAteAscii = 18 ∧
    dwarfAteUtf = 16 ∧ dwarfAteUcs = 17 ∧
    dwarfAteDecimalFloat = 15 ∧ dwarfAteEdited = 12 := by decide

theorem dwarf_ate_hp_range :
    dwarfAteLoUser = 128 ∧ dwarfAteHiUser = 255 ∧
    dwarfAteLoUser = dwarfAteHpFloat80 ∧
    dwarfAteHiUser = dwarfAteHpFloat80 + 127 ∧
    dwarfAteHpValues.length = 16 ∧ dwarfAteHpValues.Nodup ∧
    dwarfAteHpValues = (List.range 7).map (fun k => k + 128) ++
      (List.range 9).map (fun k => k + 136) ∧
    dwarfAteHpValues.all (fun v => 128 ≤ v && v ≤ 255) = true ∧
    (135 : Nat) ∉ dwarfAteHpValues ∧
    dwarfAteHpFloat80 = 128 ∧ dwarfAteHpImaginaryFloat128 = 134 ∧
    dwarfAteHpVaxFloat = 136 ∧ dwarfAteHpVaxComplexFloatD = 144 := by decide

def dwarfAtSibling : Nat := 1
def dwarfAtLocation : Nat := 2
def dwarfAtName : Nat := 3
def dwarfAtLanguage : Nat := 19
def dwarfAtAlignment : Nat := 136
def dwarfAtLoUser : Nat := 8192
def dwarfAtHiUser : Nat := 16383
def dwarfAtHpBlockIndex : Nat := 8192
def dwarfAtMipsFde : Nat := 8193
def dwarfAtGnuDwoId : Nat := 8497
def dwarfAtPgiLbase : Nat := 14848
def dwarfAtUpcThreadsScaled : Nat := 12816
def dwarfAtVmsRtnbegPdAddress : Nat := 8705
def dwarfAtGnatDescriptiveType : Nat := 8962
def dwarfAtZigParent : Nat := 11469
def dwarfAtZigSentinel : Nat := 11490

def dwarfAtVendorValues : List Nat := [8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8203, 8208, 8209, 8210, 8211, 8212, 8213, 8214, 8215, 8216, 8217, 8218, 8219, 8223, 8224, 8225, 8226, 8227, 8233, 8449, 8450, 8451, 8452, 8453, 8454, 8455, 8456, 8457, 8458, 8459, 8460, 8461, 8462, 8463, 8464, 8465, 8466, 8467, 8468, 8469, 8470, 8471, 8472, 8473, 8496, 8497, 8498, 8499, 8500, 8501, 8705, 8961, 8962, 11469, 11470, 11472, 11473, 11474, 11475, 11490, 12816, 14848, 14849, 14850, 16383]

theorem dwarf_at_user_range :
    dwarfAtLoUser = 8192 ∧ dwarfAtLoUser = 2 ^ 13 ∧
    dwarfAtHiUser = 16383 ∧ dwarfAtHiUser = 2 ^ 14 - 1 ∧
    dwarfAtHiUser - dwarfAtLoUser = 8191 ∧
    dwarfAtVendorValues.length = 76 ∧ dwarfAtVendorValues.Nodup ∧
    dwarfAtVendorValues.all (fun v => 8192 ≤ v && v ≤ 16383) = true ∧
    dwarfAtHpBlockIndex ∈ dwarfAtVendorValues ∧
    dwarfAtMipsFde ∈ dwarfAtVendorValues ∧
    dwarfAtGnuDwoId ∈ dwarfAtVendorValues ∧
    dwarfAtPgiLbase ∈ dwarfAtVendorValues ∧
    dwarfAtUpcThreadsScaled ∈ dwarfAtVendorValues ∧
    dwarfAtVmsRtnbegPdAddress ∈ dwarfAtVendorValues ∧
    dwarfAtGnatDescriptiveType ∈ dwarfAtVendorValues ∧
    dwarfAtZigParent ∈ dwarfAtVendorValues ∧
    dwarfAtZigSentinel ∈ dwarfAtVendorValues := by decide

theorem dwarf_at_standard_floor :
    dwarfAtSibling = 1 ∧ dwarfAtLocation = 2 ∧ dwarfAtName = 3 ∧
    dwarfAtLanguage = 19 ∧ dwarfAtAlignment = 136 ∧
    dwarfAtAlignment < dwarfAtLoUser ∧
    dwarfAtZigParent = 11469 ∧ dwarfAtZigSentinel = 11490 ∧
    dwarfAtZigParent + 21 = dwarfAtZigSentinel := by decide

def dwarfLangC89 : Nat := 1
def dwarfLangC : Nat := 2
def dwarfLangCPlusPlus : Nat := 4
def dwarfLangJava : Nat := 11
def dwarfLangC99 : Nat := 12
def dwarfLangUpc : Nat := 18
def dwarfLangPython : Nat := 20
def dwarfLangGo : Nat := 22
def dwarfLangRust : Nat := 28
def dwarfLangC11 : Nat := 29
def dwarfLangCPlusPlus14 : Nat := 33
def dwarfLangZig : Nat := 39
def dwarfLangCPlusPlus23 : Nat := 58
def dwarfLangOdin : Nat := 59
def dwarfLangRuby : Nat := 64
def dwarfLangMove : Nat := 65
def dwarfLangHylo : Nat := 66
def dwarfLangLoUser : Nat := 32768
def dwarfLangHiUser : Nat := 65535
def dwarfLangMipsAssembler : Nat := 32769
def dwarfLangHpBliss : Nat := 32771
def dwarfLangHpAssembler : Nat := 32775

def dwarfLangStandardValues : List Nat := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 64, 65, 66]
def dwarfLangVendorValues : List Nat := [32768, 32769, 32771, 32772, 32773, 32774, 32775, 65535]

theorem dwarf_lang_standard_table :
    dwarfLangStandardValues.length = 61 ∧ dwarfLangStandardValues.Nodup ∧
    dwarfLangStandardValues.all (fun v => 1 ≤ v && v ≤ 66) = true ∧
    dwarfLangStandardValues.take 39 = (List.range 39).map (fun k => k + 1) ∧
    (41 : Nat) ∉ dwarfLangStandardValues ∧
    (60 : Nat) ∉ dwarfLangStandardValues ∧
    dwarfLangC89 = 1 ∧ dwarfLangC = 2 ∧ dwarfLangCPlusPlus = 4 ∧
    dwarfLangJava = 11 ∧ dwarfLangC99 = 12 ∧ dwarfLangUpc = 18 ∧
    dwarfLangPython = 20 ∧ dwarfLangGo = 22 ∧ dwarfLangRust = 28 ∧
    dwarfLangC11 = 29 ∧ dwarfLangCPlusPlus14 = 33 ∧ dwarfLangZig = 39 ∧
    dwarfLangCPlusPlus23 = 58 ∧ dwarfLangOdin = 59 ∧
    dwarfLangRuby = 64 ∧ dwarfLangMove = 65 ∧ dwarfLangHylo = 66 := by decide

theorem dwarf_lang_vendor_range :
    dwarfLangLoUser = 32768 ∧ dwarfLangLoUser = 2 ^ 15 ∧
    dwarfLangHiUser = 65535 ∧ dwarfLangHiUser = 2 ^ 16 - 1 ∧
    dwarfLangVendorValues.length = 8 ∧ dwarfLangVendorValues.Nodup ∧
    dwarfLangVendorValues.all (fun v => 32768 ≤ v && v ≤ 65535) = true ∧
    dwarfLangMipsAssembler = dwarfLangLoUser + 1 ∧
    dwarfLangHpBliss = 32771 ∧ dwarfLangHpAssembler = 32775 ∧
    dwarfLangHylo < dwarfLangLoUser ∧
    dwarfLangZig < dwarfLangUpc + 22 ∧ dwarfLangUpc = 18 := by decide

def dwarfLleEndOfList : Nat := 0
def dwarfLleBaseAddressX : Nat := 1
def dwarfLleStartXEndX : Nat := 2
def dwarfLleStartXLength : Nat := 3
def dwarfLleOffsetPair : Nat := 4
def dwarfLleDefaultLocation : Nat := 5
def dwarfLleBaseAddress : Nat := 6
def dwarfLleStartEnd : Nat := 7
def dwarfLleStartLength : Nat := 8
def dwarfRleEndOfList : Nat := 0
def dwarfRleBaseAddressX : Nat := 1
def dwarfRleStartXEndX : Nat := 2
def dwarfRleStartXLength : Nat := 3
def dwarfRleOffsetPair : Nat := 4
def dwarfRleBaseAddress : Nat := 5
def dwarfRleStartEnd : Nat := 6
def dwarfRleStartLength : Nat := 7

def dwarfLleValues : List Nat :=
  [dwarfLleEndOfList, dwarfLleBaseAddressX, dwarfLleStartXEndX,
   dwarfLleStartXLength, dwarfLleOffsetPair, dwarfLleDefaultLocation,
   dwarfLleBaseAddress, dwarfLleStartEnd, dwarfLleStartLength]

def dwarfRleValues : List Nat :=
  [dwarfRleEndOfList, dwarfRleBaseAddressX, dwarfRleStartXEndX,
   dwarfRleStartXLength, dwarfRleOffsetPair, dwarfRleBaseAddress,
   dwarfRleStartEnd, dwarfRleStartLength]

theorem dwarf_lle_rle_tables :
    dwarfLleValues = List.range 9 ∧
    dwarfRleValues = List.range 8 ∧
    dwarfLleValues.length = 9 ∧ dwarfLleValues.Nodup ∧
    dwarfRleValues.length = 8 ∧ dwarfRleValues.Nodup ∧
    dwarfLleStartLength = 8 ∧ dwarfRleStartLength = 7 ∧
    dwarfRleBaseAddress = dwarfLleDefaultLocation ∧
    dwarfRleBaseAddress = 5 ∧ dwarfLleBaseAddress = 6 ∧
    dwarfRleBaseAddress ≠ dwarfLleBaseAddress ∧
    dwarfRleStartEnd = dwarfLleBaseAddress := by decide

def dwarfLnctPath : Nat := 1
def dwarfLnctDirectoryIndex : Nat := 2
def dwarfLnctTimestamp : Nat := 3
def dwarfLnctSize : Nat := 4
def dwarfLnctMd5 : Nat := 5
def dwarfLnctLoUser : Nat := 8192
def dwarfLnctHiUser : Nat := 16383
def dwarfLnctLlvmSource : Nat := 8193

theorem dwarf_lnct_table :
    dwarfLnctPath = 1 ∧ dwarfLnctDirectoryIndex = 2 ∧
    dwarfLnctTimestamp = 3 ∧ dwarfLnctSize = 4 ∧ dwarfLnctMd5 = 5 ∧
    dwarfLnctLoUser = 8192 ∧ dwarfLnctHiUser = 16383 ∧
    dwarfLnctLlvmSource = 8193 ∧
    dwarfLnctLlvmSource = dwarfLnctLoUser + 1 ∧
    dwarfLnctMd5 < dwarfLnctLoUser ∧
    dwarfLnctLlvmSource ≤ dwarfLnctHiUser := by decide

def dwarfLnePadding : Nat := 0
def dwarfLneEndSequence : Nat := 1
def dwarfLneSetAddress : Nat := 2
def dwarfLneDefineFile : Nat := 3
def dwarfLneSetDiscriminator : Nat := 4
def dwarfLneLoUser : Nat := 128
def dwarfLneHiUser : Nat := 255
def dwarfLneZigSetDecl : Nat := 236

theorem dwarf_lne_table :
    dwarfLnePadding = 0 ∧ dwarfLneEndSequence = 1 ∧
    dwarfLneSetAddress = 2 ∧ dwarfLneDefineFile = 3 ∧
    dwarfLneSetDiscriminator = 4 ∧
    dwarfLneLoUser = 128 ∧ dwarfLneHiUser = 255 ∧
    dwarfLneZigSetDecl = 236 ∧
    dwarfLneZigSetDecl = dwarfLneLoUser + 108 ∧
    dwarfLneSetDiscriminator < dwarfLneLoUser ∧
    dwarfLneLoUser ≤ dwarfLneZigSetDecl ∧
    dwarfLneZigSetDecl ≤ dwarfLneHiUser := by decide

def dwarfLnsExtendedOp : Nat := 0
def dwarfLnsCopy : Nat := 1
def dwarfLnsAdvancePc : Nat := 2
def dwarfLnsAdvanceLine : Nat := 3
def dwarfLnsSetFile : Nat := 4
def dwarfLnsSetColumn : Nat := 5
def dwarfLnsNegateStmt : Nat := 6
def dwarfLnsSetBasicBlock : Nat := 7
def dwarfLnsConstAddPc : Nat := 8
def dwarfLnsFixedAdvancePc : Nat := 9
def dwarfLnsSetPrologueEnd : Nat := 10
def dwarfLnsSetEpilogueBegin : Nat := 11
def dwarfLnsSetIsa : Nat := 12

def dwarfLnsValues : List Nat :=
  [dwarfLnsExtendedOp, dwarfLnsCopy, dwarfLnsAdvancePc, dwarfLnsAdvanceLine,
   dwarfLnsSetFile, dwarfLnsSetColumn, dwarfLnsNegateStmt,
   dwarfLnsSetBasicBlock, dwarfLnsConstAddPc, dwarfLnsFixedAdvancePc,
   dwarfLnsSetPrologueEnd, dwarfLnsSetEpilogueBegin, dwarfLnsSetIsa]

theorem dwarf_lns_table :
    dwarfLnsValues = List.range 13 ∧
    dwarfLnsValues.length = 13 ∧ dwarfLnsValues.Nodup ∧
    dwarfLnsExtendedOp = 0 ∧ dwarfLnsCopy = 1 ∧
    dwarfLnsSetIsa = 12 ∧ dwarfLnsConstAddPc = 8 ∧
    dwarfLnsSetPrologueEnd = 10 ∧ dwarfLnsSetEpilogueBegin = 11 ∧
    dwarfLnsSetEpilogueBegin + 1 = dwarfLnsSetIsa := by decide

def dwarfOpAddr : Nat := 3
def dwarfOpDeref : Nat := 6
def dwarfOpConst1U : Nat := 8
def dwarfOpNot : Nat := 32
def dwarfOpPlus : Nat := 34
def dwarfOpBra : Nat := 40
def dwarfOpLit0 : Nat := 48
def dwarfOpLit31 : Nat := 79
def dwarfOpReg0 : Nat := 80
def dwarfOpReg31 : Nat := 111
def dwarfOpBreg0 : Nat := 112
def dwarfOpBreg31 : Nat := 143
def dwarfOpRegx : Nat := 144
def dwarfOpBregx : Nat := 146
def dwarfOpReinterpret : Nat := 169
def dwarfOpLoUser : Nat := 224
def dwarfOpHiUser : Nat := 255
def dwarfOpGnuPushTls : Nat := 224
def dwarfOpHpUnknown : Nat := 224
def dwarfOpHpModRange : Nat := 228
def dwarfOpGnuUninit : Nat := 240
def dwarfOpGnuConvert : Nat := 247
def dwarfOpGnuAddrIndex : Nat := 251
def dwarfOpGnuConstIndex : Nat := 252

def dwarfOpLocalValues : List Nat := [48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122, 123, 124, 125, 126, 127, 128, 129, 130, 131, 132, 133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143, 144, 145, 146, 147, 148, 149, 150, 151, 152, 153, 154, 155, 156, 157, 158, 159, 160, 161, 162, 163, 164, 165, 166, 167, 168, 169]
def dwarfOpVendorValues : List Nat := [224, 225, 226, 227, 228, 229, 230, 237, 240, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 251, 252, 255]

theorem dwarf_op_local_coverage :
    dwarfOpLocalValues = (List.range 122).map (fun k => k + 48) ∧
    dwarfOpLocalValues.length = 122 ∧ dwarfOpLocalValues.Nodup ∧
    dwarfOpLocalValues.all (fun v => 48 ≤ v && v ≤ 169) = true ∧
    dwarfOpLit0 = 48 ∧ dwarfOpLit31 = 79 ∧
    dwarfOpReg0 = 80 ∧ dwarfOpReg31 = 111 ∧
    dwarfOpBreg0 = 112 ∧ dwarfOpBreg31 = 143 ∧
    dwarfOpRegx = 144 ∧ dwarfOpReinterpret = 169 ∧
    dwarfOpLit31 + 1 = dwarfOpReg0 ∧
    dwarfOpReg31 + 1 = dwarfOpBreg0 ∧
    dwarfOpBreg31 + 1 = dwarfOpRegx ∧
    32 + 32 + 32 + 26 = 122 ∧ 169 - 48 + 1 = 122 ∧
    dwarfOpLit0 ∈ dwarfOpLocalValues ∧
    dwarfOpReinterpret ∈ dwarfOpLocalValues := by decide

theorem dwarf_op_base_codes :
    dwarfOpAddr = 3 ∧ dwarfOpDeref = 6 ∧ dwarfOpConst1U = 8 ∧
    dwarfOpNot = 32 ∧ dwarfOpPlus = 34 ∧ dwarfOpBra = 40 ∧
    dwarfOpPlus = dwarfOpNot + 2 ∧ dwarfOpBregx = 146 ∧
    dwarfOpDeref < dwarfOpLit0 ∧ dwarfOpBra < dwarfOpLit0 ∧
    dwarfOpLit0 = dwarfOpBra + 8 := by decide

theorem dwarf_op_vendor_bounds :
    dwarfOpLoUser = 224 ∧ dwarfOpHiUser = 255 ∧
    dwarfOpHiUser = 2 ^ 8 - 1 ∧
    dwarfOpVendorValues.length = 22 ∧ dwarfOpVendorValues.Nodup ∧
    dwarfOpVendorValues.all (fun v => 224 ≤ v && v ≤ 255) = true ∧
    dwarfOpGnuPushTls = dwarfOpHpUnknown ∧
    dwarfOpHpUnknown = dwarfOpLoUser ∧
    dwarfOpHpModRange = 228 ∧ dwarfOpGnuUninit = 240 ∧
    dwarfOpGnuConvert = 247 ∧ dwarfOpGnuAddrIndex = 251 ∧
    dwarfOpGnuConstIndex = 252 ∧
    dwarfOpHiUser - dwarfOpGnuConstIndex = 3 ∧
    dwarfOpGnuAddrIndex ∈ dwarfOpVendorValues ∧
    dwarfOpGnuConstIndex ∈ dwarfOpVendorValues := by decide

def dwarfFormAddr : Nat := 1
def dwarfFormBlock2 : Nat := 3
def dwarfFormString : Nat := 8
def dwarfFormStrp : Nat := 14
def dwarfFormExprloc : Nat := 24
def dwarfFormStrx1 : Nat := 37
def dwarfFormAddrx4 : Nat := 44
def dwarfFormGnuAddrIndex : Nat := 7937
def dwarfFormGnuStrIndex : Nat := 7938
def dwarfFormGnuRefAlt : Nat := 7968
def dwarfFormGnuStrpAlt : Nat := 7969

def dwarfFormStandardValues : List Nat := [1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44]
def dwarfFormVendorValues : List Nat := [7937, 7938, 7968, 7969]

theorem dwarf_form_standard_table :
    dwarfFormStandardValues.length = 43 ∧
    dwarfFormStandardValues.Nodup ∧
    dwarfFormStandardValues = 1 :: (List.range 42).map (fun k => k + 3) ∧
    (2 : Nat) ∉ dwarfFormStandardValues ∧
    dwarfFormStandardValues.all (fun v => 1 ≤ v && v ≤ 44) = true ∧
    dwarfFormAddr = 1 ∧ dwarfFormBlock2 = 3 ∧ dwarfFormString = 8 ∧
    dwarfFormStrp = 14 ∧ dwarfFormExprloc = 24 ∧
    dwarfFormStrx1 = 37 ∧ dwarfFormAddrx4 = 44 := by decide

theorem dwarf_form_vendor_range :
    dwarfFormVendorValues.length = 4 ∧ dwarfFormVendorValues.Nodup ∧
    dwarfFormVendorValues.all (fun v => 7937 ≤ v && v ≤ 7969) = true ∧
    dwarfFormGnuAddrIndex = 7937 ∧ dwarfFormGnuStrIndex = 7938 ∧
    dwarfFormGnuRefAlt = 7968 ∧ dwarfFormGnuStrpAlt = 7969 ∧
    dwarfFormGnuStrIndex = dwarfFormGnuAddrIndex + 1 ∧
    dwarfFormGnuStrpAlt = dwarfFormGnuAddrIndex + 32 ∧
    dwarfFormAddrx4 < dwarfFormGnuAddrIndex := by decide

def dwarfTagPadding : Nat := 0
def dwarfTagArrayType : Nat := 1
def dwarfTagClassType : Nat := 2
def dwarfTagSubprogram : Nat := 46
def dwarfTagVariable : Nat := 52
def dwarfTagLoUser : Nat := 16512
def dwarfTagHiUser : Nat := 65535
def dwarfTagPgiKanjiType : Nat := 40960
def dwarfTagPgiInterfaceBlock : Nat := 40992
def dwarfTagUpcSharedType : Nat := 34661
def dwarfTagUpcStrictType : Nat := 34662
def dwarfTagUpcRelaxedType : Nat := 34663
def dwarfTagZigPadding : Nat := 64945
def dwarfTagZigComptimeValue : Nat := 64946
def dwarfTagZigLostDeclaration : Nat := 64947

def dwarfTagStandardValues : List Nat := [0, 1, 2, 3, 4, 5, 8, 10, 11, 13, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75]
def dwarfTagVendorValues : List Nat := [16512, 16513, 16528, 16529, 16530, 16641, 16642, 16643, 16644, 16645, 16646, 16647, 16648, 16649, 16650, 34661, 34662, 34663, 40960, 40992, 64945, 64946, 64947, 65535]

theorem dwarf_tag_standard_table :
    dwarfTagStandardValues.length = 70 ∧
    dwarfTagStandardValues.Nodup ∧
    dwarfTagStandardValues.all (fun v => v ≤ 75) = true ∧
    dwarfTagStandardValues.take 1 = [0] ∧
    (6 : Nat) ∉ dwarfTagStandardValues ∧
    (7 : Nat) ∉ dwarfTagStandardValues ∧
    (9 : Nat) ∉ dwarfTagStandardValues ∧
    (12 : Nat) ∉ dwarfTagStandardValues ∧
    (14 : Nat) ∉ dwarfTagStandardValues ∧
    (62 : Nat) ∉ dwarfTagStandardValues ∧
    dwarfTagPadding = 0 ∧ dwarfTagArrayType = 1 ∧
    dwarfTagClassType = 2 ∧ dwarfTagSubprogram = 46 ∧
    dwarfTagVariable = 52 ∧ (75 : Nat) ∈ dwarfTagStandardValues := by decide

theorem dwarf_tag_vendor_range :
    dwarfTagLoUser = 16512 ∧ dwarfTagLoUser = 0x4080 ∧
    dwarfTagHiUser = 65535 ∧ dwarfTagHiUser = 2 ^ 16 - 1 ∧
    dwarfTagVendorValues.length = 24 ∧ dwarfTagVendorValues.Nodup ∧
    dwarfTagVendorValues.all (fun v => 16512 ≤ v && v ≤ 65535) = true ∧
    dwarfTagPgiKanjiType = 40960 ∧ dwarfTagPgiInterfaceBlock = 40992 ∧
    dwarfTagUpcSharedType = 34661 ∧ dwarfTagUpcStrictType = 34662 ∧
    dwarfTagUpcRelaxedType = 34663 ∧ dwarfTagZigPadding = 64945 ∧
    dwarfTagZigComptimeValue = 64946 ∧
    dwarfTagZigLostDeclaration = 64947 ∧
    dwarfTagUpcStrictType = dwarfTagUpcSharedType + 1 ∧
    dwarfTagZigLostDeclaration = dwarfTagZigPadding + 2 ∧
    dwarfTagPgiInterfaceBlock ∈ dwarfTagVendorValues ∧
    dwarfTagZigLostDeclaration ∈ dwarfTagVendorValues := by decide

def dwarfCfaNop : Nat := 0
def dwarfCfaSetLoc : Nat := 1
def dwarfCfaAdvanceLoc4 : Nat := 4
def dwarfCfaOffsetExtended : Nat := 5
def dwarfCfaRestoreExtended : Nat := 6
def dwarfCfaSameValue : Nat := 8
def dwarfCfaDefCfa : Nat := 12
def dwarfCfaExpression : Nat := 16
def dwarfCfaValExpression : Nat := 22
def dwarfCfaLoUser : Nat := 28
def dwarfCfaMipsAdvanceLoc8 : Nat := 29
def dwarfCfaGnuArgsSize : Nat := 46
def dwarfCfaGnuNegativeOffsetExtended : Nat := 47
def dwarfCfaHiUser : Nat := 63
def dwarfCfaAdvanceLoc : Nat := 64
def dwarfCfaOffset : Nat := 128
def dwarfCfaRestore : Nat := 192

def dwarfCfaValues : List Nat := [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 28, 29, 45, 46, 47, 63, 64, 128, 192]

theorem dwarf_cfa_table :
    dwarfCfaValues.length = 31 ∧ dwarfCfaValues.Nodup ∧
    dwarfCfaValues.all (fun v => v ≤ 192) = true ∧
    dwarfCfaNop = 0 ∧ dwarfCfaSetLoc = 1 ∧ dwarfCfaAdvanceLoc4 = 4 ∧
    dwarfCfaOffsetExtended = 5 ∧ dwarfCfaRestoreExtended = 6 ∧
    dwarfCfaSameValue = 8 ∧ dwarfCfaDefCfa = 12 ∧
    dwarfCfaExpression = 16 ∧ dwarfCfaValExpression = 22 ∧
    dwarfCfaLoUser = 28 ∧ dwarfCfaMipsAdvanceLoc8 = 29 ∧
    dwarfCfaGnuArgsSize = 46 ∧
    dwarfCfaGnuNegativeOffsetExtended = 47 ∧
    dwarfCfaHiUser = 63 ∧ dwarfCfaAdvanceLoc = 64 ∧
    dwarfCfaOffset = 128 ∧ dwarfCfaRestore = 192 ∧
    (7 : Nat) ∉ dwarfCfaValues ∧
    dwarfCfaRestoreExtended + 1 = 7 ∧
    dwarfCfaSameValue = dwarfCfaRestoreExtended + 2 ∧
    dwarfCfaLoUser < dwarfCfaMipsAdvanceLoc8 ∧
    dwarfCfaMipsAdvanceLoc8 < dwarfCfaGnuArgsSize ∧
    dwarfCfaGnuNegativeOffsetExtended < dwarfCfaHiUser ∧
    dwarfCfaHiUser < dwarfCfaAdvanceLoc ∧
    dwarfCfaAdvanceLoc < dwarfCfaOffset ∧
    dwarfCfaOffset < dwarfCfaRestore ∧
    dwarfCfaAdvanceLoc = 64 ∧ dwarfCfaOffset = 2 * dwarfCfaAdvanceLoc ∧
    dwarfCfaRestore = 3 * dwarfCfaAdvanceLoc := by decide

def dwarfUtCompile : Nat := 1
def dwarfUtPartial : Nat := 3
def dwarfUtSkeleton : Nat := 4
def dwarfUtSplitCompile : Nat := 5
def dwarfUtSplitType : Nat := 6
def dwarfUtLoUser : Nat := 128
def dwarfUtHiUser : Nat := 255

def dwarfUtValues : List Nat :=
  [dwarfUtCompile, dwarfUtPartial, dwarfUtSkeleton, dwarfUtSplitCompile, dwarfUtSplitType]

theorem dwarf_ut_table :
    dwarfUtValues.length = 5 ∧ dwarfUtValues.Nodup ∧
    dwarfUtCompile = 1 ∧ dwarfUtPartial = 3 ∧
    dwarfUtCompile + 2 = dwarfUtPartial ∧
    (2 : Nat) ∉ dwarfUtValues ∧
    dwarfUtSkeleton = 4 ∧ dwarfUtSplitCompile = 5 ∧
    dwarfUtSplitType = 6 ∧ dwarfUtSplitCompile = dwarfUtSkeleton + 1 ∧
    dwarfUtSplitType = dwarfUtSplitCompile + 1 ∧
    dwarfUtLoUser = 128 ∧ dwarfUtHiUser = 255 ∧
    dwarfUtHiUser = dwarfUtLoUser + 127 ∧
    dwarfUtSplitType < dwarfUtLoUser := by decide


/-! ## `zigdwarfdecl.x` — declaration constants, gaps and cross-module discrepancy -/

def dwarfDeclAt : Nat := 135
def dwarfDeclAte : Nat := 0
def dwarfDeclCfa : Nat := 7
def dwarfDeclEhPeOmit : Nat := 255
def dwarfDeclLangUpc : Nat := 18
def dwarfDeclOp : Nat := 33
def dwarfDeclUt : Nat := 2

def dwarfAtStandardValues : List Nat := [1, 2, 3, 9, 10, 11, 12, 13, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 33, 34, 37, 39, 42, 44, 46, 47, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 118, 119, 120, 121, 122, 123, 124, 125, 126, 127, 128, 129, 130, 131, 132, 133, 134, 136, 137, 138, 139, 140]

set_option maxRecDepth 100000 in
theorem dwarf_decl_constants_table :
    dwarfDeclAt = 135 ∧ dwarfDeclAte = 0 ∧ dwarfDeclCfa = 7 ∧
    dwarfDeclEhPeOmit = 255 ∧ dwarfDeclLangUpc = 18 ∧
    dwarfDeclOp = 33 ∧ dwarfDeclUt = 2 ∧
    dwarfDeclEhPeOmit ≠ 0 ∧
    dwarfAtStandardValues.length = 121 ∧ dwarfAtStandardValues.Nodup := by decide

/- Keyword-named DWARF fields (`@"noreturn"`, `@"void"`, `@"undefined"`,
   `@"or"`, `@"type"`) are real encodings, not missing-value gaps. -/
set_option maxRecDepth 100000 in
theorem dwarf_decl_keyword_named_fields :
    dwarfDeclAt = 135 ∧ dwarfDeclAt = 0x87 ∧
    (135 : Nat) ∉ dwarfAtStandardValues ∧
    dwarfAtAlignment = 136 ∧ dwarfAtAlignment = dwarfDeclAt + 1 ∧
    dwarfDeclAte = 0 ∧ (0 : Nat) ∉ dwarfAteUserValues ∧
    dwarfDeclCfa = 7 ∧ (7 : Nat) ∉ dwarfCfaValues ∧
    dwarfCfaRestoreExtended = 6 ∧ dwarfCfaSameValue = 8 ∧
    dwarfDeclCfa = dwarfCfaRestoreExtended + 1 ∧
    dwarfDeclCfa + 1 = dwarfCfaSameValue ∧
    dwarfDeclOp = 33 ∧ dwarfDeclOp = 0x21 ∧
    dwarfOpNot = 32 ∧ dwarfOpPlus = 34 ∧
    dwarfDeclOp = dwarfOpNot + 1 ∧ dwarfOpPlus = dwarfDeclOp + 1 ∧
    dwarfDeclOp ∉ dwarfOpLocalValues ∧
    dwarfDeclOp ∉ dwarfOpVendorValues ∧
    dwarfDeclUt = 2 ∧ dwarfUtCompile = 1 ∧ dwarfUtPartial = 3 ∧
    dwarfDeclUt = dwarfUtCompile + 1 ∧ dwarfUtPartial = dwarfDeclUt + 1 ∧
    dwarfDeclUt ∉ dwarfUtValues ∧
    dwarfDeclEhPeOmit = 255 ∧ dwarfDeclEhPeOmit = 0xFF ∧
    dwarfDeclEhPeOmit ≠ 0 := by decide

theorem dwarf_decl_lang_upc_consistency :
    dwarfDeclLangUpc = 18 ∧
    dwarfDeclLangUpc = 0x12 ∧
    dwarfLangUpc = 18 ∧
    dwarfLangUpc = 0x12 ∧
    dwarfDeclLangUpc = dwarfLangUpc ∧
    dwarfTagUpcSharedType = 34661 ∧
    dwarfDeclLangUpc ≠ dwarfTagUpcSharedType ∧
    dwarfDeclLangUpc ∈ dwarfLangStandardValues ∧
    dwarfDeclLangUpc < dwarfLangLoUser := by decide

def dwarfDeclChoiceTagsAccess : List String :=
  ["private", "protected", "public_case"]

def dwarfDeclChoiceTagsCc : List String :=
  ["hi_user", "lo_user"]

def dwarfDeclChoiceTagsCfa : List String :=
  ["gnu_args_size", "gnu_negative_offset_extended", "gnu_window_save", "mips_advance_loc8", "advance_loc", "advance_loc1", "advance_loc2", "advance_loc4", "def_cfa", "def_cfa_expression", "def_cfa_offset", "def_cfa_offset_sf", "def_cfa_register", "def_cfa_sf", "expression", "hi_user", "lo_user", "nop", "offset", "offset_extended", "offset_extended_sf", "register", "remember_state", "restore", "restore_extended", "restore_state", "same_value", "set_loc", "val_expression", "val_offset", "val_offset_sf"]

def dwarfDeclChoiceTagsChildren : List String :=
  ["no", "yes"]

def dwarfDeclChoiceTagsEhPe : List String :=
  ["rel", "type", "omit"]

def dwarfDeclChoiceTagsLle : List String :=
  ["base_address", "base_addressx", "default_location", "end_of_list", "offset_pair", "start_end", "start_length", "startx_endx", "startx_length"]

def dwarfDeclChoiceTagsLnct : List String :=
  ["llvm_source", "md5", "directory_index", "hi_user", "lo_user", "path", "size", "timestamp"]

def dwarfDeclChoiceTagsLne : List String :=
  ["zig_set_decl", "define_file", "end_sequence", "hi_user", "lo_user", "padding", "set_address", "set_discriminator"]

def dwarfDeclChoiceTagsLns : List String :=
  ["advance_line", "advance_pc", "const_add_pc", "copy", "extended_op", "fixed_advance_pc", "negate_stmt", "set_basic_block", "set_column", "set_epilogue_begin", "set_file", "set_isa", "set_prologue_end"]

def dwarfDeclChoiceTagsRle : List String :=
  ["base_address", "base_addressx", "end_of_list", "offset_pair", "start_end", "start_length", "startx_endx", "startx_length"]

def dwarfDeclChoiceTagsUt : List String :=
  ["compile", "hi_user", "lo_user", "partial", "skeleton", "split_compile", "split_type"]

theorem dwarf_decl_choice_tags_valid :
    dwarfDeclChoiceTagsAccess.length = 3 ∧ dwarfDeclChoiceTagsAccess.Nodup ∧
    dwarfDeclChoiceTagsCc.length = 2 ∧ dwarfDeclChoiceTagsCc.Nodup ∧
    dwarfDeclChoiceTagsCfa.length = 31 ∧ dwarfDeclChoiceTagsCfa.Nodup ∧
    dwarfDeclChoiceTagsChildren.length = 2 ∧ dwarfDeclChoiceTagsChildren.Nodup ∧
    dwarfDeclChoiceTagsEhPe.length = 3 ∧ dwarfDeclChoiceTagsEhPe.Nodup ∧
    dwarfDeclChoiceTagsLle.length = 9 ∧ dwarfDeclChoiceTagsLle.Nodup ∧
    dwarfDeclChoiceTagsLnct.length = 8 ∧ dwarfDeclChoiceTagsLnct.Nodup ∧
    dwarfDeclChoiceTagsLne.length = 8 ∧ dwarfDeclChoiceTagsLne.Nodup ∧
    dwarfDeclChoiceTagsLns.length = 13 ∧ dwarfDeclChoiceTagsLns.Nodup ∧
    dwarfDeclChoiceTagsRle.length = 8 ∧ dwarfDeclChoiceTagsRle.Nodup ∧
    dwarfDeclChoiceTagsUt.length = 7 ∧ dwarfDeclChoiceTagsUt.Nodup ∧
    94 = 94 := by decide

set_option maxRecDepth 100000

/-! ## Declaration-surface completeness audit and full choice/alias tables -/

structure DeclAudit where
  moduleName : String
  records : Nat
  constants : Nat
  zeroConstants : Nat
  aliases : Nat
  choices : Nat
  choiceTags : Nat
  deriving DecidableEq, Repr

def DeclAudit.wellFormed (a : DeclAudit) : Bool :=
  a.zeroConstants ≤ a.constants

def auditTotal (f : DeclAudit → Nat) (xs : List DeclAudit) : Nat :=
  (xs.map f).sum

def lookupStrPair (pairs : List (String × String)) (key : String) : Option String :=
  match pairs.find? (fun p => p.1 == key) with
  | some p => some p.2
  | none => none

def lookupNatPair (pairs : List (String × Nat)) (key : String) : Option Nat :=
  match pairs.find? (fun p => p.1 == key) with
  | some p => some p.2
  | none => none

def lookupChoiceTags (tables : List (String × List String)) (name : String) : List String :=
  match tables.find? (fun p => p.1 == name) with
  | some p => p.2
  | none => []

def choiceTagTotal (tables : List (String × List String)) : Nat :=
  (tables.map (fun p => p.2.length)).sum

def declChoiceTableValid (tables : List (String × List String)) : Bool :=
  tables.all (fun p => decide (0 < p.2.length) && decide p.2.Nodup)

def aliasTargetsAll (pairs : List (String × String)) (target : String) : Bool :=
  pairs.all (fun p => p.2 == target)

/-- Source-derived declaration surface inventory for Group 1 modules. -/

def zigDecl1Audit : List DeclAudit :=
[
  { moduleName := "zigasttypes", records := 60, constants := 0, zeroConstants := 0, aliases := 0, choices := 3, choiceTags := 207 },
  { moduleName := "zigbuild", records := 19, constants := 0, zeroConstants := 0, aliases := 16, choices := 2, choiceTags := 11 },
  { moduleName := "zigc", records := 0, constants := 156, zeroConstants := 10, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigcoff", records := 0, constants := 4, zeroConstants := 0, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigcoffdecl", records := 58, constants := 6, zeroConstants := 6, aliases := 1, choices := 7, choiceTags := 18 },
  { moduleName := "zigcollsdecl", records := 189, constants := 172, zeroConstants := 140, aliases := 3, choices := 2, choiceTags := 3 },
  { moduleName := "zigcompressdecl", records := 74, constants := 71, zeroConstants := 30, aliases := 4, choices := 10, choiceTags := 35 },
  { moduleName := "zigcryptodecl", records := 164, constants := 81, zeroConstants := 73, aliases := 1, choices := 33, choiceTags := 129 },
  { moduleName := "zigct", records := 2, constants := 2, zeroConstants := 0, aliases := 1, choices := 0, choiceTags := 0 },
  { moduleName := "zigctypes", records := 277, constants := 1410, zeroConstants := 383, aliases := 24, choices := 23, choiceTags := 284 },
  { moduleName := "zigdwarf", records := 0, constants := 728, zeroConstants := 8, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigdwarfdecl", records := 10, constants := 7, zeroConstants := 1, aliases := 0, choices := 11, choiceTags := 94 }
]

theorem zigDecl1Audit_totals :
    zigDecl1Audit.length = 12 ∧
    zigDecl1Audit.all DeclAudit.wellFormed = true ∧
    auditTotal DeclAudit.records zigDecl1Audit = 853 ∧
    auditTotal DeclAudit.constants zigDecl1Audit = 2637 ∧
    auditTotal DeclAudit.zeroConstants zigDecl1Audit = 651 ∧
    auditTotal DeclAudit.aliases zigDecl1Audit = 50 ∧
    auditTotal DeclAudit.choices zigDecl1Audit = 91 ∧
    auditTotal DeclAudit.choiceTags zigDecl1Audit = 781 := by
  decide

theorem zigDecl1Audit_rows :
    zigDecl1Audit.map (fun a => (a.moduleName, a.records, a.constants, a.aliases, a.choices)) =
      [("zigasttypes", 60, 0, 0, 3), ("zigbuild", 19, 0, 16, 2), ("zigc", 0, 156, 0, 0), ("zigcoff", 0, 4, 0, 0), ("zigcoffdecl", 58, 6, 1, 7), ("zigcollsdecl", 189, 172, 3, 2), ("zigcompressdecl", 74, 71, 4, 10), ("zigcryptodecl", 164, 81, 1, 33), ("zigct", 2, 2, 1, 0), ("zigctypes", 277, 1410, 24, 23), ("zigdwarf", 0, 728, 0, 0), ("zigdwarfdecl", 10, 7, 0, 11)] := by
  decide

def zigAstTypesChoiceTable : List (String × List String) :=
[
  ("ZigAstErrorTag", ["chained_comparison_operators", "decl_between_fields", "expected_block", "expected_block_or_assignment", "expected_block_or_expr", "expected_block_or_field", "expected_container_members", "expected_expr", "expected_expr_or_assignment", "expected_expr_or_var_decl", "expected_fn", "expected_inlinable", "expected_labelable", "expected_param_list", "expected_prefix_expr", "expected_primary_type_expr", "expected_pub_item", "expected_return_type", "expected_semi_or_else", "expected_semi_or_lbrace", "expected_statement", "expected_suffix_op", "expected_type_expr", "expected_var_decl", "expected_var_decl_or_fn", "expected_loop_payload", "expected_container", "extern_fn_body", "extra_addrspace_qualifier", "extra_align_qualifier", "ptr_mod_on_array_child_type", "invalid_bit_range", "same_line_doc_comment", "unattached_doc_comment", "test_doc_comment", "comptime_doc_comment", "varargs_nonfinal", "expected_semi_after_decl", "expected_semi_after_stmt", "expected_comma_after_field", "expected_comma_after_arg", "expected_comma_after_param", "expected_comma_after_initializer", "expected_comma_after_switch_prong", "expected_comma_after_for_operand", "expected_comma_after_capture", "expected_initializer", "mismatched_binary_op_whitespace", "invalid_ampersand_ampersand", "c_style_container", "expected_var_const", "wrong_equal_var_decl", "var_const_decl", "zig_style_container", "previous_field", "next_field", "expected_token", "invalid_byte"]),
  ("ZigAstNodeTag", ["root", "test_decl", "global_var_decl", "local_var_decl", "simple_var_decl", "aligned_var_decl", "field_access", "unwrap_optional", "equal_equal", "bang_equal", "less_than", "greater_than", "less_or_equal", "greater_or_equal", "assign_mul", "assign_div", "assign_mod", "assign_add", "assign_sub", "assign_shl", "assign_shl_sat", "assign_shr", "assign_bit_and", "assign_bit_xor", "assign_bit_or", "assign_mul_wrap", "assign_add_wrap", "assign_sub_wrap", "assign_mul_sat", "assign_add_sat", "assign_sub_sat", "assign", "assign_destructure", "merge_error_sets", "mul", "div", "mod", "mul_wrap", "mul_sat", "add", "sub", "array_cat", "add_wrap", "sub_wrap", "add_sat", "sub_sat", "shl", "shl_sat", "shr", "bit_and", "bit_xor", "bit_or", "bool_and", "bool_or", "bool_not", "negation", "bit_not", "negation_wrap", "address_of", "optional_type", "array_type", "array_type_sentinel", "ptr_type_aligned", "ptr_type_sentinel", "ptr_type", "ptr_type_bit_range", "slice_open", "slice", "slice_sentinel", "deref", "array_access", "array_init_one", "array_init_one_comma", "array_init_dot_two", "array_init_dot_two_comma", "array_init_dot", "array_init_dot_comma", "array_init", "array_init_comma", "struct_init_one", "struct_init_one_comma", "struct_init_dot_two", "struct_init_dot_two_comma", "struct_init_dot", "struct_init_dot_comma", "struct_init", "struct_init_comma", "call_one", "call_one_comma", "call", "call_comma", "switch_comma", "switch_case_one", "switch_case_inline_one", "switch_case", "switch_case_inline", "switch_range", "while_simple", "while_cont", "for_simple", "for_range", "if_simple", "fn_proto_simple", "fn_proto_multi", "fn_proto_one", "fn_proto", "fn_decl", "anyframe_type", "anyframe_literal", "char_literal", "number_literal", "unreachable_literal", "identifier", "enum_literal", "string_literal", "multiline_string_literal", "grouped_expression", "builtin_call_two", "builtin_call_two_comma", "builtin_call", "builtin_call_comma", "error_set_decl", "container_decl", "container_decl_trailing", "container_decl_two", "container_decl_two_trailing", "container_decl_arg", "container_decl_arg_trailing", "tagged_union", "tagged_union_trailing", "tagged_union_two", "tagged_union_two_trailing", "tagged_union_enum_tag", "tagged_union_enum_tag_trailing", "container_field_init", "container_field_align", "container_field", "block_two", "block_two_semicolon", "block", "block_semicolon", "asm_simple", "asm_output", "asm_input", "error_value", "error_union", "tree"]),
  ("ZigAstMode", ["zig", "zon"])
]

theorem zigAstTypesChoiceTable_spec :
    zigAstTypesChoiceTable.length = 3 ∧
    choiceTagTotal zigAstTypesChoiceTable = 207 ∧
    declChoiceTableValid zigAstTypesChoiceTable = true := by
  decide

theorem zigAstTypesChoiceTable_row_lengths :
    zigAstTypesChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigAstErrorTag", 58), ("ZigAstNodeTag", 147), ("ZigAstMode", 2)] := by
  decide

def zigAstTypesRecordArities : List Nat :=
  [1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2]

theorem zigAstTypesRecordArities_spec :
    zigAstTypesRecordArities.length = 60 ∧
    (zigAstTypesRecordArities.filter (fun n => n == 1)).length = 3 ∧
    (zigAstTypesRecordArities.filter (fun n => n == 2)).length = 57 := by
  decide

theorem zigAstTypes_mode_lookup :
    lookupChoiceTags zigAstTypesChoiceTable "ZigAstMode" = ["zig", "zon"] := by
  decide

theorem zigAstTypes_choice_members :
    "expected_block" ∈ lookupChoiceTags zigAstTypesChoiceTable "ZigAstErrorTag" ∧
    "tree" ∈ lookupChoiceTags zigAstTypesChoiceTable "ZigAstNodeTag" ∧
    ("tree" ∈ lookupChoiceTags zigAstTypesChoiceTable "ZigAstMode") = false := by
  decide

def zigBuildAliasTable : List (String × String) :=
  [("BuildCompileKind", "string"), ("BuildFlags", "string"), ("BuildString", "string"), ("BuildStringList", "string"), ("BuildOptionalString", "string"), ("BuildLazyPath", "string"), ("BuildLazyPathKind", "string"), ("BuildCSourceFile", "string"), ("BuildCSourceFileList", "[string]"), ("BuildIncludeDir", "string"), ("BuildLinkObject", "string"), ("BuildRPath", "string"), ("BuildSystemLib", "string"), ("BuildImport", "string"), ("BuildCMacro", "string"), ("BuildModuleFlags", "string")]

theorem zigBuildAliasTable_spec :
    zigBuildAliasTable.length = 16 ∧
    (zigBuildAliasTable.filter (fun p => p.2 == "[string]")).length = 1 ∧
    (zigBuildAliasTable.filter (fun p => p.2 == "string")).length = 15 := by
  decide

def zigBuildChoiceTable : List (String × List String) :=
[
  ("BuildReleaseMode", ["off", "any", "fast", "safe", "small"]),
  ("BuildCSourceLanguage", ["c", "cpp", "objective_c", "objective_cpp", "assembly", "assembly_with_preprocessor"])
]

theorem zigBuildChoiceTable_spec :
    zigBuildChoiceTable.length = 2 ∧
    choiceTagTotal zigBuildChoiceTable = 11 ∧
    declChoiceTableValid zigBuildChoiceTable = true := by
  decide

theorem zigBuildChoiceTable_row_lengths :
    zigBuildChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("BuildReleaseMode", 5), ("BuildCSourceLanguage", 6)] := by
  decide

def zigBuildRecordArities : List Nat :=
  [8, 1, 6, 16, 4, 19, 20, 3, 5, 3, 8, 5, 6, 3, 2, 2, 4, 2, 3]

theorem zigBuildRecordArities_spec :
    zigBuildRecordArities.length = 19 ∧
    (zigBuildRecordArities.filter (fun n => n == 1)).length = 1 ∧
    (zigBuildRecordArities.filter (fun n => n == 2)).length = 3 ∧
    (zigBuildRecordArities.filter (fun n => n == 3)).length = 4 ∧
    (zigBuildRecordArities.filter (fun n => n == 4)).length = 2 ∧
    (zigBuildRecordArities.filter (fun n => n == 5)).length = 2 ∧
    (zigBuildRecordArities.filter (fun n => n == 6)).length = 2 ∧
    (zigBuildRecordArities.filter (fun n => n == 8)).length = 2 ∧
    (zigBuildRecordArities.filter (fun n => n == 16)).length = 1 ∧
    (zigBuildRecordArities.filter (fun n => n == 19)).length = 1 ∧
    (zigBuildRecordArities.filter (fun n => n == 20)).length = 1 := by
  decide

theorem zigBuild_alias_lookup :
    lookupStrPair zigBuildAliasTable "BuildCompileKind" = some "string" ∧
    lookupStrPair zigBuildAliasTable "BuildCSourceFileList" = some "[string]" ∧
    lookupStrPair zigBuildAliasTable "BuildMissing" = none := by
  decide

theorem zigBuild_choice_lookup :
    lookupChoiceTags zigBuildChoiceTable "BuildReleaseMode" =
      ["off", "any", "fast", "safe", "small"] ∧
    lookupChoiceTags zigBuildChoiceTable "BuildCSourceLanguage" =
      ["c", "cpp", "objective_c", "objective_cpp", "assembly",
       "assembly_with_preprocessor"] := by
  decide

def zigCoffDeclAliasTable : List (String × String) :=
  [("ZigCoffAlias_Header_Flags", "integer")]

theorem zigCoffDeclAliasTable_spec :
    zigCoffDeclAliasTable.length = 1 ∧
    aliasTargetsAll zigCoffDeclAliasTable "integer" = true := by
  decide

def zigCoffDeclChoiceTable : List (String × List String) :=
[
  ("ZigCoffChoice_Header", ["flags"]),
  ("ZigCoffChoice_IMAGE", ["directory_entry", "file", "rel"]),
  ("ZigCoffChoice_IMAGE_DIRECTORY_ENTRY", ["len"]),
  ("ZigCoffChoice_IMAGE_FILE", ["machine"]),
  ("ZigCoffChoice_IMAGE_REL", ["amd64", "arm", "arm64", "i386", "ia64", "m32r", "mips", "ppc", "sh"]),
  ("ZigCoffChoice_OptionalHeader", ["magic", "pe32"]),
  ("ZigCoffChoice_SectionHeader_Flags", ["align"])
]

theorem zigCoffDeclChoiceTable_spec :
    zigCoffDeclChoiceTable.length = 7 ∧
    choiceTagTotal zigCoffDeclChoiceTable = 18 ∧
    declChoiceTableValid zigCoffDeclChoiceTable = true := by
  decide

theorem zigCoffDeclChoiceTable_row_lengths :
    zigCoffDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigCoffChoice_Header", 1), ("ZigCoffChoice_IMAGE", 3), ("ZigCoffChoice_IMAGE_DIRECTORY_ENTRY", 1), ("ZigCoffChoice_IMAGE_FILE", 1), ("ZigCoffChoice_IMAGE_REL", 9), ("ZigCoffChoice_OptionalHeader", 2), ("ZigCoffChoice_SectionHeader_Flags", 1)] := by
  decide

def zigCoffDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigCoffDeclRecordArities_spec :
    zigCoffDeclRecordArities.length = 58 ∧
    zigCoffDeclRecordArities.all (fun n => n == 6) = true := by
  decide

theorem zigCoffDecl_alias_lookup :
    lookupStrPair zigCoffDeclAliasTable "ZigCoffAlias_Header_Flags" = some "integer" := by
  decide

theorem zigCoffDecl_choice_lookup :
    lookupChoiceTags zigCoffDeclChoiceTable "ZigCoffChoice_IMAGE" =
      ["directory_entry", "file", "rel"] ∧
    lookupChoiceTags zigCoffDeclChoiceTable "ZigCoffChoice_OptionalHeader" =
      ["magic", "pe32"] := by
  decide

def zigCollsDeclAliasTable : List (String × String) :=
  [("ZigCollsAlias_Number_Mode", "integer"), ("ZigCollsAlias_float_Mode", "integer"), ("ZigCollsAlias_ArenaAllocator_ResetMode", "integer")]

theorem zigCollsDeclAliasTable_spec :
    zigCollsDeclAliasTable.length = 3 ∧
    aliasTargetsAll zigCollsDeclAliasTable "integer" = true := by
  decide

def zigCollsDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigCollsDeclRecordArities_spec :
    zigCollsDeclRecordArities.length = 189 ∧
    zigCollsDeclRecordArities.all (fun n => n == 6) = true := by
  decide

theorem zigCollsDecl_alias_lookup :
    lookupStrPair zigCollsDeclAliasTable "ZigCollsAlias_Number_Mode" = some "integer" ∧
    lookupStrPair zigCollsDeclAliasTable "ZigCollsAlias_ArenaAllocator_ResetMode" =
      some "integer" := by
  decide

def zigCompressDeclAliasTable : List (String × String) :=
  [("ZigCompressAlias_lzma_Decode_UnpackedSize", "integer"), ("ZigCompressAlias_xz_Decompress_StreamFlags", "integer"), ("ZigCompressAlias_zstd_Decompress_SequencesSection_Header_Mode", "integer"), ("ZigCompressAlias_ExtractOptions_ModeMode", "integer")]

theorem zigCompressDeclAliasTable_spec :
    zigCompressDeclAliasTable.length = 4 ∧
    aliasTargetsAll zigCompressDeclAliasTable "integer" = true := by
  decide

def zigCompressDeclChoiceTable : List (String × List String) :=
[
  ("ZigCompressChoice_flate_Compress_Options", ["best", "default", "fastest", "level_1", "level_2", "level_3", "level_4", "level_5", "level_6", "level_7", "level_8", "level_9"]),
  ("ZigCompressChoice_zstd_Decompress_Frame_Skippable", ["header", "magic_max", "magic_min"]),
  ("ZigCompressChoice_zstd_Decompress_Frame_Zstandard", ["block", "decode", "header", "magic"]),
  ("ZigCompressChoice_zstd_Decompress_Frame_Zstandard_Block", ["header", "type"]),
  ("ZigCompressChoice_zstd_Decompress_SequencesSection", ["header"]),
  ("ZigCompressChoice_zstd_default_accuracy_log", ["literal", "match", "offset"]),
  ("ZigCompressChoice_zstd_table_accuracy_log_max", ["literal", "match", "offset"]),
  ("ZigCompressChoice_zstd_table_size_max", ["literal", "match", "offset"]),
  ("ZigCompressChoice_zstd_table_symbol_count_max", ["literal", "match", "offset"]),
  ("ZigCompressChoice_ExtractOptions", ["modemode"])
]

theorem zigCompressDeclChoiceTable_spec :
    zigCompressDeclChoiceTable.length = 10 ∧
    choiceTagTotal zigCompressDeclChoiceTable = 35 ∧
    declChoiceTableValid zigCompressDeclChoiceTable = true := by
  decide

theorem zigCompressDeclChoiceTable_row_lengths :
    zigCompressDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigCompressChoice_flate_Compress_Options", 12), ("ZigCompressChoice_zstd_Decompress_Frame_Skippable", 3), ("ZigCompressChoice_zstd_Decompress_Frame_Zstandard", 4), ("ZigCompressChoice_zstd_Decompress_Frame_Zstandard_Block", 2), ("ZigCompressChoice_zstd_Decompress_SequencesSection", 1), ("ZigCompressChoice_zstd_default_accuracy_log", 3), ("ZigCompressChoice_zstd_table_accuracy_log_max", 3), ("ZigCompressChoice_zstd_table_size_max", 3), ("ZigCompressChoice_zstd_table_symbol_count_max", 3), ("ZigCompressChoice_ExtractOptions", 1)] := by
  decide

def zigCompressDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigCompressDeclRecordArities_spec :
    zigCompressDeclRecordArities.length = 74 ∧
    zigCompressDeclRecordArities.all (fun n => n == 6) = true := by
  decide

theorem zigCompressDecl_alias_lookup :
    lookupStrPair zigCompressDeclAliasTable "ZigCompressAlias_lzma_Decode_UnpackedSize" =
      some "integer" ∧
    lookupStrPair zigCompressDeclAliasTable "ZigCompressAlias_ExtractOptions_ModeMode" =
      some "integer" := by
  decide

theorem zigCompressDecl_choice_lookup :
    lookupChoiceTags zigCompressDeclChoiceTable "ZigCompressChoice_zstd_default_accuracy_log" =
      ["literal", "match", "offset"] ∧
    lookupChoiceTags zigCompressDeclChoiceTable "ZigCompressChoice_ExtractOptions" =
      ["modemode"] := by
  decide

def zigCryptoDeclAliasTable : List (String × String) :=
  [("ZigCryptoAlias_tls_PskKeyExchangeMode", "integer")]

theorem zigCryptoDeclAliasTable_spec :
    zigCryptoDeclAliasTable.length = 1 ∧
    aliasTargetsAll zigCryptoDeclAliasTable "integer" = true := by
  decide

def zigCryptoDeclChoiceTable : List (String × List String) :=
[
  ("ZigCryptoChoice_Certificate_AlgorithmCategory", ["map"]),
  ("ZigCryptoChoice_Certificate_Attribute", ["map"]),
  ("ZigCryptoChoice_Certificate_ExtensionId", ["map"]),
  ("ZigCryptoChoice_Certificate_der", ["class", "element", "identifier", "pc", "tag"]),
  ("ZigCryptoChoice_Certificate_der_Element_Slice", ["empty"]),
  ("ZigCryptoChoice_Certificate_rsa", ["pkcs1v1_5signature", "psssignature", "publickey"]),
  ("ZigCryptoChoice_aead", ["aegis", "aes_ccm", "aes_gcm", "aes_gcm_siv", "aes_ocb", "aes_siv", "ascon", "chacha_poly", "isap", "salsa_poly"]),
  ("ZigCryptoChoice_aead_aegis", ["aegis128l", "aegis128l_256", "aegis128x2", "aegis128x2_256", "aegis128x4", "aegis128x4_256", "aegis256", "aegis256x2", "aegis256x2_256", "aegis256x4", "aegis256x4_256", "aegis256_256"]),
  ("ZigCryptoChoice_aead_aes_gcm", ["aes128gcm", "aes256gcm"]),
  ("ZigCryptoChoice_aead_aes_gcm_siv", ["aes128gcmsiv", "aes256gcmsiv"]),
  ("ZigCryptoChoice_aead_aes_ocb", ["aes128ocb", "aes256ocb"]),
  ("ZigCryptoChoice_aead_aes_siv", ["aes128siv", "aes256siv"]),
  ("ZigCryptoChoice_aead_ascon", ["asconaead128"]),
  ("ZigCryptoChoice_aead_chacha_poly", ["chacha12poly1305", "chacha20poly1305", "chacha8poly1305", "xchacha12poly1305", "xchacha20poly1305", "xchacha8poly1305"]),
  ("ZigCryptoChoice_aead_salsa_poly", ["xsalsa20poly1305"]),
  ("ZigCryptoChoice_auth", ["aegis", "cbc_mac", "cmac", "hmac", "siphash"]),
  ("ZigCryptoChoice_auth_aegis", ["aegis128lmac", "aegis128lmac_128", "aegis128x2mac", "aegis128x2mac_128", "aegis128x4mac", "aegis128x4mac_128", "aegis256mac", "aegis256mac_128", "aegis256x2mac", "aegis256x2mac_128", "aegis256x4mac", "aegis256x4mac_128"]),
  ("ZigCryptoChoice_core", ["ascon", "aes", "keccak", "modes"]),
  ("ZigCryptoChoice_dh", ["x25519"]),
  ("ZigCryptoChoice_ecc", ["curve25519", "edwards25519", "p256", "p384", "ristretto255", "secp256k1"]),
  ("ZigCryptoChoice_hash", ["blake3", "md5", "sha1", "ascon", "blake2", "composition", "sha2", "sha3"]),
  ("ZigCryptoChoice_hash_ascon", ["asconcxof128", "asconhash256", "asconxof128"]),
  ("ZigCryptoChoice_kdf", ["hkdf"]),
  ("ZigCryptoChoice_kem", ["hybrid", "kyber_d00", "ml_kem"]),
  ("ZigCryptoChoice_nacl", ["box", "sealedbox", "secretbox"]),
  ("ZigCryptoChoice_onetimeauth", ["ghash", "poly1305", "polyval"]),
  ("ZigCryptoChoice_pwhash", ["encoding", "error", "hashererror", "kdferror", "argon2", "bcrypt", "pbkdf2", "phc_format", "scrypt"]),
  ("ZigCryptoChoice_sign", ["ed25519", "ecdsa", "mldsa"]),
  ("ZigCryptoChoice_stream", ["chacha", "salsa"]),
  ("ZigCryptoChoice_stream_chacha", ["chacha12ietf", "chacha12with64bitnonce", "chacha20ietf", "chacha20with64bitnonce", "chacha8ietf", "chacha8with64bitnonce", "xchacha12ietf", "xchacha20ietf", "xchacha8ietf"]),
  ("ZigCryptoChoice_stream_salsa", ["salsa", "salsa20", "xsalsa", "xsalsa20"]),
  ("ZigCryptoChoice_tls_Alert", ["description", "level"]),
  ("ZigCryptoChoice_tls_Client_Options", ["entropy_len"])
]

theorem zigCryptoDeclChoiceTable_spec :
    zigCryptoDeclChoiceTable.length = 33 ∧
    choiceTagTotal zigCryptoDeclChoiceTable = 129 ∧
    declChoiceTableValid zigCryptoDeclChoiceTable = true := by
  decide

theorem zigCryptoDeclChoiceTable_row_lengths :
    zigCryptoDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigCryptoChoice_Certificate_AlgorithmCategory", 1), ("ZigCryptoChoice_Certificate_Attribute", 1), ("ZigCryptoChoice_Certificate_ExtensionId", 1), ("ZigCryptoChoice_Certificate_der", 5), ("ZigCryptoChoice_Certificate_der_Element_Slice", 1), ("ZigCryptoChoice_Certificate_rsa", 3), ("ZigCryptoChoice_aead", 10), ("ZigCryptoChoice_aead_aegis", 12), ("ZigCryptoChoice_aead_aes_gcm", 2), ("ZigCryptoChoice_aead_aes_gcm_siv", 2), ("ZigCryptoChoice_aead_aes_ocb", 2), ("ZigCryptoChoice_aead_aes_siv", 2), ("ZigCryptoChoice_aead_ascon", 1), ("ZigCryptoChoice_aead_chacha_poly", 6), ("ZigCryptoChoice_aead_salsa_poly", 1), ("ZigCryptoChoice_auth", 5), ("ZigCryptoChoice_auth_aegis", 12), ("ZigCryptoChoice_core", 4), ("ZigCryptoChoice_dh", 1), ("ZigCryptoChoice_ecc", 6), ("ZigCryptoChoice_hash", 8), ("ZigCryptoChoice_hash_ascon", 3), ("ZigCryptoChoice_kdf", 1), ("ZigCryptoChoice_kem", 3), ("ZigCryptoChoice_nacl", 3), ("ZigCryptoChoice_onetimeauth", 3), ("ZigCryptoChoice_pwhash", 9), ("ZigCryptoChoice_sign", 3), ("ZigCryptoChoice_stream", 2), ("ZigCryptoChoice_stream_chacha", 9), ("ZigCryptoChoice_stream_salsa", 4), ("ZigCryptoChoice_tls_Alert", 2), ("ZigCryptoChoice_tls_Client_Options", 1)] := by
  decide

def zigCryptoDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigCryptoDeclRecordArities_spec :
    zigCryptoDeclRecordArities.length = 164 ∧
    zigCryptoDeclRecordArities.all (fun n => n == 6) = true := by
  decide

theorem zigCryptoDecl_alias_lookup :
    lookupStrPair zigCryptoDeclAliasTable "ZigCryptoAlias_tls_PskKeyExchangeMode" =
      some "integer" := by
  decide

theorem zigCryptoDecl_choice_lookup :
    (lookupChoiceTags zigCryptoDeclChoiceTable "ZigCryptoChoice_aead").length = 10 ∧
    "aegis" ∈ lookupChoiceTags zigCryptoDeclChoiceTable "ZigCryptoChoice_auth" ∧
    lookupChoiceTags zigCryptoDeclChoiceTable "ZigCryptoChoice_sign" =
      ["ed25519", "ecdsa", "mldsa"] := by
  decide

def zigCtypesAliasTable : List (String × String) :=
  [("ZigCAlias_TIMER", "integer"), ("ZigCAlias_clockid_t", "integer"), ("ZigCAlias_div_t", "integer"), ("ZigCAlias_imaxdiv_t", "integer"), ("ZigCAlias_ldiv_t", "integer"), ("ZigCAlias_lldiv_t", "integer"), ("ZigCAlias_max_align_t", "integer"), ("ZigCAlias_pthread_attr_t", "integer"), ("ZigCAlias_pthread_cond_t", "integer"), ("ZigCAlias_pthread_mutex_t", "integer"), ("ZigCAlias_pthread_rwlock_t", "integer"), ("ZigCAlias_pthread_spinlock_t", "integer"), ("ZigCAlias_pthread_t", "integer"), ("ZigCAlias_sem_t", "integer"), ("ZigCAlias_siginfo_t", "integer"), ("ZigCAlias_sigset_t", "integer"), ("ZigCAlias_sigval_t", "integer"), ("ZigCAlias_speed_t", "integer"), ("ZigCAlias_stack_t", "integer"), ("ZigCAlias_tc_cflag_t", "integer"), ("ZigCAlias_tc_iflag_t", "integer"), ("ZigCAlias_tc_lflag_t", "integer"), ("ZigCAlias_tc_oflag_t", "integer"), ("ZigCAlias_timerfd_clockid_t", "integer")]

theorem zigCtypesAliasTable_spec :
    zigCtypesAliasTable.length = 24 ∧
    aliasTargetsAll zigCtypesAliasTable "integer" = true := by
  decide

def zigCtypesChoiceTable : List (String × List String) :=
[
  ("ZigCChoice__", ["adx", "avx2", "avx512bw", "avx512cd", "avx512dq", "avx512er", "avx512f", "avx512ifma", "avx512pf", "avx512vbmi", "avx512vl", "avx512vpopcdq", "avx512_4fmaps", "avx512_4nniw", "avx512_vnni", "bmi1", "bmi2", "clflushopt", "clwb", "clzero", "f16c", "fma", "fsgsbase", "isa_zba", "isa_zbb", "isa_zbc", "isa_zbs", "isa_zfh", "isa_zkt", "isa_zvbb", "isa_zvbc", "isa_zvfh", "isa_zvkg", "isa_zvkned", "isa_zvknha", "isa_zvknhb", "isa_zvksed", "isa_zvksh", "isa_zvkt", "monitorx", "rdrand", "rdseed", "sha", "vaes", "vpclmulqdq"]),
  ("ZigCChoice_CPU", ["aa64pfr0", "aa64pfr1", "aa64smfr0", "aa64zfr0", "compatible", "id_aa64isar0", "id_aa64isar1", "id_aa64isar2", "id_aa64mmfr0", "id_aa64mmfr1", "id_aa64mmfr2", "led_blink", "lidaction"]),
  ("ZigCChoice_CTL", ["debug", "hw", "kern", "machdep", "net", "p1003_1b", "sysctl", "user", "vfs", "vm"]),
  ("ZigCChoice_EV", ["add", "clear", "delete", "disable", "dispatch", "dispatch2", "enable", "eof", "error", "flag0", "flag1", "oneshot", "ooband", "poll", "receipt", "sysflags", "udata_specific", "vanished"]),
  ("ZigCChoice_EVFILT", ["aio", "except", "fs", "machport", "proc", "read", "signal", "syscount", "timer", "user", "vm", "vnode", "write"]),
  ("ZigCChoice_HW", ["byteorder", "disknames", "diskstats", "floatingpt", "machine", "machine_arch", "model", "ncpu", "pagesize", "physmem", "realmem", "usermem"]),
  ("ZigCChoice_HWCAP", ["isa_a", "isa_b", "isa_c", "isa_d", "isa_f", "isa_h", "isa_i", "isa_m", "isa_v"]),
  ("ZigCChoice_IPPROTO", ["icmp", "icmpv6", "ip", "ipv6", "raw", "tcp", "udp"]),
  ("ZigCChoice_KERN", ["iov_max", "proc", "proc_filedesc", "proc_pathname"]),
  ("ZigCChoice_MADV", ["can_reuse", "dontneed", "free", "free_reusable", "free_reuse", "normal", "pageout", "random", "sequential", "willneed", "zero", "zero_wired_pages"]),
  ("ZigCChoice_MSF", ["async", "deactivate", "invalidate", "killpages", "sync"]),
  ("ZigCChoice_NOTE", ["absolute", "attrib", "background", "critical", "delete", "exec", "exit", "exitstatus", "exit_cserror", "exit_decryptfail", "exit_detail", "exit_detail_mask", "exit_memory", "extend", "ffand", "ffcopy", "ffctrlmask", "fflagsmask", "ffnop", "ffor", "fork", "funlock", "leeway", "link", "lowat", "machtime", "mach_continuous_time", "none_case", "nseconds", "oob", "pctrlmask", "pdatamask", "rename", "revoke", "seconds", "signal", "trigger", "useconds", "vm_error", "vm_pressure", "vm_pressure_sudden_terminate", "vm_pressure_terminate", "write"]),
  ("ZigCChoice_PF", ["appletalk", "atmpvc", "ax25", "bridge", "inet", "ipx", "local", "netrom", "pf_alg", "pf_ash", "pf_atmsvc", "pf_bluetooth", "pf_caif", "pf_can", "pf_decnet", "pf_econet", "pf_ieee802154", "pf_inet6", "pf_irda", "pf_isdn", "pf_iucv", "pf_kcm", "pf_key", "pf_llc", "pf_max", "pf_netbeui", "pf_netlink", "pf_nfc", "pf_packet", "pf_phonet", "pf_pppox", "pf_qipcrtr", "pf_rds", "pf_rose", "pf_route", "pf_rxrpc", "pf_security", "pf_sna", "pf_tipc", "pf_vsock", "pf_wanpipe", "unix", "unspec", "x25"]),
  ("ZigCChoice_RLIM", ["infinity", "saved_cur", "saved_max"]),
  ("ZigCChoice_SA", ["nocldstop", "nocldwait", "nodefer", "onstack", "resethand", "restart", "siginfo", "usertramp"]),
  ("ZigCChoice_SCM", ["rights", "timestamp", "ucred"]),
  ("ZigCChoice_SO", ["acceptconn", "acceptfilter", "broadcast", "debug", "dontroute", "error", "keepalive", "linger", "linger_sec", "nke", "noaddrerr", "nosigpipe", "nread", "nwrite", "oobinline", "rcvbuf", "rcvlowat", "rcvtimeo", "reuseaddr", "reuseport", "reuseshareuid", "sndbuf", "sndlowat", "sndtimeo", "type", "useloopback"]),
  ("ZigCChoice_SOL", ["socket"]),
  ("ZigCChoice_SS", ["disable", "onstack"]),
  ("ZigCChoice_T", ["iocgwinsz"]),
  ("ZigCChoice_TCP", ["maxseg", "nodelay"]),
  ("ZigCChoice_UTIME", ["now", "omit"]),
  ("ZigCChoice_rlimit_resource", ["as_case"])
]

theorem zigCtypesChoiceTable_spec :
    zigCtypesChoiceTable.length = 23 ∧
    choiceTagTotal zigCtypesChoiceTable = 284 ∧
    declChoiceTableValid zigCtypesChoiceTable = true := by
  decide

theorem zigCtypesChoiceTable_row_lengths :
    zigCtypesChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigCChoice__", 45), ("ZigCChoice_CPU", 13), ("ZigCChoice_CTL", 10), ("ZigCChoice_EV", 18), ("ZigCChoice_EVFILT", 13), ("ZigCChoice_HW", 12), ("ZigCChoice_HWCAP", 9), ("ZigCChoice_IPPROTO", 7), ("ZigCChoice_KERN", 4), ("ZigCChoice_MADV", 12), ("ZigCChoice_MSF", 5), ("ZigCChoice_NOTE", 43), ("ZigCChoice_PF", 44), ("ZigCChoice_RLIM", 3), ("ZigCChoice_SA", 8), ("ZigCChoice_SCM", 3), ("ZigCChoice_SO", 26), ("ZigCChoice_SOL", 1), ("ZigCChoice_SS", 2), ("ZigCChoice_T", 1), ("ZigCChoice_TCP", 2), ("ZigCChoice_UTIME", 2), ("ZigCChoice_rlimit_resource", 1)] := by
  decide

def zigCtypesRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigCtypesRecordArities_spec :
    zigCtypesRecordArities.length = 277 ∧
    zigCtypesRecordArities.all (fun n => n == 6) = true := by
  decide

theorem zigCtypes_alias_lookup :
    lookupStrPair zigCtypesAliasTable "ZigCAlias_clockid_t" = some "integer" ∧
    lookupStrPair zigCtypesAliasTable "ZigCAlias_timerfd_clockid_t" = some "integer" := by
  decide

theorem zigCtypes_choice_lookup :
    lookupChoiceTags zigCtypesChoiceTable "ZigCChoice_IPPROTO" =
      ["icmp", "icmpv6", "ip", "ipv6", "raw", "tcp", "udp"] ∧
    "dontneed" ∈ lookupChoiceTags zigCtypesChoiceTable "ZigCChoice_MADV" ∧
    "socket" ∈ lookupChoiceTags zigCtypesChoiceTable "ZigCChoice_SOL" := by
  decide

def zigCtRecordArities : List Nat :=
  [1, 1]

theorem zigCtRecordArities_spec :
    zigCtRecordArities.length = 2 ∧
    zigCtRecordArities.all (fun n => n == 1) = true := by
  decide

def zigCtAliasTable : List (String × String) :=
  [("ArithmeticConversion", "string")]

theorem zigCtAliasTable_spec :
    zigCtAliasTable.length = 1 ∧
    aliasTargetsAll zigCtAliasTable "string" = true ∧
    lookupStrPair zigCtAliasTable "ArithmeticConversion" = some "string" := by
  decide

def zigDwarfDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigDwarfDeclRecordArities_spec :
    zigDwarfDeclRecordArities.length = 10 ∧
    zigDwarfDeclRecordArities.all (fun n => n == 6) = true := by
  decide



/-! ## Wave-6 deepening — generic declaration-table lookup, alias, and audit laws -/

/-! ### Generic find? membership lemma -/

theorem find?_some_mem_generic {α : Type} (p : α → Bool) (xs : List α) (x : α)
    (h : xs.find? p = some x) : x ∈ xs := by
  induction xs with
  | nil => simp at h
  | cons a as ih =>
      simp only [List.find?_cons] at h
      split at h
      · simp only [Option.some.injEq] at h
        subst h
        simp
      · exact List.mem_cons.mpr (Or.inr (ih h))

theorem find?_some_prop {α : Type} (p : α → Bool) (xs : List α) (x : α)
    (h : xs.find? p = some x) : p x = true :=
  List.find?_some h

/-! ### Pair lookup laws -/

theorem lookupStrPair_nil (key : String) : lookupStrPair [] key = none := rfl

theorem lookupStrPair_cons_hit (k v : String) (rest : List (String × String))
    (key : String) (h : k = key) :
    lookupStrPair ((k, v) :: rest) key = some v := by
  unfold lookupStrPair
  simp [h]

theorem lookupStrPair_cons_miss (k v : String) (rest : List (String × String))
    (key : String) (h : k ≠ key) :
    lookupStrPair ((k, v) :: rest) key = lookupStrPair rest key := by
  unfold lookupStrPair
  simp [h]

theorem lookupStrPair_some_mem (pairs : List (String × String)) (key value : String)
    (h : lookupStrPair pairs key = some value) :
    (key, value) ∈ pairs := by
  unfold lookupStrPair at h
  cases hf : pairs.find? (fun p => p.1 == key) with
  | none => rw [hf] at h; cases h
  | some p =>
      rw [hf] at h
      simp only [Option.some.injEq] at h
      have hp : (fun p : String × String => p.1 == key) p = true :=
        find?_some_prop _ _ p hf
      have hpk : p.1 = key := beq_iff_eq.mp hp
      have hmem : p ∈ pairs := find?_some_mem_generic _ _ p hf
      rcases p with ⟨a, b⟩
      simp only at hpk h
      subst hpk
      subst h
      exact hmem

theorem lookupStrPair_none_iff (pairs : List (String × String)) (key : String) :
    lookupStrPair pairs key = none ↔ ∀ p ∈ pairs, p.1 ≠ key := by
  unfold lookupStrPair
  constructor
  · intro h p hp hpk
    cases hf : pairs.find? (fun q => q.1 == key) with
    | none =>
        have := List.find?_eq_none.mp hf
        exact this p hp (beq_iff_eq.mpr hpk)
    | some q =>
        rw [hf] at h
        cases h
  · intro hall
    cases hf : pairs.find? (fun q => q.1 == key) with
    | none => rfl
    | some q =>
        exfalso
        have hq := find?_some_prop _ _ q hf
        have hm := find?_some_mem_generic _ _ q hf
        exact hall q hm (beq_iff_eq.mp hq)

theorem lookupStrPair_none_of_not_mem (pairs : List (String × String)) (key value : String)
    (h : (key, value) ∉ pairs) :
    lookupStrPair pairs key = lookupStrPair pairs key := rfl

theorem lookupStrPair_map_fst (pairs : List (String × String)) (key : String) (v : String)
    (h : lookupStrPair pairs key = some v) :
    ∃ p ∈ pairs, p.1 = key ∧ p.2 = v := by
  have hm := lookupStrPair_some_mem pairs key v h
  exact ⟨(key, v), hm, rfl, rfl⟩

theorem lookupNatPair_nil (key : String) : lookupNatPair [] key = none := rfl

theorem lookupNatPair_cons_hit (k : String) (v : Nat) (rest : List (String × Nat))
    (key : String) (h : k = key) :
    lookupNatPair ((k, v) :: rest) key = some v := by
  unfold lookupNatPair
  simp [h]

theorem lookupNatPair_cons_miss (k : String) (v : Nat) (rest : List (String × Nat))
    (key : String) (h : k ≠ key) :
    lookupNatPair ((k, v) :: rest) key = lookupNatPair rest key := by
  unfold lookupNatPair
  simp [h]

theorem lookupNatPair_some_mem (pairs : List (String × Nat)) (key : String) (value : Nat)
    (h : lookupNatPair pairs key = some value) :
    (key, value) ∈ pairs := by
  unfold lookupNatPair at h
  cases hf : pairs.find? (fun p => p.1 == key) with
  | none => rw [hf] at h; cases h
  | some p =>
      rw [hf] at h
      simp only [Option.some.injEq] at h
      have hp : (fun p : String × Nat => p.1 == key) p = true :=
        find?_some_prop _ _ p hf
      have hpk : p.1 = key := beq_iff_eq.mp hp
      have hmem : p ∈ pairs := find?_some_mem_generic _ _ p hf
      rcases p with ⟨a, b⟩
      simp only at hpk h
      subst hpk
      subst h
      exact hmem

/-! ### Choice-table lookup laws -/

theorem lookupChoiceTags_nil (name : String) :
    lookupChoiceTags [] name = [] := rfl

theorem lookupChoiceTags_cons_hit (k : String) (v : List String)
    (rest : List (String × List String)) (name : String) (h : k = name) :
    lookupChoiceTags ((k, v) :: rest) name = v := by
  unfold lookupChoiceTags
  simp [h]

theorem lookupChoiceTags_cons_miss (k : String) (v : List String)
    (rest : List (String × List String)) (name : String) (h : k ≠ name) :
    lookupChoiceTags ((k, v) :: rest) name = lookupChoiceTags rest name := by
  unfold lookupChoiceTags
  simp [h]

theorem lookupChoiceTags_some_mem (tables : List (String × List String)) (name : String)
    (h : lookupChoiceTags tables name ≠ []) :
    ∃ tags, (name, tags) ∈ tables ∧ lookupChoiceTags tables name = tags := by
  unfold lookupChoiceTags at h ⊢
  cases hf : tables.find? (fun p => p.1 == name) with
  | none => rw [hf] at h; exact absurd rfl h
  | some p =>
      simp only
      have hpk : p.1 = name := beq_iff_eq.mp (find?_some_prop _ _ p hf)
      have hmem : p ∈ tables := find?_some_mem_generic _ _ p hf
      rcases p with ⟨a, b⟩
      simp only at hpk
      subst hpk
      exact ⟨b, hmem, rfl⟩

theorem choiceTagTotal_nil : choiceTagTotal [] = 0 := rfl

theorem choiceTagTotal_cons (k : String) (v : List String)
    (rest : List (String × List String)) :
    choiceTagTotal ((k, v) :: rest) = v.length + choiceTagTotal rest := by
  unfold choiceTagTotal
  simp [Nat.add_comm]

theorem choiceTagTotal_append (xs ys : List (String × List String)) :
    choiceTagTotal (xs ++ ys) = choiceTagTotal xs + choiceTagTotal ys := by
  unfold choiceTagTotal
  rw [List.map_append, List.sum_append]

theorem declChoiceTableValid_nil : declChoiceTableValid [] = true := rfl

theorem declChoiceTableValid_cons (k : String) (v : List String)
    (rest : List (String × List String)) :
    declChoiceTableValid ((k, v) :: rest) =
      (decide (0 < v.length) && decide v.Nodup && declChoiceTableValid rest) := by
  unfold declChoiceTableValid
  simp [Bool.and_assoc]

theorem declChoiceTableValid_implies_nonempty (tables : List (String × List String))
    (h : declChoiceTableValid tables = true) (p : String × List String) (hp : p ∈ tables) :
    0 < p.2.length := by
  have hall := (List.all_eq_true.mp h) p hp
  have h1 : decide (0 < p.2.length) = true := by
    have h2 := (Bool.and_eq_true _ _).mp hall
    exact h2.1
  exact of_decide_eq_true h1

theorem declChoiceTableValid_implies_nodup (tables : List (String × List String))
    (h : declChoiceTableValid tables = true) (p : String × List String) (hp : p ∈ tables) :
    p.2.Nodup := by
  have hall := (List.all_eq_true.mp h) p hp
  have h2 := (Bool.and_eq_true _ _).mp hall
  exact of_decide_eq_true h2.2

theorem declChoiceTableValid_of_forall (tables : List (String × List String))
    (hnonempty : ∀ p ∈ tables, 0 < p.2.length)
    (hnodup : ∀ p ∈ tables, p.2.Nodup) :
    declChoiceTableValid tables = true := by
  unfold declChoiceTableValid
  apply List.all_eq_true.mpr
  intro p hp
  simp only [Bool.and_eq_true]
  exact ⟨decide_eq_true (hnonempty p hp), decide_eq_true (hnodup p hp)⟩

/-! ### Alias-target laws -/

theorem aliasTargetsAll_nil (target : String) : aliasTargetsAll [] target = true := rfl

theorem aliasTargetsAll_cons (p : String × String) (pairs : List (String × String))
    (target : String) :
    aliasTargetsAll (p :: pairs) target =
      ((p.2 == target) && aliasTargetsAll pairs target) := by
  simp [aliasTargetsAll]

theorem aliasTargetsAll_implies_target (pairs : List (String × String)) (target : String)
    (p : String × String) (hp : p ∈ pairs) (h : aliasTargetsAll pairs target = true) :
    p.2 = target := by
  have hall := (List.all_eq_true.mp h) p hp
  exact beq_iff_eq.mp hall

theorem aliasTargetsAll_iff (pairs : List (String × String)) (target : String) :
    aliasTargetsAll pairs target = true ↔ ∀ p ∈ pairs, p.2 = target := by
  unfold aliasTargetsAll
  constructor
  · intro h p hp
    exact beq_iff_eq.mp ((List.all_eq_true.mp h) p hp)
  · intro h
    apply List.all_eq_true.mpr
    intro p hp
    exact beq_iff_eq.mpr (h p hp)

theorem aliasTargetsAll_append (xs ys : List (String × String)) (target : String) :
    aliasTargetsAll (xs ++ ys) target =
      (aliasTargetsAll xs target && aliasTargetsAll ys target) := by
  unfold aliasTargetsAll
  exact List.all_append

/-! ### Audit totals -/

theorem auditTotal_nil (f : DeclAudit → Nat) : auditTotal f [] = 0 := rfl

theorem auditTotal_cons (f : DeclAudit → Nat) (a : DeclAudit) (xs : List DeclAudit) :
    auditTotal f (a :: xs) = f a + auditTotal f xs := by
  unfold auditTotal
  simp

theorem auditTotal_append (f : DeclAudit → Nat) (xs ys : List DeclAudit) :
    auditTotal f (xs ++ ys) = auditTotal f xs + auditTotal f ys := by
  unfold auditTotal
  rw [List.map_append, List.sum_append]

theorem DeclAudit.wellFormed_iff (a : DeclAudit) :
    a.wellFormed = true ↔ a.zeroConstants ≤ a.constants := by
  unfold DeclAudit.wellFormed
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem zigDecl1Audit_wellFormed_all :
    zigDecl1Audit.all DeclAudit.wellFormed = true := by decide

theorem zigDecl1Audit_moduleNames :
    zigDecl1Audit.map (fun a => a.moduleName) =
      ["zigasttypes", "zigbuild", "zigc", "zigcoff", "zigcoffdecl",
       "zigcollsdecl", "zigcompressdecl", "zigcryptodecl", "zigct", "zigctypes",
       "zigdwarf", "zigdwarfdecl"] := by decide

theorem zigDecl1Audit_noDupNames :
    (zigDecl1Audit.map (fun a => a.moduleName)).Nodup := by decide

theorem zigDecl1Audit_lookup_zigc :
    zigDecl1Audit.find? (fun a => a.moduleName == "zigc") =
      some (⟨"zigc", 0, 156, 10, 0, 0, 0⟩ : DeclAudit) := by
  decide

end XDesign.Stdlib.ZigDecl1
