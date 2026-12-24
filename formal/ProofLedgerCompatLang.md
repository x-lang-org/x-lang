# X Stdlib CompatLang — Lean 4 Proof Ledger

This ledger documents `formal/XDesign/StdlibCompatLang.lean` (namespace
`XDesign.Stdlib.CompatLang`), a new Lean 4.37.1 model/proof file for deterministic
pure helpers in the assigned C-compatibility and core-language modules:

- `stdlib/ext/compat-c/{catomic,cerrno,cfloat,cinttypes,ciso646,clocale,cmath}.x`

- `stdlib/ext/compat-c/{csetjmp,csignal,cstddef,cstdio,cstdlib,cstdver,cthreads,cwchar,fenv,fenvx,stdint}.x`

- `stdlib/core/lang/{limits,parse,cmp,doccomment,doclink,error3x,errorx,intr3x,intrinsics,memx,miscx,panicx,ptrx,testing,testing_ext}.x`

- leftover `stdlib/core/data/{hashif,jsonio}.x`

The file imports Lean core `Init` only: no Mathlib, no `sorry`, no `admit`,
no custom axioms, and no `native_decide`. Existing ledgers (`ProofLedgerFormats.md`,
`ProofLedgerStrings.md`, `ProofLedgerSerialization.md`, `StdlibProofs.md`, etc.)
remain the reference for already-covered numeric parsing/format and FNV/JSON
core proofs; this file models the complement and the remaining pure helpers.

## Verification

Command used (run from `formal/`):

```bash
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibCompatLang.lean
```

Result: **exit 0, no errors** (only harmless Lean core warnings for
deprecated `if_pos`/`if_neg`/`if_true`/`if_false` and unused simp arguments).
No `lake build` or build-root edit was performed. The file contains **1350 top-level
theorems** (including helper lemmas), counted by `grep -c '^theorem '`. Every
assigned module has a model section below. Wave-6 added 140 theorems covering
the compat-c pure helpers (cmath/cstdio/cwchar/fenv/cstdlib/cinttypes/cthreads/
clocale/csetjmp/catomic/stdint) and core-language helpers (parse/cmp/doccomment/
doclink/intr/intrinsics/memx/miscx/panicx/ptrx/testing/hashif/jsonio).

## Axiom audit

A full temporary `#print axioms` run over all 1148 theorem names present at an
earlier pass reported:

- 396 theorems depend on no axioms;
- 323 depend only on `[propext]`;
- 102 depend only on `[propext, Classical.choice]`;
- 18 depend only on `[propext, Quot.sound]`;
- 309 depend only on `[propext, Classical.choice, Quot.sound]`.

No theorem in that sweep depended on `sorryAx`, `Lean.ofReduceBool`,
`native_decide`, or any custom axiom. The temporary audit copy was removed.
Subsequent passes added 62 theorems (8 residual-pass theorems in cwchar/jsonio,
plus 54 wave-3 sync theorems: 8 cmath message/helper theorems, 3 cwchar
continuation/stateless-wrapper theorems, 5 panicx delegation theorems, 25 ptrx
drop-in-place/write/copy/unchecked/NonNull theorems, and 13 jsonio
next-nonspace/hex/parse-hex4 theorems). Those 62 are ordinary kernel proofs in
the same file; the file recompiles exit 0 with no `sorry`/`admit`/custom axioms
and no `native_decide`, but the `#print axioms` breakdown was not recomputed for
them.

## Modeling conventions

- Strings/characters are `List Char` (`docStr s = s.toList` for literals); bytes/code units are `List Nat`; slices use `List.take`/`drop`; mutable state is functional.
- Runtime traps use `None`, `Except`, or explicit result records; `Result.ok/error` branches become `Option`/`Except`/local inductive result types.
- Side-effectful/external operations (time, OS, filesystem, allocation, runtime float parse, GC stats, environment, callbacks) are parameterized or abstracted at their pure contract boundary; those gaps are listed per module below.
- Platform/compiler intrinsics, real pointer provenance/aliasing, and real concurrency/I/O are intentionally outside the pure model.

## Coverage by module

### Shared helpers

Source scope: generic helpers `orFirst` (first nonzero element) and `cmpLex` (lexicographic integer-list comparison) used by later modules.

Modeled definitions/records/constants (2): `orFirst`, `cmpLex`

Theorem names (7): `orFirst_nil`, `orFirst_cons_eq_zero`, `orFirst_cons_ne`, `orFirst_eq_zero_iff`, `orFirst_mem`, `cmpLex_self`, `cmpLex_nil_left`

Key laws: nil/cons equations for `orFirst`, zero iff all elements equal zero, membership when nonzero; `cmpLex` self comparison and nil-left shape.

Gaps / simplifications: standalone helper lemmas, not a source module. Lexicographic comparison is modelled on `List Nat`; general element order is not.

### `catomic.x`

Source scope: `catomic_is_lock_free`, `catomic_kill_dependency`.

Modeled definitions/records/constants (2): `catomicIsLockFree`, `catomicKillDependency`

Theorem names (3): `catomicIsLockFree_true`, `catomicKillDependency_id`, `catomicKillDependency_injective`

Key laws: `catomicIsLockFree` is always `true`; `catomicKillDependency` is the identity and hence injective. Both are definitional (`catomicIsLockFree_true`, `catomicKillDependency_id`, `catomicKillDependency_injective`).

Gaps / simplifications: actual atomic objects, load/store orderings, compare-exchange and fences are not modelled.

### `cerrno.x`

Source scope: errno code constants (`CERRNO_*`), `ErrKind`, `cerrnoFromKind` / `cerrnoToKind`, and per-thread errno cell (`lookupCell`, `errnoSetCell`, `errnoGet`, `errnoSetFromError`).

Modeled definitions/records/constants (25): `ErrKind`, `CERRNO_EOK`, `CERRNO_EPERM`, `CERRNO_ENOENT`, `CERRNO_EIO`, `CERRNO_EBADF`, `CERRNO_EAGAIN`, `CERRNO_ENOMEM`, `CERRNO_EACCES`, `CERRNO_EEXIST`, `CERRNO_EINVAL`, `CERRNO_ENOSPC`, `CERRNO_EPIPE`, `CERRNO_EDOM`, `CERRNO_ERANGE`, `CERRNO_EILSEQ`, `CERRNO_E2BIG`, `CERRNO_EXDEV`, `CERRNO_EOVERFLOW`, `cerrnoFromKind`, `cerrnoToKind`, `lookupCell`, `errnoSetCell`, `errnoGet`, `errnoSetFromError`

Theorem names (11): `cerrnoFromKind_codes`, `cerrnoToKind_fromKind_roundtrip`, `cerrnoToKind_fromKind_normalized`, `cerrnoToKind_unknown`, `lookupCell_set_same`, `lookupCell_set_other`, `errnoGet_set_same`, `errnoGet_set_other`, `errnoGet_empty`, `errnoSetFromError_ok`, `errnoSetFromError_error`

Key laws: kind-to-code mapping and normalized round-trip for the twelve error kinds, unknown codes map to `other`; cell set/get same and other keys, empty-cell default zero, and error-to-errno mapping for ok/error results.

Gaps / simplifications: OS-specific numeric errno values beyond the selected constants, real thread-local storage, and errno preservation around runtime calls are not modelled.

### `cfloat.x`

Source scope: C `<float.h>` NaN sentinel constants and accessor wrappers.

Modeled definitions/records/constants (8): `CFLOAT_SNAN_BITS`, `CFLOAT_NAN_BITS`, `cfloatIsSnanBits`, `cfloatSnan`, `cfloatNan`, `cfloatFltSnan`, `cfloatDblSnan`, `cfloatLdblSnan`

Theorem names (7): `cfloat_snan_bits_true`, `cfloat_nan_bits_not_snan`, `cfloat_snan_nan_distinct`, `cfloat_snan_bits_hex`, `cfloat_nan_bits_hex`, `cfloat_nan_quiet_bit_set`, `cfloat_getters_same_snan`

Key laws: signalling-NaN sentinel bit pattern checks, quiet-NaN distinctness, SNAN/NAN bit encodings, quiet bit set, and all getter wrappers equal the SNAN sentinel.

Gaps / simplifications: IEEE-754 values, NaN payload propagation, infinities, and all other `<float.h>` macros are not modelled.

### `cinttypes.x`

Source scope: `INTEGER_MIN_C`, `INTEGER_MAX_C`, truncating `cDivMod`, and `PRI*`/`SCN*` format-fragment lookup (`cinttypesPriFrag`, `cinttypesScnFrag`, `cinttypesFamilyChar`).

Modeled definitions/records/constants (6): `INTEGER_MIN_C`, `INTEGER_MAX_C`, `cDivMod`, `cinttypesPriFrag`, `cinttypesScnFrag`, `cinttypesFamilyChar`

Theorem names (9): `cDivMod_zero_denom`, `cDivMod_min_neg_one`, `cDivMod_spec`, `cDivMod_examples`, `cinttypes_pri_scn_agree`, `cinttypes_pri_accepts`, `cinttypes_pri_rejects`, `cinttypes_family_wrappers`, `cinttypes_family_supported_list`

Key laws: division/remainder specs and zero-denominator / `MIN / -1` edge cases with concrete examples; PRI and SCN fragments agree per family; accepts all documented size families and rejects unknown names/details; family-char mapping.

Gaps / simplifications: printf/scanf execution, platform-specific format spellings beyond the modelled fragments, and all other `<inttypes.h>` helpers are not modelled.

### `ciso646.x`

Source scope: C `<iso646.h>` alternative spelling characters and bitwise helpers on `BitVec 64`.

Modeled definitions/records/constants (8): `cisBitAnd`, `cisBitOr`, `cisBitXor`, `cisCompl`, `cisNotEq`, `cisAndEq`, `cisOrEq`, `cisXorEq`

Theorem names (11): `cisBitAnd_comm`, `cisBitOr_comm`, `cisBitXor_comm`, `cisCompl_compl`, `cisDeMorgan_and`, `cisAndEq_spec`, `cisOrEq_spec`, `cisXorEq_spec`, `cisNotEq_iff`, `cisNotEq_refl`, `cisBitOp_examples`

Key laws: commutativity of `&`, `|`, `^`, double complement, De Morgan laws, assignment-slot specs, and concrete bit examples.

Gaps / simplifications: C preprocessor macro substitution and C integer widths other than 64 bits are not modelled.

### `clocale.x`

Source scope: `clocale_valid_category`, `clocale_is_supported`, `clocale_setlocale`, `Lconv` and `clocale_localeconv`.

Modeled definitions/records/constants (5): `clocaleIsSupported`, `clocaleValidCategory`, `clocaleSetlocale`, `Lconv`, `clocaleLocaleconv`

Theorem names (11): `clocaleIsSupported_iff`, `clocaleSupported_accepts`, `clocaleSupported_rejects`, `clocaleValidCategory_iff`, `clocaleValidCategory_examples`, `clocaleSetlocale_bad_category`, `clocaleSetlocale_query`, `clocaleSetlocale_empty_name`, `clocaleSetlocale_supported`, `clocaleSetlocale_unsupported`, `clocaleLocaleconv_values`

Key laws: valid locale categories are 0..5; `setlocale` rejects invalid categories, returns the `"C"` locale for queries/empty/unsupported-name policy; `Lconv` field accessors and examples.

Gaps / simplifications: actual locale database, OS setlocale state, thread-safety, decimal/thousands formatting, and non-C locales are abstracted.

### `cmath.x`

Source scope: C23 `<math.h>` classification, rounding-operation enumeration, effective mantissa bits, width/range checking, signed-from-unsigned conversion, fromfp model and inexact flag.

Modeled definitions/records/constants (17): `CFloatShape`, `cmathFpclassify`, `RoundOp`, `cmathRoundOp`, `cmathEffectiveBits`, `cmathWidthInRangeInt`, `CFpErr`, `cmathSignedFromUnsigned`, `cmathFromfpModel`, `cmathInexactFlag`, `cmathStr`, `cmathFromfpErrorMessage`, `cmathFromfpNotFiniteMessage`, `cmathFromfpLabel`, `cmathFromfpxLabel`, `cmathUfromfpLabel`, `cmathUfromfpxLabel`

Theorem names (34): `cmathFpclassify_nan_priority`, `cmathFpclassify_nan_iff`, `cmathFpclassify_inf_iff`, `cmathFpclassify_zero_iff`, `cmathFpclassify_subnormal_iff`, `cmathFpclassify_normal_iff`, `cmathFpclassify_range`, `cmathRoundOp_examples`, `cmathRoundOp_invalid`, `cmathRoundOp_roundEven_iff`, `cmathEffectiveBits_clamps`, `cmathEffectiveBits_le_64`, `cmathWidthInRange_unsigned_full`, `cmathWidthInRange_signed_full`, `cmathWidthInRangeInt_zero_unsigned`, `cmathWidthInRange_examples`, `cmathWidthInRange_unsigned_zero`, `cmathInexactFlag_iff`, `cmathFromfpModel_neg_width`, `cmathFromfpModel_unsigned_neg`, `cmathFromfpModel_unsigned_zero`, `cmathFromfpModel_signed_small`, `cmathFromfpModel_unsigned_high`, `cmathFromfpModel_unsigned_high_range`, `cmathFromfpModel_out_of_range`, `cmathFromfpModel_unsigned_2p63`, `list_append_ne_of_ne`, `cmath_fromfp_error_message_prefix`, `cmath_fromfp_not_finite_message_prefix`, `cmath_fromfp_unsigned_negative_message`, `cmath_fromfp_negative_width_message`, `cmath_fromfp_out_of_width_message`, `cmath_fromfp_message_distinct`, `cmath_fromfp_label_examples`

Key laws: `cmathFpclassify` priority/iff/range and concrete classes; `cmathRoundOp` mapping; `cmathEffectiveBits` and width-in-range bounds; `cmathSignedFromUnsigned`; `cmathFromfpModel` error routing for negative width/unsigned/width overflow and `cmathInexactFlag` exactness conjunct.

Gaps / simplifications: IEEE-754 float arithmetic, NaN payloads/signed zero, actual rounding, transcendental functions, errno/fenv interaction, and runtime `_runtime_*` calls are not modelled. The model abstracts the rounded result as an `Int`. The residual pass corrected the unsigned fromfp rejection message to say `"rounded value is negative"` (zero is accepted); error message text is not part of the Lean `CFpErr` model, only the error route.

### `csetjmp.x`

Source scope: `JmpSignal`, `JmpBuf`, `csetjmp_next_id`, `csetjmp_handle_signal` and normal-result helper.

Modeled definitions/records/constants (5): `JmpSignal`, `JmpBuf`, `csetjmpNextId`, `csetjmpHandleSignal`, `csetjmpNormalResult`

Theorem names (7): `csetjmpNextId_increments`, `csetjmpNextId_sequence_distinct`, `csetjmpHandleSignal_value`, `csetjmpHandleSignal_zero`, `csetjmpHandleSignal_wrong_target`, `csetjmpHandleSignal_wrong_thread`, `csetjmpNormalResult_zero`

Key laws: fresh jump-buffer ids increment; signal handling produces normal/error outcomes; buffer field accessors.

Gaps / simplifications: stack unwinding, register restoration, platform ABI layout, and real non-local control flow are not modelled.

### `csignal.x`

Source scope: C `<signal.h>` `SIG_ERR` sentinel and `csignal_sig_err`.

Modeled definitions/records/constants (2): `CSIGNAL_SIG_ERR`, `csignalSigErr`

Theorem names (2): `csignal_sig_err_constant`, `csignal_sig_err_failure`

Key laws: sentinel value and wrapper equality/example.

Gaps / simplifications: signal handlers, masks, installation, delivery and asynchronous effects are not modelled.

### `cstddef.x`

Source scope: byte layout/alignment helpers: `isPow2Nat`, `alignUpNat`, `offsetof` loop, layout-size loop, `alignas`, and max-align/version constants.

Modeled definitions/records/constants (10): `isPow2Nat`, `alignUpNat`, `cstddefOffsetofLoop`, `cstddefOffsetof`, `cstddefLayoutLoop`, `cstddefLayoutSize`, `cstddefAlignas`, `CSTDDEF_MAX_ALIGN_SIZE`, `CSTDDEF_MAX_ALIGNMENT`, `CSTDDEF_VERSION`

Theorem names (13): `isPow2Nat_examples`, `isPow2Nat_iff`, `alignUpNat_pow2_aligned`, `cstddefOffsetof_bad_index`, `cstddefOffsetof_length_mismatch`, `cstddefOffsetof_examples`, `cstddefLayoutSize_length_mismatch`, `cstddefLayoutSize_empty`, `cstddefLayoutSize_examples`, `cstddefLayoutSize_aligned_example`, `cstddefAlignas_iff`, `cstddefAlignas_examples`, `cstddef_alignof_constants`

Key laws: power-of-two alignment and align-up bounds, offset/layout loop results and examples, alignment saturation, and max-align/version constant values.

