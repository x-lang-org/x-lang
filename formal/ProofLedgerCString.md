# X Stdlib CString — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 model and machine-checked contracts in
`formal/XDesign/StdlibCString.lean` (namespace `XDesign.Stdlib.CString`) for
the pure-X C `<string.h>` compatibility module
`stdlib/ext/compat-c/cstring.x`.

## Scope

- Modeled:
  - Shared list/index helpers: `getD` agreement with `getElem`/membership,
    `getD` through `take`, and the `firstIndex` scan with its exact
    none/some specifications (`firstIndex_none_iff`, `firstIndex_spec`,
    `firstIndex_some_lt`).
  - `cstring_memccpy`: bounded copy of source bytes up to and including the
    stop byte over `List Nat` byte lists. The model returns the updated
    destination prefix and `some k` (stop found at index `k-1`) or `none`;
    bounds, exact index/stop characterization, copied-length/destination
    length, prefix/no-stop destination update, stop membership and examples
    are proved (`memccpyResult_eq_none_iff`, `memccpyResult_eq_some_iff`,
    `memccpyResult_le_limit`, `memccpyCopied_length`,
    `memccpyCopied_len_le_dst`, `memccpyDest_length`,
    `memccpyDest_no_stop`, `memccpy_examples`).
  - `cstring_strspn`: leading prefix length over an accept set, with
    length bound, cons laws, all-accepted iff, zero iff, prefix membership
    boundary and append law (`strspn_le_length`, `strspn_cons`,
    `strspn_eq_length_iff`, `strspn_zero_iff`, `strspn_prefix_mem`,
    `strspn_boundary_not_mem`, `strspn_append`, `strspn_examples`).
  - `cstring_strcspn`: first index of a rejecting character or string
    length, with exact index/none specification, length bound, equality
    iff, prefix-clear and first-reject properties, cons/zero/append laws and
    examples (`indexAny_eq_none_iff`, `indexAny_spec`,
    `strcspn_le_length`, `strcspn_eq_length_iff`, `strcspn_prefix_clear`,
    `strcspn_first_reject`, `strcspn_cons`, `strcspn_zero_iff`,
    `strcspn_append`, `strcspn_examples`).
  - `cstring_strncpy`: take-then-zero-pad model with length = count,
    take/pad forms, zero pad slices, idempotence, prefix form, negative
    integer wrapper and examples (`strncpy_length`,
    `strncpy_pad_of_length_le`, `strncpy_drop_pad`, `strncpy_pad_zeros`,
    `strncpy_idempotent`, `strncpyI_nonpos`, `strncpyI_length`).
  - `cstring_strndup`: `take count`, length = `min count len`, idempotence,
    self when `len <= count`, prefix form, integer wrapper
    (`strndup_length`, `strndup_idempotent`,
    `strndup_eq_self_of_length_le`, `strndup_prefix`, `strndupI_nonpos`,
    `strndupI_length`).
  - `cstring_strnlen` / `cstring_strnlen_s`: `min len maxsize` with upper
    bounds, equality iff-length and iff-maxsize, integer wrappers and
    alias (`strnlen_le_length`, `strnlen_le_maxsize`,
    `strnlen_eq_length_iff`, `strnlen_eq_maxsize_iff`, `strnlenI_eq`,
    `strnlenI_nonpos`, `strnlenS_eq_strnlenI`).
  - `cstring_strncat`: append at most `count` scalars with length law,
    count-zero and full-append laws, prefix form, integer wrapper and
    examples (`strncat_length`, `strncat_zero`,
    `strncat_full_of_length_le`, `strncat_prefix`, `strncatI_nonpos`,
    `strncatI_length`).
  - `cstring_strncmp`: lexicographic prefix comparison with range,
    reflexivity, antisymmetry, zero iff equal prefixes, integer wrapper and
    examples (`compareCodes_range`, `compareCodes_self`,
    `compareCodes_eq_zero_iff`, `compareCodes_antisymm`,
    `strncmp_range`, `strncmp_self`, `strncmp_antisymm`,
    `strncmp_eq_zero_iff`, `strncmp_zero_count`, `strncmp_examples`).
  - `cstring_strerror`: C errno table entries `12/13/17/18/22/28/32/33/34/75/84`
    (`errnoMessage_12` ... `errnoMessage_84`), fallback of all codes `< 12`
    to `errors.kind_from_code` and the 12-entry `ErrorKind` message table
    (`strerror_errno_table`, `strerror_kind_table`, `strerror_of_kindCode`,
    `strerror_of_lt12`), negative codes mapping to `error`, unknown
    non-table codes `> 11` producing the `"Unknown error " + decimal(code)`
    form (`strerror_unknown_of_gt11`, `strerror_14`), and decimal digit
    helpers (`decDigits_ne_nil`, `decDigits_digits`, `decDigits_zero`).
  - `cstring_strerror_s` / `cstring_strerrorlen_s`: truncation to
    `buffer_size - 1` with length bounds, prefix property, full-message
    copy when the buffer fits, truncation length equality, integer wrapper,
    and the `strerrorlen_s` length identities including the exact-fit
    `length + 1` buffer law (`strerrorS_length_le`,
    `strerrorS_length_le_pred`, `strerrorS_prefix`,
    `strerrorS_eq_message_of_lt`, `strerrorS_truncates_length`,
    `strerrorSI_nonpos`, `strerrorSI_length_le`,
    `strerrorlenS_eq_length`, `strerrorlenS_strerrorS_succ`,
    `strerrorlenS_length`, `strerrorlenS_truncates_length`).
  - Annex K result contracts: `cstring_strcpy_s`, `cstring_strncpy_s`,
    `cstring_strncat_s` modelled as `Result Nat ErrorKind`. Success iff
    size conditions (`strcpyFits`), success value = source length,
    refusal branches for non-positive destination size, overflow and small
    capacity; `strncpy_s` invalid count (`< -1`), truncation rejection,
    `-1`/non-negative `count >= source.length` acceptance, full ok-iff and
    non-fit rejection; `strncat_s` zero destination/count bounds
    rejection, negative-count full suffix, tail truncation, full ok-iff and
    non-fit rejection; concrete examples for all three.
  - `bytes_to_text_prefix`: prefix before the first zero byte, with no-zero
    element law, length bound, self on zero-free input, decomposition into
    prefix plus empty-or-zero-headed tail, append laws with/without a zero
    in the prefix, equality with `take (strcspn data [0])`, length =
    `strcspn data [0]`, and examples.
