/-
  XDesign.Stdlib.CompatGoMoreF
  ----------------------------
  Additional Lean 4 contract models for previously unmodelled pure
  helper families in the Go compatibility modules under
  `stdlib/ext/compat-go/`:

  * `goprinter.x`  - field lists, grouped declarations, block/statement
                     assembly, if/for/range formatting, spec lines and
                     fprint dispatch;
  * `goscanner.x`  - quoted/raw literal scanners, comment scanners,
                     identifier loop and simplified number scanner;
  * `gofstest.x`   - directory child extraction, list-dir collection,
                     ancestor closure (`all_names`) and glob filtering;
  * `goast.x`      - option/field positions, block/function/if ends,
                     declaration-spec positions and ends;
  * `goslices.x`   - comparator binary search, comparator max/min folds;
  * `gotypes.x`    - `basic_info_string`, method and field-or-method
                     lookup, struct/tuple accessors;
  * `goreflect.x`  - `make_slice`, slice append capacity growth, copy
                     prefix semantics, nested field-by-index walk;

  Earlier coverage in `StdlibCompatGo2`, `StdlibCompatPure`,
  `StdlibCompatGoMore` through `E`, `StdlibCompatGoReflectMore` and
  `StdlibCompatGoReflectMoreB` was inspected; the contracts below target
  families that were not modelled there and do not repeat theorem names.
  Strings/bytes are `List Nat` of code points/bytes; mutable state is
  modelled as pure input/output values or explicit callbacks, and the
  remaining unmodelled pieces are listed in the accompanying ledger.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set` and no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatGoMoreF

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-- `Option.isSome` as a plain boolean helper (core only). -/
def isSomeOpt {α : Type} : Option α → Bool
  | some _ => true
  | none => false

/-- Option value or a default. -/
def optD {α : Type} (d : α) : Option α → α
  | some v => v
  | none => d

private def optD_some {α : Type} (d : α) (v : α) : optD d (some v) = v := rfl
private def optD_none {α : Type} (d : α) : optD d none = d := rfl

private def isSomeOpt_some {α : Type} (v : α) : isSomeOpt (some v) = true := rfl
private def isSomeOpt_none {α : Type} : isSomeOpt (none : Option α) = false := rfl

/-! ## `goprinter.x` — unmodelled layout and dispatch helpers -/

namespace GoPrinterMoreF

/-! ### `goprinter_field_list` (`goprinter.x:129-146`) -/

/-- Pre-rendered field: optional names and optional type text. -/
structure GpField where
  names : List (List Nat)
  typ : Option (List Nat)

/-- Comma-space join of rendered fragments. -/
def gpJoinComma : List (List Nat) → List Nat
  | [] => []
  | [x] => x
  | x :: xs => x ++ strC ", " ++ gpJoinComma xs

def gpFieldText (f : GpField) : List Nat :=
  (if f.names = [] then [] else gpJoinComma f.names ++ [32]) ++
  (match f.typ with
   | none => []
   | some t => t)

/-- `goprinter_field_list`: `(` fields joined by `, ` `)`, with a trailing
    space after rendered names. -/
def gpFieldList (fl : List GpField) : List Nat :=
  strC "(" ++ gpJoinComma (fl.map gpFieldText) ++ strC ")"

def gpFieldListWithParens (fl : List GpField) : List Nat := gpFieldList fl

theorem goprinter_field_list_contract
    (f g : GpField) (rest : List GpField) (a b : List Nat)
    (t : List Nat) (fl : List GpField) (rs : List (List Nat)) :
    gpJoinComma [] = [] ∧
    gpJoinComma [a] = a ∧
    gpJoinComma (a :: b :: rs) = a ++ strC ", " ++ gpJoinComma (b :: rs) ∧
    gpFieldText { names := [], typ := none } = [] ∧
    gpFieldText { names := [], typ := some t } = t ∧
    gpFieldText { names := [a], typ := none } = a ++ [32] ∧
    gpFieldText { names := [a, b], typ := none } =
      a ++ strC ", " ++ b ++ [32] ∧
    gpFieldText { names := [a], typ := some t } = a ++ [32] ++ t ∧
    gpFieldList [] = strC "()" ∧
    gpFieldList [f] = strC "(" ++ gpFieldText f ++ strC ")" ∧
    gpFieldList [f, g] =
      strC "(" ++ gpFieldText f ++ strC ", " ++ gpFieldText g ++ strC ")" ∧
    gpFieldListWithParens fl = gpFieldList fl ∧
    (∃ mid, gpFieldList fl = strC "(" ++ mid ++ strC ")") ∧
    gpFieldList [{ names := [], typ := some (strC "int") }] = strC "(int)" ∧
    gpFieldList [{ names := [strC "x"], typ := some (strC "int") }] =
      strC "(x int)" ∧
    gpFieldList [{ names := [strC "a", strC "b"], typ := none }] =
      strC "(a, b )" := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl,
    ⟨_, rfl⟩, by decide, by decide, by decide⟩
  · simp [gpFieldText]
  · simp [gpFieldText]
  · simp [gpFieldText, gpJoinComma]
  · simp [gpFieldText, gpJoinComma, List.append_assoc]
  · simp [gpFieldText, gpJoinComma]
  · decide
  · simp [gpFieldList, gpJoinComma, List.append_assoc]
  · simp [gpFieldList, gpJoinComma, List.append_assoc]

/-! ### `goprinter_gen_decl` (`goprinter.x:375-392`) -/

structure GpSpecM where
  body : List Nat

def gpConcatSpecs (render : GpSpecM → List Nat) : List GpSpecM → List Nat
  | [] => []
  | s :: rest => render s ++ gpConcatSpecs render rest

/-- `goprinter_gen_decl`: grouped `keyword (\n ... )`, inline first spec when
    `lparen = 0`, or bare keyword when there are no specs. -/
def gpGenDecl (doc indent keyword : List Nat) (lparen : Nat)
    (inlineSpec renderSpec : GpSpecM → List Nat) (specs : List GpSpecM) :
    List Nat :=
  if lparen ≠ 0 then
    doc ++ indent ++ keyword ++ strC " (\n" ++
      gpConcatSpecs renderSpec specs ++ indent ++ strC ")"
  else
    match specs with
    | [] => doc ++ indent ++ keyword
    | s :: _ => doc ++ indent ++ keyword ++ [32] ++ inlineSpec s

theorem goprinter_gen_decl_contract
    (doc indent keyword : List Nat) (lparen : Nat)
    (inlineSpec renderSpec : GpSpecM → List Nat) (specs : List GpSpecM)
    (s : GpSpecM) (rest : List GpSpecM) :
    (lparen ≠ 0 →
      gpGenDecl doc indent keyword lparen inlineSpec renderSpec specs =
        doc ++ indent ++ keyword ++ strC " (\n" ++
          gpConcatSpecs renderSpec specs ++ indent ++ strC ")") ∧
    (lparen = 0 → specs = [] →
      gpGenDecl doc indent keyword lparen inlineSpec renderSpec specs =
        doc ++ indent ++ keyword) ∧
    (lparen = 0 → specs = s :: rest →
      gpGenDecl doc indent keyword lparen inlineSpec renderSpec specs =
        doc ++ indent ++ keyword ++ [32] ++ inlineSpec s) ∧
    (gpConcatSpecs renderSpec [] = []) ∧
    gpGenDecl (strC "//d\n") (strC "  ") (strC "var") 11
        (fun x => x.body) (fun x => x.body ++ strC ";\n")
        [{ body := strC "x" }, { body := strC "y" }] =
      strC "//d\n  var (\nx;\ny;\n  )" ∧
    gpGenDecl [] [] (strC "var") 0 (fun x => x.body)
        (fun x => x.body ++ strC ";\n") [{ body := strC "x" }] =
      strC "var x" ∧
    gpGenDecl (strC "d") [] (strC "const") 0 (fun x => x.body)
        (fun x => x.body ++ strC ";\n") [] = strC "dconst" := by
  have hconcat_nil : ∀ (r : GpSpecM → List Nat),
      gpConcatSpecs r [] = [] := by intro r; rfl
  have hconcat_cons : ∀ (r : GpSpecM → List Nat) (a : GpSpecM)
      (xs : List GpSpecM),
      gpConcatSpecs r (a :: xs) = r a ++ gpConcatSpecs r xs := by
    intro r a xs; rfl
  refine ⟨?_, ?_, ?_, hconcat_nil renderSpec, ?_, ?_, ?_⟩
  · intro hl
    unfold gpGenDecl
    rw [ite_eq_left hl]
  · intro hl hs
    subst hs
    unfold gpGenDecl
    rw [ite_eq_right (by intro h; exact h hl)]
  · intro hl hs
    subst hs
    unfold gpGenDecl
    rw [ite_eq_right (by intro h; exact h hl)]
  · decide
  · decide
  · decide

/-! ### `goprinter_block` / `goprinter_block_contents` (`goprinter.x:148-161,247-265`) -/

def gpBlockLines (indent : Nat → List Nat) (level : Nat) :
    List (List Nat) → List Nat
  | [] => []
  | s :: rest =>
      (if s = [] then [] else indent (level + 1) ++ s ++ strC "\n") ++
      gpBlockLines indent level rest

def gpBlock (indent : Nat → List Nat) (level : Nat)
    (stmts : List (List Nat)) : List Nat :=
  strC "{\n" ++ gpBlockLines indent level stmts ++ indent level ++ strC "}"

/-- `block_contents` duplicates the branch body of `block` (both arms append
    the same indented text); the observable result is identical. -/
def gpBlockContents (indent : Nat → List Nat) (level : Nat)
    (stmts : List (List Nat)) : List Nat :=
  gpBlock indent level stmts

theorem goprinter_block_contract
    (ind : Nat → List Nat) (level : Nat) (s t : List Nat)
    (rest : List (List Nat)) :
    gpBlock ind level [] = strC "{\n" ++ ind level ++ strC "}" ∧
    gpBlockLines ind level [] = [] ∧
    (s = [] →
      gpBlockLines ind level (s :: rest) = gpBlockLines ind level rest) ∧
    (s ≠ [] →
      gpBlockLines ind level (s :: rest) =
        ind (level + 1) ++ s ++ strC "\n" ++ gpBlockLines ind level rest) ∧
    (s ≠ [] →
      gpBlock ind level (s :: rest) =
        strC "{\n" ++ ind (level + 1) ++ s ++ strC "\n" ++
        gpBlockLines ind level rest ++ ind level ++ strC "}") ∧
    gpBlockContents ind level (s :: rest) = gpBlock ind level (s :: rest) ∧
    gpBlock (fun _ => strC "") 0 [strC "x", [], strC "y"] =
      strC "{\nx\ny\n}" ∧
    gpBlock (fun l => if l = 1 then strC "  " else strC "") 0
        [strC "x", [], strC "y"] = strC "{\n  x\n  y\n}" := by
  have hlines_nil : ∀ (i : Nat → List Nat) (l : Nat),
      gpBlockLines i l [] = [] := by intro i l; rfl
  refine ⟨by simp [gpBlock, gpBlockLines], hlines_nil ind level, ?_, ?_, ?_, ?_,
    by decide, by decide⟩
  · intro hs
    subst hs
    simp [gpBlockLines]
  · intro hs
    simp only [gpBlockLines]
    rw [ite_eq_right hs]
  · intro hs
    simp only [gpBlock, gpBlockLines]
    rw [ite_eq_right hs]
    simp only [List.append_assoc]
  · rfl

/-! ### `goprinter_if` (`goprinter.x:208-232`) -/

mutual
inductive GpElseM : Type where
  | block : List Nat → GpElseM
  | other : List Nat → GpElseM
  | nested : GpIfM → GpElseM

inductive GpIfM : Type where
  | mk : Option (List Nat) → List Nat → List Nat → Option GpElseM → GpIfM
end

mutual
/-- `goprinter_if` with a fuel bound on nested `else if` chains; the source
    recursion is structural on the AST and terminates for finite ASTs. -/
def gpIf : Nat → GpIfM → List Nat
  | fuel, .mk init cond body els =>
      let initText :=
        match init with
        | none => []
        | some s => s ++ strC "; "
      strC "if " ++ initText ++ cond ++ [32] ++ body ++ gpElse fuel els

def gpElse : Nat → Option GpElseM → List Nat
  | _, none => []
  | _, some (.block b) => strC " else " ++ b
  | _, some (.other s) => strC " else " ++ s
  | fuel, some (.nested x) =>
      match fuel with
      | 0 => []
      | f + 1 => strC " else " ++ gpIf f x
end

theorem goprinter_if_contract
    (fuel : Nat) (i c b eb es : List Nat) (x : GpIfM) :
    gpIf (fuel + 1) (.mk none c b none) =
      strC "if " ++ c ++ [32] ++ b ∧
    gpIf (fuel + 1) (.mk (some i) c b none) =
      strC "if " ++ i ++ strC "; " ++ c ++ [32] ++ b ∧
    gpIf (fuel + 1) (.mk none c b (some (.block eb))) =
      strC "if " ++ c ++ [32] ++ b ++ strC " else " ++ eb ∧
    gpIf (fuel + 1) (.mk (some i) c b (some (.other es))) =
      strC "if " ++ i ++ strC "; " ++ c ++ [32] ++ b ++
        strC " else " ++ es ∧
    gpIf (fuel + 2) (.mk none c b (some (.nested x))) =
      strC "if " ++ c ++ [32] ++ b ++ strC " else " ++ gpIf (fuel + 1) x ∧
    gpIf 4 (.mk none (strC "ok") (strC "{body}")
        (some (.other (strC "{other}")))) =
      strC "if ok {body} else {other}" ∧
    gpIf 4 (.mk (some (strC "x := f()")) (strC "x > 0") (strC "{a}") none) =
      strC "if x := f(); x > 0 {a}" ∧
    gpIf 4 (.mk none (strC "a") (strC "{b}")
        (some (.nested (.mk none (strC "c") (strC "{d}") none)))) =
      strC "if a {b} else if c {d}" := by
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide⟩
  · simp [gpIf, gpElse]
  · simp [gpIf, gpElse]
  · simp [gpIf, gpElse]
  · simp [gpIf, gpElse]
  · simp [gpIf, gpElse]

/-! ### `goprinter_for` and `goprinter_range` (`goprinter.x:291-361`) -/

structure GpForM where
  init : Option (List Nat)
  cond : Option (List Nat)
  post : Option (List Nat)
  body : List Nat

def gpFor (x : GpForM) : List Nat :=
  let head := strC "for "
  if isSomeOpt x.init || isSomeOpt x.post then
    head ++ optD [] x.init ++ strC "; " ++ optD [] x.cond ++
      strC "; " ++ optD [] x.post ++ [32] ++ x.body
  else
    match x.cond with
    | some c => head ++ c ++ [32] ++ x.body
    | none => head ++ x.body

structure GpRangeM where
  key : Option (List Nat)
  value : Option (List Nat)
  tok : List Nat
  target : List Nat
  body : List Nat

def gpRange (x : GpRangeM) : List Nat :=
  let head := strC "for "
  let withKey :=
    match x.key with
    | none => head
    | some k =>
        head ++ k ++
        (match x.value with
         | none => []
         | some v => strC ", " ++ v) ++
        [32] ++ x.tok ++ [32]
  withKey ++ strC "range " ++ x.target ++ [32] ++ x.body

theorem goprinter_for_range_contract
    (i c p k v tok target body : List Nat) :
    gpFor { init := none, cond := none, post := none, body := body } =
      strC "for " ++ body ∧
    gpFor { init := none, cond := some c, post := none, body := body } =
      strC "for " ++ c ++ [32] ++ body ∧
    gpFor { init := some i, cond := none, post := none, body := body } =
      strC "for " ++ i ++ strC "; " ++ strC "; " ++ [32] ++ body ∧
    gpFor { init := some i, cond := some c, post := some p, body := body } =
      strC "for " ++ i ++ strC "; " ++ c ++ strC "; " ++ p ++ [32] ++ body ∧
    gpFor { init := none, cond := some c, post := some p, body := body } =
      strC "for " ++ strC "; " ++ c ++ strC "; " ++ p ++ [32] ++ body ∧
    gpRange { key := none, value := some v, tok := tok, target := target,
              body := body } =
      strC "for " ++ strC "range " ++ target ++ [32] ++ body ∧
    gpRange { key := none, value := none, tok := tok, target := target,
              body := body } =
      strC "for " ++ strC "range " ++ target ++ [32] ++ body ∧
    gpRange { key := some k, value := none, tok := tok, target := target,
              body := body } =
      strC "for " ++ k ++ [32] ++ tok ++ [32] ++ strC "range " ++
        target ++ [32] ++ body ∧
    gpRange { key := some k, value := some v, tok := tok, target := target,
              body := body } =
      strC "for " ++ k ++ strC ", " ++ v ++ [32] ++ tok ++ [32] ++
        strC "range " ++ target ++ [32] ++ body ∧
    gpFor { init := none, cond := some (strC "ok"), post := none,
            body := strC "{x}" } = strC "for ok {x}" ∧
    gpRange { key := some (strC "k"), value := none, tok := strC ":=",
              target := strC "xs", body := strC "{y}" } =
      strC "for k := range xs {y}" := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide⟩
  · simp [gpFor, isSomeOpt, optD]
  · simp [gpFor, isSomeOpt, optD]
  · simp [gpFor, isSomeOpt, optD, List.append_assoc]
  · simp [gpFor, isSomeOpt, optD, List.append_assoc]
  · simp [gpFor, isSomeOpt, optD, List.append_assoc]
  · simp [gpRange, List.append_assoc]
  · simp [gpRange, List.append_assoc]
  · simp [gpRange, List.append_assoc]
  · simp [gpRange, List.append_assoc]

/-! ### `goprinter_spec` and `goprinter_fprint` (`goprinter.x:403-508`) -/

inductive GpSpecKind where
  | importSpec
  | valueSpec
  | typeSpec
  | other

structure GpSpecEntry where
  kind : GpSpecKind
  doc : Option (List Nat)
  inline : List Nat

/-- `goprinter_spec`: import/value/type specs prepend optional doc text and
    indent; all variants end in a newline. -/
private def nlC : List Nat := strC "\n"

private def nlC_eq : nlC = [10] := by decide

def gpSpecLine (indent : Nat → List Nat) (level : Nat)
    (e : GpSpecEntry) : List Nat :=
  match e.kind with
  | .importSpec | .valueSpec | .typeSpec =>
      (match e.doc with
       | none => []
       | some d => d) ++ indent level ++ e.inline ++ nlC
  | .other => indent level ++ e.inline ++ nlC

inductive GpPrintNode (α : Type) where
  | fileNode (payload : α)
  | funcNode (payload : α)
  | genNode (payload : α)
  | otherNode (payload : α)

structure GpConfigM where
  mode : Nat
  tabwidth : Nat
  indent : Nat

def gpDefaultConfig : GpConfigM := { mode := 0, tabwidth := 8, indent := 0 }

/-- `goprinter_fprint` dispatch to the four named renderers. -/
def gpFprintWith {α : Type} (fileFn funcFn genFn stmtFn : α → List Nat) :
    GpPrintNode α → List Nat
  | .fileNode p => fileFn p
  | .funcNode p => funcFn p
  | .genNode p => genFn p
  | .otherNode p => stmtFn p

theorem goprinter_spec_fprint_contract
    (indent : Nat → List Nat) (level : Nat) (d body : List Nat)
    (fileFn funcFn genFn stmtFn : List Nat → List Nat) (payload : List Nat) :
    gpSpecLine indent level
        { kind := .importSpec, doc := none, inline := body } =
      indent level ++ body ++ strC "\n" ∧
    gpSpecLine indent level
        { kind := .importSpec, doc := some d, inline := body } =
      d ++ indent level ++ body ++ strC "\n" ∧
    gpSpecLine indent level
        { kind := .valueSpec, doc := some d, inline := body } =
      d ++ indent level ++ body ++ strC "\n" ∧
    gpSpecLine indent level
        { kind := .typeSpec, doc := none, inline := body } =
      indent level ++ body ++ strC "\n" ∧
    gpSpecLine indent level
        { kind := .other, doc := some d, inline := body } =
      indent level ++ body ++ strC "\n" ∧
    (∀ e, (gpSpecLine indent level e).getLast? = some 10) ∧
    gpFprintWith fileFn funcFn genFn stmtFn (.fileNode payload) =
      fileFn payload ∧
    gpFprintWith fileFn funcFn genFn stmtFn (.funcNode payload) =
      funcFn payload ∧
    gpFprintWith fileFn funcFn genFn stmtFn (.genNode payload) =
      genFn payload ∧
    gpFprintWith fileFn funcFn genFn stmtFn (.otherNode payload) =
      stmtFn payload ∧
    gpDefaultConfig.mode = 0 ∧ gpDefaultConfig.tabwidth = 8 ∧
    gpDefaultConfig.indent = 0 ∧
    gpSpecLine (fun _ => strC "  ") 1
        { kind := .valueSpec, doc := none, inline := strC "x int" } =
      strC "  x int\n" ∧
    gpSpecLine (fun _ => strC "") 0
        { kind := .other, doc := some (strC "d"), inline := strC "expr" } =
      strC "expr\n" := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, rfl, rfl, rfl, rfl, rfl, rfl,
    by decide, by decide⟩
  intro e
  cases e with
  | mk kind doc inline =>
      cases kind <;> cases doc <;>
        simp only [gpSpecLine, nlC_eq] <;>
        rw [List.getLast?_concat]

end GoPrinterMoreF


/-! ## `goscanner.x` — literal, comment and identifier scanners -/

namespace GoScannerMoreF

/-! ### Quoted string and character literals (`goscanner.x:406-432`) -/

/-- Consume the body after an opening quote `q` with an escape state.  A
    backslash consumes the following code point as-is (even if it is `q`).
    The `Bool` is the source's `closed` flag. -/
def gsQuotedGo (q : Nat) : Bool → List Nat → List Nat × Bool
  | true, [] => ([], false)
  | true, c :: rest =>
      let r := gsQuotedGo q false rest
      (c :: r.1, r.2)
  | false, [] => ([], false)
  | false, c :: rest =>
      if c = 92 then
        let r := gsQuotedGo q true rest
        (c :: r.1, r.2)
      else if c = q then
        ([c], true)
      else
        let r := gsQuotedGo q false rest
        (c :: r.1, r.2)

def gsQuotedAux (q : Nat) (rest : List Nat) : List Nat × Bool :=
  gsQuotedGo q false rest

/-- Full literal body includes the opening quote; returns `(body, closed)`. -/
def gsScanString (q : Nat) (rest : List Nat) : List Nat × Bool :=
  let r := gsQuotedAux q rest
  (q :: r.1, r.2)

def gsStringErrorMsgs (closed : Bool) : List (List Nat) :=
  if closed then [] else [strC "string not terminated"]

private def gsQuotedGo_spec (q : Nat) :
    ∀ (esc : Bool) (rest : List Nat),
      let r := gsQuotedGo q esc rest
      (∃ suf, rest = r.1 ++ suf) ∧
      (r.2 = false → r.1 = rest) ∧
      (r.2 = true → ∃ pre, r.1 = pre ++ [q]) := by
  intro esc rest
  induction rest generalizing esc with
  | nil =>
      cases esc <;> simp [gsQuotedGo]
  | cons c rest ih =>
      cases esc with
      | true =>
          simp only [gsQuotedGo]
          have h := ih false
          refine ⟨?_, ?_, ?_⟩
          · obtain ⟨suf, hs⟩ := h.1
            exact ⟨suf, by simp only [List.cons_append]; exact congrArg (List.cons c) hs⟩
          · intro hf
            have hrest := h.2.1 hf
            exact congrArg (List.cons c) hrest
          · intro ht
            obtain ⟨pre, hp⟩ := h.2.2 ht
            exact ⟨c :: pre, by simp only [List.cons_append]; exact congrArg (List.cons c) hp⟩
      | false =>
          simp only [gsQuotedGo]
          by_cases hbs : c = 92
          · rw [ite_eq_left hbs]
            have h := ih true
            refine ⟨?_, ?_, ?_⟩
            · obtain ⟨suf, hs⟩ := h.1
              exact ⟨suf, by simp only [List.cons_append]; exact congrArg (List.cons c) hs⟩
            · intro hf
              have hrest := h.2.1 hf
              exact congrArg (List.cons c) hrest
            · intro ht
              obtain ⟨pre, hp⟩ := h.2.2 ht
              exact ⟨c :: pre, by simp only [List.cons_append]; exact congrArg (List.cons c) hp⟩
          · rw [ite_eq_right hbs]
            by_cases hq : c = q
            · rw [ite_eq_left hq]
              refine ⟨⟨rest, by simp [hq]⟩, ?_, ?_⟩
              · intro hf; simp at hf
              · intro _; exact ⟨[], by simp [hq]⟩
            · rw [ite_eq_right hq]
              have h := ih false
              refine ⟨?_, ?_, ?_⟩
              · obtain ⟨suf, hs⟩ := h.1
                exact ⟨suf, by simp only [List.cons_append]; exact congrArg (List.cons c) hs⟩
              · intro hf
                have hrest := h.2.1 hf
                exact congrArg (List.cons c) hrest
              · intro ht
                obtain ⟨pre, hp⟩ := h.2.2 ht
                exact ⟨c :: pre, by simp only [List.cons_append]; exact congrArg (List.cons c) hp⟩

theorem goscanner_scan_quoted_contract
    (q c d : Nat) (rest : List Nat) :
    gsScanString q [] = ([q], false) ∧
    (q ≠ 92 → gsQuotedAux q (q :: rest) = ([q], true)) ∧
    (q ≠ 92 → d ≠ 92 → gsQuotedAux q (92 :: d :: rest) =
      (92 :: d :: (gsQuotedAux q rest).1, (gsQuotedAux q rest).2)) ∧
    gsQuotedAux q [92] = ([92], false) ∧
    ((gsQuotedAux q rest).2 = false →
      gsQuotedAux q rest = (rest, false) ∧
      (gsScanString q rest).1 = q :: rest ∧
      gsStringErrorMsgs false = [strC "string not terminated"] ∧
      gsStringErrorMsgs true = [] ∧
      (q = 34 → (if q = 34 then 9 else 8) = 9) ∧
      (q ≠ 34 → (if q = 34 then 9 else 8) = 8)) ∧
    (∃ suf, rest = (gsQuotedAux q rest).1 ++ suf) ∧
    (gsScanString q rest).1.length ≤ rest.length + 1 ∧
    ((gsQuotedAux q rest).2 = true →
      ∃ pre, (gsScanString q rest).1 = pre ++ [q]) ∧
    gsStringErrorMsgs ((gsQuotedAux q rest).2) =
      (if (gsQuotedAux q rest).2 then [] else
        [strC "string not terminated"]) ∧
    gsScanString 34 (strC "a\\\"b\"") =
      (strC "\"a\\\"b\"", true) ∧
    gsScanString 34 (strC "abc") = (strC "\"abc", false) ∧
    gsScanString 39 (strC "x'") = (strC "'x'", true) := by
  have hspec := gsQuotedGo_spec q (esc := false) (rest := rest)
  have hpre := hspec.1
  have hnot : (gsQuotedAux q rest).2 = false →
      gsQuotedAux q rest = (rest, false) := by
    intro hf
    exact Prod.ext (hspec.2.1 hf) hf
  have hclosedEnds : (gsQuotedAux q rest).2 = true →
      ∃ pre, (gsScanString q rest).1 = pre ++ [q] := by
    intro ht
    obtain ⟨pre, hp⟩ := hspec.2.2 ht
    refine ⟨q :: pre, ?_⟩
    show q :: (gsQuotedGo q false rest).1 = (q :: pre) ++ [q]
    rw [List.cons_append]
    exact congrArg (List.cons q) hp
  have hnil : gsScanString q [] = ([q], false) := by
    simp [gsScanString, gsQuotedAux, gsQuotedGo]
  have htrue : gsScanString 34 (strC "a\\\"b\"") =
      (strC "\"a\\\"b\"", true) := by
    decide
  have hfalse : gsScanString 34 (strC "abc") = (strC "\"abc", false) := by
    decide
  have hchar : gsScanString 39 (strC "x'") = (strC "'x'", true) := by
    decide
  refine ⟨hnil, ?_, ?_, ?_, ?_, hpre, ?_, hclosedEnds, rfl, htrue, hfalse, hchar⟩
  · intro hq
    simp only [gsQuotedAux, gsQuotedGo]
    rw [ite_eq_right (by intro h; exact hq h)]
    rw [ite_eq_left trivial]
  · intro hq hd
    simp only [gsQuotedAux, gsQuotedGo]
    rw [ite_eq_left trivial]
  · simp only [gsQuotedAux, gsQuotedGo]
    rfl
  · intro hf
    refine ⟨hnot hf, ?_, rfl, rfl, ?_, ?_⟩
    · simp [gsScanString, hnot hf]
    · intro hq; simp [hq]
    · intro hq; simp [hq]
  · obtain ⟨suf, hp⟩ := hpre
    have hlen : (gsQuotedAux q rest).1.length ≤ rest.length := by
      change (gsQuotedGo q false rest).fst.length ≤ rest.length
      have h1 := congrArg List.length hp
      rw [List.length_append] at h1
      omega
    simp only [gsScanString, List.length_cons]
    omega

/-! ### Raw string literals (`goscanner.x:434-451`) -/

def gsRawAux : List Nat → List Nat × Bool
  | [] => ([], false)
  | c :: rest =>
      if c = 96 then ([96], true)
      else
        let r := gsRawAux rest
        (c :: r.1, r.2)

def gsScanRaw (rest : List Nat) : List Nat × Bool :=
  let r := gsRawAux rest
  (96 :: r.1, r.2)

def gsRawErrorMsgs (closed : Bool) : List (List Nat) :=
  if closed then [] else [strC "raw string literal not terminated"]

private def gsRawAux_spec :
    ∀ rest, let r := gsRawAux rest
      (∃ suf, rest = r.1 ++ suf) ∧
      (r.2 = false → r.1 = rest) ∧
      (r.2 = true → ∃ pre, r.1 = pre ++ [96]) := by
  intro rest
  induction rest with
  | nil => simp [gsRawAux]
  | cons c rest ih =>
      simp only [gsRawAux]
      by_cases hc : c = 96
      · rw [ite_eq_left hc]
        refine ⟨⟨rest, by simp [hc]⟩, ?_, ?_⟩
        · intro hf; simp at hf
        · intro _; exact ⟨[], by simp [hc]⟩
      · rw [ite_eq_right hc]
        refine ⟨?_, ?_, ?_⟩
        · obtain ⟨suf, hs⟩ := ih.1
          exact ⟨suf, by simp only [List.cons_append]; exact congrArg (List.cons c) hs⟩
        · intro hf
          have hrest := ih.2.1 hf
          exact congrArg (List.cons c) hrest
        · intro ht
          obtain ⟨pre, hp⟩ := ih.2.2 ht
          exact ⟨c :: pre, by simp only [List.cons_append]; exact congrArg (List.cons c) hp⟩

theorem goscanner_scan_raw_string_contract
    (c : Nat) (rest : List Nat) :
    gsScanRaw [] = ([96], false) ∧
    gsRawAux (96 :: rest) = ([96], true) ∧
    gsRawAux (c :: rest) =
      (if c = 96 then ([96], true) else
        let r := gsRawAux rest
        (c :: r.1, r.2)) ∧
    ((gsRawAux rest).2 = false →
      gsRawAux rest = (rest, false) ∧
      gsScanRaw rest = (96 :: rest, false) ∧
      gsRawErrorMsgs false = [strC "raw string literal not terminated"] ∧
      gsRawErrorMsgs true = []) ∧
    (∃ suf, rest = (gsRawAux rest).1 ++ suf) ∧
    (gsScanRaw rest).1.length ≤ rest.length + 1 ∧
    ((gsRawAux rest).2 = true →
      ∃ pre, (gsScanRaw rest).1 = pre ++ [96]) ∧
    gsScanRaw (strC "abc`") = (strC "`abc`", true) ∧
    gsScanRaw (strC "ab") = (strC "`ab", false) := by
  have hspec := gsRawAux_spec rest
  have hnot : (gsRawAux rest).2 = false →
      gsRawAux rest = (rest, false) := by
    intro hf
    exact Prod.ext (hspec.2.1 hf) hf
  have hclosed : (gsRawAux rest).2 = true →
      ∃ pre, (gsScanRaw rest).1 = pre ++ [96] := by
    intro ht
    obtain ⟨pre, hp⟩ := hspec.2.2 ht
    exact ⟨96 :: pre, by simp [gsScanRaw, hp]⟩
  have hnil : gsScanRaw [] = ([96], false) := by decide
  have hex1 : gsRawAux (96 :: rest) = ([96], true) := by simp [gsRawAux]
  have hex2 : gsRawAux (c :: rest) =
      (if c = 96 then ([96], true) else
        let r := gsRawAux rest
        (c :: r.1, r.2)) := by simp [gsRawAux]
  have he1 : gsScanRaw (strC "abc`") = (strC "`abc`", true) := by decide
  have he2 : gsScanRaw (strC "ab") = (strC "`ab", false) := by decide
  refine ⟨hnil, hex1, hex2, ?_, hspec.1, ?_, hclosed, he1, he2⟩
  · intro hf
    refine ⟨hnot hf, ?_, rfl, rfl⟩
    simp [gsScanRaw, hnot hf]
  · obtain ⟨suf, hs⟩ := hspec.1
    have hlen : (gsRawAux rest).1.length ≤ rest.length := by
      have h1 := congrArg List.length hs
      rw [List.length_append] at h1
      omega
    simp only [gsScanRaw, List.length_cons]
    omega

