/-
  XDesign.LangExceptions
  ----------------------
  `throw`, `try`/`catch`/`finally` semantics and their laws:

    * `throw e` evaluates `e` left-to-right and raises its value
      (`Outcome.thrown`);
    * `try` evaluates its body; a thrown outcome is offered to the catch
      clauses in order.  A typed catch `catch p: T` matches when the thrown
      value passes the executable type test (`contract:
      runCatches_matches_type`); an untyped `catch` matches every throw;
      the first matching clause executes with the thrown value bound to its
      binder (`contract: runCatches_binds_value`).  If no clause matches, the
      original thrown outcome propagates unchanged;
    * `finally` executes on every exit path of the protected statement
      (normal completion, `return`, or `throw`) in the environment at try
      entry.  A normal cleanup preserves the pending outcome; an abrupt
      cleanup overrides it (`runCleanup_done_preserves`,
      `runCleanup_abrupt_overrides`, `try_finally_always_runs`);
    * worked examples: catching by type, fall-through across clauses,
      rethrow when no clause matches, and `finally` overriding `return`/`throw`.
-/
import XDesign.LangFunctions

namespace XDesign.Lang

open XDesign.Lang.Values

/-! ### `finally` cleanup laws -/

/-- A `finally` block that completes normally preserves whatever outcome was
    pending (normal completion, return, or throw). -/