- Not modeled here:
  - Mutable `Bytes` destination writes and aliasing in `strcpy_s` /
    `strncpy_s` / `strncat_s`; only result kind/value is modelled and
    `strncat_s` takes the already-decoded `base` text prefix explicitly
    (the `bytes_to_text_prefix(destination)` call is modelled separately,
    not connected to a mutable destination buffer).
  - X string scalar storage versus UTF-8 byte encoding: strings are lists
    of scalar code points and `bytes.from_string(source)` byte length in
    `strcpy_s` is represented by the source scalar-list length. This is
    exact for ASCII/byte strings; byte lengths of non-ASCII UTF-8 texts
    (and the mixed scalar-length/byte-length checks in `strncpy_s`) are not
    modelled.
  - `strings.contains_char`, `strings.index_any`, `strings.compare` and
    `bytes.get/set/length` runtime internals; they are modelled as list
    membership, first-index and lexicographic scalar comparison.
  - `Error` messages and `code` fields; only `ErrorKind` is retained.
  - 64-bit signed integer overflow/truncation and negative-size arithmetic
    beyond the explicit `Int.toNat`/`<= 0` guards; decimal formatting for
    negative or out-of-64-bit codes is not modelled (`unknownMessage` uses
    `code.toNat` for the `code > 11` branch).
  - NUL terminator byte content written by the Annex K functions (only
    size/result contracts are proved) and the `bytes_to_text_prefix`
    string-builder append path.

## Theorems (182)

- Shared list helpers: `getD_eq_getElem`, `getD_mem`, `getD_take_of_lt`,
  `firstIndex_none_iff`, `firstIndex_spec`, `firstIndex_some_lt`.
- `cstring_memccpy`: `memccpyResult_eq_none_iff`,
  `memccpyResult_eq_some_iff`, `memccpyResult_le_limit`,
  `memccpyResult_none_of_no_stop`, `memccpyCopied_length`,
  `memccpyCopied_len_le_dst`, `memccpyCopied_take`,
  `memccpyResult_eq_copiedLen_of_stop`, `memccpyDest_length`,
  `memccpyDest_prefix`, `memccpyDest_take_copied`, `memccpyDest_no_stop`,
  `memccpyResult_stop_mem`, `memccpy_examples`.