/-! ### Line and block comments (`goscanner.x:129-179`) -/

def gsLineBody : List Nat → List Nat
  | [] => []
  | c :: rest =>
      if c = 10 then [] else c :: gsLineBody rest

def gsLineLiteral (body : List Nat) : List Nat := strC "//" ++ body

private def gsLineBody_spec : ∀ rest,
    let b := gsLineBody rest
    (∃ suf, rest = b ++ suf) ∧
    10 ∉ b ∧
    (∀ r, rest = b ++ r → r = [] ∨ ∃ tail, r = 10 :: tail) := by
  intro rest
  induction rest with
  | nil =>
      refine ⟨⟨[], rfl⟩, by decide, ?_⟩
      intro r hr
      left
      simpa only [gsLineBody, List.nil_append] using hr.symm
  | cons c rest ih =>
      unfold gsLineBody
      by_cases hc : c = 10
      · rw [ite_eq_left hc]
        refine ⟨⟨c :: rest, by simp⟩, by simp, ?_⟩
        intro r hr
        right
        refine ⟨rest, ?_⟩
        have hcr : r = c :: rest := by
          simpa only [List.nil_append] using hr.symm
        rw [← hc]
        exact hcr
      · rw [ite_eq_right hc]
        obtain ⟨hsplit, hno, hstop⟩ := ih
        obtain ⟨suf, hs⟩ := hsplit
        refine ⟨?_, ?_, ?_⟩
        · refine ⟨suf, ?_⟩
          simp only [List.cons_append]
          exact congrArg (List.cons c) hs
        · intro hm
          rcases List.mem_cons.mp hm with h | h
          · exact hc h.symm
          · exact hno h
        · intro r hr
          have hcr : c :: rest = c :: (gsLineBody rest ++ r) := by
            simpa [List.cons_append] using hr
          injection hcr with _ hr'
          exact hstop r hr'

/-- Direct two-character scan for `*/`: matches the source's consume-star /
    consume-slash close, and consumes everything to EOF otherwise. -/
def gsBlockScan : List Nat → List Nat × Bool
  | [] => ([], false)
  | c :: [] => ([c], false)
  | c :: d :: rest2 =>
      if c = 42 ∧ d = 47 then ([42, 47], true)
      else
        let r := gsBlockScan (d :: rest2)
        (c :: r.1, r.2)

private def gsBlockScan_cons_cons (c d : Nat) (rest : List Nat) :
    gsBlockScan (c :: d :: rest) =
      if c = 42 ∧ d = 47 then ([42, 47], true)
      else
        let r := gsBlockScan (d :: rest)
        (c :: r.1, r.2) := by
  conv =>
    lhs
    unfold gsBlockScan

def gsBlockLiteral (body : List Nat) : List Nat := strC "/*" ++ body

def gsCommentErrorMsgs (closed : Bool) : List (List Nat) :=
  if closed then [] else [strC "comment not terminated"]

/-- Scanner-level comment outcome: when comments are retained the token is
    COMMENT (2), otherwise `none` means the scanner loops on. -/
def gsCommentToken (scanComments : Bool) : Option Nat :=
  if scanComments = true then some 2 else none

private def gsBlockScan_spec :
    ∀ rest, let r := gsBlockScan rest
      (∃ suf, rest = r.1 ++ suf) ∧
      (r.2 = false → r.1 = rest) ∧
      (r.2 = true → ∃ pre, r.1 = pre ++ [42, 47]) := by
  intro rest
  induction rest with
  | nil => simp [gsBlockScan]
  | cons c rest ih =>
      cases rest with
      | nil =>
          simp [gsBlockScan]
      | cons d rest2 =>
          rw [gsBlockScan_cons_cons]
          by_cases hcd : c = 42 ∧ d = 47
          · rw [ite_eq_left hcd]
            refine ⟨⟨rest2, ?_⟩, ?_, ?_⟩
            · rw [hcd.1, hcd.2]; rfl
            · intro hf; simp at hf
            · intro _; exact ⟨[], rfl⟩
          · rw [ite_eq_right hcd]
            have h := ih
            refine ⟨?_, ?_, ?_⟩
            · obtain ⟨suf, hs⟩ := h.1
              exact ⟨suf, by
                simp only [List.cons_append]
                exact congrArg (List.cons c) hs⟩
            · intro hf
              have hrest := h.2.1 hf
              exact congrArg (List.cons c) hrest
            · intro ht
              obtain ⟨pre, hp⟩ := h.2.2 ht
              exact ⟨c :: pre, by
                simp only [List.cons_append]
                exact congrArg (List.cons c) hp⟩

theorem goscanner_comment_scan_contract
    (c d : Nat) (rest : List Nat) :
    gsLineBody [] = [] ∧
    gsLineBody (10 :: rest) = [] ∧
    (c ≠ 10 → gsLineBody (c :: rest) = c :: gsLineBody rest) ∧
    (∃ suf, rest = gsLineBody rest ++ suf) ∧
    10 ∉ gsLineBody rest ∧
    (gsLineBody rest = rest ↔ 10 ∉ rest) ∧
    gsLineLiteral (gsLineBody rest) = strC "//" ++ gsLineBody rest ∧
    gsBlockScan [] = ([], false) ∧
    gsBlockScan (42 :: 47 :: rest) = ([42, 47], true) ∧
    ((c ≠ 42 ∨ d ≠ 47) →
      gsBlockScan (c :: d :: rest) =
        let r := gsBlockScan (d :: rest)
        (c :: r.1, r.2)) ∧
    ((gsBlockScan rest).2 = false → gsBlockScan rest = (rest, false)) ∧
    ((gsBlockScan rest).2 = true →
      ∃ pre, (gsBlockScan rest).1 = pre ++ [42, 47]) ∧
    (∃ suf, rest = (gsBlockScan rest).1 ++ suf) ∧
    (gsBlockScan rest).1.length ≤ rest.length ∧
    gsBlockLiteral (gsBlockScan rest).1 =
      strC "/*" ++ (gsBlockScan rest).1 ∧
    gsCommentToken true = some 2 ∧
    gsCommentToken false = none ∧
    gsCommentErrorMsgs false = [strC "comment not terminated"] ∧
    gsCommentErrorMsgs true = [] ∧
    gsLineBody (strC "ab\ncd") = strC "ab" ∧
    gsBlockScan (strC "ab*/cd") = (strC "ab*/", true) ∧
    gsBlockScan (strC "ab") = (strC "ab", false) := by
  have hls := gsLineBody_spec rest
  have hbs := gsBlockScan_spec rest
  have hline : gsLineBody rest = rest ↔ 10 ∉ rest := by
    constructor
    · intro h hm
      have hno := hls.2.1
      rw [h] at hno
      exact hno hm
    · intro hno
      obtain ⟨hsplit, _, hstop⟩ := hls
      obtain ⟨suf, hs⟩ := hsplit
      rcases hstop suf hs with hsuf | ⟨tail, hsuf⟩
      · have h1 : rest = gsLineBody rest ++ suf := hs
        rw [hsuf, List.append_nil] at h1
        exact h1.symm
      · exfalso
        have : 10 ∈ rest := by rw [hs, hsuf]; simp
        exact hno this
  have hbnot : (gsBlockScan rest).2 = false →
      gsBlockScan rest = (rest, false) := by
    intro hf; exact Prod.ext (hbs.2.1 hf) hf
  have hlen : (gsBlockScan rest).1.length ≤ rest.length := by
    obtain ⟨suf, hs⟩ := hbs.1
    have h1 := congrArg List.length hs
    rw [List.length_append] at h1
    omega
  have he1 : gsLineBody (strC "ab\ncd") = strC "ab" := by decide
  have he2 : gsBlockScan (strC "ab*/cd") = (strC "ab*/", true) := by decide
  have he3 : gsBlockScan (strC "ab") = (strC "ab", false) := by decide
  refine ⟨rfl, rfl, ?_, hls.1, hls.2.1, hline, rfl, rfl, rfl, ?_, hbnot,
    hbs.2.2, hbs.1, hlen, rfl, rfl, rfl, rfl, rfl, he1, he2, he3⟩
  · intro hc; simp [gsLineBody, hc]
  · intro hcd
    rw [gsBlockScan_cons_cons]
    by_cases h : c = 42 ∧ d = 47
    · rcases hcd with hc | hd
      · exact absurd h.1 hc
      · exact absurd h.2 hd
    · rw [ite_eq_right h]