Gaps / simplifications: compiler `sizeof`/`alignof`/`offsetof`, ABI padding details, bit-fields, and platform-dependent type sizes are not modelled.

### `cstdver.x`

Source scope: C23 feature-test/version constants and `cstdver_header_version` / native-endian helper.

Modeled definitions/records/constants (5): `CSTDVER_VERSION`, `CSTDVER_LIB_EXT1`, `CSTDVER_WANT_LIB_EXT1`, `cstdverHeaderVersion`, `cstdverEndianNative`

Theorem names (3): `cstdverHeaderVersion_accepts`, `cstdver_constants`, `cstdverEndianNative_examples`

Key laws: constant values and header-version/endian model examples.

Gaps / simplifications: real platform/compiler version detection and target endianness are abstracted.

### `fenv.x`

Source scope: platform exception-mask and rounding-mode translations (`fenvToPlatformExcept`, `fenvFromPlatformExcept`, `fenvToPlatformRound`, `fenvFromPlatformRound`), decimal rounding conversion, and wanted-flag mask.

Modeled definitions/records/constants (23): `FenvPlat`, `FENV_ALL_EXCEPT`, `FENV_INVALID`, `FENV_DIVBYZERO`, `FENV_OVERFLOW`, `FENV_UNDERFLOW`, `FENV_INEXACT`, `FENV_TONEAREST`, `FENV_DOWNWARD`, `FENV_UPWARD`, `FENV_TOWARDZERO`, `FENV_DEC_TONEAREST`, `FENV_DEC_DOWNWARD`, `FENV_DEC_TOWARDZERO`, `FENV_DEC_UPWARD`, `fenvBit`, `fenvToPlatformExcept`, `fenvFromPlatformExcept`, `fenvToPlatformRound`, `fenvFromPlatformRound`, `fenvDecimalToRound`, `fenvRoundToDecimal`, `fenvWantedFlag`

Theorem names (16): `fenv_exception_constants`, `fenv_all_except_matches_named_flags`, `fenvExcept_roundtrip_nonwindows`, `fenvExcept_windows_examples`, `fenvExcept_windows_all_quirk`, `fenvExcept_nonwindows_examples`, `fenvRound_to_platform_examples`, `fenvRound_roundtrip`, `fenvRound_invalid_mode`, `fenvFromPlatformRound_unknown_examples`, `fenvDecimal_roundtrip`, `fenvDecimal_invalid`, `fenvRoundToDecimal_default`, `fenvWantedFlag_examples`, `fenvWantedFlag_le_mask`, `fenv_test_except_flag_examples`

Key laws: `FENV_ALL_EXCEPT = 61` equals the OR of the five named flags (`INVALID|DIVBYZERO|OVERFLOW|UNDERFLOW|INEXACT`); platform-specific exception mappings for Unix x86/arm64 and Windows; non-Windows masking by `FENV_ALL_EXCEPT`; Windows bit-reversal round-trip preserves all defined flags (bit 2 is no longer part of the mask); unknown platform rounding modes returned unchanged; decimal-mode mapping; flag-mask helper examples.

Gaps / simplifications: Actual FPU environment get/set, OS platform detection, and hardware rounding are not modelled. `FENV_ALL_EXCEPT = 61` exactly matches the defined flag set; the Windows round-trip no longer has an unused-bit loss. `fenv_from_platform_round` still passes through unknown nonzero platform rounding codes unchanged, and runtime platform detection is abstracted.

### `fenvx.x`

Source scope: `fenvx` ties-away rounding constants and `fenvxRoundOp` / `fenvxIsTiesAway`.

Modeled definitions/records/constants (8): `FenvxOp`, `FENVX_TONEARESTFROMZERO`, `FENVX_DOWNWARD`, `FENVX_TONEAREST`, `FENVX_UPWARD`, `FENVX_TOWARDZERO`, `fenvxRoundOp`, `fenvxIsTiesAway`

Theorem names (4): `fenvxRoundOp_examples`, `fenvxIsTiesAway_iff`, `fenvxIsTiesAway_unique_op`, `fenvx_round_modes_distinct`

Key laws: operation constants, rounding-mode mapping, and ties-away predicate examples.

Gaps / simplifications: actual float rounding and fenv integration are not modelled.

### `stdint.x`

Source scope: fixed-width signed/unsigned integer name wrappers and `STDINT_VERSION`.

Modeled definitions/records/constants (11): `stdintInt8`, `stdintInt16`, `stdintInt32`, `stdintInt64`, `stdintUint8`, `stdintUint16`, `stdintUint32`, `stdintUint64`, `stdintIntmax`, `stdintUintmax`, `STDINT_VERSION`

Theorem names (3): `stdint_conversions_identity`, `stdint_uint8_no_truncation`, `stdint_version`

Key laws: pass-through conversion identities and version constant (3 theorems).

Gaps / simplifications: target integer widths/limits, overflow semantics, and platform typedefs are not modelled; integer limits live in `limits.x`.

### `cthreads.x`

Source scope: `cthreads_thrd_equal`, sleep status classifier, TSS key/entry model (`TssEntry`, lookup/set/deactivate/get), max TSS keys, and mutex-kind validation.

Modeled definitions/records/constants (11): `cthreadsThrdEqual`, `cthreadsSleepStatus`, `cthreadsSleepTotalNanoseconds`, `CTHREADS_MAX_TSS_KEYS`, `cthreadsTssCreateIndex`, `TssEntry`, `tssLookupActive`, `tssSetEntry`, `tssDeactivate`, `cthreadsTssGet`, `cthreadsMtxKindValid`

Theorem names (19): `cthreadsThrdEqual_refl_nonempty`, `cthreadsThrdEqual_empty`, `cthreadsThrdEqual_head_iff`, `cthreadsThrdEqual_symm`, `cthreadsSleepStatus_bad_ns`, `cthreadsSleepStatus_neg_seconds`, `cthreadsSleepStatus_ok`, `cthreadsSleepStatus_examples`, `cthreads_sleep_total_preserves_fraction`, `cthreads_sleep_fractional_nonneg`, `cthreadsTssCreateIndex_examples`, `cthreadsTssCreateIndex_ok_lt`, `tssLookupActive_set_same`, `tssLookupActive_set_other`, `tssLookupActive_deactivate_same`, `tssLookupActive_append_new`, `cthreadsTssGet_invalid_key`, `cthreadsMtxKindValid_iff`, `cthreadsMtxKindValid_examples`

Key laws: Thread equality predicate; sleep-status validation; fractional sleep total nanoseconds `whole_seconds*10^9 + fraction_nanoseconds + nanoseconds` where fraction is computed from `seconds - floor/trunc(seconds)` and must remain non-negative; TSS create/key bounds; active-entry lookup and set/deactivate behavior; TSS-get fallbacks; mutex kind validation.

Gaps / simplifications: Real thread creation/joining, mutex/condvar waiting and OS scheduling are not modelled. `cthreads_thrd_sleep` now converts the whole and fractional parts of `seconds` separately into total nanoseconds and passes that total to `thread.sleep`; the fractional nanosecond conversion truncates to integer nanoseconds and the model records non-negative total/fraction contracts rather than wall-clock waiting.

### `cstdio.x`

Source scope: printf/scanf pure helpers: flag parsing/core, digit/size/length parsing, flag test, leading/base splitting, padding, fraction-zero stripping, hex-tail trimming, whitespace skipping, hex/digit values, radix/prefix and integer scanning.

Modeled definitions/records/constants (23): `cstdioIsFlag`, `cstdioFlagCore`, `cstdioParseFlags`, `cstdioDigitCore`, `cstdioParseSize`, `cstdioParseLength`, `cstdioHasFlag`, `cstdioSplitLead`, `cstdioSplitBase`, `cstdioPadZero`, `cstdioPad`, `cstdioStripFractionZeros`, `cstdioTrimHexDotted`, `cstdioTrimHexTail`, `cstdioIsSpace`, `cstdioScanSkipSpaceGo`, `cstdioScanSkipSpace`, `cstdioHexValue`, `cstdioDigitVal`, `cstdioRadixCore`, `cstdioScanPrefix`, `cstdioScanDigitsGo`, `cstdioScanIntegerAt`

Theorem names (40): `cstdioFlagCore_len`, `cstdioFlagCore_valid`, `cstdioFlagCore_prefix`, `cstdioParseFlags_valid`, `cstdioParseFlags_advance`, `cstdioParseFlags_examples`, `cstdioParseSize_empty_suffix`, `cstdioParseSize_star_head`, `cstdioParseSize_examples`, `cstdioParseLength_hh`, `cstdioParseLength_h_single`, `cstdioParseLength_h`, `cstdioParseLength_ll`, `cstdioParseLength_l`, `cstdioParseLength_examples`, `cstdioHasFlag_iff`, `cstdioSplitLead_len`, `cstdioSplitBase_len`, `cstdioPadZero_length`, `cstdioPad_noop`, `cstdioPad_left`, `cstdioPad_right`, `cstdioPad_length`, `cstdioPad_examples`, `cstdioStripFractionZeros_no_dot`, `cstdioStripFractionZeros_examples`, `cstdioTrimHexTail_examples`, `list_dropWhile_length_le`, `cstdioTrimHexDotted_length_le`, `cstdioTrimHexTail_length_le`, `cstdioIsSpace_iff`, `cstdioIsSpace_examples`, `cstdioScanSkipSpace_examples`, `cstdioScanSkipSpaceGo_bounds`, `cstdioScanSkipSpace_bounds`, `cstdioHexValue_examples`, `cstdioHexValue_range`, `cstdioDigitVal_examples`, `cstdioScanPrefix_examples`, `cstdioScanIntegerAt_examples`

Key laws: flag/digit parsing lengths and acceptance, padding lengths/content, fraction-zero stripping idempotence/length bounds, hex-tail trim bounds and examples, whitespace-skip bounds, hex/digit value tables, prefix/radix agreement, and scan-integer acceptance/rejection.

Gaps / simplifications: the full printf/scanf formatting/scanning pipeline, float/hex-float formatting, actual UTF-8/char handling, output streams, and runtime calls are not modelled. Source quirks are documented (`cstdio_strip_fraction_zeros` keeps `"."` when `end == 0`, `cstdio_trim_hex_tail` returns `""` when trimmed length ≤ 1).

### `cstdlib.x`

Source scope: allocation helpers (`cstdlibZeroBuffer`, `calloc`, `realloc`), `memalignment`, integer div/ldiv/lldiv, exit-handler runner, constraint handlers, `getenv_s`, `wctomb_s`, `mbstowcs_s`, `wcstombs_s`, `compareNat` and integer `bsearch`.

Modeled definitions/records/constants (25): `CSTDLIB_EXIT_SUCCESS`, `CSTDLIB_EXIT_FAILURE`, `CSTDLIB_RAND_MAX`, `CSTDLIB_MB_CUR_MAX`, `CSTDLIB_ALIGN_MAX`, `CSTDLIB_CONSTRAINT_IGNORE`, `CSTDLIB_CONSTRAINT_ABORT`, `INTEGER_MAX_STDLIB`, `cstdlibZeroBuffer`, `cstdlibCalloc`, `cstdlibRealloc`, `cstdlibMemalignment`, `cstdlibDiv`, `cstdlibLdiv`, `cstdlibLldiv`, `cstdlibRunExitHandlers`, `cstdlibSetConstraint`, `CstdlibGetenvOutcome`, `cstdlibGetenvS`, `cstdlibWctombS`, `cstdlibMbstowcsS`, `cstdlibWcstombsS`, `cstdlibCompareNat`, `cstdlibBsearchGo`, `cstdlibBsearchIntegers`

Theorem names (37): `cstdlibZeroBuffer_negative`, `cstdlibZeroBuffer_spec`, `cstdlibZeroBuffer_length`, `cstdlibZeroBuffer_all_zero`, `cstdlibCalloc_negative`, `cstdlibCalloc_examples`, `cstdlibRealloc_negative`, `cstdlibRealloc_length`, `cstdlibRealloc_same_length`, `cstdlibRealloc_grow`, `cstdlibRealloc_examples`, `cstdlibMemalignment_range`, `cstdlibMemalignment_examples`, `cstdlibDiv_zero`, `cstdlibDiv_min_neg_one`, `cstdlibDiv_spec`, `cstdlibDiv_examples`, `cstdlibLdiv_eq`, `cstdlibLldiv_eq`, `cstdlibRunExitHandlers_empty`, `cstdlibRunExitHandlers_lifo`, `cstdlibRunExitHandlers_length`, `cstdlibSetConstraint_spec`, `cstdlibSetConstraint_chain`, `cstdlibGetenvS_missing`, `cstdlibGetenvS_nonpos`, `cstdlibGetenvS_fits`, `cstdlibGetenvS_too_small`, `cstdlibGetenvS_examples`, `cstdlibWctombS_spec`, `cstdlibWctombS_examples`, `cstdlibMbstowcsS_spec`, `cstdlibWcstombsS_eq`, `cstdlibMbstowcsS_examples`, `cstdlibBsearchGo_sound`, `cstdlibBsearchIntegers_sound`, `cstdlibBsearch_s_integers_examples`

Key laws: Zero-buffer/calloc/realloc specs and length/nonnegative bounds; memalignment thresholds; division specs/examples; exit-handler LIFO order; constraint selection; `getenv_s` missing variable returns `ok("")`, fitting value returns `ok(text)`, and `dest_size <= 0` or `needed > dest_size` (with `needed = text.length() + 1`) returns `tooSmall needed` carrying `ErrorKind.out_of_range` with required length in `Error.code` and message; bounded-conversion specs; comparator and bsearch correctness/length preservation.

Gaps / simplifications: Real heap allocation/free, OS environment, process exit, multibyte locale conversions and runtime calls are not modelled. `getenv_s` keeps the `Result<string, Error>` API, so the required length is reported via `Error.code`/`Error.message` rather than a separate out-parameter; the comment and implementation now agree. `memalignment` still uses a size heuristic (<=0 to 0, 1..15 to 8, >=16 to 16) rather than the C23 pointer contract.

### `cwchar.x`

Source scope: wide-character/multibyte helpers: `CwResult`/`CwErr`, mbstate, `wctob`, `mbrtoc16`, `c16rtomb`, `c16rtombPair`, `c8rtomb`, NUL/wcslen/wcsnlen/wcsnlen_s, bounded copy/wcscpy_s/wcsncpy, comparison, concatenation, span/cspn, `wctype`/`wctrans` kinds.

Modeled definitions/records/constants (38): `CwErr`, `CwResult`, `CWCHAR_WEOF`, `CWCHAR_WCHAR_UTF8`, `CWCHAR_WCHAR_UTF16`, `CWCHAR_WCHAR_UTF32`, `CWCHAR_MB_UTF8`, `CWCHAR_MB_UTF16`, `CWCHAR_MB_UTF32`, `CwMbState`, `cwcharMbstateZero`, `cwcharMbsinit`, `cwcharWctob`, `cwcharMbrtoc16`, `cwcharMbrtoc16StateStep`, `cwcharC16rtomb`, `cwcharC16rtombPair`, `cwcharC8rtomb`, `cwcharC8rtombScalar`, `cwcharIsNul`, `cwcharNul`, `cwcharWcslen`, `cwcharWcsnlen`, `cwcharWcsnlenS`, `cwcharCopyInto`, `cwcharWcscpyS`, `cwcharWcsncpyS`, `cwcharCompareChar`, `cwcharWcsncmp`, `cwcharWmemcmp`, `cwcharWcsncat`, `cwcharContainsChar`, `cwcharWcsspnGo`, `cwcharWcsspn`, `cwcharWcscspnGo`, `cwcharWcscspn`, `cwcharWctypeOk`, `cwcharWctransKind`

