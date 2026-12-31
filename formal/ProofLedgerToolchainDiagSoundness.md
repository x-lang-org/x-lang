# Proof Ledger: ToolchainDiagSoundness

**File:** `formal/XDesign/ToolchainDiagSoundness.lean`
**Namespace:** `XDesign.ToolchainDiag`
**Toolchain:** Lean 4.37.1 / Lake 5.0.0, core `Init` only
**Check command:** `cd formal && PATH="$HOME/.elan/bin:$PATH" lake build` (313 jobs, exit 0)
**Scale:** 70 `theorem` declarations; all 70 audited with separate `#print axioms` import of this module — only subsets of `[propext, Classical.choice, Quot.sound]`, no `sorryAx`, no custom axioms.

## 1. Xdiag 189-rule classifier and JSON

- Actual 189 registered codes/categories transcribed from `stage1_driver.x` arrays: `xdiagRuleCount = 189`, `xdiag_codes_length`, `xdiag_cats_length`; valid category predicate listed.
- Fallback completeness over `DiagPhase` (parse/lex/load/import/interface/lower/vet/io/cli/build/internal/other): `fallbackPhase`, `fallback_complete`, `fallback_lex_is_parse`, `fallback_pipeline_internal`.
- Deterministic first-match classifier: `XRule`, `firstMatch`, `firstMatch_mem`, `firstMatch_sound`, `firstMatch_none_of_no_match`, `classify0`, `firstMatchIdx`, `firstMatchIdx_snd`, `classify1`, `classify_stage0_stage1_equiv`.
- 8-key diagnostic JSON: `JsonDiag` (file/line/column/severity/message/code/category/help), `jsonEscapeChar`, `escape0`/`escape1` with `foldl_append_join`, `escape_stage0_stage1_equiv`, `diagKeys0`/`diagKeys1`, `diagKeys_stage0_stage1_equiv`, `diag_keys_length_eight`, `diag_keys_order`, `renderPairs`, `renderDiagStage0`/`renderDiagStage1`, `json_render_stage0_stage1_equiv`, `json_render_deterministic`.

## 2. Strip relocation remap and toolchain routing

- Generic remap core: `Sym`/`Reloc`, `remapIndexAux` over `step` (COFF `1+aux`, ELF `1`), `remapIndexAux_mem_some`, `_ge`, `_inj`, `_some_mem`, `remapRelocWith`/`remapRelocsWith`.
- Reference preservation/dropped-ref absence: `remapReloc_some_spec`, `remapReloc_none_iff`, `remapRelocs_mem`, `coff_strip_reloc_reference_preserved`, `elf_strip_reloc_reference_preserved`, `coff/elf_strip_dropped_reloc_absent`, `coff/elf_strip_remap_injective`.
- Toolchain routing enumerations from real dispatch tables: C (`cc/ar/nm/objdump/strip`, 5), Go (`build/run/test/.../mod/work/clean/help`, 16), Zig (21 commands), Rust (cargo subcommands + rustc/rustfmt/clippy/rustdoc, 21); completeness/length/route-total proofs and `four_toolchains_route_complete`.

## 3. XIR 67 opcodes, `stage1_xrt_gc`, GC edge mirror

- 67-constructor `XirOp` exactly mirrors `stage1_xir.x`; `xirOpList` length 67, `opIndex`, `decode`, `xir_decode_complete` (all 67 decodable), `xir_decode_some_bound`, `xir_decode_deterministic`, `XOpTag`/`opTag`, `xir_op_tag_total`, `xir_exec_dispatch_total`, `xir_67_opcode_complete_dispatch`.
- `GckKind` / `default_kind = gck_lxr`, `availableKinds` length 5 + complete, `kindCode` injective, alias resolver `gcResolveName` for `""`/`default`/five canonical names, `stage1_xrt_gc_default_is_lxr`, `stage1_xrt_gc_default_policy_alignment`.
- GC edge-mirror reachability: `mirrorOfHeap`, `mem_mirrorOfHeap`, `mirror_edge_of_lookup`, `EdgeMirrorInv`, `edge_mirror_of_closed_out`; instantiated via existing GC safety theorems for `lxr_edge_mirror_reachable`, `zgc_edge_mirror_reachable`, `greenTea_edge_mirror_reachable`, `datas_edge_mirror_reachable`.

## Honest gaps

- The 189 code/category metadata lengths are proved, but the actual 189 message predicate closures are abstracted as `XRule.pred : String -> Bool`; order/first-match equivalence is proved for any rule list, not by evaluating the concrete OCaml matching functions against all messages.
- JSON model covers the 8 fixed keys with escape/order parity; optional `related`/`notes`/`end_line`/`end_column` behavior (including `XIFC018` related extraction) is not modelled here. Escape is limited to quote/backslash/newline/CR/TAB, not all control-character `\u00xx` rules.
- Strip proof models symbol/relocation index arithmetic and kept-symbol mapping; raw COFF/ELF byte parsing, section layout rewriting, auxiliary record copying, string-table offsets and malformed-object rejection are not proved.
- Toolchain routing proves exhaustive constructor-to-route coverage for the listed core command sets, not argument parsing/forwarding behavior or OS-specific tool lookup.
- XIR opcode model proves decode completeness and tag totality; full per-opcode operand semantics/interpreter state effects are abstracted to existence of a total tag result.
- GC edge-mirror theorem composes existing `*_collect_safe` theorems and records reachability/closedness/edge inclusion for the post-collection heap; ZGC/GreenTea/DATAS/LXR internal concurrent/incremental implementation details remain covered by the existing GCFourAlgorithms model.