/-! ### Identifier loop (`goscanner.x:180-198`) -/

def gsIdentTail (cont : Nat → Bool) : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: rest =>
      if cont c = true then
        let r := gsIdentTail cont rest
        (c :: r.1, r.2)
      else ([], c :: rest)

def gsIdent (start cont : Nat → Bool) (input : List Nat) :
    List Nat × List Nat :=
  match input with
  | [] => ([], [])
  | c :: rest =>
      if start c = true then
        let r := gsIdentTail cont rest
        (c :: r.1, r.2)
      else ([], input)

private def gsIdentTail_spec (cont : Nat → Bool) :
    ∀ rest, let r := gsIdentTail cont rest
      rest = r.1 ++ r.2 ∧
      (∀ x, x ∈ r.1 → cont x = true) ∧
      (r.2 = [] ∨ ∃ d ds, r.2 = d :: ds ∧ cont d = false) := by
  intro rest
  induction rest with
  | nil => simp [gsIdentTail]
  | cons c rest ih =>
      simp only [gsIdentTail]
      by_cases hc : cont c = true
      · rw [ite_eq_left hc]
        obtain ⟨hsplit, hall, hstop⟩ := ih
        refine ⟨?_, ?_, hstop⟩
        · simp only [List.cons_append]
          exact congrArg (List.cons c) hsplit
        · intro x hx
          rcases List.mem_cons.mp hx with rfl | hx'
          · exact hc
          · exact hall x hx'
      · rw [ite_eq_right hc]
        refine ⟨by simp, ?_, Or.inr ⟨c, rest, rfl, ?_⟩⟩
        · intro x hx; simp at hx
        · simpa using hc

theorem goscanner_scan_identifier_contract
    (start cont : Nat → Bool) (c d : Nat) (rest : List Nat)
    (lookup : List Nat → Nat) :
    let r := gsIdentTail cont rest
    rest = r.1 ++ r.2 ∧
    (∀ x, x ∈ r.1 → cont x = true) ∧
    (r.2 = [] ∨ ∃ e es, r.2 = e :: es ∧ cont e = false) ∧
    (start c = true →
      gsIdent start cont (c :: rest) = (c :: r.1, r.2)) ∧
    (start c = false →
      gsIdent start cont (c :: rest) = ([], c :: rest)) ∧
    gsIdent start cont [] = ([], []) ∧
    (let out := gsIdent start cont (c :: rest)
     let text := out.1
     let tok := lookup text
     tok = lookup text ∧ (text = out.1)) ∧
    gsIdent (fun x => x = 97) (fun x => x = 97 ∨ x = 98 ∨ x = 49)
      (strC "ab1 =") = (strC "ab1", strC " =") ∧
    gsIdent (fun x => x = 97) (fun x => x = 97 ∨ x = 98 ∨ x = 49)
      (strC "=ab") = ([], strC "=ab") ∧
    gsIdent (fun x => x = 97) (fun x => x = 97 ∨ x = 98 ∨ x = 49)
      (strC "ab1 x") = (strC "ab1", strC " x") ∧
    (let r := gsIdentTail (fun x => x = 97 ∨ x = 98) (strC "ab=")
     r = (strC "ab", strC "=")) := by
  have hspec := gsIdentTail_spec cont rest
  obtain ⟨hsplit, hall, hstop⟩ := hspec
  have hfalse : gsIdent start cont [] = ([], []) := by simp [gsIdent]
  refine ⟨hsplit, hall, hstop, ?_, ?_, hfalse, ?_, ?_, ?_, ?_, ?_⟩
  · intro hs
    simp only [gsIdent]
    rw [ite_eq_left hs]
  · intro hs
    simp only [gsIdent]
    have hne : ¬ (start c = true) := by
      intro h; rw [hs] at h; exact Bool.noConfusion h
    rw [ite_eq_right hne]
  · exact ⟨rfl, rfl⟩
  · decide
  · decide
  · decide
  · decide


/-! ### Number scanner (`goscanner.x:317-404`, decimal/exponent/suffix and
    prefix branches; see gaps for malformed multi-exponent corners) -/

def gsIsDec (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)
def gsIsHexDigit (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102))
def gsIsOctDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 55)
def gsIsBinDigit (c : Nat) : Bool := decide (c = 48 ∨ c = 49)
def gsIsHexU (c : Nat) : Bool := gsIsHexDigit c || c = 95
def gsIsOctU (c : Nat) : Bool := gsIsOctDigit c || c = 95
def gsIsBinU (c : Nat) : Bool := gsIsBinDigit c || c = 95

private def gsTake_spec (p : Nat → Bool) : ∀ l,
    l = (gsIdentTail p l).1 ++ (gsIdentTail p l).2 ∧
    (∀ x, x ∈ (gsIdentTail p l).1 → p x = true) ∧
    ((gsIdentTail p l).2 = [] ∨
      ∃ d ds, (gsIdentTail p l).2 = d :: ds ∧ p d = false) := by
  intro l
  induction l with
  | nil => simp [gsIdentTail]
  | cons c rest ih =>
      simp only [gsIdentTail]
      by_cases hc : p c = true
      · rw [ite_eq_left hc]
        obtain ⟨hsplit, hall, hstop⟩ := ih
        refine ⟨?_, ?_, hstop⟩
        · simp only [List.cons_append]
          exact congrArg (List.cons c) hsplit
        · intro x hx
          rcases List.mem_cons.mp hx with rfl | hx'
          · exact hc
          · exact hall x hx'
      · rw [ite_eq_right hc]
        refine ⟨by simp, ?_, Or.inr ⟨c, rest, rfl, ?_⟩⟩
        · intro x hx; simp at hx
        · simpa using hc

private def append_right_congr {a b c : List Nat} (h : b = c) :
    a ++ b = a ++ c := congrArg (fun x => a ++ x) h

/-- Exponent continuation after `p`/`P`: optional sign and decimal digits. -/
def gsExpScan (pch : Nat) (rest : List Nat) : List Nat × List Nat :=
  match rest with
  | [] => ([pch], [])
  | s :: r =>
      if s = 43 ∨ s = 45 then
        let dig := gsIdentTail gsIsDec r
        ([pch, s] ++ dig.1, dig.2)
      else
        let dig := gsIdentTail gsIsDec (s :: r)
        ([pch] ++ dig.1, dig.2)

/-- Decimal loop after the first character: digits/underscores, one `.`,
    exponent branch (optional sign + digits), stopping elsewhere. -/
def gsDecLoop : List Nat → Bool → List Nat × List Nat × Bool
  | [], f => ([], [], f)
  | c :: rest, f =>
      if gsIsDec c = true ∨ c = 95 then
        let r := gsDecLoop rest f
        (c :: r.1, r.2.1, r.2.2)
      else if c = 46 ∧ f = false then
        let r := gsDecLoop rest true
        (c :: r.1, r.2.1, r.2.2)
      else if c = 101 ∨ c = 69 then
        match rest with
        | [] => ([c], [], true)
        | s :: r =>
            if s = 43 ∨ s = 45 then
              let dig := gsIdentTail gsIsDec r
              (c :: (s :: dig.1), dig.2, true)
            else
              let dig := gsIdentTail gsIsDec (s :: r)
              (c :: dig.1, dig.2, true)
      else ([], c :: rest, f)

def gsHexScan (rest : List Nat) : List Nat × List Nat × Nat :=
  let h1 := gsIdentTail gsIsHexU rest
  match h1.2 with
  | 46 :: r =>
      let h2 := gsIdentTail gsIsHexU r
      let b := h1.1 ++ [46] ++ h2.1
      match h2.2 with
      | c :: r2 =>
          if c = 112 ∨ c = 80 then
            let e := gsExpScan c r2
            (b ++ e.1, e.2, 6)
          else (b, h2.2, 6)
      | [] => (b, [], 6)
  | c :: r2 =>
      if c = 112 ∨ c = 80 then
        let e := gsExpScan c r2
        (h1.1 ++ e.1, e.2, 6)
      else (h1.1, h1.2, 5)
  | [] => (h1.1, [], 5)

def gsFinishDecimal (first : Nat) (rest : List Nat) :
    List Nat × List Nat × Nat :=
  let d := gsDecLoop rest false
  let body0 := first :: d.1
  match d.2.1 with
  | [] => (body0, [], if d.2.2 then 6 else 5)
  | e :: r2 =>
      if e = 105 then (body0 ++ [105], r2, 7)
      else (body0, e :: r2, if d.2.2 then 6 else 5)

def gsScanNumber (input : List Nat) : List Nat × List Nat × Nat :=
  match input with
  | [] => ([], [], 0)
  | c :: rest =>
      if c = 48 then
        match rest with
        | second :: r =>
            if second = 120 ∨ second = 88 then
              let h := gsHexScan r
              ([48, second] ++ h.1, h.2.1, h.2.2)
            else if second = 98 ∨ second = 66 then
              let d := gsIdentTail gsIsBinU r
              ([48, second] ++ d.1, d.2, 5)
            else if second = 111 ∨ second = 79 then
              let d := gsIdentTail gsIsOctU r
              ([48, second] ++ d.1, d.2, 5)
            else gsFinishDecimal 48 (second :: r)
        | [] => gsFinishDecimal 48 []
      else gsFinishDecimal c rest

private def gsExpScan_split (pch : Nat) : ∀ rest,
    ∃ suf, pch :: rest = (gsExpScan pch rest).1 ++ suf := by
  intro rest
  cases rest with
  | nil => exact ⟨[], rfl⟩
  | cons s r =>
      unfold gsExpScan
      dsimp only
      by_cases hs : s = 43 ∨ s = 45
      · rw [ite_eq_left hs]
        refine ⟨(gsIdentTail gsIsDec r).2, ?_⟩
        have hsplit := (gsTake_spec gsIsDec r).1
        calc pch :: s :: r = pch :: s :: ((gsIdentTail gsIsDec r).1 ++
              (gsIdentTail gsIsDec r).2) := congrArg (fun x => pch :: s :: x) hsplit
          _ = ([pch, s] ++ (gsIdentTail gsIsDec r).1) ++
                (gsIdentTail gsIsDec r).2 := by simp [List.append_assoc]
      · rw [ite_eq_right hs]
        refine ⟨(gsIdentTail gsIsDec (s :: r)).2, ?_⟩
        have hsplit := (gsTake_spec gsIsDec (s :: r)).1
        calc pch :: s :: r = pch :: ((gsIdentTail gsIsDec (s :: r)).1 ++
              (gsIdentTail gsIsDec (s :: r)).2) := congrArg (fun x => pch :: x) hsplit
          _ = ([pch] ++ (gsIdentTail gsIsDec (s :: r)).1) ++
                (gsIdentTail gsIsDec (s :: r)).2 := by simp [List.append_assoc]

private def gsDecLoop_split : ∀ rest f,
    let d := gsDecLoop rest f
    rest = d.1 ++ d.2.1 := by
  intro rest
  induction rest with
  | nil => intro f; rfl
  | cons c rest ih =>
      intro f
      unfold gsDecLoop
      by_cases hd : gsIsDec c = true ∨ c = 95
      · rw [ite_eq_left hd]
        have h := ih f
        simp only [List.cons_append]
        exact congrArg (List.cons c) h
      · rw [ite_eq_right hd]
        by_cases hdot : c = 46 ∧ f = false
        · rw [ite_eq_left hdot]
          have h := ih true
          simp only [List.cons_append]
          exact congrArg (List.cons c) h
        · rw [ite_eq_right hdot]
          by_cases hexp : c = 101 ∨ c = 69
          · rw [ite_eq_left hexp]
            cases rest with
            | nil => rfl
            | cons s r =>
                dsimp only
                by_cases hs : s = 43 ∨ s = 45
                · rw [ite_eq_left hs]
                  refine congrArg (List.cons c) ?_
                  have hsplit := (gsTake_spec gsIsDec r).1
                  calc s :: r = s :: ((gsIdentTail gsIsDec r).1 ++
                        (gsIdentTail gsIsDec r).2) := congrArg (fun x => s :: x) hsplit
                    _ = (s :: (gsIdentTail gsIsDec r).1) ++
                          (gsIdentTail gsIsDec r).2 := by simp [List.append_assoc]
                · rw [ite_eq_right hs]
                  refine congrArg (List.cons c) ?_
                  exact (gsTake_spec gsIsDec (s :: r)).1
          · rw [ite_eq_right hexp]
            rfl

private def gsFinishDecimal_split (first : Nat) (rest : List Nat) :
    ∃ suf, first :: rest = (gsFinishDecimal first rest).1 ++ suf := by
  unfold gsFinishDecimal
  dsimp only
  have dsplit := gsDecLoop_split rest false
  cases hrem : (gsDecLoop rest false).2.1 with
  | nil =>
      dsimp only
      refine ⟨[], ?_⟩
      have hrest : rest = (gsDecLoop rest false).1 ++ [] :=
        Eq.trans dsplit (append_right_congr hrem)
      have hcons := congrArg (List.cons first) hrest
      have hgoal : first :: ((gsDecLoop rest false).1 ++ []) =
          (first :: (gsDecLoop rest false).1) ++ [] := by
        simp [List.append_assoc]
      exact Eq.trans hcons hgoal
  | cons h r2 =>
      dsimp only
      by_cases hi : h = 105
      · rw [ite_eq_left hi]
        refine ⟨r2, ?_⟩
        have hrest : rest = (gsDecLoop rest false).1 ++ (h :: r2) :=
          Eq.trans dsplit (append_right_congr hrem)
        have hcons := congrArg (List.cons first) hrest
        have hgoal : first :: ((gsDecLoop rest false).1 ++ (h :: r2)) =
            ((first :: (gsDecLoop rest false).1) ++ [105]) ++ r2 := by
          rw [hi]; simp [List.append_assoc]
        exact Eq.trans hcons hgoal
      · rw [ite_eq_right hi]
        refine ⟨h :: r2, ?_⟩
        exact Eq.trans dsplit (append_right_congr hrem) |> fun h' => by
          have hc := congrArg (List.cons first) h'
          have hgoal : first :: ((gsDecLoop rest false).1 ++ (h :: r2)) =
              (first :: (gsDecLoop rest false).1) ++ (h :: r2) := by
            simp [List.append_assoc]
          exact Eq.trans hc hgoal

theorem goscanner_scan_number_contract
    (pch first : Nat) (rest : List Nat) :
    (∀ rest, ∃ suf, pch :: rest = (gsExpScan pch rest).1 ++ suf) ∧
    (∀ rest f, rest = (gsDecLoop rest f).1 ++ (gsDecLoop rest f).2.1) ∧
    (∀ first rest, ∃ suf, first :: rest =
      (gsFinishDecimal first rest).1 ++ suf) ∧
    (∀ input, (∀ s r, input = 48 :: s :: r → ¬(s = 120 ∨ s = 88)) →
      ∃ suf, input = (gsScanNumber input).1 ++ suf) ∧
    gsScanNumber [] = ([], [], 0) ∧
    gsScanNumber (strC "123+") = (strC "123", strC "+", 5) ∧
    gsScanNumber (strC "12.5+") = (strC "12.5", strC "+", 6) ∧
    gsScanNumber (strC "1e+2") = (strC "1e+2", strC "", 6) ∧
    gsScanNumber (strC "12e") = (strC "12e", strC "", 6) ∧
    gsScanNumber (strC "42i") = (strC "42i", strC "", 7) ∧
    gsScanNumber (strC "0xFF") = (strC "0xFF", strC "", 5) ∧
    gsScanNumber (strC "0x1p2") = (strC "0x1p2", strC "", 6) ∧
    gsScanNumber (strC "0x1.8p1") = (strC "0x1.8p1", strC "", 6) ∧
    gsScanNumber (strC "0b1010") = (strC "0b1010", strC "", 5) ∧
    gsScanNumber (strC "0o77") = (strC "0o77", strC "", 5) ∧
    gsScanNumber (strC "0") = (strC "0", strC "", 5) ∧
    gsScanNumber (strC ".5") = (strC ".5", strC "", 5) ∧
    gsScanNumber (strC "1x") = (strC "1", strC "x", 5) := by
  have hexp := gsExpScan_split pch
  have hdec := gsDecLoop_split
  have hfin := gsFinishDecimal_split
  have hsplit_nohex : ∀ input,
      (∀ s r, input = 48 :: s :: r → ¬(s = 120 ∨ s = 88)) →
      ∃ suf, input = (gsScanNumber input).1 ++ suf := by
    intro input hnohex
    cases input with
    | nil => exact ⟨[], rfl⟩
    | cons c rest =>
        by_cases h0 : c = 48
        · subst h0
          cases rest with
          | nil => exact ⟨[], rfl⟩
          | cons s r =>
              simp only [gsScanNumber]
              by_cases hx : s = 120 ∨ s = 88
              · exact absurd hx (hnohex s r rfl)
              · rw [ite_eq_right hx]
                by_cases hb : s = 98 ∨ s = 66
                · rw [ite_eq_left hb]
                  refine ⟨(gsIdentTail gsIsBinU r).2, ?_⟩
                  have hd := (gsTake_spec gsIsBinU r).1
                  calc 48 :: s :: r = 48 :: s :: ((gsIdentTail gsIsBinU r).1 ++
                        (gsIdentTail gsIsBinU r).2) := congrArg (fun x => 48 :: s :: x) hd
                    _ = (48 :: s :: (gsIdentTail gsIsBinU r).1) ++
                          (gsIdentTail gsIsBinU r).2 := by simp [List.append_assoc]
                · rw [ite_eq_right hb]
                  by_cases ho : s = 111 ∨ s = 79
                  · rw [ite_eq_left ho]
                    refine ⟨(gsIdentTail gsIsOctU r).2, ?_⟩
                    have hd := (gsTake_spec gsIsOctU r).1
                    calc 48 :: s :: r = 48 :: s :: ((gsIdentTail gsIsOctU r).1 ++
                          (gsIdentTail gsIsOctU r).2) := congrArg (fun x => 48 :: s :: x) hd
                      _ = (48 :: s :: (gsIdentTail gsIsOctU r).1) ++
                            (gsIdentTail gsIsOctU r).2 := by simp [List.append_assoc]
                  · rw [ite_eq_right ho]
                    exact gsFinishDecimal_split 48 (s :: r)
        · simp only [gsScanNumber]
          rw [ite_eq_right h0]
          exact gsFinishDecimal_split c rest
  have he0 : gsScanNumber [] = ([], [], 0) := by decide
  have he1 : gsScanNumber (strC "123+") = (strC "123", strC "+", 5) := by decide
  have he2 : gsScanNumber (strC "12.5+") = (strC "12.5", strC "+", 6) := by decide
  have he3 : gsScanNumber (strC "1e+2") = (strC "1e+2", strC "", 6) := by decide
  have he4 : gsScanNumber (strC "12e") = (strC "12e", strC "", 6) := by decide
  have he5 : gsScanNumber (strC "42i") = (strC "42i", strC "", 7) := by decide
  have he6 : gsScanNumber (strC "0xFF") = (strC "0xFF", strC "", 5) := by decide
  have he7 : gsScanNumber (strC "0x1p2") = (strC "0x1p2", strC "", 6) := by decide
  have he8 : gsScanNumber (strC "0x1.8p1") = (strC "0x1.8p1", strC "", 6) := by decide
  have he9 : gsScanNumber (strC "0b1010") = (strC "0b1010", strC "", 5) := by decide
  have he10 : gsScanNumber (strC "0o77") = (strC "0o77", strC "", 5) := by decide
  have he11 : gsScanNumber (strC "0") = (strC "0", strC "", 5) := by decide
  have he12 : gsScanNumber (strC ".5") = (strC ".5", strC "", 5) := by decide
  have he13 : gsScanNumber (strC "1x") = (strC "1", strC "x", 5) := by decide
  exact ⟨hexp, hdec, hfin, hsplit_nohex, he0, he1, he2, he3, he4, he5, he6, he7,
    he8, he9, he10, he11, he12, he13⟩

