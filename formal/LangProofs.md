# X surface-language semantics — machine-checked Lean 4.37.1 formalization

This document describes the `XDesign.Lang*` Lean modules: an executable,
sorry-free formalization of the X language surface fragment (values, records,
choices, `when` pattern matching, functions with recursion, and exceptions
`throw`/`try`/`catch`/`finally`).  All files live in `formal/XDesign/` and are
compiled against the existing `XDesign` Lean library without Mathlib.

## Files

| File | Contents |
| --- | --- |
| `XDesign/LangValues.lean` | Value types (`Ty`, `TyList`), nominal declarations (`RecordDecl`, `ChoiceDecl`, `TypeEnv`), runtime values (`Val`, `valEq`), structural size/induction, declarative value typing `ValHasType` / `FieldsHaveType` / `ValsHaveType`, executable checker `valHasType?`/`fieldsMatch?`/`ValsMatch`, soundness/completeness theorem `valHasType?_iff`, worked examples. |
| `XDesign/LangSyntax.lean` | Binders/contexts/environments (`Binder`, `Ctx`, `Env`, `lookupEnv`, `lookupCtx`, `updateEnv`, `bindParams`), operators, expressions (`Expr`), patterns (`Pattern`), statements (`Stmt`, `ArmList`, `CatchList`), function declarations (`FunDecl`), programs (`Program`). |
| `XDesign/LangFunctions.lean` | Function table lookup (`findFun`), pattern matching `matchPattern`/`matchFields`/`matchPatterns`, result type `Res`, outcomes `Outcome` (`done`/`returned`/`thrown`), binary operators with runtime-error signalling (`binopVal`), fuel-indexed call-by-value evaluator `evalExpr`/`evalArgs`/`execStmt`/`evalArms`/`runCatches`/`runCleanup`, determinism, contract lemmas, recursive `fact` and `sum2` worked examples. |
| `XDesign/LangRecords.lean` | Pattern-shape lemmas, `type T named n` pattern ↔ `ValHasType` contract, nominal record/choice match constraints, arity-mismatch lemma, first-match/guard semantics of `when` (`evalArms_*`), worked nominal examples. |
| `XDesign/LangExceptions.lean` | `finally` cleanup laws, `try` unfolding on normal/return/throw exits, catch-dispatch laws (typed match/mismatch, untyped match, no-match rethrow, first-match shadowing), `try`/`catch`/`finally` contract lemmas and worked examples. |

These five new files are now re-exported from `XDesign.lean`, so a single
`lake build` in `formal/` checks them together with the core, Turing and
standard-library proofs (41 jobs total).

## Correspondence to the surface language