Theorem names (63): `cwchar_constants`, `cwcharMbsinit_zero`, `cwcharMbsinit_iff`, `cwcharMbsinit_pending`, `cwcharWctob_ascii`, `cwcharWctob_non_ascii`, `cwcharWctob_examples`, `cwcharMbrtoc16_bmp`, `cwcharMbrtoc16_supp`, `cwcharMbrtoc16_examples`, `cwcharMbrtoc16State_pending`, `cwcharMbrtoc16State_empty`, `cwcharMbrtoc16State_supp`, `cwcharMbrtoc16_state_examples`, `cwcharMbrtoc16State_invalid`, `cwcharMbrtoc16State_continuation_roundtrip`, `cwchar_mbrtoc16_stateless_wrapper`, `cwcharC16rtomb_bmp`, `cwcharC16rtomb_examples`, `cwcharC16rtombPair_examples`, `cwcharC8rtomb_ok`, `cwcharC8rtomb_err`, `cwcharC8rtomb_examples`, `cwcharC8rtombScalar_ok`, `cwcharC8rtombScalar_examples`, `cwcharIsNul_nul`, `cwcharWcslen_le_length`, `cwcharWcslen_eq_length_of_no_nul`, `cwcharWcslen_stops_at_nul`, `cwcharWcslen_examples`, `cwcharWcsnlen_nonpos`, `cwcharWcsnlen_le_wcslen`, `cwcharWcsnlen_le_max`, `cwcharWcsnlen_all_of_le`, `cwcharWcsnlenS_eq`, `cwcharWcsnlen_examples`, `cwcharCopyInto_ok_iff`, `cwcharCopyInto_examples`, `cwcharWcscpyS_nonpos`, `cwcharWcscpyS_pos`, `cwcharWcscpyS_examples`, `cwcharWcsncpyS_examples`, `cwcharCompareChar_self`, `cwcharCompareChar_symm`, `cwcharWcsncmp_nonpos`, `cwcharWcsncmp_equal_prefix`, `cwcharWcsncmp_symm`, `cwcharWcsncmp_examples`, `cwcharWmemcmp_zero_count`, `cwcharWmemcmp_prefix_eq`, `cwcharWmemcmp_examples`, `cwcharWcsncat_nonpos`, `cwcharWcsncat_length`, `cwcharWcsncat_examples`, `cwcharContainsChar_iff`, `cwcharWcsspn_le_length`, `cwcharWcsspn_eq_length`, `cwcharWcsspn_examples`, `cwcharWcscspn_le_length`, `cwcharWcscspn_eq_length`, `cwcharWcscspn_examples`, `cwcharWctypeOk_examples`, `cwcharWctransKind_examples`

Key laws: Conversion constructors and error routing; mbstate initial/pending laws; wctob ASCII/non-ASCII split; `mbrtoc16` accepts BMP scalars and emits the high surrogate for supplementary scalars while rejecting surrogate scalar values; stateful `cwchar_mbrtoc16_state` returns a pending low surrogate with consumed count `-3` and clears state (`cwcharMbrtoc16State_pending`), returns `(0, 0)` on empty input with no pending state (`cwcharMbrtoc16State_empty`), stores the low surrogate and returns the high surrogate with count 1 for supplementary scalars (`cwcharMbrtoc16State_supp`), rejects invalid scalar values without corrupting state, and the stateless `cwchar_mbrtoc16` wrapper delegates to a fresh state; `c16rtomb` rejects high/low surrogates and `c16rtomb_pair` combines a valid pair; NUL/length/truncation bounds; UTF-16 unit capacity checks (`utf8.utf16_length`/`utf8.to_utf16`) and UTF-16LE NUL-terminated copying; wcscpy_s/wcsncpy_s/wcsncat_s bounds with `count` in UTF-16 units; compare/memcmp/ncat append properties; span/cspn reachability; wctype/wctrans validation.

Gaps / simplifications: Platform `wchar_t` widths, real Unicode tables, locale-dependent multibyte encodings and runtime memory operations are not modelled. Capacity and count checks now use UTF-16 code units and copying writes UTF-16LE units plus a two-byte NUL. The residual pass added `cwchar_mbrtoc16_state`, which holds the pending low surrogate in `MbState` and follows the C `(size_t)-3` convention for the continuation call; the existing stateless `cwchar_mbrtoc16` API is preserved as a fresh-state wrapper returning only the high surrogate (surrogate scalar values are rejected as invalid data).

### `limits.x`

Source scope: `LIMITS_*` integer/character/width/float constants and relations.

Modeled definitions/records/constants (75): `LIMITS_INTEGER_MAX`, `LIMITS_INTEGER_MIN`, `LIMITS_INTEGER_WIDTH`, `LIMITS_INTEGER_RADIX`, `LIMITS_CHARACTER_MAX`, `LIMITS_CHARACTER_MIN`, `LIMITS_CHAR_BIT`, `LIMITS_MB_LEN_MAX`, `LIMITS_BITINT_MAXWIDTH`, `LIMITS_BOOL_MAX`, `LIMITS_BOOL_WIDTH`, `LIMITS_INT8_MAX`, `LIMITS_INT8_MIN`, `LIMITS_INT16_MAX`, `LIMITS_INT16_MIN`, `LIMITS_INT32_MAX`, `LIMITS_INT32_MIN`, `LIMITS_INT64_MAX`, `LIMITS_INT64_MIN`, `LIMITS_UINT8_MAX`, `LIMITS_UINT16_MAX`, `LIMITS_UINT32_MAX`, `LIMITS_UINT64_MAX`, `LIMITS_LLONG_MAX`, `LIMITS_LLONG_MIN`, `LIMITS_ULLONG_MAX`, `LIMITS_LONG_MAX`, `LIMITS_LONG_MIN`, `LIMITS_ULONG_MAX`, `LIMITS_SIZE_MAX`, `LIMITS_SIZE_WIDTH`, `LIMITS_PTRDIFF_MAX`, `LIMITS_PTRDIFF_MIN`, `LIMITS_PTRDIFF_WIDTH`, `LIMITS_RSIZE_MAX`, `LIMITS_INT_WIDTH`, `LIMITS_UINT_WIDTH`, `LIMITS_LONG_WIDTH`, `LIMITS_ULONG_WIDTH`, `LIMITS_LLONG_WIDTH`, `LIMITS_ULLONG_WIDTH`, `LIMITS_SHRT_WIDTH`, `LIMITS_USHRT_WIDTH`, `LIMITS_CHAR_WIDTH`, `LIMITS_SCHAR_WIDTH`, `LIMITS_UCHAR_WIDTH`, `LIMITS_WCHAR_MAX`, `LIMITS_WCHAR_MIN`, `LIMITS_WCHAR_WIDTH`, `LIMITS_WINT_MAX`, `LIMITS_WINT_MIN`, `LIMITS_WINT_WIDTH`, `LIMITS_SIG_ATOMIC_MAX`, `LIMITS_SIG_ATOMIC_MIN`, `LIMITS_SIG_ATOMIC_WIDTH`, `LIMITS_FLOAT_RADIX`, `LIMITS_FLOAT_DIG`, `LIMITS_FLOAT_DECIMAL_DIG`, `LIMITS_FLOAT_MANT_DIG`, `LIMITS_FLOAT_MAX_EXP`, `LIMITS_FLOAT_MIN_EXP`, `LIMITS_FLOAT_MAX_10_EXP`, `LIMITS_FLOAT_MIN_10_EXP`, `LIMITS_FLOAT_HAS_SUBNORM`, `LIMITS_FLOAT32_DIG`, `LIMITS_FLOAT32_DECIMAL_DIG`, `LIMITS_FLOAT32_MANT_DIG`, `LIMITS_FLOAT32_MAX_EXP`, `LIMITS_FLOAT32_MIN_EXP`, `LIMITS_FLOAT32_MAX_10_EXP`, `LIMITS_FLOAT32_MIN_10_EXP`, `LIMITS_FLOAT32_HAS_SUBNORM`, `LIMITS_LONG_FLOAT_MANT_DIG`, `LIMITS_LONG_FLOAT_DIG`, `LIMITS_LONG_FLOAT_DECIMAL_DIG`

Theorem names (12): `limits_integer_bounds`, `limits_character_and_misc`, `limits_signed_bounds`, `limits_unsigned_bounds`, `limits_max_equals_width_formula`, `limits_llong_equals_integer`, `limits_widths`, `limits_wide_and_signal`, `limits_long_matches_width`, `limits_float_parameters`, `limits_float32_parameters`, `limits_long_double_parameters`

Key laws: Integer/character/misc limits; signed/unsigned bounds; max-width formulas; `LONG_MAX/MIN` and `ULONG_MAX` are 64-bit and consistent with `LONG_WIDTH`/`ULONG_WIDTH`; `LLONG` aliases; widths; wide/signal bounds; IEEE float/Float32/long-double parameter tables; 64-bit unsigned maxima use the `-1` all-ones sentinel consistently.

Gaps / simplifications: Platform/compiler-dependent widths are fixed to the source constants; actual type representation and compile-time checks are not modelled. Unsigned 64-bit maxima (`UINT64_MAX`, `ULONG_MAX`, `ULLONG_MAX`, `SIZE_MAX`) are represented by the signed 64-bit all-ones bit pattern `-1` because X `integer` is signed 64-bit; non-negative values above `INT64_MAX` are not directly representable as X integers.

### `parse.x`

Source scope: complementary contracts for `parse_integer`: base validation, whitespace trimming, digit values, radix prefix consumption, checked digit loop and `parseIntModel`; wrapper/error routing.

Modeled definitions/records/constants (9): `ParseErr`, `ParseRes`, `parseBaseOk`, `parseIsWs`, `parseTrimL`, `parseDigitVal`, `parseRadixConsume`, `parseDigitsGo`, `parseIntModel`

Theorem names (10): `parseBaseOk_iff`, `parseBaseOk_examples`, `parseIntModel_invalid_base`, `parseTrimL_nil`, `parseIntModel_empty`, `parseIntModel_whitespace_only`, `parseIntModel_examples`, `parseIntModel_rejections`, `parseIntModel_bounds`, `parseIntModel_error_kinds`

Key laws: base acceptance 0 or 2..36; whitespace trim; digit and radix helper laws; guarded accumulation against `LIMITS_INTEGER_MIN`; wrapper/precondition/prefix/whitespace/error-kind routing; acceptance/rejection/bounds examples; numeric grammar and value proofs remain referenced to `ProofLedgerFormats.md`.

Gaps / simplifications: the full numeric parse value/grammar proofs for `parse_integer` and `parse_float` already live in `ProofLedgerFormats.md`; `parse_float` runtime status/value is delegated to `_runtime_parse_float` and is abstracted here, as are error payload construction and `strings_trim` runtime details.

### `cmp.x`

Source scope: `cmpCompareInt`, `cmpLessInt`, and `cmp_or_*`-style first-nonzero helpers over Int/String/List/Float.

Modeled definitions/records/constants (4): `cmpCompareInt`, `cmpLessInt`, `CmpOrderedValue`, `cmpCompareTotal`

Theorem names (18): `cmpCompareInt_self`, `cmpCompareInt_eq_neg_one_iff`, `cmpCompareInt_eq_one_iff`, `cmpCompareInt_eq_zero_iff`, `cmpCompareInt_antisym`, `cmpLessInt_iff`, `cmpLessInt_examples`, `cmpCompareTotal_nan_nan`, `cmpCompareTotal_nan_number`, `cmpCompareTotal_number_nan`, `cmpCompareTotal_antisym`, `cmpCompareTotal_examples`, `cmpOrIntegers_zero_iff`, `cmpOrIntegers_mem`, `cmpOrStrings_empty_iff`, `cmpOrStrings_mem`, `cmpOrFloats_zero_iff`, `cmpOr_examples`

Key laws: Integer three-way compare self/negation/one/zero/antisymmetry and `<` iff/examples; abstract total float order (`CmpOrderedValue`): NaN > every number, number < NaN, NaN == NaN, with antisymmetry/examples; `orFirst` instance laws over Int/String/List Char/Float and examples.

Gaps / simplifications: Generic runtime comparison for all X types is not modelled. The fixed `cmp_compare` now implements the documented/Go total order using `a != a`/`b != b` NaN detection (NaN greater than non-NaN, NaN equal to NaN); the Lean model captures this via the abstract `CmpOrderedValue` type rather than bit-level IEEE arithmetic, and `cmp_less` remains ordinary `<` (NaN comparisons false).

### `doccomment.x`

Source scope: Go doc-comment helpers: blank/trim, headings, list markers, link definitions, HTML/heading escaping and heading ids, default lookup package, items/line classification, link-node default URL.

Modeled definitions/records/constants (30): `docStr`, `docIsBlankChar`, `docIsBlank`, `docLeadingSpace`, `docTrimRight`, `docTrim`, `docHeadingHashes`, `docIsHeading`, `docHeadingText`, `DocListMarker`, `docIsDigit`, `docNumberedMarker`, `docListMarker`, `docIsLinkDef`, `DocLinkDefPair`, `docParseLinkDef`, `docEscapeChar`, `docEscapeHtml`, `docHeadingIdAllowed`, `docHeadingIdChar`, `docHeadingId`, `docDefaultLookupPackage`, `DocItem`, `docItemText`, `docItemsText`, `DocLineKind`, `docClassifyLine`, `DocLinkNode`, `docEndsWithSlash`, `docLinkDefaultUrl`

Theorem names (50): `docIsBlank_nil`, `docIsBlank_iff`, `docIsBlank_examples`, `docLeadingSpace_le_length`, `docLeadingSpace_pos_iff`, `docLeadingSpace_examples`, `docTrimRight_nil`, `docTrimRight_length_le`, `docTrimRight_examples`, `docTrim_examples`, `docHeadingHashes_le_length`, `docIsHeading_iff`, `docIsHeading_length_ge`, `docIsHeading_examples`, `docHeadingText_single_hash`, `docHeadingText_examples`, `docListMarker_nil`, `docListMarker_star`, `docListMarker_dash`, `docListMarker_plus`, `docListMarker_examples`, `docListMarker_bullet_content`, `docIsLinkDef_examples`, `docParseLinkDef_examples`, `docParseLinkDef_text_eq`, `docEscapeChar_length_pos`, `docEscapeChar_no_angle_quote`, `docEscapeHtml_length_ge`, `docEscapeHtml_no_angle_quote`, `docEscapeHtml_examples`, `docHeadingId_nil_iff`, `docHeadingIdChar_allowed`, `docHeadingId_length`, `docHeadingId_suffix_allowed`, `docHeadingId_examples`, `docDefaultLookupPackage_iff`, `docItemsText_nil`, `docItemsText_single`, `docItemText_numbered`, `docItemText_bullet`, `docItemsText_cons_newline`, `docItemsText_examples`, `docClassifyLine_precedence`, `docEndsWithSlash_examples`, `docLinkDefaultUrl_examples`, `docLinkDefaultUrl_no_import_with_recv`, `docLinkDefaultUrl_no_import_no_recv`, `docLinkDefaultUrl_import_base_slash`, `docLinkDefaultUrl_import_base_no_slash`, `docLinkDefaultUrl_import_empty_name`

Key laws: Blank/trim/idempotence/length laws; heading detection accepts one or more leading `#` followed by a space and non-empty title text (`## Title` is a heading; `## ` and `##` are not) and heading text skips all leading hashes; numbered/bulleted markers; link-def split; escape character/HTML mappings and id bounds; item text prefixing; line classification; trailing-slash and default-URL construction (normalizes one trailing slash on the base, handles import/recv/name including empty name) and examples.

Gaps / simplifications: The complete `doccomment_parse`/printer, doc-link lookup callbacks, markdown rendering, and non-modelled helper branches are not covered. The dead `while ... break` loop in `doccomment_parse` was removed; `doccomment_doc_link_default_url` no longer emits a duplicate slash when the base URL ends in `/`, and `doccomment_is_heading`/`heading_text` now agree on `##` headings. `doccomment_default_lookup_package` still returns `some(name)` for any name without external validation.

### `doclink.x`

Source scope: inline span list and well-formedness invariant, range/scan and stop predicates, link-state push/step/finish/loop parsing, inline parser and text rendering (`docConcat`/`doclinkSpansText`).

Modeled definitions/records/constants (21): `DocSpanList`, `docSpanEmpty`, `pushSpan`, `DocSpanList.WellFormed`, `doclinkRange`, `doclinkScan`, `doclinkStarStop`, `doclinkBracketStop`, `doclinkParenStop`, `doclinkSpaceStop`, `DOC_HTTPS`, `DOC_HTTP`, `DocLinkState`, `doclinkPushPlainIf`, `doclinkMakeDocLink`, `doclinkStep`, `doclinkFinish`, `doclinkLoop`, `doclinkParseInline`, `docConcat`, `doclinkSpansText`

Theorem names (16): `docSpanEmpty_wellFormed`, `pushSpan_wellFormed`, `doclinkPushPlainIf_wellFormed`, `doclinkMakeDocLink_wellFormed`, `doclinkStep_wellFormed`, `doclinkFinish_wellFormed`, `doclinkLoop_wellFormed`, `doclinkParseInline_wellFormed`, `docConcat_append_single`, `doclinkSpansText_empty`, `doclinkSpansText_pushSpan`, `doclinkSpansText_ignores_kinds_urls_extra`, `doclinkParseInline_empty`, `doclinkParseInline_examples`, `doclinkParseInline_malformed_link`, `doclinkParseInline_spansText_examples`

Key laws: empty/well-formed span list, scan/star/bracket/paren/space stop predicates, push and step preserve well-formedness, make-link/doc-link state transitions, finish/loop laws, concat/text append laws, and concrete italic/link/doc-link/autourl/unmatched/malformed examples.

Gaps / simplifications: link resolution, URL validation, Go doc parser callbacks, and full renderer formatting beyond spans are not modelled.

### Shared X core `Error` model for `error3x.x` / `errorx.x`

Source scope: shared `XErrKind`/`XError` record, error-kind code mapping and `xErrorNew` used by `error3x.x` and `errorx.x`.

Modeled definitions/records/constants (4): `XErrKind`, `XError`, `xErrKindCode`, `xErrorNew`