end GoScannerMoreF



/-! ## `gofstest.x` — child extraction, list-dir collection, all_names, glob -/

namespace GoFstestMoreF

/-! ### Prefix stripping and first child segment (`gofstest.x:240-335`) -/

def gfStripPrefix : List Nat → List Nat → Option (List Nat)
  | [], rest => some rest
  | _, [] => none
  | a :: as, b :: bs =>
      if a = b then gfStripPrefix as bs else none

private def gfStripPrefix_some_iff : ∀ (pre key rest : List Nat),
    gfStripPrefix pre key = some rest ↔ key = pre ++ rest := by
  intro pre
  induction pre with
  | nil =>
      intro key rest
      simp [gfStripPrefix]
  | cons a as ih =>
      intro key rest
      cases key with
      | nil =>
          constructor
          · intro h; simp [gfStripPrefix] at h
          · intro h; simp at h
      | cons b bs =>
          unfold gfStripPrefix
          by_cases hab : a = b
          · subst hab
            rw [ite_eq_left rfl]
            have hih := ih bs rest
            constructor
            · intro h
              simp only [List.cons_append]
              exact congrArg (List.cons a) (hih.mp h)
            · intro h
              simp only [List.cons_append] at h
              injection h with _ ht
              exact hih.mpr ht
          · rw [ite_eq_right hab]
            constructor
            · intro h; simp at h
            · intro h
              simp only [List.cons_append] at h
              injection h with hh _
              exact absurd hh.symm hab


/-- `gfFirstSeg` scans to the first slash; returns `(segment, hadSlash)`. -/
def gfFirstSeg : List Nat → List Nat × Bool
  | [] => ([], false)
  | c :: rest =>
      if c = 47 then ([], true)
      else
        let r := gfFirstSeg rest
        (c :: r.1, r.2)

private def gfFirstSeg_cons (c : Nat) (rest : List Nat) :
    gfFirstSeg (c :: rest) =
      if c = 47 then ([], true)
      else (c :: (gfFirstSeg rest).1, (gfFirstSeg rest).2) := by
  conv =>
    lhs
    unfold gfFirstSeg

private def gfFirstSeg_spec : ∀ l,
    (∃ suf, l = (gfFirstSeg l).1 ++ suf) ∧
    ((gfFirstSeg l).2 = false → (gfFirstSeg l).1 = l) ∧
    ((gfFirstSeg l).2 = true →
      ∃ tail, l = (gfFirstSeg l).1 ++ 47 :: tail) ∧
    47 ∉ (gfFirstSeg l).1 := by
  intro l
  induction l with
  | nil => simp [gfFirstSeg]
  | cons c rest ih =>
      rw [gfFirstSeg_cons]
      by_cases hc : c = 47
      · rw [ite_eq_left hc]
        refine ⟨⟨c :: rest, ?_⟩, ?_, ?_, ?_⟩
        · simp
        · intro hf; simp at hf
        · intro _; exact ⟨rest, by simp [hc]⟩
        · decide
      · rw [ite_eq_right hc]
        obtain ⟨hsplit, hnodir, hdir, hnoslash⟩ := ih
        obtain ⟨suf, hsuf⟩ := hsplit
        refine ⟨?_, ?_, ?_, ?_⟩
        · refine ⟨suf, ?_⟩
          simp only [List.cons_append]
          exact congrArg (List.cons c) hsuf
        · intro hf
          have hr := hnodir hf
          simp only [List.cons_append]
          exact congrArg (List.cons c) hr
        · intro ht
          obtain ⟨tail, htail⟩ := hdir ht
          refine ⟨tail, ?_⟩
          simp only [List.cons_append]
          exact congrArg (List.cons c) htail
        · intro hm
          rcases List.mem_cons.mp hm with hcc | hrest
          · exact hc hcc.symm
          · exact hnoslash hrest

/-- Child segment of `key` after `pre`, mirroring `list_dir`'s rest scan.
    Returns `some (child, impliedDir)` when the child is nonempty. -/
def gfChildOf (pre key : List Nat) : Option (List Nat × Bool) :=
  match gfStripPrefix pre key with
  | none => none
  | some rest =>
      let f := gfFirstSeg rest
      if f.1 = [] then none else some (f.1, f.2)