| Surface syntax (`doc/x-language-from-scratch-design.md`) | Lean representation |
| --- | --- |
| `integer`, `boolean`, `unit`, `string`, `error`, `[T]`, `record R`, `choice C`, `function(A, B) -> C` | `Ty.integer`, `.boolean`, `.unit`, `.string`, `.error`, `.list t`, `.record name`, `.choice name`, `.func params ret` where `params : TyList` |
| `record Person { name: string, age: integer }` | `RecordDecl` with `fields : List FieldDecl`, order preserved |
| `choice Result<T, E> { ok(value: T), error(problem: E) }` | `ChoiceDecl` with `variants : List VariantDecl` (type parameters are not tracked; `T`/`E` occur only in declaration field types) |
| literals `1`, `true`, `()`, `"s"`, `[e1, e2]`, empty list `[] : [T]` | `Expr.litInt`, `.litBool`, `.litUnit`, `.litStr`, `.listLit es` (non-empty; `[ ]` also accepted by `evalExpr`), `.emptyList t` |
| `x`, `a + b` etc., `and`/`or`/`not`, `if c then a else b` | `Expr.var`, `.binop op a b`, `.unop op a`, `.ite c a b`; `and`/`or` evaluate left-to-right and short-circuit |
| `Person(name: "Ada", age: 36)`, `Result.ok(value: v)` | `Expr.recordCon "Person" [e_name; e_age]`, `.choiceCon "Result" "ok" [e_v]` in canonical positional order (named-argument order is a front-end canonicalization) |
| `function f(a: T, b: U) -> R { body }` | `FunDecl` with `params : List Binder`, `ret : Ty`, `body : Stmt`; `Program` holds `te`, `funs`, `main` |
| function call `f(e1, e2)` | `Expr.call "f" [e1, e2]`; arguments evaluated left-to-right; callee looked up in the function table at call time (recursion supported); parameter arity mismatch or unknown function yields `builtinError` |
| `_`, `x`, literal patterns, `Record(f1: p1, ...)`, `Shape.circle(radius: r)`, `type T named n`, `p1 \| p2` | `Pattern.wild`, `.bind`, `.litInt/.litBool/.litUnit/.litStr`, `.recordP`, `.choiceP`, `.typeP t (some "n")` / `.typeP t none`, `.orP` |
| `let x: T = e; body`, `let mutable x: T = e; body` | `Stmt.letS b e body`; `execStmt` checks the value against `b.ty` at binding time (runtime check fails → `builtinError`); mutability flag is carried in `Binder` (see gaps) |
| `x = e` | `Stmt.assign x e`; updates the first binding of `x` in the environment (`updateEnv`), missing binding → `builtinError` |
| blocks, `if`, `while`, `return`, `when`, `throw`, `try`/`catch`/`finally` | `Stmt.seq`, `.ifStmt`, `.whileStmt`, `.returnStmt`, `.whenStmt scrut arms`, `.throwStmt`, `.tryStmt body catches cleanup` |
| `when v is { 0 => a  1, 2 => b  Shape.circle(radius: r) => c  _ => d }` | `ArmList` cons list; each arm has `patterns : List Pattern`, optional `guard : Option Expr`, `body : Stmt`; arms tried top-to-bottom |
| `catch e: Error { ... }`, `catch { ... }`, `finally { ... }` | `CatchList` entries `(binderName : Option String, ty : Option Ty, body : Stmt)`; `tryStmt`'s third argument `cleanup : Option Stmt` |
| arithmetic/comparison/division | `binopVal`: `+ - * / %` and `< <=` on integers, `==`/`!=` structural equality `valEq`; division/modulo by zero is a runtime error (`builtinError`), unlike `Core.lean`'s total Nat convention |
| `Error(message: "...")`, runtime errors | `Val.verror message`; `builtinError = .verror "runtime error"` |

## Contract-style specifications and main theorems

The formalization is organized as functional specifications with
preconditions/postconditions (requires/ensures style):

* **Value typing checker** (`LangValues.lean`)
  * Precondition: a nominal `TypeEnv` (record/choice declarations).
  * Postcondition: `valHasType? te v t = true ↔ ValHasType te v t`
    (`valHasType?_iff`), where `ValHasType` is the declarative typing relation.
    Soundness `valHasType?_sound` and completeness `valHasType?_complete` are
    proved separately; `valsMatch_sound` connects `ValsMatch` with
    `ValsHaveType` (used for call arguments/lists).  Nominal lookups return
    declarations that are members of the environment (`findRecord_mem`,
    `findVariant_mem`).  `ValHasType` has no uniqueness claim: `[]` has type
    `[T]` for every `T` (noted in the file).
* **Pattern matching** (`LangFunctions.lean`, `LangRecords.lean`)
  * `matchPattern_typeP_valHasType`: `matchPattern te (.typeP t none) v = some [] ↔ ValHasType te v t`.
  * `matchPattern_typeP_named` / `_unnamed` / `_fail`: named type patterns bind the scrutinee; matching is decided by `valHasType?`.
  * `matchPattern_recordP_eq`, `matchPattern_choiceP_eq`: a record pattern only matches the same nominal record; a choice pattern only the same choice name and tag.
  * `matchFields_length_mismatch`: field-list length mismatch makes `matchFields` fail.
  * `matchPattern_orP_left` / `_right` and `matchPatterns_single`: alternatives are tried left-to-right.
* **`when` semantics** (`LangRecords.lean`)
  * `evalArms_nil`: no arms → `thrown env builtinError`.
  * `evalArms_pattern_fail`: failed pattern list falls through to the remaining arms, environment unchanged.
  * `evalArms_match_unguarded`: first matching guardless arm executes its body with bindings `bs ++ env`; later arms are not consulted.
  * `evalArms_guard_false` / `evalArms_guard_true`: a false guard falls through with the *original* environment (bindings do not leak); a true guard runs the body with bindings.
