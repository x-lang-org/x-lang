/-
  XDesign.LangFunctions
  ---------------------
  Operational semantics of the X language surface fragment:

    * a function table `List FunDecl` (top-level functions, no first-class
      closures); calls are by value with left-to-right argument evaluation;
      recursion is supported because the function table is looked up again on
      every call;
    * a fuel-indexed evaluator `evalExpr` / `evalArgs` / `execStmt` /
      `evalArms` / `runCatches` returning `none` only when fuel is exhausted;
    * pattern matching `matchPattern` / `matchFields` / `matchPatterns`
      (pairwise over the canonical positional field order);
    * runtime failures (division by zero, bad operands, failed runtime type
      checks, unmatched `when`) raise the built-in error value
      `builtinError`; failures in subexpressions propagate as thrown values;
    * statements: blocks via `seq`/`letS` continuation form, assignment to
      existing bindings, `if`, `while`, `return`, `when`, `throw` and
      `try`/`catch`/`finally`.  `finally` runs in the environment at try entry
      and runs on every exit path (normal, return, throw); an abrupt exit
      (return/throw) in `finally` overrides the pending outcome.
-/
import XDesign.LangSyntax

namespace XDesign.Lang

open XDesign.Lang.Values

/-- Find a function declaration by name (first match wins). -/
def findFun : List FunDecl → String → Option FunDecl
  | [], _ => none
  | f :: rest, name => if f.name = name then some f else findFun rest name

theorem findFun_mem {fs : List FunDecl} {name : String} {f : FunDecl}
    (h : findFun fs name = some f) : f ∈ fs := by
  induction fs with
  | nil => simp [findFun] at h
  | cons g rest ih =>
      simp only [findFun] at h
      split at h
      · rename_i hg
        simp at h
        subst h
        exact List.mem_cons_self ..
      · exact List.mem_cons_of_mem _ (ih h)

/-- Result of evaluating an expression (or an argument list): either a value
    or a thrown error payload. -/
inductive Res (α : Type) where
  | ok (a : α)
  | fault (e : Val)

/-- Monadic bind for `Option (Res α)`, propagating `none` (fuel exhaustion)
    and thrown faults, and sequencing success values left-to-right. -/
def OptRes.bind {α β : Type} : Option (Res α) → (α → Option (Res β)) → Option (Res β)
  | none, _ => none
  | some (.fault e), _ => some (.fault e)
  | some (.ok a), k => k a

/-- Map a success value, preserving faults and fuel exhaustion. -/
def OptRes.map {α β : Type} (k : α → β) : Option (Res α) → Option (Res β)
  | none => none
  | some (.fault e) => some (.fault e)
  | some (.ok a) => some (.ok (k a))

/-- Outcome of executing a statement: normal completion, `return`, or a
    thrown error (with the environment current at the raise point). -/
inductive Outcome where
  | done (env : Env)
  | returned (env : Env) (v : Val)
  | thrown (env : Env) (e : Val)

/-- Evaluate a binary operator on values.  `none` denotes a runtime error
    (wrong operand types or division/modulo by zero), which the evaluator
    turns into a thrown `builtinError`. -/
def binopVal (op : BinOp) (a b : Val) : Option Val :=
  match op with
  | .add =>
      match a, b with
      | .vint x, .vint y => some (.vint (x + y))
      | _, _ => none
  | .sub =>
      match a, b with
      | .vint x, .vint y => some (.vint (x - y))
      | _, _ => none
  | .mul =>
      match a, b with
      | .vint x, .vint y => some (.vint (x * y))
      | _, _ => none
  | .div =>
      match a, b with
      | .vint x, .vint y => if y = 0 then none else some (.vint (x / y))
      | _, _ => none
  | .mod =>
      match a, b with
      | .vint x, .vint y => if y = 0 then none else some (.vint (x % y))
      | _, _ => none
  | .eq => some (.vbool (valEq a b))
  | .ne => some (.vbool (!valEq a b))
  | .lt =>
      match a, b with
      | .vint x, .vint y => some (.vbool (decide (x < y)))
      | _, _ => none
  | .le =>
      match a, b with
      | .vint x, .vint y => some (.vbool (decide (x ≤ y)))
      | _, _ => none
  | .andOp => none
  | .orOp => none

/- Structural pattern matching, returning the list of bindings introduced by
    the pattern (in left-to-right field order), or `none` if the value does
    not match.  Record/choice patterns are matched pairwise against fields in
    canonical declaration order. -/