private def gfChildOf_some_iff (pre key child : List Nat) (imp : Bool) :
    gfChildOf pre key = some (child, imp) ↔
      ∃ rest, key = pre ++ rest ∧ (gfFirstSeg rest).1 = child ∧
        (gfFirstSeg rest).2 = imp ∧ child ≠ [] := by
  unfold gfChildOf
  cases hsp : gfStripPrefix pre key with
  | none =>
      constructor
      · intro h; simp at h
      · rintro ⟨rest, hk, _⟩
        have := (gfStripPrefix_some_iff pre key rest).mpr hk
        rw [this] at hsp
        simp at hsp
  | some rest =>
      have hk : key = pre ++ rest := (gfStripPrefix_some_iff pre key rest).mp hsp
      dsimp only
      by_cases hempty : (gfFirstSeg rest).1 = []
      · have hiff : (if (gfFirstSeg rest).1 = [] then
            (none : Option (List Nat × Bool))
          else some ((gfFirstSeg rest).1, (gfFirstSeg rest).2)) = none := by
          rw [ite_eq_left hempty]
        rw [hiff]
        constructor
        · intro h; simp at h
        · rintro ⟨rest', hk', hchild, _, hne⟩
          have heq : pre ++ rest' = pre ++ rest := by
            rw [← hk', hk]
          have hrest : rest' = rest := List.append_cancel_left heq
          subst hrest
          rw [hchild] at hempty
          exfalso
          exact hne hempty
      · have hiff : (if (gfFirstSeg rest).1 = [] then
            (none : Option (List Nat × Bool))
          else some ((gfFirstSeg rest).1, (gfFirstSeg rest).2)) =
            some ((gfFirstSeg rest).1, (gfFirstSeg rest).2) := by
          rw [ite_eq_right hempty]
        rw [hiff]
        constructor
        · intro h
          injection h with hpair
          injection hpair with hc hi
          refine ⟨rest, hk, hc, hi, ?_⟩
          rw [← hc]; exact hempty
        · rintro ⟨rest', hk', hchild, himp, _⟩
          have heq : pre ++ rest' = pre ++ rest := by
            rw [← hk', hk]
          have hrest : rest' = rest := List.append_cancel_left heq
          subst hrest
          simp [hchild, himp]

/-- Full scanner entry: skip the root key `.` and OR the implied-dir flag
    with the direct key's directory mode. -/
def gfChildEntry (pre key : List Nat) (dir : Bool) :
    Option (List Nat × Bool) :=
  if key = [46] then none
  else match gfChildOf pre key with
    | none => none
    | some (child, imp) => some (child, imp || dir)

theorem gofstest_child_extract_contract
    (pre key child rest : List Nat) (imp : Bool) (d : Nat) :
    (gfFirstSeg [] = ([], false)) ∧
    (gfFirstSeg (47 :: rest) = ([], true)) ∧
    (d ≠ 47 →
      gfFirstSeg (d :: rest) = (d :: (gfFirstSeg rest).1, (gfFirstSeg rest).2)) ∧
    (gfStripPrefix pre key = some rest ↔ key = pre ++ rest) ∧
    (gfStripPrefix [] key = some key) ∧
    (gfChildOf pre key = some (child, imp) →
      ∃ r, key = pre ++ r ∧ (gfFirstSeg r).1 = child ∧
        (gfFirstSeg r).2 = imp ∧ child ≠ []) ∧
    (gfChildOf pre key = none →
      ∀ c i, gfChildOf pre key ≠ some (c, i)) ∧
    (gfChildEntry pre [46] true = none) ∧
    (key ≠ [46] → gfChildEntry pre key true =
      match gfChildOf pre key with
      | none => none
      | some (c, i) => some (c, i || true)) ∧
    gfChildOf [] (strC "a/b") = some (strC "a", true) ∧
    gfChildOf (strC "a/") (strC "a/b/c") = some (strC "b", true) ∧
    gfChildOf [] (strC "ab") = some (strC "ab", false) ∧
    gfChildOf [] (strC "/x") = none ∧
    gfChildOf [] [] = none ∧
    gfChildEntry [] (strC "a/b") false = some (strC "a", true) ∧
    gfChildEntry [] (strC "a") false = some (strC "a", false) ∧
    gfChildEntry [] (strC "a") true = some (strC "a", true) ∧
    gfChildEntry [] (strC ".") true = none := by
  have hsome := gfChildOf_some_iff pre key child imp
  have hge : gfFirstSeg (47 :: rest) = ([], true) := by
    unfold gfFirstSeg; rfl
  have hgn : gfFirstSeg [] = ([], false) := rfl
  refine ⟨hgn, hge, ?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide⟩
  · intro hd
    rw [gfFirstSeg_cons, ite_eq_right hd]
  · exact gfStripPrefix_some_iff pre key rest
  · simp [gfStripPrefix]
  · intro h
    exact hsome.mp h
  · intro hn c i hci
    rw [hn] at hci
    simp at hci
  · rfl
  · intro hne
    unfold gfChildEntry
    rw [ite_eq_right hne]


/-! ### List-dir entry collection (`gofstest.x:240-335`) -/

def gfMergeEntry (name : List Nat) (flag : Bool) :
    List (List Nat × Bool) → List (List Nat × Bool)
  | [] => [(name, flag)]
  | (n, d) :: rest =>
      if n = name then (n, d || flag) :: rest
      else (n, d) :: gfMergeEntry name flag rest

private def gfMergeEntry_names : ∀ (name : List Nat) (flag : Bool)
    (l : List (List Nat × Bool)) (x : List Nat),
    x ∈ (gfMergeEntry name flag l).map Prod.fst ↔
      x = name ∨ x ∈ l.map Prod.fst := by
  intro name flag l
  induction l with
  | nil =>
      intro x
      simp [gfMergeEntry]
  | cons p rest ih =>
      intro x
      rcases p with ⟨n, d⟩
      unfold gfMergeEntry
      by_cases h : n = name
      · rw [ite_eq_left h]
        simp [h, ih, or_assoc, or_left_comm]
      · rw [ite_eq_right h]
        simp [h, ih, or_assoc, or_left_comm]

private def orSwapLeft (a b c : Prop) : a ∨ b ∨ c ↔ b ∨ a ∨ c := by
  constructor
  · rintro (ha | hb | hc)
    · exact Or.inr (Or.inl ha)
    · exact Or.inl hb
    · exact Or.inr (Or.inr hc)
  · rintro (hb | ha | hc)
    · exact Or.inr (Or.inl hb)
    · exact Or.inl ha
    · exact Or.inr (Or.inr hc)

private def gfMergeEntry_true : ∀ (name : List Nat) (flag : Bool)
    (l : List (List Nat × Bool)) (x : List Nat),
    (x, true) ∈ gfMergeEntry name flag l ↔
      (x = name ∧ flag = true) ∨ (x, true) ∈ l := by
  intro name flag l
  induction l with
  | nil =>
      intro x
      simp [gfMergeEntry]
  | cons p rest ih =>
      intro x
      rcases p with ⟨n, d⟩
      unfold gfMergeEntry
      by_cases h : n = name
      · rw [ite_eq_left h]
        cases d <;> cases flag <;> simp [List.mem_cons, ih, h] <;>
          try exact orSwapLeft _ _ _
      · rw [ite_eq_right h]
        cases d <;> cases flag <;> simp [List.mem_cons, ih, h] <;>
          try exact orSwapLeft _ _ _

def gfNoDupNames : List (List Nat × Bool) → Prop
  | [] => True
  | (n, _) :: rest => n ∉ rest.map Prod.fst ∧ gfNoDupNames rest

private def gfMergeEntry_nodup (name : List Nat) (flag : Bool)
    (l : List (List Nat × Bool)) (hl : gfNoDupNames l) :
    gfNoDupNames (gfMergeEntry name flag l) := by
  induction l with
  | nil => simp [gfMergeEntry, gfNoDupNames]
  | cons p rest ih =>
      rcases p with ⟨n, d⟩
      rcases hl with ⟨hnmem, hrest⟩
      unfold gfMergeEntry
      by_cases h : n = name
      · rw [ite_eq_left h]
        exact ⟨hnmem, hrest⟩
      · rw [ite_eq_right h]
        refine ⟨?_, ih hrest⟩
        intro hmem
        rw [gfMergeEntry_names] at hmem
        rcases hmem with hx | hx
        · exact h hx
        · exact hnmem hx

def gfStepAcc (pre key : List Nat) (dir : Bool)
    (acc : List (List Nat × Bool)) : List (List Nat × Bool) :=
  if key = [46] then acc
  else
    match gfChildOf pre key with
    | none => acc
    | some (child, imp) => gfMergeEntry child (imp || dir) acc

private def gfStepAcc_names (pre key : List Nat) (dir : Bool)
    (acc : List (List Nat × Bool)) (x : List Nat) :
    x ∈ (gfStepAcc pre key dir acc).map Prod.fst ↔
      x ∈ acc.map Prod.fst ∨
        (key ≠ [46] ∧ ∃ c i, gfChildOf pre key = some (c, i) ∧ x = c) := by
  unfold gfStepAcc
  by_cases hk : key = [46]
  · rw [ite_eq_left hk]
    simp [hk]
  · rw [ite_eq_right hk]
    cases hc : gfChildOf pre key with
    | none =>
        simp only [List.not_mem_nil, false_or]
        constructor
        · intro h; exact Or.inl h
        · intro h
          rcases h with h | ⟨_, c, i, hsome, _⟩
          · exact h
          · simp at hsome
    | some ce =>
        rcases ce with ⟨c, i⟩
        rw [gfMergeEntry_names]
        constructor
        · rintro (hx | hacc)
          · exact Or.inr ⟨hk, ⟨c, i, rfl, hx⟩⟩
          · exact Or.inl hacc
        · rintro (hacc | ⟨hk', c', i', hsome, hx⟩)
          · exact Or.inr hacc
          · injection hsome with hp
            injection hp with hc' hi'
            subst hc'; subst hi'
            exact Or.inl hx

private def gfStepAcc_true (pre key : List Nat) (dir : Bool)
    (acc : List (List Nat × Bool)) (x : List Nat) :
    (x, true) ∈ gfStepAcc pre key dir acc ↔
      (x, true) ∈ acc ∨
        (key ≠ [46] ∧ ∃ c i, gfChildOf pre key = some (c, i) ∧
          x = c ∧ (i || dir) = true) := by
  unfold gfStepAcc
  by_cases hk : key = [46]
  · rw [ite_eq_left hk]
    simp [hk]
  · rw [ite_eq_right hk]
    cases hc : gfChildOf pre key with
    | none =>
        simp only [List.not_mem_nil, false_or]
        constructor
        · intro h; exact Or.inl h
        · intro h
          rcases h with h | ⟨_, c, i, hsome, _, _⟩
          · exact h
          · simp at hsome
    | some ce =>
        rcases ce with ⟨c, i⟩
        rw [gfMergeEntry_true]
        constructor
        · rintro (⟨hx, hf⟩ | hacc)
          · exact Or.inr ⟨hk, ⟨c, i, rfl, hx, hf⟩⟩
          · exact Or.inl hacc
        · rintro (hacc | ⟨hk', c', i', hsome, hx, hf⟩)
          · exact Or.inr hacc
          · injection hsome with hp
            injection hp with hc' hi'
            subst hc'; subst hi'
            exact Or.inl ⟨hx, hf⟩

def gfCollectAux (pre : List Nat) :
    List (List Nat × Bool) → List (List Nat × Bool) → List (List Nat × Bool)
  | [], acc => acc
  | (key, dir) :: rest, acc =>
      gfCollectAux pre rest (gfStepAcc pre key dir acc)

def gfCollect (pre : List Nat) (keys : List (List Nat × Bool)) :
    List (List Nat × Bool) :=
  gfCollectAux pre keys []

def gfDirPrefix (name : List Nat) : List Nat :=
  if name = [46] then [] else name ++ [47]

private def gfCollectAux_names (pre : List Nat) :
    ∀ (keys : List (List Nat × Bool)) (acc : List (List Nat × Bool))
      (x : List Nat),
      x ∈ (gfCollectAux pre keys acc).map Prod.fst ↔
        x ∈ acc.map Prod.fst ∨
          ∃ key dir, (key, dir) ∈ keys ∧ key ≠ [46] ∧
            ∃ c i, gfChildOf pre key = some (c, i) ∧ x = c := by
  intro keys
  induction keys with
  | nil =>
      intro acc x
      simp [gfCollectAux]
  | cons p rest ih =>
      intro acc x
      rcases p with ⟨key, dir⟩
      unfold gfCollectAux
      rw [ih (gfStepAcc pre key dir acc) x]
      rw [gfStepAcc_names pre key dir acc x]
      constructor
      · rintro ((hacc | hkey) | hrest)
        · exact Or.inl hacc
        · exact Or.inr ⟨key, dir, by simp, hkey.1, hkey.2⟩
        · rcases hrest with ⟨k, d, hmem, hk, hc⟩
          exact Or.inr ⟨k, d, by simp [hmem], hk, hc⟩
      · rintro (hacc | ⟨k, d, hmem, hk, hc⟩)
        · exact Or.inl (Or.inl hacc)
        · rcases List.mem_cons.mp hmem with heq | hrest
          · injection heq with hk' hd'
            subst hk'; subst hd'
            exact Or.inl (Or.inr ⟨hk, hc⟩)
          · exact Or.inr ⟨k, d, hrest, hk, hc⟩

private def gfCollectAux_true (pre : List Nat) :
    ∀ (keys : List (List Nat × Bool)) (acc : List (List Nat × Bool))
      (x : List Nat),
      (x, true) ∈ gfCollectAux pre keys acc ↔
        (x, true) ∈ acc ∨
          ∃ key dir, (key, dir) ∈ keys ∧ key ≠ [46] ∧
            ∃ c i, gfChildOf pre key = some (c, i) ∧ x = c ∧
              (i || dir) = true := by
  intro keys
  induction keys with
  | nil =>
      intro acc x
      simp [gfCollectAux]
  | cons p rest ih =>
      intro acc x
      rcases p with ⟨key, dir⟩
      unfold gfCollectAux
      rw [ih (gfStepAcc pre key dir acc) x]
      rw [gfStepAcc_true pre key dir acc x]
      constructor
      · rintro ((hacc | hkey) | hrest)
        · exact Or.inl hacc
        · exact Or.inr ⟨key, dir, by simp, hkey.1, hkey.2⟩
        · rcases hrest with ⟨k, d, hmem, hk, hc⟩
          exact Or.inr ⟨k, d, by simp [hmem], hk, hc⟩
      · rintro (hacc | ⟨k, d, hmem, hk, hc⟩)
        · exact Or.inl (Or.inl hacc)
        · rcases List.mem_cons.mp hmem with heq | hrest
          · injection heq with hk' hd'
            subst hk'; subst hd'
            exact Or.inl (Or.inr ⟨hk, hc⟩)
          · exact Or.inr ⟨k, d, hrest, hk, hc⟩

private def gfStepAcc_nodup (pre key : List Nat) (dir : Bool)
    (acc : List (List Nat × Bool)) (hacc : gfNoDupNames acc) :
    gfNoDupNames (gfStepAcc pre key dir acc) := by
  unfold gfStepAcc
  by_cases hk : key = [46]
  · rw [ite_eq_left hk]
    exact hacc
  · rw [ite_eq_right hk]
    cases hc : gfChildOf pre key with
    | none => exact hacc
    | some ce =>
        rcases ce with ⟨c, i⟩
        exact gfMergeEntry_nodup c (i || dir) acc hacc

private def gfCollectAux_nodup (pre : List Nat) :
    ∀ (keys : List (List Nat × Bool)) (acc : List (List Nat × Bool)),
      gfNoDupNames acc →
      gfNoDupNames (gfCollectAux pre keys acc) := by
  intro keys
  induction keys with
  | nil => intro acc h; exact h
  | cons p rest ih =>
      intro acc hacc
      rcases p with ⟨key, dir⟩
      unfold gfCollectAux
      exact ih (gfStepAcc pre key dir acc) (gfStepAcc_nodup pre key dir acc hacc)

theorem gofstest_list_dir_collect_contract
    (pre key child : List Nat) (dir imp : Bool) (rest : List Nat)
    (keys : List (List Nat × Bool)) (x : List Nat) :
    (gfDirPrefix [46] = []) ∧
    (key ≠ [46] → gfDirPrefix key = key ++ [47]) ∧
    (gfCollect pre [] = []) ∧
    (gfNoDupNames (gfCollect pre keys)) ∧
    (x ∈ (gfCollect pre keys).map Prod.fst ↔
      ∃ k d, (k, d) ∈ keys ∧ k ≠ [46] ∧
        ∃ c i, gfChildOf pre k = some (c, i) ∧ x = c) ∧
    ((x, true) ∈ gfCollect pre keys ↔
      ∃ k d, (k, d) ∈ keys ∧ k ≠ [46] ∧
        ∃ c i, gfChildOf pre k = some (c, i) ∧ x = c ∧ (i || d) = true) ∧
    ((x, true) ∈ gfCollect pre keys →
      x ∈ (gfCollect pre keys).map Prod.fst) ∧
    gfMergeEntry (strC "a") true [(strC "a", false)] =
      [(strC "a", true)] ∧
    gfMergeEntry (strC "a") false [] = [(strC "a", false)] ∧
    gfMergeEntry (strC "b") true [(strC "a", false)] =
      [(strC "a", false), (strC "b", true)] ∧
    gfCollect [] [(strC "a", false), (strC "a/b", false)] =
      [(strC "a", true)] ∧
    gfCollect (strC "a/") [(strC "a/b/c", false)] =
      [(strC "b", true)] := by
  have hdn : gfNoDupNames (gfCollectAux pre keys []) :=
    gfCollectAux_nodup pre keys [] trivial
  have hnm := gfCollectAux_names pre keys [] x
  have htr := gfCollectAux_true pre keys [] x
  refine ⟨by decide, ?_, rfl, by simpa [gfCollect] using hdn, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide⟩
  · intro hk
    unfold gfDirPrefix
    rw [ite_eq_right hk]
  · simpa [gfCollect] using hnm
  · simpa [gfCollect] using htr
  · intro htrue
    have hmem := (htr.mp htrue)
    rcases hmem with hnil | ⟨k, d, hk, hne, c, i, hc, hx, hf⟩
    · simp at hnil
    · have hnames := hnm.mpr (Or.inr ⟨k, d, hk, hne, c, i, hc, hx⟩)
      simpa [gfCollect] using hnames


/-! ### `all_names` ancestor closure (`gofstest.x:564-588`) -/

/-- Paths are modelled as their nonempty slash-split segments; the root path
    `.` is the empty segment list and valid file paths have nonempty,
    non-dot segments. -/
def gfSegValid (s : List Nat) : Bool := decide (s ≠ [] ∧ s ≠ [46])

def gfAllSegsValid : List (List Nat) → Bool
  | [] => true
  | s :: rest => gfSegValid s && gfAllSegsValid rest

def gfValidPath (key : List (List Nat)) : Bool :=
  (key ≠ []) && gfAllSegsValid key

def gfPathContains (p : List (List Nat)) :
    List (List (List Nat)) → Bool
  | [] => false
  | q :: qs => if p = q then true else gfPathContains p qs

private def gfPathContains_iff (p : List (List Nat))
    (names : List (List (List Nat))) :
    gfPathContains p names = true ↔ p ∈ names := by
  induction names with
  | nil => simp [gfPathContains]
  | cons q qs ih =>
      unfold gfPathContains
      by_cases h : p = q
      · rw [ite_eq_left h]
        simp [h]
      · rw [ite_eq_right h]
        rw [ih]
        simp [h]

def gfPathAdd (names : List (List (List Nat))) (p : List (List Nat)) :
    List (List (List Nat)) :=
  if gfPathContains p names then names else names ++ [p]

private def gfPathAdd_mem (names : List (List (List Nat)))
    (p x : List (List Nat)) :
    x ∈ gfPathAdd names p ↔ x ∈ names ∨ x = p := by
  unfold gfPathAdd
  by_cases h : gfPathContains p names = true
  · rw [ite_eq_left h]
    constructor
    · intro hx; exact Or.inl hx
    · rintro (hx | hxp)
      · exact hx
      · rw [hxp]
        exact (gfPathContains_iff p names).mp h
  · rw [ite_eq_right h]
    simp [List.mem_append]

def gfNoDupPaths : List (List (List Nat)) → Prop
  | [] => True
  | p :: ps => p ∉ ps ∧ gfNoDupPaths ps

private def gfNoDupPaths_app_single (names : List (List (List Nat)))
    (p : List (List Nat)) (hnd : gfNoDupPaths names) (hnot : p ∉ names) :
    gfNoDupPaths (names ++ [p]) := by
  induction names with
  | nil => simp [gfNoDupPaths]
  | cons q qs ih =>
      rcases hnd with ⟨hqnot, hqsnd⟩
      have hpnotqs : p ∉ qs := by
        intro hm; exact hnot (List.mem_cons_of_mem q hm)
      have hqnp : q ≠ p := by
        intro heq; apply hnot; rw [heq]; exact List.mem_cons_self
      have hqnot' : q ∉ qs ++ [p] := by
        intro hm
        rw [List.mem_append] at hm
        rcases hm with h | h
        · exact hqnot h
        · simp at h; exact hqnp h
      refine ⟨hqnot', ?_⟩
      exact ih hqsnd hpnotqs

private def gfPathAdd_nodup (names : List (List (List Nat)))
    (p : List (List Nat)) (hnd : gfNoDupPaths names) :
    gfNoDupPaths (gfPathAdd names p) := by
  unfold gfPathAdd
  by_cases h : gfPathContains p names = true
  · rw [ite_eq_left h]
    exact hnd
  · rw [ite_eq_right h]
    have hnot : p ∉ names := by
      intro hm; exact h ((gfPathContains_iff p names).mpr hm)
    exact gfNoDupPaths_app_single names p hnd hnot

def gfPathAddMany (names : List (List (List Nat))) :
    List (List (List Nat)) → List (List (List Nat))
  | [] => names
  | p :: ps => gfPathAddMany (gfPathAdd names p) ps

private def gfPathAddMany_mem (names ps : List (List (List Nat)))
    (x : List (List Nat)) :
    x ∈ gfPathAddMany names ps ↔ x ∈ names ∨ x ∈ ps := by
  induction ps generalizing names with
  | nil => simp [gfPathAddMany]
  | cons p ps ih =>
      unfold gfPathAddMany
      rw [ih, gfPathAdd_mem]
      constructor
      · rintro ((hx | hxp) | hps)
        · exact Or.inl hx
        · exact Or.inr (by simp [hxp])
        · exact Or.inr (List.mem_cons_of_mem p hps)
      · rintro (hx | hmem)
        · exact Or.inl (Or.inl hx)
        · rcases List.mem_cons.mp hmem with hxp | hps
          · exact Or.inl (Or.inr hxp)
          · exact Or.inr hps

private def gfPathAddMany_nodup (names ps : List (List (List Nat)))
    (hnd : gfNoDupPaths names) : gfNoDupPaths (gfPathAddMany names ps) := by
  induction ps generalizing names with
  | nil => exact hnd
  | cons p ps ih =>
      unfold gfPathAddMany
      exact ih (gfPathAdd names p) (gfPathAdd_nodup names p hnd)

def gfPrefixesAcc (pref : List (List Nat)) :
    List (List Nat) → List (List (List Nat))
  | [] => []
  | s :: rest => (pref ++ [s]) :: gfPrefixesAcc (pref ++ [s]) rest

def gfAncestors (key : List (List Nat)) : List (List (List Nat)) :=
  (gfPrefixesAcc [] key).reverse

private def gfPrefixesAcc_mem (pref key : List (List Nat))
    (x : List (List Nat)) :
    x ∈ gfPrefixesAcc pref key ↔
      ∃ k, 1 ≤ k ∧ k ≤ key.length ∧ x = pref ++ key.take k := by
  induction key generalizing pref with
  | nil =>
      constructor
      · intro h; simp [gfPrefixesAcc] at h
      · rintro ⟨k, hk1, hk2, _⟩
        simp at hk2
        omega
  | cons s rest ih =>
      unfold gfPrefixesAcc
      simp only [List.mem_cons]
      rw [ih (pref ++ [s])]
      constructor
      · rintro (rfl | ⟨k, hk1, hk2, hx⟩)
        · refine ⟨1, by decide, by simp, ?_⟩
          simp
        · refine ⟨k + 1, by omega, by simp [hk2], ?_⟩
          rw [hx]
          simp [List.append_assoc]
      · rintro ⟨k, hk1, hk2, hx⟩
        cases k with
        | zero => omega
        | succ k =>
            cases k with
            | zero =>
                left
                rw [hx]
                simp
            | succ k' =>
                right
                refine ⟨k' + 1, by omega, ?_, ?_⟩
                · simp at hk2 ⊢; omega
                · rw [hx]
                  simp [List.append_assoc]

private def gfAncestors_mem (key x : List (List Nat)) :
    x ∈ gfAncestors key ↔
      ∃ k, 1 ≤ k ∧ k ≤ key.length ∧ x = key.take k := by
  unfold gfAncestors
  rw [List.mem_reverse]
  have h := gfPrefixesAcc_mem [] key x
  simp only [List.nil_append] at h
  exact h

def gfAllNamesAux (keys : List (List (List Nat)))
    (acc : List (List (List Nat))) : List (List (List Nat)) :=
  match keys with
  | [] => acc
  | key :: rest =>
      let acc' :=
        if gfValidPath key = true then
          gfPathAddMany acc (gfAncestors key)
        else acc
      gfAllNamesAux rest acc'

def gfAllNames (keys : List (List (List Nat))) : List (List (List Nat)) :=
  gfAllNamesAux keys []

private def gfAllNamesAux_mem (keys : List (List (List Nat)))
    (acc : List (List (List Nat))) (x : List (List Nat)) :
    x ∈ gfAllNamesAux keys acc ↔
      x ∈ acc ∨ ∃ key, key ∈ keys ∧ gfValidPath key = true ∧
        x ∈ gfAncestors key := by
  induction keys generalizing acc with
  | nil => simp [gfAllNamesAux]
  | cons key rest ih =>
      unfold gfAllNamesAux
      by_cases hv : gfValidPath key = true
      · rw [ite_eq_left hv]
        rw [ih, gfPathAddMany_mem]
        constructor
        · rintro ((hacc | hanc) | hrest)
          · exact Or.inl hacc
          · exact Or.inr ⟨key, by simp, hv, hanc⟩
          · rcases hrest with ⟨k, hk, hkv, hka⟩
            exact Or.inr ⟨k, by simp [hk], hkv, hka⟩
        · rintro (hacc | ⟨k, hk, hkv, hka⟩)
          · exact Or.inl (Or.inl hacc)
          · rcases List.mem_cons.mp hk with rfl | hk'
            · exact Or.inl (Or.inr hka)
            · exact Or.inr ⟨k, hk', hkv, hka⟩
      · have hvf : gfValidPath key = false := by
          cases h : gfValidPath key <;> simp_all
        rw [ite_eq_right (by intro h; exact hv h)]
        rw [ih]
        constructor
        · rintro (hacc | hrest)
          · exact Or.inl hacc
          · rcases hrest with ⟨k, hk, hkv, hka⟩
            exact Or.inr ⟨k, by simp [hk], hkv, hka⟩
        · rintro (hacc | ⟨k, hk, hkv, hka⟩)
          · exact Or.inl hacc
          · rcases List.mem_cons.mp hk with rfl | hk'
            · rw [hvf] at hkv; simp at hkv
            · exact Or.inr ⟨k, hk', hkv, hka⟩

private def gfAllNamesAux_nodup (keys : List (List (List Nat)))
    (acc : List (List (List Nat))) (hnd : gfNoDupPaths acc) :
    gfNoDupPaths (gfAllNamesAux keys acc) := by
  induction keys generalizing acc with
  | nil => exact hnd
  | cons key rest ih =>
      unfold gfAllNamesAux
      by_cases hv : gfValidPath key = true
      · rw [ite_eq_left hv]
        exact ih (gfPathAddMany acc (gfAncestors key))
          (gfPathAddMany_nodup acc (gfAncestors key) hnd)
      · rw [ite_eq_right (by intro h; exact hv h)]
        exact ih acc hnd

theorem gofstest_all_names_contract
    (keys : List (List (List Nat))) (key x : List (List Nat)) :
    (x ∈ gfAncestors key ↔
      ∃ j, 1 ≤ j ∧ j ≤ key.length ∧ x = key.take j) ∧
    (gfAllNames [] = []) ∧
    (gfNoDupPaths (gfAllNames keys)) ∧
    (x ∈ gfAllNames keys ↔
      ∃ kk, kk ∈ keys ∧ gfValidPath kk = true ∧ x ∈ gfAncestors kk) ∧
    (∀ x, x ∈ gfAllNames keys → x ≠ []) ∧
    (key ≠ [] → key ∈ gfAncestors key) ∧
    (key = [] → gfAncestors key = []) ∧
    gfValidPath [] = false ∧
    gfValidPath [[46]] = false ∧
    gfValidPath [strC "a"] = true ∧
    gfAllNames [[strC "a", strC "b"], [strC "a", strC "c"]] =
      [[strC "a", strC "b"], [strC "a"], [strC "a", strC "c"]] := by
  have hmem := gfAncestors_mem key x
  have hnd := gfAllNamesAux_nodup keys [] trivial
  have hnm := gfAllNamesAux_mem keys [] x
  have hnamesAll : ∀ y, y ∈ gfAllNames keys ↔
      ∃ kk, kk ∈ keys ∧ gfValidPath kk = true ∧ y ∈ gfAncestors kk := by
    intro y
    have h := gfAllNamesAux_mem keys [] y
    simp only [List.not_mem_nil, false_or] at h
    simpa [gfAllNames] using h
  have hnames := hnamesAll x
  refine ⟨hmem, rfl, ?_, hnames, ?_, ?_, ?_, by decide, by decide, by decide,
    by decide⟩
  · simpa [gfAllNames] using hnd
  · intro y hy
    have hyl := (hnamesAll y).mp hy
    rcases hyl with ⟨kk, hk, hv, hka⟩
    rcases (gfAncestors_mem kk y).mp hka with ⟨j, hj1, hj2, hx⟩
    intro hnil
    have hlen : (kk.take j).length = j := List.length_take_of_le hj2
    rw [hx] at hnil
    rw [hnil] at hlen
    simp at hlen
    omega
  · intro hne
    apply (gfAncestors_mem key key).mpr
    refine ⟨key.length, ?_, by omega, ?_⟩
    · have hlen : 0 < key.length := by
        cases key with
        | nil => exact absurd rfl hne
        | cons s ss => simp
      omega
    · simp
  · intro hnil
    unfold gfAncestors
    simp [hnil, gfPrefixesAcc]


/-! ### Glob pattern validation and filtering (`gofstest.x:601-648`) -/

inductive GfGlobOut where
  | err
  | ok (names : List (List Nat))
  deriving DecidableEq

def gfFilter (p : List Nat → Bool) : List (List Nat) → List (List Nat)
  | [] => []
  | x :: xs =>
      if p x = true then x :: gfFilter p xs else gfFilter p xs

private def gfFilter_mem (p : List Nat → Bool) (names : List (List Nat))
    (x : List Nat) :
    x ∈ gfFilter p names ↔ x ∈ names ∧ p x = true := by
  induction names with
  | nil => simp [gfFilter]
  | cons y ys ih =>
      unfold gfFilter
      by_cases hy : p y = true
      · rw [ite_eq_left hy]
        rw [List.mem_cons, List.mem_cons, ih]
        constructor
        · rintro (hxy | ⟨hm, hp⟩)
          · exact ⟨Or.inl hxy, by rw [hxy]; exact hy⟩
          · exact ⟨Or.inr hm, hp⟩
        · rintro (⟨hxy | hm, hp⟩)
          · exact Or.inl hxy
          · exact Or.inr ⟨hm, hp⟩
      · rw [ite_eq_right hy]
        rw [ih, List.mem_cons]
        constructor
        · rintro ⟨hm, hp⟩
          exact ⟨Or.inr hm, hp⟩
        · rintro (⟨hxy | hm, hp⟩)
          · exfalso
            apply hy
            rw [← hxy]
            exact hp
          · exact ⟨hm, hp⟩

private def gfFilter_len (p : List Nat → Bool) (names : List (List Nat)) :
    (gfFilter p names).length ≤ names.length := by
  induction names with
  | nil => simp [gfFilter]
  | cons y ys ih =>
      unfold gfFilter
      by_cases hy : p y = true
      · rw [ite_eq_left hy]
        simp only [List.length_cons]
        omega
      · rw [ite_eq_right hy]
        simp only [List.length_cons]
        omega

def gfGlob (valid : List Nat → Bool)
    (matchFn : List Nat → List Nat → Bool)
    (pattern : List Nat) (names : List (List Nat)) : GfGlobOut :=
  if valid pattern = true then
    .ok (gfFilter (fun n => matchFn pattern n) names)
  else .err

theorem gofstest_glob_filter_contract
    (p : List Nat → Bool) (matchFn : List Nat → List Nat → Bool)
    (valid : List Nat → Bool) (pattern : List Nat)
    (names : List (List Nat)) (x : List Nat) :
    (x ∈ gfFilter p names ↔ x ∈ names ∧ p x = true) ∧
    (gfFilter p names).length ≤ names.length ∧
    ((∀ n ∈ names, p n = false) → gfFilter p names = []) ∧
    (valid pattern = false → gfGlob valid matchFn pattern names = .err) ∧
    (valid pattern = true →
      gfGlob valid matchFn pattern names =
        .ok (gfFilter (fun n => matchFn pattern n) names)) ∧
    (valid pattern = true →
      (x ∈ (match gfGlob valid matchFn pattern names with
        | .err => []
        | .ok out => out) ↔
        x ∈ names ∧ matchFn pattern x = true)) ∧
    (valid pattern = true →
      (match gfGlob valid matchFn pattern names with
       | .err => 0
       | .ok out => out.length) ≤ names.length) ∧
    (gfFilter p [] = []) ∧
    (gfGlob (fun pat => decide (pat ≠ [])) (fun pat n => decide (pat = n))
      (strC "a") [strC "a", strC "b"] =
        .ok [strC "a"]) ∧
    (gfGlob (fun pat => decide (pat ≠ [])) (fun pat n => decide (pat = n))
      (strC "c") [strC "a", strC "b"] = .ok []) ∧
    (gfGlob (fun pat => decide (pat ≠ [])) (fun pat n => decide (pat = n))
      [] [strC "a"] = .err) := by
  have hf := gfFilter_mem p names x
  have hlen := gfFilter_len p names
  refine ⟨hf, hlen, ?_, ?_, ?_, ?_, ?_, rfl, by decide, by decide, by decide⟩
  · intro hfalse
    have hmem : ∀ y, y ∈ gfFilter p names → False := by
      intro y hy
      have := (gfFilter_mem p names y).mp hy
      exact absurd this.2 (by
        have := hfalse y this.1
        rw [this]; decide)
    cases hfg : gfFilter p names with
    | nil => rfl
    | cons z zs =>
        have hz : z ∈ gfFilter p names := by
          rw [hfg]; exact List.mem_cons_self
        exact (hmem z hz).elim
  · intro hv
    unfold gfGlob
    rw [ite_eq_right (by rw [hv]; decide)]
  · intro hv
    unfold gfGlob
    rw [ite_eq_left hv]
  · intro hv
    have hglob : gfGlob valid matchFn pattern names =
        .ok (gfFilter (fun n => matchFn pattern n) names) := by
      unfold gfGlob; rw [ite_eq_left hv]
    rw [hglob]
    exact (gfFilter_mem (fun n => matchFn pattern n) names x)
  · intro hv
    have hglob : gfGlob valid matchFn pattern names =
        .ok (gfFilter (fun n => matchFn pattern n) names) := by
      unfold gfGlob; rw [ite_eq_left hv]
    rw [hglob]
    exact gfFilter_len (fun n => matchFn pattern n) names

end GoFstestMoreF





/-! ## `goslices.x` — comparator binary search, max/min folds -/

namespace GoSlicesMoreF

def gsGet (d : Nat) : List Nat → Nat → Nat
  | [], _ => d
  | a :: _, 0 => a
  | _ :: xs, i + 1 => gsGet d xs i

private def gsGet_lt {l : List Nat} {i : Nat} (h : i < l.length) :
    gsGet 0 l i = l[i] := by
  induction l generalizing i with
  | nil => simp at h
  | cons a xs ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp only [gsGet, List.getElem_cons_succ]
          exact ih (by simp at h; omega)

def gsMid (low high : Nat) : Nat := low + (high - low) / 2

private def gsMid_bounds {low high : Nat} (h : low < high) :
    low ≤ gsMid low high ∧ gsMid low high < high := by
  unfold gsMid
  have hs : 0 < high - low := by omega
  have hd : (high - low) / 2 < high - low := Nat.div_lt_self hs (by decide)
  omega

/-- Lower-bound search with an abstract comparator `cmp item target`. -/
def gsLowerCmpAux (items : List Nat) (target : Nat)
    (cmp : Nat → Nat → Int) : Nat → Nat → Nat → Nat
  | 0, low, _ => low
  | fuel + 1, low, high =>
      if low < high then
        let mid := gsMid low high
        if cmp (gsGet 0 items mid) target < 0 then
          gsLowerCmpAux items target cmp fuel (mid + 1) high
        else
          gsLowerCmpAux items target cmp fuel low mid
      else low

def gsBinarySearchFunc (items : List Nat) (target : Nat)
    (cmp : Nat → Nat → Int) : Nat × Bool :=
  let n := items.length
  let low := gsLowerCmpAux items target cmp (n + 1) 0 n
  (low, low < n && decide (cmp (gsGet 0 items low) target = 0))

/-- Monotone split predicate: once `cmp item target` is nonnegative, all later
    items stay nonnegative (the comparator analogue of sorted order). -/
def gsCmpMono (items : List Nat) (target : Nat)
    (cmp : Nat → Nat → Int) : Prop :=
  ∀ i j, i ≤ j → j < items.length →
    0 ≤ cmp (gsGet 0 items i) target → 0 ≤ cmp (gsGet 0 items j) target

private def gsLowerCmpAux_bounds (items : List Nat) (target : Nat)
    (cmp : Nat → Nat → Int) :
    ∀ fuel low high, low ≤ high → high ≤ items.length →
      high - low ≤ fuel →
      low ≤ gsLowerCmpAux items target cmp fuel low high ∧
      gsLowerCmpAux items target cmp fuel low high ≤ high := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hle hhi hf
      have heq : low = high := by omega
      subst heq
      simp [gsLowerCmpAux]
  | succ f ih =>
      intro low high hle hhi hf
      unfold gsLowerCmpAux
      by_cases hlt : low < high
      · rw [ite_eq_left hlt]
        have hmid := gsMid_bounds hlt
        by_cases hc : cmp (gsGet 0 items (gsMid low high)) target < 0
        · rw [ite_eq_left hc]
          have hb := ih (gsMid low high + 1) high (by omega) hhi (by omega)
          exact ⟨by omega, hb.2⟩
        · rw [ite_eq_right hc]
          have hb := ih low (gsMid low high) (by omega) (by omega) (by omega)
          exact ⟨hb.1, by omega⟩
      · rw [ite_eq_right hlt]
        have heq : low = high := by omega
        subst heq
        exact ⟨Nat.le_refl _, Nat.le_refl _⟩

private def gsLowerCmpAux_spec (items : List Nat) (target : Nat)
    (cmp : Nat → Nat → Int) (hmono : gsCmpMono items target cmp) :
    ∀ fuel low high, low ≤ high → high ≤ items.length →
      high - low ≤ fuel →
      (∀ i, i < low → cmp (gsGet 0 items i) target < 0) →
      (∀ i, high ≤ i → i < items.length →
        ¬ (cmp (gsGet 0 items i) target < 0)) →
      let r := gsLowerCmpAux items target cmp fuel low high
      low ≤ r ∧ r ≤ high ∧
      (∀ i, i < r → cmp (gsGet 0 items i) target < 0) ∧
      (∀ i, r ≤ i → i < items.length →
        ¬ (cmp (gsGet 0 items i) target < 0)) := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hle hhi hf hlo hhi'
      have heq : low = high := by omega
      subst heq
      exact ⟨Nat.le_refl _, Nat.le_refl _, hlo, hhi'⟩
  | succ f ih =>
      intro low high hle hhi hf hlo hhi'
      unfold gsLowerCmpAux
      by_cases hlt : low < high
      · rw [ite_eq_left hlt]
        have hmid := gsMid_bounds hlt
        by_cases hc : cmp (gsGet 0 items (gsMid low high)) target < 0
        · rw [ite_eq_left hc]
          have hnew : ∀ i, i < gsMid low high + 1 →
              cmp (gsGet 0 items i) target < 0 := by
            intro i hi
            by_cases hiold : i < low
            · exact hlo i hiold
            · have hile : i ≤ gsMid low high := by omega
              have hmidlt : gsMid low high < items.length := by omega
              by_cases hneg : cmp (gsGet 0 items i) target < 0
              · exact hneg
              · have hnneg : 0 ≤ cmp (gsGet 0 items i) target := by omega
                have hmonoij := hmono i (gsMid low high) hile hmidlt hnneg
                omega
          have hres := ih (gsMid low high + 1) high (by omega) hhi
            (by omega) hnew hhi'
          exact ⟨by omega, hres.2.1, hres.2.2.1, hres.2.2.2⟩
        · rw [ite_eq_right hc]
          have hnew : ∀ i, gsMid low high ≤ i → i < items.length →
              ¬ (cmp (gsGet 0 items i) target < 0) := by
            intro i hi hilt
            by_cases hiold : high ≤ i
            · exact hhi' i hiold hilt
            · have hmidle : gsMid low high ≤ i := hi
              have hmidlt : gsMid low high < items.length := by omega
              have hnneg : 0 ≤ cmp (gsGet 0 items (gsMid low high)) target := by omega
              have hmon := hmono (gsMid low high) i hmidle hilt hnneg
              omega
          have hres := ih low (gsMid low high) (by omega) (by omega)
            (by omega) hlo hnew
          exact ⟨hres.1, by omega, hres.2.2.1, hres.2.2.2⟩
      · rw [ite_eq_right hlt]
        have heq : low = high := by omega
        subst heq
        exact ⟨Nat.le_refl _, Nat.le_refl _, hlo, hhi'⟩

def gsCompareNatModel (a b : Nat) : Int :=
  if a < b then -1 else if b < a then 1 else 0

theorem goslices_binary_search_func_contract
    (items : List Nat) (target : Nat) (cmp : Nat → Nat → Int)
    (hmono : gsCmpMono items target cmp) :
    let res := gsBinarySearchFunc items target cmp
    res.1 ≤ items.length ∧
    (∀ i, i < res.1 → cmp (gsGet 0 items i) target < 0) ∧
    (∀ i, res.1 ≤ i → i < items.length →
      ¬ (cmp (gsGet 0 items i) target < 0)) ∧
    (res.2 = true ↔
      res.1 < items.length ∧ cmp (gsGet 0 items res.1) target = 0) ∧
    (cmp = gsCompareNatModel → items = [1, 2, 2, 4] → target = 2 →
      gsBinarySearchFunc items target cmp = (1, true)) := by
  let lb := gsLowerCmpAux items target cmp (items.length + 1) 0 items.length
  have hspec := gsLowerCmpAux_spec items target cmp hmono (items.length + 1)
    0 items.length (by omega) (Nat.le_refl _) (by omega)
    (by intro i hi; simp at hi)
    (by intro i hi hilt; omega)
  have hb := gsLowerCmpAux_bounds items target cmp (items.length + 1)
    0 items.length (by omega) (Nat.le_refl _) (by omega)
  dsimp only at hspec hb
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · exact hb.2
  · exact hspec.2.2.1
  · exact hspec.2.2.2
  · unfold gsBinarySearchFunc
    dsimp only
    constructor
    · intro hfound
      rw [Bool.and_eq_true_iff] at hfound
      rcases hfound with ⟨hltb, hdec⟩
      exact ⟨of_decide_eq_true hltb, of_decide_eq_true hdec⟩
    · rintro ⟨hlt, hz⟩
      rw [Bool.and_eq_true_iff]
      exact ⟨decide_eq_true hlt, decide_eq_true hz⟩
  · intro hcmp hitems htarget
    subst hcmp; subst hitems; subst htarget
    decide

def gsMaxAcc (best : Int) : List Int → Int
  | [] => best
  | x :: xs => if best < x then gsMaxAcc x xs else gsMaxAcc best xs

def gsMinAcc (best : Int) : List Int → Int
  | [] => best
  | x :: xs => if x < best then gsMinAcc x xs else gsMinAcc best xs

def gsMaxFunc : List Int → Option Int
  | [] => none
  | x :: xs => some (gsMaxAcc x xs)

def gsMinFunc : List Int → Option Int
  | [] => none
  | x :: xs => some (gsMinAcc x xs)

private def gsMaxAcc_props (best : Int) :
    ∀ l : List Int,
      best ≤ gsMaxAcc best l ∧
      (∀ x ∈ l, x ≤ gsMaxAcc best l) ∧
      (gsMaxAcc best l = best ∨ gsMaxAcc best l ∈ l) := by
  intro l
  induction l generalizing best with
  | nil =>
      refine ⟨?_, ?_, Or.inl rfl⟩
      · simp [gsMaxAcc]
      · intro x hx; simp at hx
  | cons x xs ih =>
      unfold gsMaxAcc
      by_cases h : best < x
      · rw [ite_eq_left h]
        obtain ⟨h1, h2, h3⟩ := ih x
        refine ⟨by omega, ?_, ?_⟩
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · omega
          · exact h2 y hy'
        · rcases h3 with heq | hmem
          · right; rw [heq]; exact List.mem_cons_self
          · exact Or.inr (List.mem_cons_of_mem x hmem)
      · rw [ite_eq_right h]
        obtain ⟨h1, h2, h3⟩ := ih best
        refine ⟨h1, ?_, ?_⟩
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · omega
          · exact h2 y hy'
        · rcases h3 with heq | hmem
          · exact Or.inl heq
          · exact Or.inr (List.mem_cons_of_mem x hmem)

private def gsMinAcc_props (best : Int) :
    ∀ l : List Int,
      gsMinAcc best l ≤ best ∧
      (∀ x ∈ l, gsMinAcc best l ≤ x) ∧
      (gsMinAcc best l = best ∨ gsMinAcc best l ∈ l) := by
  intro l
  induction l generalizing best with
  | nil =>
      refine ⟨?_, ?_, Or.inl rfl⟩
      · simp [gsMinAcc]
      · intro x hx; simp at hx
  | cons x xs ih =>
      unfold gsMinAcc
      by_cases h : x < best
      · rw [ite_eq_left h]
        obtain ⟨h1, h2, h3⟩ := ih x
        refine ⟨by omega, ?_, ?_⟩
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · omega
          · exact h2 y hy'
        · rcases h3 with heq | hmem
          · right; rw [heq]; exact List.mem_cons_self
          · exact Or.inr (List.mem_cons_of_mem x hmem)
      · rw [ite_eq_right h]
        obtain ⟨h1, h2, h3⟩ := ih best
        refine ⟨h1, ?_, ?_⟩
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · omega
          · exact h2 y hy'
        · rcases h3 with heq | hmem
          · exact Or.inl heq
          · exact Or.inr (List.mem_cons_of_mem x hmem)

theorem goslices_max_func_contract :
    gsMaxFunc [] = none ∧
    gsMaxFunc [-2] = some (-2) ∧
    gsMaxFunc [3, -1, 5] = some 5 ∧
    (∀ l m, gsMaxFunc l = some m → m ∈ l ∧ ∀ x ∈ l, x ≤ m) ∧
    (∀ l, gsMaxFunc l = none ↔ l = []) ∧
    (∀ l x, gsMaxFunc (x :: l) = some (gsMaxAcc x l)) := by
  refine ⟨rfl, by decide, by decide, ?_, ?_, ?_⟩
  · intro l
    cases l with
    | nil => intro m h; simp [gsMaxFunc] at h
    | cons x xs =>
        intro m h
        have hm : gsMaxAcc x xs = m := by simpa [gsMaxFunc] using h
        subst hm
        have hp := gsMaxAcc_props x xs
        refine ⟨?_, ?_⟩
        · rcases hp.2.2 with heq | hmem
          · rw [heq]; exact List.mem_cons_self
          · exact List.mem_cons_of_mem x hmem
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · exact hp.1
          · exact hp.2.1 y hy'
  · intro l
    cases l with
    | nil => simp [gsMaxFunc]
    | cons x xs => simp [gsMaxFunc]
  · intro l x; rfl

theorem goslices_min_func_contract :
    gsMinFunc [] = none ∧
    gsMinFunc [-2] = some (-2) ∧
    gsMinFunc [3, -1, 5] = some (-1) ∧
    (∀ l m, gsMinFunc l = some m → m ∈ l ∧ ∀ x ∈ l, m ≤ x) ∧
    (∀ l, gsMinFunc l = none ↔ l = []) ∧
    (∀ l x, gsMinFunc (x :: l) = some (gsMinAcc x l)) := by
  refine ⟨rfl, by decide, by decide, ?_, ?_, ?_⟩
  · intro l
    cases l with
    | nil => intro m h; simp [gsMinFunc] at h
    | cons x xs =>
        intro m h
        have hm : gsMinAcc x xs = m := by simpa [gsMinFunc] using h
        subst hm
        have hp := gsMinAcc_props x xs
        refine ⟨?_, ?_⟩
        · rcases hp.2.2 with heq | hmem
          · rw [heq]; exact List.mem_cons_self
          · exact List.mem_cons_of_mem x hmem
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · exact hp.1
          · exact hp.2.1 y hy'
  · intro l
    cases l with
    | nil => simp [gsMinFunc]
    | cons x xs => simp [gsMinFunc]
  · intro l x; rfl

end GoSlicesMoreF


/-! ## `gotypes.x` — basic info text, method lookup, accessors -/

namespace GoTypesMoreF

def gtBit (info mask : Nat) : Bool := (info &&& mask) ≠ 0

def gtAppendFlag (out label : List Nat) : List Nat :=
  if out = [] then label else out ++ strC ", " ++ label

/-- `gotypes_basic_info_string`: exact bit ordering and separator behavior
    (including the unsigned-integer text quirk). -/
def gtBasicInfoString (kind info : Nat) : List Nat :=
  let out0 := if gtBit info 1 then strC "is boolean" else []
  let out1 :=
    if gtBit info 2 then
      if gtBit info 4 then
        let t := strC "is unsigned integer"
        let t := if out0 = [] then t else strC "is integer, " ++ t
        out0 ++ t
      else
        gtAppendFlag out0 (strC "is integer")
    else out0
  let out2 := if gtBit info 8 then gtAppendFlag out1 (strC "is float") else out1
  let out3 := if gtBit info 16 then gtAppendFlag out2 (strC "is complex") else out2
  let out4 := if gtBit info 32 then gtAppendFlag out3 (strC "is string") else out3
  let out5 := if gtBit info 64 then gtAppendFlag out4 (strC "is untyped") else out4
  out5

theorem gotypes_basic_info_string_contract :
    (∀ kind1 kind2 info,
      gtBasicInfoString kind1 info = gtBasicInfoString kind2 info) ∧
    gtBasicInfoString 0 0 = [] ∧
    gtBasicInfoString 0 1 = strC "is boolean" ∧
    gtBasicInfoString 0 2 = strC "is integer" ∧
    gtBasicInfoString 0 4 = [] ∧
    gtBasicInfoString 0 6 = strC "is unsigned integer" ∧
    gtBasicInfoString 0 3 = strC "is boolean, is integer" ∧
    gtBasicInfoString 0 7 = strC "is booleanis integer, is unsigned integer" ∧
    gtBasicInfoString 0 8 = strC "is float" ∧
    gtBasicInfoString 0 16 = strC "is complex" ∧
    gtBasicInfoString 0 32 = strC "is string" ∧
    gtBasicInfoString 0 64 = strC "is untyped" ∧
    gtBasicInfoString 0 1 = strC "is boolean" ∧
    gtBasicInfoString 0 127 = strC "is booleanis integer, is unsigned integer, is float, is complex, is string, is untyped" ∧
    gtAppendFlag [] (strC "x") = strC "x" ∧
    gtAppendFlag (strC "a") (strC "x") = strC "a, x" := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  intro kind1 kind2 info
  unfold gtBasicInfoString
  rfl

def gtListLen {α : Type} (l : List α) : Nat := l.length

def gtListGet? {α : Type} : List α → Nat → Option α
  | [], _ => none
  | a :: _, 0 => some a
  | _ :: xs, i + 1 => gtListGet? xs i

private def gtListGet?_bound {α : Type} :
    ∀ (l : List α) (i : Nat), i < l.length →
      ∃ x, gtListGet? l i = some x := by
  intro l
  induction l with
  | nil => intro i hi; simp at hi
  | cons a xs ih =>
      intro i hi
      cases i with
      | zero => exact ⟨a, rfl⟩
      | succ i =>
          apply ih i
          simp at hi
          omega

private def gtListGet?_oob {α : Type} :
    ∀ (l : List α) (i : Nat), l.length ≤ i → gtListGet? l i = none := by
  intro l
  induction l with
  | nil => intro i _; rfl
  | cons a xs ih =>
      intro i hi
      cases i with
      | zero => simp at hi
      | succ i =>
          simp at hi ⊢
          exact ih i (by omega)

structure GtStructField where
  name : List Nat
  tag : List Nat
  deriving DecidableEq

structure GtStructM where
  fields : List GtStructField

def gtStructNumFields (s : GtStructM) : Nat := s.fields.length

def gtStructFieldAt (s : GtStructM) (i : Nat) : Option GtStructField :=
  gtListGet? s.fields i

def gtStructTagAt (s : GtStructM) (i : Nat) : Option (List Nat) :=
  match gtStructFieldAt s i with
  | none => none
  | some f => some f.tag

structure GtNamedM where
  methods : List Nat
  associations : List (List Nat × Nat)

structure GtUnionM where
  terms : List (Bool × Nat)

def gtNamedNumMethods (n : GtNamedM) : Nat := n.methods.length
def gtNamedMethodAt (n : GtNamedM) (i : Nat) : Option Nat := gtListGet? n.methods i
def gtUnionLen (u : GtUnionM) : Nat := u.terms.length
def gtUnionTermAt (u : GtUnionM) (i : Nat) : Option (Bool × Nat) :=
  gtListGet? u.terms i
def gtTupleLen (t : List Nat) : Nat := t.length
def gtTupleAt (t : List Nat) (i : Nat) : Option Nat := gtListGet? t i

theorem gotypes_accessors_contract
    (s : GtStructM) (i j : Nat) (f : GtStructField)
    (n : GtNamedM) (u : GtUnionM) (t : List Nat) (x : Nat) :
    (i < s.fields.length → ∃ g, gtStructFieldAt s i = some g) ∧
    (s.fields.length ≤ i → gtStructFieldAt s i = none) ∧
    (gtStructNumFields s = s.fields.length) ∧
    (gtStructFieldAt s 0 = match s.fields with
      | [] => none
      | g :: _ => some g) ∧
    (gtStructTagAt { fields := [f] } 0 = some f.tag) ∧
    (gtStructTagAt { fields := [] } 0 = none) ∧
    (i < n.methods.length → ∃ y, gtNamedMethodAt n i = some y) ∧
    (n.methods.length ≤ i → gtNamedMethodAt n i = none) ∧
    (gtNamedNumMethods n = n.methods.length) ∧
    (i < u.terms.length → ∃ y, gtUnionTermAt u i = some y) ∧
    (u.terms.length ≤ i → gtUnionTermAt u i = none) ∧
    (gtUnionLen u = u.terms.length) ∧
    (i < t.length → ∃ y, gtTupleAt t i = some y) ∧
    (t.length ≤ i → gtTupleAt t i = none) ∧
    (gtTupleLen t = t.length) ∧
    gtTupleAt [7, 8] 1 = some 8 ∧
    gtTupleAt [7, 8] 2 = none ∧
    gtStructFieldAt { fields := [⟨strC "A", strC "t"⟩] } 0 =
      some ⟨strC "A", strC "t"⟩ := by
  have hsIn := gtListGet?_bound s.fields i
  have hsOut := gtListGet?_oob s.fields i
  have hnIn := gtListGet?_bound n.methods i
  have hnOut := gtListGet?_oob n.methods i
  have huIn := gtListGet?_bound u.terms i
  have huOut := gtListGet?_oob u.terms i
  have htIn := gtListGet?_bound t i
  have htOut := gtListGet?_oob t i
  refine ⟨?_, ?_, rfl, ?_, rfl, rfl, ?_, ?_, rfl, ?_, ?_, rfl, ?_, ?_, rfl,
    by decide, by decide, by decide⟩
  · intro hi
    obtain ⟨g, hg⟩ := hsIn hi
    exact ⟨g, by simpa [gtStructFieldAt] using hg⟩
  · intro hi
    simpa [gtStructFieldAt] using hsOut hi
  · cases hs : s.fields with
    | nil => simp [gtStructFieldAt, gtListGet?, hs]
    | cons g gs => simp [gtStructFieldAt, gtListGet?, hs]
  · intro hi
    obtain ⟨y, hy⟩ := hnIn hi
    exact ⟨y, by simpa [gtNamedMethodAt] using hy⟩
  · intro hi
    simpa [gtNamedMethodAt] using hnOut hi
  · intro hi
    obtain ⟨y, hy⟩ := huIn hi
    exact ⟨y, by simpa [gtUnionTermAt] using hy⟩
  · intro hi
    simpa [gtUnionTermAt] using huOut hi
  · intro hi
    obtain ⟨y, hy⟩ := htIn hi
    exact ⟨y, by simpa [gtTupleAt] using hy⟩
  · intro hi
    simpa [gtTupleAt] using htOut hi




/-! ### Method and field-or-method lookup (`gotypes.x:894-941`) -/

def gtFindPair : List (List Nat × Nat) → List Nat → Option Nat
  | [], _ => none
  | (n, v) :: rest, name =>
      if n = name then some v else gtFindPair rest name

private def gtFindPair_some_mem (l : List (List Nat × Nat))
    (name : List Nat) (v : Nat) :
    gtFindPair l name = some v →
      ∃ p ∈ l, p.1 = name ∧ p.2 = v := by
  induction l with
  | nil => intro h; simp [gtFindPair] at h
  | cons p rest ih =>
      rcases p with ⟨n, w⟩
      intro h
      unfold gtFindPair at h
      by_cases hn : n = name
      · rw [ite_eq_left hn] at h
        injection h with hvw
        subst hvw
        exact ⟨(n, w), List.mem_cons_self, hn, rfl⟩
      · rw [ite_eq_right hn] at h
        obtain ⟨p, hp, h1, h2⟩ := ih h
        exact ⟨p, List.mem_cons_of_mem _ hp, h1, h2⟩

private def gtFindPair_none_iff (l : List (List Nat × Nat))
    (name : List Nat) :
    gtFindPair l name = none ↔ ∀ p ∈ l, p.1 ≠ name := by
  induction l with
  | nil => simp [gtFindPair]
  | cons p rest ih =>
      rcases p with ⟨n, w⟩
      unfold gtFindPair
      by_cases hn : n = name
      · rw [ite_eq_left hn]
        constructor
        · intro h; simp at h
        · intro hall
          exact absurd hn (hall (n, w) List.mem_cons_self)
      · rw [ite_eq_right hn]
        rw [ih]
        constructor
        · intro hall q hq
          rcases List.mem_cons.mp hq with heq | hq'
          · rw [heq]; exact hn
          · exact hall q hq'
        · intro hall q hq
          exact hall q (List.mem_cons_of_mem (n, w) hq)

inductive GtTyM where
  | named (methods : List (List Nat × Nat))
  | pointer (elem : GtTyM)
  | other (kind : Nat)

def gtLookupMethodM (t : GtTyM) (name : List Nat) : Option Nat :=
  match t with
  | .named ms => gtFindPair ms name
  | .pointer e => gtLookupMethodM e name
  | .other _ => none

theorem gotypes_lookup_method_contract
    (name : List Nat) (ms : List (List Nat × Nat))
    (n : List Nat) (v : Nat) (rest : List (List Nat × Nat))
    (e : GtTyM) (k : Nat) :
    (gtLookupMethodM (.named ms) name = none ↔
      ∀ p ∈ ms, p.1 ≠ name) ∧
    (gtLookupMethodM (.named ms) name = some v →
      ∃ p ∈ ms, p.1 = name ∧ p.2 = v) ∧
    (n = name → gtLookupMethodM (.named ((n, v) :: rest)) name = some v) ∧
    (gtLookupMethodM (.pointer e) name = gtLookupMethodM e name) ∧
    (gtLookupMethodM (.other k) name = none) ∧
    gtLookupMethodM (.named [(strC "M", 7), (strC "N", 8)]) (strC "M") =
      some 7 ∧
    gtLookupMethodM (.named [(strC "M", 7), (strC "N", 8)]) (strC "N") =
      some 8 ∧
    gtLookupMethodM (.named [(strC "M", 7)]) (strC "X") = none ∧
    gtLookupMethodM (.pointer (.named [(strC "M", 7)])) (strC "M") =
      some 7 := by
  refine ⟨?_, ?_, ?_, rfl, rfl, by decide, by decide, by decide, by decide⟩
  · exact gtFindPair_none_iff ms name
  · intro h
    exact gtFindPair_some_mem ms name v h
  · intro hn
    unfold gtLookupMethodM gtFindPair
    rw [ite_eq_left hn]

inductive GtTyF where
  | named (methods : List (List Nat × Nat)) (underlying : Option GtTyF)
  | pointer (elem : GtTyF)
  | struct (fields : List (List Nat × Nat))
  | other (kind : Nat)

inductive GtLookupRes where
  | field (ty : Nat)
  | method (sig : Nat)
  deriving DecidableEq

def gtLookupMethodF (t : GtTyF) (name : List Nat) : Option Nat :=
  match t with
  | .named ms _ => gtFindPair ms name
  | .pointer e => gtLookupMethodF e name
  | .struct _ => none
  | .other _ => none

def gtUnderlyingF : GtTyF → GtTyF
  | .named _ (some u) => u
  | .named _ none => .other 0
  | t => t

def gtBaseForField (t : GtTyF) : GtTyF :=
  match gtUnderlyingF t with
  | .pointer e => gtUnderlyingF e
  | base => base

def gtLookupFieldOrMethodF (t : GtTyF) (name : List Nat) :
    Option GtLookupRes :=
  match gtBaseForField t with
  | .struct fields =>
      match gtFindPair fields name with
      | some v => some (.field v)
      | none =>
          match gtLookupMethodF t name with
          | some s => some (.method s)
          | none => none
  | _ =>
      match gtLookupMethodF t name with
      | some s => some (.method s)
      | none => none

theorem gotypes_lookup_field_or_method_contract
    (name : List Nat) (ms fs : List (List Nat × Nat))
    (u : Option GtTyF) (e : GtTyF) (k v s : Nat) :
    (gtBaseForField (.struct fs) = .struct fs) ∧
    (gtBaseForField (.pointer (.struct fs)) = .struct fs) ∧
    (gtBaseForField (.named ms none) = .other 0) ∧
    (gtBaseForField (.named ms (some (.pointer e))) = gtUnderlyingF e) ∧
    (gtBaseForField (.named ms (some (.struct fs))) = .struct fs) ∧
    (gtFindPair fs name = some v →
      gtLookupFieldOrMethodF (.struct fs) name = some (.field v)) ∧
    (gtFindPair fs name = none ∧ gtLookupMethodF (.struct fs) name = none →
      gtLookupFieldOrMethodF (.struct fs) name = none) ∧
    (gtLookupFieldOrMethodF (.other k) name =
      (match gtLookupMethodF (.other k) name with
       | some s => some (.method s)
       | none => none)) ∧
    gtLookupFieldOrMethodF
        (.named [(strC "M", 2)] (some (.struct [(strC "M", 10)])))
        (strC "M") = some (.field 10) ∧
    gtLookupFieldOrMethodF
        (.named [(strC "N", 2)] (some (.struct [(strC "M", 10)])))
        (strC "N") = some (.method 2) ∧
    gtLookupFieldOrMethodF
        (.named [(strC "M", 2)] (some (.struct [])))
        (strC "M") = some (.method 2) ∧
    gtLookupFieldOrMethodF
        (.pointer (.struct [(strC "M", 10)])) (strC "M") =
      some (.field 10) ∧
    gtLookupFieldOrMethodF
        (.struct [(strC "M", 10)]) (strC "Z") = none ∧
    gtLookupFieldOrMethodF (.other 0) (strC "M") = none := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro hv
    unfold gtLookupFieldOrMethodF gtBaseForField gtUnderlyingF
    dsimp only
    rw [hv]
  · intro ⟨hf, hm⟩
    unfold gtLookupFieldOrMethodF gtBaseForField gtUnderlyingF
    dsimp only
    rw [hf, hm]
  · rfl

end GoTypesMoreF


/-! ## `goreflect.x` — make_slice, append growth, copy, field-by-index -/

namespace GoReflectMoreF

structure GrSliceM where
  items : List Nat
  cap : Nat
  nilFlag : Bool
  kind : Nat
  deriving DecidableEq

def grSliceKind : Nat := 23

/-- `goreflect_make_slice`: zero-fill `length` items, clamp capacity up to
    `length`, non-nil slice of kind SLICE (23). -/
def grMakeSlice (length capacity : Nat) : GrSliceM :=
  { items := List.replicate length 0
    cap := if capacity < length then length else capacity
    nilFlag := false
    kind := grSliceKind }

theorem goreflect_make_slice_contract :
    (∀ length capacity,
      (grMakeSlice length capacity).items.length = length) ∧
    (∀ length capacity,
      (grMakeSlice length capacity).cap =
        (if capacity < length then length else capacity)) ∧
    (∀ length capacity,
      length ≤ (grMakeSlice length capacity).cap) ∧
    (∀ length capacity,
      (grMakeSlice length capacity).cap = Nat.max length capacity) ∧
    (∀ length capacity, (grMakeSlice length capacity).nilFlag = false) ∧
    (∀ length capacity, (grMakeSlice length capacity).kind = 23) ∧
    (∀ length, (grMakeSlice length 0).items = List.replicate length 0) ∧
    grMakeSlice 3 2 = { items := [0, 0, 0], cap := 3, nilFlag := false, kind := 23 } ∧
    grMakeSlice 2 5 = { items := [0, 0], cap := 5, nilFlag := false, kind := 23 } ∧
    grMakeSlice 0 0 = { items := [], cap := 0, nilFlag := false, kind := 23 } := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide⟩
  · intro l c; simp [grMakeSlice]
  · intro l c; rfl
  · intro l c
    unfold grMakeSlice
    dsimp only
    by_cases h : c < l
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  · intro l c
    unfold grMakeSlice
    dsimp only
    by_cases h : c < l
    · rw [ite_eq_left h]
      exact (Nat.max_eq_left (by omega)).symm
    · rw [ite_eq_right h]
      exact (Nat.max_eq_right (by omega)).symm
  · intro l c; rfl
  · intro l c; rfl
  · intro l; rfl

/-- Fuel-bounded capacity doubling from `cap` until `needed`. -/
def grGrowCapFuel : Nat → Nat → Nat → Nat
  | 0, cap, _ => cap
  | f + 1, cap, needed =>
      if cap < needed then
        grGrowCapFuel f (if cap = 0 then 1 else cap * 2) needed
      else cap

def grGrowCap (cap needed : Nat) : Nat :=
  grGrowCapFuel (needed + 1) cap needed

private def grGrowCapFuel_ge_cap :
    ∀ f cap needed, cap ≤ grGrowCapFuel f cap needed := by
  intro f
  induction f with
  | zero => intro cap needed; exact Nat.le_refl cap
  | succ f ih =>
      intro cap needed
      unfold grGrowCapFuel
      by_cases h : cap < needed
      · rw [ite_eq_left h]
        have hrec := ih (if cap = 0 then 1 else cap * 2) needed
        have hle : cap ≤ (if cap = 0 then 1 else cap * 2) := by
          by_cases hc : cap = 0
          · rw [ite_eq_left hc]; omega
          · rw [ite_eq_right hc]; omega
        omega
      · rw [ite_eq_right h]
        exact Nat.le_refl cap

private def grGrowCapFuel_ge_needed :
    ∀ f cap needed, needed ≤ cap + f →
      needed ≤ grGrowCapFuel f cap needed := by
  intro f
  induction f with
  | zero =>
      intro cap needed h
      unfold grGrowCapFuel
      omega
  | succ f ih =>
      intro cap needed h
      unfold grGrowCapFuel
      by_cases hl : cap < needed
      · rw [ite_eq_left hl]
        apply ih
        by_cases hc : cap = 0
        · rw [ite_eq_left hc]; omega
        · rw [ite_eq_right hc]; omega
      · rw [ite_eq_right hl]
        omega

private def grGrowCap_ge_cap (cap needed : Nat) : cap ≤ grGrowCap cap needed :=
  grGrowCapFuel_ge_cap (needed + 1) cap needed

private def grGrowCap_ge_needed (cap needed : Nat) : needed ≤ grGrowCap cap needed :=
  grGrowCapFuel_ge_needed (needed + 1) cap needed (by omega)

/-- `goreflect_append`: concatenate items and grow capacity by doubling when
    the old capacity is below the new length. -/
def grAppend (s : GrSliceM) (vals : List Nat) : GrSliceM :=
  if s.kind ≠ grSliceKind then s
  else
    let items := s.items ++ vals
    let needed := items.length
    let cap0 := if s.cap < s.items.length then s.items.length else s.cap
    let cap0' := if cap0 = 0 then 1 else cap0
    let cap := if s.cap < needed then grGrowCap cap0' needed else s.cap
    { items := items, cap := cap, nilFlag := false, kind := s.kind }

theorem goreflect_append_contract
    (s : GrSliceM) (vals : List Nat) (a : Nat) :
    (s.kind ≠ grSliceKind → grAppend s vals = s) ∧
    (s.kind = grSliceKind → (grAppend s vals).items = s.items ++ vals) ∧
    (s.kind = grSliceKind → (grAppend s vals).items.length =
      s.items.length + vals.length) ∧
    (s.kind = grSliceKind → (grAppend s vals).nilFlag = false) ∧
    (s.kind = grSliceKind → (grAppend s vals).cap ≥ (s.items ++ vals).length) ∧
    (s.kind = grSliceKind → (grAppend s vals).cap ≥ s.cap) ∧
    (s.kind = grSliceKind → a ∈ s.items → a ∈ (grAppend s vals).items) ∧
    (s.kind = grSliceKind → a ∈ vals → a ∈ (grAppend s vals).items) ∧
    (s.kind = grSliceKind →
      (a ∈ (grAppend s vals).items ↔ a ∈ s.items ∨ a ∈ vals)) ∧
    grAppend { items := [1], cap := 1, nilFlag := true, kind := 23 } [2, 3] =
      { items := [1, 2, 3], cap := 4, nilFlag := false, kind := 23 } ∧
    grAppend { items := [1], cap := 4, nilFlag := false, kind := 23 } [] =
      { items := [1], cap := 4, nilFlag := false, kind := 23 } ∧
    grAppend { items := [1], cap := 1, nilFlag := false, kind := 0 } [9] =
      { items := [1], cap := 1, nilFlag := false, kind := 0 } := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide⟩
  · intro hk
    unfold grAppend
    rw [ite_eq_left hk]
  · intro hk
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
  · intro hk
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
    dsimp only
    simp
  · intro hk
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
  · intro hk
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
    dsimp only
    by_cases hc : s.cap < (s.items ++ vals).length
    · rw [ite_eq_left hc]
      exact grGrowCap_ge_needed _ _
    · rw [ite_eq_right hc]
      omega
  · intro hk
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
    dsimp only
    by_cases hc : s.cap < (s.items ++ vals).length
    · rw [ite_eq_left hc]
      have h0ge : s.cap ≤ (if (if s.cap < s.items.length then s.items.length else s.cap) = 0
          then 1 else (if s.cap < s.items.length then s.items.length else s.cap)) := by
        by_cases h0 : (if s.cap < s.items.length then s.items.length else s.cap) = 0
        · rw [ite_eq_left h0]
          by_cases hl : s.cap < s.items.length
          · rw [ite_eq_left hl] at h0; omega
          · rw [ite_eq_right hl] at h0; omega
        · rw [ite_eq_right h0]
          by_cases hl : s.cap < s.items.length
          · rw [ite_eq_left hl]; omega
          · rw [ite_eq_right hl]; omega
      exact Nat.le_trans h0ge (grGrowCap_ge_cap _ _)
    · rw [ite_eq_right hc]
      exact Nat.le_refl s.cap
  · intro hk ha
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
    simp [ha]
  · intro hk ha
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
    simp [ha]
  · intro hk
    unfold grAppend
    rw [ite_eq_right (by intro h; exact h hk)]
    simp [List.mem_append]

/-- `goreflect_copy`: copy the shorter length prefix from `src` into `dst`,
    preserving the remaining suffix of `dst`. -/
def grCopy (dst src : List Nat) : List Nat × Nat :=
  let n := Nat.min dst.length src.length
  (src.take n ++ dst.drop n, n)

theorem goreflect_copy_contract
    (dst src : List Nat) (a : Nat) :
    (grCopy dst src).2 = Nat.min dst.length src.length ∧
    (grCopy dst src).1.length = dst.length ∧
    (grCopy dst src).1.take (Nat.min dst.length src.length) =
      src.take (Nat.min dst.length src.length) ∧
    (grCopy dst src).1.drop (Nat.min dst.length src.length) =
      dst.drop (Nat.min dst.length src.length) ∧
    (dst.length ≤ src.length → (grCopy dst src).1 = src.take dst.length) ∧
    (src.length < dst.length →
      (grCopy dst src).1 = src ++ dst.drop src.length) ∧
    (((grCopy dst src).1 ≠ []) → (dst ≠ [] ∨ src ≠ [])) := by
  unfold grCopy
  dsimp only
  have hm : Nat.min dst.length src.length ≤ src.length := Nat.min_le_right _ _
  have htakeLen : (src.take (Nat.min dst.length src.length)).length =
      Nat.min dst.length src.length := List.length_take_of_le hm
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · rw [List.length_append, htakeLen, List.length_drop]
    have hle : Nat.min dst.length src.length ≤ dst.length := Nat.min_le_left _ _
    omega
  · rw [List.take_append_of_le_length (by rw [htakeLen]; exact Nat.le_refl _)]
    simp only [List.take_take, Nat.min_self]
  · have hd := List.drop_left' (l₁ := src.take (Nat.min dst.length src.length))
      (l₂ := dst.drop (Nat.min dst.length src.length)) htakeLen
    exact hd
  · intro h
    have hmin : Nat.min dst.length src.length = dst.length := Nat.min_eq_left h
    simp [hmin]
  · intro h
    have hmin : Nat.min dst.length src.length = src.length :=
      Nat.min_eq_right (by omega)
    simp [hmin, List.take_length]
  · intro hne
    by_cases hd : dst = []
    · by_cases hs : src = []
      · subst hd; subst hs; simp [grCopy] at hne
      · exact Or.inr hs
    · exact Or.inl hd

inductive GrVal where
  | leaf (v : Nat)
  | record (fields : List GrVal)

private def grAt? : List GrVal → Nat → Option GrVal
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: xs, i + 1 => grAt? xs i

private def grAt?_oob {fs : List GrVal} {i : Nat} (h : fs.length ≤ i) :
    grAt? fs i = none := by
  induction fs generalizing i with
  | nil => rfl
  | cons x xs ih =>
      cases i with
      | zero => simp at h
      | succ i =>
          simp only [grAt?]
          apply ih
          simp at h
          omega

/-- `goreflect_value_field_by_index`: walk a chain of field indices. -/
def grFieldByIndex (v : GrVal) (idx : List Nat) : Option GrVal :=
  match idx with
  | [] => some v
  | i :: is =>
      match v with
      | .record fs =>
          match grAt? fs i with
          | some child => grFieldByIndex child is
          | none => none
      | .leaf _ => none

theorem goreflect_field_by_index_contract
    (v child : GrVal) (fs : List GrVal) (i : Nat) (is : List Nat) :
    grFieldByIndex v [] = some v ∧
    (grAt? fs i = some child →
      grFieldByIndex (.record fs) (i :: is) = grFieldByIndex child is) ∧
    (fs.length ≤ i →
      grFieldByIndex (.record fs) (i :: is) = none) ∧
    (∀ k, grFieldByIndex (.leaf k) (i :: is) = none) ∧
    (grFieldByIndex (.record fs) (i :: is) = some child →
      ∃ f, grAt? fs i = some f ∧ grFieldByIndex f is = some child) ∧
    grFieldByIndex (.record [.leaf 1, .record [.leaf 2, .leaf 3]]) [1, 0] =
      some (.leaf 2) ∧
    grFieldByIndex (.record [.leaf 1, .record [.leaf 2, .leaf 3]]) [2] =
      none ∧
    grFieldByIndex (.record [.leaf 1, .record [.leaf 2, .leaf 3]]) [0, 0] =
      none ∧
    grFieldByIndex (.record [.leaf 1]) [] = some (.record [.leaf 1]) := by
  have hoob := grAt?_oob (fs := fs) (i := i)
  refine ⟨rfl, ?_, ?_, ?_, ?_, rfl, rfl, rfl, rfl⟩
  · intro hc
    conv =>
      lhs
      unfold grFieldByIndex
    dsimp only
    rw [hc]
  · intro hle
    unfold grFieldByIndex
    dsimp only
    rw [hoob hle]
  · intro k
    rfl
  · intro h
    unfold grFieldByIndex at h
    dsimp only at h
    cases hfs : grAt? fs i with
    | none => rw [hfs] at h; simp at h
    | some f =>
        rw [hfs] at h
        exact ⟨f, rfl, h⟩
end GoReflectMoreF


/-! ## `goast.x` — position and end-helper contracts -/

namespace GoAstMoreF

private def gaLastD (d : Nat) : List Nat → Nat
  | [] => d
  | x :: rest =>
      match rest with
      | [] => x
      | _ :: _ => gaLastD d rest

private def gaLastD_mem_or_default (d : Nat) : ∀ l : List Nat,
    gaLastD d l = d ∨ gaLastD d l ∈ l := by
  intro l
  induction l with
  | nil => exact Or.inl rfl
  | cons x rest ih =>
      cases rest with
      | nil => exact Or.inr List.mem_cons_self
      | cons y ys =>
          unfold gaLastD
          rcases ih with h | h
          · exact Or.inl h
          · exact Or.inr (List.mem_cons_of_mem x h)

def gaOptPos (posFn : Nat → Nat) : Option Nat → Nat
  | none => 0
  | some n => posFn n

def gaOptEnd (endFn : Nat → Nat) : Option Nat → Nat
  | none => 0
  | some n => endFn n

structure GaFieldM where
  names : List Nat
  typePos : Nat
  typeEnd : Nat
  tagEnd? : Option Nat
  deriving DecidableEq

def gaFieldPos (f : GaFieldM) : Nat :=
  match f.names with
  | [] => f.typePos
  | n :: _ => n

def gaFieldEnd (f : GaFieldM) : Nat :=
  match f.tagEnd? with
  | some e => e
  | none => f.typeEnd

structure GaFieldListM where
  opening : Nat
  closing : Nat
  fields : List GaFieldM

def gaFieldListPos (fl : GaFieldListM) : Nat :=
  if fl.opening ≠ 0 then fl.opening
  else match fl.fields with
    | [] => 0
    | f :: _ => gaFieldPos f

private def gaFieldListEnds (fl : GaFieldListM) : List Nat :=
  fl.fields.map gaFieldEnd

def gaFieldListEnd (fl : GaFieldListM) : Nat :=
  if fl.closing ≠ 0 then fl.closing + 1
  else match fl.fields with
    | [] => 0
    | _ => gaLastD 0 (gaFieldListEnds fl)

def gaBasicLitEnd (valuePos valueEnd : Nat) (value : List Nat) : Nat :=
  if valueEnd ≠ 0 then valueEnd else valuePos + value.length

def gaCommentEnd (slash : Nat) (text : List Nat) : Nat := slash + text.length

theorem goast_option_field_positions_contract
    (f g : GaFieldM) (n : Nat) (vp ve : Nat) (val : List Nat)
    (slash : Nat) (text : List Nat) (fl : GaFieldListM) :
    gaOptPos (fun x => x + 1) none = 0 ∧
    gaOptPos (fun x => x + 1) (some n) = n + 1 ∧
    gaOptEnd (fun x => x + 2) none = 0 ∧
    gaOptEnd (fun x => x + 2) (some n) = n + 2 ∧
    gaFieldPos { names := [], typePos := vp, typeEnd := ve, tagEnd? := none } = vp ∧
    gaFieldPos { names := [n], typePos := vp, typeEnd := ve, tagEnd? := none } = n ∧
    gaFieldPos { names := [n, vp], typePos := ve, typeEnd := ve, tagEnd? := none } = n ∧
    gaFieldEnd { names := [], typePos := vp, typeEnd := ve, tagEnd? := none } = ve ∧
    gaFieldEnd { names := [], typePos := vp, typeEnd := ve, tagEnd? := some n } = n ∧
    gaFieldListPos { opening := 5, closing := 0, fields := [] } = 5 ∧
    gaFieldListPos { opening := 0, closing := 0, fields := [] } = 0 ∧
    gaFieldListPos { opening := 0, closing := 0, fields := [f, g] } = gaFieldPos f ∧
    gaFieldListEnd { opening := 0, closing := 7, fields := [] } = 8 ∧
    gaFieldListEnd { opening := 0, closing := 0, fields := [] } = 0 ∧
    gaFieldListEnd { opening := 0, closing := 0, fields := [f] } = gaFieldEnd f ∧
    gaFieldListEnd { opening := 0, closing := 0, fields := [f, g] } = gaFieldEnd g ∧
    gaBasicLitEnd vp 12 val = 12 ∧
    gaBasicLitEnd vp 0 val = vp + val.length ∧
    gaCommentEnd slash text = slash + text.length ∧
    (fl.closing ≠ 0 → gaFieldListEnd fl = fl.closing + 1) ∧
    (fl.closing = 0 → fl.fields = [] → gaFieldListEnd fl = 0) ∧
    (fl.closing = 0 → gaFieldListEnd fl = 0 ∨
      gaFieldListEnd fl ∈ fl.fields.map gaFieldEnd) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, by decide, by decide,
    rfl, by decide, by decide, rfl, rfl,
    (by unfold gaBasicLitEnd; rw [ite_eq_left (by decide)]),
    (by unfold gaBasicLitEnd; rw [ite_eq_right (by decide)]),
    rfl, ?_, ?_, ?_⟩
  · intro hc; unfold gaFieldListEnd; rw [ite_eq_left hc]
  · intro hc hf
    unfold gaFieldListEnd
    rw [ite_eq_right (by intro h; exact h hc)]
    simp [hf]
  · intro hc
    unfold gaFieldListEnd
    rw [ite_eq_right (by intro h; exact h hc)]
    cases hfl : fl.fields with
    | nil => exact Or.inl rfl
    | cons f fs =>
        simp only [gaFieldListEnds, hfl, List.map_cons]
        rcases gaLastD_mem_or_default 0 (gaFieldEnd f :: List.map gaFieldEnd fs) with h | h
        · exact Or.inl h
        · exact Or.inr h

def gaBlockEnd (lbrace rbrace : Nat) (stmtEnds : List Nat) : Nat :=
  if rbrace ≠ 0 then rbrace + 1
  else match stmtEnds with
    | [] => lbrace
    | _ => gaLastD lbrace stmtEnds

def gaEmptyStmtEnd (semicolon : Nat) (implicit : Bool) : Nat :=
  if implicit = true then semicolon else semicolon + 1

def gaReturnStmtEnd (ret : Nat) (ends : List Nat) : Nat :=
  match ends with
  | [] => ret + 6
  | _ => gaLastD ret ends

def gaCaseClauseEnd (colon : Nat) (ends : List Nat) : Nat :=
  match ends with
  | [] => colon + 1
  | _ => gaLastD colon ends

theorem goast_block_and_clause_end_contract
    (lb rb n m : Nat) (ends : List Nat) :
    (rb ≠ 0 → gaBlockEnd lb rb ends = rb + 1) ∧
    gaBlockEnd lb 0 [] = lb ∧
    gaBlockEnd lb 0 [n] = n ∧
    (ends ≠ [] →
      gaBlockEnd lb 0 ends = lb ∨ gaBlockEnd lb 0 ends ∈ ends) ∧
    gaBlockEnd lb 0 (n :: m :: ends) = gaLastD lb (n :: m :: ends) ∧
    gaEmptyStmtEnd n true = n ∧
    gaEmptyStmtEnd n false = n + 1 ∧
    gaReturnStmtEnd n [] = n + 6 ∧
    gaReturnStmtEnd n (m :: ends) = gaLastD n (m :: ends) ∧
    gaCaseClauseEnd n [] = n + 1 ∧
    gaCaseClauseEnd n (m :: ends) = gaLastD n (m :: ends) ∧
    gaBlockEnd 3 0 [10, 20] = 20 ∧
    gaBlockEnd 3 5 [] = 6 ∧
    gaReturnStmtEnd 4 [] = 10 ∧
    gaCaseClauseEnd 9 [] = 10 ∧
    gaEmptyStmtEnd 7 true = 7 := by
  refine ⟨?_, rfl, rfl, ?_, ?_, rfl, rfl, rfl, rfl, rfl, rfl, by decide,
    by decide, by decide, by decide, by decide⟩
  · intro h
    unfold gaBlockEnd
    rw [ite_eq_left h]
  · intro hne
    unfold gaBlockEnd
    by_cases hr : (0 : Nat) ≠ 0
    · exact absurd rfl hr
    · rw [ite_eq_right hr]
      cases ends with
      | nil => exact absurd rfl hne
      | cons e es =>
          rcases gaLastD_mem_or_default lb (e :: es) with h | h
          · exact Or.inl h
          · exact Or.inr h
  · unfold gaBlockEnd
    rw [ite_eq_right (by decide)]


structure GaFuncTypeM where
  funcPos : Nat
  paramsPos : Nat
  paramsEnd : Nat
  resultsEnd? : Option Nat

def gaFuncTypePos (ft : GaFuncTypeM) : Nat :=
  if ft.funcPos ≠ 0 then ft.funcPos else ft.paramsPos

def gaFuncTypeEnd (ft : GaFuncTypeM) : Nat :=
  match ft.resultsEnd? with
  | some e => e
  | none => ft.paramsEnd

structure GaFuncDeclM where
  type : GaFuncTypeM
  bodyEnd? : Option Nat

def gaFuncDeclEnd (fd : GaFuncDeclM) : Nat :=
  match fd.bodyEnd? with
  | some b => b
  | none => gaFuncTypeEnd fd.type

structure GaIfM where
  bodyEnd : Nat
  elseEnd? : Option Nat

def gaIfEnd (x : GaIfM) : Nat :=
  match x.elseEnd? with
  | some e => e
  | none => x.bodyEnd

def gaCompositePos (typePos? : Option Nat) (lbrace : Nat) : Nat :=
  match typePos? with
  | some p => p
  | none => lbrace

def gaNodeFromIdent (idTag : Nat) : Nat := idTag

theorem goast_func_if_end_contract
    (ft : GaFuncTypeM) (fd : GaFuncDeclM)
    (funcPos paramsPos paramsEnd : Nat) (resEnd bodyEnd elseEnd : Nat)
    (lbrace : Nat) (typePos? : Option Nat) (tab : Nat) :
    (funcPos ≠ 0 → gaFuncTypePos
      { funcPos := funcPos, paramsPos := paramsPos, paramsEnd := paramsEnd,
        resultsEnd? := some resEnd } = funcPos) ∧
    gaFuncTypePos
      { funcPos := 0, paramsPos := paramsPos, paramsEnd := paramsEnd,
        resultsEnd? := none } = paramsPos ∧
    gaFuncTypeEnd
      { funcPos := 0, paramsPos := paramsPos, paramsEnd := paramsEnd,
        resultsEnd? := some resEnd } = resEnd ∧
    gaFuncTypeEnd
      { funcPos := 0, paramsPos := paramsPos, paramsEnd := paramsEnd,
        resultsEnd? := none } = paramsEnd ∧
    (ft.resultsEnd? = some resEnd → gaFuncTypeEnd ft = resEnd) ∧
    (fd.bodyEnd? = some bodyEnd → gaFuncDeclEnd fd = bodyEnd) ∧
    (fd.bodyEnd? = none → gaFuncDeclEnd fd = gaFuncTypeEnd fd.type) ∧
    gaFuncDeclEnd { type := { funcPos := 3, paramsPos := 4, paramsEnd := 9, resultsEnd? := some 20 }, bodyEnd? := some 30 } = 30 ∧
    gaFuncDeclEnd { type := { funcPos := 3, paramsPos := 4, paramsEnd := 9, resultsEnd? := some 20 }, bodyEnd? := none } = 20 ∧
    gaIfEnd { bodyEnd := bodyEnd, elseEnd? := some elseEnd } = elseEnd ∧
    gaIfEnd { bodyEnd := bodyEnd, elseEnd? := none } = bodyEnd ∧
    gaCompositePos (some resEnd) lbrace = resEnd ∧
    gaCompositePos none lbrace = lbrace ∧
    gaNodeFromIdent tab = tab := by
  refine ⟨?_, ?_, rfl, rfl, ?_, ?_, ?_, rfl, rfl, rfl, rfl, ?_, ?_, rfl⟩
  · intro h; unfold gaFuncTypePos; rw [ite_eq_left h]
  · unfold gaFuncTypePos
    show (if (0 : Nat) ≠ 0 then 0 else paramsPos) = paramsPos
    rw [ite_eq_right (by decide)]
  · intro h; unfold gaFuncTypeEnd; rw [h]
  · intro h; unfold gaFuncDeclEnd; rw [h]
  · intro h; unfold gaFuncDeclEnd; rw [h]
  · unfold gaCompositePos; rfl
  · unfold gaCompositePos; rfl

structure GaImportSpecM where
  docPos? : Option Nat
  namePos? : Option Nat
  pathPos : Nat

def gaImportSpecPos (v : GaImportSpecM) : Nat :=
  match v.docPos? with
  | some p => p
  | none =>
      match v.namePos? with
      | some n => n
      | none => v.pathPos

structure GaValueSpecM where
  docPos? : Option Nat
  names : List Nat
  typePos : Nat
  typeEnd : Nat
  valuesEnds : List Nat
  commentEnd? : Option Nat

def gaValueSpecPos (v : GaValueSpecM) : Nat :=
  match v.docPos? with
  | some p => p
  | none =>
      match v.names with
      | [] => v.typePos
      | n :: _ => n

def gaValueSpecEnd (v : GaValueSpecM) : Nat :=
  match v.commentEnd? with
  | some e => e
  | none =>
      match v.valuesEnds with
      | [] => v.typeEnd
      | _ => gaLastD v.typeEnd v.valuesEnds

def gaTypeSpecEnd (commentEnd? : Option Nat) (typeEnd : Nat) : Nat :=
  match commentEnd? with
  | some e => e
  | none => typeEnd

structure GaGenDeclM where
  tokPos : Nat
  tokLen : Nat
  lparen : Nat
  rparen : Nat
  specEnds : List Nat

def gaGenDeclEnd (v : GaGenDeclM) : Nat :=
  if v.rparen ≠ 0 then v.rparen + 1
  else match v.specEnds with
    | [] => v.tokPos + v.tokLen
    | _ => gaLastD (v.tokPos + v.tokLen) v.specEnds

def gaBranchStmtEnd (tokPos tokLen : Nat) (label? : Option (Nat × Nat)) : Nat :=
  match label? with
  | some pl => pl.1 + pl.2
  | none => tokPos + tokLen

def gaEllipsisEnd (ellipsis : Nat) (eltEnd? : Option Nat) : Nat :=
  match eltEnd? with
  | some e => e
  | none => ellipsis + 3

structure GaAssignStmtM where
  lhsPos : List Nat
  tokPos : Nat
  rhsEnds : List Nat

def gaAssignStmtPos (v : GaAssignStmtM) : Nat :=
  match v.lhsPos with
  | [] => 0
  | p :: _ => p

def gaAssignStmtEnd (v : GaAssignStmtM) : Nat :=
  match v.rhsEnds with
  | [] => v.tokPos
  | _ => gaLastD v.tokPos v.rhsEnds

theorem goast_spec_position_contract
    (iv : GaImportSpecM) (vv : GaValueSpecM) (d name p e n : Nat) (rest : List Nat) :
    (iv.docPos? = some d → gaImportSpecPos iv = d) ∧
    (iv.docPos? = none → iv.namePos? = some name → gaImportSpecPos iv = name) ∧
    (iv.docPos? = none → iv.namePos? = none → gaImportSpecPos iv = iv.pathPos) ∧
    (vv.docPos? = some d → gaValueSpecPos vv = d) ∧
    (vv.docPos? = none → vv.names = [] → gaValueSpecPos vv = vv.typePos) ∧
    (vv.docPos? = none → vv.names = n :: rest → gaValueSpecPos vv = n) ∧
    (vv.commentEnd? = some e → gaValueSpecEnd vv = e) ∧
    (vv.commentEnd? = none → vv.valuesEnds = [] → gaValueSpecEnd vv = vv.typeEnd) ∧
    (vv.commentEnd? = none → vv.valuesEnds = 5 :: 6 :: rest →
      gaValueSpecEnd vv = gaLastD vv.typeEnd (6 :: rest)) ∧
    gaTypeSpecEnd (some n) p = n ∧
    gaTypeSpecEnd none p = p ∧
    gaBranchStmtEnd d name (some (n, p)) = n + p ∧
    gaEllipsisEnd n (some p) = p ∧
    gaEllipsisEnd n none = n + 3 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl, rfl, rfl, rfl, rfl⟩
  · intro h; unfold gaImportSpecPos; rw [h]
  · intro hd hn; unfold gaImportSpecPos; rw [hd, hn]
  · intro hd hn; unfold gaImportSpecPos; rw [hd, hn]
  · intro h; unfold gaValueSpecPos; rw [h]
  · intro hd hn; unfold gaValueSpecPos; rw [hd, hn]
  · intro hd hn; unfold gaValueSpecPos; rw [hd, hn]
  · intro h; unfold gaValueSpecEnd; rw [h]
  · intro hc hv; unfold gaValueSpecEnd; rw [hc, hv]
  · intro hc hv; unfold gaValueSpecEnd; rw [hc, hv]; rfl
theorem goast_decl_assign_end_contract
    (tokPos tokLen lparen rparen p n : Nat) (specEnds rhs lhs : List Nat) :
    (rparen ≠ 0 → gaGenDeclEnd { tokPos := tokPos, tokLen := tokLen, lparen := lparen, rparen := rparen, specEnds := specEnds } = rparen + 1) ∧
    gaGenDeclEnd { tokPos := 4, tokLen := 3, lparen := 0, rparen := 0, specEnds := [] } = 7 ∧
    gaGenDeclEnd { tokPos := 4, tokLen := 3, lparen := 0, rparen := 0, specEnds := [10, 12] } = 12 ∧
    gaAssignStmtPos { lhsPos := [], tokPos := p, rhsEnds := [] } = 0 ∧
    gaAssignStmtPos { lhsPos := n :: lhs, tokPos := p, rhsEnds := [] } = n ∧
    gaAssignStmtEnd { lhsPos := [], tokPos := p, rhsEnds := [] } = p ∧
    gaAssignStmtEnd { lhsPos := [], tokPos := p, rhsEnds := [5, 6] } = 6 ∧
    (rhs ≠ [] →
      gaAssignStmtEnd { lhsPos := [], tokPos := p, rhsEnds := rhs } = gaLastD p rhs) := by
  refine ⟨?_, by decide, by decide, rfl, rfl, rfl, rfl, ?_⟩
  · intro hr; unfold gaGenDeclEnd; rw [ite_eq_left hr]
  · intro hne
    unfold gaAssignStmtEnd
    cases rhs with
    | nil => exact absurd rfl hne
    | cons r rs => rfl
end GoAstMoreF

end XDesign.Stdlib.CompatGoMoreF
