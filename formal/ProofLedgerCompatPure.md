# Proof Ledger: Compatibility-Layer Pure Helpers (Lean 4)

This ledger covers the new Lean 4 development `formal/XDesign/StdlibCompatPure.lean`
(namespace `XDesign.Stdlib.CompatPure`) and the source compatibility-layer modules
it models. The development uses only Lean 4 core (`import Init`; no Mathlib, no
`sorry`/`admit`, no custom axioms, no `native_decide`). Lean version: 4.37.1.

Files created or modified by this task (including the authorized source fixes and
regression tests):

- `formal/XDesign/StdlibCompatPure.lean` — definitions, models, and proofs.
- `formal/ProofLedgerCompatPure.md` — this coverage, assumption, and gap ledger.
- `stdlib/ext/compat-go/gobuild.x` — fixed GOOS/GOARCH/test suffix matching and
  `gobuild_quoted_at` unclosed-quote/bounds check.
- `stdlib/ext/compat-go/gostrings.x` — fixed `reader_unread_byte` underflow.
- `stdlib/ext/compat-rust/slicex.x` — fixed `get_disjoint_mut` duplicate rejection.
- `test/stdlib/gobuild_test.x` — regression assertions for suffix matching and
  quoted-string parsing.
- `test/stdlib/gostrings_test.x` — regression assertions for oversized/empty unread.
- `test/stdlib/slicex_disjoint_test.x` — new focused duplicate/overlap regression test.

No existing formal files (including `formal/XDesign.lean`) or compiler runtime
files were modified. No scratch files remain in the repository.

## Check result and axiom audit

Checked with the required command (no `lake build`, no build-root edits):

```text
cd formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibCompatPure.lean
```

Result: exit code 0. Lean emitted only linter/deprecation warnings (old
`if_true`/`if_false`/`if_pos`/`if_neg` names and unused simp arguments); there were
no errors and no `sorry`/`admit`/`native_decide`/custom-axiom declarations.

Declaration totals in the Lean file: **1041 theorems**, 426 definitions, 20
structures, 15 inductives.

Axiom audit: a temporary copy outside the repository was generated with
`#print axioms` for the **843** theorems present at the prior pass; Lean checked
it with exit code 0. Of those 843 theorems, **181** depend on no axioms and
**662** depend only on Lean core axioms: 207 on `propext`; 54 on `propext,
Classical.choice`; 11 on `propext, Quot.sound`; and 390 on `propext,
Classical.choice, Quot.sound`. No `sorryAx`, no `Lean.ofReduceBool`, and no
custom axioms occur. The 198 deepening additions recorded below are ordinary
kernel proofs under `import Init`; the file recompiles exit 0 with no
`sorry`/`admit`/`native_decide`/custom axioms, though the full `#print axioms`
distribution was not recomputed for those additions.

Targeted regression tests (run before final Lean check):

```text
compiler/_build/default/bin/x.exe run test/stdlib/gobuild_test.x
  -> gobuild ok
compiler/_build/default/bin/x.exe run test/stdlib/gostrings_test.x
  -> gostrings ok
compiler/_build/default/bin/x.exe run test/stdlib/slicex_disjoint_test.x
  -> slicex disjoint regressions ok
```

## Scope and relationship to existing ledgers

The file targets deterministic pure helper algorithms in:

- `stdlib/ext/compat-go/{goslices,gostrings,gosort,gostrconv,gobytesx,goconstraint,goconstant,gobuild}.x`
- `stdlib/ext/compat-rust/{str2x,slicex,bstr,cstr,cmpx,opsx,intops,numbers,numx,rangex}.x`

Existing coverage in `StdlibStrings.lean`, `StdlibFormats.lean`,
`StdlibCollections.lean`, `StdlibNumerics.lean`, and `StdlibChecksum.lean` was
reviewed first. The only direct overlap is `rangex.x`: `StdlibCollections.lean`
already proves the core range containment/emptiness/subset laws and exclusive
range-iterator first/advance/remainder laws. Here `RangeX` therefore models only
the wrappers and remaining/from-iterator helpers that the Collections ledger
explicitly listed as gaps; the duplicate core containment theorem statements were
removed from this file. The remaining modules were not covered by those existing
ledgers (the other compatibility modules present there are `collx`, `coll2x`,
`iterators`, `rangex`, `iobuf`, `int128`, `f16x`, `f128x`).

Strings/bytes are modelled as `List Nat` (code units/bytes). Integer arithmetic
uses Lean `Int`/`Nat`; truncating division/remainder use `Int.tdiv`/`Int.tmod`,
Euclidean rounding uses `Int.fdiv`/`Int.ediv`, and modular reduction uses
`Int.emod`. Callbacks/effects and heap allocations are abstracted; explicit gaps
are listed per module below.

## Source defects fixed in this follow-up

These defects were exposed by the initial faithful models, then fixed in source
(with authorization) together with the formal models and regression tests.
Source line references below are to the fixed files.

1. **`stdlib/ext/compat-go/gobuild.x:172-200`,
   `gobuild_has_go_os_arch_suffix` — mismatched GOOS/GOARCH/test suffixes are
   now rejected.** The function now mirrors Go's `goodOSArchFile`: it ignores
   the extension and prefix before the first underscore, strips a trailing
   `test`, recognizes a `_GOOS_GOARCH` pair using known OS/arch lists and
   `gobuild_match_tag` for both components, recognizes a single `_GOOS` or
   `_GOARCH` suffix with `gobuild_match_tag`, and accepts unknown suffixes.
   Regression theorems (all `decide`-checked):
   `hasGoOsArchSuffixL_mismatchedGoos_amd64`,
   `hasGoOsArchSuffixL_mismatched_test`,
   `hasGoOsArchSuffixL_mismatched_amd64_test`,
   `hasGoOsArchSuffixL_matching_pair`, `hasGoOsArchSuffixL_matching_single`,
   `hasGoOsArchSuffixL_linux_pair`, and the `.go` propagation theorems
   `matchFileL_go_mismatched_goos`, `matchFileL_go_mismatched_test`,
   `matchFileL_go_matching_pair`. Covered by `test/stdlib/gobuild_test.x`.
2. **`stdlib/ext/compat-go/gobuild.x:401-414`, `gobuild_quoted_at` — unclosed
   quote bounds check fixed.** Line 412 now tests `i >= line.length()`, so a
   missing closing quote returns `""` instead of the suffix after the opening
   quote. Model theorems `quotedAtL_unclosed_quote_empty`,
   `quotedAtL_lone_quote_example`, `quotedAtL_unclosed_after_prefix`, and
   `quotedAtL_start_offset_example`; covered by `test/stdlib/gobuild_test.x`.
3. **`stdlib/ext/compat-rust/slicex.x:138-158`, `slicex_get_disjoint_mut` —
   duplicate indices are now rejected.** Before accepting each index, the loop
   compares it with every earlier index and returns `Option.none` on a match,
   preserving the non-overlap contract. Model theorems
   `getDisjointMutL_duplicate_zero`, `getDisjointMutL_duplicate_example`,
   `getDisjointMutAux_duplicate_in_tail`, and
   `getDisjointMutL_valid_example`; covered by
   `test/stdlib/slicex_disjoint_test.x`.
4. **`stdlib/ext/compat-go/gostrings.x:95-104`, `gostrings_reader_unread_byte` —
   empty oversized unread no longer underflows.** After clamping an oversized
   index to `data.length()`, the function now re-checks `r.index <= 0` and
   returns `false`; an empty reader stays at index `0` and a non-empty oversized
   reader clamps to its last byte. Model theorems
   `stringReaderUnreadByte_oversized_empty`,
   `stringReaderUnreadByte_oversized`, and
   `stringReaderUnreadByte_after_readByte`; covered by
   `test/stdlib/gostrings_test.x`.
5. **Semantic quirks still documented by models (not defects fixed here):**
   - `stdlib/ext/compat-go/gobuild.x:150-152`: when `tag == "unix"`, `match_tag`
     returns immediately from the GOOS test and never consults custom
     `build_tags`/`tool_tags`/`release_tags`
     (`matchTagL_unix_ignores_custom_tags`).
   - `stdlib/ext/compat-go/goconstant.x:659-682`: `unquote` merely strips the first
     and last characters for length >= 2 without validating escapes/terminators;
     `"abc"` becomes `"b"` and a trailing backslash before the closing quote is
     retained (`unquoteL_strips_arbitrary_example`,
     `unquoteL_trailing_backslash_example`).

## Module coverage and theorem index

Namespace prefix for all names below: `XDesign.Stdlib.CompatPure`. Unless stated
otherwise, theorem names in a module are in namespace `XDesign.Stdlib.CompatPure.<Module>`.

### Top-level shared helpers

Modelled support functions: `startsWithL`, `endsWithL`, `isAsciiBlank`,
`trimStartL`, `trimEndL`, `trimL`, `hexDigitNat`, `hexValNat` (used by the
compatibility string/byte models; mirrors prefix/suffix/trim/hex helpers from
`goslices.x`, `gostrings.x`, and `gostrconv.x`).

Key laws: prefix/suffix characterisation by decomposition, append acceptance,
nil/self prefix, ASCII trim helper, and the hex-digit roundtrip
`hexValNat_hexDigitNat` for `n < 16`.

Gaps: whitespace is only ASCII space/tab/CR/LF; Unicode whitespace, UTF-8 rune
semantics, and full quoted-string parsing are not modelled here.


**Theorems (10):** `startsWithL_iff`, `startsWithL_append`, `startsWithL_nil`, `startsWithL_take_self`, `endsWithL_iff`, `endsWithL_append`, `endsWithL_nil`, `trimL_nil`, `trimStartL_append_spaces`, `hexValNat_hexDigitNat`.


