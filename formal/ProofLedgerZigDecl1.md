# X Stdlib Zig Compatibility Declarations (Group 1) — Lean 4 Proof Ledger

This ledger records the machine-checked Lean 4 models and proofs for the pure
helper/modeling surface in `stdlib/ext/compat-zig/` covered by
`formal/XDesign/StdlibZigDecl1.lean` (namespace `XDesign.Stdlib.ZigDecl1`).
Strings and byte arrays are modeled as `List Nat` of UTF-8/code-unit values.
The Lean file only imports `Init`; no existing `XDesign` file (including
`formal/XDesign.lean`) or compiler runtime was modified. After the initial
formalization, an authorized follow-up fixed concrete defects in the covered
`stdlib/ext/compat-zig/` modules and added the focused regression test
`test/stdlib/zigcompat_fixes_test.x`; all affected models, theorems and this
ledger were updated to match the fixed source.

## Build and verification status

- Toolchain: Lean 4.37.1, core `Init` only (no Mathlib).
- Lean file: `formal/XDesign/StdlibZigDecl1.lean` (6068 lines, 637 named
  `theorem` declarations: 599 prior theorems plus 38 wave-6 table-lookup/alias/audit
  theorems).
- Checked with the requested single-file command:

```
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibZigDecl1.lean
```

Observed result: exit code `0`, no errors. The only diagnostics are non-fatal
style warnings (unused simp arguments/variables and deprecated `if_pos`/
`if_neg`). `lake build` was not run and the build root was not edited.

- Source scan of the Lean file: no actual `sorry`, `admit`, custom `axiom` or
  `native_decide`; those words appear only in the header comment stating the
  restriction. Finite checks use kernel `decide`/`rfl`, not native evaluation.
- Axiom check (a prior temporary copy with `#print axioms` for all 556 pre-wave-5
  theorems, removed afterward): 556/556 checked, no `sorryAx`, no custom axiom,
  no non-standard axiom. The 43 wave-5 theorems were added as ordinary kernel
  proofs (`decide` over source-derived finite tables plus structural lemmas)
  and the file recompiles with exit code 0; the full axiom distribution was
  not recomputed for those 43 additions. Breakdown of the prior audit:
  - 236 depend on `[propext, Classical.choice, Quot.sound]`
  - 168 depend on no axioms
  - 92 depend on `[propext]`
  - 58 depend on `[propext, Classical.choice]`
  - 2 depend on `[propext, Quot.sound]`
- Focused regression test created:
  `test/stdlib/zigcompat_fixes_test.x` covers the DWARF constant fixes, builtin
  count, `constant_p` in-range behavior, elementwise shortest-input truncation,
  VBR width-1 clamping, `scan_span` full/builtin branches, digit/float class
  predicates, gzip/zlib size wrap symmetry, fixed compression constants, and
  FF capacity bits. Command:
  `./compiler/_build/default/bin/x.exe run test/stdlib/zigcompat_fixes_test.x`
  produced `zigcompat fixes ok`, exit code `0`.
- Existing affected tests re-run and passing (exit code `0`):
  `zigast_test`, `zigast_oracle_test`, `zigast2_test`, `zigbitcode_test`,
  `zigcompressapi_test`, `zigct_test`, `zigdecls_test`, `ziggenerated_test`,
  `zigplatform_test`.

## Modeling conventions and trust boundary

- `S` maps a Lean string to its list of code points; source byte/string scans
  are modeled on `List Nat`.
- Constant tables are transcribed from the Zig 0.17.1 declaration modules.
  Obvious scalar zero placeholders whose values are implied by source encoding
  or upstream Zig 0.17.1 (FLATE/ZSTD geometry, frame magics, FF capacity) were
  fixed in the follow-up and modelled. Remaining zeros for composite values,
  error sets, tables/distributions or generated declarations whose scalar value
  cannot be faithfully inferred are still recorded as zeros (with lists and
  counts) rather than guessed.
- Pure loops use structurally recursive or fuel-bounded Lean functions that
  preserve control flow and boundary conditions. Concrete examples are checked
  mechanically; generic laws are used where the source algorithm supports them.
- Wrapper calls into runtime/OS facilities (allocation, syscalls, floating-point
  math, crypto primitives, file/process effects) are not modeled; gaps are
  listed per module.
- This is a model of selected pure functions and declaration tables, not a
  proof of the X compiler/runtime implementation or full Zig compatibility.

## Shared helpers (`common` section)

Modeled helpers: `S`, prefix predicate `startsWithL`, membership loop
`containsL`, unique-insert `pushUnique`, join-with-separator `joinSep`, and the
generic drop/trim helpers used by compression models (`dropWhileMem`,
`trimEndSet`). Laws include prefix nil/self/append and decomposition iff,
membership iff for `containsL`, unique-insert membership/idempotence, join
nil/singleton/length laws, and length/termination/idempotence of trimming.

### Theorems (11)

```
`startsWithL_nil`, `startsWithL_self`, `startsWithL_append`, `startsWithL_iff`,
`containsL_eq_true_iff`, `mem_pushUnique`, `pushUnique_idem`, `joinSep_nil`, `joinSep_singleton`,
`joinSep_cons_cons`, `joinSep_length`
```

## `zigast.x` (57 theorems)

Source: `stdlib/ext/compat-zig/zigast.x`.

Modeled functions/constants: `zigAstIdentStart`, `zigAstIdentContinue`,
`zigAstIsSpaceCode`, the 46-keyword table `zigKeywordNames` and
`zigAstKeywordTag` (`keyword_<text>` / `identifier`), `zigAstCharAt`,
`zigAstStartsBom`, `zigAstSkipWs`, `zigAstScanToNl`,
`zigAstIsLineCommentAt`/`zigAstLineCommentEnd`, `zigAstScanIdent`,
`zigAstMatchOp`, digit/float-char/parse predicates, `zigAstParseString`,
bracket-balancing stack `zigAstBalancedAux`/`zigAstBalancedTags`,
`zigAstNodeSource`, and `zigAstEndOfWord`/`zigAstParseEof`.

Key laws: UTF-8/byte slicing bounds and sentinel `-1` (`zigAstCharAt_*`,
`zigAstScanToNl_*`, `zigAstScanIdent_*`); exact keyword-tag classification and
non-member identifier fallback; operator matching iff; BOM
acceptance/rejection; string escape acceptance and control-char rejection;
nested/mismatched/unclosed bracket acceptance/rejection; source-slice
length/full/empty laws; EOF/end-of-word predicates.

Gaps: only this lexer/helper fragment is modeled; full AST node parser,
file/module loading, diagnostics formatting and Unicode semantics beyond code
units are unmodeled. `zigast_is_digit_char` (`zigast.x:497-499`) was verified
against Zig 0.17.1's tokenizer/parser oracle (`parsedigit`): it intentionally
accepts ASCII letters other than `E`, `P`, `e`, `p`; semantics were kept and a
comment added (modelled by `zigAstDigitChar_table`/`zigAstDigitChar_int_extends`).
`zigast_parse_digit_int_impl` matches oracle `parsedigit_int` (digit class plus
`e/E/p/P`); `zigast_parse_digit_float_impl` (`zigast.x:692-696`) was fixed
during follow-up so standalone `+`, `-`, `.` are rejected; the Lean
`zigAstDigitFloatChar` model and `zigAstDigitFloatChar_table` were updated.

### Theorems (57)

```
`zigAstIdentStart_underscore`, `zigAstIdentStart_digit_false`, `zigAstIdentContinue_digit`,
`zigAstIdentContinue_punct_false`, `zigAstIdentContinue_iff`, `zigAstIsSpaceCode_table`,
`zigKeywordNames_length`, `zigAstKeywordTag_fn`, `zigAstKeywordTag_return`,
`zigAstKeywordTag_identifier`, `zigAstKeywordTag_nonmember`, `zigAstCharAt_negative`,
`zigAstCharAt_inbounds`, `zigAstCharAt_oob`, `zigAstCharAt_concrete`, `zigAstStartsBom_iff`,
`zigAstStartsBom_reject`, `zigAstSkipWsAux_ge`, `zigAstSkipWs_ge`, `zigAstSkipWsAux_le`,
`zigAstSkipWs_le_length`, `zigAstSkipWs_concrete`, `zigAstScanToNl_ge`, `zigAstScanToNl_le`,
`zigAstLineCommentEnd_ge`, `zigAstLineCommentEnd_le_of_lt`, `zigAstLineCommentEnd_noncomment`,
`zigAstLineCommentEnd_concrete`, `zigAstScanIdentAux_ge`, `zigAstScanIdentAux_le`,
`zigAstScanIdent_bounds`, `zigAstScanIdent_concrete`, `zigAstMatchOp_iff`, `zigAstMatchOp_empty`,
`zigAstMatchOp_oob`, `zigAstMatchOp_concrete`, `zigAstDigitChar_table`,
`zigAstDigitChar_int_extends`, `zigAstDigitFloatChar_table`, `zigAstCharChar_table`,
`zigAstAsciiBoundary_table`, `zigAstParseString_requires_quote`, `zigAstParseString_accept`,
`zigAstParseString_reject`, `zigAstParseString_reject_control`, `zigAstBalancedTags_empty`,
`zigAstBalancedTags_pair`, `zigAstBalancedTags_mismatch`, `zigAstBalancedTags_unclosed`,
`zigAstBalancedTags_extra_close`, `zigAstBalancedTags_nested`, `zigAstNodeSource_length_le`,
`zigAstNodeSource_full`, `zigAstNodeSource_empty`, `zigAstNodeSource_concrete`,
`zigAstParseEof_iff`, `zigAstEndOfWord_concrete`
```

