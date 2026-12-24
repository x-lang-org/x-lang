/-
  XDesign.LangSyntax
  ------------------
  Abstract syntax of the X language surface fragment studied in the `Lang*`
  formalization:

    * binders and contexts (`Binder`, `Ctx`, `Env`, lookup/update helpers);
    * expressions: literals (integer, boolean, unit, string), variables,
      arithmetic (`+ - * / %`), comparisons (`== != < <=`), boolean operators
      (`and or not`, short-circuit left-to-right), `if` expressions, list
      literals (non-empty `[e1, ...]` plus explicitly typed empty list),
      record and choice construction (canonical positional field order),
      function calls;
    * patterns: wildcard, variable binding, literal patterns, record and
      choice-variant patterns (canonical positional fields), `type T named n`
      type patterns, and `|`-alternatives;
    * statements: `skip`, `let` / `let mutable` (scoped continuation form),
      assignment, sequence, `if`, `while`, `return`, `when` arms with guards,
      `throw`, and `try`/`catch`/`finally`;
    * top-level function declarations and whole programs.

  Named arguments, named pattern fields and block desugaring are treated as
  front-end canonicalization into the positional forms used here; see
  `LangProofs.md` for the correspondence table.
-/
import XDesign.LangValues

namespace XDesign.Lang

open XDesign.Lang.Values

/-- A binding: surface `let x: T`, `let mutable x: T`, a parameter `x: T`. -/
structure Binder where
  name : String
  ty : Ty
  isMutable : Bool
  deriving Repr, BEq, DecidableEq

/-- Lexical typing context, innermost binder first. -/
abbrev Ctx := List Binder

/-- Runtime environment: variable bindings, innermost first. -/
abbrev Env := List (String × Val)

/-- Look up a variable in the runtime environment (first match wins). -/
def lookupEnv : Env → String → Option Val
  | [], _ => none
  | (x, v) :: rest, y => if x = y then some v else lookupEnv rest y

/-- Look up a variable in the typing context (first match wins). -/
def lookupCtx : Ctx → String → Option Binder
  | [], _ => none
  | b :: rest, y => if b.name = y then some b else lookupCtx rest y

/-- Update the first binding of `x` (assignment to a mutable variable). -/
def updateEnv : Env → String → Val → Option Env
  | [], _, _ => none
  | (y, v) :: rest, x, nv =>
      if y = x then some ((y, nv) :: rest)
      else
        match updateEnv rest x nv with
        | some rest' => some ((y, v) :: rest')
        | none => none

/-- Environment of parameter bindings, in parameter order. -/
def bindParams : List Binder → List Val → Option Env
  | [], [] => some []
  | p :: ps, v :: vs =>
      match bindParams ps vs with
      | some rest => some ((p.name, v) :: rest)
      | none => none
  | _, _ => none

/-- All variable names bound by a context (diagnostic helper). -/
def ctxNames (ctx : Ctx) : List String := ctx.map Binder.name

theorem lookupEnv_mem {env : Env} {x : String} {v : Val}
    (h : lookupEnv env x = some v) : (x, v) ∈ env := by
  induction env with
  | nil => simp [lookupEnv] at h
  | cons p rest ih =>
      rcases p with ⟨y, w⟩
      simp only [lookupEnv] at h
      split at h
      · rename_i heq
        simp at h
        subst h
        have hyx : y = x := by simpa using heq
        simp [hyx]
      · exact List.mem_cons_of_mem _ (ih h)

theorem bindParams_length {ps : List Binder} {vs : List Val} {env : Env}
    (h : bindParams ps vs = some env) : env.length = ps.length := by
  induction ps generalizing vs env with
  | nil =>
      cases vs with
      | nil => simp [bindParams] at h; subst h; rfl
      | cons v vs => simp [bindParams] at h
  | cons p ps ih =>
      cases vs with
      | nil => simp [bindParams] at h
      | cons v vs =>
          simp only [bindParams] at h
          split at h
          · rename_i rest hrest
            simp at h
            subst h
            have := ih hrest
            simp [this]
          · simp at h

/-- Binary operators of the surface language. -/
inductive BinOp where
  | add | sub | mul | div | mod
  | eq | ne | lt | le
  | andOp | orOp
  deriving Repr, BEq, DecidableEq

/-- Unary operators. -/
inductive UnOp where
  | neg | not
  deriving Repr, BEq, DecidableEq

/-- Expressions.  `listLit` is non-empty; the empty list is written with an
    explicit element type (`emptyList t`).  Record/choice arguments are stored
    in canonical positional field order for the referenced declaration. -/
inductive Expr where
  | litInt (n : Int)
  | litBool (b : Bool)
  | litUnit
  | litStr (s : String)
  | var (x : String)
  | binop (op : BinOp) (a b : Expr)
  | unop (op : UnOp) (a : Expr)
  | ite (c a b : Expr)
  | listLit (es : List Expr)
  | emptyList (t : Ty)
  | recordCon (name : String) (args : List Expr)
  | choiceCon (cname tag : String) (args : List Expr)
  | call (fname : String) (args : List Expr)
  deriving Repr, BEq

/-- Patterns.  `recordP` and `choiceP` carry canonical positional fields. -/
inductive Pattern where
  | wild
  | bind (x : String)
  | litInt (n : Int)
  | litBool (b : Bool)
  | litUnit
  | litStr (s : String)
  | recordP (name : String) (fields : List (String × Pattern))
  | choiceP (cname tag : String) (fields : List (String × Pattern))
  | typeP (ty : Ty) (named : Option String)
  | orP (a b : Pattern)
  deriving Repr, BEq

/-
  Statement/arm/catch-clause syntax.  `tryStmt` carries its handler list and
  optional `finally` block directly so that `finally` is structurally
  visible to the semantics.  `CatchList` `ty = none` is the untyped `catch`.
-/
mutual
inductive Stmt where
  | skip
  | letS (b : Binder) (e : Expr) (body : Stmt)
  | assign (x : String) (e : Expr)
  | seq (s1 s2 : Stmt)
  | ifStmt (c : Expr) (s1 s2 : Stmt)
  | whileStmt (c : Expr) (body : Stmt)
  | returnStmt (e : Expr)
  | whenStmt (scrut : Expr) (arms : ArmList)
  | throwStmt (e : Expr)
  | tryStmt (body : Stmt) (catches : CatchList) (cleanup : Option Stmt)

/-- Ordered `when` arms: `patterns | guard => body`. -/
inductive ArmList where
  | nil
  | cons (patterns : List Pattern) (guard : Option Expr) (body : Stmt) (rest : ArmList)

/-- Ordered `catch` clauses: optional binder, optional static error type. -/
inductive CatchList where
  | nil
  | cons (binderName : Option String) (ty : Option Ty) (body : Stmt) (rest : CatchList)
end

/-- Top-level `function name(params) -> ret { body }`. -/
structure FunDecl where
  name : String
  params : List Binder
  ret : Ty
  body : Stmt

/-- A whole program: nominal declarations, function table and main statement. -/
structure Program where
  te : TypeEnv
  funs : List FunDecl
  main : Stmt

deriving instance Repr for Stmt, ArmList, CatchList, FunDecl, Program
deriving instance BEq for Stmt, ArmList, CatchList, FunDecl, Program

end XDesign.Lang
