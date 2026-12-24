# Proof Ledger: StdlibCompatGoMoreE

**File:** `formal/XDesign/StdlibCompatGoMoreE.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreE` (subnamespaces `GoRuntimeMore`,
`GoWinNetMore`, `GoConstantMoreE`, `GoTokenMoreE`, `GoSymMoreE`,
`GoFmtxMoreE`, `GoLogMoreE`, `GoBytesXMoreE`, `GoRandMoreE`,
`GoWinFfiMoreE`, `GoSysWinMoreE`, `GoSysWin2MoreE`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreE.lean
```
**Check result:** exit 0, no errors and no warnings. **47** `theorem`
declarations (`grep -c '^theorem '` and `grep -c theorem` both report 47);
no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` or
`split_ifs` in the Lean file (conditional proofs use `by_cases` with
`ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`; concrete checks use
`decide`).  `#print axioms` on representative theorems reports only subsets
of `[propext, Classical.choice, Quot.sound]` (details below; the temporary
checker was placed under `C:/Users/ixion/workspace/tmp/` and removed).

Only the two deliverables named above were created.  `formal/XDesign.lean`,
existing `formal/` proofs and ledgers, and `stdlib/` sources were not modified;
no commit or push was made.

## Existing coverage checked (not duplicated)

The prior Go compatibility and system models were inspected so only uncovered
pure subsets were added:

- `StdlibCompatGo2.lean` — `GoToken` already proves token literal/operator/
  keyword predicates, precedence, `fixOffset`, line-table validation, `addLine`,
  `addFileBase`, full 89-entry token-name table (including source slots 51
  `{{` and 56 `}}`), `tokenLookupL`, `isKeywordNameL` and `isExportedL`;
  `GoSym` already covers byte readers, `cstring`, `name_without_inst`,
  substring/index/lastIndex, symbol name decomposition, `sym_of`, table
  pc-to-func/lookup-func/sym-by-addr/lookup-sym, read-varint and magic version;
  `GoFmtx` covers format-string construction, padding block, `to_integer`,
  sprint/sprintln, scan read/rune/unread/skip-space/scan-token and
  `scannerScanModel`; `GoLog` covers quote/format message/sprint/sprintln/
  ensure-newline/flag bits; `GoRand` covers normal-cache step, seed,
  width masks, `intnModel`, zipf validity, iota and perm length; `GoBytesX`
  in `StdlibCompatPure` covers buffer capacity/ensure/len/cap/available/grow/
  reset/read/read-at/bytes/peek/truncate/write/read-byte/unread-rune/delimiter
  and the full `GoBytesReader` state machine (len/read/read-at/read-byte/
  read-rune/reset/seek/unread/write-to).
- `StdlibCompatPure.lean` — `GoConstant` covers constructors `make_bool`/
  `make_string`/`make_int64`/`make_uint64`, `pow10L`, `ratStringL`,
  `kindStringL`, `exactStringL`, `valueStringL`, `to_int`/`to_float`/
  `to_complex`, `sign`, `compare`, `unaryOp`, string/bool binary ops, `num`/
  `denom`/`imag`, bool/string/string-len/int64/uint64 conversions, `unquote`;
  `GoBytesX` also covers the buffer/reader core above.
- `StdlibCompatGoMoreC.lean` — `gotoken_position_string`, big-endian u32
  append/read, `fileset_add_file`, content line offsets; `gosym_new_line_table`
  header gating, `func_entry_pc` bounds, `find_func_index` guards,
  `table_pc_to_line` fallback, error message helpers, `close`; `gofmtx_sprintf`
  scanner/parser, spec parsing, Formatter precision/width, `sscanf_pred`;
  `goconstant` integer literal parsing, rune/string dispatch, `parse_decimal`
  reduction, `make_from_bytes`/`bytes`; `gowinffi_utf16_units`, `gowinffi_arg`,
  `read_cstr_fixed`, syscall argument truncation; `gosyswin` struct layouts
  (StartupInfo/FindData/ProcessEntry32/ByHandle/ProcessTimes/ProcessInformation),
  environment block layout and Version/Wait/FindFirst/FindNext result guards;
  `gosyswin2` empty-account lookup guards, NetAPI pointer guards and
  `growCapacityM` capacity laws (limits 65536/1048576/67108864).
- `StdlibCompatGoMoreD.lean` — `GoSort`, `GoLog` logger accessors/header/
  format-line/fatal-panic, `GoBytesX` construction/write-string/write-rune/
  read-rune/read-string/buffer-string/write-to/special-case wrappers,
  `GoStrConv`, and `GoRand` source/seed state, draw bit decomposition,
  Int31n mask branch, Zipf h/hinv duality/constructor, byte extraction.
- `StdlibExtMop.lean` — `goruntime` parse hex/dec/raw-address/ pb varint/
  intern/find-location; `gowinnet` u16be/take-until-zero/unix-name/
  parse-sockaddr/state add-sub; `gowinffi` error-kind mapping, trim error text,
  read-bytes; `gosyswin` env-block size; `gosyswin2` DNS compare helper.
- `StdlibPlatformNetSync.lean` — `goruntime` parse hex/decimal/raw address,
  normalize file, parse pc/symbolized, intern, find function/location, pb
  varint, pb value-type, add-last; `gowinnet` state/ensure/cleanup/socket
  ipv6/errors/wsa kind/wide units/u16be/WSaI connectex GUID/inet4/inet6/unix
  raw encoders/parse sockaddr/raw conn callback loop; `gosyswin` read-console
  guard, get-file-type, startup cb default, env block, argv error 87, exec,
  set-nonblock; `gosyswin2` SID fallback length, native alloc, pick length,
  copy SID, copy value dest length, DNS compare; `gowinffi` read u16/u32/u64/
  i32, error kinds, trim error, check-bool/value, call-raw arity guard,
  call-address, connect-ex GUID, kernel32-only alias predicate, read-utf16
  guard, wide-z-length.
- `StdlibSysDebugMore.lean` and its ledger — inspected; neither models these
  Go/system modules.

## Source under proof

All sources are X modules under `stdlib/ext/compat-go/` and
`stdlib/ext/system/` (plus `format.padded_integer` in
`stdlib/core/text/format.x`):

- `stdlib/ext/system/goruntime.x` (773 lines) — profile state helpers
  `goruntime_state_begin`/`add_sample`/`finish` (`:125-160`), `frames_next`
  cursor (`:400-407`), `func_file_line` fallback (`:409-418`),
  `cpu_profile_record` weight clamps (`:448-470`), protobuf helpers
  `pb_varint` (`:489-499`), `pb_uint` (`:501-504`), `pb_bytes` (`:506-510`),
  `pb_packed` (`:512-520`), and stop duration/period selection
  (`goruntime_cpu_profile_stop :680-750`).
- `stdlib/ext/system/gowinnet.x` (1397 lines) — service port byte swap
  `gowinnet_get_serv_by_name` (`:1157-1196`, swap at `:1178-1179`) and
  protocol/service failure code 11004 fallback (`:1151`, `:1189`);
  `gowinnet_read_string_list` 64-entry cap (`:1111-1122`);
  `gowinnet_parse_ip_addr_list` 128-node guard and self-loop break
  (`:1197-1212`).
- `stdlib/ext/compat-go/goconstant.x` (686 lines) — `goconstant_make_imag`
  (`:195-202`), `goconstant_exact_string` (`:223-241`), `goconstant_shift`
  (`:467-479`), `goconstant_float64_val` (`:566-578`) and
  `goconstant_float32_val` (`:580-582`).
- `stdlib/ext/compat-go/gotoken.x` (705 lines) — `gotoken_search_ints`
  (`:266-278`) and `gotoken_search_line_infos` (`:280-292`);
  `gotoken_file_merge_line` (`:391-404`); `gotoken_fileset_file`
  (`:527-541`).
- `stdlib/ext/compat-go/gosym.x` (684 lines) — `gosym_func_obj` (`:633-647`),
  `gosym_func_locals` (`:649-652`), `gosym_func_params` (`:654-657`),
  `gosym_func_sym` (`:659-673`) and `gosym_sym_func` (`:675-684`).
- `stdlib/ext/compat-go/gofmtx.x` (661 lines) — `gofmtx_append_text`
  (`:344-351`), `gofmtx_convert_token` (`:473-499`), `gofmtx_sscan`
  (`:501-516`) and `gofmtx_sscanln` delegation (`:518-520`).
- `stdlib/ext/compat-go/golog.x` (388 lines) — `golog_padded` (`:171-173`),
  delegating to `format.padded_integer` (`stdlib/core/text/format.x:54-56`,
  `format_integer` `:6-35`, `strings_pad_left` in `stdlib/core/text/strings.x:169-195`).
- `stdlib/ext/compat-go/gobytesx.x` (374 lines) — `gobytesx_reader_len`
  (`:244-248`) and `gobytesx_reader_size` (`:250-252`).
- `stdlib/ext/compat-go/gorand.x` (334 lines) — `gorand_rand_exp_float64`
  (`:180-186`) and `gorand_rand_int31n` rejection remainder/bound
  (`:123-140`, specifically `:133-136`).
- `stdlib/ext/system/gowinffi.x` (1133 lines) — `gowinffi_load_library_raw`
  (`:373-381`), `gowinffi_library_in_state` named-DLL cache/alias branches
  (`:383-476`), `gowinffi_api` failure default 127 (`:506-519`),
  `gowinffi_last_error` classification (`:778-782`), `gowinffi_call_raw`
  arity buckets (`:686-729`), `gowinffi_lazy_proc_addr` (`:900-923`).
- `stdlib/ext/system/gosyswin.x` (1101 lines) — error-default fallback sites
  (e.g. `close_handle :293-305`, `set_file_time :352-391`,
  `set_file_attributes :393-409`, `duplicate_handle :433-452`,
  `get_long_path_name :454-478`, `get_short_path_name :480-504`,
  `find_first_file :520-541`, `find_next_file :543-561`,
  `write_console :240-260`, `command_line_to_argv :84-119`, default 6/1/2/18/87),
  `gosyswin_set_file_time` option-pointer selection (`:352-391`),
  `gosyswin_duplicate_handle` inherit-flag mapping (`:433-452`),
  `gosyswin_device_io_control` output guard (`:1058-1088`),
  `gosyswin_get_process_times` four-FILETIME layout (`:740-762`).
- `stdlib/ext/system/gosyswin2.x` (1166 lines) — `gosyswin2_translate_name`
  retry policy (`:429-467`, attempts `< 4`, codes 122/234, limit 65536,
  default 1337), `gosyswin2_get_user_name_ex` (`:473-511`, same policy),
  `gosyswin2_translate_account_name` ignores `init_size` (`:469-471`),
  `gosyswin2_token_information_native` returned-size clamp (`:595-634`),
  `gosyswin2_token_get_token_user` / `token_get_token_primary_group`
  class ids and offsets (`:636-667`), `convert_string_sid_to_sid` /
  `convert_sid_to_string_sid` error default 1337 (`:211-268`),
  `gosyswin2_get_user_profile_directory` retry policy (`:669-704`, attempts
  `< 5`, code 122, limit 65536, default 6).

## Model conventions and assumptions

- **Shared:** strings/bytes are `List Nat` of code points/bytes; `strC`
  converts Lean string literals to code-point lists.  All models are pure
  functional over Lean core (`Init`).  Mutating X helpers are represented as
  state-in/state-out or value-returning functions; FFI calls, native memory
  and handles are abstracted.  Concrete examples use `by decide`; no
  `native_decide` is used.
- **`goruntime.x` (`GoRuntimeMore`):** `GProfile` mirrors the eight
  `GoruntimeProfileState` fields; `gStateBegin`/`gStateAddSample`/
  `gStateFinish` are field updates matching `goruntime_state_*`.  `gCpuWeight`
  and `gWallWeight` use the source clamps (`<0 -> 0`; `<=0 -> 1`).  Frame
  stepping is modelled with `pcs : List Int` and an `Int` cursor returning
  `Option (pc, cursor+1)` (`none` when `cursor < 0` or `cursor >= length`);
  `frame_from_pc` symbolization is abstracted.  `gFuncFileLine` selects
  `(infoFile, infoLine)` iff `pc != 0` and `infoFile` is nonempty, else the
  fallback fields.  Protobuf framing uses `pbVarintAux` (fuel-bounded wire
  varint), `pbUintE`, `pbBytesE`, `pbConcatVarints` and `pbPackedE` matching
  tags `field*8`, `field*8+2`, length prefix and payload concatenation.
  `gDurationNs`/`gPeriodNs` model the stop-fallback and period clamp.
- **`gowinnet.x` (`GoWinNetMore`):** `servPortSwap` is
  `(raw % 256) * 256 + (raw / 256) % 256`; proved for 16-bit inputs.
  `gwnResolveCode` maps zero WSA error to 11004.  `readStrListE` stops at a
  zero entry or after `fuel` entries (fuel 64); `parseIpListE` stops at a null
  start, self-loop or `fuel` (128).  `next` is an abstract Nat-to-Nat map.
- **`goconstant.x` (`GoConstantMoreE`):** `GConstE` records kind, rational/
  complex fields, text and bool.  `makeImagE` starts from `unknownConstE`,
  sets kind 5 and copies `value.num`/`value.den` into `im_num`/`im_den`
  only; `re` stays `0/1` and text is `"(0 + <rat>i)"` using local
  `intDigitsE`/`ratStrE`.  `gShiftE` abstracts `bigint.shift_left/right` as
  parameters and models the kind/operator dispatch; examples pin simple
  power-of-two arithmetic.  `float64ValE` abstracts `bigint.float64` as
  `toF : Int → Int`, models int/float/error branches and exact messages;
  `float32ValE` delegates to it.
- **`gotoken.x` (`GoTokenMoreE`):** offsets/line numbers are `Nat`; line search
  is a fuel-bounded binary search (`searchAux`) over `l.getD i 0` with
  `SortedL` hypothesis; `searchIntsE l x = count≤x - 1` as `Int`.
  `TokLineInfo` carries offset/filename/line/column; `searchLineInfosE`
  searches the mapped offset list.  `listDropAt` removes a 0-based element;
  `mergeLineE` requires `1 ≤ line < length` and **faithfully models the
  source's 0-based index choice** (`index = line`, not `line - 1`).
  `FsFileE` carries name/base/size; `fileContains` uses the source's inclusive
  `base ≤ p ≤ base + size`; `filesetFileE` returns `none` for `p = 0` and
  searches left to right.
- **`gosym.x` (`GoSymMoreE`):** `funcLocalsE`/`funcParamsE` return `[]`
  (source stubs).  Function objects are represented as lists of
  `(entry, name)` pairs; `funcObjE` matches both entry and name; symbol
  lookups are first-match scans (`funcSymE` uses an abstract by-address map
  and falls back to name-only search; `symFuncE` matches entry or name).
- **`gofmtx.x` (`GoFmtxMoreE`):** `FmtTarget` has int/float/bool/other;
  `ConvVal` tags parsed values.  Parsers and `gostrconv.quote` are abstract
  parameters; exact `"fmt: expected ..."` error prefixes are modelled.
  `sscanLoop` mirrors the token/target loop; `sscanE` models token-count EOF
  precedence before any conversion; `ConvAllOk` captures pointwise
  conversion success.  `appendTextE dst text = dst ++ text`.
- **`golog.x` (`GoLogMoreE`):** `intDigitsL` mirrors `format.integer` decimal
  text (negative sign before digits); `gologPaddedE` replicates `'0'` (48)
  `width - length` times in front of the entire text, preserving the source
  `strings_pad_left` behavior where a negative sign is preceded by zeros.
- **`gobytesx.x` (`GoBytesXMoreE`):** `readerSizeE size = size`;
  `readerLenE size index = size - index` with `Nat` saturating subtraction
  (matching the source's negative-remaining clamp to 0 for nonnegative
  reader index).
- **`gorand.x` (`GoRandMoreE`):** `expFloat64E` models the source zero branch
  and `-log(1-u)` with abstract `logFn : Int → Int`.
  `gorandRejectBound` models `remainder = (2147483647 % n + 1) % n`,
  `bound = 2147483647 - remainder`.
- **`gowinffi.x` (`GoWinFfiMoreE`):** `lowerAsciiL` lowercases ASCII only
  (the source uses `strings.to_lower`); `libFieldLower`/`libFieldE` map the
  20 `dll`/no-`dll` spellings of the ten cached Windows DLLs to field numbers
  0..9 and everything else to `none`.  `LibStateE` is a field-indexed getter
  with functional `cacheSetE`; `libCacheE` models the cache hit/miss/load and
  unknown-DLL delegation, returning `(handle, loadedNow, newState)`.
  `apiErrorCodeE` models zero default 127; `lastErrorE` zero/nonzero
  classification.  `lazyProcAddrE` models cached resolved addresses, optional
  handle load, lookup success caching and lookup failure (127).
  `callRawBucketE` models the 9/10/12/15/18 arity bucket selection and
  >18 error 87.
- **`gosyswin.x` (`GoSysWinMoreE`):** `winCodeOrE code dflt` replaces zero
  `errno` with a call-site default.  `setFilePtrE` allocates a pointer only
  for `some`; `setFileTimeResultE` classifies success and default 6.
  `dupInheritE` maps bool to 1/0; `dupResultE` classifies success/error 6.
  `dioDataE`/`dioResultE` model the positive `r1` and positive returned-count
  output guard.  `processTimesFieldsE` records the four 8-byte offsets
  `(0,8),(8,8),(16,8),(24,8)` in a 32-byte buffer.
- **`gosyswin2.x` (`GoSysWin2MoreE`):** `nameRetryE` and `profileRetryE`
  model attempt counters (attempt-before-failure + 1 `< 4`/`5`) and retry
  error codes; `tokenInfoSizeE` models the returned-size clamp; `sidConvertResultE`
  uses default 1337; `translateAccountNameE` drops `init_size`;
  `tokenUserE`/`tokenPrimaryGroupE` model pointer-at-0 and u32-at-8 reads and
  class ids 1/5.

## Theorem list (47)

**`goruntime.x` (`GoRuntimeMore`) (7):**
`goruntime_state_contract` (begin/add-sample/finish field lifecycle),
`goruntime_record_weight_clamps`, `goruntime_frames_next_laws` (none iff,
step, examples), `goruntime_func_file_line_contract`,
`goruntime_pb_uint_bytes_layout`, `goruntime_pb_packed_layout`,
`goruntime_profile_duration_period_positive`.

**`gowinnet.x` (`GoWinNetMore`) (4):**
`gowinnet_serv_port_swap_bounds_examples`,
`gowinnet_serv_port_swap_involutive`, `gowinnet_resolve_error_code_laws`,
`gowinnet_list_guards`.

**`goconstant.x` (`GoConstantMoreE`) (3):**
`goconstant_make_imag_contract`, `goconstant_shift_contract`,
`goconstant_float64_val_contract`.

**`gotoken.x` (`GoTokenMoreE`) (5):**
`gotoken_search_ints_spec`, `gotoken_search_line_infos_spec`,
`gotoken_search_ints_examples`, `gotoken_merge_line_contract`,
`gotoken_fileset_file_contract`.

**`gosym.x` (`GoSymMoreE`) (3):**
`gosym_func_locals_params_empty`, `gosym_func_obj_contract`,
`gosym_sym_lookup_contract`.

**`gofmtx.x` (`GoFmtxMoreE`) (5):**
`gofmtx_convert_token_dispatch`, `gofmtx_sscan_eof_error`,
`gofmtx_sscan_all_ok`, `gofmtx_sscan_head_error`,
`gofmtx_append_text_laws`.

**`golog.x` (`GoLogMoreE`) (1):** `golog_padded_contract`.

**`gobytesx.x` (`GoBytesXMoreE`) (1):** `gobytesx_reader_size_laws`.

**`gorand.x` (`GoRandMoreE`) (2):**
`gorand_exp_float64_contract`, `gorand_reject_bound_laws`.

**`gowinffi.x` (`GoWinFfiMoreE`) (5):**
`gowinffi_error_defaults`, `gowinffi_library_alias_classification`,
`gowinffi_library_cache_laws`, `gowinffi_lazy_proc_contract`,
`gowinffi_call_raw_arity_buckets`.

**`gosyswin.x` (`GoSysWinMoreE`) (5):**
`gosyswin_error_fallback_contract`, `gosyswin_set_file_time_laws`,
`gosyswin_duplicate_handle_laws`, `gosyswin_device_io_control_laws`,
`gosyswin_process_times_layout_laws`.

**`gosyswin2.x` (`GoSysWin2MoreE`) (6):**
`gosyswin2_name_retry_laws`, `gosyswin2_profile_retry_laws`,
`gosyswin2_token_info_size_laws`, `gosyswin2_convert_sid_error_laws`,
`gosyswin2_translate_account_name_ignores_init_size`,
`gosyswin2_token_user_layout_laws`.

## Key laws

- **Profile state and weights (`GoRuntimeMore`):** `goruntime_state_contract`
  gives the exact field updates of begin (active, start/last times, empty
  weight lists), add-sample (append CPU/wall weights, update last times while
  preserving active/start) and finish (inactive, clear weights, preserve
  timing fields).  `goruntime_record_weight_clamps` proves CPU weight ≥ 0,
  wall weight ≥ 1 and the concrete boundary examples (150, 0, 1).
  `goruntime_frames_next_laws` proves `none` iff cursor negative or at/after
  length, the exact in-range `(pc, cursor+1)` step, and examples.
  `goruntime_pb_uint_bytes_layout`/`goruntime_pb_packed_layout` prove the
  protobuf tag/length/payload framing and concrete wire examples
  (`[8,0]`, `[24,172,2]`, `[10,2,5,6]`).
  `goruntime_profile_duration_period_positive` proves duration fallback
  positivity (given positive sample count) and period positivity for every
  elapsed/count, plus fallback examples.
- **Network helpers (`GoWinNetMore`):** port byte swap stays < 65536 on
  16-bit input and is an involution (`raw < 65536 -> swap(swap raw) = raw`),
  with 80↔20480, 4660↔13330, 0, 65535 examples; resolution code 0 becomes
  11004 and nonzeros preserved; string-list length ≤ 64, stops at null;
  IP-list length ≤ 128, self-loop returns singleton, null start returns empty.
- **Constants (`GoConstantMoreE`):** imaginary constructor copies only
  `num`/`den` into `im` fields, keeps `re` zero/one, sets kind 5 and builds
  `"(0 + <rat>i)"`; shift dispatch rejects non-int kinds, dispatches `<<`/`>>`
  and rejects other operators; float64 conversion proves int/float/error
  branches, exact "constant division by zero" / "value cannot be represented
  as a float64" messages and float32 delegation.
- **Line tables and FileSet (`GoTokenMoreE`):** `gotoken_search_ints_spec`
  proves on sorted lists that the binary search count `c` has all indices
  `< c` ≤ x and all indices `≥ c` > x, `c ≤ length`, result `c-1`, last-hit
  `getD (c-1) ≤ x` and next-greater `x < getD c`; line-info search reduces
  to offset search; examples include empty, duplicates and boundaries.
  `gotoken_merge_line_contract` proves invalid lines return `none`, valid
  `1 ≤ line < length` removes 0-based index `line` (source behavior), length
  decreases by one, prefix survives, later entries shift left, and records
  the concrete `[0,10,20]` results.  `gotoken_fileset_file_contract` proves
  sound membership and inclusive bounds, recursion `none` iff `p=0` or no
  file contains `p`, and boundary examples (p=15 matches, 16/9 miss).
- **Symbol lookups (`GoSymMoreE`):** locals/params always empty; function
  object search returns a member object containing a matching `(entry,name)`
  pair and `none` iff no object contains one; combined lookup contract proves
  by-address hit precedence, fallback name-only symbol search soundness/none
  iff, first match entry-or-name function search soundness/none iff and
  examples.
- **Formatting/scans (`GoFmtxMoreE`):** convert-token dispatch proves each
  target branch and exact quoted error text; sscanf proves token-shortage EOF
  error, all-conversions-success implies an ok result with length equal to
  target count, and head conversion error propagation; append-text proves
  length, take/drop identity, membership and examples.
- **Padding, reader, random (`GoLogMoreE`/`GoBytesXMoreE`/`GoRandMoreE`):**
  padded length = `max width text length`, short width preserves text, long
  width prepends zero replicate, membership and signed examples (including
  `-7` width 4 → `00-7`); reader size equals data length, remaining length
  ≤ size, zero iff index≥size, examples; exponential draw zero branch and
  negative-log branch; rejection bound `bound + 1` equals
  `n * (2147483648 / n)`, is divisible by `n`, is ≤ 2147483648, `bound`
  < 2147483648 and ≥ n for `1 ≤ n ≤ 2147483648`.
- **Win32 FFI (`GoWinFfiMoreE`):** API status zero iff code zero, zero last
  error defaults to 127, nonzero preserved; last-error ok iff zero; ten DLL
  aliases classify to fields 0..9; cache hit returns cached handle without
  loading, miss loads canonical `.dll` and stores, unknown name loads original
  without state change; lazy proc cached hit, nonzero-handle lookup and
  handle-zero load paths set handle/address/resolved or return error 127;
  raw-call arity buckets 9/10/12/15/18 and >18 error 87 with boundary examples.
- **Windows syscalls (`GoSysWinMoreE`):** `winCodeOrE` fallback laws and site
  defaults 6/1/2/18/87; SetFileTime pointer zero iff option none, any some
  allocates nonzero, result success/fallback 6/errno; DuplicateHandle bool
  mapping to 1/0, ≤1 iff true, result classification; DeviceIoControl output
  empty on failure/zero count and read data otherwise, classification;
  process-times offsets fit a 32-byte buffer.
- **Windows SID/account (`GoSysWin2MoreE`):** name retry true for
  attempt<3 and errno 122/234, false at attempt 3 or other errors, iff
  relation at attempt 0; profile retry true for attempt<4 and errno 122,
  false at ≥4 or 234, iff relation; token info size clamp ≤ capacity, returned
  in range, clamp otherwise; SID conversion success and default 1337;
  TranslateAccountName independence from init_size; TokenUser class 1 /
  primary group class 5 with SID pointer offset 0 and attributes offset 8.

## Axiom audit

`#print axioms` was run via a temporary copy under
`C:/Users/ixion/workspace/tmp/` for:

- `GoRuntimeMore.goruntime_pb_packed_layout` — `[propext, Classical.choice, Quot.sound]`
- `GoTokenMoreE.gotoken_search_ints_spec` — `[propext, Classical.choice, Quot.sound]`
- `GoFmtxMoreE.gofmtx_sscan_all_ok` — `[propext, Classical.choice, Quot.sound]`
- `GoWinFfiMoreE.gowinffi_library_cache_laws` — `[propext, Classical.choice, Quot.sound]`
- `GoSysWin2MoreE.gosyswin2_name_retry_laws` — `[propext, Classical.choice, Quot.sound]`

All results are subsets of `[propext, Classical.choice, Quot.sound]`; no
`sorryAx`, `Lean.ofReduceBool`/`native_decide`, or custom axioms occur.

## Gaps / simplifications (honest)

- **`goruntime.x`:** native symbolization, stack capture, profile recording
  and gzip compression are abstract; only profile state/weight clamps,
  frame-cursor stepping, file/line fallback, pprof protobuf framing and
  duration/period arithmetic are modelled.  `pbVarintAux` is fuel-bounded and
  only framing/layout are proved here (varint bounds were covered in
  `StdlibExtMop`); negative varint runtime failure is not modelled.  The
  actual `goruntime_encode_pprof` loop (interning, deduplication, location/
  function emission and gzip) is not verified; profile `start/stop` error
  state is abstracted.
- **`gowinnet.x`:** Winsock FFI, memory reads and socket lifetimes are
  abstract; port swap only verified for `< 65536` inputs; `readStrListE`
  abstracts the max-64 pointer walk and cannot model arbitrary pointer
  contents; `parseIpListE` takes an abstract `next` function and ignores
  memory fields/labels; `get_proto_by_name`/`get_serv_by_name` structure
  filling, adapter enumeration and all socket wrappers remain unmodelled.
  WSA error kind mapping beyond the 11004 fallback is in
  `StdlibPlatformNetSync`.
- **`goconstant.x`:** arbitrary-precision `BigInt` arithmetic, float
  formatting/rounding and parse paths are abstract; shift uses abstract
  `shl`/`shr` callbacks (negative shift counts, exact arithmetic right-shift
  rounding and big-integer growth are not modelled); float64 conversion uses
  abstract `toF : Int -> Int` and integer division, so IEEE rounding/range and
  overflow behavior are not verified; `make_imag` text uses local decimal
  formatting and does not model `bigint.to_string` internals.
- **`gotoken.x`:** `searchAux` is fuel-bounded and assumes sorted offsets for
  the specification; negative indices/panics and full FileSet serialization/
  deserialization, `file_unpack`/position adjustment via line infos, line-info
  search behavior beyond offset reduction, and `AddLineColumnInfo`/FileSet
  add-existing ordering remain unmodelled.  `mergeLineE` models the source's
  index-`line` removal (an off-by-one relative to Go's `MergeLine` which
  removes 0-based `line-1`); runtime panics are represented by `none`.
  `filesetFileE` uses simplified `FsFileE` records, ignores infos and copies
  of files; possible overlap between adjacent inclusive intervals is inherited
  from the source's `<=` end check.
- **`gosym.x`:** only locals/params stubs, function-object search and
  `FuncForSym`/`SymForFunc` scans are modelled; pclntab parsing, pcvalue
  varint delta decode, line-table lookup/function tables, `new_table`,
  line-to-pc scans, `func_line_table`/`func_obj` interplay and error payloads
  are not verified.  Lookup tables are simplified lists of `(entry, name)`
  pairs; by-address lookup is an abstract function; duplicate/malformed
  entries follow first-match scan behavior.
- **`gofmtx.x`:** token parsers (`parse.integer`/`parse.float`/
  `parse.bool`), `gostrconv.quote`, and scanner tokenization are abstract
  parameters; `sscanf` format parsing, `convert_token` numeric details, full
  `format_verb` verb formatting (padding block is in `Go2`), float/NaN/hex
  details and actual scanner state mutation are not re-verified.  The
  `sscan` model checks token count before conversions, preserving source EOF
  precedence; `ConvAllOk` only captures existence of ok conversions, not
  output values.
- **`golog.x`:** only signed padding text is modelled; actual `format.integer`
  bases/range failures, wall-clock time, writer output and arbitrary `any`
  formatting are abstract; `golog_padded` is a thin wrapper over
  `format.padded_integer` and its pad-before-sign quirk is reported rather
  than fixed.
- **`gobytesx.x`:** only reader size/remaining-length relation is added;
  UTF-8/rune decoding, actual reader seek edge cases (panic/failure), buffer
  mutation aliasing and scanner/special-case tables are abstract or covered
  by prior models; `readerLenE` assumes a nonnegative `Nat` index.
- **`gorand.x`:** PRNG state/algorithm, float math, Zipf rejection loop and
  exponential value distribution are abstract (exponential uses abstract
  `logFn : Int -> Int`); rejection bound arithmetic assumes
  `1 ≤ n ≤ 2147483648` and does not prove loop termination/probability or
  the actual non-power-of-two mask/remainder acceptance distribution.
- **`gowinffi.x`:** actual LoadLibrary/lookup/syscall/asm/callback behavior is
  abstract; library normalization is ASCII-only, cache state is a simplified
  field getter (no concurrency/handle lifetimes), lazy proc errors use the
  fixed code 127 and do not model `_runtime_win_get_last_error` changing
  during load/lookup; arity bucket selection covers dispatch choice only, not
  argument marshalling; `gowinffi_arg`/syscall bodies and function pointer
  signatures remain unverified.
- **`gosyswin.x`:** FFI calls, handle validity and memory writes are abstract;
  error fallbacks model the default-code mapping only, not actual Win32
  formatting; option pointer selection models allocation tokens (not memory
  content); DeviceIoControl input/output buffer allocation and returned-size
  clamp beyond the output guard are not modelled; process-times layout is a
  field-offset check, not endian/FILETIME decoding.  Many other wrappers
  (console, find, process, IOCP, device control) remain unmodelled beyond
  shared fallback laws.
- **`gosyswin2.x`:** Advapi32/NetAPI/Secur32/Userenv/CryptoAPI FFI, SID binary
  layout, registry/certificate/token data structures and native memory are
  abstract; retry policies model attempt limits/error-code acceptance and
  not buffer allocation/free or actual call sequences; token size clamp is a
  pure size arithmetic law; token-user layout uses abstract reads; error
  defaults cover the named sites only.  `translateAccountNameE` records the
  source's ignored `init_size` parameter rather than fixing it.
- **General:** runtime panics/failures, mutable aliasing, GC, concurrency,
  OS/FFI side effects and consistency between X source and the C/Go-runtime
  implementations are not modelled; all proofs are pure-functional contracts
  over Lean `Init`.
