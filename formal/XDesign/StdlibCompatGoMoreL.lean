/-
  XDesign.Stdlib.CompatGoMoreL
  ----------------------------
  Additional Lean 4 contract models for pure pattern-inspection helpers in the
  Go regexp compatibility module `stdlib/ext/compat-go/goregexp.x`:

  * subexpression counting and names (`goregexp_num_subexp`,
    `goregexp_subexp_names`, `goregexp_subexp_index`);
  * wrapper identity/text accessors (`goregexp_string`, `copy`, `longest`,
    `marshal_text`, `append_text`);
  * literal-prefix scanning (`goregexp_literal_prefix` meta-character set,
    completeness and prefix properties).

  Earlier ledgers inspected: `StdlibRegexp*`/`StdlibText2`/`StdlibLangDataMore`
  and `StdlibCompatGoMore` through `CompatGoMoreK`
  (`ProofLedgerCompatGoMoreK.md`).

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatGoMoreL

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace GoRegexpMoreL

structure GRx where
  pattern : List Nat
  deriving DecidableEq

def gRxNumSubexpAux (escaped inClass : Bool) : List Nat → Nat
  | [] => 0
  | c :: cs =>
      if escaped then gRxNumSubexpAux false inClass cs
      else if c = 92 then gRxNumSubexpAux true inClass cs
      else if inClass then
        if c = 93 then gRxNumSubexpAux false false cs
        else gRxNumSubexpAux false true cs
      else if c = 91 then gRxNumSubexpAux false true cs
      else if c = 40 then
        if cs.head? = some 63 then gRxNumSubexpAux false inClass cs
        else 1 + gRxNumSubexpAux false inClass cs
      else gRxNumSubexpAux false inClass cs

def gRxNumSubexp (p : List Nat) : Nat := gRxNumSubexpAux false false p

def gRxSubexpNames (p : List Nat) : List (List Nat) :=
  List.replicate (gRxNumSubexp p + 1) []

def gRxSubexpIndex (name : List Nat) : Int :=
  if name = [] then 0 else -1

def gRxString (r : GRx) : List Nat := r.pattern

def gRxCopy (r : GRx) : GRx := r

def gRxLongest (r : GRx) : GRx := r

def gRxMarshalText (r : GRx) : List Nat := r.pattern

def gRxAppendText (r : GRx) (text : List Nat) : List Nat := text ++ gRxString r

def gRxIsMeta (c : Nat) : Bool :=
  decide (c = 46 ∨ c = 43 ∨ c = 42 ∨ c = 63 ∨ c = 40 ∨ c = 41 ∨ c = 124 ∨
    c = 91 ∨ c = 93 ∨ c = 123 ∨ c = 125 ∨ c = 94 ∨ c = 36 ∨ c = 92)

def gRxLiteralPrefixAux : List Nat → List Nat × Bool
  | [] => ([], true)
  | c :: cs =>
      if gRxIsMeta c then ([], false)
      else
        let p := gRxLiteralPrefixAux cs
        (c :: p.1, p.2)

def gRxLiteralPrefix (p : List Nat) : List Nat × Bool := gRxLiteralPrefixAux p

theorem goregexp_num_subexp_examples :
    gRxNumSubexp [] = 0 ∧
    gRxNumSubexp (strC "abc") = 0 ∧
    gRxNumSubexp (strC "(a)") = 1 ∧
    gRxNumSubexp (strC "(a)(b)") = 2 ∧
    gRxNumSubexp (strC "(?:a)") = 0 ∧
    gRxNumSubexp (strC "(a(b))") = 2 ∧
    gRxNumSubexp (strC "[()]") = 0 ∧
    gRxNumSubexp (strC "([a])") = 1 ∧
    gRxNumSubexp (strC "[()](x)") = 1 ∧
    gRxNumSubexp [92, 40] = 0 ∧
    gRxNumSubexp [92, 92, 40] = 1 ∧
    gRxNumSubexp [40, 63, 40, 41] = 1 ∧
    gRxNumSubexp [40, 63, 80, 60, 120, 62, 97, 41, 40, 98, 41] = 1 := by decide

theorem goregexp_subexp_names_length (p : List Nat) :
    (gRxSubexpNames p).length = gRxNumSubexp p + 1 := by
  simp [gRxSubexpNames]

theorem goregexp_subexp_names_mem (p : List Nat) (x : List Nat) :
    x ∈ gRxSubexpNames p ↔ x = [] ∧ gRxNumSubexp p + 1 ≠ 0 := by
  simp [gRxSubexpNames, List.mem_replicate]

theorem goregexp_subexp_names_examples :
    gRxSubexpNames (strC "abc") = [[]] ∧
    gRxSubexpNames (strC "(a)") = [[], []] ∧
    gRxSubexpNames [] = [[]] := by decide