## `zigast2.x` (23 theorems)

Source: `stdlib/ext/compat-zig/zigast2.x`.

Modeled functions/tables: matching close/open tables and `zigAst2MatchOpen`,
the full `zigAst2ScanWants` if-chain (including full-kind branches and
`builtinCallParams`), `zigAst2FindMatchAux`/`zigAst2FindMatch`, extra-slice
helpers, preceded-by tag logic, `zigAst2IteratorNext`, and error-rendering
prefix/length helpers.

Key laws: close/open pairing iff; exact scan-want outcomes for `if`, `while`,
containers, calls, full kinds (`fullSwitch`/`fullContainerDecl`/`fullFnProto`),
`blockStatements`, `builtinCallParams` and default; nested, unclosed and
mismatched-open bracket matching; extra-slice take/drop and zero/full laws;
iterator some/none/negative/oob laws; error-prefix and length laws.

Gaps: recursive node scanners beyond bracket matching, full rendered
diagnostics text, byte-offset error recovery and parser state are unmodeled.
The follow-up removed the shadowed/dead `scan_span` branches in
`zigast2.x:44-82`: `fullSwitch`/`fullContainerDecl`/`fullFnProto` are handled
only by their earlier switch/fnProto/containerDecl branches, and
`blockStatements` is separate, making the later `builtinCallParams` branch
reachable (`-> ["builtin"]`). The Lean model and
`zigAst2ScanWants_builtinCallParams` / `zigAst2ScanWants_full_kinds` match the
fixed source.

### Theorems (23)

```
`zigAst2MatchingClose_table`, `zigAst2MatchOpen_iff`, `zigAst2MatchOpen_matchingClose`,
`zigAst2ScanWants_if`, `zigAst2ScanWants_while`, `zigAst2ScanWants_container`,
`zigAst2ScanWants_builtinCallParams`, `zigAst2ScanWants_full_kinds`,
`zigAst2ScanWants_default`, `zigAst2FindMatch_pair`,
`zigAst2FindMatch_nested`, `zigAst2FindMatch_unclosed`, `zigAst2FindMatch_mismatch_open`,
`zigAst2ExtraSlice_length_le`, `zigAst2ExtraSlice_eq_take_drop`, `zigAst2ExtraSlice_zero`,
`zigAst2ExtraSlice_full`, `zigAst2PrecededBy_iff`, `zigAst2IteratorNext_some_iff`,
`zigAst2IteratorNext_negative`, `zigAst2IteratorNext_oob`, `zigAst2RenderError_prefix`,
`zigAst2RenderError_length`
```

## `zigasttypes.x` (9 theorems)

Source: `stdlib/ext/compat-zig/zigasttypes.x`.

Modeled tables/helpers: container-field tag acceptance
(`zigAstContainerFieldTags`), error-tag sample table and modes table.

Key laws: field-tag membership iff, rejection of non-members, `Nodup`, exact
length and pairwise distinctness; error-tag sample membership/rejection/
`Nodup`; mode table values.

Gaps: remaining AST type/declaration tables and non-listed enum/record
declarations are unmodeled; selected table geometry and membership contracts
are covered.

### Theorems (9)

```
`zigAstContainerFieldTags_iff`, `zigAstContainerFieldTags_reject`,
`zigAstContainerFieldTags_nodup`, `zigAstContainerFieldTags_length`,
`zigAstContainerFieldTags_distinct`, `zigAstErrorTagSamples_member`,
`zigAstErrorTagSamples_reject`, `zigAstErrorTagSamples_nodup`, `zigAstModes_table`
```

## `zigatomicapi.x` (12 theorems)

Source: `stdlib/ext/compat-zig/zigatomicapi.x`.

Modeled functions: NAND truth table and integer NAND value table, atomic
max/min return-old and post-state contracts, atomic branch selection, and
atomic subtract value/zero laws.

Key laws: NAND commutativity and De Morgan; max/min post-state bounds relative
to both inputs; branch laws; subtract zero/value laws.

Gaps: actual memory/atomic runtime operations, ordering/aliasing and
concurrent interleavings are unmodeled; values are abstracted to integers.

### Theorems (12)

```
`zigAtomicNandBit_table`, `zigAtomicNandBit_comm`, `zigAtomicNandBit_demorgan`,
`zigAtomicMax_returns_old`, `zigAtomicMax_post_ge_both`, `zigAtomicMax_branch`,
`zigAtomicMin_returns_old`, `zigAtomicMin_post_le_both`, `zigAtomicMin_branch`,
`zigAtomicSub_value`, `zigAtomicSub_zero`, `zigAtomicNandValue_table`
```

## `zigbitcode.x` (31 theorems)

Source: `stdlib/ext/compat-zig/zigbitcode.x`.

Modeled functions: effective VBR width clamp and fuel-bounded chunk/bits
recurrence, abbrev-op tag/payload classifier, type-width function via
`Nat.log2`, alignment pad/up, six-bit truncation, magic bytes checker,
init-offset acceptance, byte reader step and skip-position clamping.

Key laws: VBR width clamp (`0/1 -> 2`), width-1 progress and concrete results;
payload `< v` bounds for abbrev ops; positive/zero iff for type width;
alignment bounds and zero iff; magic accept/reject iff; init boundary
acceptance/rejection; reader some/none iff; skip-position `le`/no-clamp/clamp
laws.

Gaps: full LLVM bitstream writer/reader, block/abbrev definition stream,
record encoding and malformed-stream recovery are unmodeled. The follow-up
fixed `zigbitcode_writer_bits_vbr` (`zigbitcode.x:82-95`) and
`zigbitcode_writer_write_vbr` (`:96-113`) by clamping widths below 2 to 2, so
the shift is positive and loops always progress; `zigBitcodeVbr_width_clamped`
and `zigBitcodeVbr_width_one_progress` record this. Testing also exposed and
fixed a boolean-to-integer cast in the payload construction of
`zigbitcode_writer_write_vbr`. `zigbitcode_reader_next` (`:214-232`) still
resets `bit_pos` and reads one byte per call; the model reflects the byte-step
behavior only.

### Theorems (31)

```
`zigBitcodeVbrBits_concrete`, `zigBitcodeVbr_width_clamped`,
`zigBitcodeVbr_width_one_progress`, `zigBitcodeAbbrevOp_small`,
`zigBitcodeAbbrevOp_ge4`, `zigBitcodeAbbrevOp_ge4_payload_lt`,
`zigBitcodeAbbrevOp_ge4_kind_class`, `zigBitcodeTypeWidth_concrete`,
`zigBitcodeTypeWidth_pos_iff`, `zigBitcodeTypeWidth_zero_iff`, `zigBitcodeAlignPad_lt_32`,
`zigBitcodeAlignPad_zero_iff`, `zigBitcodeAlignUp_ge`, `zigBitcodeAlignPad_concrete`,
`zigBitcodeAlignUp_concrete`, `zigBitcodeSixBit_lt`, `zigBitcodeSixBit_concrete`,
`zigBitcodeCheckMagic_iff`, `zigBitcodeCheckMagic_accept`, `zigBitcodeCheckMagic_reject`,
`zigBitcodeInitOk_iff`, `zigBitcodeInitOk_reject`, `zigBitcodeInitOk_boundaries`,
`zigBitcodeNext_none_iff`, `zigBitcodeNext_some`, `zigBitcodeNext_concrete`,
`zigBitcodeSkipPos_le`, `zigBitcodeSkipPos_ge_reader`, `zigBitcodeSkipPos_no_clamp`,
`zigBitcodeSkipPos_clamp_end`, `zigBitcodeSkipPos_concrete`
```

## `zigbuild.x` (52 theorems)

Source: `stdlib/ext/compat-zig/zigbuild.x`.

Modeled functions/types: target-triple length/concrete helpers, clang identifier
table/fallback, optimize-option table, hash-helper optional add, weight
bounds/conversion, graph add, WIP string/list/optional/equality/deinit helpers,
compile-kind output mode, dynamic/static/dll exclusivity, PDB/compiler-rt
booleans, system-library dependency, force-undefined symbol insertion, and
section entry/add/update helpers.