### `cmpx.x` (`CmpX`)

Source: `stdlib/ext/compat-rust/cmpx.x` lines 17-134. Modelled: `Ordering` and
`cmpx_ordering_from_code`/`to_code` (lines 23-35), `is_eq/ne/lt/le/gt/ge`
(37-79), `reverse` (81), `then`/`then_with` (89-103), `min`/`max`/`min_by`/
`max_by`/`minmax` (105-128) specialised to `Int`, plus integer helpers
`compareInt`, `minBy`, `maxBy`.

Key laws: code/ordering roundtrip, predicate iff encoding, reverse involution and
predicate/code negation, lexicographic `ordThen` left-zero/left-one/associativity,
bounds/commutativity/idempotence of min/max, and minmax decomposition/ordering/commutativity.

Gaps: generic `T` ordering is represented by `Int`; `smallest`/`largest`
(factory and runtime-failure paths), effectful laziness beyond a `Unit -> Ordering`
callback, and non-integer comparison predicates are not modelled.


**Theorems (37):** `fromCode_toCode`, `toCode_fromCode_code`, `isEq_iff_toCode_zero`, `isNe_iff_not_isEq`, `isLt_iff_toCode_neg_one`, `isGt_iff_toCode_one`, `isLe_iff_not_isGt`, `isGe_iff_not_isLt`, `isLt_or_isEq_iff_isLe`, `isGt_or_isEq_iff_isGe`, `not_isLt_and_isGt`, `reverse_involutive`, `reverse_eq_self_iff`, `isLt_reverse_iff`, `isGt_reverse_iff`, `isLe_reverse_iff`, `isGe_reverse_iff`, `toCode_reverse`, `ordThen_less`, `ordThen_equal`, `ordThen_greater`, `ordThen_assoc`, `ordThenWith_eq`, `minI_le_left`, `minI_le_right`, `maxI_ge_left`, `maxI_ge_right`, `minI_comm`, `maxI_comm`, `minI_idempotent`, `maxI_idempotent`, `minBy_compareInt`, `maxBy_compareInt`, `minmaxI_fst_le_snd`, `minmaxI_eq`, `minmaxI_comm`, `minmaxI_idempotent`.


### `opsx.x` (`OpsX`)

Source: `stdlib/ext/compat-rust/opsx.x` lines 12-286. Modelled: `Bound`,
`ControlFlow`, `CoroutineState` types; `bound_as_ref` (line 191), `bound_map` (207),
`controlflow_is_break`/`is_continue` (225-244), `into_value` (239),
`break_value`/`continue_value` (246-258), `map_break`/`map_continue` (260-272),
and base integer `add`/`sub`/`mul`/`neg` wrappers (lines 36-41).

Key laws: bound mapping identity/composition/ref-unbounded, control-flow
discrimination and option-value iff, map identity/composition/case preservation,
and integer algebraic identities on unbounded `Int`.

Gaps: `CoroutineState` helpers (yield/complete), `OneSidedRangeBound`, all other
integer/float operator wrappers and assignment/index/deref/drop/call/resume/async/
branch helpers, overflow/wrapping and runtime-failure behavior are unmodelled.


**Theorems (30):** `boundAsRef_included`, `boundAsRef_excluded`, `boundAsRef_unbounded`, `boundMap_id`, `boundMap_comp`, `boundMap_unbounded`, `boundAsRef_boundMap_included`, `boundAsRef_boundMap_excluded`, `boundAsRef_boundMap_unbounded`, `control_isBreak_iff_not_isContinue`, `control_isContinue_iff_not_isBreak`, `controlIntoValue_brk`, `controlIntoValue_cont`, `controlBreakValue_isSome_iff`, `controlContinueValue_isSome_iff`, `controlBreakValue_cont_none`, `control_mapBreak_id`, `control_mapBreak_comp`, `control_mapBreak_cont`, `control_mapBreak_brk`, `control_mapContinue_id`, `control_mapContinue_comp`, `control_mapContinue_brk`, `control_mapContinue_cont`, `opsNeg_neg`, `opsSub_self`, `opsAdd_zero`, `opsMul_one`, `opsAdd_comm`, `opsMul_comm`.


### `rangex.x` (`RangeX`, wrapper/remainder portion)

Source: `stdlib/ext/compat-rust/rangex.x` lines 10-181. Existing
`StdlibCollections.lean` already models core `Range` containment/emptiness/subset
and exclusive iterator first-step/remainder laws, so duplicate core containment
theorems are deliberately not repeated here. This file adds wrapper records and
the remaining helpers: `RangeFrom` (lines 20-24, `range_from_contains` 68-70),
`RangeTo`/`RangeToInclusive`/`RangeFull` (24-36, 77-83, 114-116),
`range_inclusive_into_inner` (97-99), closure laws for `rangeIsSubset`,
`range_iter_remainder` done/inclusive/general formulas (134-144),
`range_inclusive_iter_remainder` (159-164), `range_from_iter_next` (166-171),
and `range_from_iter_remainder` (173-177).

Key laws: wrapper containment iff, closure properties of subset
(reflexivity/transitivity/antisymmetry), remainder zero when done,
exclusive/inclusive branch equations and positivity iff, from-iterator advance,
and the minus-one remainder marker.

Gaps: core `rangeContains`/`rangeIsEmpty`/`rangeInclusiveContains`/
`rangeInclusiveIsEmpty`/`rangeIterNext` and `StepRange`/`collect_range` laws remain
in `StdlibCollections.lean`; `RangeFull` is represented by a record with a
`marker : Int` field rather than a unit record; overflow/wrap and runtime checks
are unmodelled.


**Theorems (17):** `rangeFromContains_iff`, `rangeToContains_iff`, `rangeToInclusiveContains_iff`, `rangeIsSubset_refl`, `rangeIsSubset_trans`, `rangeIsSubset_antisymm`, `rangeFullNew_marker`, `rangeInclusiveIntoInner_eq`, `rangeIterRemainder_done`, `rangeIterRemainder_exclusive`, `rangeIterRemainder_inclusive`, `rangeIterRemainder_exclusive_pos_iff`, `rangeIterRemainder_inclusive_pos_iff`, `rangeInclusiveIterRemainder_pos_iff`, `rangeFromIterNext_spec`, `rangeFromIterNext_advances`, `rangeFromIterRemainder_neg_one`.


### `cstr.x` (`CStr`)

Source: `stdlib/ext/compat-rust/cstr.x` lines 24-213. Modelled: `CStrError`,
`CResult`, `cstr_content_end` (115-129), `cstr_has_interior_nul` (36-50),
`cstr_to_bytes` (131-134), `cstr_new` (52-59), `cstr_nul_position` (209-211),
`cstr_from_bytes_with_nul` (65-89), and `cstr_from_bytes_until_nul` (103-113).

Key laws: content end prefix length/zero characterisation, interior-NUL iff
`contentEnd < length`, `toBytes` length/no-zero/idempotence, constructor error/ok
iff and roundtrip, NUL position bounds and agreement with `contentEnd`, terminator
validation (nil, last non-zero, valid, interior NUL), and until-NUL success/error
decomposition.

Gaps: `cstr_new_text` UTF-8 validation, `from_vec_with_nul` variants, unchecked
constructors, `as_bytes`/`as_bytes_with_nul`/`as_c_str`/`into_*`, `count_bytes`,
`to_string`/`to_str`/lossy/display, `cstr_error_text`, and allocation/runtime
failure paths are unmodelled.


**Theorems (34):** `contentEnd_cons_zero`, `contentEnd_cons_nonzero`, `contentEnd_le_length`, `contentEnd_eq_length_iff`, `contentEnd_eq_zero_iff`, `hasInteriorNul_eq_true_iff`, `hasInteriorNul_iff_contentEnd_lt`, `toBytes_cons_nonzero`, `toBytes_cons_zero`, `toBytes_length`, `toBytes_no_zero`, `toBytes_idempotent`, `toBytes_of_no_zero`, `noZero_of_hasInteriorNul_false`, `contentEnd_append_zero`, `contentEnd_append_zero_of_no_zero`, `newCStr_error_iff`, `newCStr_ok_iff`, `newCStr_contentEnd`, `newCStr_toBytes`, `newCStr_toBytes_idempotent`, `firstNul?_lt_length`, `firstNul?_eq_some_contentEnd`, `firstNul?_some_implies_hasInteriorNul`, `firstNul?_eq_none_of_no_nul`, `firstNul?_append_zero_of_no_nul`, `fromBytesWithNul_nil`, `fromBytesWithNul_last_nonzero`, `fromBytesWithNul_ok`, `fromBytesWithNul_interior`, `fromBytesUntilNul_no_nul`, `fromBytesUntilNul_some`, `fromBytesUntilNul_append_zero`, `isEmpty_iff`.


### `numx.x` (`NumX`)

Source: `stdlib/ext/compat-rust/numx.x` lines 45-271. Modelled: F32/F64 bit masks
and fixed-width bounds (lines 45-100 constants), `signed_add_unsigned`/
`signed_sub_unsigned` specs (51-62), `i8`/`i16`/`i32`/`i64` checked unsigned
add/sub wrappers (64-94), u8/i8 single-byte conversions (106-162, collapsing the
identical LE/BE/NE one-byte forms), `bool_then`/`then_some`/`ok_or`/`ok_or_else`/
`toggle` (164-188), and `char_from_digit`, interval-model `char_is_assigned` and
`char_is_private_use` (206-240).