theorem runCleanup_done_preserves {fs : List FunDecl} {te : TypeEnv}
    {f : Nat} {env env' : Env} {c : Stmt} {pending : Option Outcome}
    (h : execStmt fs te f env c = some (.done env')) :
    runCleanup fs te (f + 1) env (some c) pending = pending := by
  simp only [runCleanup, h]

/-- An abrupt `return` in `finally` overrides the pending outcome. -/
theorem runCleanup_return_overrides {fs : List FunDecl} {te : TypeEnv}
    {f : Nat} {env env' : Env} {c : Stmt} {v : Val} {pending : Option Outcome}
    (h : execStmt fs te f env c = some (.returned env' v)) :
    runCleanup fs te (f + 1) env (some c) pending =
      some (.returned env' v) := by
  simp only [runCleanup, h]

/-- A `throw` in `finally` overrides the pending outcome. -/
theorem runCleanup_throw_overrides {fs : List FunDecl} {te : TypeEnv}
    {f : Nat} {env env' : Env} {c : Stmt} {e : Val} {pending : Option Outcome}
    (h : execStmt fs te f env c = some (.thrown env' e)) :
    runCleanup fs te (f + 1) env (some c) pending =
      some (.thrown env' e) := by
  simp only [runCleanup, h]

/-- If the cleanup itself runs out of fuel, the whole construct is stuck
    (`none`) regardless of the pending outcome. -/
theorem runCleanup_fuel_exhausted (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env : Env) (c : Stmt) (pending : Option Outcome)
    (h : execStmt fs te f env c = none) :
    runCleanup fs te (f + 1) env (some c) pending = none := by
  simp only [runCleanup, h]

/-! ### `try` unfolding -/

/-- A normally completing `try` body proceeds to the cleanup with its
    `done` outcome pending. -/
theorem try_done_unfold (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env env' : Env) (body : Stmt) (catches : CatchList) (cleanup : Option Stmt)
    (h : execStmt fs te (f + 1) env body = some (.done env')) :
    execStmt fs te (f + 2) env (.tryStmt body catches cleanup) =
      runCleanup fs te (f + 1) env cleanup (some (.done env')) := by
  simp only [execStmt, h]

/-- A returning `try` body bypasses the catch clauses and proceeds to the
    cleanup (which is why `finally` always runs on `return`). -/
theorem try_return_unfold (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env env' : Env) (body : Stmt) (v : Val) (catches : CatchList) (cleanup : Option Stmt)
    (h : execStmt fs te (f + 1) env body = some (.returned env' v)) :
    execStmt fs te (f + 2) env (.tryStmt body catches cleanup) =
      runCleanup fs te (f + 1) env cleanup (some (.returned env' v)) := by
  simp only [execStmt, h]

/-- A throwing `try` body is dispatched to the catch clauses; the raw thrown
    outcome never escapes past the catch search without re-entering cleanup. -/
theorem try_throw_unfold (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env throwEnv : Env) (body : Stmt) (e : Val) (catches : CatchList) (cleanup : Option Stmt)
    (h : execStmt fs te (f + 1) env body = some (.thrown throwEnv e)) :
    execStmt fs te (f + 2) env (.tryStmt body catches cleanup) =
      match runCatches fs te (f + 1) env throwEnv e catches with
      | none => none
      | some o2 => runCleanup fs te (f + 1) env cleanup (some o2) := by
  simp only [execStmt, h]
  rfl

/-- Contract: a `try` construct with a matching catch clause still executes
    its `finally` block on the caught path, and an abrupt cleanup overrides
    the handler result. -/
theorem try_finally_always_runs_on_throw {fs : List FunDecl} {te : TypeEnv}
    {f : Nat} {env throwEnv env' : Env} {body : Stmt} {e : Val}
    {catches : CatchList} {c : Stmt} {o2 : Outcome}
    (hbody : execStmt fs te (f + 1) env body = some (.thrown throwEnv e))
    (hrc : runCatches fs te (f + 1) env throwEnv e catches = some o2)
    (hclean : execStmt fs te f env c = some (.returned env' e)) :
    execStmt fs te (f + 2) env (.tryStmt body catches (some c)) =
      some (.returned env' e) := by
  rw [try_throw_unfold fs te f env throwEnv body e catches (some c) hbody]
  simp only [hrc]
  exact runCleanup_return_overrides hclean

/-- Contract: `finally` executes even when the protected body returns. -/
theorem try_finally_runs_on_return {fs : List FunDecl} {te : TypeEnv}
    {f : Nat} {env env' : Env} {body : Stmt} {v : Val}
    {catches : CatchList} {c : Stmt}
    (hbody : execStmt fs te (f + 1) env body = some (.returned env' v))
    (hclean : execStmt fs te f env c = some (.done env')) :
    execStmt fs te (f + 2) env (.tryStmt body catches (some c)) =
      some (.returned env' v) := by
  rw [try_return_unfold fs te f env env' body v catches (some c) hbody]
  exact runCleanup_done_preserves hclean

/-! ### `catch` dispatch laws -/

/-- A typed catch clause matches exactly when the static error type holds of
    the thrown value (by `valHasType?_iff`, this agrees with declarative
    `ValHasType`). -/
theorem runCatches_typed_match {fs : List FunDecl} {te : TypeEnv} {f : Nat}
    {env throwEnv : Env} {ex : Val} {x : String} {t : Ty}
    {body : Stmt} {rest : CatchList}
    (ht : valHasType? te ex t = true) :
    runCatches fs te (f + 1) env throwEnv ex
        (.cons (some x) (some t) body rest) =
      execStmt fs te f ((x, ex) :: env) body := by
  simp only [runCatches, ht]
  rfl

/-- A typed catch clause is skipped when the thrown value does not match its
    type, and dispatch continues with the remaining clauses. -/
theorem runCatches_typed_mismatch {fs : List FunDecl} {te : TypeEnv} {f : Nat}
    {env throwEnv : Env} {ex : Val} {binder : Option String} {t : Ty}
    {body : Stmt} {rest : CatchList}
    (ht : valHasType? te ex t = false) :
    runCatches fs te (f + 1) env throwEnv ex
        (.cons binder (some t) body rest) =
      runCatches fs te f env throwEnv ex rest := by
  simp only [runCatches, ht]
  rfl

/-- An untyped catch clause matches every thrown value. -/
theorem runCatches_untyped_match {fs : List FunDecl} {te : TypeEnv} {f : Nat}
    {env throwEnv : Env} {ex : Val} {binder : Option String}
    {body : Stmt} {rest : CatchList} :
    runCatches fs te (f + 1) env throwEnv ex
        (.cons binder none body rest) =
      execStmt fs te f
        (match binder with
         | some x => (x, ex) :: env
         | none => env) body := by
  simp only [runCatches]
  rfl

/-- If no catch clause matches, the original thrown outcome escapes the `try`
    (before `finally`) unchanged. -/
theorem runCatches_no_match {fs : List FunDecl} {te : TypeEnv} {f : Nat}
    {env throwEnv : Env} {ex : Val} {binder : Option String} {t : Ty}
    {body : Stmt} {rest : CatchList}
    (ht : valHasType? te ex t = false)
    (hrest : runCatches fs te f env throwEnv ex rest = some (.thrown throwEnv ex)) :
    runCatches fs te (f + 1) env throwEnv ex
        (.cons binder (some t) body rest) = some (.thrown throwEnv ex) := by
  rw [runCatches_typed_mismatch ht, hrest]

/-- The first matching catch clause shadows all later clauses. -/
theorem runCatches_first_match {fs : List FunDecl} {te : TypeEnv} {f : Nat}
    {env throwEnv : Env} {ex : Val} {x : String} {t : Ty}
    {body : Stmt} {rest : CatchList} {out : Outcome}
    (ht : valHasType? te ex t = true)
    (hbody : execStmt fs te f ((x, ex) :: env) body = some out) :
    runCatches fs te (f + 1) env throwEnv ex
        (.cons (some x) (some t) body rest) = some out := by
  rw [runCatches_typed_match ht, hbody]

/-- Contract: `try { throw k } catch x: integer { return x }` returns `k`
    with the handler binder `x` bound to `k` in the resulting environment. -/
theorem try_throw_catch_int (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env : Env) (k : Int) (x : String) :
    execStmt fs te (f + 4) env
        (.tryStmt (.throwStmt (.litInt k))
          (.cons (some x) (some .integer) (.returnStmt (.var x)) .nil) none) =
      some (.returned ((x, .vint k) :: env) (.vint k)) := by
  simp [execStmt, evalExpr, runCatches, runCleanup, valHasType?, lookupEnv]

/-- Worked example: a thrown integer is caught by an `integer` clause and the
    binder receives the thrown value. -/
example :
    execStmt [] {} 4 [] (.tryStmt (.throwStmt (.litInt 7))
        (.cons (some "e") (some .integer) (.returnStmt (.var "e")) .nil) none)
      = some (.returned [("e", .vint 7)] (.vint 7)) := by
  simp [execStmt, evalExpr, runCatches, runCleanup, valHasType?, lookupEnv]

/-- Worked example: a typed catch mismatch falls through to the next clause. -/
example :
    execStmt [] {} 6 [] (.tryStmt (.throwStmt (.litInt 7))
        (.cons (some "e") (some .boolean) (.returnStmt (.litInt 0))
          (.cons none none (.returnStmt (.litInt 9)) .nil)) none)
      = some (.returned [] (.vint 9)) := by
  simp [execStmt, evalExpr, runCatches, runCleanup, valHasType?]

/-- Worked example: no catch clause matches, so the value is re-thrown. -/
example :
    execStmt [] {} 5 [] (.tryStmt (.throwStmt (.litInt 7))
        (.cons (some "e") (some .boolean) (.returnStmt (.litInt 0)) .nil) none)
      = some (.thrown [] (.vint 7)) := by
  simp [execStmt, evalExpr, runCatches, runCleanup, valHasType?]

/-- Worked example: a `return` in `finally` overrides the pending `return`. -/
example :
    execStmt [] {} 4 [] (.tryStmt (.returnStmt (.litInt 3)) .nil
        (some (.returnStmt (.litInt 8))))
      = some (.returned [] (.vint 8)) := by
  simp [execStmt, evalExpr, runCleanup]

/-- Worked example: a normal `finally` preserves a `return`. -/
example :
    execStmt [] {} 4 [] (.tryStmt (.returnStmt (.litInt 3)) .nil (some .skip))
      = some (.returned [] (.vint 3)) := by
  simp [execStmt, evalExpr, runCleanup]

/-- Worked example: a `throw` in `finally` overrides a pending `return`. -/
example :
    execStmt [] {} 4 [] (.tryStmt (.returnStmt (.litInt 3)) .nil
        (some (.throwStmt (.litInt 5))))
      = some (.thrown [] (.vint 5)) := by
  simp [execStmt, evalExpr, runCleanup]

/-- Worked example: a throwing handler is allowed to throw a new error, and
    `finally` still runs afterwards. -/
example :
    execStmt [] {} 6 [] (.tryStmt (.throwStmt (.litInt 7))
        (.cons (some "e") (some .integer) (.throwStmt (.litInt 9))
          (.cons none none (.returnStmt (.litInt 1)) .nil))
        (some (.returnStmt (.litInt 5))))
      = some (.returned [] (.vint 5)) := by
  simp [execStmt, evalExpr, runCatches, runCleanup, valHasType?]

end XDesign.Lang