Key laws: length/prefix facts; weight bounds and idempotence below 256; graph
add index/length/membership preservation; WIP count/prefix/eql/deinit laws;
output-mode table and exclusivity implications; dependency membership/rejection;
force-undefined empty/existing/new behavior; no-match append/head-match update
laws.

Gaps: manifest parsing/generation, dependency graph resolution, compiler/linker
process spawning and filesystem effects are unmodeled. Only pure state and
table helpers are formalized.

### Theorems (52)

```
`zigbuildTargetTriple_length`, `zigbuildTargetTriple_concrete`, `zigbuildClangIdentifier_table`,
`zigbuildClangIdentifier_fallback`, `zigbuildOptimizeOption_table`,
`zigbuildHashHelperAddOptional_nonempty`, `zigbuildHashHelperAddOptional_empty`,
`zigbuildHashHelperAddOptional_prefix`, `zigbuildWeightAtMost_lt`, `zigbuildWeightAtMost_zero`,
`zigbuildWeightLessThan_lt`, `zigbuildWeightLessThan_zero`, `zigbuildWeight_concrete`,
`zigbuildWeightsToBytes_length`, `zigbuildWeightsToBytes_lt`, `zigbuildWeightsToBytes_id_of_lt`,
`zigbuildGraphAdd_index`, `zigbuildGraphAdd_length`, `zigbuildGraphAdd_mem`,
`zigbuildWipAddString_data`, `zigbuildWipAddString_count`, `zigbuildWipAddString_prefix`,
`zigbuildWipAddOptional_empty`, `zigbuildWipAddStringList_count`, `zigbuildWipEql_iff`,
`zigbuildWipEql_ignores_count`, `zigbuildWipDeinit_properties`, `zigbuildKindIsTest_iff`,
`zigbuildKindOutputMode_table`, `zigbuildKindOutputMode_lib`, `zigbuildDynamicStatic_exclusive`,
`zigbuildDynamic_implies_lib`, `zigbuildStatic_implies_lib`, `zigbuildIsDll_implies_dynamic`,
`zigbuildIsDll_linux_false`, `zigbuildProducesPdb_table`, `zigbuildProducesCompilerRt_table`,
`zigbuildDependsSystemLibrary_mem`, `zigbuildDependsSystemLibrary_libc`,
`zigbuildDependsSystemLibrary_reject`, `zigbuildDependsSystemLibrary_c_requires_libc`,
`zigbuildForceUndefined_empty`, `zigbuildForceUndefined_existing`, `zigbuildForceUndefined_new`,
`zigbuildSectionEntry_length`, `zigbuildSectionEntry_prefix`, `zigbuildAddSection_empty_name`,
`zigbuildAddSectionCore_head_match`, `zigbuildAddSectionCore_no_match`,
`zigbuildUpdateSection_empty_name`, `zigbuildUpdateSectionCore_no_match`,
`zigbuildUpdateSectionCore_head_match`
```

## `zigc.x` (20 theorems)

Source: `stdlib/ext/compat-zig/zigc.x`.

Modeled constants/tables: AF/PF alias and ordering table, `S_IF*` mode table
and mask/file-types table, seek/socket/poll/message flags, DT values, IP
protocols, limits, signal flags, madv values, socket flags and fcntl values.

Key laws: alias equality (route/netlink and local/unix); AF ordering/bounds;
`S_IFMT` masking/self identity; file-type unequality and length; seek/socket
distinctness; poll-bit power-of-two ordering; DT membership/parity facts; IP
protocol ordering; signal flag table; concrete table values.

Gaps: remaining libc constants and wrappers (file/socket syscalls, errno,
platform conditionals) are unmodeled; values are transcribed for the selected
target platform. `S_IF*` values are cross-checked against `zigctypes.x`.

### Theorems (20)

```
`zigcAF_alias_table`, `zigcAF_route_netlink`, `zigcAF_bounds`, `zigcSIf_table`,
`zigcSIf_masked_self`, `zigcFileTypes_nodup`, `zigcFileTypes_length`, `zigcSeek_table`,
`zigcSocketTypes_nodup`, `zigcPollBits_powers_distinct`, `zigcMsgFlags_table`, `zigcDT_table`,
`zigcDT_all_zero_one_or_even`, `zigcDT_distinct_after_fifo`, `zigcIpProto_table`,
`zigcLimits_table`, `zigcSignalFlags_table`, `zigcMadv_table`, `zigcSockFlags_table`,
`zigcFcntl_table`
```

## `zigcapi.x` (10 theorems)

Source: `stdlib/ext/compat-zig/zigcapi.x`.

Modeled functions: errno-to-return classification, stat file-type to mode
mapping, birthtime selection, and `zigcapiRequiresLibc`.

Key laws: errno `-1`/other/example outcomes; file-type mapping table plus
unknown fallback; birthtime nonzero/zero iff and selected values; libc
requirement table and iff characterization.

Gaps: `std.c` wrapper calls, platform ABI structs, actual syscall results and
errno mutation are unmodeled.

### Theorems (10)

```
`zigcapiErrno_minus_one`, `zigcapiErrno_other`, `zigcapiErrno_concrete`,
`zigcapiModeOfFiletype_table`, `zigcapiModeOfFiletype_unknown`, `zigcapiStatBirthtime_nonzero`,
`zigcapiStatBirthtime_zero`, `zigcapiStatBirthtime_zero_iff`, `zigcapiRequiresLibc_table`,
`zigcapiRequiresLibc_iff`
```

## `zigcoff.x` (10 theorems)

Source: `stdlib/ext/compat-zig/zigcoff.x`.

Modeled constants/helpers: PE magic values, `zigcoffPeMagicValid`, header
geometry, relocation tags/validity, optional-header member table, and zero
placeholder constants.

Key laws: magic validity iff and rejection; header geometry; relocation-tag
length/`Nodup`/membership/iff; optional-header membership; zero placeholder.

Gaps: PE/COFF binary parsing, section/relocation application, symbol tables
and output writing are unmodeled.

### Theorems (10)

```
`zigcoffMagic_table`, `zigcoffPeMagicValid_iff`, `zigcoffPeMagicValid_reject`,
`zigcoffHeaderGeometry`, `zigcoffImageRelTags_length`, `zigcoffImageRelTags_nodup`,
`zigcoffRelTagValid_members`, `zigcoffRelTagValid_iff`, `zigcoffOptionalHeaderMembers_table`,
`zigcoffdecl_placeholder_constants_zero`
```

## `zigcoffdecl.x` (covered under `zigcoff.x` theorem group)

Source: `stdlib/ext/compat-zig/zigcoffdecl.x`.

Modeled theorem group (shared Lean section with `zigcoff.x`): the nine
IMAGE_REL tags, optional-header members and six declaration constants (all zero
in source). Theorems: `zigcoffImageRelTags_length`, `zigcoffImageRelTags_nodup`,
`zigcoffRelTagValid_members`, `zigcoffRelTagValid_iff`,
`zigcoffOptionalHeaderMembers_table`, `zigcoffdecl_placeholder_constants_zero`
(also listed in the `zigcoff.x` group above).

Key laws: relocation-tag table length/`Nodup`/membership/iff, optional-header
membership, zero-placeholder validation.

Gaps: generated records/enums and non-selected declarations are unmodeled; all
six constants are source placeholders (`zigcoffdecl.x:544-549`), recorded as
zeros rather than assigning inferred COFF values.

## `zigcollapi.x` (90 theorems)

Source: `stdlib/ext/compat-zig/zigcollapi.x`.

Modeled functions: bitset byte length/capacity/init/set/access with integer
index bounds, popcount, first/last set-byte scans, union/intersect/difference/
xor; byte/bit/int subset, difference, mask, complement and union/inter/xor
laws; enum tag/from-int conversion; multiset subset/eql/minus/plus; longest
common prefix; string-map index lookup with bounds/soundness/completeness;
swap; bitstack ensure.

Key laws: zero/concrete length and capacity bounds; negative/out-of-bounds
access rejection; empty/nil behavior; popcount/count upper bounds;
zero-replicate scan termination; bit-operation length preservation and concrete
results; subset reflexivity/union/inter laws and antisymmetry; complement/mask
concrete laws; `Nat.testBit` subset iff; multiset equality iff/commutativity/
length laws; longest-prefix membership/prefix/bounds/concrete laws;
`collIndexOf?_sound`/`complete`; allocation-safe swap and ensure prefix/no-op
laws.

Gaps: allocator ownership, hash-map internals, iterator mutation semantics and
the full collection API are unmodeled; list/bytes models use `List Nat`, with
out-of-range indices returning defaults/`none` as modeled.

### Theorems (90)