Key laws: mask decomposition/disjointness and sign masks, checked unsigned
operation `some` specs/bounds/overflow iff and boundary examples, u8 byte list
length/roundtrip/mod behavior, i8 byte range and roundtrip, Boolean helper
branch laws/involution, digit conversion invalid/digit/alpha cases, and
assigned/private-use interval boundaries.

Gaps: `isize` wrappers (platform width), all multi-byte endian byte conversions
and `to_be`/`to_ne` distinctions, `char_code`/`char_code_ch`/`char_as_ascii_unchecked`,
`char_case`, `char_is_cased`/`case_ignorable`/`default_ignorable`, `vec2_len`,
and `NUMX_U64_MAX` is represented as `-1` (64-bit unsigned bit-pattern
abstraction rather than a separate unsigned type).


**Theorems (50):** `f32_masks_decompose`, `f32_masks_disjoint`, `f64_masks_decompose`, `f64_masks_disjoint`, `f32_sign_mask_eq`, `f64_sign_mask_eq`, `u64_max_eq_neg_one`, `signedAddUnsigned_some_of_bounds`, `signedAddUnsigned_spec`, `signedAddUnsigned_none_iff`, `signedSubUnsigned_some_of_bounds`, `signedSubUnsigned_spec`, `signedSubUnsigned_none_iff`, `signedSub_signedAdd_roundtrip`, `i8_add_unsigned_boundary`, `i8_add_unsigned_overflow`, `i8_sub_unsigned_boundary`, `i8_sub_unsigned_underflow`, `i16_add_unsigned_boundary`, `i16_sub_unsigned_underflow`, `i32_add_unsigned_overflow`, `i64_add_unsigned_boundary`, `i64_sub_unsigned_underflow`, `u8ToBytes_length`, `u8FromBytes_u8ToBytes`, `u8FromBytes_u8ToBytes_of_range`, `u8ToBytes_mod_256`, `u8FromBytes_nil`, `u8FromBytes_cons`, `i8FromBytesByte_range`, `i8FromBytes_u8ToBytes_roundtrip`, `boolThen_true`, `boolThen_false`, `boolThenSome_true`, `boolThenSome_false`, `boolOkOr_true`, `boolOkOr_false`, `boolOkOr_ok_iff`, `boolOkOrElse_false`, `boolToggle_involutive`, `boolToggle_eq_not`, `charFromDigit_invalid_radix`, `charFromDigit_invalid_value`, `charFromDigit_digit`, `charFromDigit_alpha`, `charFromDigit_examples`, `charIsAssigned_iff`, `charIsPrivateUse_iff`, `charAssigned_boundaries`, `charPrivateUse_boundaries`.


### `numbers.x` (`Numbers`)

Source: `stdlib/ext/compat-rust/numbers.x` lines 54-321. Modelled: `NonZero`
constructors/accessors (`nonzero_new` 66-81, `nonzero_from_str_radix` 84-97,
`nonzero_from_mut` 111-119), nonzero saturating helpers (`nonzero_or_one`,
`sat_*`), `nonzero_check`, checked integer add/mul/neg/abs/pow compositions
(151-216), and their `none`/`some` iff specs.

Key laws: zero rejection iff, non-zero preservation, non-zero saturating results,
some/none characterisations for saturating/checked helpers, negative exponent
rejection, and zero-product/power none iff.

Gaps: `numbers_fp_category`/classify (54-64), `nonzero_from_ascii_bytes`
(99-109), endian swap/to/from (121-149), unchecked/saturating/wrapping/unsigned/
overflowing NonZero wrappers (218-274), `int_error_kind` (276-298), wrapping/
saturating new/get (300-314), and `parse_radix` (316-321). `nonzeroGet`'s
runtime-failure branch is represented by `1`; fixed-width overflow semantics of
these arithmetic wrappers are not modelled (Lean `Int` is unbounded).


**Theorems (25):** `nonzeroNew_none_iff`, `nonzeroNew_some_iff`, `nonzeroNew_some_ne_zero`, `nonzeroNew_unchecked_id`, `nonzeroFromMut_none_iff`, `nonzeroFromMut_some_ne_zero`, `nonzeroFromStrRadix_none_iff`, `nonzeroOrOne_ne_zero`, `satAddNonzero_ne_zero`, `satMulNonzero_ne_zero`, `satAbsNonzero_ne_zero`, `satNegNonzero_ne_zero`, `satPowNonzero_ne_zero`, `nonzeroCheck_some_iff`, `nonzeroCheck_none_iff`, `nonzeroCheckedAdd_none_iff`, `nonzeroCheckedAdd_spec`, `nonzeroCheckedMul_none_iff`, `nonzeroCheckedMul_spec`, `nonzeroCheckedNeg_none_iff`, `nonzeroCheckedNeg_spec`, `nonzeroCheckedAbs_none_iff`, `nonzeroCheckedAbs_spec`, `nonzeroCheckedPow_neg_exp`, `nonzeroCheckedPow_none_iff`.


### `goslices.x` (`GoSlices`)

Source: `stdlib/ext/compat-go/goslices.x` lines 24-551. Modelled pure slice
helpers: `contains` (189-198), `index` (279-288), `equal` (243-255),
`compare` (131-150), `reverse` (463-474), `concat` (174-187), `delete` (211-225),
`repeat` (415-427), `compact` (95-111), `is_sorted`/adjacent order (332-341),
`min_integer` (546-550), and the binary-search midpoint formula `low + (high -
low)/2` (519/535).

Key laws: membership/contains and index existence/bounds, list equality iff,
lexicographic comparison self/antisymmetry, reverse length/membership/involution,
concat length/membership, delete length/no-op/full/membership, repeat zero/
length/membership, compact length/membership subset, sorted iff adjacent order,
midpoint bounds, and integer min laws.

Gaps: iterator adapters (`All`/`Values`/`Backward`/`Chunk`/`Collect`/`AppendSeq`),
binary search lower-bound/found procedure, sort/sort-func/stable adapters and
generic sorting, clone/clip/grow/insert/replace, runtime-failure panic branches
and in-place mutation/aliasing. The deepening pass models the `*_func` variants
(`containsFunc`, `indexOfFunc`, `deleteFunc`, `compactFunc`), generic
sortedness/comparator (`SortedCmp`, `isSortedCmp`), max/min selectors
(`maxAcc`/`minAcc`/`maxList?`/`minList?`), `insertAt`, `replaceRange`, and
`growModel`/`clipModel`, with predicate-iff, bounds, membership, length and
extremum laws.


**Theorems (73):** `minInteger_le_left`, `minInteger_le_right`, `minInteger_comm`, `minInteger_idempotent`, `contains_eq_true_iff`, `indexOfAux_isSome_iff`, `indexOf_isSome_iff`, `indexOfAux_lt`, `indexOf_some_bound`, `indexOf_none_iff`, `equalList_eq_true_iff`, `equalList_self`, `isSorted_eq_true_iff`, `isSorted_nil`, `isSorted_single`, `compareList_self`, `compareList_antisym`, `compareList_eq_zero_iff`, `reverseList_length`, `reverseList_mem_iff`, `reverseList_involutive`, `concatList_mem_iff`, `concatList_length`, `deleteRange_length`, `deleteRange_noop`, `deleteRange_full`, `deleteRange_mem_iff`, `repeatList_zero`, `repeatList_length`, `repeatList_mem_iff`, `compactAux_length_le`, `compact_length_le`, `compactAux_mem_subset`, `compact_mem_subset`, `compact_nil`, `compact_singleton`, `compact_cons_cons_head`, `midOf_ge`, `midOf_lt`, `midOf_adjacent`, `containsFunc_eq_true_iff`, `indexOfFuncAux_isSome_iff`, `indexOfFunc_isSome_iff`, `indexOfFuncAux_lt`, `indexOfFunc_some_bound`, `isSortedCmp_eq_true_iff`, `maxAcc_ge_acc`, `maxAcc_ge_all`, `maxAcc_eq_or_mem`, `minAcc_le_acc`, `minAcc_le_all`, `minAcc_eq_or_mem`, `maxList?_none_iff`, `minList?_none_iff`, `maxList?_some_mem`, `maxList?_ge_all`, `minList?_some_mem`, `minList?_le_all`, `insertAt_length`, `insertAt_mem_iff`, `insertAt_zero`, `insertAt_end`, `replaceRange_mem_subset`, `replaceRange_length`, `deleteFunc_length_le`, `deleteFunc_mem_iff`, `compactFuncAux_length_le`, `compactFunc_length_le`, `compactFuncAux_mem_subset`, `compactFunc_mem_subset`, `growModel_none_iff`, `growModel_some_iff`, `clipModel_eq`.


### `gosort.x` (`GoSort`)

Source: `stdlib/ext/compat-go/gosort.x` lines 155-315. Modelled the
insertion/stable-sort helper shape (`insertBy`, `sortLoop`, `sortBy`; source
`gosort_slice_stable`/`gosort_stable` lines 192-315) and sortedness predicates
(`lessNat`, `SortedBy`, `isSortedBy`, `isDescendingBy`).

Key laws: `isSortedBy` iff, reverse-less descending duality, insertion/sort
length and membership preservation, and sortedness preservation for ascending
`Nat` insertion sort (`insertBy_lessNat_sorted`, `sortBy_lessNat_sorted`).

