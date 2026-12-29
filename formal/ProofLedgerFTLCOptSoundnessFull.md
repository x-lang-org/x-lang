# Proof Ledger: FTLCOptSoundnessFull

**File:** `formal/XDesign/FTLCOptSoundnessFull.lean`
**Namespace:** `XDesign.FTLCFull`
**Toolchain:** Lean 4.37.1 / Lake 5.0.0, core `Init` only
**Check command:** `cd formal && PATH="$HOME/.elan/bin:$PATH" lake build` (313 jobs, exit 0)
**Scale:** 168 `theorem` declarations; all 168 audited with separate `#print axioms` import of this module — only subsets of `[propext, Classical.choice, Quot.sound]`, no `sorryAx`, no custom axioms.

## 1. Nine real optimization passes (1:1 alignment)

Model: `RInstr` with `const`/`move`/`unary`/`binary`/`length` (heap-length read)/`store`/`call`/`emit`/`nop`; `State` carries env/mem/trace; `RProgram` is a block CFG with fuel-indexed observation semantics returning `(trace, result)`.

1. `nop_elim` — filter `nop`, block-map simulation (`execR_filter_nop`, `nopElim_sound`).
2. `fallthrough_jump` — turn jump-to-next-label into fallthrough (`fallthroughBlocks_eq_map`, `fallthroughJump_sound`).
3. `unreachable_elim` — classical CFG reachability from entry + nodup filter (`RReachable`, `rRunFuel_unreachableElim`, `unreachableElim_sound`).
4. `local_const_fold` — block-local constant environment, forward folding for constants/moves/unary/binary (`constLookup`, `CInv`, `constFoldList_sound`, `localConstFold_sound`).
5. `simplify_branches` — constant boolean tracking through block and terminator branch folding (`trackConstList_sound`, `outcome_simplifyBranchTerm`, `simplifyBranches_sound`).
6. `dead_pure` — backward liveness DCE (`dceScan`, `step_agree_live`, `pure_drop_agree`, `dceScan_sound`, program-level conservative cross-block live set `allReads`; `deadPure_sound`).
7. `copy_prop` — block-local alias map with resolve/kill and definition invalidation (`aResolve`, `AInv`, `cpStep_sound`, `copyProp_sound`).
8. `cse` — block-local value table with key operands/dst killing and missing-dst safety (`CKey`, `CseInv`, `cseStep_sound`, `cse_sound`).
9. `licm` — loop-invariant hoisting with preconditions `LoopPureBody` + `LoopNoHeapWrite` (no heap-write/observable side effects in loop), operand-invariant/unique-def/prefix-not-read conditions (`HoistOk`, `licmScanBody`/findEligible, `hoist_body_eq`, `hoist_fixed_after_body`, `runLoop_hoist_eq`, `licmOne_sound`, `licmIter_sound`, 4 bounded rounds `licmPass_sound`).

`optPipelineLocal8_sound` composes the eight block passes; `licmPass_sound` proves LICM for structured loops. `ninePasses` coverage is split across these two semantics because LICM needs the loop entry/exit structure.

## 2. `where` generic constraint solver and type substitution

Mirrors `compiler/lib/lower.ml::check_where_constraints` and `interface_check.ml`:
- `Ty`, `typeMentionsVarB`, `substituteTypeVars`/`assocTy`, `substituteTypeVars_param`/unbound/basic/infer/array/channel laws.
- `satisfiesWhereBoundB`: basic equality, marker-interface `*Impl` naming convention + ordered marker basic types, type-variable/unknown conservative acceptance.
- `constraintAccepted`/`solveWhere`: first parameter whose declared type is `named T []` supplies concrete argument; abstract variables skip checking.
- Soundness theorems: `constraintAccepted_false_iff`, `solveWhere_accept_sound`, `solveWhere_reject_complete`, `WhereAllOk`, plus `satisfiesWhereBound_basic_iff`.
- Seven call-site families (`CallSiteKind`: function direct, record constructor, choice variant direct, choice variant module-qualified, module function, module record, record method): `callSiteKinds_length = 7`, `callSiteKinds_complete`, `callSiteCheck_eq_solveWhere`, `sevenCallSites_sound`.

## Honest gaps

- Values are unbounded `Int`; fixed-width int64 overflow/shift guards are abstracted as non-trapping `Int` operators (unsafe division is not modelled).
- Float constant folding/fenv guard and string literal continuation/4096-byte rules from `stage1_opt.x` are not represented; CSE/LICM operator whitelist is all our pure ops.
- LICM is conservative (`LoopPureBody` excludes `emit`/`store`/`call` and requires loop invariance/unique definition), while the real pass also tracks emits/stores in the loop when hoisting nontrapping env ops.
- LICM is modelled on a structured `LoopProgram` (pre/body/cond) with 4 bounded rounds, not on the full CFG loop finder with preheader/live-in block machinery.
- String/other type arguments in the `where` solver are modelled generically; interface method-arity/field-shape checks outside constraints are not included here.
- `where` solver `findArg?` returns the first matching declared parameter; duplicate-name/positional default details simplify to the model's slot list.