Theorem names (1): `xErrKindCode_values`

Key laws: constructor set/code range and error construction fields.

Gaps / simplifications: no dynamic error chain/type metadata; shared model only.

### `error3x.x`

Source scope: `error3x_description`, cause/source/sources, `error3x_provide`, `error3x_is`, downcast variants, request constructors/provide/ref/value/would-be-satisfied/ref/value, report constructors/pretty/show-backtrace.

Modeled definitions/records/constants (27): `ErrorRequest`, `ErrorReport`, `error3xDescription`, `error3xCause`, `error3xSource`, `error3xSources`, `error3xMatchesType`, `error3xProvideWitness`, `error3xProvide`, `error3xIs`, `error3xDowncastRef`, `error3xDowncastMut`, `error3xDowncast`, `error3xRequestNew`, `xSetFirstSome`, `error3xRequestProvideRef`, `error3xRequestProvideRefWith`, `error3xRequestProvideValue`, `error3xRequestProvideValueWith`, `error3xRequestWouldBeSatisfiedByRefOf`, `error3xRequestWouldBeSatisfiedByValueOf`, `xFirstOption`, `error3xRequestRef`, `error3xRequestValue`, `error3xReportNew`, `error3xReportPretty`, `error3xReportShowBacktrace`

Theorem names (40): `error3x_description_is_message`, `error3x_cause_none`, `error3x_source_none`, `error3x_sources_length`, `error3x_sources_mem`, `error3x_matches_type_iff`, `error3x_provide_witness_iff`, `error3x_provide_match`, `error3x_provide_mismatch`, `error3x_is_iff`, `error3x_downcast_ref_some_iff`, `error3x_downcast_ref_none`, `error3x_downcast_mut_eq`, `error3x_downcast_eq`, `error3x_is_downcast_ref_agree`, `error3x_is_examples`, `error3x_provide_examples`, `error3x_request_new_fields`, `error3x_request_provide_ref_new`, `error3x_request_provide_ref_requested`, `error3x_request_provide_ref_head`, `error3x_request_provide_ref_with_eq`, `error3x_request_provide_value_eq`, `error3x_request_provide_value_with_eq`, `error3x_request_would_be_ref_iff`, `error3x_request_would_be_value_iff`, `error3x_request_ref_mismatch`, `error3x_request_ref_match`, `error3x_request_ref_roundtrip`, `error3x_request_ref_wrong_type`, `error3x_request_ref_before_provide`, `error3x_request_would_be_vs_ref`, `error3x_request_value_eq_ref`, `error3x_report_new_fields`, `error3x_report_pretty_fields`, `error3x_report_show_backtrace_fields`, `error3x_report_pretty_idempotent`, `error3x_report_show_backtrace_idempotent`, `error3x_report_pretty_preserves_backtrace`, `error3x_report_show_preserves_pretty`

Key laws: Description/request slot accessors and witness; source list membership; `error3x_matches_type` compares `error.message == type_name`, and `provide`/`is`/`downcast_ref`/`downcast_mut`/`downcast` all use that same matcher; matching `provide` writes the first provided slot (pushing if the slot list is empty) with `some(error.message)` and leaves it unchanged on mismatch; request slot first-some lookup/provide behaviors; report accessors and idempotence/preservation laws.

Gaps / simplifications: Real dynamic type metadata, error chains, formatting/backtrace runtime are not modelled. X `Error` values are flat records without runtime type metadata, so the module documents and uses `error.message` as the type-name convention across `provide`, `is`, and all downcast variants; `provide` mutates the first provided slot only when the match succeeds. Error kind no longer creates an asymmetry between `is` and downcasts.

### `errorx.x`

Source scope: classification (`errorxIs`), joining/messages/length sum, unsupported/unwrap, all `ERRORX_CODE_*` constants and generated sentinel wrappers, timeout code/message helpers, lowercase/contains helpers, `errorxAs`/`AsType` matching, hex-error-length.

Modeled definitions/records/constants (85): `errorxIs`, `errorxJoinMessages`, `errorxJoin`, `errorxMsgLenSum`, `errorxUnsupported`, `errorxUnwrap`, `ERRORX_CODE_EOF`, `ERRORX_CODE_UNEXPECTED_EOF`, `ERRORX_CODE_CLOSED_PIPE`, `ERRORX_CODE_NO_PROGRESS`, `ERRORX_CODE_SHORT_BUFFER`, `ERRORX_CODE_SHORT_WRITE`, `ERRORX_CODE_TIMEOUT`, `ERRORX_CODE_DEADLINE_EXCEEDED`, `ERRORX_CODE_NO_DEADLINE`, `ERRORX_CODE_NO_HANDLE`, `ERRORX_CODE_PROCESS_DONE`, `ERRORX_CODE_EXEC_DOT`, `ERRORX_CODE_EXEC_WAIT_DELAY`, `ERRORX_CODE_BUFIO_UNREAD_BYTE`, `ERRORX_CODE_BUFIO_UNREAD_RUNE`, `ERRORX_CODE_BUFIO_BUFFER_FULL`, `ERRORX_CODE_BUFIO_NEGATIVE_COUNT`, `ERRORX_CODE_BUFIO_TOO_LONG`, `ERRORX_CODE_BUFIO_NEGATIVE_ADVANCE`, `ERRORX_CODE_BUFIO_ADVANCE_TOO_FAR`, `ERRORX_CODE_BUFIO_BAD_READ_COUNT`, `ERRORX_CODE_BUFIO_FINAL_TOKEN`, `ERRORX_CODE_FLAG_HELP`, `ERRORX_CODE_FS_SKIP_DIR`, `ERRORX_CODE_FS_SKIP_ALL`, `ERRORX_CODE_FILEPATH_SKIP_DIR`, `ERRORX_CODE_FILEPATH_SKIP_ALL`, `ERRORX_CODE_INVALID`, `ERRORX_CODE_PERMISSION`, `ERRORX_CODE_EXIST`, `ERRORX_CODE_NOT_EXIST`, `ERRORX_CODE_CLOSED`, `ERRORX_CODE_HEX_ODD_LENGTH`, `errorxSentinelCodes`, `errorxSentinel`, `errorxIoEof`, `errorxIoUnexpectedEof`, `errorxIoErrClosedPipe`, `errorxIoErrNoProgress`, `errorxIoErrShortBuffer`, `errorxIoErrShortWrite`, `errorxIoTimeout`, `errorxOsErrDeadlineExceeded`, `errorxOsErrNoDeadline`, `errorxOsErrNoHandle`, `errorxOsErrProcessDone`, `errorxExecErrDot`, `errorxExecErrWaitDelay`, `errorxBufioErrInvalidUnreadByte`, `errorxBufioErrInvalidUnreadRune`, `errorxBufioErrBufferFull`, `errorxBufioErrNegativeCount`, `errorxBufioErrTooLong`, `errorxBufioErrNegativeAdvance`, `errorxBufioErrAdvanceTooFar`, `errorxBufioErrBadReadCount`, `errorxBufioErrFinalToken`, `errorxFlagErrHelp`, `errorxFsSkipDir`, `errorxFsSkipAll`, `errorxFilepathSkipDir`, `errorxFilepathSkipAll`, `errorxErrInvalid`, `errorxErrPermission`, `errorxErrExist`, `errorxErrNotExist`, `errorxErrClosed`, `errorxHexErrLength`, `errorxIsSentinel`, `xLowerChar`, `xToLower`, `xStartsWith`, `xContainsSub`, `errorxIsTimeoutCode`, `errorxIsTimeoutMessage`, `errorxIsTimeout`, `errorxAs`, `errorxAsType`, `errorxAsMatching`

Theorem names (29): `errorx_is_iff`, `errorx_is_refl`, `errorx_is_comm`, `errorx_is_examples`, `errorx_join_nil`, `errorx_join_single`, `errorx_join_preserves_head_kind_code`, `errorx_join_examples`, `errorx_join_message_length`, `errorx_join_message_nil_iff`, `errorx_unsupported_fields`, `errorx_unwrap_none`, `errorx_code_sequence`, `errorx_sentinel_codes_shape`, `errorx_sentinel_fields`, `errorx_sentinel_concrete`, `errorx_is_sentinel_iff`, `errorx_is_timeout_code_iff`, `errorx_is_timeout_iff`, `errorx_is_timeout_code_rule`, `errorx_is_timeout_examples`, `errorx_is_timeout_hex_error`, `errorx_as_iff`, `errorx_as_independent_of_problem`, `errorx_as_examples`, `errorx_as_type_returns_error`, `errorx_as_matching_eq`, `errorx_as_matching_is`, `errorx_hex_err_length_fields`

Key laws: `errorxIs` iff/reflexivity/commutativity; join head/single-identity/message-length formula and nil iff; sentinel code list length/head/last/no-dupes; sentinel classification; timeout code and substring classification; `As` option/matching; helper contains/lowercase examples.

Gaps / simplifications: dynamic payload downcasts/type identity, Go error-chain semantics, exact user-visible sentinel message text and runtime formatting are abstracted; the sentinel wrappers are generated from the code table and modelled by code + message.

### `intr3x.x`

Source scope: intrinsic fallback helpers: `TypeId` table/fields/names/sizes/eq/signed/generics/vtable, check/assert/contract helpers, zero replication/const allocate/deallocate/eval-select/make-global/non-exhaustive/offload/return-address, `VaList` operations, SSE tuple create/get/set and SIMD alignment.

Modeled definitions/records/constants (51): `TypeId`, `VaList`, `SseTuple2`, `SseTuple3`, `SseTuple4`, `intr3xTypeIdOf`, `intr3xTypeId`, `intr3xTypeIdFull`, `intr3xTypeName`, `intr3xTypeNameOfVal`, `intr3xTypeOf`, `intr3xSizeOfTypeId`, `intr3xTypeIdEq`, `intr3xTypeIdIsSigned`, `intr3xTypeIdFields`, `intr3xTypeIdVariants`, `intr3xTypeIdGenerics`, `intr3xTypeIdField`, `intr3xFieldTestId`, `intr3xTypeIdInfo`, `intr3xTypeIdVtable`, `intr3xTypeIdIsSignedType`, `intr3xTypeIdFieldsCount`, `intr3xCheck`, `intr3xAssertInhabited`, `intr3xAssertMemUninitializedValid`, `intr3xAssertZeroValid`, `intr3xContractCheckRequires`, `intr3xContractCheckEnsures`, `intr3xReplicateZero`, `intr3xConstAllocate`, `intr3xConstDeallocate`, `intr3xConstEvalSelect`, `intr3xConstMakeGlobal`, `intr3xNonExhaustive`, `intr3xOffload`, `intr3xReturnAddress`, `intr3xVaNew`, `vaFirstInt`, `intr3xVaIndex`, `setFirstInt`, `intr3xVaSetIndex`, `intr3xVaArg`, `intr3xVaCopy`, `intr3xVaEnd`, `intr3xSveTupleCreate2`, `intr3xSveTupleCreate3`, `intr3xSveTupleCreate4`, `intr3xSveTupleGet`, `intr3xSveTupleSet`, `intr3xSimdAlignVector`

Theorem names (66): `intr3x_type_id_of_fields`, `intr3x_type_id_defaults`, `intr3x_type_name_eq`, `intr3x_type_name_of_val`, `intr3x_type_of_fields`, `intr3x_size_of_type_id`, `intr3x_type_id_eq_iff`, `intr3x_type_id_eq_refl`, `intr3x_type_id_eq_comm`, `intr3x_type_id_eq_ignores_extras`, `intr3x_type_id_field_neg`, `intr3x_type_id_field_ge`, `intr3x_type_id_field_examples`, `intr3x_type_id_info_id`, `intr3x_type_id_vtable_zero`, `intr3x_type_id_is_signed_eq`, `intr3x_type_id_generics_zero`, `intr3x_type_id_fields_exact`, `intr3x_type_id_variants_exact`, `intr3x_type_id_fields_count_exact`, `intr3x_type_id_fields_count_nonneg`, `intr3x_check_true`, `intr3x_check_false`, `intr3x_check_iff`, `intr3x_assert_inhabited_accepts_default`, `intr3x_assert_inhabited_true`, `intr3x_assert_inhabited_false`, `intr3x_assert_mem_uninitialized_valid_true`, `intr3x_assert_mem_uninitialized_valid_false`, `intr3x_assert_zero_valid_true`, `intr3x_assert_zero_valid_false`, `intr3x_contract_check_requires_iff`, `intr3x_contract_check_ensures_iff`, `intr3x_replicate_zero_length`, `intr3x_replicate_zero_all`, `intr3x_const_allocate_negative`, `intr3x_const_allocate_length`, `intr3x_const_allocate_examples`, `intr3x_const_deallocate_clears`, `intr3x_const_deallocate_length`, `intr3x_const_eval_select_true`, `intr3x_const_eval_select_false`, `intr3x_const_make_global_eq`, `intr3x_non_exhaustive`, `intr3x_offload_eq`, `intr3x_return_address`, `intr3x_va_set_index_values`, `intr3x_va_set_index_index`, `intr3x_va_new_fields`, `intr3x_va_arg_none_when_exhausted`, `intr3x_va_arg_sequence`, `intr3x_va_arg_none_after_two`, `intr3x_va_end_index`, `intr3x_va_end_preserves_values`, `intr3x_va_arg_after_end`, `intr3x_va_copy_fields`, `intr3x_va_copy_none_after_end`, `intr3x_va_arg_some_head`, `intr3x_sve_tuple_get_zero`, `intr3x_sve_tuple_get_nonzero`, `intr3x_sve_tuple_set_zero`, `intr3x_sve_tuple_set_nonzero`, `intr3x_sve_tuple_set_get_zero`, `intr3x_sve_tuple_set_get_nonzero`, `intr3x_sve_tuple_examples`, `intr3x_simd_align_vector`

Key laws: field bounds and examples; type-id equality iff/refl/comm/ignores-extra; check/assert/contract wrappers; replicate/allocate length/negative/zero-byte specs; deallocate/eval/make-global identities; va-list first/index/set/arg/copy/end laws; tuple create/get/set round-trips; SIMD alignment examples.

Gaps / simplifications: compiler lowering and runtime implementations of intrinsics, real allocation/aliasing, ABI va_list layout, variadic typing, SIMD vector hardware semantics and target-specific `size_of` are not modelled.

### `intrinsics.x`

Source scope: abort/unreachable/panic traps, assume/assert checks, likely/unlikely/black-box hints, breakpoint/cold-path/select, unchecked float-to-int, needs-drop/raw-eq, catch/unwind, caller location, prefetch/non-temporal store, UB/overflow checks and static-value predicate.

Modeled definitions/records/constants (26): `intrinsicsAbort`, `intrinsicsUnreachable`, `intrinsicsPanic`, `intrinsicsCheck`, `intrinsicsAssume`, `intrinsicsAssertUnchecked`, `intrinsicsLikely`, `intrinsicsUnlikely`, `intrinsicsBlackBox`, `intrinsicsBreakpoint`, `intrinsicsColdPath`, `intrinsicsSelectUnpredictable`, `intrinsicsFloatToIntUnchecked`, `intrinsicsNeedsDrop`, `intrinsicsRawEq`, `CatchResult`, `intrinsicsCatchUnwind`, `intrinsicsCallerLocation`, `intrinsicsPrefetchReadData`, `intrinsicsPrefetchReadInstruction`, `intrinsicsPrefetchWriteData`, `intrinsicsPrefetchWriteInstruction`, `intrinsicsNontemporalStore`, `intrinsicsUbChecks`, `intrinsicsOverflowChecks`, `intrinsicsIsValStaticallyKnown`

Theorem names (26): `intrinsics_traps`, `intrinsics_assume_true`, `intrinsics_assume_false`, `intrinsics_assume_iff`, `intrinsics_assert_unchecked_true`, `intrinsics_assert_unchecked_false`, `intrinsics_assert_unchecked_iff`, `intrinsics_likely_eq`, `intrinsics_unlikely_eq`, `intrinsics_black_box_eq`, `intrinsics_breakpoint_unit`, `intrinsics_cold_path_false`, `intrinsics_select_true`, `intrinsics_select_false`, `intrinsics_float_to_int_unchecked_model`, `intrinsics_needs_drop_false`, `intrinsics_raw_eq_iff`, `intrinsics_raw_eq_refl`, `intrinsics_raw_eq_examples`, `intrinsics_catch_unwind_ok`, `intrinsics_catch_unwind_error`, `intrinsics_catch_unwind_matches_action`, `intrinsics_caller_location`, `intrinsics_prefetch_noops`, `intrinsics_checks_enabled`, `intrinsics_is_val_statically_known_false`

Key laws: trap model always `none`; assume/assert iff checks; identity hints; select and float-to-int identity model; needsDrop/rawEq iff/refl/examples; catch result ok/error/spec; prefetch no-ops; UB/overflow checks true; static-known false.

