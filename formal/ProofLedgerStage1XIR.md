# Proof Ledger: Stage1XIR

**File:** `formal/XDesign/Stage1XIR.lean`
**Namespace:** `XDesign.Stage1XIR`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/Stage1XIR.lean
```
**Check result:** exit 0, no errors or warnings. `grep -c '^\s*theorem ' XDesign/Stage1XIR.lean` reports 49.
**Checks:** 49 proved `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` run on a temporary copy outside the repository for all 49 theorems reports only subsets of `[propext, Classical.choice, Quot.sound]` (for example `renderFunction_example` uses `[propext]`; `renderInstrs_append` uses `[propext, Quot.sound]`; `wfFuncCheck_eq_true_iff`, `WellFormedFunc_widen`, and `wfProgramCheck_eq_true_iff` use `[propext, Classical.choice, Quot.sound]`; `kindCode_bounds`, `kindAt_replicate_unknown`, and `KindFits_comm` use no axioms). Files are UTF-8 without BOM, LF line endings, trailing newline. This closes part of the named gap in `doc/x-bootstrap-plan.md` §8 item 6 (line 545: stage1 XIR well-formedness and `--emit-c` determinism had no formal model).

## Source under proof

- `compiler/stage1/src/stage1_xir.x` (1,041 lines; header says it is a from-scratch X port of `compiler/lib/xir.ml`):
  - `Stage1XirScalarKind` (lines 59–65): `sk_unknown`, `sk_int`, `sk_float`, `sk_bool`, `sk_char`; modelled by `ScalarKind`.
  - `Stage1XirInstr` (lines 394–462, 67 constructors): the representative 16-constructor subset
    `i_label`, `i_const_int`, `i_const_bool`, `i_const_unit`, `i_move`, `i_unary`,
    `i_binary`, `i_make_list`, `i_call`, `i_get_global`, `i_set_global`, `i_jump`,
    `i_jump_if_false`, `i_jump_if_true`, `i_return`, `i_nop`; modelled by `Instr`.
  - `Stage1XirFunc` (lines 464–475) and `Stage1XirProgram` (lines 495–505): field subsets
    modelled by `Func` and `Program` (see assumptions below).
  - Rendering: `stage1_xir_slot_ref` (lines 520–522), `stage1_xir_slot_list_text` (lines
    537–549), `stage1_xir_bool_text` (lines 551–556), `stage1_xir_instr_text` (lines
    756–974), `stage1_xir_dump_function` (lines 978–994), `stage1_xir_dump_program`
    (lines 996–1041).
- `compiler/stage1/src/stage1_codegen.x` (2,685 lines):
  - `stage1_codegen_kind_code` (lines 37–46) maps scalar kinds to 0..4;
  - `stage1_codegen_kind_at` (lines 48–53) returns `unknown` for an out-of-range slot;
  - `stage1_codegen_uses_defs` (lines 808–1068) lists slots read/written per instruction;
  - `stage1_codegen_find_label_index` (lines 1079–1093) resolves a label id by scanning the
    body backwards; `stage1_codegen_instr_succs` (lines 1095–1143) treats jump targets as
    successors; `stage1_codegen_fn_meta` (lines 1345–1357) reads parameter kinds and return
    kind;
  - emission uses kind lookup and type checks in the `i_const_int` case (lines 1431–1441),
    `i_unary` case (lines 1502–1548), `i_binary` case (lines 1549–1680; integer/float
    comparisons, arithmetic, bitwise/shift, and boolean `and`/`or` branches).
- `compiler/stage1/tests/xir_selftest_body.x`: function-dump fixture (lines 490–533, expected
  text lines 512–516) and program-dump fixture (lines 537–600). `exampleFunc` and
  `renderFunction_example` reproduce the function-dump fixture for the modelled field subset.

## Model conventions and assumptions

- `ScalarKind` has constructors `unknown`, `int`, `float`, `bool`, `char`; `ScalarKind.code`
  reproduces `stage1_codegen_kind_code` (0..4). `kindAt ks i` is the recursive slot-kind
  lookup; past the end (including empty `ks`) it returns `unknown`, matching
  `stage1_codegen_kind_at`. No length invariant `slotKinds.length = nslots` is required.
- `Instr` is a representative core fragment, not all 67 XIR constructors:
  - constants: `constInt (dst : Nat) (value : Int)`, `constBool`, `constUnit`;
  - slot-to-slot `move`, unary operations over `UnaryOp` (`neg`, `pos`, `bitNot`, `not`),
    binary operations over `BinOp` (`add`, `sub`, `mul`, `div`, `mod`, `eq`, `ne`, `lt`,
    `le`, `gt`, `ge`, `bitAnd`, `bitOr`, `bitXor`, `shl`, `shr`, `boolAnd`, `boolOr`);
  - `makeList`, `call`, `getGlobal`, `setGlobal`;
  - `label`, `jump`, `jumpIfFalse`, `jumpIfTrue`, `ret (Option Nat)`, `nop`.
  The real `xir.ml`/`stage1_xir.x` carries operator strings on `i_unary`/`i_binary`; the model
  enumerates the known operators and assigns each its XIR text (`UnaryOp.text`, `BinOp.text`),
  proved injective within each operator type (`unaryOp_text_injective`,
  `binOp_text_injective`). Numeric values use Lean `Int` (unbounded), not a 64-bit machine
  integer.
- `Func` models `name`, `params`, `nslots`, `body`, `slotKinds`, `retKind`; `Program` models
  `functions`, `initSlots`, `initBody`, `mainName`. The omitted fields are listed under Gaps.
- Slot analyses: `Instr.uses` and `Instr.defs` collect the slots an instruction reads and
  writes (modelled after `stage1_codegen_uses_defs` for these constructors);
  `Instr.targets` collects branch targets; `targetsOf` is `flatMap` over a body and
  `labelsOf` collects `label` values in source order.
- `WellFormedFunc f` requires:
  1. every parameter index is `< f.nslots`;
  2. every instruction in `f.body` has all `uses` and `defs` slots `< f.nslots`
     (`Instr.SlotsInRange`);
  3. every label in `targetsOf f.body` occurs as a `label` instruction in `f.body`
     (`mem_labelsOf_iff`); targets are numeric ids resolved by existence in the body,
     uniqueness of labels is not required;
  4. every instruction in `f.body` passes `Instr.kindOK f.slotKinds f.retKind`.
- `KindFits required declared := required = unknown ∨ declared = unknown ∨ required = declared`
  (symmetric: `KindFits_comm`), so `unknown` is a wildcard on either side (a boxed slot or an
  unconstrained requirement). `Instr.kindOK` applies it as follows:
  - `constInt` requires the destination kind to fit `int`; `constBool` requires `bool`;
    `constUnit` requires the destination slot's declared kind to be exactly `unknown`;
  - `move dst src` requires `kindAt ks src` to fit `kindAt ks dst`;
  - `unary`: operand must fit `UnaryOp.argKind op`, destination must fit
    `UnaryOp.resultKind op` (`not`: bool→bool; `neg`/`pos`/`bitNot`: int→int in the model);
  - `binary`: both operands must fit `BinOp.argKind op` and the destination must fit
    `BinOp.resultKind op` (comparisons: int,int→bool; boolean `and`/`or`: bool,bool→bool;
    arithmetic/bitwise shifts/shifts: int,int→int in the model);
  - `jumpIfFalse`/`jumpIfTrue` require the condition slot to fit `bool`;
  - `ret (some s)` requires `retKind` to fit `kindAt ks s`; `ret none` is unconstrained;
  - `label`, `jump`, `makeList`, `call`, `getGlobal`, `setGlobal`, `nop` have `kindOK = true`.
- `wfFuncCheck` is a `Bool` checker using `allLt`, `containsNat`, `List.all`, and `&&`;
  `wfFuncCheck_eq_true_iff` proves it is true exactly when `WellFormedFunc` holds, so
  well-formedness is decidable (`wfFuncCheck_example` checks the selftest fixture by
  `decide`). `Instr.checkSlotsInRange_eq_true_iff`, `allLt_eq_true_iff`, and
  `containsNat_eq_true_iff` establish the component checks.
- `WellFormedProgram p` requires all functions in `p.functions` to be well-formed, every
  `initBody` instruction to have slots `< p.initSlots`, every `initBody` branch target to be
  labelled within `initBody`, and `p.mainName` to occur as a function name in `p.functions`
  (`p.mainName ∈ p.functions.map Func.name`). The `mainName`-must-exist condition and the
  program-level init checks are model conventions (see Gaps); the equivalence with
  `wfProgramCheck` is `wfProgramCheck_eq_true_iff`.
- Rendering is deterministic and total:
  - `instrText` mirrors `stage1_xir_instr_text` for the modelled instructions (label
    `L<l>:`, indented lines of two spaces, `t<slot>` references, `joinSep` comma lists, etc.);
  - `renderInstrs` appends `instrText i ++ "\n"` for each instruction;
  - `renderFunction` mirrors the header and body layout of `stage1_xir_dump_function`
    (`function <name>(slots=<n>, params=[...]):\n` + `renderInstrs`);
  - `renderFunctions` concatenates `renderFunction` over a function list;
  - `renderProgram` emits `"constant initialization:\n"` + `renderInstrs initBody` +
    `renderFunctions functions` (the dump suffix when there are no record/choice metadata).
  - `renderFunction_example` proves the concrete fixture string matches `xir_selftest_body.x`
    lines 512–516.
- Safe transformation: `widenFunc extra f` adds `extra` slots to `nslots` and appends
  `extra` `unknown` kinds to `slotKinds`. `kindAt_append_unknown` shows the kind lookup for
  every index is unchanged; `Instr.kindOK_congr_kindAt` shows kind checks are unchanged;
  `WellFormedFunc_widen` and `wfFuncCheck_widen` prove widening preserves function
  well-formedness.

## Theorem list (49)

**Scalar kinds, kind lookup, kind compatibility (9):** `kindCode_bounds`,
`kindCode_injective`, `kindAt_oob`, `kindAt_replicate_unknown`, `kindAt_append`,
`kindAt_append_unknown`, `KindFits_eq_true_iff`, `KindFits_refl`, `KindFits_comm`.

**Operators and operator kinds (4):** `unaryOp_text_injective`, `binOp_text_injective`,
`binOp_resultKind_cases`, `binOp_argKind_cases`.

**Slot/label analyses and range helpers (7):** `allLt_eq_true_iff`,
`Instr.checkSlotsInRange_eq_true_iff`, `mem_targetsOf_iff`, `mem_labelsOf_iff`,
`targetsOf_append`, `labelsOf_append`, `containsNat_eq_true_iff`.

**Rendering (12):** `joinSep_nil`, `joinSep_singleton`, `slotListText_nil`,
`instrText_binary`, `instrText_return_none`, `instrText_return_some`,
`renderInstrs_append`, `renderInstrs_length_ge`, `concatStrings_append`,
`renderFunctions_append`, `renderProgram_eq`, `renderFunction_example`.

**Function well-formedness and preservation (14):** `wfFuncCheck_eq_true_iff`,
`wf_params_lt`, `wf_uses_lt`, `wf_defs_lt`, `wf_target_label_in_body`,
`wf_jump_label_exists`, `wf_constInt_kind`, `wf_branch_cond_bool`, `wf_return_kind`,
`wf_binary_kind`, `Instr.kindOK_congr_kindAt`, `WellFormedFunc_widen`,
`wfFuncCheck_widen`, `wfFuncCheck_example`.

**Program well-formedness (3):** `wfProgramCheck_eq_true_iff`, `wfProgram_main_exists`,
`wfProgram_init_uses_lt`.

## Key laws

- **Kind lookup:** `kindAt_oob` (past-the-end lookup is `unknown`), `kindAt_append`
  (lookup in an appended kind list splits at the prefix length), `kindAt_append_unknown`
  (appending `unknown` entries leaves every lookup unchanged), and
  `kindAt_replicate_unknown`.
- **Kind compatibility:** `KindFits_eq_true_iff` characterises acceptance as
  `required = unknown ∨ declared = unknown ∨ required = declared`; `KindFits_refl` and
  `KindFits_comm` give reflexivity and symmetry; `binOp_resultKind_cases` and
  `binOp_argKind_cases` show the modelled operator kinds are only `int` or `bool`.
- **Rendering determinism and append laws:** `renderInstrs_append` and
  `concatStrings_append` compose renderings of concatenated instruction/function lists;
  `renderFunctions_append` is the function-list version; `renderInstrs_length_ge` gives the
  lower bound `xs.length ≤ (renderInstrs xs).length` (one newline per instruction);
  `joinSep_nil`/`joinSep_singleton`/`slotListText_nil` and the `instrText_*` equations record
  concrete text decomposition; `renderProgram_eq` expands the program dump.
- **Concrete fixture:** `renderFunction_example` computes the `main` function dump
  `"function main(slots=5, params=[t0, t2]):\nL0:\n  t1 = int 5\n  return t1\n"` by `decide`;
  `wfFuncCheck_example` shows that exact function is accepted by the checker.
- **Label resolution:** `mem_targetsOf_iff` and `mem_labelsOf_iff` connect membership in the
  body-level label/target lists to source instruction memberships; `wf_target_label_in_body`
  turns a target occurrence in any body instruction into a `label` instruction in the body;
  `wf_jump_label_exists` specialises this to `jump`. `targetsOf_append` and
  `labelsOf_append` are list-append laws.
- **Slot-range soundness:** for a well-formed function, `wf_params_lt`, `wf_uses_lt`, and
  `wf_defs_lt` yield `s < f.nslots` for every parameter, used slot, and defined slot;
  `wfProgram_init_uses_lt` gives the analogous init-body bound.
- **Kind-consistency soundness:** `wf_constInt_kind`, `wf_branch_cond_bool`,
  `wf_return_kind`, and `wf_binary_kind` expose the local type guarantees that
  `WellFormedFunc` carries for constants, conditional branches, returns, and binary
  operations.
- **Decidability:** `wfFuncCheck_eq_true_iff` and `wfProgramCheck_eq_true_iff` are exact
  soundness/completeness equivalences between the executable `Bool` checkers and the
  `Prop` specifications, with component lemmas `allLt_eq_true_iff`,
  `Instr.checkSlotsInRange_eq_true_iff`, and `containsNat_eq_true_iff`.
- **Safe widening:** `WellFormedFunc_widen` (and checker form `wfFuncCheck_widen`) show
  that adding fresh untyped slots with `nslots` and `slotKinds` extended by `unknown`
  preserves all well-formedness clauses; `Instr.kindOK_congr_kindAt` is the per-instruction
  kind-check congruence used in the proof.
- **Program consequence:** `wfProgram_main_exists` extracts the main function as a
  well-formed-program witness.

## Gaps / simplifications (honest)

- **Instruction surface is a fragment.** Only 16 of the 67 `Stage1XirInstr` constructors are
  modelled. Not modelled: `i_const_float_bits`, `i_const_char`, `i_const_string`,
  `i_const_none`, `i_make_range`, `i_is_type`/`i_as_type`, `i_to_string_value`/
  `i_concat_string`, `i_make_map`/`i_make_tuple`, all index/typed-index/string index and
  builder operations, `i_slice_get`, field/member/typed-field get/set, record/choice
  construction and tests, tuple get, closure call/creation, boxes, channels, builtins,
  inline asm, method calls, iterators, throw/set_throw/clear_throw/get_thrown/
  jump_if_throw/rethrow/fail. Float/char/string/none constants and their type-kind rules
  are therefore absent; float arithmetic and float comparison branches of `i_binary`
  (codegen lines 1570–1574, 1503–1518) and the `in` operator (line 1652) are absent.
  `UnaryOp`/`BinOp` model only the listed text spellings; the codegen's generic string-op
  paths (`x_add`, `x_unary` fallbacks, unknown-op failure) are not modelled.
- **Record/choice metadata and program fields are omitted.** `Program` models only
  `functions`, `initSlots`, `initBody`, `mainName`; `Stage1XirProgram` fields `globals`,
  `global_kinds`, `records`, `choices`, `global_asm` are not modelled, and `Func` omits
  `xpos`, `xcapture_count`, `xparam_names`, `xnaked`. Consequently `renderProgram` does not
  emit record/choice metadata lines from `stage1_xir_dump_program` (lines 999–1027), and
  `getGlobal`/`setGlobal` names are rendered but not checked against a global environment
  or `global_kinds`.
- **Rendering details not byte-identical to OCaml/stage1.** The string escaping rules of
  `stage1_xir_append_escaped_byte` / `stage1_xir_string_literal_limited` (`%S` escapes,
  40-byte truncation plus `...`, raw-byte preservation) are not modelled because string
  constants are absent; float bits `%Lx` and integer `%Ld` width/negative-hex formatting are
  not modelled; `char` constants are absent; `typetest`/slice text helpers are absent;
  `renderProgram` covers only the record/choice-free dump suffix. `toString` for Lean
  `Int`/`Nat` is taken as decimal rendering; no theorem connects it to OCaml's `%Ld`
  printer.
- **C code generation and execution are not modelled.** Nothing here models
  `stage1_codegen_emit_program` (scalar storage `ti`/`tf`/`tb`/`tc`, boxed `XVal`, GC
  roots/dead-slot clearing, typed field caches, builtins, runtime C). Thus `--emit-c`
  determinism and codegen correctness remain open; the model also does not define an
  operational semantics for instructions, so `WellFormedFunc` does not prove runtime safety
  or that lowering (`stage1_lower`) always emits well-formed XIR.
- **Cross-instruction/cross-function checks are absent.** There is no def-use or dataflow
  check that a slot is defined before use, no check that `call` names a function with the
  right arity/parameter kinds/return kind (`stage1_codegen_fn_meta`), no global name/kind
  binding, no capture/closure consistency, no record/choice metadata consistency, no label
  uniqueness/dominance/reachability, and no exception-path reasoning. `initBody` has no
  scalar-kind consistency check (there is no init slot-kind array in the model).
- **Program `main_name` convention.** Requiring `mainName` to be a function name is a
  model-level convention used for the program check theorem; it is not proved to be an
  invariant of `stage1_xir_dump_program` or the stage1 driver.
- **Transformation coverage.** Only widening by fresh `unknown` slots is proved
  well-formedness-preserving. Slot renumbering/renaming, kind refinement, dead-code
  elimination, instruction insertion (e.g. adding labels/nops), and label remapping are not
  modelled or proved.
- **Arithmetic/value details.** Slot indices are `Nat` (no negative values); `Int` constants
  are unbounded (no 64-bit overflow/wraparound), ops are not given semantics, lists/maps
  content is abstract operand lists, and string names are opaque `String` values.