```
`collBitsetBytes_zero`, `collBitsetBytes_concrete`, `collBitsetBytes_ge`,
`collBitsetIsSetInt_negative`, `collBitsetIsSet_empty`, `collBitsetIsSet_concrete`,
`collBitsetInit_length`, `collBitsetInit_isSet_false`, `collBitsetCapacity_init`,
`collPopcountAux_le`, `collByteCount_le_8`, `collByteCount_concrete`, `collBitsetCount_nil`,
`collBitsetCount_le`, `collBitsetFindFirst_nil`, `collBitsetFindFirst_concrete`,
`collBitsetFindFirstAux_zero_replicate`, `collBitsetFindFirst_zero_replicate`,
`collBitsetFindLast_nil`, `collBitsetFindLast_concrete`, `collBitsetFindLastAux_zero_replicate`,
`collBitsetFindLast_zero_replicate`, `collBitsetUnionWith_length`,
`collBitsetIntersectWith_length`, `collBitsetDifferenceWith_length`, `collBitsetXorWith_length`,
`collBitsetOps_concrete`, `collNatAndSelf`, `collByteSubset_refl`, `collBitsetSubset_nil`,
`collBitsetSubset_self`, `collBitsetSubset_concrete`, `collIntSubset_iff`, `collIntSubset_refl`,
`collIntSubset_zero_left`, `collIntSubset_union_left`, `collIntSubset_union_right`,
`collIntSubset_inter_left`, `collIntSubset_inter_right`, `collIntSubset_antisym`,
`collIntDiff_subset_a`, `collIntDiff_disjoint_b`, `collIntMask_concrete`,
`collIntSetAll_eq_mask`, `collIntComplement_concrete`, `collIntComplement_zero_capacity`,
`collIntUnion_comm`, `collIntInter_comm`, `collIntXor_comm`, `collIntXor_self`,
`collEnumTagName_inbounds`, `collEnumTagName_oob`, `collEnumFromInt_valid`,
`collEnumFromInt_invalid`, `collEnum_concrete`, `collMultisetSubset_nil`,
`collMultisetSubset_self`, `collMultisetSubset_concrete`, `collMultisetEql_iff`,
`collMultisetEql_self`, `collMultisetEql_comm`, `collMultisetMinus_length`,
`collMultisetMinus_nil_right`, `collMultisetMinus_nil_left`, `collMultisetMinus_concrete`,
`collMultisetPlus_length`, `collMultisetPlus_comm`, `collMultisetPlus_concrete`,
`collLongestPrefixStep_prefix`, `collLongestPrefixStep_between`, `collLongestPrefixStep_len_ge`,
`collLongestPrefixAux_prefix`, `collLongestPrefix_prefix`, `collLongestPrefixAux_mem`,
`collLongestPrefix_mem_or_empty`, `collLongestPrefixAux_len`, `collLongestPrefix_nil`,
`collLongestPrefix_singleton`, `collLongestPrefix_concrete`, `collIndexOf?_sound`,
`collIndexOf?_complete`, `collStrMapIndex_bounds`, `collStrMapIndex_none`,
`collStrMapIndex_sound`, `collSortSwap_length`, `collSortSwap_oob`, `collSortSwap_concrete`,
`collBitstackEnsure_length`, `collBitstackEnsure_prefix`, `collBitstackEnsure_noop`
```

## `zigcollsdecl.x` (10 theorems)

Source: `stdlib/ext/compat-zig/zigcollsdecl.x`.

Modeled constants/helpers: epoch period arithmetic/offsets/differences/order,
time-unit placeholder table, replacement character, scanner/defaults, Ziggurat
bounds, selected miscellaneous constants, and choice tag table.

Key laws: exact epoch arithmetic/order identities; all listed zero time units
are zero; replacement character UTF-16 value; Ziggurat bounds/values;
miscellaneous constant values; choice-tag length/`Nodup`.

Gaps: many declaration constants in source are zero placeholders (e.g.
`MS_PER_DAY`, `NS_PER_MS`, `CHACHA_SECRET_SEED_LENGTH`; see
`zigcollsdecl.x:1725,1867-1886`); the model does not invent missing semantic
values. Most declaration records and remaining constants are unmodeled.

### Theorems (10)

```
`collsEpochPeriod_arithmetic`, `collsEpoch_offsets`, `collsEpoch_differences`,
`collsEpoch_order`, `colls_time_unit_placeholders_zero`, `collsReplacementCharacter_utf16`,
`collsScanner_and_defaults`, `collsZiggurat_bounds`, `collsMisc_constants`, `collsChoice_tags`
```

## `zigcompressapi.x` (43 theorems)

Source: `stdlib/ext/compat-zig/zigcompressapi.x`.

Modeled functions: container-kind/size/header/magic tables, hasher
initialization, Adler step/fold/update bounds and concrete values, gzip/zlib
size update, u32 little/big-endian bytes and append, hasher footer length, tar
checksum auxiliary/append/zero-region/replicate/split/156/160/100-ones/512-zero
laws, tar set-root helpers, and zip64 need predicate.

Key laws: container size sums/header length/magic; Adler accumulator
bounds/init bound/concrete fixed point; gzip/zlib size wrap bounds and
equality of the two update helpers; u32 byte lengths/concrete/LE-BE reverse
relation; footer length; generalized tar checksum append/range/short-zero
lemmas and explicit zero/ones vectors; set-root concrete/length/idempotence;
zip64 iff and boundaries (`>= 65535`, `>= 4294967295`).

Gaps: actual DEFLATE/gzip/zlib/tar compression/decompression algorithms,
streaming I/O and byte mutation are unmodeled. The follow-up aligned the zlib
branch of `zigcompressapi_hasher_update` (`zigcompressapi.x:69-86`) with gzip:
both now apply `& 4294967295` when incrementing `state[2]`; `compZlibSizeUpdate`
and `compZlibSizeUpdate_eq_gzip`/`_lt`/`_table` model the fixed behavior. The
zip64 predicate uses `>=` at both boundaries;
`compZipNeedZip64_boundaries` follows source exactly.

### Theorems (43)

```
`compContainerKind_nil`, `compContainerKind_cons`, `compContainerSize_table`,
`compContainerSize_sum`, `compContainerHeader_length`, `compContainerHeader_magic`,
`compHasherInit_properties`, `compAdlerStep_bound`, `compAdlerFold_bound`,
`compAdlerUpdate_init_bound`, `compAdlerUpdate_concrete`, `compGzipSizeUpdate_lt`,
`compGzipSizeUpdate_table`, `compZlibSizeUpdate_eq_gzip`, `compZlibSizeUpdate_lt`,
`compZlibSizeUpdate_table`, `compU32Bytes_length`, `compAppendU32_length`,
`compU32Bytes_concrete`, `compU32BE_eq_reverse_LE`, `compHasherFooter_length`,
`compTarChecksum_nil`, `compTarChecksumAux_append`, `compTarChecksumAux_short_zero`,
`compTarChecksumAux_zero_from_156`, `compTarChecksumAux_range_zero`,
`compTarChecksumAux_sum_short`, `list_sum_replicate_nat`, `compTarChecksum_short_zero`,
`compTarChecksum_replicate_split`, `compTarChecksum_156_zero`, `compTarChecksum_160_zero`,
`compTarChecksum_100_ones`, `compTarChecksum_512_zero`, `compTarSetRoot_concrete`,
`dropWhileMem_length_le`, `trimEndSet_length_le`, `dropWhileMem_idempotent`,
`trimEndSet_idempotent`, `compTarSetRoot_length_le`, `compTarSetRoot_idempotent`,
`compZipNeedZip64_iff`, `compZipNeedZip64_boundaries`
```

## `zigcompressdecl.x` (13 theorems)

Source: `stdlib/ext/compat-zig/zigcompressdecl.x`.

Modeled constants: FLATE history length 32768, max window length 65536,
Huffman init 0, null bit 32768, rebase min preserve 32768, rebase reserved
capacity 262, compress index 16, speed/default/best option levels 1/6/9 and
individual option levels 1..9, decompress decoder sizes; ZSTD block size max,
default window, default/max accuracy logs, symbol-count maxima, table size
maxima 512/512/256, frame zstandard magic 4247762216 and skippable magic range
407710288..407710303, repeated offsets; remaining zero-placeholder lists.

Key laws: FLATE constants table and window relations (`max_window = 2 *
history_len = 2^16`); null bit/rebase values (`262 = 258 + 1 + 3`); option
levels exactly `[1..9]` and aliases fastest/default/best; zero-placeholder
list length 5; ZSTD block/window powers and 64x relation; accuracy-log
default/max ordering and offset/literal differences; symbol-count ordering and
sum 121; table-size maxima equal `2^accuracy_log_max`; frame magic constants
and skippable range width 15; repeated-offset strict order and powers;
zero-placeholder list length 12.