Gaps / simplifications: compiler backend semantics, undefined behavior, unwinding ABI and target intrinsics are not modelled; trap and hint bodies are contract-level abstractions.

### `memx.x`

Source scope: alignment arithmetic (backward/forward/any/pow2/log2/pointer), forward/backward copy, find-diff, collapse repeats, matches/search/contains-at-least, slice concat/length sum/sentinel, valid-align/aligned, alignment-of loop and min.

Modeled definitions/records/constants (25): `memxAlignBackward`, `memxAlignForward`, `memxAlignBackwardAnyAlign`, `memxAlignForwardAnyAlign`, `memxPow2Nat`, `memxPow2`, `memxAlignForwardLog2`, `memxAlignBackwardLog2`, `memxAlignPointer`, `memxCopyForwards`, `memxCopyBackwards`, `memxFindDiffAux`, `memxFindDiff`, `memxCollapseRepeats`, `memxMatchesAt`, `memxSearchLoop`, `memxContainsAtLeastIntegers`, `memxConcatSlices`, `memxSliceLenSum`, `memxConcatWithSentinel`, `memxIsValidAlign`, `memxIsAligned`, `memxAlignOfLoopNat`, `memxAlignmentOf`, `memxMin`

Theorem names (53): `memx_align_backward_nonpos`, `memx_align_forward_nonpos`, `memx_align_backward_any_align_eq`, `memx_align_forward_any_align_eq`, `memx_pow2_nonpos`, `memx_pow2_zero`, `memx_pow2Nat_pos`, `memx_pow2Nat_succ`, `memx_pow2_examples`, `memx_align_forward_log2_nonpos`, `memx_align_backward_log2_nonpos`, `memx_align_examples`, `memx_align_forward_negative_quirk`, `memx_align_pointer_none_nonpos`, `memx_align_pointer_some_pos`, `memx_copy_forwards_length`, `memx_copy_backwards_length`, `memx_copy_forwards_nil_source`, `memx_copy_forwards_nil_dest`, `memx_copy_examples`, `memx_find_diff_aux_self`, `memx_find_diff_self`, `memx_find_diff_nil_left`, `memx_find_diff_examples`, `memx_collapse_repeats_nil`, `memx_collapse_repeats_no_element`, `memx_collapse_repeats_length_le`, `memx_collapse_repeats_examples`, `memx_contains_at_least_nonpos`, `memx_contains_at_least_empty_needle`, `memx_contains_at_least_needle_longer`, `memx_contains_at_least_examples`, `memx_concat_slices_length`, `memx_concat_with_sentinel_length`, `memx_concat_with_sentinel_mem`, `memx_concat_with_sentinel_examples`, `memx_is_valid_align_nonpos`, `memx_is_valid_align_iff`, `memx_is_valid_align_examples`, `memx_is_aligned_invalid`, `memx_is_aligned_iff`, `memx_is_aligned_examples`, `memx_alignment_of_le_one`, `memx_align_of_loop_nat_ge`, `memx_alignment_of_ge`, `memx_alignment_of_examples`, `memx_min_le_left`, `memx_min_le_right`, `memx_min_eq_left`, `memx_min_eq_right`, `memx_min_self`, `memx_min_comm`, `memx_min_examples`

Key laws: negative-modulo alignment examples/quirks; power-of-two/log2 lower bounds; copy length/nil and append effects; diff self/nil; collapse no-element/length≤ input/examples; non-overlapping search advancement, empty-needle and needle-longer rejection; concat length/membership/sentinel; alignment predicate iff/examples; alignment-of lower bound and examples; min laws.

Gaps / simplifications: real memory aliasing/overlap/copy direction safety, address-space models and platform pointer arithmetic are not modelled. Source uses truncating `%` on signed addresses, so negative addresses can align oddly (e.g. `align_forward (-1) 16 = 16` in model/source arithmetic); `contains_at_least_integers` skips `needle.length()` after a match (non-overlapping) and treats empty needles/`expected ≤ 0` as true.

### `panicx.x`

Source scope: panic trap model, panic/panic-const variants, const-panic wrappers, backtrace status/style/frames, `PanicHookInfo`, panic registry/hook set/update/take, backtrace style set/get, capture/disabled/frame constructors.

Modeled definitions/records/constants (62): `panicxTrap`, `panicxPanic`, `panicxPanicConst`, `panicxPanicStr2015`, `panicxPanicFmt`, `panicxPanicDisplay`, `panicxPanicNounwind`, `panicxPanicNounwindFmt`, `panicxPanicNounwindNobacktrace`, `panicxConstPanicFmt`, `panicxUnreachableDisplay`, `panicxPanicConstAddOverflow`, `panicxPanicConstSubOverflow`, `panicxPanicConstMulOverflow`, `panicxPanicConstDivByZero`, `panicxPanicConstRemByZero`, `panicxPanicConstDivOverflow`, `panicxPanicConstRemOverflow`, `panicxPanicConstNegOverflow`, `panicxPanicConstShlOverflow`, `panicxPanicConstShrOverflow`, `panicxPanicConstAsyncFnResumed`, `panicxPanicConstAsyncFnResumedDrop`, `panicxPanicConstAsyncFnResumedPanic`, `panicxPanicConstAsyncGenFnResumed`, `panicxPanicConstAsyncGenFnResumedDrop`, `panicxPanicConstAsyncGenFnResumedPanic`, `panicxPanicConstCoroutineResumed`, `panicxPanicConstCoroutineResumedDrop`, `panicxPanicConstCoroutineResumedPanic`, `panicxPanicConstGenFnNone`, `panicxPanicConstGenFnNoneDrop`, `panicxPanicConstGenFnNonePanic`, `BacktraceStatus`, `BacktraceStyle`, `Backtrace`, `BacktraceFrame`, `PanicHookInfo`, `PanicRegistry`, `panicxPanicHookInfoNew`, `panicxPanicHookInfoCanUnwind`, `panicxPanicHookInfoLocation`, `panicxPanicHookInfoPayload`, `panicxPanicHookInfoPayloadAsStr`, `panicSetLast`, `panicxRegistryNew`, `panicxSetHook`, `panicxUpdateHook`, `panicxTakeHook`, `panicxSetBacktraceStyle`, `panicxGetBacktraceStyle`, `panicxBacktraceStyleFull`, `panicxBacktraceStyleOff`, `panicxBacktraceStyleShort`, `panicxBacktraceFromCapture`, `panicxBacktraceDisabled`, `panicxBacktraceFrames`, `panicxBacktraceStatus`, `panicxBacktraceFrameNew`, `panicxBacktraceStatusCaptured`, `panicxBacktraceStatusDisabled`, `panicxBacktraceStatusUnsupported`

Theorem names (36): `panicx_trap_always_none`, `panicx_panic_const_delegates`, `panicx_message_entries_delegate`, `panicx_const_panic_fmt_delegates`, `panicx_single_sink_chain`, `panicx_message_panics_trap`, `panicx_unreachable_display_trap`, `panicx_unreachable_display_delegates`, `panicx_const_panics_trap`, `panicx_panic_hook_info_fields`, `panicx_payload_as_str_eq`, `panicSetLast_empty`, `panicSetLast_single`, `panicSetLast_append_single`, `panicSetLast_length_nonempty`, `panicSetLast_contains`, `panicx_registry_new_fields`, `panicx_set_hook_empty`, `panicx_set_hook_preserves_length`, `panicx_set_hook_contains`, `panicx_set_hook_preserves_style`, `panicx_update_hook_eq_set_hook`, `panicx_take_hook_empty`, `panicx_take_hook_nonempty`, `panicx_take_hook_clears`, `panicx_take_hook_code`, `panicx_set_backtrace_style_fields`, `panicx_get_backtrace_style_after_set`, `panicx_get_backtrace_style_get`, `panicx_backtrace_styles_distinct`, `panicx_backtrace_from_capture_zero`, `panicx_backtrace_from_capture_nonzero`, `panicx_backtrace_disabled_fields`, `panicx_backtrace_accessors`, `panicx_backtrace_frame_new_fields`, `panicx_backtrace_status_distinct`

Key laws: all trap/panic variants produce `none`; hook set/update/take and last-panic registry laws; backtrace style/status distinctness and setters; frame/accessor constructors; capture/status model.

Gaps / simplifications: actual panic unwinding/abort, runtime hook invocation, payload dynamic typing, backtrace stack capture and OS integration are not modelled.

### `ptrx.x`

Source scope: checked pointer abstraction over list+index pairs: `Ptr`, `NonNull`, validity/address/ref/read/write/replace, offsets/wrapping/byte/offset-from/equality, length/empty/aligned/align-offset, casts/map-addr/provenance/as-ptr/as-mut/raw parts/split_at_mut, and all NonNull wrappers.

Modeled definitions/records/constants (105): `listSet`, `Ptr`, `NonNull`, `ptrxValid`, `ptrxNew`, `ptrxNull`, `ptrxDangling`, `ptrxFromAddr`, `ptrxIsNull`, `ptrxAddr`, `ptrxAsRef`, `ptrxRead`, `ptrxWriteItems`, `ptrxReplaceItems`, `ptrxOffset`, `ptrxAdd`, `ptrxSub`, `ptrxWrappingAdd`, `ptrxWrappingSub`, `ptrxByteAdd`, `ptrxByteSub`, `ptrxByteOffset`, `ptrxWrappingByteAdd`, `ptrxWrappingByteSub`, `ptrxWrappingByteOffset`, `ptrxWrappingOffset`, `ptrxOffsetFrom`, `ptrxOffsetFromUnsigned`, `ptrxByteOffsetFrom`, `ptrxByteOffsetFromUnsigned`, `ptrxEq`, `ptrxGuaranteedEq`, `ptrxGuaranteedNe`, `ptrxLen`, `ptrxIsEmpty`, `ptrxIsAlignedTo`, `ptrxIsAligned`, `ptrxNormalizeMod`, `ptrxAlignOffset`, `ptrxCast`, `ptrxMapAddr`, `ptrxWithAddr`, `ptrxExposeProvenance`, `ptrxWithExposedProvenance`, `ptrxWithoutProvenance`, `ptrxAsPtr`, `ptrxAsMutPtr`, `ptrxAsMut`, `ptrxGetUnchecked`, `ptrxSplitAtMut`, `ptrxSplitAtMutUnchecked`, `ptrxToRawParts`, `ptrxNonNullNew`, `ptrxNonNullNewUnchecked`, `ptrxNonNullDangling`, `ptrxNonNullFromRef`, `ptrxNonNullFromMut`, `ptrxNonNullFromRawParts`, `ptrxNonNullAsPtr`, `ptrxNonNullAsMutPtr`, `ptrxNonNullAsNonNullPtr`, `ptrxNonNullAddr`, `ptrxNonNullRead`, `ptrxNonNullWriteItems`, `ptrxNonNullAsRef`, `ptrxNonNullAsMut`, `ptrxNonNullReplace`, `ptrxNonNullOffset`, `ptrxNonNullAdd`, `ptrxNonNullSub`, `ptrxNonNullOffsetFrom`, `ptrxNonNullOffsetFromUnsigned`, `ptrxNonNullCast`, `ptrxNonNullMapAddr`, `ptrxNonNullWithAddr`, `ptrxNonNullExposeProvenance`, `ptrxNonNullWithExposedProvenance`, `ptrxNonNullWithoutProvenance`, `ptrxNonNullLen`, `ptrxNonNullIsEmpty`, `ptrxNonNullIsAligned`, `ptrxNonNullIsAlignedTo`, `ptrxNonNullAlignOffset`, `ptrxNonNullSliceFromRawParts`, `ptrxDropInPlace`, `ptrxAsRefUnchecked`, `ptrxAsMutUnchecked`, `ptrxGetUncheckedMut`, `ptrxWriteBytesGo`, `ptrxWriteBytesModel`, `ptrxReadRangeGo`, `ptrxWriteListGo`, `ptrxCopyModel`, `ptrxCopyNonoverlapping`, `ptrxCopyFrom`, `ptrxCopyFromNonoverlapping`, `ptrxCopyTo`, `ptrxCopyToNonoverlapping`, `ptrxNonNullDropInPlace`, `ptrxNonNullWriteBytes`, `ptrxNonNullGetUncheckedMut`, `ptrxNonNullCopyFrom`, `ptrxNonNullCopyFromNonoverlapping`, `ptrxNonNullCopyTo`, `ptrxNonNullCopyToNonoverlapping`

Theorem names (124): `listSet_length`, `listSet_get_self`, `ptrx_valid_iff`, `ptrx_valid_examples`, `ptrx_new_fields`, `ptrx_null_fields`, `ptrx_dangling_eq_null`, `ptrx_from_addr_fields`, `ptrx_is_null_iff`, `ptrx_is_null_null`, `ptrx_is_null_examples`, `ptrx_addr_eq`, `ptrx_as_ref_invalid`, `ptrx_as_ref_valid_get`, `ptrx_as_ref_valid_some`, `ptrx_as_ref_examples`, `ptrx_read_eq_as_ref`, `ptrx_write_invalid`, `ptrx_write_valid_length`, `ptrx_read_after_write`, `ptrx_replace_examples`, `ptrx_replace_valid`, `ptrx_offset_fields`, `ptrx_add_sub_eq_offset`, `ptrx_offset_aliases`, `ptrx_offset_comp`, `ptrx_sub_add_cancel`, `ptrx_offset_from_self`, `ptrx_offset_from_diff_items`, `ptrx_offset_from_same_items`, `ptrx_offset_from_antisym`, `ptrx_offset_from_aliases`, `ptrx_offset_from_examples`, `ptrx_eq_iff`, `ptrx_eq_refl`, `ptrx_eq_comm`, `ptrx_guaranteed_eq_eq`, `ptrx_guaranteed_ne_iff`, `ptrx_eq_examples`, `ptrx_len_nonneg`, `ptrx_len_negative`, `ptrx_len_beyond`, `ptrx_len_within`, `ptrx_len_examples`, `ptrx_is_empty_iff`, `ptrx_is_empty_examples`, `ptrx_is_aligned_to_nonpos`, `ptrx_is_aligned_to_pos`, `ptrx_is_aligned_always`, `ptrx_is_aligned_to_examples`, `ptrxNormalizeMod_nonneg`, `ptrxNormalizeMod_lt`, `ptrx_align_offset_nonpos`, `ptrx_align_offset_pos_zero`, `ptrx_align_offset_pos_nonzero`, `ptrx_align_offset_bounded`, `ptrx_align_offset_examples`, `ptrx_align_offset_negative_fixed`, `ptrx_cast_eq`, `ptrx_map_addr_fields`, `ptrx_with_addr_eq`, `ptrx_expose_provenance_eq`, `ptrx_from_addr_provenance_eq`, `ptrx_map_addr_examples`, `ptrx_as_ptr_identities`, `ptrx_get_unchecked_eq`, `ptrx_get_unchecked_examples`, `ptrx_split_at_mut_negative`, `ptrx_split_at_mut_beyond`, `ptrx_split_at_mut_valid`, `ptrx_split_at_mut_examples`, `ptrx_to_raw_parts_fields`, `ptrx_nonnull_new_some_iff`, `ptrx_nonnull_new_none_iff`, `ptrx_nonnull_new_examples`, `ptrx_nonnull_unchecked_fields`, `ptrx_nonnull_from_ref_eq_new`, `ptrx_nonnull_from_mut_eq_ref`, `ptrx_nonnull_dangling_fields`, `ptrx_nonnull_as_ptr_fields`, `ptrx_nonnull_addr_eq`, `ptrx_nonnull_read_eq_as_ref`, `ptrx_nonnull_read_eq_ptr`, `ptrx_nonnull_write_eq_ptr`, `ptrx_nonnull_replace_eq_ptr`, `ptrx_nonnull_offset_fields`, `ptrx_nonnull_add_sub_eq_offset`, `ptrx_nonnull_offset_from_same_items`, `ptrx_nonnull_offset_from_unsigned_eq`, `ptrx_nonnull_map_addr_fields`, `ptrx_nonnull_with_addr_eq`, `ptrx_nonnull_expose_eq`, `ptrx_nonnull_with_exposed_fields`, `ptrx_nonnull_len_eq_ptr_len`, `ptrx_nonnull_is_empty_eq`, `ptrx_nonnull_is_aligned_eq`, `ptrx_nonnull_is_aligned_to_eq`, `ptrx_nonnull_align_offset_eq`, `ptrx_nonnull_slice_from_raw_parts_fields`, `ptrx_drop_in_place_valid`, `ptrx_drop_in_place_invalid`, `ptrx_drop_in_place_iff`, `ptrx_drop_in_place_examples`, `ptrx_drop_in_place_preserves_read`, `ptrx_unchecked_getters_eq`, `ptrx_unchecked_getters_examples`, `ptrx_write_items_length`, `ptrx_write_bytes_go_length`, `ptrx_write_bytes_nonpos`, `ptrx_write_bytes_length`, `ptrx_write_bytes_examples`, `ptrx_copy_nonpos`, `ptrx_write_list_go_some_length`, `ptrx_copy_length`, `ptrx_copy_aliases_delegate`, `ptrx_copy_examples`, `ptrx_nonnull_drop_in_place_iff`, `ptrx_nonnull_drop_in_place_examples`, `ptrx_nonnull_write_bytes_eq`, `ptrx_nonnull_write_bytes_examples`, `ptrx_nonnull_get_unchecked_mut_eq`, `ptrx_nonnull_get_unchecked_mut_examples`, `ptrx_nonnull_copy_aliases_delegate`, `ptrx_nonnull_copy_example`