Gaps: heap `sift_down`/`gosort_sort` algorithm and its permutation/sortedness,
interface/slice construction, float/string slice wrappers, generic `less`
totality/transitivity assumptions, and an explicit **stability** proof (equal
elements preserving relative order) are not modelled; only sorted, length, and
membership laws are proved. The deepening pass now models binary
`search`/`find` (`searchAux`/`gosortSearchModel`, `findAux`/`gosortFindModel`)
with bounds, monotone first-true search spec, `find` index bounds/found iff and
concrete examples; source comparator direction (`cmp mid > 0` moves right) is
matched and covered by examples.


**Theorems (22):** `isSortedBy_eq_true_iff`, `isSortedBy_reverse_less`, `insertBy_length`, `insertBy_mem_iff`, `sortLoop_length`, `sortBy_length`, `sortLoop_mem_iff`, `sortBy_mem_iff`, `sortedBy_lessNat_cons_iff`, `insertBy_lessNat_sorted`, `sortLoop_lessNat_sorted`, `sortBy_lessNat_sorted`, searchAux_bounds, searchAux_spec, gosortSearch_bounds, gosortSearch_spec, gosortSearch_examples, findAux_bounds, gosortFind_bounds, gosortFind_found_iff, gosortFind_found_false_iff, gosortFind_examples.


### `goconstraint.x` (`GoConstraint`)

Source: `stdlib/ext/compat-go/goconstraint.x` lines 27-885. Modelled: `CNode`
tags/not/and/or, tag-character/tag validation (158-174), operator precedence/
combine (176-187), `eval` (565-600), `split_and`/`split_or` (651-700),
`push_not` (601-650), `is_literal` (701-712), build-line prefix helpers
(50-116), `tag_version` (795-804), `min_version` (806-883), and `expr_string`
(511-563).

Key laws: ASCII tag-character iff/all-elements validation, operator precedence
and combine, evaluation of split conjunctions/disjunctions, `pushNot` evaluation
equivalence, literal classification, exact line prefixes/examples, version tag
parsing, minimum-version polarity/and/or/negation laws and examples, and
expression-string constructors/parenthesization examples.

Gaps: full `parse_expr`/`parse_plus_build_expr`/`parse` (189-509),
`split_go_build`/`split_plus_build`, `plus_build_lines` (714-793),
`go_version` string rendering, exact `is_go_build` whitespace behavior, and
Unicode `unicode.is_letter`/`is_decimal_digit` in `is_tag_char` (model accepts
only ASCII letters/digits plus `_` and `.`).


**Theorems (50):** `isTagChar_iff`, `validTagAux_eq_all`, `validTagAux_eq_true_iff`, `isValidTag_eq_true_iff`, `validTag_examples`, `opPrec_or`, `opPrec_and`, `opPrec_other`, `opPrec_or_lt_and`, `combine_and`, `combine_or`, `combine_other`, `eval_tag`, `eval_not`, `eval_and`, `eval_or`, `eval_splitAnd_all`, `eval_splitOr_any`, `pushNot_eval`, `isLiteral_iff`, `isLiteral_not_iff`, `isGoBuildLine_exact`, `isGoBuildLine_examples`, `isPlusBuildLine_examples`, `tagVersion_go1`, `tagVersion_go10`, `tagVersion_go121`, `tagVersion_go118`, `tagVersion_leading_zero`, `tagVersion_non_digit`, `tagVersion_empty_digits`, `tagVersion_other_prefix`, `minVersion_not`, `minVersion_not_not`, `minVersion_tag_pos`, `minVersion_tag_neg`, `minVersion_and_pos`, `minVersion_or_pos`, `minVersion_and_neg`, `minVersion_or_neg`, `minVersion_go1_21`, `minVersion_and_go1_21_18`, `minVersion_or_go1_21_18`, `minVersion_not_go1_21`, `exprString_tag`, `exprString_not_tag`, `exprString_not_not_tag`, `exprString_and_tags`, `exprString_or_tags`, `exprString_and_or_parenthesizes`.


### `gostrconv.x` (`GoStrConv`)

Source: `stdlib/ext/compat-go/gostrconv.x` lines 37-591. Modelled:
`format_bool`/`parse_bool` (45-129), `range_check`/`limit`/`parse_int`/
`parse_uint` validation wrappers (74-119), `can_backquote` (381-391),
`hex_digit` (419-425), and `code_to_string` (281-289).

Key laws: bool format/parse roundtrip and iff/none rejection, range-check
boundaries for 8/16/64-bit and generic widths, base validity, parse-int
out-of-range/ok specs, parse-uint negative-prefix/bit-size/bounds specs,
backquote acceptance per character/append, hex digit value iff, and code-to-
string length/invalid/surrogate/normal/ASCII behavior.

Gaps: actual digit scanning/error kinds in `parse_int`/`parse_uint`, float
format/parse, `append_byte_code`, full `unquote_char_at`/`unquote_char`/
`unquote`, `parse_complex`/`format_complex`, and `append_quote*` families remain
unmodelled. The deepening pass adds byte escaping (`escapeShortByte`,
`hex4Digits`/`hex8Digits`, `charNeedsEscape`, `escapeCharL`/`escapeStringL`),
`quoteModel` length/quote-prefix laws, and quoted-prefix scanning (`scanQuoted`,
`quotedPrefixL`) with escape/backtick, unclosed-quote and lowercase-hex astral
examples.


**Theorems (75):** `parseBool?_formatBoolL`, `parseBool?_true_iff`, `parseBool?_false_iff`, `parseBool?_none_iff`, `parseBool?_true_example`, `parseBool?_false_example`, `parseBool?_reject_example`, `strconvRangeCheck_zero`, `strconvRangeCheck_64`, `strconvRangeCheck_lt8`, `strconvRangeCheck_gt64`, `strconvRangeCheck_bounds`, `strconvLimit_8`, `strconvLimit_16`, `strconvRangeCheck_8_iff`, `strconvRangeCheck_8_min_example`, `strconvRangeCheck_8_max_example`, `strconvRangeCheck_8_below_example`, `strconvRangeCheck_8_above_example`, `strconvParseIntCheck_badBase`, `strconvParseIntCheck_none`, `strconvParseIntCheck_some_ok_iff`, `strconvParseIntCheck_some_outOfRange_iff`, `strconvParseIntCheck_base0_valid`, `strconvParseIntCheck_base1_invalid`, `strconvParseIntCheck_base37_invalid`, `strconvParseUintCheck_negPrefix`, `strconvParseUintCheck_ok_iff`, `strconvParseUintCheck_negParsed`, `strconvParseUintCheck_bitSize0_accept`, `strconvParseUintCheck_bitSize64_accept`, `strconvParseUintCheck_8_bound`, `strconvParseUintCheck_8_examples`, `strconvParseUintCheck_negPrefix_example`, `canBackquoteL_nil`, `canBackquoteL_cons_iff`, `canBackquoteL_append_iff`, `canBackquoteL_ascii_example`, `canBackquoteL_backtick_example`, `canBackquoteL_cr_example`, `canBackquoteL_del_example`, `canBackquoteL_ctrl_example`, `canBackquoteL_replacement_example`, `strconvHexDigit_value`, `strconvHexDigit_examples`, `strconvCodeToString_length`, `strconvCodeToString_negative`, `strconvCodeToString_tooHigh`, `strconvCodeToString_valid`, `strconvCodeToString_ascii_example`, escapeCharL_newline, escapeCharL_tab, escapeCharL_cr, escapeCharL_bell, escapeCharL_backspace, escapeCharL_formfeed, escapeCharL_vtab, escapeCharL_quote, escapeCharL_backslash, escapeCharL_printable, escapeCharL_control_hex, escapeCharL_del_hex, escapeCharL_plain_high, escapeCharL_ascii_only_high, escapeCharL_graphic_only, escapeCharL_astral, escapeStringL_nil, escapeStringL_append, quoteModel_nil, quoteModel_length, quoteModel_starts_with_quote, quoteModel_example, scanQuoted_prefix, quotedPrefixL_some_prefix, quotedPrefixL_examples.


### `gostrings.x` (`GoStrings`)

Source: `stdlib/ext/compat-go/gostrings.x` lines 15-116 (reader subset). Modelled
`GoStringReader`, `reader_len`, `reader_read`, `reader_read_at`, `read_byte`,
`read_rune`, `unread_byte`, `unread_rune`, `reader_seek`, `reader_reset`, and
`reader_write_to` (lines 25-116). The fixed `reader_unread_byte` now guards
after clamping so an empty oversized reader returns `false` with index `0`
rather than underflowing to `-1`.

Key laws: reader length nonnegative/equality/zero-at-end, read nonpositive/EOF/
within/clamped/consumption, read-at bounds/clamping/ignoring current index,
byte/rune valid/EOF state changes, unread guards/within/oversized (including
non-empty clamp and empty false/no-underflow)/roundtrips, seek whence/negative/
other results, reset state, and write-to remainder reads.

Gaps: special Unicode case mapping is represented by a small special-case model
(`mapSpecialL`/`mapSpecialWhich`, length/identity/composition laws) rather than
the full Unicode table; the Lean model still treats `GoStringReader` as a
scalar-indexed reader (the source now stores UTF-8 bytes and models byte
indices, UTF-8 scalar boundary clamping for `read`/`read_at`, byte-accurate
`read_byte`, and `read_rune` decoding with replacement for malformed
sequences — exercised by `test/stdlib/gostrings_test.x` and
`test/stdlib/gostrings_utf8_test.x`; the new `GoStrings` UTF-8 models in this
file prove boundary-walk bounds/preservation, lead-byte ranges for every
scalar width, and rune-width classification). The deepening pass adds `GoStringReplacer`
(`findReplacement`, `replaceAux`, `replacerReplace`, with nil/empty/replacement
head/rewrite laws and examples), special-case mapping models, and `StringBuilder`
write-string/byte models with field/length/snoc laws.