theorem goregexp_subexp_index_contract (name : List Nat) :
    gRxSubexpIndex name = 0 ↔ name = [] := by
  unfold gRxSubexpIndex
  by_cases h : name = []
  · simp [h]
  · simp [h]

theorem goregexp_subexp_index_examples :
    gRxSubexpIndex [] = 0 ∧
    gRxSubexpIndex (strC "name") = -1 ∧
    gRxSubexpIndex (strC "1") = -1 := by decide

theorem goregexp_string_copy_longest_contract (r : GRx) :
    gRxString r = r.pattern ∧ gRxCopy r = r ∧ gRxLongest r = r ∧
      gRxMarshalText r = r.pattern := by
  simp [gRxString, gRxCopy, gRxLongest, gRxMarshalText]

theorem goregexp_append_text_contract (r : GRx) (text : List Nat) :
    gRxAppendText r text = text ++ r.pattern ∧
    (gRxAppendText r text).length = text.length + r.pattern.length := by
  constructor
  · rfl
  · simp [gRxAppendText, gRxString]

theorem goregexp_append_text_examples :
    gRxAppendText ⟨strC "ab"⟩ (strC "x") = strC "xab" ∧
    gRxAppendText ⟨[]⟩ (strC "x") = strC "x" := by decide

theorem goregexp_is_meta_contract (c : Nat) :
    gRxIsMeta c = true ↔
      c = 46 ∨ c = 43 ∨ c = 42 ∨ c = 63 ∨ c = 40 ∨ c = 41 ∨ c = 124 ∨
        c = 91 ∨ c = 93 ∨ c = 123 ∨ c = 125 ∨ c = 94 ∨ c = 36 ∨ c = 92 := by
  simp [gRxIsMeta]

theorem goregexp_literal_prefix_examples :
    gRxLiteralPrefix (strC "abc") = (strC "abc", true) ∧
    gRxLiteralPrefix (strC "abc.def") = (strC "abc", false) ∧
    gRxLiteralPrefix (strC "a+b") = (strC "a", false) ∧
    gRxLiteralPrefix [] = ([], true) ∧
    gRxLiteralPrefix (strC "\\d") = ([], false) ∧
    gRxLiteralPrefix (strC "(a)") = ([], false) ∧
    gRxLiteralPrefix (strC "abc$") = (strC "abc", false) ∧
    gRxLiteralPrefix (strC "a[b]") = (strC "a", false) ∧
    gRxLiteralPrefix (strC "abc|d") = (strC "abc", false) := by decide

theorem goregexp_literal_prefix_complete_iff (p : List Nat) :
    (gRxLiteralPrefix p).2 = true ↔ ∀ c ∈ p, gRxIsMeta c = false := by
  induction p with
  | nil => simp [gRxLiteralPrefix, gRxLiteralPrefixAux]
  | cons c cs ih =>
      unfold gRxLiteralPrefix gRxLiteralPrefixAux
      by_cases hc : gRxIsMeta c = true
      · simp [hc]
      · have hcf : gRxIsMeta c = false := by
          cases h : gRxIsMeta c <;> simp_all
        have ih' : (gRxLiteralPrefixAux cs).2 = true ↔
            ∀ c ∈ cs, gRxIsMeta c = false := ih
        simp [hcf, ih', List.mem_cons]

theorem goregexp_literal_prefix_is_prefix (p : List Nat) :
    ∃ rest, p = (gRxLiteralPrefix p).1 ++ rest := by
  induction p with
  | nil => exact ⟨[], by simp [gRxLiteralPrefix, gRxLiteralPrefixAux]⟩
  | cons c cs ih =>
      by_cases hc : gRxIsMeta c = true
      · have hstep : gRxLiteralPrefix (c :: cs) = ([], false) := by
          simp [gRxLiteralPrefix, gRxLiteralPrefixAux, hc]
        rw [hstep]
        exact ⟨c :: cs, rfl⟩
      · have hcf : gRxIsMeta c = false := by
          cases h : gRxIsMeta c <;> simp_all
        obtain ⟨rest, hrest⟩ := ih
        have hstep : gRxLiteralPrefix (c :: cs) =
            (c :: (gRxLiteralPrefix cs).1, (gRxLiteralPrefix cs).2) := by
          simp [gRxLiteralPrefix, gRxLiteralPrefixAux, hcf]
        refine ⟨rest, ?_⟩
        rw [hstep]
        change c :: cs = (c :: (gRxLiteralPrefix cs).1) ++ rest
        rw [List.cons_append]
        exact congrArg (fun t => c :: t) hrest

end GoRegexpMoreL

end XDesign.Stdlib.CompatGoMoreL