Gaps: the follow-up filled obvious scalar placeholders from upstream Zig
0.17.1 (`compress/flate.zig`, `compress/flate/Compress.zig`, `compress/zstd.zig`,
`compress/zstd/Decompress.zig`): FLATE null bit/rebase/max window/option levels
and ZSTD table sizes/frame magics. Still-zero entries (`FLATE` 5 entries:
Huffman init/compress empty/container error/list/decompress error; ZSTD 12
entries: decompress/frame/literal/sequence errors, predefined tables and default
distributions) correspond to composite/error/table/distribution declarations
whose scalar value cannot be faithfully inferred; they are recorded as zero
lists (`compressFlateZeroPlaceholders`, `compressZstdZeroPlaceholders`) rather
than guessed. Remaining LZMA/XZ/writer/archive declarations are unmodeled.

### Theorems (13)

```
`compressFlate_constants_table`, `compressFlate_window_relations`,
`compressFlate_rebase_and_null_bit`, `compressFlate_options_levels`,
`compressFlate_zero_placeholders`, `compressZstd_block_and_window`,
`compressZstd_accuracy_log_defaults`, `compressZstd_accuracy_log_maxima`,
`compressZstd_table_size_max`, `compressZstd_frame_magic`,
`compressZstd_symbol_counts`, `compressZstd_repeated_offsets`,
`compressZstd_zero_placeholders`
```

## `zigcryptoapi.x` (31 theorems)

Source: `stdlib/ext/compat-zig/zigcryptoapi.x`.

Modeled functions: timing classify/declassify/add/sub/eql; modular reduce/add/
sub/mul/square with bounds and commutativity/idempotence; encoded modular
length; OID category classification; OID length guard; attribute-name table;
OID dot-parts rendering/length.

Key laws: classify zero/nonzero/iff/range; identity operations; equality true
iff and symmetry/range; reduced-add/mul bounds and zero/self laws;
`cryptoModReduce` idempotence; encoded-length bound/concrete/positive; OID
category table/short/length-guard; attribute-name known/unknown; dot-parts
length.

Gaps: actual cryptographic primitives, constant-time execution guarantees,
protocol parsing, hashing/ASN.1 encoders and runtime side channels are
unmodeled; modular arithmetic is modeled over `Int`/`Nat` with explicit
nonnegative/bound conditions.

### Theorems (31)

```
`cryptoClassify_zero`, `cryptoClassify_nonzero`, `cryptoClassify_iff_zero`,
`cryptoClassify_range`, `cryptoDeclassify_id`, `cryptoAdd_zero`, `cryptoSub_self`,
`cryptoEql_true_iff`, `cryptoEql_symm`, `cryptoEql_range`, `cryptoModReduce_lt`,
`cryptoModReduce_idem`, `cryptoModAdd_lt`, `cryptoModAdd_comm`, `cryptoModAdd_zero_right`,
`cryptoModMul_lt`, `cryptoModMul_comm`, `cryptoModSq_eq_modMul`, `cryptoModSub_lt`,
`cryptoMod_operators_concrete`, `cryptoModEncodedLen_bound`, `cryptoModEncodedLen_concrete`,
`cryptoModEncodedLen_pos`, `cryptoOidCategory_table`, `cryptoOidCategory_extended`,
`cryptoOidCategory_short`, `cryptoOidCategory_length_guard`, `cryptoAttributeName_table`,
`cryptoAttributeName_unknown`, `cryptoOidToDotParts_table`, `cryptoOidToDotParts_length`
```

## `zigcryptodecl.x` (5 theorems)

Source: `stdlib/ext/compat-zig/zigcryptodecl.x`.

Modeled surfaces: choice tag tables and membership; selected FF/ASN1/TLS
constants; zero placeholder list.

Key laws: choice tag lengths/`Nodup`/membership; ASN1 index 32; FF encoded
bytes 8 (`64` bits) and `FF_UINT_CAPACITY_BITS = 64 = encoded_bytes * 8`;
TLS lengths ordering; zero-placeholder count.

Gaps: most generated constants and records are unmodeled. The follow-up fixed
`ZIGCRYPTODECL_FF_UINT_CAPACITY_BITS` (`zigcryptodecl.x:1769`) to `64`,
consistent with `FF_UINT_ENCODED_BYTES = 8` (`:1770`) and upstream FF
`capacity_bits = max_limbs_count * t_bits`; `cryptoDecl_ff_constants` checks
the fixed equality. Many error/composite constants remain zero placeholders.

### Theorems (5)

```
`cryptoChoice_tag_tables`, `cryptoChoice_members`, `cryptoDecl_ff_constants`,
`cryptoDecl_tls_constants`, `cryptoDecl_zero_placeholders`
```

## `zigct.x` (91 theorems)

Source: `stdlib/ext/compat-zig/zigct.x`.

Modeled functions: 64-bit integer bounds, absolute value, add/sub overflow
pairs and overflow classification, wrapping multiply overflow classifier/result
guards, assume/expect identity, range-checked `constantP`, byte swaps
(`ctBswap16/32` via byte extraction, `ctBswap64` loop), `fshl`/`fshr` element
and shortest-input list operations, shuffle-vector index remapping, div/rem
laws, memcpy/memcpy_chk count/copy safety, memset/memset_chk byte/clamp/length
safety, flexible-array type suffix, C literal suffixes, sizeof/object_size, and
the 64-name builtin table.

Key laws: abs nonnegativity iff not `INT_MIN`, abs idempotence; add/sub exact
result iff in range and overflow iff outside range, concrete wrap endpoints;
multiply zero/special cases and small/large examples; `constantP` true iff
`ctIntMin <= value <= ctIntMax`, false below min/above max plus range
examples; bswap concrete/range examples; rotate shift-0/64 identity, list
length/zero-shift and shortest-input truncation; shuffle index negative/inverse
boundary laws; memcpy count = min and length preservation, chk accept/reject;
memset count bounds/length/negative/zero/examples and chk accept/reject; suffix
distinctness/lengths; builtin membership iff and 64-name count equality.

Gaps and abstractions: `ctWrap64`/`ctMulOverflow` model wrapping via Int modulo
and quotient check; signed-bit semantics of bswap/fshl/fshr on arbitrary-
precision X integers are modeled on `Nat` with byte/range preconditions
(concrete examples and bounds where applicable). Elementwise fshl/fshr lists
truncate to the shortest of `a`, `b`, `shift`, matching the fixed source loops
`while i < a.length() and i < b.length() and i < shift.length()`
(`zigct.x:138-159`); `ctFshlList_short_bounds` and
`ctFshrList_short_bounds` record this. Float math, bit-count wrappers,
strcmp/strlen wrappers and signed remainder aliases are unmodeled. The builtin
if-chain is represented by its flat membership table; source has 64 distinct
recognized names and now `CTranslationBuiltins(count: 64)` (`zigct.x:29`,
`zigct_builtin_at` `:215-233`), checked by `ctBuiltin_table_matches_count`.
`zigct_constant_p` (`zigct.x:74-78`) now performs the 64-bit range check
(`< INT_MIN or > INT_MAX -> false`, else `true`), modelled by `ctConstantP_*`.

### Theorems (91)