* **Evaluator laws** (`LangFunctions.lean`)
  * Determinism: `evalExpr_deterministic`, `execStmt_deterministic` (the evaluator is a total function; two computed results for the same inputs coincide).
  * Contracts (pre/post examples):
    - `evalExpr_div_zero_fault`: division by `0` faults with `builtinError`.
    - `evalExpr_div_nonzero_ok`: division by nonzero `y` yields `x / y`.
    - `evalExpr_and_short_circuit`, `evalExpr_or_short_circuit`: when the left operand decides the result, the right operand is not evaluated (the proof is by unfolding; the result holds for any right expression, including one that would fault).
    - `evalExpr_litInt`, `evalExpr_litBool`, `evalArgs_nil`, `evalExpr_zero`, `execStmt_zero`, `runCleanup_none`, `runCatches_nil`, `binopVal_add`, `binopVal_div_zero`, `binopVal_div_nonzero`.
      `execStmt_zero` / `evalExpr_zero`: zero fuel always yields `none` (fuel exhaustion is distinguishable from runtime errors, which yield `Res.fault` / `Outcome.thrown`).
* **Recursion / functions** (`LangFunctions.lean`)
  * `findFun_mem`: a looked-up function is in the table.
  * Worked example `factFun`/`factFs`: `fact(3)` evaluates to `6` by kernel computation (`execStmt factFs {} 40 [] (.returnStmt (.call "fact" [.litInt 3])) = some (.returned [] (.vint 6))`).
  * Worked example `sum2Fun`: two parameters bind in order; `sum2(4, 9)` returns `13`.
* **Exceptions** (`LangExceptions.lean`)
  * `runCleanup_done_preserves`: normal `finally` preserves the pending outcome.
  * `runCleanup_return_overrides`, `runCleanup_throw_overrides`: abrupt `return`/`throw` in `finally` overrides the pending outcome.
  * `runCleanup_fuel_exhausted`: cleanup `none` yields `none`.
  * `try_done_unfold`, `try_return_unfold`, `try_throw_unfold`: structural unfolding of `try` on normal completion, return (bypassing catches) and throw (dispatching to catches, then cleanup).
  * `try_finally_runs_on_return`, `try_finally_always_runs_on_throw`: `finally` executes on the return and throw paths; abrupt cleanup overrides.
  * `runCatches_typed_match` (`valHasType? te ex t = true` → clause body runs with `(x, ex) :: env`), `runCatches_typed_mismatch` (false → skip to rest), `runCatches_untyped_match` (untyped catch matches all), `runCatches_no_match` (all skipped → original throw propagates), `runCatches_first_match` (first matching clause shadows later ones).
  * `try_throw_catch_int`: `try { throw k } catch x: integer { return x }` returns `k` with `x ↦ k` in the result environment.
  * Worked examples: catch by type, mismatch fall-through to untyped catch, no-match rethrow, `finally` overriding return, normal `finally` preserving return, throw in `finally` overriding return, handler throwing a new error followed by `finally`.
* **Worked nominal examples** (`LangValues.lean`, `LangRecords.lean`): well-typed and ill-typed `Point` records, `Shape.circle`/`Shape.empty` choice values and patterns, `type Point named p`, alternative patterns.

## Axiom audit and trusted base

All declarations were checked with `#print axioms` in Lean 4.37.1.  The key
theorems (`valHasType?_iff`, `valHasType?_sound`, `valHasType?_complete`,
`matchPattern_typeP_valHasType`, `matchFields_length_mismatch`,
`evalArms_match_unguarded`, `evalArms_guard_false`, `evalExpr_deterministic`,
`execStmt_deterministic`, `evalExpr_div_zero_fault`,
`evalExpr_div_nonzero_ok`, `evalExpr_and_short_circuit`,
`try_finally_always_runs_on_throw`, `try_finally_runs_on_return`,
`runCatches_typed_match`, `runCatches_typed_mismatch`,
`try_throw_catch_int`) depend only on the standard Lean axioms
`[propext, Classical.choice, Quot.sound]`.  There are **no** `sorry`, `admit`,
or custom `axiom` declarations; the definitions and proofs are constructive
apart from Lean's standard library axioms.