- `cstring_strspn`: `strspnAux_le_length`, `strspn_le_length`,
  `strspn_cons_mem`, `strspn_cons_not_mem`, `strspn_cons`,
  `strspnAux_eq_length_iff`, `strspn_eq_length_iff`, `strspn_all_mem`,
  `strspn_zero_iff`, `strspnAux_prefix_mem`, `strspn_prefix_mem`,
  `strspnAux_boundary_not_mem`, `strspn_boundary_not_mem`,
  `strspnAux_append`, `strspn_append`, `strspn_examples`.
- `cstring_strcspn`: `indexAny_eq_none_iff`, `indexAny_spec`,
  `strcspn_le_length`, `strcspn_eq_length_iff`, `strcspn_prefix_clear`,
  `strcspn_first_reject`, `strcspn_cons`, `strcspn_zero_iff`,
  `strcspn_append`, `strcspn_examples`.
- `cstring_strncpy` / `strndup` / `strnlen`: `strncpy_zero`,
  `strncpy_length`, `strncpy_eq_take_of_le`, `strncpy_pad_of_length_le`,
  `strncpy_drop_pad`, `strncpy_pad_zeros`, `strncpy_idempotent`,
  `strncpy_prefix`, `strncpyI_nonpos`, `strncpyI_length`, `strndup_length`,
  `strndup_idempotent`, `strndup_eq_self_of_length_le`, `strndup_zero`,
  `strndup_prefix`, `strndupI_nonpos`, `strndupI_length`,
  `strnlen_le_length`, `strnlen_le_maxsize`, `strnlen_eq_length_iff`,
  `strnlen_eq_maxsize_iff`, `strnlenI_eq`, `strnlenI_nonpos`,
  `strnlenS_eq_strnlenI`.
- `cstring_strncat`: `strncat_eq_append_take`, `strncat_length`,
  `strncat_zero`, `strncat_full_of_length_le`, `strncat_prefix`,
  `strncatI_nonpos`, `strncatI_length`.
- `cstring_strncmp`: `compareCodes_range`, `compareCodes_self`,
  `compareCodes_eq_zero_iff`, `compareCodes_antisymm`, `strncmp_range`,
  `strncmp_self`, `strncmp_antisymm`, `strncmp_eq_zero_iff`,
  `strncmp_zero_count`, `strncmpI_nonpos`, `strncmpI_range`,
  `strncmpI_self`, `strncmpI_antisymm`, `strncmp_examples`.
- `cstring_strerror` / `strerror_s` / `strerrorlen_s`:
  `decDigitsAux_ne_nil`, `decDigits_ne_nil`, `decDigits_zero`,
  `decDigits_digits`, `errnoMessage_12`, `errnoMessage_13`,
  `errnoMessage_17`, `errnoMessage_18`, `errnoMessage_22`,
  `errnoMessage_28`, `errnoMessage_32`, `errnoMessage_33`,
  `errnoMessage_34`, `errnoMessage_75`, `errnoMessage_84`,
  `errnoMessage_none_of_lt12`, `errnoMessage_none_of_not_table`,
  `strerror_of_errno`, `strerror_unknown_of_gt11`, `strerror_of_lt12`,
  `kindFromCode_of_negative`, `strerror_negative`,
  `strerror_of_kindCode`, `strerror_errno_table`, `strerror_kind_table`,
  `strerror_14`, `strerrorS_eq_take`, `strerrorS_zero`,
  `strerrorS_length_le`, `strerrorS_length_le_pred`, `strerrorS_prefix`,
  `strerrorS_eq_message_of_lt`, `strerrorS_truncates_length`,
  `strerrorSI_nonpos`, `strerrorSI_length_le`,
  `strerrorlenS_eq_length`, `strerrorlenS_strerrorS_succ`,
  `strerrorlenS_length`, `strerrorlenS_truncates_length`.