Key laws: Validity iff/examples; null/dangling/from-addr; read/write/replace length and read-after-write; offset/add/sub cancellation and arithmetic; offset-from same/diff/antisymmetry; eq iff/refl/comm; guaranteed eq/ne; len/empty bounds; aligned/aligned-to; `ptrx_align_offset` normalizes the signed remainder with `ptrxNormalizeMod` into `[0, align)` and returns an offset in `0..align-1` for positive or negative addresses (examples include negative positions); cast/map-addr/provenance/as-ptr; split-at-mut bounds/unchecked; to-raw-parts; NonNull constructor/as/read/write/replace/offset/... round-trips.

Gaps / simplifications: Real pointer provenance, aliasing/borrowing, allocation lifetime, memory safety/UB and platform pointer layout are not modelled. `ptrx_align_offset` now normalizes negative remainders so it never returns an offset greater than `align`; `ptrx_is_aligned_to` still requires positive alignment and checks byte address `(pos*8) % align == 0` (default alignment 8 makes every pointer aligned), unsigned offset/byte-offset functions still delegate to signed offset-from, and NonNull raw/unchecked constructors bypass validity.

### `miscx.x`

Source scope: identity/conversion/clone/borrow traits, comparisons, `MiscResult`, Option/Result expect/unwrap helpers, iterator record constructors, `Any` TypeId/is/downcast, Step forward/back/checked/overflowing/steps-between, checked add/sub, peekable peek-mut, rev-into-inner, from-coroutine, sum-integers, Locality, NonZero, parse/try-from error kinds, SystemRng, RangePattern, formatting/args/concat/file/line/column/module/stringify, matches/assert-matches, ascribe/try/thread-local, compiler copy/move/wrap/unwrap, todo/unimplemented/unreachable/compile-error, cfg/cfg-select, log/trace, view/pattern types, pointer mask, unsafe precondition.

Modeled definitions/records/constants (124): `miscxIdentity`, `miscxClone`, `miscxCloneFrom`, `miscxBorrow`, `miscxBorrowMut`, `miscxFrom`, `miscxInto`, `miscxTryFrom`, `miscxTryInto`, `miscxDefaultValue`, `miscxEq`, `miscxNe`, `miscxLt`, `miscxLe`, `miscxGt`, `miscxGe`, `MiscResult`, `miscxOptionExpect`, `miscxOptionUnwrap`, `miscxOptionUnwrapUnchecked`, `miscxResultExpect`, `miscxResultUnwrap`, `miscxResultUnwrapUnchecked`, `miscxResultExpectErr`, `miscxResultUnwrapErr`, `miscxResultUnwrapErrUnchecked`, `miscxOptionItems`, `miscxOptionFlattenItems`, `OptionIntoIter`, `OptionIter`, `OptionIterMut`, `OptionFlatten`, `ResultIntoIter`, `ResultIter`, `ResultIterMut`, `miscxOptionIntoIter`, `miscxOptionIter`, `miscxOptionIterMut`, `miscxOptionFlatten`, `miscxResultItems`, `miscxResultIntoIter`, `miscxResultIter`, `miscxResultIterMut`, `miscxAnyTypeId`, `miscxAnyIs`, `miscxAnyDowncastRef`, `miscxAnyDowncastMut`, `miscxAnyDowncast`, `miscxAnyDowncastUnchecked`, `miscxTryAsDyn`, `miscxTryAsDynMut`, `miscxStepForward`, `miscxStepForwardUnchecked`, `miscxStepBackward`, `miscxStepBackwardUnchecked`, `miscxCheckedAdd`, `miscxCheckedSub`, `miscxStepForwardChecked`, `miscxStepBackwardChecked`, `miscxStepForwardOverflowing`, `miscxStepBackwardOverflowing`, `miscxStepStepsBetween`, `miscxPeekablePeekMut`, `miscxRevIntoInner`, `miscxFromCoroutine`, `miscxSumIntegers`, `Locality`, `miscxLocalityL1`, `miscxLocalityL2`, `miscxLocalityL3`, `NonZeroValue`, `miscxNonZeroNew`, `miscxNonZeroGet`, `miscxNonZeroCastSigned`, `miscxNonZeroCastUnsigned`, `IntErrorKindValue`, `ParseIntError`, `TryFromIntError`, `miscxIntErrorKindEmpty`, `miscxIntErrorKindInvalidDigit`, `miscxIntErrorKindNegOverflow`, `miscxIntErrorKindNotAPowerOfTwo`, `miscxIntErrorKindPosOverflow`, `miscxIntErrorKindZero`, `miscxParseIntErrorKind`, `miscxTryFromIntErrorKind`, `SystemRng`, `miscxSystemRngNew`, `RangePattern`, `miscxRangePatternNew`, `miscxRangePatternMax`, `miscxRangePatternMin`, `miscxRangePatternSubOne`, `miscxFormatArgs`, `miscxFormat`, `miscxConstFormatArgs`, `miscxConcatParts`, `miscxFile`, `miscxLine`, `miscxColumn`, `miscxModulePath`, `miscxStringify`, `miscxMatches`, `miscxAssertMatches`, `miscxTypeAscribe`, `miscxTryValue`, `miscxThreadLocal`, `miscxDirectConstArg`, `miscxCompilerCopy`, `miscxCompilerMove`, `miscxWrapBinder`, `miscxUnwrapBinder`, `miscxTodo`, `miscxUnimplemented`, `miscxUnreachable`, `miscxCompileError`, `miscxCfg`, `miscxCfgSelect`, `miscxLogSyntax`, `miscxTraceMacros`, `miscxViewType`, `miscxPatternType`, `miscxPointerMask`, `miscxAssertUnsafePrecondition`

Theorem names (86): `miscx_identity_group`, `miscx_clone_from_returns_source`, `miscx_default_value`, `miscx_eq_iff`, `miscx_ne_iff`, `miscx_lt_iff`, `miscx_le_iff`, `miscx_gt_iff`, `miscx_ge_iff`, `miscx_comparison_examples`, `miscx_option_expect_some`, `miscx_option_expect_none`, `miscx_option_expect_eq`, `miscx_option_unwrap_eq`, `miscx_result_expect_ok`, `miscx_result_expect_error`, `miscx_result_expect_err_ok`, `miscx_result_expect_err_error`, `miscx_result_unwrap_examples`, `miscx_option_items_some`, `miscx_option_items_none`, `miscx_option_flatten_items_some_some`, `miscx_option_flatten_items_some_none`, `miscx_option_flatten_items_none`, `miscx_option_iterators_items`, `miscx_option_iterators_some`, `miscx_result_iterators_items`, `miscx_result_iterators_examples`, `miscx_any_type_id_fields`, `miscx_any_is_iff`, `miscx_any_downcast_ref_iff`, `miscx_any_downcast_ok`, `miscx_any_downcast_error`, `miscx_any_helpers_examples`, `miscx_step_forward_eq`, `miscx_step_backward_eq`, `miscx_checked_add_in_range`, `miscx_checked_add_overflow`, `miscx_checked_sub_in_range`, `miscx_checked_arithmetic_examples`, `miscx_overflowing_in_range`, `miscx_steps_between_forward`, `miscx_steps_between_backward`, `miscx_step_examples`, `miscx_peekable_peek_mut_nil`, `miscx_peekable_peek_mut_append`, `miscx_peekable_peek_mut_examples`, `miscx_rev_into_inner_reverse`, `miscx_rev_into_inner_length`, `miscx_rev_into_inner_examples`, `miscx_from_coroutine_single`, `miscx_sum_integers_nil`, `miscx_sum_integers_cons`, `miscx_sum_integers_append`, `miscx_sum_integers_examples`, `miscx_locality_constants`, `miscx_nonzero_new_zero`, `miscx_nonzero_new_nonzero`, `miscx_nonzero_new_iff`, `miscx_nonzero_get_roundtrip`, `miscx_nonzero_examples`, `miscx_int_error_kind_constructors`, `miscx_parse_int_error_kind_examples`, `miscx_try_from_int_error_kind_examples`, `miscx_system_rng_new_marker`, `miscx_range_pattern_new_fields`, `miscx_range_pattern_bounds`, `miscx_format_identities`, `miscx_concat_parts_nil`, `miscx_concat_parts_cons`, `miscx_concat_parts_single`, `miscx_concat_parts_examples`, `miscx_location_placeholders`, `miscx_matches_eq`, `miscx_assert_matches_true`, `miscx_assert_matches_false`, `miscx_more_identities`, `miscx_macro_traps`, `miscx_cfg_true`, `miscx_cfg_select_true`, `miscx_cfg_select_false`, `miscx_log_trace_identity`, `miscx_view_pattern_types`, `miscx_pointer_mask_examples`, `miscx_assert_unsafe_precondition_true`, `miscx_assert_unsafe_precondition_false`

Key laws: identity/borrow/cast round-trips; comparison iff/examples; MiscResult/Option/Result expectations and unwrap laws; iterator constructors and flatten/into-iter; Any TypeId/is/downcast; Step forward/backward/checked overflow guards and steps-between; checked add/sub specs; peekable last-element behavior; rev/from-coroutine/sum laws; NonZero new/get/iff/roundtrip; error-kind mappings/examples; system-rng state; range-pattern bounds; formatting/parts placeholders; matches predicates; pointer-mask bit examples; unsafe precondition.

Gaps / simplifications: source macro/compiler/runtime behavior, dynamic Any/type_name, real RNG, lazy iterators, formatting runtime and platform/timing helpers are abstracted. Source findings: `peekable_peek_mut` returns `items[length-1]` (last element, likely intended current peek); `parse_int_error_kind` maps status 2 to pos_overflow and 3 to neg_overflow (while enum order places neg before pos) and defaults to not_a_power_of_two; `try_from_int_error_kind` maps 0 to pos_overflow and all nonzero to neg_overflow; several formatting/file/line/module placeholders are static model values.

### `testing.x`

Source scope: assertion outcome model `TestOutcome`, `testingFail`, failure detail, is-true/is-false/equal/not-equal/is-none/is-some, abs-diff and `testingCloseEnough`.

Modeled definitions/records/constants (11): `TestOutcome`, `testingFail`, `testingFailureDetail`, `testingIsTrue`, `testingIsFalse`, `testingEqual`, `testingNotEqual`, `testingIsNone`, `testingIsSome`, `testingAbsDiff`, `testingCloseEnough`

Theorem names (32): `testOutcome_fail_ne_ok`, `testOutcome_ok_ne_fail`, `testing_fail_is_fail`, `testing_failure_detail_empty`, `testing_failure_detail_nonempty`, `testing_is_true_accepts`, `testing_is_true_rejects_empty_message`, `testing_is_true_rejects_with_message`, `testing_is_true_ok_iff`, `testing_is_false_accepts`, `testing_is_false_rejects_empty`, `testing_is_false_rejects_with_message`, `testing_is_false_ok_iff`, `testing_equal_accepts`, `testing_equal_ok_iff`, `testing_equal_failure`, `testing_not_equal_ok_iff`, `testing_not_equal_failure`, `testing_is_none_accepts`, `testing_is_none_rejects_some`, `testing_is_none_ok_iff`, `testing_is_some_accepts`, `testing_is_some_rejects_none`, `testing_is_some_rejects_none_empty`, `testing_is_some_ok_iff`, `testing_abs_diff_symm`, `testing_abs_diff_nonneg`, `testing_close_enough_negative_tolerance`, `testing_close_enough_ok_iff`, `testing_close_enough_nan`, `testing_close_enough_examples`, `testing_message_examples`

Key laws: outcome ok/fail distinction and failure detail; true/false/equal/not-equal/none/some acceptance/rejection iff and message format examples; abs-diff nonnegative; close-enough tolerance/NaN (`Option Int`) and ok iff laws.

Gaps / simplifications: actual test runner output/failure formatting, float IEEE semantics and NaN representation are modelled via an `Option Int` sentinel; no test registry or process exit behavior.

### `testing_ext.x`

Source scope: test state runner, logs/output/errors/skip/parallel/helper/attr cleanup and cleanup execution, external temp/artifact/env/chdir effects, run/run-tests, timer reset/start/stop/elapsed, benchmark stepping/metrics/allocs/results/from, PB helper, internal test/benchmark/example/fuzz constructors, testing flags/parallelism/clamp workers, coverage association/register/state/reset/discard/zero, block pairs/coverage counts/examples, allocs-per-run pair model, example pass/run-examples, fuzz seed model.

Modeled definitions/records/constants (103): `TestState`, `TestingBenchmarkResult`, `testingExtNew`, `testingExtNewBenchmark`, `testingExtName`, `testingExtLogs`, `testingExtFailed`, `testingExtSkipped`, `testingExtParallelism`, `testingExtContext`, `testingJoinLines`, `testingExtOutput`, `testingExtLog`, `testingExtError`, `testingExtFail`, `testingExtFatal`, `testingExtFailNow`, `testingExtSkip`, `testingExtParallel`, `testingExtHelper`, `testingExtAttr`, `testingExtCleanup`, `testingExtRunCleanups`, `testingExtTempDirFrom`, `testingExtArtifactDirFrom`, `testingExtSetenvFrom`, `testingExtChdirFrom`, `testingExtRun`, `testingExtRunTests`, `testingExtResetTimer`, `testingExtStartTimer`, `testingExtStopTimer`, `testingExtElapsed`, `testingExtBenchmarkNext`, `testingExtSetBytes`, `testingExtReportMetric`, `testingExtReportAllocs`, `testingExtResult`, `testingExtResultNsPerOp`, `testingExtResultAllocedBytesPerOp`, `testingExtResultAllocsPerOp`, `testingExtBenchmarkFrom`, `PB`, `testingExtNewPb`, `testingExtPbNext`, `InternalTest`, `InternalBenchmark`, `InternalExample`, `InternalFuzzTarget`, `testingExtInternalTest`, `testingExtInternalBenchmark`, `testingExtInternalExample`, `testingExtInternalFuzzTarget`, `TestingFlags`, `TESTING_EXT_FLAGS`, `testingExtFlagsStoreShort`, `testingExtFlagsStoreVerbose`, `testingExtFlagsStoreTesting`, `testingExtShort`, `testingExtVerbose`, `testingExtTesting`, `testingExtSetShort`, `testingExtSetVerbose`, `testingExtSetTesting`, `testingExtSetParallelism`, `testingExtClampWorkers`, `TestingCoverBlock`, `testingCoverBlock`, `TestingCover`, `testingAssocBlocksLookup`, `testingAssocCountersLookup`, `testingAssocBlocksSet`, `testingAssocCountersSet`, `testingExtFreshCover`, `testingExtCoverRegister`, `TestingCoverState`, `testingExtCoverStore`, `testingExtCoverMode`, `testingExtCoverBlocks`, `testingExtCoverCounters`, `testingExtCoverCoveredPackages`, `testingExtCoverSetActive`, `testingExtResetCoverState`, `testingExtDiscardCover`, `testingExtZeroCounters`, `testingExtCoverReset`, `testingExtBlockPairs`, `testingExtCoverageCountsFrom`, `testingExtCoverageCounts`, `testingExtCoverExample`, `testingExtCoverage`, `testingExtAllocsPerRunResult`, `testingExtSplitLinesAux`, `testingExtSplitLines`, `testingExtRemoveFirst`, `testingExtSameMultiset`, `testingExtExamplePasses`, `testingExtExampleABC`, `testingExtRunExamples`, `TestingF`, `testingExtFFAdd`, `testingExtFFuzz`, `testingExtFHasFuzzTarget`