Trusted base / assumptions:

1. **Lean 4.37.1 kernel and standard library** (no Mathlib).
2. **Surface-to-AST front end is assumed, not verified.**  Constructors are
   stored in canonical positional field order; named-argument reordering,
   named pattern fields, block desugaring into `seq`/`letS`, `for` loops,
   `break`/`continue`, `loop`, and type-parameter instantiation of generic
   `choice` declarations are not modelled or checked.
3. **Runtime type checks.**  `let x: T` and typed `catch p: T`/`type T` test
   the value with `valHasType?`; that this executable checker agrees with the
   declarative relation is proved (`valHasType?_iff`).  Static type-checking
   of expressions/statements (as in `Core.lean`/`Feasibility.lean` for the core
   fragment) is not implemented for the full surface AST; the formalization
   instead proves runtime-check soundness/equivalence and evaluation laws.
4. **Fuel-indexed semantics.**  `evalExpr`/`execStmt` take an explicit `Nat`
   fuel; `none` means fuel exhaustion, not a language error.  Fuel is
   consumed by every recursive call, so concrete programs are evaluated with
   enough fuel in the worked examples.  No completeness theorem "every
   terminating program has a sufficient fuel" is proved; the semantics is a
   total function and `try`/`finally`/catch laws hold for all fuels.
5. **Error payloads.**  `throw e` throws any value `e`; typed catches test
   `valHasType?` and untyped catches match anything.  Runtime failures
   (bad operand, division by zero, unmatched `when`, failed `let` check,
   missing binding/function, parameter arity mismatch) raise
   `builtinError = .verror "runtime error"`.
6. **Mutability is not enforced.**  `Binder.isMutable` is recorded in syntax
   and context but `assign` updates any existing binding; immutability
   rejection is listed as a gap.
7. **`finally` environment.**  `finally` executes in the environment at `try`
   entry (its normal completion is ignored and does not propagate its
   environment changes); changes made in `finally` only affect the outcome if
   `finally` returns or throws.  This matches the design note that `finally`
   always runs; environment threading through `finally` on normal exit is not
   modelled.
8. **Small-step relations** (e.g., a reduction relation for `when` guards or
   closures as first-class values) are not provided; the semantics is a
   big-step fuel evaluator.

## Gaps and remaining scope not formalized

* Static type system and type-preservation/progress theorems for the full
  surface fragment (the existing core fragment in `Core.lean`/`Feasibility.lean`
  is unchanged; `Lang*` provides value-level typing and runtime checks).
* Closures/first-class functions, function values, higher-order calls, and
  mutual recursion beyond lookup in the global function table.
* `for` loops, `loop`, `break`, `continue`, `let mutable` enforcement,
  compound field access `p.x`, type aliases/generics, modules, and the entire
  standard library (separate `Stdlib*` files are owned by other agents).
* `and`/`or` short-circuit proofs are by unfolding for literal left operands;
  a general contract for arbitrary boolean expressions is not proved.
* `finally` overrides and catch dispatch are unfolded at the level of the
  fuel evaluator; a relational big-step semantics `Exec` with the same
  theorems is not separately defined.
* Termination/completeness of the fuel evaluator with respect to a
  relational semantics, and exhaustiveness of `when` patterns.

## Build / verification commands

From `formal/` with Lean 4.37.1 on `PATH`:

```
lake build XDesign.LangValues XDesign.LangSyntax XDesign.LangFunctions XDesign.LangRecords XDesign.LangExceptions
lake env lean XDesign/LangValues.lean
lake env lean XDesign/LangSyntax.lean
lake env lean XDesign/LangFunctions.lean
lake env lean XDesign/LangRecords.lean
lake env lean XDesign/LangExceptions.lean
```

All five modules build cleanly with no errors or `sorry`.  `lakefile.toml`,
`lean-toolchain`, `Core.lean`, `TM.lean`, `Turing.lean`, `Feasibility.lean`
were not modified; `XDesign.lean` was extended to import all `Lang*` and
`Stdlib*` modules and `lake build` succeeds (41 jobs).