mutual
def matchPattern (te : TypeEnv) : Pattern → Val → Option (List (String × Val))
  | .wild, _ => some []
  | .bind x, v => some [(x, v)]
  | .litInt n, v =>
      match v with
      | .vint m => if n = m then some [] else none
      | _ => none
  | .litBool b, v =>
      match v with
      | .vbool c => if b = c then some [] else none
      | _ => none
  | .litUnit, v =>
      match v with
      | .vunit => some []
      | _ => none
  | .litStr s, v =>
      match v with
      | .vstr t => if s = t then some [] else none
      | _ => none
  | .recordP rn fps, v =>
      match v with
      | .vrecord vn fs =>
          if rn = vn then matchFields te fps fs else none
      | _ => none
  | .choiceP cn tag fps, v =>
      match v with
      | .vchoice vn vtag vfs =>
          if cn = vn ∧ tag = vtag then matchFields te fps vfs else none
      | _ => none
  | .typeP t named, v =>
      if valHasType? te v t then
        match named with
        | some x => some [(x, v)]
        | none => some []
      else none
  | .orP a b, v =>
      match matchPattern te a v with
      | some bs => some bs
      | none => matchPattern te b v

def matchFields (te : TypeEnv) :
    List (String × Pattern) → List Val → Option (List (String × Val))
  | [], [] => some []
  | (_, p) :: ps, v :: vs =>
      match matchPattern te p v with
      | none => none
      | some bs1 =>
          match matchFields te ps vs with
          | none => none
          | some bs2 => some (bs1 ++ bs2)
  | _, _ => none
end

/-- Try alternative patterns of one arm left to right. -/
def matchPatterns (te : TypeEnv) : List Pattern → Val → Option (List (String × Val))
  | [], _ => none
  | p :: ps, v =>
      match matchPattern te p v with
      | some bs => some bs
      | none => matchPatterns te ps v

/- Fuel-indexed call-by-value evaluator (mutually recursive over
    expressions, argument lists, statements, `when` arms, `catch` lists and
    cleanup blocks).  Every recursive call consumes one unit of fuel; `none`
    means fuel was exhausted.  Runtime errors are reported as `Res.fault` /
    `Outcome.thrown`. -/
mutual
def evalExpr (fs : List FunDecl) (te : TypeEnv) :
    Nat → Env → Expr → Option (Res Val)
  | 0, _, _ => none
  | _ + 1, _, .litInt n => some (.ok (.vint n))
  | _ + 1, _, .litBool b => some (.ok (.vbool b))
  | _ + 1, _, .litUnit => some (.ok .vunit)
  | _ + 1, _, .litStr s => some (.ok (.vstr s))
  | _ + 1, env, .var x =>
      match lookupEnv env x with
      | some v => some (.ok v)
      | none => some (.fault builtinError)
  | _ + 1, _, .listLit [] => some (.ok (.vlist []))
  | f + 1, env, .listLit es =>
      OptRes.map (fun vs => .vlist vs) (evalArgs fs te f env es)
  | _ + 1, _, .emptyList _ => some (.ok (.vlist []))
  | f + 1, env, .recordCon rn args =>
      OptRes.map (fun vs => .vrecord rn vs) (evalArgs fs te f env args)
  | f + 1, env, .choiceCon cn tag args =>
      OptRes.map (fun vs => .vchoice cn tag vs) (evalArgs fs te f env args)
  | f + 1, env, .binop .andOp a b =>
      OptRes.bind (evalExpr fs te f env a) fun va =>
        match va with
        | .vbool false => some (.ok (.vbool false))
        | .vbool true =>
            OptRes.bind (evalExpr fs te f env b) fun vb =>
              match vb with
              | .vbool bb => some (.ok (.vbool bb))
              | _ => some (.fault builtinError)
        | _ => some (.fault builtinError)
  | f + 1, env, .binop .orOp a b =>
      OptRes.bind (evalExpr fs te f env a) fun va =>
        match va with
        | .vbool true => some (.ok (.vbool true))
        | .vbool false =>
            OptRes.bind (evalExpr fs te f env b) fun vb =>
              match vb with
              | .vbool bb => some (.ok (.vbool bb))
              | _ => some (.fault builtinError)
        | _ => some (.fault builtinError)
  | f + 1, env, .binop op a b =>
      OptRes.bind (evalExpr fs te f env a) fun va =>
      OptRes.bind (evalExpr fs te f env b) fun vb =>
        match binopVal op va vb with
        | some v => some (.ok v)
        | none => some (.fault builtinError)
  | f + 1, env, .unop op a =>
      OptRes.bind (evalExpr fs te f env a) fun va =>
        match op, va with
        | .neg, .vint n => some (.ok (.vint (-n)))
        | .not, .vbool b => some (.ok (.vbool (!b)))
        | _, _ => some (.fault builtinError)
  | f + 1, env, .ite c a b =>
      OptRes.bind (evalExpr fs te f env c) fun vc =>
        match vc with
        | .vbool true => evalExpr fs te f env a
        | .vbool false => evalExpr fs te f env b
        | _ => some (.fault builtinError)
  | f + 1, env, .call fname args =>
      OptRes.bind (evalArgs fs te f env args) fun vs =>
        match findFun fs fname with
        | none => some (.fault builtinError)
        | some g =>
            match bindParams g.params vs with
            | none => some (.fault builtinError)
            | some benv =>
                match execStmt fs te f benv g.body with
                | none => none
                | some o =>
                    match o with
                    | .done _ => some (.ok .vunit)
                    | .returned _ v => some (.ok v)
                    | .thrown _ e => some (.fault e)

