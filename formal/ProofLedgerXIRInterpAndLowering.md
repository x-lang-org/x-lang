# Proof Ledger: XIRInterpAndLowering

**File:** `formal/XDesign/XIRInterpAndLowering.lean`
**Namespace:** `XDesign.XIRI`
**Imports:** `XDesign.FTLCPipelineSoundness` (itself core `Init` only)
**Toolchain:** Lean 4.37.1
**Check command:** `cd formal && PATH="$HOME/.elan/bin:$PATH" lake build` (307 jobs, exit 0)
**Scale:** 24 `theorem` declarations; all 24 checked with `#print axioms` (only subsets of `[propext, Classical.choice, Quot.sound]`; no `sorryAx`, no user axioms).

## XIR operational semantics and pure interpreter alignment

- XIR fragment is the FTLC block CFG (`Program`/`Block`/`Instr`/`Term`/`Expr` inherited from `XDesign.FTLC`), with deterministic fuel evaluator `xirRunFuel` / `xirRun`.
- Inductive big-step operational semantics `XirExec p fuel b env trace r` has cases `result`, `stop`, `noFuel`, `missingBlock`, `goto`; `XirProgramExec` adds `noEntry`.
- `xirExec_iff_runFuel`: `XirExec` matches `runFuel` for every fuel/block/env/trace/result; `xirExec_run_iff`: `XirProgramExec ↔ xirRun`; `xirRun_interpreter_alignment`: pure interpreter result aligns with relational semantics; `xirRun_deterministic`.

## Debug / Release observational equivalence

- `debugXir p = p`, `releaseXir p = optPipeline p` (the six-pass FTLC pipeline).
- `debug_release_equiv`: for `WellFormed p`, `xirRun (releaseXir p) fuel env = xirRun (debugXir p) fuel env`.
- `debug_release_observational_equiv`: same equality for any observation `r`.

## AOT and JIT lowering

- Generic target IR: `TExpr Op`, `TInstr Op`, `TTerm Op`, `TBlock Op`, `TProgram Op`, with executable semantics `tExecInstrs`, `tTermOutcome`, `tRunFuel`, `tRun`; lowering `lowerTProgram`, lookup/outcome proofs `tFindBlock?_lower`, `tNextAfter?_lower`, `tExecInstrs_lower`, `tTermOutcome_lower`, `tRunFuel_lower`, `tRun_lower`.
- **LLVM**: `LlvmOp`, `llvmBinEval`, `llvmUnEval`, `lowerLlvmExpr`, `xirToLlvm`, `llvmRun`; `lowerLlvmExpr_sound`, `llvm_aot_semantic_consistency`.
- **x86-64**: `X64Op`, `x64BinEval`, `x64UnEval`, `lowerX64Expr`, `xirToX64`, `x86Run`; `lowerX64Expr_sound`, `x86_aot_semantic_consistency`.
- **JIT**: `JitCode`, `jitCompile`, `jitExec`; `jit_compile_xir_equiv`, `jit_vs_aot_x64_equiv` (`jitExec (jitCompile p) = x86Run (xirToX64 p)` definitionally).
- **Bootstrap fixed point**: `BootstrapRuntime {apply}`, `BootstrapSystem {rt, C0, s0}`, `stage1 = C0 s0`, `stage2 = apply (stage1) s0`; under `hC0` (compiling any compiler preserves its apply behavior) and `hs0` (`s0` implements `C0`), `bootstrap_stage1_implements_C0`, `bootstrap_fixed_point : stage2 = stage1`, `bootstrap_stage1_observational_correct`, `bootstrap_stage2_observational_correct`, `bootstrap_fixed_point_observational_eq` under default observation `xirRun p 1024 []`.

## Honest gaps (Round 3 alignment)

- XIR semantics is over the rich FTLC `Program` fragment (Expr, slots, blocks), not the full flat 67-constructor `stage1_xir.x`; calls, globals/records/strings, exceptions, memory, FFI and I/O effects are not in this fragment.
- The operational relation is a fuel-indexed big-step relation (no small-step stepping relation or step-indexed divergence model beyond `noFuel`; `missingBlock`/`noFuel` produce `none`).
- LLVM and x86-64 targets are abstract macro IRs with `TExpr`/`TProgram`; there is no LLVM typing/ABI, instruction selection, register allocation, relocation, ELF/PE/COFF emission, or bit-level x86-64 encoding. JIT is an abstract code-cache-free invocation of the x86 target semantics, not executable memory management.
- Stage0/Stage1/Stage2 correctness is an abstract extensional model: `apply` is an uninterpreted runtime relation, premises `hC0`/`hs0` are assumed rather than derived from a verified compiler implementation; fixed point is exact program equality under those premises, not a byte-for-byte hash theorem about actual binaries.