**Theorems (78):** `stringReaderLen_nonneg`, `stringReaderLen_eq`, `stringReaderLen_zero_of_ge`, `stringReaderRead_nonpositive`, `stringReaderRead_atEnd`, `stringReaderRead_within`, `stringReaderRead_clamped`, `stringReaderRead_consumes`, `stringReaderReadAt_nonpositive`, `stringReaderReadAt_negative`, `stringReaderReadAt_atEnd`, `stringReaderReadAt_within`, `stringReaderReadAt_clamped`, `stringReaderReadAt_ignores_index`, `stringReaderReadByte_valid`, `stringReaderReadByte_eof`, `stringReaderReadRune_valid`, `stringReaderReadRune_eof`, `stringReaderUnreadByte_atStart`, `stringReaderUnreadByte_within`, `stringReaderUnreadByte_oversized`, `stringReaderUnreadByte_oversized_empty`, `stringReaderUnreadByte_after_readByte`, `stringReaderUnreadRune_noPrev`, `stringReaderUnreadRune_tooShort`, `stringReaderUnreadRune_success`, `stringReaderUnreadRune_after_readRune`, `stringReaderSeek_start`, `stringReaderSeek_startNeg`, `stringReaderSeek_current`, `stringReaderSeek_end`, `stringReaderSeek_negative`, `stringReaderSeek_otherWhence`, `stringReaderReset_state`, `stringReaderWriteTo_within`, `stringReaderWriteTo_atEnd`, `utf8BoundaryGo_le`, `utf8BoundaryBack_le`, `utf8BoundaryGo_start`, `utf8BoundaryBack_start`, `utf8BoundaryGo_stops_at_boundary_or_stop`, `utf8BoundaryBack_ge_start`, `utf8LeadByte_ascii`, `utf8LeadByte_two`, `utf8LeadByte_two_range`, `utf8LeadByte_three_range`, `utf8LeadByte_four_range`, `utf8LeadByte_examples`, `utf8RuneWidth_ascii`, `utf8RuneWidth_continuation`, `utf8RuneWidth_two`, `utf8RuneWidth_three`, `utf8RuneWidth_four`, `utf8RuneWidth_one_bound`, startsWithL_nil_right_iff, findReplacement_nil_input, findReplacement_head_match, findReplacement_head_skip, replaceAux_nil_pairs, replaceAux_empty_old_pair, replaceAux_match_head, replacerReplace_nil_pairs, replacerReplace_nil_input, replacerReplace_empty_old, replacerReplace_examples, mapSpecialL_length, mapSpecialL_id, mapSpecialL_comp, mapSpecialWhich_zero, mapSpecialWhich_one, mapSpecialWhich_other, mapSpecialWhich_length, builderWriteStringModel_fst, builderWriteStringModel_snd, builderWriteStringModel_length, builderWriteStringModel_nil_right, builderWriteByteModel_length, builderWriteByteModel_snoc.


### `gobytesx.x` (`GoBytesX`)

Source: `stdlib/ext/compat-go/gobytesx.x` lines 17-240 (buffer subset). Modelled
`GoBytesBuffer` fields and `buffer_ensure` growth helper, `buffer_len`/`cap`/
`available`, `grow`, `reset`, `read`, `read_at`, `bytes`, `peek`, `truncate`,
`write`, `read_byte`, `unread_byte`, `unread_rune`, with capacity-doubling
`doubleUntil`/`ensureCapNat` fuel model.

Key laws: capacity growth bounds/idempotence/min-64 behavior, available capacity,
ensure data preservation/idempotence, grow capacity/data, reset fields, read
bounds/clamping/state, read-at bounds/clamping, bytes/peek lengths and contents,
truncate preservation, write data/membership/capacity bound, read-byte valid/EOF,
unread guards/state and read-byte/unread roundtrip.

Gaps: `buffer_write_string`/`write_rune`, `read_rune`, `read_string`/`read_from`,
`next`, `write_to`, `buffer_string`/available-buffer, special case mappings
(343-369), UTF-8 encoding/decoding, real byte slicing/aliasing and allocator
failure/overflow remain unmodelled. The deepening pass adds `bufferWriteByte`,
delimiter and buffer-read-end/read-bytes helpers (`findDelimAux`, `bufferReadEnd`,
`bufferReadBytes`), and the full `GoBytesReader` state machine (len/read/read-at/
read-byte/read-rune/reset/seek/unread-byte/unread-rune/write-to) with bounds,
clamping, state-transition, rejection and roundtrip laws.


**Theorems (109):** `doubleUntil_ge_cap`, `doubleUntil_ge`, `two_pow_ge_self`, `ensureCapNat_no_growth`, `ensureCapNat_ge_capacity`, `ensureCapNat_ge_needed`, `ensureCapNat_idempotent`, `ensureCapNat_growth_atLeast64`, `ensureCapNat_examples`, `list_take_length_le`, `bufferLen_zero_of_ge`, `bufferLen_eq`, `bufferAvailable_eq`, `bufferAvailable_zero`, `bufferAvailable_le_capacity`, `bufferEnsure_capacity`, `bufferEnsure_ge_capacity`, `bufferEnsure_ge_needed`, `bufferEnsure_data_off`, `bufferEnsure_idempotent`, `bufferGrow_capacity_ge`, `bufferGrow_data`, `bufferReset_fields`, `bufferReset_capacity`, `bufferReset_available`, `bufferRead_nonpositive`, `bufferRead_positive`, `bufferReadNat_atEnd`, `bufferReadNat_within`, `bufferReadNat_clamped`, `bufferReadNat_length_le`, `bufferRead_state_lastOp`, `bufferReadAt_nonpositive`, `bufferReadAt_negative`, `bufferReadAt_atEnd`, `bufferReadAt_within`, `bufferReadAt_clamped`, `bufferReadAt_ignores_off`, `bufferBytes_length`, `bufferBytes_within`, `bufferPeek_nonpositive`, `bufferPeek_atEnd`, `bufferPeek_within`, `bufferPeek_ignores_lastOp`, `bufferTruncate_noop`, `bufferTruncate_len`, `bufferTruncate_preserves_off_cap`, `bufferWrite_data`, `bufferWrite_mem`, `bufferWrite_total_le_capacity`, `bufferWrite_capacity_ge_old`, `bufferWrite_preserves_off_rune`, `bufferReadByte_eof`, `bufferReadByte_valid`, `bufferUnreadByte_rejects`, `bufferUnreadByte_accepts`, `bufferUnreadByte_keeps_runeSize`, `bufferUnreadByte_after_readByte`, `bufferUnreadRune_rejects`, `bufferUnreadRune_accepts`, `bufferUnreadRune_example_roundtrip`, bufferWriteByte_data, bufferWriteByte_mem, bufferWriteByte_length, bufferWriteByte_total_le_capacity, bufferWriteByte_capacity_ge_old, bufferWriteByte_off_rune, findDelimAux_bounds, findDelimAux_head_eq, findDelimAux_none, bufferReadEnd_le_length, bufferReadEnd_ge_off, bufferReadBytes_off, bufferReadBytes_lastOp, bufferReadBytes_atEnd, bufferReadBytes_length_le, bufferReadBytes_no_delim, bufferReadBytes_examples, bytesReaderLen_zero_of_ge, bytesReaderLen_eq, bytesReaderLen_le_length, bytesReaderRead_nonpositive, bytesReaderRead_atEnd, bytesReaderRead_within, bytesReaderRead_clamped, bytesReaderReadAt_negative, bytesReaderReadAt_atEnd, bytesReaderReadAt_nonpositive, bytesReaderReadAt_within, bytesReaderReadAt_ignores_state, bytesReaderReadByte_valid, bytesReaderReadByte_eof, bytesReaderReadRune_eof, bytesReaderReset_state, bytesReaderSeek_start, bytesReaderSeek_current, bytesReaderSeek_end, bytesReaderSeek_negative, bytesReaderSeek_otherWhence, bytesReaderUnreadByte_rejects, bytesReaderUnreadByte_accepts, bytesReaderUnreadByte_keeps_runeSize, bytesReaderUnreadByte_after_readByte, bytesReaderUnreadRune_rejects, bytesReaderUnreadRune_accepts, bytesReaderUnreadRune_after_readRune, bytesReaderWriteTo_rest, bytesReaderWriteTo_state, bytesReaderWriteTo_example.


### `gobuild.x` (`GoBuild`)

Source: `stdlib/ext/compat-go/gobuild.x` lines 22-475 (pure helper subset).
Modelled: `GoBuildContext` subset/default, `split_path_list`/separator,
`is_local_import`, `is_dir`, `to_slash`, known GOOS/GOARCH lists and unix list
(202-220), `match_tag` (148-170), fixed `has_go_os_arch_suffix` (172-200,
following Go `goodOSArchFile` extension/prefix cut, `test` strip, known
OS/arch pair/single matching via `gobuild_match_tag`), `match_file` (222-234),
`package_is_command` (268-275), fixed `quoted_at` (401-414, unclosed quote
returns empty), `list_contains` (441-448), `merge_strings` (450-458), and
`split_path_list` (128-133).

Key laws: path/list splitting and slash idempotence/length, local-import/dir
predicates and examples, known OS/arch/unix membership and case sensitivity,
tag matching branches/custom tags/unix quirk, suffix pair/single/test matching
and mismatched-suffix/`.go` regression laws, package-main handling, quoted-at
normal/missing/unclosed examples, list membership, merge membership/preservation/
subset/idempotence, and path-list split examples.