- Annex K (`strcpy_s`, `strncpy_s`, `strncat_s`):
  `strcpyS_rejects_nonpositive`, `strcpyS_rejects_too_long`,
  `strcpyS_rejects_small_capacity`, `strcpyS_ok_iff`,
  `strcpyS_error_iff`, `strcpyS_accepts`, `strcpyS_success_value`,
  `strcpyS_success_fits`, `strcpyS_length_lt_dstSize`,
  `strcpyS_examples`, `boundedSource_eq_self_of_minus_one`,
  `boundedSource_eq_self_of_ge`,
  `boundedSource_eq_self_after_checks`, `boundedSource_length_le`,
  `strncpyS_invalid_count`, `strncpyS_rejects_truncation`,
  `strncpyS_count_minus_one`, `strncpyS_count_ge_source`,
  `strncpyS_ok_iff`, `strncpyS_ok_value`,
  `strncpyS_ok_count_conditions`, `strncpyS_ok_dst_conditions`,
  `strncpyS_rejects_dst`, `strncpyS_examples`, `strncatTail_of_neg`,
  `strncatTail_of_truncate`, `strncatTail_of_not_truncate`,
  `strncatTail_length_le`, `strncatTail_zero`,
  `strncatS_rejects_zero_size`, `strncatS_rejects_count_ge`,
  `strncatS_tail_neg`, `strncatS_ok_iff`, `strncatS_ok_value`,
  `strncatS_ok_count_lt`, `strncatS_ok_fits`,
  `strncatS_ok_dst_positive`, `strncatS_rejects_nonfit`,
  `strncatS_examples`.
- `bytes_to_text_prefix`: `bytesToTextPrefix_nil`,
  `bytesToTextPrefix_cons_zero`, `bytesToTextPrefix_cons_nonzero`,
  `bytesToTextPrefix_no_zero`, `bytesToTextPrefix_length_le`,
  `bytesToTextPrefix_eq_self_of_no_zero`,
  `bytesToTextPrefix_decomp`,
  `bytesToTextPrefix_append_zero_of_no_zero`,
  `bytesToTextPrefix_append_of_mem_zero`,
  `bytesToTextPrefix_append_of_not_mem_zero`,
  `bytesToTextPrefix_eq_take_strcspn`,
  `bytesToTextPrefix_length_eq_strcspn`,
  `bytesToTextPrefix_examples`.

## Build and axiom check

- Build: `cd formal && PATH=/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH lake build`
  → `Build completed successfully (119 jobs)` (Lean 4.37.1).
- No `sorry`, `admit`, `native_decide`, or custom `axiom` in the new file
  (grep-verified after stripping comments).

## Honest gaps

- `strcpy_s`/`strncpy_s`/`strncat_s` do not model the mutable destination
  writes or the trailing NUL byte; the model passes destination capacity as
  a separate `Nat` and proves result-kind/value contracts only. Aliasing or
  overlapping source/destination buffers (undefined in Annex K) is not
  modelled.
- Strings are scalar code-point lists and bytes are byte lists, but the
  source encodes `source: string` with `bytes.from_string` before comparing
  byte lengths in `strcpy_s`; the model uses scalar-list length for both
  scalar and byte lengths. This matches ASCII/byte strings; UTF-8 multi-byte
  encoding length differences are not represented, and the `strncpy_s`
  scalar-length check versus `strcpy_s` byte-length check is therefore
  collapsed to one length notion.
- `strncat_s` receives `base` already decoded; the source computes
  `bytes_to_text_prefix(destination)` from the mutable destination, whose
  buffer/zero scan is modelled separately as `bytesToTextPrefix`. The
  connection between `base` and a destination byte buffer is not proved.
- `strerror` messages are lists of scalar code points (`strCodes` of
  abstract string literals); the table strings are taken from the X source
  and checked by the named theorems, but `strCodes`/`String` runtime
  internals and non-ASCII literals are not modelled. Decimal formatting
  (`decDigits`) is proved non-empty and digit-only for non-negative naturals;
  the unknown branch uses `code.toNat` (only reachable for `code > 11`)
  rather than the runtime `string(code)` conversion.
- `ErrorKind` and `kindFromCode` are reused from `StdlibErrors.lean`; only
  the kind is retained, dropping X `Error` message/code fields and runtime
  `Result` representation.
- Integer arithmetic uses unbounded `Nat`/`Int`; 64-bit signed overflow and
  the X runtime's string indexing/scalar comparison `strings.compare` are not
  modelled (comparison is modelled as lexicographic code-point order).
