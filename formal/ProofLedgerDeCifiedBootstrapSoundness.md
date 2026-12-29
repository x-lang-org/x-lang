# Proof Ledger: DeCifiedBootstrapSoundness

**File:** `formal/XDesign/DeCifiedBootstrapSoundness.lean`
**Namespace:** `XDesign.DeC`
**Toolchain:** Lean 4.37.1 / Lake 5.0.0, core `Init` only
**Check command:** `cd formal && PATH="$HOME/.elan/bin:$PATH" lake build` (315 jobs, exit 0)
**Scale:** 75 `theorem` declarations; all 75 audited with a separate `#print axioms` import of this module — only subsets of `[propext, Classical.choice, Quot.sound]` (19 zero-axiom), no `sorryAx`, no custom axioms.

## 1. No-C direct lowering

- `TargetKind` (`xir` / `llvmIR` / `nativeX64` / `jitX64`) and `LowerMode` (`debug` / `release`), `targetUsesC = false`, `pipelineSteps` with no `C23`/`c23` string (`pipeline_steps_no_c`, `target_uses_c_false`).
- `TargetProgram` / `runTarget` / `lowerDirect` directly lower XIR to LLVM IR or native x86-64 (or JIT image) without any C intermediate stage; release uses the XIR optimizer fixed point.
- Soundness: `lowerDirect_xir_sound`, `lowerDirect_llvm_sound`, `lowerDirect_native_sound`, `lowerDirect_jit_sound`, `no_c_direct_lowering_sound`, `no_c_direct_lowering_zero_c`.

## 2. Machine-code JIT executable page and trampoline

- Byte/word-level encoder/decoder for the x86-64 scalar target IR: `encOp`/`decOp`, `encInt`/`decInt`, `encExpr`/`decExpr`, `encInstr`/`decInstr`, `encTerm`/`decTerm`, `encInstrs`/`decInstrs`, `encBlock`/`decBlock`, `encBlocks`/`decBlocks`, `encodeProgram`/`decodeProgram`.
- Fuel-indexed decoder correctness with length bounds: `decExpr_enc`, `decInstr_enc`, `decTerm_enc`, `decInstrs_enc`, `decBlock_enc`, `decBlocks_enc`, `decodeProgram_enc_rem`, `decodeProgram_encode` (decoder ignores trailing trampoline bytes).
- Executable page and 1-slot callback trampoline: `JitImage`, `compileJitImage`, `ExecPage`, `allocateExecPage`, `listSetNat`/`listGetNat`, `patchTrampoline`, `patched_trampoline_word`, `loadJitPage`, `protectExecPage`, `jit_page_protected`, `jit_trampoline_slot_value`, `runMachineBytes`, `runExecPage`.
- Equivalence: `jit_machine_bytes_equiv_aot` (JIT bytes page = x86-64 AOT = XIR), `jit_machine_bytes_equiv_llvm_aot`, `jit_page_code_nonempty`.

## 3. Pure-X runtime, stack maps, barriers, four GCs

- Stack-map ABI: `StackMap`, `slotOffset` (`-8*(slot+1)`), `slot_offset_negative`, `slot_offset_injective`, `stackMapRoots`, `stackMapOffsets`, `stackMapOffsets_negative`, `frameRawBytes`/`frameAlignedBytes` with `frame_aligned_multiple_16`, `frame_aligned_ge_raw`.
- Four GC kinds and default: `DeCGcKind`, `deCDefaultGc = .lxr`, `deCGcNames` length 4/complete, `deC_default_gc_is_lxr`, `gcKindName_injective`, `runtime_default_gc_alignment` (aligns `stage1_xrt_gc` default `gck_lxr`), `deC_gc_name_table`.
- Memory safety under stack-map roots: `GcSafeResult`, `reachable_lookup_ne_none`, `reachable_lookup_exists`, `lxr_stackmap_gc_safe`, `zgc_stackmap_gc_safe`, `greenTea_stackmap_gc_safe`, `datas_stackmap_gc_safe`.
- Barriers: `GcBarrier` (`lxrRcIncrement`, `zgcReadBarrier`, `greenTeaWriteBarrier`, `datasCardBarrier`), `lxr_barrier_reachable_equiv`, `zgc_barrier_reachable_equiv`, `greenTea_barrier_reachable_equiv`, `datas_barrier_reachable_equiv`, `gc_barrier_preserves_reachable`, `gc_barrier_safe_under_stackmap`.
- GC-policy switching output invariance: `ReachLookupPreserved`, `rootOutput`, `lxr_reach_lookup_preserved`, `zgc_reach_lookup_preserved`, `datas_reach_lookup_preserved`, `greenTea_reach_lookup_preserved`, `gc_policy_switch_output_invariant`, `four_gc_policy_switch_invariant`.

## 4. Zero-external-tool routing and no-C bootstrap fixed point

- Pure-X tool routing (28 commands: native/emit-llvm/jit/xir/interp, ar/nm/objdump/strip, Go mod/work/clean, Zig init/targets/env/zen/version, Cargo new/init/clean/tree/metadata/pkg/version): `PureToolCmd`, `pureToolList`, `routePure`, `usesExternalTool = false`, `routeWithPath`; `pure_tool_list_length`, `pure_tool_list_complete`, `pure_tool_route_total`, `pure_tool_no_external`, `pure_tool_empty_path_complete`, `pure_tool_empty_path_independent`, `pure_toolchain_core_closed_loop`.
- No-C Stage0→Stage1→Stage2 fixed point: `NoCBootstrapSystem`, `noCStage1`, `noCStage2`, `noCStagePaths` (8 debug/release × XIR/LLVM/native/JIT paths), `noC_stage_paths_zero_c`, `noCObserve`, `noC_observe_sound`, `noC_bootstrap_fixed_point`, `noC_bootstrap_fixedpoint_observations`, `noC_bootstrap_all_targets_equal`, `noC_bootstrap_zero_c_paths`, `noC_bootstrap_fixed_point_contract`.

## Honest gaps

- Machine-code encoding is a deterministic word/byte encoding of the scalar x86-64 target IR (`TExpr`/`TInstr`/`TTerm`/`TBlock`/`TProgram`), not a verified full x86-64 instruction encoder/assembler; ELF/PE headers, register allocation, relocation, memory protection syscalls and callback ABI register conventions are abstracted by the executable-page/trampoline model.
- The JIT subset covers the XIRI scalar target IR; calls/closures/records/strings/GC barriers in the full stage1_xir 67-opcode set are outside the byte encoder.
- Stack maps model slot offsets and frame alignment; actual stack scanning, conservative pointer validation and safepoint liveness are not re-proved here (existing `ToolchainDiag`/`GCFourAlgorithms` contracts cover GC state-machine safety).
- GC policy invariance is proved for root-observable output when all four collectors preserve reachable-object lookups; LXR is modelled through its isolated-region collection theorem, ZGC/GreenTea/DATAS through their existing safe sweep theorems.
- Pure-tool routing lists the zero-external-tool core commands and proves empty-PATH independence by construction; host-forwarding commands (C compiler, Go build/run, Zig build, Rust host tools) remain external by design and are not claimed pure.
- No-C bootstrap fixed point reuses the abstract `XIRI.BootstrapSystem` extensional fixed point; actual stage0/stage1/stage2 binary byte equality and compiler implementation extraction remain outside this model.