```
`ct_int_bounds`, `ctAbs_min`, `ctAbs_zero`, `ctAbs_neg_five`, `ctAbs_nonneg_of_ne_min`,
`ctAbs_nonneg_iff`, `ctAbs_id_of_nonneg`, `ctAbs_abs`, `ctAddOverflow_no_overflow`,
`ctAddOverflow_overflow_iff`, `ctAddOverflow_max_one`, `ctAddOverflow_min_neg_one`,
`ctAddOverflow_examples`, `ctSubOverflow_no_overflow`, `ctSubOverflow_min_one`,
`ctSubOverflow_max_neg_one`, `ctSubOverflow_examples`, `ctMulOverflow_zero_left`,
`ctMulOverflow_zero_right`, `ctMulOverflow_min_neg_one`, `ctMulOverflow_small_examples`,
`ctMulOverflow_large_overflow`, `ctAssume_id`, `ctExpect_id`, `ctConstantP_true_iff`,
`ctConstantP_true_of_in_range`, `ctConstantP_false_of_lt_min`,
`ctConstantP_false_of_gt_max`, `ctConstantP_range_examples`, `ctBswap16_examples`,
`ctBswap16_lt`, `ctBswap16_involutive_example`, `ctBswap32_examples`, `ctBswap32_lt`,
`ctBswap64_examples`, `ctFshlElem_zero_shift`, `ctFshlElem_64_shift`,
`ctFshrElem_zero_shift`, `ctFshrElem_64_shift`, `ctFshlElem_examples`,
`ctFshrElem_examples`, `ctFshlList_zero_of_length`, `ctFshlList_short_bounds`,
`ctFshrList_zero_shift`, `ctFshrList_short_bounds`, `ctFshlList_length`,
`ctShuffleVectorIndex_negative`, `ctShuffleVectorIndex_nonpositive_length`,
`ctShuffleVectorIndex_in_range`, `ctShuffleVectorIndex_out_of_range`,
`ctShuffleVectorIndex_boundary`, `ctDiv_one`, `ctRem_one`, `ctDiv_self`, `ctRem_self`,
`ctDiv_examples`, `ctMemcpyCount_eq_min`, `ctMemcpyCount_le_dst`, `ctMemcpyCount_le_src`,
`ctMemcpy_length`, `ctMemcpy_nil_dst`, `ctMemcpy_self`, `ctMemcpy_example`,
`ctMemcpyChk_rejects`, `ctMemcpyChk_accepts`, `ctMemcpyChk_exact_size`,
`ctMemsetByte_examples`, `ctMemsetCount_negative`, `ctMemsetCount_le_dst`,
`ctMemset_length`, `ctMemset_negative`, `ctMemset_zero`, `ctMemset_example`,
`ctMemsetChk_rejects`, `ctMemsetChk_accepts`, `ctSuffix_labels`, `ctSuffixes_distinct`,
`ctFlexibleArrayType_length`, `ctFlexibleArrayType_suffix`, `ctFlexibleArrayType_example`,
`ctSizeof_constant`, `ctObjectSize_id`, `ctBuiltinNames_length`, `ctBuiltinAt_iff_mem`,
`ctBuiltinAt_abs`, `ctBuiltinAt_shuffle_vector_index`, `ctBuiltinAt_signed_remainder`,
`ctBuiltinAt_unknown`, `ctHasBuiltin_eq`, `ctBuiltin_table_matches_count`,
`ctBuiltin_group_sizes`
```

## `zigctypes.x` (14 theorems)

Source: `stdlib/ext/compat-zig/zigctypes.x`.

Modeled constant/choice tables: `IF*` file-type constants/mask/geometry/
cross-check with `zigc`, `EVFILT_*` negative filter values/ranges, `SIG_*`
constants, access-mode zeros, `MADV_*`, message flags and buffer sizes, socket
bounds, rusage values, zero placeholder count, and selected choice-tag tables
(EVFILT, MADV, IPPROTO, SO).

Key laws: IF geometry (`IFMT = 15 * 4096`), all file-type values multiples of
4096 and `< IFMT`, `IFPORT = IFWHT = 57344` duplicate, match with `zigcSIf*`;
EVFILT negatives count 12/`Nodup`/range; SIG ordering and `SIGNAL = 2^27`;
R_OK/W_OK/X_OK zero placeholders; MADV ordering; MSG power-of-two and buffer
relations; socket bounds; rusage relation; zero list count; tag list lengths/
`Nodup`.

Gaps: this is a 4,311-line generated declaration surface; only selected
constants/tables and four choice-tag sets are modeled. Records, aliases, most
constants and platform-specific Darwin/other values are unmodeled. Source
oddities recorded: `IFPORT` and `IFWHT` collide at `zigctypes.x:3288,3291`;
`R_OK/W_OK/X_OK = 0` (`:3780,4008,4012`) are suspicious placeholders (POSIX
values differ); `MINSIGSTKSZ`/`SIGSTKSZ = 0` (`:3521,3840`) and many
`THREAD_*`/syscall constants are zero placeholders.

### Theorems (14)

```
`ctypes_if_constants`, `ctypes_if_mask_geometry`, `ctypes_if_port_wht_duplicate`,
`ctypes_if_matches_zigc`, `ctypes_evfilt_table`, `ctypes_evfilt_ranges`, `ctypes_sig_constants`,
`ctypes_access_zero_placeholders`, `ctypes_madv_constants`, `ctypes_msg_flags`,
`ctypes_sock_bounds`, `ctypes_rusage_values`, `ctypes_zero_placeholder_count`,
`ctypes_choice_tags_valid`
```

## `zigdwarf.x` (20 theorems)

Source: `stdlib/ext/compat-zig/zigdwarf.x`.

Modeled constant tables/groups: access values; ATE user codes 1..18 and HP
extension values/ranges; AT vendor value set/ranges and standard floor; LANG
standard/vendor sets and range; LLE/RLE tag tables and divergence; LNCT/LNE/LNS
tables; OP local contiguous coverage (LIT/REG/BREG and high op range 48..169),
base op codes and vendor range; FORM standard/vendor tables and gap 2; TAG
standard/vendor tables and gaps; CFA table/gap 7/high encoding; UT table/gap 2.

Key laws: exact lists/range membership/`Nodup`; user/vendor boundaries; ATE HP
contiguity except 135; LANG 1..39 contiguous block and standard/vendor
separation; LLE/RLE `List.range` coverage and `RLE_BASE_ADDRESS =
LLE_DEFAULT_LOCATION` divergence; LNS full 0..12; OP local full 48..169 (122
values) with adjacency LIT→REG→BREG→REGX; vendor values within 224..255 and
collisions; FORM standard 43 values missing 2 and vendor values; TAG standard
70 values missing 6/7/9/12/14/62 and vendor 24 values; CFA 31-value set missing
7 and high `64/128/192`; UT values missing 2.

Gaps: not every one of the 728 generated constants is individually named in
Lean; several large tables are checked as literal value lists derived from
source. Some vendor values share codes across vendors (e.g. AT/OP collisions)
and are documented rather than disambiguated; DWARF record layouts and runtime
parsing are unmodeled. `ZIGDWARF_LANG_UPC = 18` at `zigdwarf.x:394` agrees
with DWARF `DW_LANG_UPC = 0x12` and now agrees with the fixed
`zigdwarfdecl.x:229` (`18`); `zigdwarf.x` required no value changes.

### Theorems (20)

```
`dwarf_access_table`, `dwarf_ate_user_table`, `dwarf_ate_hp_range`, `dwarf_at_user_range`,
`dwarf_at_standard_floor`, `dwarf_lang_standard_table`, `dwarf_lang_vendor_range`,
`dwarf_lle_rle_tables`, `dwarf_lnct_table`, `dwarf_lne_table`, `dwarf_lns_table`,
`dwarf_op_local_coverage`, `dwarf_op_base_codes`, `dwarf_op_vendor_bounds`,
`dwarf_form_standard_table`, `dwarf_form_vendor_range`, `dwarf_tag_standard_table`,
`dwarf_tag_vendor_range`, `dwarf_cfa_table`, `dwarf_ut_table`
```

## `zigdwarfdecl.x` (4 theorems)

Source: `stdlib/ext/compat-zig/zigdwarfdecl.x`.

Modeled constants/tables: the seven `ZIGDWARFDECL_*` constants, the standard
AT value list needed for the table check, and all eleven choice-tag tables
(ACCESS, CC, CFA, CHILDREN, EH_PE, LLE, LNCT, LNE, LNS, RLE, UT).

Key laws: constant values (`AT__ = 135 = 0x87`, `ATE__ = 0`, `CFA__ = 7`,
`EH_PE_OMIT = 255 = 0xFF`, `LANG_UPC = 18 = 0x12`, `OP__ = 33 = 0x21`,
`UT__ = 2`); keyword-named `__` fields are real encodings matching Zig 0.17.1
(`dwarf/AT.zig`, `ATE.zig`, `CFA`, `OP.zig`, `UT.zig`) rather than missing-code
gaps, and their ordering relative to adjacent entries is checked; `LANG_UPC`
matches `ZIGDWARF_LANG_UPC = 18` and differs from
`ZIGDWARF_TAG_UPC_SHARED_TYPE = 34661`; all choice-tag tables have expected
lengths/`Nodup` and total length 94.

Gaps: generated records (`ZigDwarfDecl_AT`, etc.) and non-listed declarations
are unmodeled. The follow-up corrected `EH_PE_OMIT` from 0 to 255 and
`LANG_UPC` from 34661 to 18 using upstream Zig 0.17.1 (`dwarf/EH.zig:8`,
`dwarf/LANG.zig:18`); `AT__`/`ATE__`/`CFA__`/`OP__`/`UT__` were confirmed as
real keyword-named fields (not gaps) and retained.

### Theorems (4)

```
`dwarf_decl_constants_table`, `dwarf_decl_keyword_named_fields`,
`dwarf_decl_lang_upc_consistency`, `dwarf_decl_choice_tags_valid`
```

## Wave-5 declaration-surface completeness audit additions (43 theorems)

A source-derived declaration inventory was added for the 12 declaration-bearing Group 1 modules. `zigDecl1Audit` records exact per-module counts and proves aggregate/row totals (`zigDecl1Audit_totals`, `zigDecl1Audit_rows`):

