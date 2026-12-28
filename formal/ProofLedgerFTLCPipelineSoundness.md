# Proof Ledger: FTLCPipelineSoundness

**File:** `formal/XDesign/FTLCPipelineSoundness.lean`
**Namespace:** `XDesign.FTLC`
**Toolchain:** Lean 4.37.1 (core `Init` only; imports only `XDesign.FTLCPipelineSoundness` as `import XDesign` dependency in the new XIR module)
**Check command:** `cd formal && PATH="$HOME/.elan/bin:$PATH" lake build` (307 jobs, exit 0)
**Scale:** 91 `theorem` declarations; all 91 checked with `#print axioms` (only subsets of `[propext, Classical.choice, Quot.sound]`; no `sorryAx`, no user axioms).

## Model

- Values are unbounded `Int`; environments are association lists `Env := List (Nat × Int)` with shadowing `set`/`lookup`.
- Expressions `Expr`: `const`, `var`, `add`, `sub`, `mul`, `eq`, `lt`, `not`, `and`, `or`; `Expr.simplify` performs local constant folding; `Expr.uses` over-approximates reads.
- Blocks `Block {label, instrs, term}` with `Instr := nop | assign dst rhs | emit arg` and `Term := jump | branch | ret | fallthrough | halt`. Programs are block lists plus `entry`.
- `WellFormed p` bundles unique labels, an entry block present in the block list, and all static branch/fallthrough targets resolved.
- Deterministic fuel-indexed operational semantics `execInstrs` / `Term.outcome` / `runFuel` / `run`; `TermOutcome` is `ret v | goto l | stop`.
- Multi-level lowering chain: `HirProgram` (represented by `Program`) → `hirToMir` (normalizes `fallthrough` to explicit jump/halt) → `mirToSsa` (deterministic unique definition-site tagging of instructions, with `defCount`) → `ssaToLir` (drops definition tags into explicit `LirProgram`) → `lirToXir` (tagged numeric XIR instruction encoding, `XirProgram`). Each lowering has a semantic-preservation theorem against the shared XIR semantics.

## Six optimization passes (all proved semantics-preserving)

1. `nopElim` / `nopElim_sound` — filters `nop` instructions (`execInstrs_filter_nop`).
2. `localConstFold` / `localConstFold_sound` — maps `Expr.simplify` and `simplifyTerm` (`eval_simplify`, `outcome_simplifyTerm`, `execInstrs_map_simplify`).
3. `simplifyBranches` / `simplifyBranches_sound` — folds constant branch conditions and equal branch targets (`outcome_simplifyBranchTerm`).
4. `fallthroughJump` / `fallthroughJump_sound` — converts a jump to the immediately following block into `fallthrough` under unique labels (`fallthroughBlocks_eq_map`, `nextLabelAfter_fallthroughJump`); `WellFormed` not needed for this pass beyond `LabelsUnique`.
5. `unreachableElim` / `unreachableElim_sound` — classical static graph reachability from `entry` followed by block filtering (`Reachable`, `findBlock?_filter_of_nodup`, `nextAfter?_filter_some/none`); proves unreachable blocks never affect reachable execution.
6. `deadPure` / `deadPure_sound` — globally conservative pure-assignment elimination for destinations absent from `Program.reads` (`AgreeOn`, `execInstrs_dead`, `runFuel_deadPure_agree`).

Composition: `optPipeline` runs `unreachableElim` → `deadPure` → `nopElim` → `localConstFold` → `simplifyBranches` → `fallthroughJump`; `optPipeline_sound` proves preservation for every `WellFormed p`. Determinism: `run_unique`, `optPipeline_deterministic`, plus per-level `*_deterministic` wrappers. `hirToXir_sound` composes all level lowerings; `debug_release_xir_equiv` connects the optimized pipeline to the same XIR execution semantics.

## Key proofs and facts

- `eval_simplify`, `eval_congr`, `execInstrs_filter_nop`, `execInstrs_map_simplify`.
- `findBlock?_map_of_label`, `nextLabelAfter_map_of_label`, `runFuel_map_g` (generic block-map simulation used by map-shaped passes and HIR→MIR).
- `LabelsUnique_*` preservation for all six passes and `LabelsUnique_unreachableElim`.
- `hirToMir_sound`, `mirToSsa_sound`, `ssaToLir_sound`, `lirToXir_sound`, `hirToXir_sound`.
- SSA tagging: `tagInstrs_toMir`, `tagBlocks_toMir`, `ssaToMir_mirToSsa`, `tagInstrs_next`, `tagInstrs_ids_bounds`, `tagInstrs_ids_nodup`.

## Honest gaps (Round 3 alignment)

- SSA is modelled as deterministic definition-site tagging (`SsaInstr {mir, defId}`), not full SSA construction with dominators, phis or block parameters; global uniqueness of definition IDs across blocks is not separately proved (per-instruction block proof only).
- LIR is a structurally renamed/detagged instruction representation, not register-allocated three-address code; real expression flattening/register allocation is not proved here.
- XIR is a tagged instruction encoding (`XirInstr.mk tag dst expr`) over the rich expression core, not the complete 67-constructor `stage1_xir.x`; the 1:1 compiler codegen alignment is deferred.
- Conditions/values are unbounded `Int`; no fixed-width overflow, calls, heap, exceptions, or I/O effects (only `emit` trace).
- The passes operate on the rich block IR; mapping each pass to its exact real HIR/MIR/SSA/LIR/XIR occurrence and verifying the actual implementations in `stage1` remain Round 3 work.