Theorem names (121): `testing_ext_new_defaults`, `testing_ext_new_benchmark_fields`, `testing_ext_new_accessors`, `testing_join_lines_nil`, `testing_join_lines_single`, `testing_join_lines_cons`, `testing_join_lines_examples`, `testing_ext_output_eq`, `testing_ext_log_appends`, `testing_ext_error_fields`, `testing_ext_fail_fields`, `testing_ext_fatal_fields`, `testing_ext_fail_now_fields`, `testing_ext_skip_empty_message`, `testing_ext_skip_with_message`, `testing_ext_skip_preserves_failed`, `testing_ext_parallel_sets_flag`, `testing_ext_helper_increments`, `testing_ext_helper_twice`, `testing_ext_attr_appends`, `testing_ext_cleanup_appends`, `testing_ext_run_cleanups_fields`, `testing_ext_temp_dir_success`, `testing_ext_temp_dir_failure`, `testing_ext_artifact_dir_eq`, `testing_ext_setenv_fields`, `testing_ext_chdir_preserves_existing_saved`, `testing_ext_chdir_saves_first_directory`, `testing_ext_chdir_no_current`, `testing_ext_run_failing`, `testing_ext_run_passing`, `testing_ext_run_tests_nil`, `testing_ext_run_tests_single_pass`, `testing_ext_run_tests_single_fail`, `testing_ext_reset_timer_fields`, `testing_ext_start_timer_none`, `testing_ext_start_timer_some`, `testing_ext_elapsed_none`, `testing_ext_elapsed_some`, `testing_ext_stop_timer_none`, `testing_ext_stop_timer_some_fields`, `testing_ext_reset_timer_elapsed`, `testing_ext_benchmark_next_exhausted`, `testing_ext_benchmark_next_progress`, `testing_ext_benchmark_next_starts_timer`, `testing_ext_benchmark_next_new`, `testing_ext_benchmark_next_new_examples`, `testing_ext_set_bytes_field`, `testing_ext_report_metric_appends`, `testing_ext_report_allocs_flag`, `testing_ext_result_fields`, `testing_ext_result_n_positive_loop`, `testing_ext_result_n_nonpositive_loop`, `testing_ext_result_ns_per_op_nonpos`, `testing_ext_result_ns_per_op_pos`, `testing_ext_result_ns_per_op_examples`, `testing_ext_result_accessors`, `testing_ext_benchmark_identity`, `testing_ext_new_pb_fields`, `testing_ext_pb_next_exhausted`, `testing_ext_pb_next_progress`, `testing_ext_pb_examples`, `testing_ext_internal_test_fields`, `testing_ext_internal_benchmark_fields`, `testing_ext_internal_example_defaults`, `testing_ext_internal_fuzz_target_fields`, `testing_ext_flags_initial`, `testing_ext_flags_store_short_get`, `testing_ext_flags_store_verbose_get`, `testing_ext_flags_store_testing_get`, `testing_ext_flags_set_get`, `testing_ext_set_parallelism_nonpos`, `testing_ext_set_parallelism_positive`, `testing_ext_set_parallelism_roundtrip`, `testing_ext_clamp_workers_bounds`, `testing_ext_clamp_workers_examples`, `testing_assoc_blocks_lookup_set`, `testing_assoc_counters_lookup_set`, `testing_ext_fresh_cover_fields`, `testing_ext_cover_register_packages`, `testing_ext_cover_register_mem`, `testing_ext_cover_register_length`, `testing_ext_cover_register_blocks`, `testing_ext_cover_register_counters`, `testing_ext_cover_register_preserves`, `testing_ext_cover_store_fields`, `testing_ext_cover_accessors`, `testing_ext_cover_set_active_fields`, `testing_ext_reset_cover_state_fields`, `testing_ext_discard_cover_fields`, `testing_ext_zero_counters_lookup`, `testing_ext_cover_reset_lookup`, `testing_ext_cover_reset_preserves`, `testing_ext_block_pairs_nil_left`, `testing_ext_block_pairs_nil_right`, `testing_ext_block_pairs_single_positive`, `testing_ext_block_pairs_single_nonpositive`, `testing_ext_block_pairs_bounds`, `testing_ext_coverage_counts_from_nil`, `testing_ext_coverage_register_single`, `testing_ext_coverage_fresh`, `testing_ext_cover_example_counts`, `testing_ext_coverage_zero_total`, `testing_ext_coverage_nonzero_total`, `testing_ext_coverage_examples`, `testing_ext_allocs_per_run_nonpos`, `testing_ext_allocs_per_run_negative_delta`, `testing_ext_allocs_per_run_nonnegative`, `testing_ext_allocs_per_run_examples`, `testing_ext_same_multiset_examples`, `testing_ext_example_passes_empty_output`, `testing_ext_example_passes_empty_actual`, `testing_ext_example_passes_ordered_same`, `testing_ext_example_passes_unordered_multiset`, `testing_ext_example_passes_ordered_different`, `testing_ext_example_passes_examples`, `testing_ext_run_examples_nil`, `testing_ext_run_examples_cons`, `testing_ext_run_examples_true_iff`, `testing_ext_f_add_appends`, `testing_ext_f_fuzz_sets_flag`

Key laws: TestState field accessors and log/fail/skip/parallel/helper/attr transitions; cleanup execution; external effect wrappers; run-test aggregation; timer arithmetic/elapsed; benchmark progress/timing/result ratios; flags setters/clamping; coverage lookup/set/register/counts/coverage; block-pairs bounds; zero-counter/counter-reset; example comparison: ordered examples require exact output string equality, unordered examples compare lines as a multiset with multiplicity via split/remove-first matching, and empty expected/actual output skips comparison; run-examples true iff; fuzz seed append/flag.

Gaps / simplifications: Actual runtime test harness, timing/wall clock, filesystem/env, process cleanup effects, parallel scheduling and GC allocation statistics are abstracted/parameterized. Result ratios/coverage are abstract counts/options rather than float division; allocs-per-run is a numerator/denominator pair. The former length-only unordered comparison was replaced by `testing_ext_same_line_multiset`, so equal-length wrong output no longer passes; unordered comparison is at line granularity with duplicate lines accounted for. Coverage still returns 0.0 when total=0 and `allocs_per_run` returns 0.0 for runs<=0 or negative delta.

### `hashif.x`

Source scope: FNV-1a 64 digest (`hash_fnv1a_64_value`/`hashifDigest`), little-endian low-byte loops, `hashif_hash_sum`/`sum32`/`sum64`, hash/hash32/hash64 states accessors/reset/write, `XofState` write/read, `Cloner` clone/access/reset/write/sum, constructors (`hashif_new_*`).

Modeled definitions/records/constants (47): `hashifMask64`, `hashifDigestGo`, `hashifDigest`, `hashifLowBytesAux`, `hashifLowBytes`, `hashifTakeLow`, `hashifSumBytes`, `HashState`, `Hash32State`, `Hash64State`, `XofState`, `Cloner`, `hashifHashBlockSize`, `hashifHashSize`, `hashifHashReset`, `hashifHashWrite`, `hashifHashSum`, `hashifHashSum32`, `hashifHashSum64`, `hashifHash32BlockSize`, `hashifHash32Size`, `hashifHash32Reset`, `hashifHash32Write`, `hashifHash32Sum32`, `hashifHash32Sum`, `hashifHash64BlockSize`, `hashifHash64Size`, `hashifHash64Reset`, `hashifHash64Write`, `hashifHash64Sum64`, `hashifHash64Sum`, `hashifXofWrite`, `hashifXofOffset`, `hashifXofFillAt`, `HashifXofReadResult`, `hashifXofRead`, `hashifClonerClone`, `hashifClonerBlockSize`, `hashifClonerSize`, `hashifClonerReset`, `hashifClonerWrite`, `hashifClonerSum`, `hashifNewHash`, `hashifNewHash32`, `hashifNewHash64`, `hashifNewXof`, `hashifNewCloner`

Theorem names (79): `hashif_digest_go_nil`, `hashif_digest_go_cons`, `hashif_digest_append`, `hashif_digest_go_lt`, `hashif_digest_lt`, `hashif_digest_examples`, `hashif_low_bytes_aux_length`, `hashif_low_bytes_length`, `hashif_low_bytes_aux_lt`, `hashif_low_bytes_lt`, `hashif_low_bytes_examples`, `hashif_take_low_no_trunc`, `hashif_take_low_length`, `hashif_take_low_length_full`, `hashif_sum_bytes_length`, `hashif_sum_bytes_full_ge_eight`, `hashif_sum_bytes_nonpositive`, `hashif_sum_bytes_lt`, `hashif_sum_bytes_trunc_eq_take`, `hashif_sum_size_four_low_bytes`, `hashif_hash_block_size_spec`, `hashif_hash_size_spec`, `hashif_hash_reset_data`, `hashif_hash_reset_preserves`, `hashif_hash_reset_idempotent`, `hashif_hash_write_data`, `hashif_hash_write_length`, `hashif_hash_write_preserves`, `hashif_hash_write_data_length`, `hashif_hash_sum32_lt`, `hashif_hash_sum64_lt`, `hashif_hash_sum32_eq_mod`, `hashif_hash_write_sum64`, `hashif_hash32_block_size_spec`, `hashif_hash32_size_spec`, `hashif_hash32_reset_data`, `hashif_hash32_reset_preserves`, `hashif_hash32_write_data`, `hashif_hash32_write_length`, `hashif_hash32_sum32_lt`, `hashif_hash32_sum_length`, `hashif_hash32_sum_lt`, `hashif_hash32_sum_empty`, `hashif_hash64_block_size_spec`, `hashif_hash64_size_spec`, `hashif_hash64_reset_data`, `hashif_hash64_reset_preserves`, `hashif_hash64_write_data`, `hashif_hash64_write_length`, `hashif_hash64_sum64_lt`, `hashif_hash64_sum_length`, `hashif_hash64_sum_lt`, `hashif_hash64_sum_empty`, `hashif_xof_write_data`, `hashif_xof_write_length`, `hashif_xof_write_preserves`, `hashif_xof_fill_length`, `hashif_xof_read_count_eq_min`, `hashif_xof_read_count_le_eight`, `hashif_xof_read_count_le_length`, `hashif_xof_read_count_empty`, `hashif_xof_read_count_large`, `hashif_xof_read_out_length`, `hashif_xof_read_advances`, `hashif_xof_read_preserves_data`, `hashif_xof_read_uses_offset`, `hashif_xof_read_sequential_high_bytes`, `hashif_xof_read_examples`, `hashif_cloner_clone_eq`, `hashif_cloner_clone_fields`, `hashif_cloner_accessors`, `hashif_cloner_reset_data`, `hashif_cloner_reset_preserves`, `hashif_cloner_write_data`, `hashif_cloner_write_length`, `hashif_cloner_write_preserves`, `hashif_cloner_sum_spec`, `hashif_new_fields`, `hashif_new_cloner_roundtrip`

Key laws: Digest append and 64-bit range; low-byte construction/length/bounds/examples; `hash_sum` truncation selects the first/low-order `size` bytes of the 8-byte little-endian digest (`hashifTakeLow`); no truncation for size>=8/nonpositive; bytes < 256; size-4 low-byte example equals the low four bytes of the full digest; write append/length/preserve and digest incrementality; sum32 = sum64 mod 2^32 and bounds; hash32/hash64 sums lengths/bounds/empty examples; XOF count=min(len,8), length preservation, output bytes placed at stream positions `(read_pos % 8 + i) % 8` with normalized nonnegative offset, sequential reads advance to high bytes, read_pos advance, preserves data, examples; clone equals source, reset clears data preserving sizes, cloner write/sum delegation; constructor fields.