Gaps: filesystem `is_abs_path`/`join_path`/`src_dirs`/`has_subdir`/`open_file`/
`read_dir`, `package_name`/`package_doc`, `collect_imports`/`sort_entries`,
`import_resolved`/`context_import`/`import` package graph and errors,
`multiple_package_error_string`/`no_go_error_string`/`arch_char*`/`tool_dir`,
runtime/default context details, and real import resolution.


**Theorems (90):** `splitInc_nil`, `splitInc_single_nonSep`, `splitInc_single_sep`, `isLocalImportL_nil`, `isLocalImportL_dot_example`, `isLocalImportL_dotdot_example`, `isLocalImportL_dotSlash_example`, `isLocalImportL_dotdotSlash_example`, `isLocalImportL_dotName_example`, `isLocalImportL_slash_example`, `isLocalImportL_backslash_example`, `isLocalImportL_name_example`, `isLocalImportL_slash_cons`, `isLocalImportL_backslash_cons`, `isDirL_nil`, `isDirL_dot`, `isDirL_dotdot`, `isDirL_slash_example`, `isDirL_backslash_example`, `isDirL_file_example`, `isDirL_hidden_example`, `toSlashL_nil`, `toSlashL_length`, `toSlashL_idempotent`, `toSlashL_example`, `knownGoosNames_length`, `knownGoarchNames_length`, `unixGoosNames_length`, `isKnownGoosL_linux`, `isKnownGoosL_windows`, `isKnownGoosL_wasip1`, `isKnownGoosL_unknown`, `isKnownGoosL_case`, `isKnownGoarchL_amd64`, `isKnownGoarchL_arm64`, `isKnownGoarchL_wasm`, `isKnownGoarchL_unknown`, `isUnixGoosL_linux`, `isUnixGoosL_darwin`, `isUnixGoosL_windows`, `isUnixGoosL_js`, `matchTagL_goos`, `matchTagL_goarch`, `matchTagL_compiler`, `matchTagL_unix_branch`, `matchTagL_unix_ignores_custom_tags`, `matchTagL_custom_build`, `matchTagL_custom_tool`, `matchTagL_custom_release`, `matchTagL_not_matched`, `matchTagL_cgo_enabled`, `matchTagL_context_example`, `hasGoOsArchSuffixL_mismatchedGoos_amd64`, `hasGoOsArchSuffixL_mismatched_test`, `hasGoOsArchSuffixL_mismatched_amd64_test`, `hasGoOsArchSuffixL_matching_pair`, `hasGoOsArchSuffixL_matching_single`, `hasGoOsArchSuffixL_linux_pair`, `hasGoOsArchSuffixL_knownMismatch`, `hasGoOsArchSuffixL_archMismatch`, `hasGoOsArchSuffixL_noUnderscore`, `hasGoOsArchSuffixL_unknownPart`, `matchFileL_underscore_rejected`, `matchFileL_dot_rejected`, `matchFileL_syso_requires_goos`, `matchFileL_go_mismatched_goos`, `matchFileL_go_mismatched_test`, `matchFileL_go_matching_pair`, `matchFileL_go_known_mismatch`, `packageIsCommandL_empty`, `packageIsCommandL_main`, `packageIsCommandL_nonmain_iff`, `quotedAtL_normal_example`, `quotedAtL_unclosed_quote_empty`, `quotedAtL_lone_quote_example`, `quotedAtL_unclosed_after_prefix`, `quotedAtL_no_quote_example`, `quotedAtL_start_offset_example`, `listContainsL_iff`, `listContainsL_nil`, `mergeStringsL_nil`, `mergeStringsL_mem_iff`, `mergeStringsL_preserves_dst`, `mergeStringsL_contains_src`, `mergeStringsL_subset`, `mergeStringsL_idempotent_if_subset`, `mergeStringsL_example`, `splitPathListL_empty`, `splitPathListL_example`, `splitPathListL_semicolon_example`.


### `slicex.x` (`SliceX`)

Source: `stdlib/ext/compat-rust/slicex.x` lines 12-240. Modelled: `align_to`
(37-49 arithmetic wrapper), `new_uninit_slice` (`Option` slots, 51-63),
`try_new_uninit_slice` (65-74), `assume_init`/`assume_init_drop` (76-104),
`from_ref`/`from_mut` (106-112), pointer abstraction `PtrL`, `from_raw_parts`
(114-127), `from_ptr_range` (129-136), `intIndexGet`, fixed `get_disjoint_mut`
(138-158, bounds plus duplicate rejection), `array_transpose` (229-239), and
`array_from_fn` (206-214).

Key laws: alignment/rounding, uninitialised slice length/contents/error bounds,
assume-init all-some/ok/drop length/membership, ref/mut length/membership,
raw-parts length/membership/zero/negative, ptr-range same/negative, index oob,
disjoint-mut oob/valid and universal duplicate-in-tail/duplicate examples,
transpose length/membership/example, and array-from-fn length/membership/
nonpositive.

Gaps: raw pointer addresses/alignment/aliasing and unchecked raw pointer
dereference; `get_disjoint_unchecked_mut` (160-170); `array_into_iter` (173-204);
`array_try_from_fn` (216-227); `new_zeroed`/`try_new_zeroed`; panic/runtime-fail
paths and const-generic array types; `PtrL` is an abstract token, not memory.


**Theorems (46):** `alignToL_eq`, `alignToL_positive`, `alignToL_nonpositive`, `newUninitSlice_length`, `newUninitSlice_nonpositive`, `newUninitSlice_positive_length`, `newUninitSlice_mem_iff`, `tryNewUninitSlice_negative`, `tryNewUninitSlice_nonnegative`, `tryNewUninitSlice_ok_length`, `assumeInitList_nil`, `assumeInitList_none_head`, `assumeInitList_some_nil`, `assumeInitList_first_none`, `assumeInitList_allSome_ok`, `assumeInitList_example`, `assumeInitDrop_length`, `assumeInitDrop_mem`, `fromRefL_length`, `fromRefL_mem_iff`, `fromMutL_eq_fromRefL`, `fromRawPartsL_zero`, `fromRawPartsL_negative`, `fromRawPartsL_length`, `fromRawPartsL_mem`, `fromPtrRangeL_same`, `fromPtrRangeL_negative`, `getDisjointMutL_nil`, `intIndexGet_none_of_oob`, `intIndexGet_zero_cons`, `getDisjointMutL_oob_head`, `getDisjointMutL_oob_examples`, `getDisjointMutL_valid_example`, `getDisjointMutL_duplicate_zero`, `getDisjointMutAux_duplicate_in_tail`, `getDisjointMutL_duplicate_example`, `getDisjointMutAux_length`, `arrayTransposeL_nil`, `arrayTransposeL_lengths`, `arrayTransposeL_fst_mem`, `arrayTransposeL_snd_mem`, `arrayTransposeL_example`, `arrayFromFnL_nonpositive`, `arrayFromFnL_length`, `arrayFromFnL_mem_iff`, `arrayFromFnL_example`.


### `str2x.x` (`Str2X`)

Source: `stdlib/ext/compat-rust/str2x.x` lines 110-326. Modelled: `try_reserve`
range guard (`MAX` 9223372036854775807; source `str2x_string_try_reserve`,
128-137), UTF-16BE `swap16`/`from_utf16be` (139-157), `StringDrain` range/as-str
(172-180), `StringIntoChars` (182-192), `FromUtf8Error`/`Utf8Error` metadata
(194-207), `remainder` (217), `string_from_raw_parts` validation (221-229),
pattern prefix/suffix/strip helpers (236-256), `StrSearcher` and `searcher_next`
overlapping search (258-292), and reverse-searcher stub (294-304).

Key laws: reserve boundary examples/ok iff, byte swapping involution/range/
examples, UTF-16BE length/nil/example, drain range/as-str/nat score
empty/full/membership, into-chars roundtrip, UTF-8 error metadata, raw-parts
bounds/length/membership/full, pattern prefix/suffix/strip iff, simple search
empty/found/none, searcher matched/found/none/empty-pattern/overlap, and reverse
stub none.

Gaps: real allocation/capacity side effects and exact ByteString capacity
routines; UTF-8 decoding/validation and lossy conversion; `from_utf16_le_lossy`;
UTF-16 error/parse error messages; full `Pattern`/`is_contained_in`; builder
methods (`next_match`/`next_reject`/reverse match), string-casing/char-boundary
UTF-8 validity, and runtime allocation failure.


**Theorems (42):** `tryReserveL_negative`, `tryReserveL_tooBig`, `tryReserveL_ok_iff`, `tryReserveL_exact_max_zero`, `tryReserveL_over_max_zero`, `tryReserveL_exact_eq`, `swap16Unit_range`, `swap16Unit_example_A`, `swap16Unit_example_FF`, `swap16Unit_example_FFFF`, `fromUtf16BEL_length`, `fromUtf16BEL_nil`, `fromUtf16BEL_example`, `stringDrainAsStrL_eq_nat`, `stringDrainAsStrNat_empty`, `stringDrainAsStrNat_length`, `stringDrainAsStrNat_full`, `stringDrainAsStrNat_mem`, `stringDrainAsStrL_full`, `intoChars_as_str`, `intoChars_as_str_eq`, `fromUtf8ErrorUtf8_errorLen_zero`, `fromUtf8ErrorNew_data`, `remainderL_id`, `stringFromRawPartsL_nonpositive`, `stringFromRawPartsL_length`, `stringFromRawPartsL_mem`, `stringFromRawPartsL_full`, `patternIsPrefixOfL_iff`, `patternIsSuffixOfL_iff`, `patternStripPrefixOfL_prefix`, `patternStripPrefixOfL_nonprefix`, `patternStripSuffixOfL_suffix`, `patternStripSuffixOfL_nonsuffix`, `findFromSimple_emptyNeedle`, `searcherNextL_matched`, `searcherNextL_found`, `searcherNextL_none`, `searcherNextL_emptyPattern`, `searcherNextL_after_empty`, `searcherNextL_overlap_example`, `reverseSearcherNextBackL_none`.