def evalArgs (fs : List FunDecl) (te : TypeEnv) :
    Nat → Env → List Expr → Option (Res (List Val))
  | 0, _, _ => none
  | _ + 1, _, [] => some (.ok [])
  | f + 1, env, e :: es =>
      OptRes.bind (evalExpr fs te f env e) fun v =>
      OptRes.bind (evalArgs fs te f env es) fun vs =>
        some (.ok (v :: vs))

def execStmt (fs : List FunDecl) (te : TypeEnv) :
    Nat → Env → Stmt → Option Outcome
  | 0, _, _ => none
  | _ + 1, env, .skip => some (.done env)
  | f + 1, env, .letS b e body =>
      match evalExpr fs te f env e with
      | none => none
      | some (.fault er) => some (.thrown env er)
      | some (.ok v) =>
          if valHasType? te v b.ty then
            execStmt fs te f ((b.name, v) :: env) body
          else some (.thrown env builtinError)
  | f + 1, env, .assign x e =>
      match evalExpr fs te f env e with
      | none => none
      | some (.fault er) => some (.thrown env er)
      | some (.ok v) =>
          match updateEnv env x v with
          | some env' => some (.done env')
          | none => some (.thrown env builtinError)
  | f + 1, env, .seq s1 s2 =>
      match execStmt fs te f env s1 with
      | none => none
      | some (.done env') => execStmt fs te f env' s2
      | some (.returned env' v) => some (.returned env' v)
      | some (.thrown env' e) => some (.thrown env' e)
  | f + 1, env, .ifStmt c s1 s2 =>
      match evalExpr fs te f env c with
      | none => none
      | some (.fault e) => some (.thrown env e)
      | some (.ok (.vbool true)) => execStmt fs te f env s1
      | some (.ok (.vbool false)) => execStmt fs te f env s2
      | some (.ok _) => some (.thrown env builtinError)
  | f + 1, env, .whileStmt c body =>
      match evalExpr fs te f env c with
      | none => none
      | some (.fault e) => some (.thrown env e)
      | some (.ok (.vbool false)) => some (.done env)
      | some (.ok (.vbool true)) =>
          match execStmt fs te f env body with
          | none => none
          | some (.done env') => execStmt fs te f env' (.whileStmt c body)
          | some (.returned env' v) => some (.returned env' v)
          | some (.thrown env' e) => some (.thrown env' e)
      | some (.ok _) => some (.thrown env builtinError)
  | f + 1, env, .returnStmt e =>
      match evalExpr fs te f env e with
      | none => none
      | some (.fault er) => some (.thrown env er)
      | some (.ok v) => some (.returned env v)
  | f + 1, env, .whenStmt scrut arms =>
      match evalExpr fs te f env scrut with
      | none => none
      | some (.fault e) => some (.thrown env e)
      | some (.ok v) => evalArms fs te f env v arms
  | f + 1, env, .throwStmt e =>
      match evalExpr fs te f env e with
      | none => none
      | some (.fault er) => some (.thrown env er)
      | some (.ok v) => some (.thrown env v)
  | f + 1, env, .tryStmt body catches cleanup =>
      match execStmt fs te f env body with
      | none => none
      | some o =>
          match o with
          | .thrown throwEnv ex =>
              match runCatches fs te f env throwEnv ex catches with
              | none => none
              | some o2 => runCleanup fs te f env cleanup (some o2)
          | _ => runCleanup fs te f env cleanup (some o)

def evalArms (fs : List FunDecl) (te : TypeEnv) :
    Nat → Env → Val → ArmList → Option Outcome
  | 0, _, _, _ => none
  | _ + 1, env, _, .nil => some (.thrown env builtinError)
  | f + 1, env, v, .cons pats guard body rest =>
      match matchPatterns te pats v with
      | none => evalArms fs te f env v rest
      | some bs =>
          match guard with
          | none => execStmt fs te f (bs ++ env) body
          | some g =>
              match evalExpr fs te f (bs ++ env) g with
              | none => none
              | some (.fault e) => some (.thrown (bs ++ env) e)
              | some (.ok (.vbool true)) => execStmt fs te f (bs ++ env) body
              | some (.ok (.vbool false)) => evalArms fs te f env v rest
              | some (.ok _) => some (.thrown (bs ++ env) builtinError)

/-- Select the first matching catch clause for a thrown value.  A clause with
    a static type `t` matches when `valHasType? te ex t` holds; an untyped
    catch matches every thrown value.  If no clause matches, the original
    thrown outcome is propagated. -/
def runCatches (fs : List FunDecl) (te : TypeEnv) :
    Nat → Env → Env → Val → CatchList → Option Outcome
  | 0, _, _, _, _ => none
  | _ + 1, _, throwEnv, ex, .nil => some (.thrown throwEnv ex)
  | f + 1, env, throwEnv, ex, .cons binder ty body rest =>
      let cenv := match binder with
                  | some x => (x, ex) :: env
                  | none => env
      match ty with
      | some t =>
          if valHasType? te ex t then
            execStmt fs te f cenv body
          else
            runCatches fs te f env throwEnv ex rest
      | none => execStmt fs te f cenv body

/-- Run an optional `finally` block.  A normal completion of the cleanup
    preserves the pending outcome; an abrupt completion (return or throw)
    overrides it. -/
def runCleanup (fs : List FunDecl) (te : TypeEnv) :
    Nat → Env → Option Stmt → Option Outcome → Option Outcome
  | _, _, none, pending => pending
  | 0, _, some _, _ => none
  | f + 1, env, some c, pending =>
      match execStmt fs te f env c with
      | none => none
      | some (.done _) => pending
      | some (.returned env' v) => some (.returned env' v)
      | some (.thrown env' e) => some (.thrown env' e)
end

/-! ### Basic unfolding lemmas -/

theorem evalExpr_litInt (fs : List FunDecl) (te : TypeEnv) (n fuel : Nat) (env : Env) :
    evalExpr fs te (fuel + 1) env (.litInt n) = some (.ok (.vint n)) := rfl

theorem evalExpr_litBool (fs : List FunDecl) (te : TypeEnv) (b : Bool) (fuel : Nat) (env : Env) :
    evalExpr fs te (fuel + 1) env (.litBool b) = some (.ok (.vbool b)) := rfl

theorem evalArgs_nil (fs : List FunDecl) (te : TypeEnv) (fuel : Nat) (env : Env) :
    evalArgs fs te (fuel + 1) env [] = some (.ok []) := rfl

theorem evalExpr_zero (fs : List FunDecl) (te : TypeEnv) (env : Env) (e : Expr) :
    evalExpr fs te 0 env e = none := rfl

theorem execStmt_zero (fs : List FunDecl) (te : TypeEnv) (env : Env) (s : Stmt) :
    execStmt fs te 0 env s = none := rfl

/-- `runCleanup` with no cleanup returns the pending outcome unchanged. -/
theorem runCleanup_none (fs : List FunDecl) (te : TypeEnv) (fuel : Nat) (env : Env)
    (pending : Option Outcome) :
    runCleanup fs te fuel env none pending = pending := by
  cases pending <;> simp [runCleanup]

/-- `runCatches` with no clauses propagates the thrown outcome unchanged. -/
theorem runCatches_nil (fs : List FunDecl) (te : TypeEnv) (fuel : Nat) (env throwEnv : Env)
    (ex : Val) :
    runCatches fs te (fuel + 1) env throwEnv ex .nil = some (.thrown throwEnv ex) := rfl

/-- Operation on an evaluated integer pair via `binopVal`. -/
theorem binopVal_add (x y : Int) :
    binopVal .add (.vint x) (.vint y) = some (.vint (x + y)) := rfl

theorem binopVal_div_zero (x : Int) :
    binopVal .div (.vint x) (.vint 0) = none := by simp [binopVal]

theorem binopVal_div_nonzero (x y : Int) (hy : y ≠ 0) :
    binopVal .div (.vint x) (.vint y) = some (.vint (x / y)) := by
  simp [binopVal, hy]

/-
  ### Determinism and worked examples
-/

/-- The evaluator and pattern matcher are deterministic functions: any two
    computed results agree. -/
theorem evalExpr_deterministic {fs : List FunDecl} {te : TypeEnv} {fuel : Nat}
    {env : Env} {e : Expr} {r1 r2 : Res Val}
    (h1 : evalExpr fs te fuel env e = some r1)
    (h2 : evalExpr fs te fuel env e = some r2) : r1 = r2 := by
  rw [h1] at h2
  exact Option.some.inj h2

theorem execStmt_deterministic {fs : List FunDecl} {te : TypeEnv} {fuel : Nat}
    {env : Env} {s : Stmt} {o1 o2 : Outcome}
    (h1 : execStmt fs te fuel env s = some o1)
    (h2 : execStmt fs te fuel env s = some o2) : o1 = o2 := by
  rw [h1] at h2
  exact Option.some.inj h2

/-- Contract: division of an integer by literal zero with enough fuel raises
    the built-in runtime error (it is not an unchecked Lean `Int.div`). -/
theorem evalExpr_div_zero_fault (fs : List FunDecl) (te : TypeEnv) (x : Int)
    (env : Env) (fuel : Nat) :
    evalExpr fs te (fuel + 2) env (.binop .div (.litInt x) (.litInt 0)) =
      some (.fault builtinError) := by
  rfl

/-- Contract: division of an integer by a nonzero literal returns the
    quotient. -/
theorem evalExpr_div_nonzero_ok (fs : List FunDecl) (te : TypeEnv) (x y : Int)
    (hy : y ≠ 0) (env : Env) (fuel : Nat) :
    evalExpr fs te (fuel + 2) env (.binop .div (.litInt x) (.litInt y)) =
      some (.ok (.vint (x / y))) := by
  simp [evalExpr, OptRes.bind, binopVal, hy]

/-- Contract: short-circuit `and`: once the left operand evaluates to
    `false`, the right operand is not evaluated (the result is `false` even
    if the right operand would fault, e.g. `1 / 0`). -/
theorem evalExpr_and_short_circuit (fs : List FunDecl) (te : TypeEnv) (env : Env)
    (f : Nat) (b : Expr) :
    evalExpr fs te (f + 2) env
        (.binop .andOp (.litBool false) b) = some (.ok (.vbool false)) := by
  rfl

/-- Contract: `or` short-circuits to `true` when the left operand is `true`. -/
theorem evalExpr_or_short_circuit (fs : List FunDecl) (te : TypeEnv) (env : Env)
    (f : Nat) (b : Expr) :
    evalExpr fs te (f + 2) env
        (.binop .orOp (.litBool true) b) = some (.ok (.vbool true)) := by
  rfl

/-- Recursive factorial over the function table. -/
def factFun : FunDecl :=
  { name := "fact",
    params := [{ name := "n", ty := .integer, isMutable := false }],
    ret := .integer,
    body := .ifStmt
      (.binop .eq (.var "n") (.litInt 0))
      (.returnStmt (.litInt 1))
      (.returnStmt (.binop .mul (.var "n")
        (.call "fact" [.binop .sub (.var "n") (.litInt 1)]))) }

def factFs : List FunDecl := [factFun]

/-- Worked example: `fact(3)` evaluates to `6`. -/
example : execStmt factFs {} 40 [] (.returnStmt (.call "fact" [.litInt 3]))
    = some (.returned [] (.vint 6)) := by
  simp [execStmt, evalExpr, evalArgs, findFun, bindParams, lookupEnv,
    binopVal, OptRes.bind, factFun, factFs, valEq]

/-- Worked example: a two-parameter function binds parameters in order and
    commits the first matching `if` branch. -/
def sum2Fun : FunDecl :=
  { name := "sum2",
    params := [{ name := "a", ty := .integer, isMutable := false },
               { name := "b", ty := .integer, isMutable := false }],
    ret := .integer,
    body := .returnStmt (.binop .add (.var "a") (.var "b")) }

example : execStmt [sum2Fun] {} 8 [] (.returnStmt (.call "sum2" [.litInt 4, .litInt 9]))
    = some (.returned [] (.vint 13)) := by
  simp [execStmt, evalExpr, evalArgs, findFun, bindParams, lookupEnv,
    binopVal, OptRes.bind, sum2Fun]

end XDesign.Lang
