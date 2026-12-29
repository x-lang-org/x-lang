# Proof Ledger: CodegenRuntimeSoundness

**File:** `formal/XDesign/CodegenRuntimeSoundness.lean`
**Namespace:** `XDesign.CodegenRuntime`
**Toolchain:** Lean 4.37.1 / Lake 5.0.0, core `Init` only
**Check command:** `cd formal && PATH="$HOME/.elan/bin:$PATH" lake build` (313 jobs, exit 0)
**Scale:** 76 `theorem` declarations; all 76 audited with separate `#print axioms` import of this module — only subsets of `[propext, Classical.choice, Quot.sound]`, no `sorryAx`, no custom axioms.

## 1. Compact `int_mode` XMap ↔ generic XVal map

- `ilookupEntry`/`iputEntry` int64 entry table; `glookup`/`gput` generic `GVal` table; `toGeneric`, `fromGeneric?`.
- Migration equivalence: `glookup_toGeneric`, `gput_toGeneric`, `gkeys_toGeneric`, `gvals_toGeneric`, `fromGeneric?_toGeneric`.
- 1-slot probe cache (`ICache`, `IMap`): `ICacheInv`, `iFind_eq_lookup`, `iFind_iPut_same`, `iFind_iPut_other_of_inv`, `iPut_cache_inv`, `iClear/iRehash/iConvert_cache_invalid`, `iFind_iClear`, `iFind_iRehash`, `iFind_iConvert`, `iClear_lookup_empty`, `iRehash_lookup_eq`, `iConvert_lookup_eq`, `iFind_migrate_generic`.

## 2. T1–T6 universal optimizations and runtime invariants

- **T1 structural mutation call-graph & typed-list cache**: `COp`/`Funcs`, `directB`/`callEval`/`callsB`/`stepFlag`, `CallReach`, `callsB_false_spec`, `directB_cons_other`, `fixed_analysis_sound` (conditional on codegen fixed-point equation `hfix`), `fixed_analysis_calls_no_mutate`, `evalOps_no_mutate`, `CacheOk`, `typed_list_length_cache_hit`, `cache_after_mutation_invalidated`, `typed_list_cache_loop_safe`.
- **T2 string constant cache**: `strLookup`, `StrCache`, `StrCacheOk`, `str_cache_hit_len`, `str_cache_read_sound`, `str_cache_reset_invalid`, `str_cache_set_sound`.
- **T3 string-builder cache**: `Builder` clear/append/toString length & data laws, `BuilderCacheOk`, `builder_cache_update_same`, `builder_cache_survives_clear`.
- **T4 immutable scalar constant globals**: `Globals`/`gsetG`/`runWrites`, `glookupG_set_other`, `glookupG_runWrites_keeps`, `glookupG_runWrites_once`, `isConstGlobal`, `const_global_read_stable`, `const_global_unchanged_by_functions`.
- **T5 dead boxed-slot clearing**: `BState`/`BInstr`/`bExec`, `AgreeB`, `bExec_agree`, `dead_clear_trace_safe` (also live-env agreement lemma in code).
- **T6 typed field cache**: `objLookup`, `FieldCache`, `FieldCacheOk`, `typed_field_get_cache_sound`, `typedFieldSetFull`/`listSetVal`, `typed_field_cache_after_def`.

## 3. `may_throw`, zero-field Choice, emit-c

- `may_throw`: `MInstr`/`originB`/`originListB`, `omitChecks`, `runM`, `originListB_cons_false`, `runM_no_origin_state`, `runM_omit_checks_eq`, `may_throw_no_origin_omit_equivalent`.
- Zero-field Choice singletons: `ChoiceStore`, `choiceTableLookup`, `choiceObjLookup`, `choiceNewZero`, `choice_new_zero_idempotent`, `choice_new_zero_fields`, `choiceFieldSet`, `choice_zero_field_immutable`.
- Stage0/Stage1 emit-c: `emitCStage0`/`emitCStage1` over `Stage1XIR.Program`, `emit_c_stage0_stage1_equiv`, determinism lemmas, `emit_bootstrap_deterministic`, `fixedpoint_emit_propagation`, `bootstrap_emit_fixedpoint`, `emit_c_bootstrap_fixedpoint`.

## Honest gaps

- XMap is an ordered occupied-slot table model (association list over slot indices); actual hash mixing (`x_mix64`), capacity doubling, wrap-around probing and memory layout are abstracted, and cache is a key/value 1-slot record rather than raw array slot index.
- Call-graph proof is conditional on a fixed-point equation `hfix` for the codegen mutator table; termination of the real while loop is not separately proved in Lean. T1 has a minimal heap state (len/checksum), not full GC object layout.
- T2/T3/T6 model metadata/pointer integrity, not actual C pointer aliasing or byte allocation; T5 only models boxed-slot trace/live-env observations, not GC root registration.
- `may_throw` uses a finite abstract instruction set and treats concurrency builtin kinds as `.taskBuiltin/.threadBuiltin`; real C runtime exit codes/exceptions are not modelled.
- Choice singleton uses a table keyed by `(type_id, variant)` and explicit `choiceFieldSet [] = none`; raw hash table capacity/full-table behavior is abstracted.
- Emit-c parity uses `Stage1XIR.renderProgram` as canonical renderer for both stage functions; full C runtime embedding/byte-for-byte OCaml codegen is outside the abstraction.