| Module | Records | Constants | Zero | Aliases | Choices | Choice tags |
|---|---:|---:|---:|---:|---:|---:|
| `zigasttypes` | 60 | 0 | 0 | 0 | 3 | 207 |
| `zigbuild` | 19 | 0 | 0 | 16 | 2 | 11 |
| `zigc` | 0 | 156 | 10 | 0 | 0 | 0 |
| `zigcoff` | 0 | 4 | 0 | 0 | 0 | 0 |
| `zigcoffdecl` | 58 | 6 | 6 | 1 | 7 | 18 |
| `zigcollsdecl` | 189 | 172 | 140 | 3 | 2 | 3 |
| `zigcompressdecl` | 74 | 71 | 30 | 4 | 10 | 35 |
| `zigcryptodecl` | 164 | 81 | 73 | 1 | 33 | 129 |
| `zigct` | 2 | 2 | 0 | 1 | 0 | 0 |
| `zigctypes` | 277 | 1410 | 383 | 24 | 23 | 284 |
| `zigdwarf` | 0 | 728 | 8 | 0 | 0 | 0 |
| `zigdwarfdecl` | 10 | 7 | 1 | 0 | 11 | 94 |
| **Total** | **853** | **2637** | **651** | **50** | **91** | **781** |

New full source-derived tables and model laws:

- **`zigasttypes` (5 new)**: full `zigAstTypesChoiceTable` (3 choices: 58 error tags, 147 node tags, 2 modes; proved lengths/total 207/nodup/membership, including `ZigAstMode = ["zig","zon"]`) and `zigAstTypesRecordArities` (60 records: 3 message-only + 57 value/code pairs). Names: `zigAstTypesChoiceTable_spec`, `zigAstTypesChoiceTable_row_lengths`, `zigAstTypesRecordArities_spec`, `zigAstTypes_mode_lookup`, `zigAstTypes_choice_members`.
- **`zigbuild` (6 new)**: full 16-entry alias table (all `string` except `BuildCSourceFileList = [string]`), full 2-choice/11-tag table (release modes and C source languages), alias/choice lookups, and 19-record arity list. Names: `zigBuildAliasTable_spec`, `zigBuildChoiceTable_spec`, `zigBuildChoiceTable_row_lengths`, `zigBuildRecordArities_spec`, `zigBuild_alias_lookup`, `zigBuild_choice_lookup`.
- **`zigcoffdecl` (6 new)**: alias table (1 `integer`), full 7-choice/18-tag table, alias/choice lookups, and 58 six-field record arities. Names: `zigCoffDeclAliasTable_spec`, `zigCoffDeclChoiceTable_spec`, `zigCoffDeclChoiceTable_row_lengths`, `zigCoffDeclRecordArities_spec`, `zigCoffDecl_alias_lookup`, `zigCoffDecl_choice_lookup`.
- **`zigcollsdecl` (3 new)**: 3-alias table (all `integer`), alias lookup, and 189 six-field record arities. Names: `zigCollsDeclAliasTable_spec`, `zigCollsDeclRecordArities_spec`, `zigCollsDecl_alias_lookup`.
- **`zigcompressdecl` (6 new)**: 4-alias table, full 10-choice/35-tag table, alias/choice lookups, and 74 six-field record arities. Names: `zigCompressDeclAliasTable_spec`, `zigCompressDeclChoiceTable_spec`, `zigCompressDeclChoiceTable_row_lengths`, `zigCompressDeclRecordArities_spec`, `zigCompressDecl_alias_lookup`, `zigCompressDecl_choice_lookup`.
- **`zigcryptodecl` (6 new)**: single alias table, full 33-choice/129-tag table, alias/choice lookups, and 164 six-field record arities. Names: `zigCryptoDeclAliasTable_spec`, `zigCryptoDeclChoiceTable_spec`, `zigCryptoDeclChoiceTable_row_lengths`, `zigCryptoDeclRecordArities_spec`, `zigCryptoDecl_alias_lookup`, `zigCryptoDecl_choice_lookup`.
- **`zigctypes` (6 new)**: 24-alias table (all `integer`), full 23-choice/284-tag table, alias/choice lookups, and 277 six-field record arities. Names: `zigCtypesAliasTable_spec`, `zigCtypesChoiceTable_spec`, `zigCtypesChoiceTable_row_lengths`, `zigCtypesRecordArities_spec`, `zigCtypes_alias_lookup`, `zigCtypes_choice_lookup`.
- **`zigct` (2 new)**: 2 one-field record arities and 1-entry alias table (`ArithmeticConversion = string`). Names: `zigCtRecordArities_spec`, `zigCtAliasTable_spec`.
- **`zigdwarfdecl` (1 new)**: 10 six-field record arities; the 11 existing choice tables remain covered above. Name: `zigDwarfDeclRecordArities_spec`.
- **Cross-module audit (2 new)**: `zigDecl1Audit_totals`, `zigDecl1Audit_rows`.

These 43 theorems supplement the 556 pre-wave-5 theorems listed in the per-module sections above (whose headings retain the pre-wave-5 counts). New helper definitions are `DeclAudit`, `DeclAudit.wellFormed`, `auditTotal`, `lookupStrPair`, `lookupNatPair`, `lookupChoiceTags`, `choiceTagTotal`, `declChoiceTableValid`, and `aliasTargetsAll`.

Remaining honest gaps after wave-5: constant tables are represented by exact audit counts/zero-counts and selected/nonzero values rather than enumerating all 1410 `zigctypes`, 728 `zigdwarf`, 156 `zigc`, or 172 `zigcollsdecl` entries; large module record arities are counted but not paired with every record name; `zigct` `Int`-min expression and broad composite/zero placeholder constants are not assigned invented values.


## Wave-6 table-lookup, alias, and audit laws (38 theorems)

Added generic laws over `lookupStrPair`/`lookupNatPair`/`lookupChoiceTags`, choice-table
validity, alias targets and audit totals: `find?_some_mem_generic`, `find?_some_prop`,
`lookupStrPair_nil`, `lookupStrPair_cons_hit`, `lookupStrPair_cons_miss`,
`lookupStrPair_some_mem`, `lookupStrPair_none_iff`, `lookupStrPair_none_of_not_mem`,
`lookupStrPair_map_fst`, `lookupNatPair_nil`, `lookupNatPair_cons_hit`,
`lookupNatPair_cons_miss`, `lookupNatPair_some_mem`, `lookupChoiceTags_nil`,
`lookupChoiceTags_cons_hit`, `lookupChoiceTags_cons_miss`, `lookupChoiceTags_some_mem`,
`choiceTagTotal_nil`, `choiceTagTotal_cons`, `choiceTagTotal_append`,
`declChoiceTableValid_nil`, `declChoiceTableValid_cons`,
`declChoiceTableValid_implies_nonempty`, `declChoiceTableValid_implies_nodup`,
`declChoiceTableValid_of_forall`, `aliasTargetsAll_nil`, `aliasTargetsAll_cons`,
`aliasTargetsAll_implies_target`, `aliasTargetsAll_iff`, `aliasTargetsAll_append`,
`auditTotal_nil`, `auditTotal_cons`, `auditTotal_append`, `DeclAudit.wellFormed_iff`,
`zigDecl1Audit_wellFormed_all`, `zigDecl1Audit_moduleNames`, `zigDecl1Audit_noDupNames`,
`zigDecl1Audit_lookup_zigc`.

Remaining gaps (unchanged): large nonzero constant tables and full per-record field-name
schemas are still represented by counts/selected entries and arity distributions; no
compiler/ABI/runtime integration proof.

## Source findings and follow-up fixes

The initial formalization reported the issues below. The authorized follow-up
fixed the feasible concrete defects in `stdlib/ext/compat-zig/` and added
regression tests; remaining source quirks and unrepresentable placeholders are
documented openly.

### Fixed in follow-up

1. **DWARF `LANG_UPC` mismatch and `EH_PE_OMIT`.** `zigdwarfdecl.x:229`
   `ZIGDWARFDECL_LANG_UPC` is now `18` (`0x12`), matching `zigdwarf.x:394`
   `ZIGDWARF_LANG_UPC = 18` and DWARF `DW_LANG_UPC`; it no longer equals
   `ZIGDWARF_TAG_UPC_SHARED_TYPE = 34661`. `ZIGDWARFDECL_EH_PE_OMIT` at
   `zigdwarfdecl.x:228` is now `255` (`0xFF`, upstream `dwarf/EH.zig`). Models
   and regression test updated (`dwarf_decl_lang_upc_consistency`,
   `dwarf_decl_constants_table`).
2. **DWARF keyword-named declaration fields.** The initial ledger treated
   `zigdwarfdecl.x:225-231` `AT__ = 135`, `ATE__ = 0`, `CFA__ = 7`,
   `OP__ = 33`, `UT__ = 2` as missing-value gaps. Verification against Zig
   0.17.1 upstream (`dwarf/AT.zig`, `ATE.zig`, `CFA`, `OP.zig`, `UT.zig`) shows
   these are real keyword-named fields (`@"noreturn"`, `@"void"`,
   `@"undefined"`, `@"or"`, `@"type"`); they are modelled as correct
   encodings via `dwarf_decl_keyword_named_fields`.