Gaps / simplifications: Actual mutable byte buffers/aliasing, hash interface dispatch/callback records, `hash.fnv1a_64` implementation beyond the FNV-1a recurrence (cross-checked against existing FNV ledgers), allocation and runtime `_runtime_bytes_set` are not modelled. `hashif_hash_sum` now slices the low-order bytes for `0 < size < 8` (so size 4 matches the full digest's first four bytes); `hashif_xof_read` writes sequential 8-byte digest stream positions based on normalized `read_pos` and advances `read_pos` by the emitted count.

### `jsonio.x`

Source scope: `jsonio_skip_space`, `jsonio_valid` dispatch, `jsonio_compact`, `jsonio_indent`, `jsonio_html_escape`, `jsonio_next_token` plus string/number scanners, token constants/result records, `jsonio_syntax_error_string`, `jsonio_new_decode_state`, `jsonio_unquote_string`, and parse-int/float token delegates.

Modeled definitions/records/constants (76): `JsonSyntaxError`, `JsonDecodeState`, `JsonStreamToken`, `JSONIO_DELIM_LEFT`, `JSONIO_DELIM_RIGHT`, `JSONIO_TOKEN_STRING`, `JSONIO_TOKEN_NUMBER`, `JSONIO_TOKEN_BOOL`, `JSONIO_TOKEN_NULL`, `jsonioIsSpace`, `jsonioIsDigit`, `jsonioSlice`, `jsonioAt`, `jsonioSkipSpaceFrom`, `jsonioSkipSpace`, `jsonioNextNonspaceIndex`, `jsonioCompactNextIn`, `jsonioCompactNextEsc`, `jsonioCompactGo`, `jsonioStripWs`, `JSONIO_INVALID_JSON`, `jsonioCompact`, `jsonioRepeat`, `jsonioIndentRepeatPositive`, `jsonioDropSpaces`, `jsonioIsEmptyContainer`, `jsonioIndentGoAux`, `jsonioIndentGo`, `jsonioIndentResult`, `jsonioHtmlLt`, `jsonioHtmlGt`, `jsonioHtmlAmp`, `jsonioEscapeHtml`, `jsonioNewDecodeState`, `jsonioIsHexChar`, `jsonioScanStringAuxGo`, `jsonioScanStringAux`, `jsonioDigitsEnd`, `jsonioIsTokenBoundaryChar`, `jsonioTokenBoundary`, `jsonioScanNumberExponent`, `jsonioScanNumberFraction`, `jsonioFinishNumber`, `jsonioScanNumber`, `jsonioKeywordAt`, `jsonioEofMessage`, `jsonioUnterminatedStringMessage`, `jsonioInvalidStringMessage`, `jsonioInvalidCharMessage`, `jsonioInvalidNumberMessage`, `jsonioStreamToken`, `jsonioToken`, `JsonTokenResult`, `JsonTokenOutcome`, `jsonioSkipSeparatorsAux`, `jsonioSkipSeparators`, `jsonioNextTokenFrom`, `jsonioNextToken`, `jsonioValidResult`, `jsonioSyntaxErrorString`, `JsonStringResult`, `jsonioQuotedStringError`, `jsonioInvalidEscapeError`, `jsonioInvalidUnicodeEscapeError`, `jsonioHexVal`, `jsonioHex4`, `jsonioHexDigit`, `jsonioParseHex4`, `jsonioPrependResult`, `jsonioUnquoteDecode`, `jsonioDropTrailingQuote`, `jsonioUnquoteInnerOf`, `jsonioUnquoteString`, `jsonioParseIntToken`, `jsonioParseFloatStatus`, `jsonioParseFloatToken`

Theorem names (111): `list_takeWhile_length_le`, `list_takeWhile_nil_of_all_false`, `jsonio_constants_distinct`, `jsonio_is_space_iff`, `jsonio_is_space_examples`, `jsonio_is_digit_iff`, `jsonio_is_digit_examples`, `jsonio_slice_length_le`, `jsonio_slice_length_le_source`, `jsonio_slice_examples`, `jsonio_at_eq_if`, `jsonio_skip_space_from_ge`, `jsonio_skip_space_ge`, `jsonio_skip_space_from_ge_length`, `jsonio_skip_space_from_le_length`, `jsonio_skip_space_le_length`, `jsonio_skip_space_from_no_space`, `jsonio_skip_space_examples`, `jsonio_next_nonspace_index_ge`, `jsonio_next_nonspace_index_le`, `jsonio_next_nonspace_index_eq_skip_space`, `jsonio_next_nonspace_index_no_space`, `jsonio_next_nonspace_index_examples`, `jsonio_compact_go_inside_cons`, `jsonio_compact_go_outside_space`, `jsonio_compact_go_length_le`, `jsonio_strip_ws_length_le`, `jsonio_compact_go_no_space`, `jsonio_strip_ws_no_space`, `jsonio_compact_invalid`, `jsonio_compact_valid`, `jsonio_compact_dst_prefix`, `jsonio_compact_dst_example`, `jsonio_strip_ws_examples`, `jsonio_repeat_length`, `jsonio_repeat_examples`, `jsonio_indent_repeat_nonpos`, `jsonio_indent_repeat_pos`, `jsonio_indent_repeat_examples`, `jsonio_indent_invalid`, `jsonio_indent_valid`, `jsonio_indent_dst_prefix`, `jsonio_indent_dst_example`, `jsonio_indent_go_inside_cons`, `jsonio_indent_go_outside_space`, `jsonio_indent_empty_object_example`, `jsonio_indent_empty_array_example`, `jsonio_indent_nested_empty_example`, `jsonio_indent_object_example`, `jsonio_indent_array_example`, `jsonio_indent_string_example`, `jsonio_escape_html_append`, `jsonio_html_replacement_no_special`, `jsonio_html_gt_replacement_no_special`, `jsonio_html_amp_replacement_no_special`, `jsonio_escape_html_no_raw_special`, `jsonio_escape_html_eq_self_of_no_special`, `jsonio_escape_html_idempotent`, `jsonio_escape_html_length_ge`, `jsonio_escape_html_examples`, `jsonio_new_decode_state_fields`, `jsonio_scan_string_aux_nil`, `jsonio_scan_string_aux_hex_progress`, `jsonio_scan_string_aux_bounds`, `jsonio_scan_string_aux_examples`, `jsonio_digits_end_bounds`, `jsonio_digits_end_examples`, `jsonio_is_token_boundary_char_iff`, `jsonio_scan_number_examples`, `jsonio_keyword_at_iff`, `jsonio_token_offset`, `jsonio_next_token_eof`, `jsonio_next_token_examples_eof`, `jsonio_next_token_examples_delims`, `jsonio_next_token_examples_separators`, `jsonio_next_token_examples_strings`, `jsonio_next_token_offset_examples`, `jsonio_next_token_examples_numbers`, `jsonio_next_token_examples_keyword_boundary`, `jsonio_next_token_examples_object_stream`, `jsonio_valid_result_ok`, `jsonio_valid_result_error`, `jsonio_valid_result_iff`, `jsonio_syntax_error_string_spec`, `jsonio_syntax_error_string_example`, `jsonio_hex_val_examples`, `jsonio_hex4_examples`, `jsonio_hex_digit_examples`, `jsonio_hex_digit_eq_hex_val`, `jsonio_hex_val_lt_16`, `jsonio_hex_digit_bounds`, `jsonio_parse_hex4_neg`, `jsonio_parse_hex4_oob`, `jsonio_parse_hex4_examples`, `jsonio_parse_hex4_hex4`, `jsonio_drop_trailing_quote_append`, `jsonio_unquote_inner_of_quoted`, `jsonio_unquote_decode_no_backslash`, `jsonio_unquote_string_quoted`, `jsonio_unquote_string_invalid_examples`, `jsonio_unquote_string_valid_examples`, `jsonio_unquote_string_escape_errors`, `jsonio_parse_int_token_spec`, `jsonio_parse_int_token_examples`, `jsonio_parse_float_status_ok`, `jsonio_parse_float_status_out_of_range`, `jsonio_parse_float_status_invalid`, `jsonio_parse_float_token_delegates`, `jsonio_parse_float_token_ok`, `jsonio_parse_float_token_out_of_range`, `jsonio_parse_float_token_invalid`

Key laws: Space/digit predicates; slice bounds; skip-space bounds/examples; compact state transitions, outside-space removal, length<=input, valid/invalid, destination prefix appended before output; repeat/indent transitions and indentation examples, destination prefix and indent prefix appended; empty containers `{}`/`[]` (including whitespace inside and nested empty objects) emit no interior newline via `jsonioDropSpaces`/`jsonioIsEmptyContainer` (`jsonio_indent_empty_object_example`, `jsonio_indent_empty_array_example`, `jsonio_indent_nested_empty_example`) while nonempty objects/arrays keep newline/indent output; HTML escape append/length/no-raw-special/idempotence/examples; string-scan validates raw control characters (`< 0x20`) and escape validity including `\uXXXX` hex digits via `jsonioScanStringAuxGo` (`jsonio_scan_string_aux_hex_progress`, `jsonio_scan_string_aux_bounds`, `jsonio_scan_string_aux_examples`); token boundary predicate; strict number scanner grammar (optional minus, no leading zero before digit, fraction/exponent require digits, token boundary required) with invalid-number error examples; keyword boundary matching; token stream skips whitespace plus `:`/`,` separators and returns delimiters/strings/numbers/keywords with offsets; successful token decoding updates decode-state `offset` to the last token end (`jsonio_next_token_offset_examples`), while errors/EOF preserve prior offset; invalid/unterminated string returns `jsonioInvalidStringMessage` at the string content offset; syntax-error strings; hex digit/hex4 helpers; unquote handles `\b`/`\f`/escapes and `\uXXXX` including surrogate pair synthesis, rejects invalid escapes, bad hex, lone/trailing high surrogate and high-plus-nonlow errors; parse-int spec/examples and float status/ok/out-of-range/invalid routing.

Gaps / simplifications: `jsonio_valid` delegates to `json.parse`, so validity is represented by `jsonioValidResult` and compact/indent wrappers take/validate via that precondition; the full JSON parser/serializer is out of scope. `jsonio_compact`/`jsonio_indent` append a non-empty `dst` prefix (indent also appends `prefix`), and the dead `is_key` code was removed. `jsonio_next_token` skips `:` and `,` separators, enforces keyword token boundaries (`truex` is rejected), enforces strict JSON number syntax (`1.`, `1e`, `1e+`, leading zeros rejected), validates string token raw control chars/escapes/`\uXXXX` with a shared invalid-string message, and updates decode-state `offset` on successful tokens (errors and EOF leave prior offset). Indent detects empty `{}`/`[]` (including skipped whitespace) and emits no interior newline. `jsonio_unquote_string` decodes all standard escapes and `\uXXXX` surrogate pairs and rejects invalid escapes/unicode; `jsonio_parse_float_token` parameterizes the runtime float status/value.

## Source findings and regression status

The initial modelling pass reported concrete defects and quirks. The authorized
follow-up fixed the feasible items in twelve source modules, updated
`formal/XDesign/StdlibCompatLang.lean` and this ledger, added focused regression
coverage in `test/stdlib/compat_lang_fixes_test.x`, and updated
`test/stdlib/doccomment_test.x`. A residual pass additionally fixed the unsigned
fromfp error message in `cmath.x`, added a stateful surrogate continuation API
in `cwchar.x`, and fixed jsonio string-token validation, decode-state `offset`
tracking and empty-container indentation in `jsonio.x`; it updated this Lean file
and ledger and added `test/stdlib/residual_fixes_test.x`. A wave-3 formal sync
updated the Lean models and proofs for `ptrx_drop_in_place`/`ptrx_new` validity
guards and the unchecked/write/copy/NonNull pointer helpers, unified panicx
message entry points through the single `panicxPanic` sink, modeled the exact
cmath fromfp diagnostic messages (including `"rounded value is negative"`),
proved cwchar stateful continuation/invalid/stateless-wrapper contracts, and
added jsonio next-nonspace, hex-digit and parse-hex4 helpers. Compiler runtime
and `formal/XDesign.lean` were not edited. No commit was made.
### Fixed in the follow-up source pass

| Source | Fix reflected in source, Lean model and regression tests |
| --- | --- |
| `stdlib/ext/compat-c/cmath.x` | Unsigned fromfp error message now says "rounded value is negative" (zero is accepted), matching the `< 0.0` check; regression in `test/stdlib/residual_fixes_test.x`. |
| `stdlib/core/lang/limits.x` | `LIMITS_LONG_MAX/MIN` and `LIMITS_ULONG_MAX` are now 64-bit and consistent with `LONG_WIDTH`/`ULONG_WIDTH`; unsigned 64-bit maxima are documented consistently as the `-1` all-ones sentinel for signed X `integer`. |
| `stdlib/core/lang/cmp.x` | `cmp_compare` now detects NaN with `a != a` / `b != b`: NaN compares greater than non-NaN, equal to NaN, implementing the documented total order matching comments/Go. |
| `stdlib/ext/compat-c/fenv.x` | `FENV_ALL_EXCEPT` is now `61`, the exact OR of the five named exception flags, and `fenv_test_except`/`fenv_clear_except` defaults use it; Windows mapping no longer has an unused-bit round-trip loss. |
| `stdlib/ext/compat-c/cstdlib.x` | `getenv_s` reports the required byte length in `Error.code`/`Error.message` with `out_of_range` when `dest_size <= 0` or `needed > dest_size`; missing variables still return `ok("")`; comment and implementation now agree. |
| `stdlib/ext/compat-c/cwchar.x` | Capacity and count checks use UTF-16 code units (`utf8.utf16_length`/`utf8.to_utf16`); copy writes UTF-16LE units plus a two-byte NUL; `mbrtoc16` rejects surrogate scalar values; `c16rtomb_pair` combines valid surrogate pairs; `wcsncpy_s`/`wcsncat_s` compare `count` to UTF-16 length; residual pass added `cwchar_mbrtoc16_state(mutable state, text)` with pending low-surrogate continuation (returns `-3` and clears state), while stateless `cwchar_mbrtoc16` is preserved. |
| `stdlib/ext/compat-c/cthreads.x` | `thrd_sleep` converts the fractional part of `seconds` to nanoseconds and passes the total duration to `thread.sleep` instead of dropping sub-second fractions. |
| `stdlib/core/lang/doccomment.x` | `is_heading` accepts one or more `#` followed by a space and non-empty title text (`## Title` now recognized), the dead `while ... break` loop in `parse` was removed, and `doc_link_default_url` normalizes the base trailing slash and empty import/name paths without duplicate `/`. |
| `stdlib/core/lang/error3x.x` | `provide`, `is`, `downcast_ref`, `downcast_mut` and `downcast` share `error3x_matches_type` (`error.message == type_name`); a matching `provide` updates the first provided slot instead of being a no-op, and `is`/downcast agree. |
| `stdlib/core/lang/ptrx.x` | `ptrx_align_offset` normalizes the signed remainder into `[0, align)` so negative addresses return an offset in `0..align-1` (never greater than `align`). |
| `stdlib/core/lang/testing_ext.x` | Unordered example comparison uses `testing_ext_same_line_multiset` (line multiset with multiplicity) instead of comparing only output lengths. |
| `stdlib/core/data/hashif.x` | `hash_sum` truncates to the first/low-order `size` bytes of the little-endian digest; `xof_read` writes at stream positions based on normalized `read_pos % 8` and advances `read_pos` so sequential reads emit high bytes next. |
| `stdlib/core/data/jsonio.x` | `compact`/`indent` append the `dst` prefix (indent also `prefix`); dead `is_key` code removed; `next_token` skips colon/comma separators with `state.pos` updated, validates keyword boundaries and strict JSON number grammar; `unquote` decodes standard escapes and `\uXXXX` surrogate pairs and rejects malformed escapes/unicode; residual pass added string-token raw-control/escape/`\uXXXX` validation, decode-state `offset` updates for successful tokens, and empty-container (`{}`/`[]`) indent without interior newline. |

### Remaining findings / documented limitations

| Source | Remaining finding or residual limitation |
| --- | --- |
| `stdlib/ext/compat-c/cstdio.x:243-280` | `strip_fraction_zeros` returns the original for `"."`/`".00"`; `trim_hex_tail` returns `""` when trimmed suffix length is <=1 (unchanged). |
| `stdlib/ext/compat-c/cstdlib.x` memalignment | `memalignment` uses a size heuristic (<=0 to 0, 1..15 to 8, >=16 to 16) rather than the C23 pointer contract; `getenv_s` keeps `Result<string, Error>` so required length is carried in `Error.code`/message rather than a separate out-parameter. |
| `stdlib/ext/compat-c/cwchar.x` `mbrtoc16` | The stateless `cwchar_mbrtoc16` wrapper remains high-surrogate-only for API compatibility (use `cwchar_mbrtoc16_state` for low-surrogate continuation); platform `wchar_t` widths/locale multibyte behavior are abstracted. |
| `stdlib/ext/compat-c/fenv.x` | `fenv_from_platform_round` returns unknown nonzero platform rounding codes unchanged by design; actual platform detection/FPU access is runtime. |
| `stdlib/core/lang/limits.x` | Unsigned 64-bit maxima use the signed `-1` all-ones bit pattern; nonnegative values above `INT64_MAX` are not directly representable as X signed 64-bit integers. |
| `stdlib/ext/compat-c/cthreads.x` | Fractional nanosecond conversion truncates to integer nanoseconds; wall-clock sleep and OS scheduling are abstracted. |
| `stdlib/core/lang/ptrx.x` | `ptrx_is_aligned_to` requires positive alignment and checks `(pos*8) % align == 0` (default align 8 makes every pointer aligned); unsigned offset helpers still delegate to signed offset-from; NonNull raw/unchecked constructors bypass validity. |
| `stdlib/core/lang/doccomment.x` | `doccomment_default_lookup_package` returns `some(name)` for any name without external validation; full parser/printer and doc-link lookup callbacks are not modelled. |
| `stdlib/core/lang/testing_ext.x` | `testing_ext_coverage` returns 0.0 when total=0; `testing_ext_allocs_per_run` returns 0.0 for runs<=0 or negative delta; unordered comparison is line-granular (not sub-line reordering); timer/GC/env effects are external. |
| `stdlib/core/data/jsonio.x` | `jsonio_valid` abstracts full `json.parse`; parse-float runtime status/value is parameterized; errors/EOF leave decode-state `offset` at the previous successful token end. |
| `stdlib/core/lang/memx.x:8-24,118-145` | Alignment uses truncating `%` on signed addresses (negative-address quirks); `contains_at_least_integers` advances by needle length after a match (non-overlapping), accepts empty needle and `expected_count <= 0` (unchanged). |
| `stdlib/core/lang/miscx.x:320-323,359-370` | `peekable_peek_mut` returns the last element; parse-int error-kind mapping uses 2 to pos_overflow/3 to neg_overflow and defaults to not_a_power_of_two; try-from maps 0 to pos_overflow else neg_overflow (unchanged). |


## Wave-6 deepening additions (140 theorems)

Wave-6 closed documented gaps in the compat-c and core-lang pure helpers with
core-only models and laws: `cmathIsGreater/IsGreaterEqual/IsLess/IsLessEqual/
IsLessGreater/IsUnordered` and `cmathIlogbSentinel` (including NaN ordering and
trichotomy); `cstdioSignPrefix`, `cstdioIntMagnitude`/`cstdioUintDigits`/
`cstdioUnsigned64` (digital conversion and 64-bit bounds), float special words,
decimal exponent model, zero suppression, snprintf truncation, format value text
and hex/scan-skip helpers; `cwcharBtowcModel`/`cwcharTowctransModel`/
`cwcharIsWctypeModel`/`cwcharWcsncatSCheck`/`cwcharWcsnlenS`; `FenvState` and
exception-flag/rounding/environment models (`fenvGetExcept`, `fenvClearExcept`,
`fenvRaiseExcept`, `fenvSetRound`, `fenvSetEnvironmentModel`); `cstdlib` aligned
allocation check, `cstdlibQsorted` insertion-sort length/membership laws,
constraint dispatch, bsearch soundness; `cinttypes` family names and PRI macro
collapse; `CthreadsMutex` lock-outcome model and `CthreadsOnce` call-once steps;
`clocaleCategories_partition`; `CsetjmpLongOutcome`/`csetjmpLongjmpModel`;
`catomicFenceValid`; `stdint_roundtrip`; `parseBooleanModel`/`parseCharacterModel`;
`orFirst_append_nonzero` and `cmpCompareInt_sign`; doccomment escaping/HTML,
slug, default URL and `docItemsText` lengths; `doclink`/`intr`/`intrinsics` gaps
covered where modeled; `miscxNonZero_cast_roundtrip`, `miscxConcatBytesModel`,
`miscxFeatureDetected`, `miscxRandomFillModel`; `panicxBacktraceCaptureModel`;
`listSet_set_self_gen`/`listSet_eq_of_getElem?_gen`, `ptrxSwapModel` self/length
laws, `ptrx_offset_compose_twice`/`ptrx_nonnull_offset_compose_twice`;
`testingExtMemStringModel`/`testingExtRun_failing_maps_parent`;
`hashif_fnv1a_64_value_eq_digest`, single-zero/append laws and examples.

Remaining gaps: integer/pointer ABI widths beyond Nat/Int models, floating-point
NaN payloads and rounding modes, full printf/scanf conversion pipelines, locale
databases/Unicode tables, actual setjmp/signal/thread runtime effects, and
runtime panic backtrace unwinding remain outside the pure model.

## Unmodelled gaps (summary)

- Full formatting/scanning pipelines and float/Unicode semantics: printf/scanf conversion execution, hex-float formatting, IEEE arithmetic/NaN payloads, locale databases, Unicode tables and actual multibyte encodings.
- Runtime/platform effects: allocation, threads/synchronization, OS environment/process exit, FPU state, signals, setjmp/longjmp, panic unwinding/backtrace capture, filesystem/temp directories, timers, GC stats and test-runner scheduling.
- Compiler/runtime intrinsics: intrinsic lowering, type metadata/dynamic `Any`, va_list ABI, SIMD hardware vectors, pointer provenance/aliasing/lifetimes, real `_runtime_*` calls.
- Existing-ledger overlaps: `parse.x` numeric grammar/value proofs remain in `ProofLedgerFormats.md`; FNV-1a recurrence matches existing FNV models; `jsonio_valid` abstracts the full `json.parse` parser and `jsonio_parse_float_token` parameterizes the runtime float status/value.
- Models reflect the fixed source behavior for the twelve follow-up source modules, the residual fixes in `cmath.x`, `cwchar.x` and `jsonio.x`, and the wave-3 pointer/panic/cmath/cwchar/jsonio pure-helper sync; remaining source quirks and residual limitations are listed above and in per-module gaps rather than silently modelled as fixed.

---
Generated for `StdlibCompatLang.lean` and updated after the authorized source-fix follow-up, residual pass, and wave-3 formal sync; no compiler runtime or `formal/XDesign.lean` was edited.
