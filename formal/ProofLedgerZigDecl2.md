# Proof Ledger: StdlibZigDecl2

**File:** `formal/XDesign/StdlibZigDecl2.lean`
**Namespace:** `XDesign.Stdlib.ZigDecl2`
**Toolchain:** Lean 4.37.1 (core/`Init` only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibZigDecl2.lean
```
**Build result:** exit 0, no errors. The only diagnostics are existing deprecation/linter warnings (unused binders/simp arguments and `if_pos`/`if_neg`/`if_false` deprecation notices); there are no `sorry`/`admit` warnings.

**Checks:** 623 `theorem` declarations in total (20 shared list/string/numeric helper lemmas plus 566 module-specific lemmas/classification checks, 55 wave-5 declaration-surface audit theorems, and 37 wave-6 generic table-lookup/alias/audit laws; the count includes two `@[simp]` `concatMapN` theorem lines and 2 line-wrapped theorem heads). No `sorry`, `admit`, `native_decide`, or custom `axiom`. A prior temporary `#print axioms` audit (before the wave-5 additions) over all 531 then-existing qualified theorem names ran with exit 0 and produced:

- 68 theorems depend on no axioms;
- 166 depend only on `[propext]`;
- 85 depend on `[propext, Classical.choice]`;
- 10 depend on `[propext, Quot.sound]`;
- 202 depend on `[propext, Classical.choice, Quot.sound]`.

No theorem depends on `sorryAx`, `Lean.ofReduceBool`, or any user-defined axiom. The 55 wave-5 audit theorems were added as ordinary kernel proofs (`decide` over source-derived finite tables plus arithmetic/boolean laws); the full `#print axioms` distribution was not recomputed for them.

**Regression tests:** `test/stdlib/compat_zig_fixes_test.x` covers all follow-up fixes (symmetric duplicate feature-set equality, strict `parse_uint`, disjoint wait-status classes, Mach-O STAB rejection, C port/wht alias, binary `big_pop_count`, SQE preparation overwrite order, and restored scalar math constants). The test and the existing affected suites `zigtarget_test`, `zigplatapi_test`, `zigplatapi2_test`, `zigmathapi_test`, `zigsysapi_test`, and `ziggenerated_test` were run with `compiler/_build/default/bin/x.exe run test/stdlib/<name>.x`; all exited 0.

## Model conventions

- Strings and byte sequences are `List Nat` (`Str`), with character/byte codes as natural numbers. `cs "..."` converts a Lean ASCII string literal to that representation. In X source, `"{{"`/`"}}"` denote single literal braces, so models use codes `123`/`125`.
- `Option`/small inductive types model X `Option`/`Result` where only success/failure or a small tag matters. Integer source logic is modeled with `Nat` on the documented nonnegative domain; signed/negative branches that matter (e.g. `brk`/`sbrk`, formatting) are modeled with `Int` or explicit guards.
- Priority is given to deterministic pure helpers: parsing/formatting, table classification, bounds checks, state-free transformations and small state-machine projections. Trivial wrappers around runtime/library calls are not restated as `rfl` theorems.
- Non-structural recursive cleaners use explicit fuel (`zigProgressClearEscapesAux`), with a safety theorem that the fuel never truncates the result.
- The renderer's mutable stack is modeled as an abstract top-of-stack list with explicit push/pop lemmas rather than extracting the full mutable screen buffer.
- Table/constant-only modules are addressed explicitly below: selected small tables get machine-checked classification/example theorems, while the remaining generated declaration surfaces are recorded as ledger rationale/gaps.
- Follow-up authorized fixes were applied to the five affected `stdlib/ext/compat-zig` modules; the final section records those fixes, modeled/tested behavior, and remaining observations. No compiler-runtime or `formal/XDesign.lean` files were changed.

## Shared helper lemmas (20)

`memN_iff`, `startsWithL_iff`, `startsWithL_append`, `startsWithL_nil`, `endsWithL_iff`, `endsWithL_append`, `splitAux_nonempty`, `splitAux_no_sep`, `splitOn_no_sep`, `spanUntil_fst_not_stop`, `spanUntil_snd_stop`, `spanUntil_append_not_stop`, `nthD_oob`, `nthD_mem`, `setAt_length`, `setAt_nth_self`, `setAt_nth_ne`, `hexVal_hexChar`, `hexDecode_hexEncodeBytes`, `replicateN_length`.

Key laws: membership characterization for `memN`; prefix/suffix characterization and append laws; split pieces are nonempty and contain no separator when applicable; `spanUntil` stops exactly at the first stop code and otherwise consumes the whole input; list indexing/get/update bounds and point-update laws; hex nibble decode/encode roundtrip; replicate length.

## Coverage by module

### `zigerr` — error bundle builder/query/render

Modeled: `ErrLoc`, `ErrMsg`, `ErrBundle`, `errAddString`, `errAddMessage`, `errAddNotesMessage`, `errAddBundleNotes`, `errGetMessage`, `errGetNotes`, `errGetString`, `errHasErrors`, `errRenderLines`, `concatMapN`.

Lemmas: `concatMapN_nil`, `concatMapN_cons`, `errGetMessage_oob`, `errGetString_oob`, `errGetNotes_oob`, `errGetMessage_inbounds`, `errAddString_index`, `errAddMessage_index`, `errAddMessage_length`, `errAddRootMessage_uses_empty_location`, `errAddBundleNotes_messages`, `errAddBundleNotes_length`, `errHasErrors_iff`, `errRender_empty`, `errRender_root_message_prefix`, `errRender_notes_count`.

Key laws: out-of-range message/string/note queries are rejected; adding strings/messages extends bundles with the expected index and length; root messages use the empty location; bundle notes are appended in order and counted; rendering empty bundles is empty and renders the root message prefix plus one line per note.

### `zigmemapi` — alignment, byte swapping, repeat collapse, byte writes

Modeled: `zigMemAlignInBytes`, `zigMemAlignPointerOffset`, `zigMemIsAligned`, `zigMemBswap16`, `zigMemBswap32`, `zigMemBswap64`, `zigMemByteSwap`, `zigMemCollapseAux`, `zigMemCollapseRepeatsLen`, `zigMemWriteBytes`, `zigMemWriteInt`.

Lemmas: `zigMemAlignPointerOffset_lt`, `zigMemAlignInBytes_eq_add_offset`, `zigMemAlignInBytes_idempotent`, `zigMemIsAligned_iff`, `zigMemIsAligned_alignInBytes`, `zigMemAlignInBytes_eq_self_iff`, `zigMemAlign_examples`, `zigMemBswap_examples`, `zigMemByteSwap_other`, `zigMemCollapseAux_le_length`, `zigMemCollapseRepeatsLen_le_length`, `zigMemCollapseRepeatsLen_cons_pos`, `zigMemCollapseAux_replicate`, `zigMemCollapseRepeatsLen_replicate_succ`, `zigMemCollapseRepeatsLen_examples`, `zigMemWriteBytes_length`, `zigMemWriteInt_oob`, `zigMemWriteInt_length`, `zigMemWriteInt_examples`.

Key laws: for alignment >= 2 the pointer offset is strictly smaller than the alignment and the aligned address equals address + offset; alignment is idempotent and fixes an address iff `is_aligned` holds; byte-swap examples cover widths 2/4/8 and widths other than 2/4/8 are identity; collapsing repeated adjacent bytes yields between 1 and input length for nonempty input and 1 for a constant run; `write_int` is a no-op out of bounds, preserves data length in bounds, and little-/big-endian byte examples match the source shifts.

### `zigfmtapi` — format-string cursor helpers

Modeled: `fmtArgHasUnused`, `fmtArgNext`, `fmtParserPeek`, `fmtParserMaybe`, `fmtDigitsAux`, `fmtParserNumber`, `fmtCharIn`, `fmtParserUntil`, `fmtParserSpecifier`.

Lemmas: `fmtArgHasUnused_iff`, `fmtArgNext_some_iff`, `fmtArgNext_none_of_ge`, `fmtParserPeek_iff`, `fmtParserPeek_inbounds`, `fmtParserPeek_oob`, `fmtParserMaybe_nil`, `fmtParserMaybe_append`, `fmtParserMaybe_len`, `fmtParserMaybe_none_iff`, `fmtParserNumber_empty`, `fmtParserNumber_non_digit`, `fmtParserNumber_digit`, `fmtParserNumber_trailing_nondigit`, `fmtParserNumber_counter_pos`, `fmtCharIn_iff`, `spanUntil_fst_length`, `spanUntil_fst_append_snd`, `spanUntil_all_not_stop`, `spanUntil_cons_stop`, `fmtParserUntil_bound`, `fmtParserUntil_segment_not_stop`, `fmtParserUntil_no_stop`, `fmtParserUntil_append_no_stop`, `fmtParserSpecifier_empty`, `fmtParserSpecifier_brace`, `fmtParserSpecifier_unterminated`, `fmtParserSpecifier_non_brace`.

Key laws: unused-argument detection iff a false flag exists; cursor next/peek succeed exactly in bounds and return `none` at/after the end; optional literal matching reports none on mismatch and appends on success; decimal digit parsing consumes maximal digit runs and reports a positive counter only on success; character-set membership, segment bounds, no-stop consumption, brace/specifier acceptance and unterminated-specifier rejection are characterized.

### `zighashapi` — masking/shift and Adler-style update core

Modeled: `maskPow`, `shrLogical64`, `adlerA`, `adlerB`, `adlerUpdateAux`, `adlerUpdate`.

Lemmas: `maskPow_eq`, `shrLogical64_zero`, `shrLogical64_ge64`, `shrLogical64_bound`, `shrLogical64_small_value`, `adlerA_zero`, `adlerUpdate_nil`, `adlerUpdate_zero_empty`, `adlerUpdateAux_bounds`, `adlerUpdate_single_byte`.

Key laws: power-of-two mask evaluation, logical right shift at zero/at >= 64/bounded results/small values; Adler fields start at zero/one, empty update is identity, accumulator bounds hold over the fold, and single-byte update has the expected modular values.

### `zigheapapi` — fixed-buffer allocator and page-map helper

Modeled: `ifFixSize`, `FBState`, `fbAlloc`, `fbFree`, `fbReset`, `fbResize`, `fbOwnsPtr`, `fbOwnsSlice`, `poolCreateAux`, `pageMap`.

Lemmas: `ifFixSize_nonneg`, `ifFixSize_nonpos`, `ifFixSize_pos`, `ifFixSize_idem`, `fbAlloc_some_iff`, `fbAlloc_fail`, `fbAlloc_fields`, `fbAlloc_offset_mono`, `fbAlloc_is_last`, `fbFree_last`, `fbReset_offset`, `fbReset_idem`, `fbResize_cap_fail`, `fbResize_success`, `fbOwnsPtr_iff`, `fbOwnsSlice_iff`, `fbOwnsSlice_alloc`, `poolCreate_zero_item`, `poolCreate_exhausted`, `poolCreate_bounds`, `pageMap_neg`, `pageMap_nonneg`.

Key laws: fix-size clamping is nonnegative/idempotent and yields the requested size on the positive branch; allocation succeeds iff capacity remains and updates offset monotonically; allocation/free/reset preserve the fixed-buffer offset invariants; resize fails at capacity and succeeds in-capacity; ownership predicates characterize pointer/slice ranges and allocation ownership; pool creation rejects zero item size and exhaustion, and page mapping handles negative vs nonnegative inputs.

### `zighttpapi` — HTTP method/status/content/buffer helpers

Modeled: `httpMethodSafe`, `httpMethodIdempotent`, `httpMethodCacheable`, `httpMethodRequestHasBody`, `httpMethodResponseHasBody`, `httpStatusClass`, `httpContentEncoding`, `httpMinBufferCapacity`, `httpRedirectSubtractOne`, `httpLimitBytes`.

Lemmas: `httpMethodSafe_idempotent`, `httpMethodSafe_not_request_body`, `httpMethodCacheable_head`, `httpMethodResponseHasBody_head`, `httpMethodResponseHasBody_get`, `httpStatusClass_examples`, `httpStatusClass_mono`, `httpContentEncoding_le3`, `httpContentEncoding_known`, `httpMinBufferCapacity_pos`, `httpMinBufferCapacity_zstd`, `httpRedirectSubtractOne_le`, `httpRedirectSubtractOne_zero`, `httpRedirectSubtractOne_succ`, `httpLimitBytes_length`, `httpLimitBytes_zero`, `httpLimitBytes_identity`, `httpLimitBytes_ge`.

Key laws: safe methods are idempotent and have no request body; HEAD is cacheable and responses to HEAD/GET have body; status classes are monotone over ranges; encoding classification is bounded by 3 and known encodings map in range; minimum buffer capacity is positive and zstd-specific; redirect decrement saturates at zero and decrements positive values; limit-byte computations have the stated length/zero/identity/lower-bound behavior.

### `zigjsonapi` — JSON line/column/offset helpers

Modeled: `jsonScanLineCol`, `jsonLineColAt`, `jsonLineAt`, `jsonColumnAt`, `jsonSkipLines`, `jsonByteOffset`.

Lemmas: `jsonScanLineCol_append`, `jsonLineAt_zero`, `jsonColumnAt_zero`, `jsonLineColAt_nil`, `jsonLineAt_append_newline`, `jsonColumnAt_append_newline`, `jsonByteOffset_origin`, `jsonByteOffset_line_zero`, `jsonSkipLines_length`, `jsonByteOffset_bound`, `jsonByteOffset_line1_col`, `jsonByteOffset_examples`, `jsonByteOffset_after_first_newline`.

Key laws: scanning concatenated text composes line/column counts; zero queries are origin; appending a newline advances line and resets column; skipping lines consumes at most the input; byte offsets are bounded by text length, start at zero for origin/first line, and match concrete first-line/after-newline examples.

### `ziglogapi` — log filtering and terminal mode helpers

Modeled: `logEnabled`, `logScoped`, `logDefaultTerminalMode`, `logDefaultFileTerminal`.

Lemmas: `logEnabled_iff`, `logEnabled_refl`, `logEnabled_mono`, `logScoped_length`, `logScoped_parts`, `logDefaultTerminalMode_eq_zero_iff`, `logDefaultTerminalMode_one_iff`, `logDefaultFileTerminal_iff`.

Key laws: enabled iff level threshold is met; reflexivity and monotonicity; scoped logger construction preserves length/tags; default terminal mode zero/one iff classification; default file-terminal classification.

### `zigmachoapi` — Mach-O section field projection

Modeled: `MachOSection64`, `machoSectionField`.

Lemmas: `machoSectionField_map`, `machoSectionField_oob`, `machoSectionField_addr_indep_size`.

Key laws: field mapping selects the expected 64-bit section component, out-of-range field indices fail, and address-independent section size handling is specified.

### `zigtzapi` — time-zone flag classifiers

Modeled: `tzIsDst`, `tzIsStd`, `tzIsUt`, `tzFlagsOf`.

Lemmas: `tzIsDst_flagsOf`, `tzIsStd_flagsOf`, `tzIsUt_flagsOf`, `tzFlags_profile_examples`.

Key laws: each predicate is the iff of its corresponding flag bit in `tzFlagsOf`, and representative flag profiles classify correctly.

### `zigsrc` — source identifiers, literals, escapes, positions, build IDs, semver

Modeled: ASCII digit/identifier predicates, `memStr`, keyword/primitive name tables, `allB`, `zigIsIntName`, `zigIsKeyword`, `zigIsPrimitive`, `zigValidIdStructure`, `zigIsValidId`, `zigIsUpDir`, `zigHexValue`, `zigPad2`, `hexNatDigitsAux`/`hexNatDigits`, `zigEscapeChar`, `hexFoldAux`/`hexFoldNE`, `zigParseEscapeAt`, `zigStripUnderscores`, `digitValOpt`, `parseBaseDigitsAux`/`parseBaseDigits`, `zigParseNumberLiteral`, `zigFindLineColumn`, `countNewlines`, `zigLineDelta`, `zigBuildIdParse`/`zigBuildIdFormat`, `ZigSemVer`, `decDigitsAux`/`decDigits`, `zigSemverFormat`, `zigCmpInt`, `zigSemverOrderCore`, `ZigSemVerRange`, `zigSemverRangeIncludes`.

Lemmas: `zigIsIdentStart_implies_continue`, `zigIsAsciiDigit_implies_continue`, `zigIsAsciiDigit_iff`, `memStr_iff`, `allB_iff`, `zigIsValidId_iff`, `zigIsValidId_false_of_structure`, `zigIsValidId_empty`, `zigIsValidId_digit_start`, `zigIsValidId_prefix`, `zigIsIntName_examples`, `zigPrimitive_examples`, `zigIsUpDir_iff`, `zigIsUpDir_examples`, `zigHexValue_hexChar`, `zigHexValue_invalid`, `zigPad2_length`, `zigEscapeChar_specials`, `zigEscapeChar_printable`, `zigEscapeChar_control_low`, `hexFoldNE_empty`, `zigParseEscapeAt_end`, `zigParseEscapeAt_simple`, `zigParseEscapeAt_hex`, `zigParseEscapeAt_unicode`, `zigStripUnderscores_none`, `zigStripUnderscores_length`, `zigStripUnderscores_idem`, `zigParseNumberLiteral_examples`, `zigParseNumberLiteral_rejects`, `zigFindLineColumn_origin`, `zigFindLineColumn_newline`, `countNewlines_le_length`, `zigLineDelta_self`, `zigLineDelta_examples`, `zigLineDelta_bound`, `hexEncodeBytes_length`, `zigBuildId_roundtrip`, `zigBuildId_rejects_short`, `zigSemverFormat_basic`, `zigSemverFormat_prefix`, `append_left_cancel_nat`, `startsWithL_same_prefix_append`, `startsWithL_single_nil`, `startsWithL_single_cons_iff`, `zigSemverFormat_has_pre_iff`, `zigCmpInt_self`, `zigCmpInt_neg`, `zigSemverOrderCore_self`, `zigSemverOrderCore_small`, `zigSemverRange_unbounded`, `zigSemverRange_includes_self`, `zigSemverRange_excludes_below`, `zigSemverRange_missing_minimum`.

Key laws: exact identifier validity iff structure/predicate checks; digit-start/empty/prefix rejection; primitive/keyword/up-directory examples; hex value/nibble bounds and invalid rejection; escape parsing for simple/hex/unicode and end-of-input; underscore stripping length/idempotence and no-underscore preservation; literal parser acceptance/rejection examples; line/column tracking at origin/newline with count bounds; build-id hex roundtrip and short-input rejection; semver formatting prefix/uniqueness of `-` prerelease and semver order/range inclusion laws.

### `zigplatapi` — platform ABI mode/wait/capability/masking helpers

Modeled: POSIX mode predicates (`zigPlatSIs*`), wait-status decoders (`zigPlatW*`), capability index/mask validity, signal set membership/insertion, eBPF instruction packing, timespec conversion, byte alignment, ioctl composition, ELF class/data/gnu hash, Mach-O section/type/nlist predicates, COFF flags/alignment, AR name predicates, NT-to-Win32 path conversion, Windows FILETIME conversion, C mode predicates, monotonic clock predicate, scheduler priority bounds.

Lemmas: `zigPlatSIsDir_not_SIsReg`, `zigPlatSIsReg_not_SIsLnk`, `zigPlatMode_examples`, `zigPlatW_examples`, `zigPlatWIfSignaled_iff`, `zigPlatW_signaled_stopped_disjoint_127`, `zigPlatW_signaled_exited_disjoint_128`, `zigPlatWIfSignaled_not_exited`, `zigPlatWExitStatus_bound`, `zigPlatCapValid_iff`, `zigPlatCapValid_index`, `zigPlatCapValid_mask`, `zigPlatCap_examples`, `zigPlatSigAddSet_oob`, `zigPlatSigIsMember_oob`, `zigPlatSig_examples`, `zigPlatBpf_examples`, `zigPlatTimespec_roundtrip`, `zigPlatTimespec_remainder_bound`, `zigPlatAlignToBytes_pos`, `zigPlatAlignFromBytes_examples`, `zigPlatIoctl_examples`, `zigPlatElfClass_size_relation`, `zigPlatElfDataEndian_examples`, `zigPlatElfGnuHashAux_append`, `zigPlatElfGnuHashAux_lt`, `zigPlatElfGnuHash_examples`, `zigPlatMachoIsZerofill_iff`, `zigPlatMachoType_bound`, `zigPlatMacho_examples`, `zigPlatMachoNlistTentative_iff`, `zigPlatMachoNlist_examples`, `zigPlatMachoNlist_stab_rejected`, `zigPlatCoffIsCode_iff`, `zigPlatCoffIsComdat_iff`, `zigPlatCoff_examples`, `zigPlatCoffAlignToBytes_examples`, `zigPlatCoffSetAlignment_example`, `zigPlatArIsSymDefSorted_implies_symdef`, `zigPlatArIsSymTab64_implies_symdef`, `zigPlatAr_examples`, `zigPlatNtToWin32_examples`, `zigPlatSysTime_roundtrip`, `zigPlatSysTime_examples`, `zigPlatCIsPort_eq_CIsWht`, `zigPlatCIs_port_not_door`, `zigPlatCIs_examples`, `zigPlatIsMonotonicClock_examples`, `zigPlatSchedPriority_order`.

Key laws: mutually exclusive file-type predicates for representative modes; wait status exit bound; fixed signaled predicate iff low 7 bits are nonzero and not 127, disjoint from stopped (127) and exited (0 low bits), including status 128 and continued 65535; capability validity mask/index bounds; signal bit set membership and out-of-range guards; BPF/timespec/alignment/ioctl examples and timespec roundtrip/remainder bound; ELF class size relation, GNU hash fold append/lt; Mach-O zerofill iff, type bound, nlist predicate iff high STAB bits `0xe0`, kind bits, and bit 0 are all clear (STAB 224 rejected); COFF code/comdat iff and alignment examples; AR sorted/tab64 implications; NT path and FILETIME roundtrip/examples; C `ISPORT`/`IWHT` equality as a documented platform-exclusive alias with port-door exclusion; monotonic/scheduler priorities.

### `zigmathapi` — integer power/log/limb helpers

Modeled: `zigMathIsPowerOfTwo`, `zigMathLog2IntAux`/`zigMathLog2Int`, `zigMathLogIntAux`/`zigMathLogInt`, `zigMathMaxInt`, `zigMathMinInt`, `zigMathCalcLimbLen`, `zigMathBoolMask`, `zigMathPopCountAux`/`zigMathPopCountNat`.

Lemmas: `zigMathIsPowerOfTwo_examples`, `zigMathIsPowerOfTwo_two_pow`, `zigMathLog2Int_examples`, `zigMathLogInt_examples`, `zigMathMaxInt_examples`, `zigMathMaxInt_ge63`, `zigMathMaxInt_le63`, `zigMathMinInt_examples`, `zigMathCalcLimbLen_pos`, `zigMathCalcLimbLen_examples`, `zigMathBoolMask_examples`, `zigMathPopCountAux_le`, `zigMathPopCountNat_le`, `zigMathPopCountNat_examples`.

Key laws: power-of-two characterization/examples (including 2^k); integer logs match representative inputs; max/min signed integer boundary examples and 63-bit bound; limb length positivity; boolean mask examples; fixed `big_pop_count` counts set bits of the integer magnitude (binary population count, nonnegative for positive/negative inputs), is bounded by the input, and matches examples 0, 1, 3, 7, 8, 10, 255, and 1023. The model is fueled by `Nat.log2 n + 1`, mirroring the source's bit-length loop.

### `ziglit` — numeric literal prefix classification

Modeled: `zigLitDigitValue`, `ZigLitPrefix`, `zigLitPrefix`, `zigLitPrefixFinal`.

Lemmas: `zigLitDigitValue_examples`, `digitValOpt_lt_base`, `zigLitDigitValue_eq_of_some`, `zigLitDigitValue_lt_base`, `zigLitPrefixFinal_examples`.

Key laws: digit values accept only valid digits, are strictly below the given base, agree with the option parser, and prefix classification examples cover decimal/hex/octal/binary and malformed prefixes.

### `zigprocessapi` — argument access and environment-key validation

Modeled: `zigProcessArgsAt`, `zigProcessArgsSkip`, `zigProcessValidateEnvKey`.

Lemmas: `drop_eq_cons_nthD`, `zigProcessArgsAt_eq`, `zigProcessArgsAt_oob`, `zigProcessArgsAt_inbounds`, `zigProcessArgsSkip_le_length`, `zigProcessArgsSkip_zero`, `zigProcessArgsSkip_saturates`, `zigProcessValidateEnvKey_iff`, `zigProcessValidateEnvKey_examples`.

Key laws: argument indexing equals dropped-head lookup and rejects out-of-range indices; skipping clamps to list length, is zero on zero skip, and saturates; env keys are valid iff nonempty, non-leading-`=`, and contain no `=` (examples included).

### `zigprogress` — progress node/status/escape state helpers

Modeled: `ZigProgressNode`, `ZigProgressOptionalIndex`, `zigProgressNodeNone`, `zigProgressNodeIndexToOptional`, `zigProgressOptionalIndexUnwrap`, `zigProgressNodeSetIpcFile`, `zigProgressNodeSetIpcIndex`, `zigProgressNodeSetStatus`, `zigProgressNodeTakeIpcIndex`, `zigProgressDropEscapeParams`, `zigProgressClearEscapesAux`, `zigProgressClearEscapes`, `ZigProgressStatus`, `zigProgressStatusName`.

Lemmas: `zigProgressOptional_roundtrip`, `zigProgressOptional_absent`, `zigProgressNodeNone_spec`, `zigProgressNodeTakeIpcIndex_spec`, `zigProgressNodeSetIpcFile_spec`, `zigProgressNodeSetStatus_spec`, `zigProgressClearEscapes_examples`, `zigProgressClearEscapesAux_safe`, `zigProgressClearEscapes_id_of_safe`, `zigProgressStatusName_examples`, `zigProgressStatusName_injective`.

Key laws: optional index encode/decode roundtrip and absent sentinel; node record update/take projections; escape cleaner with fuel never consumes more than input length, agrees with the fuel-free behavior when input is escape-free/safe, and examples; status names are injective and match examples.

### `zigrender` — head-top stack and splat helpers

Modeled: `zigRenderPush`, `zigRenderPop`, `zigRenderEndsWithNewline`, `zigRenderWriteByteValue`, `zigRenderSplat`.

Lemmas: `zigRenderPopPush_stack`, `zigRenderPopPush_value`, `zigRenderEndsWithNewline_iff`, `zigRenderSplat_length`, `zigRenderSplat_examples`.

Key laws: pop after push restores the exact stack and recovers the pushed value; newline detection iff the represented output ends with `\n`; splat length and representative examples. The full mutable render buffer is not modeled.

### `zigspirv` — SPIR-V scope/memory-semantics/barrier helpers

Modeled: `ZigSpirvScope`, `zigSpirvScopeValue`, `ZigSpirvMemorySemantics`, `zigSpirvSemantics`, `zigSpirvSemanticsBits`, `zigSpirvSemanticsNone`, `ZigSpirvInstructionModel`, `zigSpirvControlBarrier`, `zigSpirvMemoryBarrier`, `zigSpirvWorkgroupBarrierSem`, `zigSpirvWorkgroupBarrier`.

Lemmas: `zigSpirvScopeValue_lt`, `zigSpirvScopeValue_injective`, `zigSpirvSemanticsBits_none`, `zigSpirvSemanticsBits_examples`, `zigSpirvControlBarrier_spec`, `zigSpirvMemoryBarrier_spec`, `zigSpirvWorkgroupBarrier_spec`.

Key laws: scope values stay below the enum cardinality and are injective; memory-semantics masks are zero for none, cover all bits, and examples give the expected combined bits; control/memory/workgroup barrier spec fields are fixed.

### `ziguniapi` — UTF-16 surrogate and UTF-8 length helpers

Modeled: `zigUniUtf16High`, `zigUniUtf16Low`, `zigUniUtf16Surrogate`, `zigUniUtf16SeqLen`, `zigUniUtf8ByteLen`.

Lemmas: `zigUniUtf16High_low_exclusive`, `zigUniUtf16High_implies_surrogate`, `zigUniUtf16Low_implies_surrogate`, `zigUniUtf16SeqLen_high`, `zigUniUtf16SeqLen_low`, `zigUniUtf16_examples`, `zigUniUtf8ByteLen_bounds`, `zigUniUtf8ByteLen_examples`.

Key laws: high/low surrogate ranges are disjoint and imply surrogate membership; sequence length is 2 for both surrogate ranges and 1 otherwise; UTF-8 byte length lies in 1..4 with boundary examples.

### `zigvalgrind` — Valgrind client request tool IDs

Modeled: `zigValgrindToolBase`, `zigValgrindIsTool`, `zigValgrindDoClientRequest`.

Lemmas: `zigValgrindToolBase_empty`, `zigValgrindToolBase_single`, `zigValgrindToolBase_examples`, `zigValgrindIsTool_examples`, `zigValgrindDoClientRequest_returns_default`.

Key laws: base encoding of tool IDs, tool-mask classification examples, and the in-process client-request fallback returns the default value.

### `zigzoir` — ZOIR range accessor

Modeled: `zigZoirRangeAt`.

Lemmas: `zigZoirRangeAt_zero`, `zigZoirRangeAt_pos`, `zigZoirRangeAt_between`, `zigZoirRangeAt_only_bounds`.

Key laws: range projection at zero/positive/in-between offsets returns bounded endpoints consistent with the start/end fields.

### `zigzonapi` — ZON identifiers/containers/multiline/codepoints

Modeled: `zigZonIsLetter`, `zigZonIsDig`, `zigZonIsBareIdent`, `joinStrsAux`, `zigZonTuple`, `zigZonStruct`, `zigZonMultilineAux`, `zigZonMultiline`, `zigZonValidCodepoint`.

Lemmas: `zigZonIsBareIdent_cons_iff`, `zigZonIsBareIdent_empty`, `zigZonIsBareIdent_examples`, `zigZonTuple_singleton`, `zigZonStruct_singleton`, `zigZonTuple_empty`, `zigZonTuple_two`, `splitOn_ne_nil`, `zigZonMultiline_no_newline`, `zigZonMultiline_starts`, `zigZonMultiline_examples`, `zigZonValidCodepoint_iff`, `zigZonValidCodepoint_examples`.

Key laws: bare identifiers are nonempty letter-start runs of letters/digits/underscore; tuple/struct wrapping examples and splitting nonempty; multiline literal prefix/no-newline behavior and examples; codepoint validity iff range/surrogate exclusion, with examples.

### `zigplan9api` — Plan 9 open-mode and brk/sbrk helpers

Modeled: `zigPlan9ReadAccess`, `zigPlan9WriteAccess`, `zigPlan9Truncate`, `zigPlan9Create`, `zigPlan9Brk`, `zigPlan9Sbrk`.

Lemmas: `zigPlan9ReadAccess_iff`, `zigPlan9WriteAccess_iff`, `zigPlan9Truncate_iff`, `zigPlan9Create_iff`, `zigPlan9_mode_examples`, `zigPlan9_read_write_mode2`, `zigPlan9Brk_negative`, `zigPlan9Brk_nonneg`, `zigPlan9Sbrk_negative`, `zigPlan9Sbrk_nonneg`.

Key laws: mode predicates are exact bit tests and representative combinations; brk/sbrk handle negative vs nonnegative addresses/offsets with the source guards.

### `ziguefiapi` — UEFI date/OEM/vendor/map/buffer/attrs helpers

Modeled: `zigUefiLeapYear`, `zigUefiDaysInMonth`, `zigUefiOemFrom`, `zigUefiOemTo`, `zigUefiVendorFrom`, `zigUefiVendorTo`, `zigUefiMapGet`, `zigUefiIteratorNext`, `zigUefiByteGet`, `zigUefiAttrsFromBits`, `zigUefiAttrsToBits`.

Lemmas: `zigUefiLeapYear_examples`, `zigUefiLeapYear_false_of_not_div4`, `zigUefiLeapYear_true_of_div400`, `zigUefiDaysInMonth_bounds`, `zigUefiDaysInMonth_examples`, `zigUefiOem_roundtrip`, `zigUefiOem_rejects_out_of_range`, `zigUefiVendor_roundtrip`, `zigUefiVendor_rejects_out_of_range`, `zigUefiMapGet_oob`, `zigUefiMapGet_inbounds`, `zigUefiIteratorNext_inbounds`, `zigUefiIteratorNext_oob`, `zigUefiByteGet_oob`, `zigUefiByteGet_inbounds`, `zigUefiAttrsFromBits_bound`, `zigUefiAttrs_examples`.

Key laws: leap-year rule and month day bounds; OEM/vendor conversions roundtrip on valid ranges and reject out-of-range values; map/iterator/byte getters guard bounds and return expected values in range; attribute bit packing is bounded and examples match.

### `zigposixapi` — syscall result and path guards

Modeled: `zigPosixSyscallResult`, `zigPosixFanotifyMarkPathOk`, `zigPosixNameToHandlePathOk`.

Lemmas: `zigPosixSyscallResult_zero`, `zigPosixSyscallResult_nonzero`, `zigPosixPathGuard_examples`, `zigPosixPathGuard_iff`.

Key laws: syscall result classification distinguishes zero success from nonzero error; path guards accept/reject according to the exact length/character conditions, with examples.

### `zigwinapi` — Windows byte/UTF-16/register/path/page/cert helpers

Modeled: `zigWinBytesAux`, `zigWinU32Bytes`, `zigWinU64Bytes`, `zigWinUtf16CodeBytes`, `zigWinUtf16FromString`, `zigWinUtf16Decode`, `zigWinUtf16At`, `zigWinBoolByte`, `zigWinSetIp`, `zigWinSetSp`, `zigWinPathFileRenameName`, `zigWinIterNext`, `zigWinPageFromProtection`, `zigWinPsAttributeType`, `zigWinAsciiLowerChar`, `zigWinAsciiLower`, `zigWinCertChainPolicy`, `zigWinCertStoreProv`.

Lemmas: `zigWinBytesAux_length`, `zigWinU32Bytes_length`, `zigWinU64Bytes_length`, `zigWinBytesAux_examples`, `zigWinUtf16FromString_length`, `zigWinUtf16_examples`, `zigWinBoolByte_examples`, `zigWinSetIp_length`, `zigWinSetIp_sets`, `zigWinSetIp_preserves`, `zigWinSetSp_length`, `zigWinSetSp_sets`, `zigWinSetRegister_examples`, `zigWinRenameName_short`, `zigWinIterNext_inbounds`, `zigWinIterNext_oob`, `zigWinPageFromProtection_bound`, `zigWinPsAttributeType_bound`, `zigWinPageProtection_examples`, `zigWinCert_examples`.

Key laws: little-endian encoders have 4/8-byte lengths; UTF-16 encoding length/examples; bool byte examples; context-register updates set the intended field, preserve other fields, and keep structure length; rename-name short/guard behavior; iterator bounds; page-protection/PS attribute bounds/examples; ASCII lower and certificate chain policy examples.

### `zigmacho` — Mach-O constants and magic swaps

Modeled/classified: `zigBswap32`, Mach-O constant masks/magic byte-swaps/section type constants.

Lemmas: `zigMacho_magic_swap`, `zigMacho_mask_identities`, `zigMacho_section_type_constants`.

Key laws: concrete 32-bit magic byte swaps, mask identity equations, and zerofill section-type classification examples.

### `zigtarget` — feature sets, parse_uint, semver, target query

Modeled: `zigTargetFeatureSetHas`, `zigTargetFeatureSetHasAll`, `zigTargetFeatureSetHasAny`, `zigTargetFeatureSetEql`, `zigTargetFeatureSetAdd`, `zigTargetFeatureSetRemove`, `zigTargetParseUintAux`, `zigTargetParseUint`, `ZigTargetSemVer` (signed `Int` components), `zigTargetSemverCompare`, `zigTargetParseSemver`, `zigTargetRangeIncludes`, `ZigTargetQueryModel`, `zigTargetQueryZigTriple`.

Lemmas: `zigTargetFeatureSetHas_iff`, `zigTargetFeatureSetHasAll_iff`, `zigTargetFeatureSetHasAny_iff`, `zigTargetFeatureSetEql_iff`, `zigTargetFeatureSetEql_duplicates`, `zigTargetFeatureSetAdd_present`, `zigTargetFeatureSetAdd_absent`, `zigTargetFeatureSetRemove_no_mem`, `zigTargetParseUintAux_neg_one_iff`, `zigTargetParseUint_neg_one_iff`, `zigTargetParseUint_ne_neg_one_of_digits`, `zigTargetParseUint_examples`, `zigTargetSemverCompare_self`, `zigTargetSemverCompare_examples`, `zigTargetParseSemver_examples`, `zigTargetRangeIncludes_unbounded`, `zigTargetRangeIncludes_examples`, `zigTargetQueryZigTriple_examples`.

Key laws: membership/all/any iff characterizations; fixed feature-set equality is iff of membership in both directions, hence symmetric, duplicate-insensitive, and examples cover `[1,1]`/`[1,2]`, `[1,1]`/`[1]`, and reordered lists; add present/absent behavior; remove avoids membership; strict `parse_uint` returns `-1` on empty input or any non-digit (including `-`, `+`, letters, spaces) and is nonnegative on all-digit input, with explicit examples (`"123"`, `"007"`, `"1a2b3"`, `"-5"`, `"+5"`, `""`); signed semver comparison handles negative invalid components, self-comparison, parse/range examples; target query triple examples. Large CPU/feature/ABI tables are not enumerated.

### `zigparse` — parser tag predicates

Modeled: `zigParseIsIdentOrLiteral`, `zigParseHasTag`, `zigParseHasTagList`, `zigParseHasAny`.

Lemmas: `zigParseIsIdentOrLiteral_iff`, `zigParseIsIdentOrLiteral_examples`, `zigParseHasTag_iff`, `zigParseHasAny_iff`, `zigParseHasAny_examples`.

Key laws: identifier-or-literal classification iff, tag membership iff, and any-of-list examples/iff. Full tokenizer/grammar is not modeled.

### `zigzig3` — protocol byte encoders, cache names, ZON/subprocess helpers

Modeled: endian byte encoders, server header/u32/u64/string messages, artifact cache sanitization, CRT basenames, ZON keep/filter/generator, shell quote/escape and subprocess command formatting.

Lemmas: `zigZig3U32Bytes_length`, `zigZig3U64Bytes_length`, `zigZig3U32Bytes_examples`, `zigZig3ServerMessageHeader_length`, `zigZig3ServerU32Message_length`, `zigZig3ServerU64Message_length`, `zigZig3ServerStringMessage_length`, `zigZig3ServerMessage_examples`, `zigZig3EmitArtifactCacheName_examples`, `zigZig3EmitArtifactCacheName_no_extension`, `zigZig3CrtBasenames_examples`, `zigZig3ZonGenGenerate_examples`, `zigZig3ZonGenGenerate_starts`, `zigZig3NeedsQuote_examples`, `zigZig3SubprocessCommandFormat_examples`.

Key laws: encoder/message lengths and concrete byte examples; artifact cache name shape/no-extension; CRT basename examples; ZON generator output starts and examples; quoting/subprocess command examples. Full compiler server/client runtime is not modeled.

### `ziglang` — option parsing, runtime safety, calling conventions

Modeled: `zigLangOptimizeFromString`, `zigLangOptimizeRuntimeSafety`, `zigLangCallingConventionC`, `zigLangCallingConventionWinapi`, `zigLangCallingConventionKernel`, `ZigLangCallConvModel`, `zigLangCallConvEql`, `zigLangCallConvWithAlign`.

Lemmas: `zigLangOptimizeFromString_examples`, `zigLangOptimizeRuntimeSafety_iff`, `zigLangCallingConvention_examples`, `zigLangCallConvEql_iff`, `zigLangCallConvWithAlign_spec`.

Key laws: optimize-mode string parsing examples, runtime-safety iff, platform calling-convention mappings/examples, callconv equality iff, and with-alignment projection.

### `zigiomore` — I/O remaining/peek helpers

Modeled: `zigIoRemaining`, `zigIoPeekByte`, `zigIoPeekArray`.

Lemmas: `zigIoRemaining_le`, `zigIoRemaining_ge`, `zigIoPeekByte_oob`, `zigIoPeekByte_inbounds`, `zigIoPeekArray_length_le_count`, `zigIoPeekArray_zero`, `zigIoPeekArray_prefix`.

Key laws: remaining bytes bounds, peek byte rejection at/after end and exact in-bounds value, peek-array length at most count and zero when count is zero, prefix preservation.

### `zigiostub` — I/O stub defaults

Modeled: `zigIoStubError`, `zigIoStubCheckCancel`, `zigIoStubOperate`.

Lemmas: `zigIoStubError_example`, `zigIoStubCheckCancel_false`, `zigIoStubOperate_identity`.

Key laws: stub error code example, cancellation check always false, and operate returns its input value unchanged. Generated failing wrappers are not modeled individually.

### `zigmisc` — architecture/align/serialization/server helpers

Modeled: `zigMuslArch`, `zigGlibcArch`, `zigMiscIntAlignment`, `zigMiscIntByteSize`, `zigMiscBinName`, `zigMiscFmtId`, `zigMiscLibcNames`, `zigMiscIsLibcLibName`, `zigMiscIsLibcxxLibName`, `zigMiscFeaturePart`, `zigMiscConcatStrMap`, `zigMiscSerializeCpu`, `zigMiscServerReadU8`, `zigMiscServerReadU32`.

Lemmas: `zigMuslGlibcArch_examples`, `zigMiscIntAlignment_bounds`, `zigMiscIntAlignment_examples`, `zigMiscIntByteSize_examples`, `zigMiscBinName_non_windows`, `zigMiscBinName_examples`, `zigMiscFmtId_examples`, `zigMiscIsLibcLibName_iff`, `zigMiscIsLibcLibName_examples`, `zigMiscIsLibcxxLibName_examples`, `zigMiscSerializeCpu_examples`, `zigMiscServerReadU8_oob`, `zigMiscServerReadU8_inbounds`, `zigMiscServerReadU32_examples`.

Key laws: musl/glibc arch mappings, integer alignment bounds/examples, byte-size examples, binary-name non-Windows behavior, fmt IDs, libc name iff/examples and libcxx examples, serialized CPU example, server u8 bounds/u32 example. Full feature-map tables are not modeled.

### `zigzir` — ZIR zero-terminated strings, slices, extra data, trackables, param names

Modeled: `zigZirTakeUntilZero`, `zigZirNullStringAt`, `zigZirSlice`, `zigZirExtraData`, `zigZirFindTrackable`, `zigZirGetParamName`.

Lemmas: `zigZirTakeUntilZero_append`, `zigZirNullStringAt_split`, `zigZirNullStringAt_examples`, `zigZirSlice_length_le`, `zigZirSlice_full_length`, `zigZirSlice_prefix`, `zigZirSlice_examples`, `zigZirExtraData_oob`, `zigZirExtraData_inbounds`, `zigZirFindTrackable_head`, `zigZirFindTrackable_not_found`, `zigZirFindTrackable_examples`, `zigZirGetParamName_no_colon`, `zigZirGetParamName_examples`.

Key laws: take-until-zero append composition; null-string split at terminator and examples; slice length <= input, full-length and prefix laws; extra-data bounds; find-trackable head hit and not-found behavior; param-name no-colon law/examples. Full ZIR instruction parser, integer reading/trimming and hash functions are not modeled.

### `ziglinuxapi` — Linux io_uring/BPF/errno helpers

Modeled: `zigLinuxCvtStatus`, `zigLinuxErrnoIsQuery`, `zigLinuxSerIso7816t`, `zigLinuxByteGet`, `zigLinuxInotifyName`, `zigLinuxCqeErr`, `zigLinuxCqeBufferId`, `zigLinuxProbeOpSupported`, `zigLinuxProbeIsSupported`, `zigLinuxSqeSetFlags`, `zigLinuxSqeLinkNext`, `zigLinuxSqeBase`, `zigLinuxSqePrep`.

Lemmas: `zigLinuxCvtStatus_zero`, `zigLinuxCvtStatus_nonzero`, `zigLinuxErrnoIsQuery_iff`, `zigLinuxSerIso7816t_bound`, `zigLinuxByteGet_oob`, `zigLinuxByteGet_inbounds`, `zigLinuxInotifyName_examples`, `zigLinuxCqeErr_bound`, `zigLinuxCqeBufferId_bound`, `zigLinuxCqe_examples`, `zigLinuxProbeOpSupported_iff`, `zigLinuxProbeOpSupported_examples`, `zigLinuxProbeIsSupported_oob`, `zigLinuxProbeIsSupported_examples`, `zigLinuxSqeSetFlags_length`, `zigLinuxSqeSetFlags_byte1`, `zigLinuxSqeSetFlags_examples`, `zigLinuxSqeLinkNext_example`, `zigLinuxSqeBase_length`, `zigLinuxSqePrep_length`, `zigLinuxSqePrep_examples`.

Key laws: status conversion zero/nonzero; errno query iff; iso7816t bound; byte access bounds; inotify/cqe/probe examples and bounds; probe-op support iff/examples; SQE flag setting preserves byte length and writes byte 1; link-next example; base template always has length 64 (supplied prefix truncated/padded with zero); fixed `sqe_prep` copies the template prefix first, then writes opcode at byte 0 and little-endian arguments at bytes 4/8/16/24, so caller bytes cannot overwrite prepared fields; resulting length is 64 and examples check fields plus preservation of untouched template bytes (1..3, 28..63). Generated io_uring/BPF wrapper matrix and actual syscall behavior are unmodeled.

### `zigllvm` — LLVM textual/data-layout helpers

Modeled: brace/join/first/rest/space-join, `zigLlvmAddrspaceFormat`/`Value`, alignment conversion/check/max/order, data-layout equality/hash/integer/float spec extraction.

Lemmas: `zigLlvmBraces_examples`, `zigLlvmJoin_examples`, `zigLlvmFirst_nil`, `zigLlvmFirst_cons`, `zigLlvmRest_examples`, `zigLlvmAddrspaceFormat_examples`, `zigLlvmAddrspaceFormat_prefix`, `zigLlvmAddrspaceValue_examples`, `zigLlvmAlignmentToByteUnits_pos`, `zigLlvmAlignmentToByteUnits_examples`, `zigLlvmAlignmentCheck_iff`, `zigLlvmAlignmentCheck_examples`, `zigLlvmAlignmentMax_ge_left`, `zigLlvmAlignmentMax_ge_right`, `zigLlvmAlignmentMax_examples`, `zigLlvmAlignmentOrder_self`, `zigLlvmAlignmentOrder_examples`, `zigLlvmDataLayoutEql_iff`, `zigLlvmDataLayoutHash_examples`, `zigLlvmDataLayoutSpec_examples`.

Key laws: brace literal examples use single braces; join/first/rest examples and nil/cons behavior; addrspace format prefix and value examples; byte-unit alignment positive/examples; alignment check iff and max lower bounds; order reflexivity; data-layout equality iff, hash/spec examples. LLVM builder state/writer and line hashing are not modeled.

### Constant-table modules with selected classification lemmas

These files contain generated platform constants (and small helpers); selected classification/table facts are machine-checked:

- **`zigemscripten`**: `zigEmscripten_poll_masks`, `zigEmscripten_log_mask`, `zigEmscripten_msg_bits` (poll event masks, log mask, message bit positions).
- **`zigwindows`**: `zigWindows_console_color_bits`, `zigWindows_startf_bits`, `zigWindows_rtl_registry_flags`, `zigWindows_winsock_af_table` (console color constants, STARTF flags, RTL registry flags, and the Winsock AF table observation including alias/out-of-range values noted below).
- **`zigplan9`**: `zigPlan9_signals_enumeration` (signals 1..20 enumerate a complete 20-entry map).
- **`ziguefi`**: `zigUefiPackageHeaderKind_examples` (package-header kind classification examples).
- **`zigwasi`**: `zigWasi_constants` (selected WASI constant values).

Unmodeled in these modules: the remaining generated constant tables, type aliases/records, and any helper bodies not named above. No full exhaustive enumeration of all generated constants is claimed except `zigPlan9_signals_enumeration`.

### Declaration/constant-only modules (explicit rationale)

The following assigned modules contain no ordinary executable pure helper bodies (or only generated declarations/records/type/constant surfaces), so they have no dedicated function semantics to prove beyond selected constants; they are covered by this ledger rationale rather than artificial `rfl` wrappers:

- **`zigelf`** — ELF constants/type declarations only; no pure functions; wave-5 audits 392 constants (8 zero names explicitly proved, 384 nonzero counted) and leaves the large nonzero list unenumerated. (Related pure ELF helpers tested in `zigplatapi`.)
- **`zigelfdecl`** — generated ELF declaration constants/records; wave-5 covers 92 six-field records, full 19-choice/112-tag table, 2 aliases, all 7 nonzero EI constants, and zero accounting.
- **`zighttpdecl`** — generated HTTP declaration constants/types; wave-5 covers 51 records, 24 constants (two nonzero auth maxima = 255, 22 zero count), and all 4 choices.
- **`ziglinux`** — large Linux ABI constant/type surface; wave-5 audits 2049 constants with all 57 zero names proved and accounting `57 + 1992`; the 1992 nonzero entries remain unenumerated. (Pure io_uring/BPF helpers are in `ziglinuxapi`.)
- **`zigmathdecl`** — math declaration constants; wave-5 covers 31 six-field records, all 5 nonzero integer constants, all 13 decimal float-string constants, and zero accounting `18 + 21 = 39`; generic/function-alias zero placeholders remain semantic zeros, not invented constants.
- **`zigmachodecl`** — generated Mach-O declarations/constants; wave-5 covers 51 six-field records, all 5 zero constants, and all 3 aliases.
- **`zigmiscdecl`** — generated miscellaneous declaration records; wave-5 covers all 100 records by arity (88 two-field + 12 message-only) and names the 12 message-only records; no constants/aliases/choices exist.
- **`zigostypes`** — large OS type/constant declaration surface; wave-5 covers 665 record arities, all 74 aliases, all 108 nonzero constants, a 225-choice index totaling 2183 tags, and 8 sample full tag tables; remaining full tag tables and 455 zero names are not individually enumerated.
- **`zigotherdecl`** — generated other-declaration constants/types; wave-5 covers 91 record arities, all 11 nonzero constants, 2 aliases, and all 4 choices/38 tags; 45 zero constants are counted but not individually named.
- **`zigpdbdecl`** — PDB declaration constants/records; wave-5 covers 31 six-field records, both zero constants, alias, and both choices.
- **`zigposixtypes`** — POSIX type/constant declarations; wave-5 covers 93 six-field records, all 12 nonzero constants, the single 14-tag choice table, and zero accounting `12 + 60 = 72`.
- **`zigprocessdecl`** — process declaration constants/types; wave-5 covers 33 six-field records, all 4 choices, the single nonzero `WINDOWSEXTENSION_MAX_LEN = 3`, and zero accounting `1 + 37 = 38`.

## Wave-5 declaration-surface completeness audit additions (55 theorems)

A source-derived inventory and table audit was added for the 18 declaration-bearing Group 2 modules. The aggregate audit list `zigDecl2Audit` records exact source counts and proves (`zigDecl2Audit_totals`, `zigDecl2Audit_rows`) 18 rows totaling:

| Module | Records | Constants | Zero | Nonzero | Aliases | Choices | Choice tags |
|---|---:|---:|---:|---:|---:|---:|---:|
| `zigmathdecl` | 31 | 39 | 21 | 18 | 0 | 0 | 0 |
| `zigotherdecl` | 91 | 56 | 45 | 11 | 2 | 4 | 38 |
| `zigpdbdecl` | 31 | 2 | 2 | 0 | 1 | 2 | 2 |
| `zigprocessdecl` | 33 | 38 | 37 | 1 | 0 | 4 | 4 |
| `zigelf` | 0 | 392 | 8 | 384 | 0 | 0 | 0 |
| `zigelfdecl` | 92 | 112 | 105 | 7 | 2 | 19 | 112 |
| `zighttpdecl` | 51 | 24 | 22 | 2 | 0 | 4 | 4 |
| `zigmachodecl` | 51 | 5 | 5 | 0 | 3 | 0 | 0 |
| `zigmiscdecl` | 100 | 0 | 0 | 0 | 0 | 0 | 0 |
| `zigposixtypes` | 93 | 72 | 60 | 12 | 0 | 1 | 14 |
| `ziglinux` | 0 | 2049 | 57 | 1992 | 0 | 0 | 0 |
| `zigostypes` | 665 | 563 | 455 | 108 | 74 | 225 | 2183 |
| `zigemscripten` | 0 | 301 | 12 | 289 | 0 | 0 | 0 |
| `zigwindows` | 0 | 204 | 6 | 198 | 0 | 0 | 0 |
| `zigmacho` | 0 | 262 | 11 | 251 | 0 | 0 | 0 |
| `zigplan9` | 0 | 26 | 1 | 25 | 0 | 0 | 0 |
| `ziguefi` | 0 | 13 | 1 | 12 | 0 | 0 | 0 |
| `zigwasi` | 0 | 6 | 1 | 5 | 0 | 0 | 0 |
| **Total** | **1238** | **4164** | **849** | **3315** | **82** | **259** | **2357** |

Additional source-derived tables/laws (all proved by kernel `decide`):

- **Math (`zigmathdecl`)**: `zigMathDeclNonzeroIntConstants` (5 nonzero integer constants with exact values and accounting `5 + 13 + 21 = 39`; `zigMathDecl_integer_constants`, `zigMathDecl_constant_accounting`, `zigMathDecl_zero_constant_count`), `zigMathDeclFloatConstants` (13 exact decimal strings; `zigMathDecl_float_constants`), and 31-record arity check `zigMathDeclRecordArities_spec` (all six-field).
- **Other (`zigotherdecl`)**: full 4-choice/38-tag `zigOtherDeclChoiceTable`, 2-alias table, 11 exact nonzero constants (`zigOtherDecl_constants`, `zigOtherDecl_constant_accounting`, `zigOtherDecl_choice_lookup`, `zigOtherDecl_alias_lookup`), 91-record arity split (33 six-field + 58 one-field) via `zigOtherDeclRecordArities_spec`.
- **PDB (`zigpdbdecl`)**: 2 aliases/2 zero constants/2 choice tags (`zigPdbDecl_constants`, choice table, arity 31 all six-field).
- **Process (`zigprocessdecl`)**: 4 choices/4 tags, single nonzero `WINDOWSEXTENSION_MAX_LEN = 3`, accounting `1 + 37 = 38`, arity 33 all six-field (`zigProcessDecl_constants`, choice lookup/table, arity).
- **ELF (`zigelf`/`zigelfdecl`)**: full 8 zero names for `zigelf` with `8 + 384 = 392` (`zigElf_zero_constants`); for `zigelfdecl` all 92 records six-field, full 19-choice/112-tag table, 2 aliases, exact 7 EI constants (`EI_NIDENT = 16`, class/data/version/osabi/abiversion/pad) and accounting `7 + 105 = 112` (`zigElfDecl_EI_constants`, `zigElfDecl_choice_lookup`).
- **HTTP (`zighttpdecl`)**: 51 six-field records, full 4-choice table, both nonzero auth max lengths = 255 and accounting `2 + 22 = 24` (`zigHttpDecl_constants`, `zigHttpDecl_choice_lookup`).
- **Mach-O (`zigmachodecl`)**: 51 six-field records, 5 zero constants, full 3-alias table (`zigMachODecl_constants`, alias table/arity).
- **Misc (`zigmiscdecl`)**: 100-record arity distribution (88 two-field `value: string, code: integer` + 12 message-only) and exact 12 message-only record names (`zigMiscDecl_record_layout`, `zigMiscDeclMessageOnlyNames`).
- **POSIX (`zigposixtypes`)**: 93 six-field records, full 72 constants split (12 exact nonzero LOCK/LOG/NAME_MAX values, `12 + 60 = 72`), full 1-choice/14-tag table (`zigPosixTypes_constants`, `zigPosixTypes_constant_accounting`, `zigPosixTypes_choice_lookup`).
- **Linux (`ziglinux`)**: exact 57 zero constant names and accounting `57 + 1992 = 2049` (`zigLinux_constant_accounting`); full 392 ELF-style Linux constant nonzero table remains intentionally unenumerated.
- **OS types (`zigostypes`)**: 665 records with arity distribution (640 six-field + 25 varied), all 74 aliases target `integer`, all 108 nonzero constants as exact `String × Int` table (including normalized `-9223372036854775808`), full 225-choice index with 2183 total tags, and 8 small/representative full tag tables (`zigOsTypes_constants`, `zigOsTypesAliasTable_spec`, `zigOsTypesRecordArities_spec`, `zigOsTypes_choice_index`, `zigOsTypesChoiceSamples_spec`, `zigOsTypesChoiceSamples_lookup`).
- **Scalar constant modules**: exact audit rows proved for `zigemscripten`, `zigwindows`, `zigmacho`, `zigplan9`, `ziguefi`, `zigwasi` inside `zigDecl2Audit_totals`/`zigDecl2Audit_rows`; existing selected classification lemmas remain.

Remaining gaps after wave-5: full record-name/schema tables for large modules are represented by arity distributions rather than per-record field name lists; large nonzero constant tables (`zigelf` 384, `ziglinux` 1992, `zigemscripten` 289, `zigwindows` 198, `zigmacho` 251 and remaining zero names in large modules) are not individually enumerated; `zigostypes` includes all 225 choice names/counts and 8 sample tag lists, not all 2183 tags; and declaration-level ABI/runtime semantics remain out of scope.


## Wave-6 table-lookup, alias, and audit laws (37 theorems)

Generic laws for the Group-2 tables: `find2?_some_mem_generic`, `find2?_some_prop`,
`find2?_eq_none_iff`, `lookupStrPair2_nil`, `lookupStrPair2_cons_hit`,
`lookupStrPair2_cons_miss`, `lookupStrPair2_some_mem`, `lookupStrPair2_none_iff`,
`lookupNatPair2_nil`, `lookupNatPair2_cons_hit`, `lookupNatPair2_cons_miss`,
`lookupNatPair2_some_mem`, `lookupChoiceTags2_nil`, `lookupChoiceTags2_cons_hit`,
`lookupChoiceTags2_cons_miss`, `lookupChoiceTags2_some_mem`, `choiceTagTotal2_nil`,
`choiceTagTotal2_cons`, `choiceTagTotal2_append`, `declChoiceTableValid2_nil`,
`declChoiceTableValid2_cons`, `declChoiceTableValid2_implies_nonempty`,
`declChoiceTableValid2_implies_nodup`, `declChoiceTableValid2_of_forall`,
`aliasTargetsAll2_nil`, `aliasTargetsAll2_cons`, `aliasTargetsAll2_implies_target`,
`aliasTargetsAll2_iff`, `aliasTargetsAll2_append`, `audit2Total_nil`,
`audit2Total_cons`, `audit2Total_append`, `Decl2Audit.wellFormed_iff`,
`zigDecl2Audit_noDupNames`, `zigDecl2Audit_lookup_zigelf`,
`zigDecl2Audit_lookup_zigostypes`, `zigDecl2Audit_wellFormed_all`.

Remaining gaps (unchanged): full enumeration of largest nonzero constant tables and
per-record field-name lists for large modules, all tags of `zigostypes` choices, and
compiler/ABI/runtime semantics.

## Source findings and follow-up fixes

Under the follow-up authorization, the concrete defects reported during the initial audit were fixed in source, modeled in the Lean file, and covered by `test/stdlib/compat_zig_fixes_test.x`:

1. **`stdlib/ext/compat-zig/zigtarget.x:2260` — fixed asymmetric duplicate feature-set equality.** `zigtarget_feature_set_eql` now checks membership in both directions (no equal-length shortcut or one-way check), so equality is symmetric and duplicate-insensitive. Model/laws: `zigTargetFeatureSetEql_iff`, `zigTargetFeatureSetEql_duplicates` (including both directions of `[1,1]` vs `[1,2]` false and `[1,1]` vs `[1]` true). Tested in `compat_zig_fixes_test`.
2. **`stdlib/ext/compat-zig/zigtarget.x:2651` — fixed `parse_uint` non-digit/minus handling.** `zigtarget_parse_uint` now returns `-1` for empty input or any character outside `'0'..'9'` (rejecting signs, letters, whitespace) and otherwise accumulates digits. Model/laws: `zigTargetParseUintAux_neg_one_iff`, `zigTargetParseUint_neg_one_iff`, `zigTargetParseUint_ne_neg_one_of_digits`, `zigTargetParseUint_examples`; semver parse examples now expose `-1` components for malformed fields. Tested in `compat_zig_fixes_test`.
3. **`stdlib/ext/compat-zig/zigplatapi.x:41` — fixed signaled-status overlap.** `w_ifsignaled` now tests low 7 bits (`status & 127`) are nonzero and not 127, excluding exited (0) and stopped/continued (127). Model/laws: `zigPlatWIfSignaled_iff`, `zigPlatW_signaled_stopped_disjoint_127`, `zigPlatW_signaled_exited_disjoint_128`, `zigPlatWIfSignaled_not_exited`. Tested in `compat_zig_fixes_test`.
4. **`stdlib/ext/compat-zig/zigplatapi.x:429` — fixed Mach-O tentative STAB check.** `macho_nlist_tentative` now also requires `(n_type & 224) == 0` (no `N_STAB` high bits) in addition to kind bits `14` and bit `1` being clear. Model/laws: `zigPlatMachoNlistTentative_iff`, `zigPlatMachoNlist_examples`, `zigPlatMachoNlist_stab_rejected` (`n_type = 224` rejected). Tested in `compat_zig_fixes_test`.
5. **`stdlib/ext/compat-zig/zigplatapi.x:560,565` — `c_is_port` vs `c_is_wht` reviewed; documented platform alias.** Upstream Zig 0.17.1 `std.c` defines `ISPORT`/`IFPORT` only for illumos and `IWHT`/`IFWHT` only for BSD/macOS, both with numeric type bits `0o160000 = 57344`; they are platform-exclusive aliases, so no mode-only numeric distinction exists (the previous duplicate was not an incorrect split for a single mode). Source now documents this and has `c_is_wht` delegate to `c_is_port`; model/laws retain `zigPlatCIsPort_eq_CIsWht` as the intentional alias equality and `zigPlatCIs_port_not_door` as the type-mask exclusion. Tested in `compat_zig_fixes_test`.
6. **`stdlib/ext/compat-zig/zigmathapi.x:250` — fixed `big_pop_count` to binary population count.** It now takes `bigint_abs(value)`, iterates `bigint_bit` over `bigint_bit_length` set-bit positions, and returns a nonnegative bit count instead of counting decimal `'1'` characters (and negating for negatives). Model/laws: `zigMathPopCountAux`/`zigMathPopCountNat` with `zigMathPopCountAux_le`, `zigMathPopCountNat_le`, `zigMathPopCountNat_examples` (including 0, 1, 3, 7, 8, 10, 255, 1023). Regression test also checks larger values such as 1111 and `2^100 + 5`, and negative `-7`.
7. **`stdlib/ext/compat-zig/ziglinuxapi.x:83` — fixed `sqe_prep` overwrite order.** `ziglinuxapi_sqe_prep` now copies the caller-supplied 64-byte template prefix before writing opcode/a1/a2/a3/a4, so prepared fields are not clobbered while untouched template bytes remain. Model/laws: `zigLinuxSqeBase`, `zigLinuxSqePrep`, `zigLinuxSqeBase_length`, `zigLinuxSqePrep_length`, `zigLinuxSqePrep_examples`; regression test exercises `sqe_prep_nop` with a 64-byte template and checks both written fields and preserved bytes.
8. **`stdlib/ext/compat-zig/zigmathdecl.x:297-325` — restored scalar mathematical constants; generic aliases left unguessed.** `DEG_PER_RAD`, `E`, `LN10`, `LN2`, `LOG10E`, `LOG2E`, `PHI`, `PI`, `RAD_PER_DEG`, `SQRT1_2`, `SQRT2`, `TAU`, and `TWO_SQRTPI` were restored to their scalar values (matched against Zig 0.17.1 `std/math.zig` and the core math constants) and are checked by `compat_zig_fixes_test` via `testing.close_enough`. Names such as `FLOATEPS`, `FLOATEPSAT`, `FLOATEXPONENTBITS/MAX/MIN`, `FLOATFRACTIONALBITS`, `FLOATMANTISSABITS`, `FLOATMAX`, `FLOATMIN`, `FLOATTRUEMIN`, `INF`, `NAN`, `SNAN`, and `LONG_DOUBLE` remain zero placeholders: in upstream Zig these are generic functions/namespaces (e.g. `float.floatEps(T)`, `float.inf(T)`) rather than single scalar constants, so no single numeric literal can be faithfully inferred. They were not guessed and are not asserted as semantic constants.

Remaining source observations (not changed in this follow-up):

9. **`stdlib/ext/compat-zig/zigwindows.x:84-101` — Winsock address-family table aliases/out-of-range values.** `AF_IPX = AF_NS = 6`, `AF_MAX = 29 = AF_TCNPROCESS`, and `AF_HYPERV = 34 > AF_MAX`; recorded in `zigWindows_winsock_af_table` (legacy table observation, not separately asserted as a bug).
10. **`stdlib/ext/compat-zig/zigotherdecl.x` and `zighttpdecl.x` — many zero-valued placeholder declarations.** Observed spot checks (`ZIGOTHERDECL_*`, HTTP declaration entries); these generated declaration surfaces are not treated as genuine semantic constants.

## Honest unmodeled gaps

- **`zigerr`**: full renderer formatting/colors/location formatting and mutation of external error state; only bundle construction/query/line-shape core is modeled.
- **`zigmemapi`**: list operations delegate to `lists.*` runtime and are not separately formalized; `read_int`, varint encode/decode, string trimming/splitting/search delegates, contained-at-least, rotate/reverse/window, all-equal, and `find_max`/`find_min` are not modeled. Alignment/byte-swap/write models cover nonnegative `Nat` domains; negative signed values are out of model.
- **`zigfmtapi`**: full format-string output generation, argument naming/index error text and `fmt` parser beyond cursor/specifier helpers; only core cursor/number/until/specifier behavior is modeled.
- **`zighashapi`**: full hash algorithms and multi-limb update; only mask/shift/Adler core bounds and single-byte examples are modeled.
- **`zigheapapi`**: actual pointer arithmetic, alignment edge cases, concurrency/allocation failure payloads and pool item initialization details are abstracted; only offset/capacity/ownership projections are modeled.
- **`zighttpapi`**: full header parsing/formatting, method string mapping and response assembly; only classification/limit/redirect arithmetic helpers are modeled.
- **`zigjsonapi`**: full JSON scanner/parser, UTF-8/escape handling and error positions beyond line/column/byte-offset helper core are not modeled.
- **`ziglogapi`**: actual output sinks, timestamps, formatting and scope stack runtime are not modeled.
- **`zigmachoapi`**: full Mach-O loader/field serialization is not modeled.
- **`zigtzapi`**: timezone database/file parsing and environment lookup are not modeled.
- **`zigsrc`**: full lexer/tokenizer, number conversion to machine floats/overflow behavior, all keywords/primitives exhaustive membership, full semver pre-release/build parsing and range intersection are not modeled; only listed pure helpers and examples/laws.
- **`zigplatapi`**: generated platform ioctl/struct layouts and many wrappers; only selected pure predicates/encodings are modeled, with fixed wait/STAB predicates and the documented C port/wht alias captured.
- **`zigmathapi`**: floating-point operations, gcd/approx/div/trig/degrees/order and arbitrary-precision arithmetic are not modeled; only integer/log/limb/mask/binary-popcount core is modeled (popcount of `BigInt` magnitude via `Nat`). `log2`/`log` models use explicit fuel.
- **`ziglit`**: full literal lexer/suffix handling and overflow checks are not modeled.
- **`zigprocessapi`**: actual process spawning/environment runtime is not modeled.
- **`zigprogress`**: full progress rendering/animation and external IPC/thread state are not modeled; escape cleaner is fueled and proved safe.
- **`zigrender`**: full mutable render state, color/screen handling, wrapping and event loop are not modeled.
- **`zigspirv`**: complete SPIR-V instruction encoding/decoding and module validation are not modeled.
- **`ziguniapi`**: actual UTF-8/UTF-16 conversion codecs (only length/surrogate predicates and examples) are not modeled.
- **`zigvalgrind`**: architecture-specific client-request instruction sequences are not modeled.
- **`zigzoir`**: full ZOIR data layout/aggregate access is not modeled.
- **`zigzonapi`**: full ZON parser, string escapes, numeric/bool/null formatting and multiline indentation are not modeled.
- **`zigplan9api`**: Plan 9 syscall runtime and full stat/flag surface are not modeled.
- **`ziguefiapi`**: full UEFI protocol tables, GUID parsing and bulk iteration are not modeled; only small conversion/guard helpers.
- **`zigposixapi`**: raw syscall dispatch and actual file-handle operations are not modeled.
- **`zigwinapi`**: Win32 API calls, actual UTF-16 decoding details beyond modeled length/bytes, registry/process/certificate runtime behavior and full policy structs are not modeled.
- **`zigmacho`**: only constants/magic byte-swaps and section-type classification are modeled, not Mach-O parsing.
- **`zigtarget`**: full CPU model/feature/ABI tables, target triple parser, object format, optimization/feature queries and exhaustive semver grammar are not modeled; fixed strict `parse_uint` behavior and symmetric feature-set equality are modeled.
- **`zigparse`**: full Zig parser/tokenizer, AST and tag tables are not modeled.
- **`zigzig3`**: compiler server protocol runtime, artifact cache filesystem, package/SDK/libc resolution and general shell escaping are not modeled beyond listed helpers.
- **`ziglang`**: full compiler options, calling-convention table exhaustiveness and target ABI interactions are not modeled.
- **`zigiomore`**: full I/O reader state machine, buffering and runtime effects are not modeled.
- **`zigiostub`**: generated I/O stub method matrix is not modeled individually.
- **`zigmisc`**: full feature-set maps, CPU serialization grammar, libc/libcxx name tables and host server process integration are not modeled.
- **`zigzir`**: full ZIR encoding/parsing, integer decoding, trimming and FNV/extra-data hashing are not modeled.
- **`ziglinuxapi`**: generated io_uring/BPF/flag wrapper matrix, actual syscall behavior, full SQE semantics beyond the modeled base/prep overlays, and most ioctl/errno tables are not modeled.
- **`zigllvm`**: LLVM builder/writer state, instruction/module printing, line hashing and full data-layout grammar are not modeled.
- **Constant/declaration modules** (`zigelf`, `zigelfdecl`, `zigemscripten`, `zighttpdecl`, `ziglinux`, `zigmathdecl`, `zigmachodecl`, `zigmiscdecl`, `zigostypes`, `zigotherdecl`, `zigpdbdecl`, `zigplan9`, `zigposixtypes`, `zigprocessdecl`, `ziguefi`, `zigwasi`, `zigwindows`): wave-5 adds source-derived `zigDecl2Audit` rows and exact aggregate/accounting theorems, full choices/aliases for the smaller declaration surfaces, full nonzero constant tables for math/other/pdb/process/elfdecl/http/posix/ostypes, full zero-name tables for `zigelf` and `ziglinux`, and record arity distributions for all record-bearing modules. Remaining gaps are explicit: individual enumeration of the largest nonzero constant tables (`zigelf`, `ziglinux`, `zigemscripten`, `zigwindows`, `zigmacho`), all 455 zero names of `zigostypes`, full tag lists for most `zigostypes` choices (index and 8 samples only), and full per-record field-name/schema tables for large modules; generic placeholder/generic entries are intentionally not asserted as invented semantic facts.