3. **Builtin count mismatch in `zigct`.** `zigct.x:29`
   `CTranslationBuiltins(count: 64)` now equals the 64 distinct names
   recognized by `zigct_builtin_at` (`zigct.x:215-233`); verified by
   `ctBuiltinNames_length` (64), `ctBuiltinAt_iff_mem` and
   `ctBuiltin_table_matches_count`.
4. **`zigct_constant_p` range check.** `zigct.x:74-78` now returns false for
   `value < ZIGCT_INT_MIN or value > ZIGCT_INT_MAX` and true otherwise, rather
   than accepting only values below `INT_MIN`. Modelled by
   `ctConstantP_true_iff`, `ctConstantP_true_of_in_range`,
   `ctConstantP_false_of_lt_min`, `ctConstantP_false_of_gt_max`,
   `ctConstantP_range_examples`; the X test covers in-range values (below-min/
   above-max integers cannot be constructed at X runtime).
5. **`zigct` elementwise length guards.** `zigct.x:138-159` now loops while
   `i < a.length() and i < b.length() and i < shift.length()`, truncating to the
   shortest input instead of indexing out of bounds; modelled by
   `ctFshlList_short_bounds`/`ctFshrList_short_bounds` plus existing laws.
6. **`zigbitcode_writer_bits_vbr` width-1 nontermination.**
   `zigbitcode.x:82-95` clamps `width < 2` to 2, and
   `zigbitcode_writer_write_vbr` (`:96-113`) does the same; the shift is now
   positive and loops progress. Testing also exposed/fixed a boolean-to-integer
   cast in `writer_write_vbr` payload construction. Modelled by
   `zigBitcodeVbr_width_clamped`/`zigBitcodeVbr_width_one_progress`; regression
   test checks width 1 and width 0 progression.
7. **`zigast2_scan_span` shadowed/dead branches.** `zigast2.x:44-82` no longer
   duplicates `fullSwitch`/`fullContainerDecl`/`fullFnProto` in the block or
   call branches; `blockStatements` maps to `l_brace` alone and
   `builtinCallParams` is reachable and maps to `builtin`. Models/theorems
   updated (`zigAst2ScanWants_builtinCallParams`, `zigAst2ScanWants_full_kinds`).
8. **`zigast` digit/float classification.** `zigast_is_digit_char`
   (`zigast.x:497-499`) was verified to match Zig 0.17.1's parser oracle
   `parsedigit` (digits, `_`, ASCII letters except `e/E/p/P`), so its semantics
   were intentionally kept and documented with a comment; `parsedigit_int`
   likewise matches oracle `parsedigit_int`. `zigast_parse_digit_float_impl`
   (`zigast.x:692-696`) was fixed to accept only the digit class or `e/E/p/P`,
   rejecting standalone `+`, `-`, `.`; `zigAstDigitFloatChar` and theorem
   updated.
9. **gzip/zlib size-update asymmetry.** `zigcompressapi.x:69-86` now applies
   `& 4294967295` in the zlib branch as in gzip; modelled by
   `compZlibSizeUpdate_eq_gzip`/`_lt`/`_table` and tested.
10. **Obvious scalar zero placeholders.**
    `ZIGCRYPTODECL_FF_UINT_CAPACITY_BITS` (`zigcryptodecl.x:1769`) is now `64`
    (`FF_UINT_ENCODED_BYTES = 8 * 8`); modelled in `cryptoDecl_ff_constants`.
    `zigcompressdecl.x` now sets FLATE/null-bit/rebase/max-window/option levels
    (`:752-764,771-772`) and ZSTD table-size maxima/frame magics
    (`:777-781,802-804`) from upstream Zig 0.17.1 formulas; models include
    `compressFlate_rebase_and_null_bit`, `compressFlate_options_levels`,
    `compressZstd_table_size_max`, `compressZstd_frame_magic`.
11. **`zigdwarf.x` confirmed consistent.** No change required; its
    `ZIGDWARF_LANG_UPC = 18` (`:394`), `ZIGDWARF_TAG_UPC_SHARED_TYPE = 34661`
    (`:716`) and tables agree with upstream/source checks.

### Remaining findings and documented gaps (not guessed)

1. **`zigbitcode_reader_next` ignores bit position.** `zigbitcode.x:214-232`
   reads one byte at `reader.pos`, builds a one-byte record and resets
   `bit_pos` to 0; only byte-step behavior is modelled.
2. **`zigctypes` duplicate/placeholder constants.** `zigctypes.x:3288,3291`
   `IFPORT = IFWHT = 57344`; `:3780,4008,4012` `R_OK = W_OK = X_OK = 0`;
   `:3521,3840` `MINSIGSTKSZ = SIGSTKSZ = 0`; many syscall/thread/type
   constants are zero placeholders. Captured by
   `ctypes_if_port_wht_duplicate`, `ctypes_access_zero_placeholders`,
   `ctypes_zero_placeholder_count`.
3. **`zigcompressdecl` remaining zeros.** 5 FLATE and 12 ZSTD zero entries
   remain for composite/error/table/distribution declarations (e.g.
   `COMPRESS_EMPTY`, container/decompress/frame/literal/sequence errors,
   predefined tables and default distributions); these cannot be faithfully
   flattened to scalar values and are recorded as zero lists in
   `compressFlateZeroPlaceholders`/`compressZstdZeroPlaceholders` rather than
   guessed. Broad archive signatures/LZMA/XZ declarations are unmodeled.
4. **`zigcompressapi` zip64 threshold.** `zigcompressapi_zip_need_zip64`
   (`zigcompressapi.x:141-143`) uses inclusive `>= 65535` and `>= 4294967295`;
   captured by `compZipNeedZip64_iff`/`compZipNeedZip64_boundaries` and left
   faithful to source.
5. **`zigcollsdecl` zero time constants.** `zigcollsdecl.x:1725,1867-1886`
   has zero placeholders such as `CHACHA_SECRET_SEED_LENGTH = 0` (contrast
   adjacent `ASCON_SECRET_SEED_LENGTH = 32`), `MS_PER_DAY = 0`, `NS_PER_MS = 0`
   and several `US_PER_*` zeros; recorded by
   `colls_time_unit_placeholders_zero`.
6. **`zigcoffdecl` all-zero constants.** `zigcoffdecl.x:544-549` defines six
   named COFF constants all equal to 0 (error, directory entry length, AXP64
   machine, archive end-of-header/signature, PE signature); recorded by
   `zigcoffdecl_placeholder_constants_zero`. Composite/flags values were not
   inferred.
7. **`zigcryptodecl` remaining zeros.** Many error/composite constants remain
   zero placeholders; wave-5 adds the full 33-choice/129-tag table and alias
   proof, while only selected FF/ASN1/TLS nonzero constants are modelled
   (remaining zeros are counted by `zigDecl1Audit`).
8. **Broad declaration tables.** Wave-5 adds full choice-tag and alias tables
   for `zigasttypes`, `zigbuild`, `zigcoffdecl`, `zigcompressdecl`,
   `zigcryptodecl`, `zigctypes`, `zigcollsdecl`, and `zigct`, full record-arity
   distributions, and exact audit counts/zero-counts across the 12
   declaration-bearing modules. Large constant tables remain represented by
   counts plus selected/nonzero values rather than guessed scalar values.

## Honest coverage summary

- All 20 assigned modules have modeled contracts or explicit declaration/table
  coverage: `zigast`, `zigast2`, `zigasttypes`, `zigatomicapi`, `zigbitcode`,
  `zigbuild`, `zigc`, `zigcapi`, `zigcoff`, `zigcoffdecl`, `zigcollapi`,
  `zigcollsdecl`, `zigcompressapi`, `zigcompressdecl`, `zigcryptoapi`,
  `zigcryptodecl`, `zigct`, `zigctypes`, `zigdwarf`, `zigdwarfdecl`.
- Pure helpers, parsing/formatting, state updates, bounds checks, slice
  accessors, constant-table validation, choice-tag tables, error-code mappings
  and arithmetic contracts are covered by 637 named theorems (556 pre-wave-5,
  43 wave-5 declaration-surface audit theorems, plus 38 wave-6 generic table lookup,
  alias-target and audit-total laws), updated to match the follow-up source fixes.
- Not covered: full Zig 0.17 stdlib behavior, compiler/runtime integration,
  allocator/OS/syscall/network/filesystem/process effects, floating-point and
  hardware/atomic concurrency, cryptographic algorithm implementations, full
  parser/AST/bytecode/compression codecs, full generated declaration records
  and all placeholder constants. See per-module gaps above.