### `goconstant.x` (`GoConstant`)

Source: `stdlib/ext/compat-go/goconstant.x` lines 23-682. Modelled: kind
constants/unknown record, decimal `natToStrL`/`intToStrL` stringification
(formatter abstraction), `pow10L`, constructors `make_bool` (47-55),
`make_string` (57-62), `make_int64` (64-70), `make_uint64` (72-83), rational/
kind/exact/value string functions (109-114, 223-267), `to_int`/`to_float`/
`to_complex` (268-309), `sign`/`signL` (310-322), `compare` (323-343),
`unary_op` (345-375), simple binary string/bool ops and `num`/`denom`/`imag`
accessors (377-524), bool/string/length conversions (525-539), int64/uint64
conversion guards (540-565), `fitsInt64`/`fitsUint64`, and `unquote` (659-682).

Key laws: constructor fields/kind/text/uint64 wrap, numeric formatting
zero/positive/negative/length, pow10 positivity/examples, rational/kind/exact/
value string cases, conversion results, sign bounds/zero/pos/neg/complex
quirks, compare incompatible/self/bool/ratio cross cases, unary/binary examples,
num/denom/imag cases, bool/string/length iff, int64/uint64 guards and bounds,
and unquote stripping/trailing-backslash examples.

Gaps: arbitrary-precision `BigInt` reduction/GCD, `parse_decimal` (116-185),
float/rational conversion (`make_float64`/`float_to_rational`), `make_imag`,
`make_from_bytes`, `make_from_literal`, full rational/complex arithmetic
(`rat_add`, `shift`, `bit_len`, `real`), `float64_val`/`float32_val`, `bytes`,
and exact big-integer formatting/rounding. Lean `Int` is used as an abstract
unbounded integer, not an implementation of `BigInt`. The deepening pass adds
the record-level `unknownConst` default and its nine field laws
(`unknownConst_kind`, `_num`, `_den`, `_reNum`, `_reDen`, `_imNum`, `_imDen`,
`_text`, `_bval`).


**Theorems (104):** `intToStrL_zero`, `intToStrL_42`, `intToStrL_neg7`, `natDigitsFuel_nonempty`, `intToStrL_nonempty`, `pow10Aux_pos`, `pow10L_nonpositive`, `pow10L_pos`, `pow10L_examples`, `unknownConst_kind`, `unknownConst_num`, `unknownConst_den`, `unknownConst_reNum`, `unknownConst_reDen`, `unknownConst_imNum`, `unknownConst_imDen`, `unknownConst_text`, `unknownConst_bval`, `makeBoolL_kind`, `makeBoolL_bval`, `makeBoolL_true_text`, `makeBoolL_false_text`, `makeStringL_fields`, `makeInt64L_fields`, `makeUint64L_nonneg`, `makeUint64L_neg`, `makeUint64L_minus_one`, `ratStringL_den_one`, `ratStringL_den_zero`, `ratStringL_example`, `kindStringL_values`, `kindStringL_default`, `kindStringL_example_99`, `exactStringL_unknown`, `exactStringL_bool_true`, `exactStringL_bool_false`, `exactStringL_string`, `exactStringL_int`, `exactStringL_complex_example`, `valueStringL_string`, `valueStringL_int`, `toIntL_int`, `toIntL_float`, `toIntL_other`, `toIntL_example_pos`, `toIntL_example_neg`, `toFloatL_float`, `toFloatL_int`, `toFloatL_other`, `toComplexL_complex`, `toComplexL_int`, `toComplexL_float`, `toComplexL_other`, `signInt_bounds`, `signInt_zero`, `signInt_pos`, `signInt_neg`, `signL_nonNumeric`, `signL_int`, `signL_float_zeroNum`, `signL_float_negDen`, `signL_bounds`, `compareL_incompatible`, `compareL_string_self`, `compareL_int_self`, `compareL_bool_true_false`, `compareL_bool_false_true`, `compareL_bool_self`, `compareL_ratio_cross`, `unaryOpL_plus`, `unaryOpL_neg_int`, `unaryOpL_not_bool`, `unaryOpL_not_nonbool`, `unaryOpL_unknown_op`, `binaryStringOpL_concat`, `binaryBoolOpL_and`, `binaryBoolOpL_or`, `numL_int_float`, `numL_complex`, `numL_other`, `denomL_kind`, `denomL_float`, `denomL_nonfloat`, `imagL_complex`, `imagL_noncomplex`, `boolValL_iff`, `stringValL_iff`, `stringLenL_iff`, `int64ValL_int_inrange`, `int64ValL_int_out`, `int64ValL_nonNumeric`, `int64ValL_float_denNotOne`, `fitsInt64_examples`, `uint64ValL_ok`, `uint64ValL_negative`, `uint64ValL_float`, `unquoteL_short`, `unquoteL_nil`, `unquoteL_one`, `unquoteL_normal_example`, `unquoteL_strips_arbitrary_example`, `unquoteL_newline_example`, `unquoteL_unknown_escape_example`, `unquoteL_trailing_backslash_example`.


### `bstr.x` (`BStr`)

Source: `stdlib/ext/compat-rust/bstr.x` lines 21-772. Modelled: per-byte
`escape_ascii_byte` (26-40), `escape_unicode_char` (92-94), split char-range
helpers `slice_chars`/`char_range_get`/`slice_nat_list` (191-211),
`strip_circumfix_text` (269-277), `ascii_char_at` (452-461),
`is_ascii_bytes`/`as_ascii` (293-309, 579-593), `string_insert`/`insert_str`/
`pop`/`remove`/`drain`/`split_off` (463-545), `partition_dedup` (360-373),
`shift_left`/`shift_right` (398-420), and hex helper.

Key laws: ASCII escape coverage (tab/CR/LF/backslash/quotes/printable/hex),
Unicode escape examples, slice range negative/reversed/too-long/valid/full,
circumfix prefix/suffix checks, ASCII char and byte checks, insert bounds/length/
end/zero, pop decomposition, remove bounds/example, drain bounds/reverse/full/
example, split-off zero/end/valid, partition dedup length sum/examples, and
shift examples/zero/length.

Gaps: Unicode/UTF-8 boundary logic (`is_char_boundary`, floor/ceil, char indices,
`escape_debug`/`escape_default` whole-string, `utf8_chunks`, `substr_range`,
`rmatches`, subslice/rmatch indices, byte-level pop/insert/remove/resize/extend/
drain/retain/split_off/rsplit/split_at/checked, from_utf16_lossy, string
replace/retain/remove_matches, select_nth_unstable, chunk_by), and panics/runtime
preconditions for invalid char boundaries.


**Theorems (65):** `escapeAsciiByteL_tab`, `escapeAsciiByteL_cr`, `escapeAsciiByteL_lf`, `escapeAsciiByteL_backslash`, `escapeAsciiByteL_squote`, `escapeAsciiByteL_dquote`, `escapeAsciiByteL_printable`, `escapeAsciiByteL_hex_examples`, `escapeUnicodeCharL_examples`, `sliceCharsL_empty`, `sliceCharsL_length`, `sliceCharsL_full`, `charRangeGetL_negative`, `charRangeGetL_reversed`, `charRangeGetL_tooLong`, `charRangeGetL_valid`, `charRangeGetL_full`, `charRangeGetL_empty_range`, `charRangeGetL_example`, `stripCircumfixTextL_noPre`, `stripCircumfixTextL_noSuf`, `stripCircumfixTextL_some`, `stripCircumfixTextL_overlap_example`, `asciiCharAtL_negative`, `asciiCharAtL_examples`, `isAsciiBytesL_iff`, `isAsciiBytesL_nil`, `isAsciiBytesL_examples`, `asAsciiL_some`, `asAsciiL_none`, `asAsciiL_iff`, `stringInsertL_negative`, `stringInsertL_tooLarge`, `stringInsertL_zero`, `stringInsertL_end`, `stringInsertL_length`, `stringInsertStrL_zero`, `stringInsertStrL_end`, `stringInsertStrL_length`, `stringPopL_nil`, `stringPopL_append`, `stringPopL_example`, `stringRemoveL_negative`, `stringRemoveL_example`, `stringRemoveL_outOfBounds`, `stringDrainL_negative`, `stringDrainL_reversed`, `stringDrainL_tooLong`, `stringDrainL_full`, `stringDrainL_empty_range`, `stringDrainL_example`, `stringSplitOffL_zero`, `stringSplitOffL_end`, `stringSplitOffL_valid`, `partitionDedupL_nil`, `partitionDedupAux_length`, `partitionDedupL_length_sum`, `partitionDedupL_examples`, `shiftLeftL_negative`, `shiftLeftL_example`, `shiftRightL_example`, `shiftLeftL_zero`, `shiftLeftL_length`, `shiftRightL_zero`, `shiftRightL_length`.


### `intops.x` (`IntOps`)

Source: `stdlib/ext/compat-rust/intops.x` lines 24-665 (core checked helper
subset). Modelled: `bits_mask` (24-29), `min_value`/`max_value` (30-45), `fits`
(47-53), `normalize` (55-64) with `normalizeSmall` modular arithmetic,
checked `add`/`sub`/`mul`/`neg`/`abs`/`div`/`rem`/`shl`/`shr` (65-218), `abs`
(610-616), `unsigned_abs` (617-624), `signum` (625-631), `is_positive`/
`is_negative` (632-639), `midpoint` (647-653), and `clamp_magnitude` (654-663).

Key laws: power-of-two positivity, mask nonpositive/wide/examples, min/max
value cases and 64-bit endpoints, fits 8-bit signed/unsigned iff and 64-bit
behavior, normalized signed/unsigned bounds and zero/idempotence, checked op
some/none specs and examples, division/remainder by zero and signed min/-1
overflow, shift range rejection and signed/unsigned examples, abs/unsigned_abs/
signum relations, midpoint floor examples, and clamped range bounds.

Gaps: strict and unchecked families, `checked_pow`/`next_power_of_two`/
`signed_diff`/`div_exact`/`isqrt`, casts/truncate/widen/funnel/extract/deposit/
carrying/borrowing/carryless/widening multiplication, from_str/ascii/endian,
div_euclid/floor/ceil/exact, bit highest/lowest helpers, and exact 64-bit
bit-pattern semantics remain unmodelled. The deepening pass adds the
wrapping/saturating/overflowing add/sub/mul/neg/abs families over `normalizeL`,
with commutativity/self/zero laws, overflow-flag iff and example matrices, and
checked-vs-saturating relation laws. `bitsMaskL`, `minValueL`/`maxValueL`,
`fitsL`, and `normalizeL` collapse widths `>= 64` to the signed-64/unsigned-64
boundary abstraction (e.g. `normalizeL v 64 = v` and `bitsMaskL width = -1` for
`width >= 64`); negative/zero widths are treated as zero. `checkedShrL` signed
uses floor division, and shifts are abstract multiplication/division rather than
bit-level operations.


**Theorems (84):** `pow2Int_pos`, `bitsMaskL_nonpositive`, `bitsMaskL_64`, `bitsMaskL_examples`, `minValueL_unsigned`, `minValueL_nonpositive`, `minValueL_8_signed`, `minValueL_64_signed`, `maxValueL_8_unsigned`, `maxValueL_8_signed`, `maxValueL_64_unsigned`, `maxValueL_64_signed`, `fitsL_64_signed`, `fitsL_64_unsigned`, `fitsL_8_signed_iff`, `fitsL_8_unsigned_iff`, `fitsL_8_examples`, `normalizeSmall_unsigned_bounds`, `normalizeSmall_signed_bounds`, `normalizeL_nonpositive`, `normalizeL_64`, `normalizeL_zero`, `normalizeL_unsigned_bounds`, `normalizeL_signed_bounds`, `normalizeL_idempotent_unsigned`, `normalizeL_examples`, `checkedAddL_eq_some`, `checkedSubL_eq_some`, `checkedMulL_eq_some`, `checkedAddL_examples`, `checkedSubL_examples`, `checkedMulL_examples`, `checkedNegL_examples`, `checkedAbsL_examples`, `checkedDivL_by_zero`, `checkedRemL_by_zero`, `checkedDivL_examples`, `checkedRemL_examples`, `checkedShlL_outOfRange`, `checkedShlL_examples`, `checkedShrL_outOfRange`, `checkedShrL_examples`, `absL_unsigned_eq`, `absL_examples`, `unsignedAbsL_examples`, `signumL_bounds`, `signumL_examples`, `isPositiveL_signum`, `isNegativeL_signum`, `midpointL_examples`, `clampMagnitudeL_inRange_examples`, `clampMagnitudeL_signed_bounds`, `clampMagnitudeL_unsigned_bounds`, wrappingAddL_comm, wrappingMulL_comm, wrappingSubL_self, wrappingNegL_zero, wrappingAddL_examples, wrappingSubL_examples, wrappingMulL_examples, wrappingNegL_examples, saturatingAddL_examples, saturatingSubL_examples, saturatingNegL_examples, saturatingAbsL_examples, overflowingAddL_examples, overflowingSubL_examples, overflowingMulL_examples, overflowingNegL_examples, overflowingAbsL_examples, overflowingAddL_snd_iff, overflowingSubL_snd_iff, overflowingMulL_snd_iff, overflowingNegL_snd_iff, overflowingAbsL_snd_iff, overflowingAddL_fst_none, overflowingNegL_fst_none, saturatingAddL_of_checked, saturatingAddL_of_checked_none_ge, saturatingAddL_of_checked_none_lt, saturatingSubL_of_checked, saturatingSubL_of_checked_none_ge, saturatingNegL_unsigned, saturatingAbsL_unsigned.


## Deepening follow-up (2026-12-21)

This follow-up modified only `formal/XDesign/StdlibCompatPure.lean` and this
ledger among the Pure deliverables (no `stdlib/`, test, other formal file,
`formal/XDesign.lean`, compiler, or git history changes). The Lean file grew
from 843 to **1041 theorems** (+198), with 426 definitions, 20 structures and 15
inductives; the required `lake env lean XDesign/StdlibCompatPure.lean` check
exits 0 and contains no `sorry`/`admit`/`native_decide`/custom axioms.

Added coverage (all `import Init` core-only models matching source behavior):

- `GoStrings` (+24, 36 -> 60): replacer search/rewrite (`findReplacement`,
  `replaceAux`, `replacerReplace`), special-case mapping model
  (`mapSpecialL`/`mapSpecialWhich`), and string/byte builder writes
  (`builderWriteStringModel`, `builderWriteByteModel`) with nil/empty/head,
  length/identity/composition, field and snoc laws and examples.
- `GoSort` (+10, 12 -> 22): binary search model (`searchAux`,
  `gosortSearchModel`) with in-bounds result and monotone first-true
  specification, and `find` model (`findAux`, `gosortFindModel`) with index
  bounds, found/false iff and comparator-direction examples (source moves right
  when `cmp mid > 0`).
- `GoStrConv` (+25, 50 -> 75): byte/string escaping (`escapeShortByte`,
  `hex4Digits`, `hex8Digits`, `charNeedsEscape`, `escapeCharL`,
  `escapeStringL`), quote construction (`quoteModel`) and quoted-prefix scanning
  (`scanQuoted`, `quotedPrefixL`) with quote/backslash/backtick, unclosed,
  astral lowercase-hex and prefix laws.
- `GoBytesX` (+48, 61 -> 109): byte writing (`bufferWriteByte`), delimiter and
  buffer-read-end/read-bytes helpers (`findDelimAux`, `bufferReadEnd`,
  `bufferReadBytes`), and the full `GoBytesReader` state machine
  (`bytesReaderLen`, `Read`, `ReadAt`, `ReadByte`, `ReadRune`, `Reset`, `Seek`,
  `UnreadByte`, `UnreadRune`, `WriteTo`) with bounds, clamping, state-transition,
  rejection and roundtrip laws.
- `IntOps` (+31, 53 -> 84): wrapping/saturating/overflowing add/sub/mul/neg/abs
  over `normalizeL`, with commutativity/self/zero laws, overflow-flag iff and
  example matrices, and checked-vs-saturating relation laws.

A later pass added 42 more theorems (981 -> 1023): GoSlices +33 (the `*_func`
variants, sorted comparator, max/min selectors, `insertAt`, `replaceRange`,
`growModel`/`clipModel`) and GoConstant +9 (`unknownConst` default field laws).

Updated gaps are recorded in each module section above: remaining Pure gaps
include heap `sift_down`/sort and stability for `GoSort`, full unquote/complex
conversion for `GoStrConv`, real UTF-8 and full Unicode case tables for
`GoStrings`, buffer read-rune/write-string/read-string/write-from and case
mappings for `GoBytesX`, and strict/unchecked/pow/isqrt/casts/bit helpers for
`IntOps`.

## Explicit unmodelled gaps (summary)

Per-module gaps are listed above. In addition, the following cross-cutting
features are outside the models throughout:

- Runtime failures/panics and allocation/aliasing effects; mutable in-place
  loops are represented by pure list/state results.
- Real UTF-8/UTF-16 encoding, decoding, validity checks, and Unicode character
  classification/case mapping (except ASCII intervals explicitly modelled).
- Arbitrary-precision `BigInt` internals, floating-point IEEE bit-level
  arithmetic, hardware integer width wrap/overflow (the `IntOps` abstraction is
  documented above), pointers/memory addresses, filesystem/process I/O, and
  package/import graph behavior.
- Generic type parameters and function-valued callbacks beyond the fixed
  `Int`/`Nat`/`List Nat` specialisations and simple function abstractions used
  in the models.

## Verification checklist

- `formal/XDesign/StdlibCompatPure.lean` imports only `Init`.
- `grep` confirms no `sorry`, `admit`, `native_decide`, or custom `axiom`
  declaration in the Lean file (the only occurrence of these words is in the
  header comment stating they are absent).
- Required `lake env lean XDesign/StdlibCompatPure.lean` check exits 0.
- The 843 theorems present at the prior pass were audited with `#print axioms`;
  their dependencies are subsets of `propext`, `Classical.choice`, and
  `Quot.sound` (181 use none). The 180 deepening additions recompile exit 0 in
  the same `import Init` file with no `sorry`/`admit`/`native_decide`/custom
  axioms (full axiom distribution not recomputed for them).
- Targeted regression tests `gobuild_test.x`, `gostrings_test.x`, and
  `slicex_disjoint_test.x` all exit 0.
- Only the files listed at the top of this ledger were created or modified;
  existing formal files, `formal/XDesign.lean`, and compiler runtime were not
  edited. No scratch files remain in the repository.
