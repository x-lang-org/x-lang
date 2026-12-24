# Proof Ledger: StdlibCompatGoMoreC

**File:** `formal/XDesign/StdlibCompatGoMoreC.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreC` (subnamespaces `GoRand2More`,
`GoTmplMore`, `GoExpvarMore`, `GoTokenMore`, `GoSymMore`, `GoFmtxMore`,
`GoConstantMore`, `GoWinFfiMore`, `GoSysWinMore`, `GoSysWin2More`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreC.lean
```
**Check result:** exit 0, no errors and no warnings.  **49** `theorem`
declarations (`grep -c '^theorem '` = 49); no `sorry`, `admit`, custom
`axiom`, or `native_decide`; no `List.set` or `split_ifs` (case splits use
`by_cases` with `ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`).
Only the two deliverables named in the task were created;
`formal/XDesign.lean`, existing proofs/ledgers, and `stdlib/` sources were
not modified, and no commit or push was made.

## Source under proof

All sources are X modules under `stdlib/ext/compat-go/` and
`stdlib/ext/system/`.  Earlier coverage in `StdlibCompatGo2`
(`ProofLedgerCompatGo2.md` §§5, 8, 18, 25, 26, 27),
`StdlibCompatGoMore` (`ProofLedgerCompatGoMore.md`),
`StdlibCompatPure` (`ProofLedgerCompatPure.md`, `GoConstant`),
`StdlibPlatformNetSync` (`ProofLedgerPlatformNetSync.md` §§28–30), and
`StdlibExtMop` (`ProofLedgerExtMop.md` §§39–41) was inspected; those files
already define and prove the shared helper contracts listed below, so this
ledger targets only remaining deterministic pure logic, formatting, layout
and guard laws and does not repeat existing theorem names or whole modules.

- `gorand2.x` (825 lines) — `gorand2_rand_int32` (`:588-590`),
  `gorand2_rand_uint32` (`:525-527`), `gorand2_mul_hi_u64` (`:530-533`)
  and the multiply-high step of `gorand2_rand_uint64n` (`:535-557`),
  the `gorand2_new_zipf` guard `s <= 1 or v < 1 or imax < 0` (`:689-713`),
  and `gorand2_rand_perm` index initialization (`:646-665`).  Go2 already
  models `gorand2_ushr` as `ushrNat`, 64-bit append/read helpers, PCG
  encoding/decoding, ChaCha refill counters, mask constants and the cached
  normal transition; those are not re-proved here.
- `gotmpl.x` (1294 lines) — `gotmpl_format` (`:944-973`: non-string first
  arg, `%s`/`%v`/`%d` consumption, `%%`, unknown `%x`, trailing `%`, missing
  args), node kind constants (`:16-28`, extended `*_TYPE` constants
  `:1030-1050`) and `gotmpl_node_type_of` mapping (`:1261-1290`), and
  `gotmpl_merge_defined` (`:1058-1068`).  GoTmpl in Go2 already covers value
  truth/strings/fields, escapes, word helpers, unquoting, command/arg
  splitting and integer parsing; those are not repeated.
- `goexpvar.x` (579 lines) — `goexpvar_var_string` branch dispatch
  (`:431-463`), `goexpvar_map_string` entry iteration/separators/null for
  missing boxes (`:393-417`), `goexpvar_map_delete` key-list removal
  (`:356-366`), and `goexpvar_handler` response fields (`:569-579`).  Go2
  already models JSON quoting, variable-name validation, map set/add and
  store id allocation; no overlap.
- `gotoken.x` (705 lines) — `gotoken_position_string` (`:247-262`),
  `gotoken_append_u32_be` (`:585-590`) and `gotoken_read_u32_be`
  (`:592-594`), `gotoken_fileset_add_file` (`:472-487`), and the newline
  offset scan in `gotoken_file_set_lines_for_content` (`:424-439`).  Go2
  already covers token names/predicates/precedence, `fixOffset`, line
  validation/`addLine`, and numeric `addFileBase`; this model adds the
  FileSet/File construction fields and negative-size guard rather than
  re-proving only the arithmetic.
- `gosym.x` (684 lines) — `gosym_new_line_table` header gating/version and
  endian selection (`:109-170`), `gosym_func_entry_pc` index bounds
  (`:187-195`), `gosym_find_func_index` early rejection guards (`:211-223`),
  `gosym_table_pc_to_line` line-table/function fallback (`:541-554`), the
  error-message helpers (`:481-491`), and `gosym_close` field clearing
  (`:473-479`).  Go2 already models byte readers, name rewriting,
  substring/index helpers, symbol-name decomposition, table lookups,
  varints and magic precedence (`gosymMagicVersion_examples`); this file's
  version theorem focuses on header validity and the `little` flag, and only
  exercises LE/BE version-12 examples (other magic values remain in
  `detectVersionM` and are covered for precedence by Go2).
- `gofmtx.x` (661 lines) — `gofmtx_sprintf` format scanner/parser
  (`:215-277`: flags `- 0 + space #`, width, `.precision`, `%%`, verb,
  missing-argument `%!<verb>(MISSING)`, trailing `%`, flags-only end),
  `gofmtx_formatter_format` precision/width padding (`:90-104`), and
  `gofmtx_sscanf_pred` character classes (`:522-534`).  Go2's GoFmtx model
  already covers format-string head/last, padding (`fmtPadText`), sprint/
  sprintln and scan-state read/skip/ token helpers; those are not repeated.
- `goconstant.x` (686 lines) — `goconstant_make_from_literal` integer
  cleaning/sign/base handling and literal-kind dispatch (`:584-658`), rune
  decoding via `goconstant_unquote` (`:659-682`) as internal helper,
  `goconstant_parse_decimal` (`:116-185`) with `goconstant_reduce`
  (`:96-107`) and power-of-ten scaling, `goconstant_make_from_bytes`
  (`:208-221`), and `goconstant_bytes`'s unsupported error (`:684-686`).
  `GoConstant` in `StdlibCompatPure.lean` already covers constructors,
  string formatting, conversions, compare, simple binary/unary operations,
  numeric guards and `unquoteL`; no existing theorem is duplicated.
- `gowinffi.x` (1133 lines) — `gowinffi_utf16_units` (`:72-74`),
  `gowinffi_arg` (`:522-525`), `gowinffi_read_cstr_fixed` NUL scan
  (`:222-231`), and Syscall argument-list construction from the
  `gowinffi_syscall*` family (`:794-885`, capped at 18 args).  Existing
  PlatformNetSync models little-endian readers, error-kind mapping, trailing
  trim, bool/bool-value checks, raw-call arity guard, null-address call,
  ConnectEx GUID bytes, kernel32 alias, UTF-16 empty guard and wide-Z length;
  no overlap.
- `gosyswin.x` (1101 lines) — StartupInfo layout/offsets
  (`gosyswin_startup_info_buffer :781-801`), FindData layout/offsets
  (`gosyswin_parse_find_data :506-518`), ProcessEntry32 layout/offsets
  (`gosyswin_parse_process_entry :901-913`), buffer sizes from
  `gosyswin_get_file_information_by_handle` (`:322-350`),
  `gosyswin_get_process_times` (`:740-762`) and
  `gosyswin_create_process_as_user` (`:829-883`), environment-block
  byte-offset/end-terminator layout (`gosyswin_env_block_buffer :803-827`),
  and result classification guards in `gosyswin_get_version` (`:167-182`),
  `gosyswin_wait_for_single_object` (`:764-779`),
  `gosyswin_find_first_file` (`:520-541`) and
  `gosyswin_find_next_file` (`:543-561`).  Existing PlatformNetSync covers
  ReadConsole range, GetFileType, StartupInfo `cb`, env unit totals, argv
  error fallback, exec spec and nonblock; ExtMop covers env block size.
- `gosyswin2.x` (1166 lines) — empty-account guards in
  `gosyswin2_lookup_account_name` (`:335-404`) and `gosyswin2_lookup_sid`
  (`:406-414`), pointer guards/field offsets in
  `gosyswin2_net_user_info0_name` (`:1112-1116`) and
  `gosyswin2_net_user_info10` (`:1118-1127`), and the capacity-growth byte
  guards used by `gosyswin2_translate_name` (`:429-467`),
  `gosyswin2_get_user_name_ex` (`:473-509`),
  `gosyswin2_token_information_native` (`:595-634`),
  `gosyswin2_get_user_profile_directory` (`:669-704`) and
  `gosyswin2_reg_query_value_ex` (`:744-809`).  Existing PlatformNetSync
  covers SID fallback/native allocation/pick length, CopySid reject/clamp/
  value length and DNS compare; no overlap.

## Model conventions and assumptions

- **Shared:** strings/bytes are `List Nat` of code points/bytes; `strC`
  converts Lean string literals (`s.toList.map Char.toNat`), `natDigits`
  renders base-10 code points via `Nat.toDigits 10`, and `intDigitsL`
  prepends `'-'` (45) for negatives.  `natDigits_ne_nil` is proved by strong
  induction using `Nat.toDigits_of_lt_base` and `Nat.toDigits_of_base_le`;
  it is the only root-level helper theorem.
- **`gorand2.x`:** 64-bit signed bit patterns are modelled as nonnegative
  `Nat`s.  `randInt32M` is `value / 2^33` and `randUint32M` is
  `(value / 2^32) % 2^32` (equivalent to the source's `ushr` plus mask on
  64-bit input); `mulHi64M` is `(x * n) / 2^64`.  `zipfValidM` uses Lean
  `Float` comparisons mirroring the `s <= 1.0`, `v < 1.0`, `imax < 0`
  guard; `permInitM n` is `List.range n`.  Unsigned shift itself is not
  re-modelled because Go2's `ushrNat` already covers it.
- **`gotmpl.x`:** `TmplValC` abstracts only `kind` (1 = string) and `text`;
  for the formatting contract, non-format arguments and consumed arguments
  are assumed already rendered to `text` by `gotmpl_value_string`.  The
  mutual functions `tmplFmtC`/`tmplPercentC` model the literal/format state
  machine (`%` + `%` or `s/v/d` handlers; other pairs are copied literally;
  missing args consume no text; trailing `%` yields `%`).  Node mapping is a
  25-entry table with fallback 1; template merging appends `defined` lists
  and preserves all other template fields.
- **`goexpvar.x`:** kinds `"int"`, `"float"`, `"string"`, `"func"`, `"map"`
  are modelled as `List Nat` tags and boxes as `Option (List Nat)` holding
  already-rendered strings (float formatting and function/map rendering are
  external to the dispatch law).  Map-string rendering takes a quoting
  function parameter (quote behavior is already covered in Go2) and places
  `", "` between entries and `"null"` for absent boxes.  Map deletion is a
  pure first-occurrence removal from the key list; actual mutable store
  removal is not modelled.  Handler is reduced to status/content-type/body
  fields.
- **`gotoken.x`:** positions use `Int` line/column with the source's
  conditional `filename`, `line`, `column` formatting and `"-"` fallback;
  `appendU32BEM`/`readU32BEM` use `Nat` division/modulo for the four
  big-endian bytes and default reads past the list to 0.  `filesetAddC`
  models the source's panic guards as `Option.none` and requires a
  nonnegative `size` and `base >= fs.base` for success, creating
  `lines = [0]`.  `lineOffsetsContent` mirrors the `line` pending-state loop
  that emits 0 and offsets immediately after newline bytes (excluding a
  trailing newline with no following byte).
- **`gosym.x`:** `LineTableC` records the fields read by
  `gosym_new_line_table`; `detectVersionM` converts the first 8 bytes with
  little/big-endian helpers, requires length ≥ 16, zero bytes 4 and 5,
  quantum ∈ {1, 2, 4} and pointer size ∈ {4, 8}, then tests the four magic
  values and returns `(version, little)` with `(0, true)` default.
  `funcEntryPcM` takes an `Int` index and returns 0 for negative or
  `> nfunc` indices; word reads use 4 or 8 bytes according to version and
  pointer size.  `findFuncIndexM` includes a fuel-bounded binary search but
  only its early rejection guards are proved.  `tablePcToLineM` takes
  abstract line-table/function lookup callbacks and models the
  `Option` dispatch and `ok`/line fallback fields; error-message helpers are
  list concatenations and `closeLineTableM` clears `data`, `pc`, `line`,
  `nfunc`, `nfile` while preserving other fields.
- **`gofmtx.x`:** `FmtSpecC` stores left/zero flags (other flags `+`, space,
  `#` are skipped), width/digits-presence, precision/digits-presence and
  verb; `parseSpecM` parses the text after `%` (returning `none` if a flag/
  width/precision sequence ends without a verb).  `sprintfFuel` is
  structurally recursive on fuel `fmt.length + 1` (avoiding termination
  lemmas for the extracted remainder) and mirrors `gofmtx_sprintf`
  scanning, `%%`, missing-arg `%!<verb>(MISSING)`, trailing `%`, and
  no-verb-at-end output.  `formatterFormatM` truncates to precision first
  when requested and then pads to width (left if flag `-`, else right).
  `sscanfPredM` encodes the ASCII digit/float/bool predicates and default
  non-whitespace test; whitespace is the six codes from
  `gofmtx_scan_is_space`.
- **`goconstant.x`:** `makeIntLiteralM` mirrors underscore stripping,
  optional `+`/`-`, prefix detection `0x/0b/0o` (overriding the supplied
  base), octal default for a leading `0` only when `base = 0`, decimal
  default for base 0, digit validation by base and the exact
  `invalid integer literal: ...` error.  `makeRuneLiteralM` uses an internal
  `unquoteM` (same escape table; no separate unquote theorem) and requires
  exactly one resulting code point; kind 4 (float) is abstracted to
  `.otherVal`; kind 2 returns the original text; other kinds return
  `unsupported literal kind`.  `makeFromBytesM` maps parse errors to
  `.otherVal` (the source's unknown constant).  `parseDecimalM` computes
  `(num, den)` over unbounded `Int` using last `e/E`, optional exponent
  sign, last dot, non-digit ignoring accumulation, scale multiplication and
  `Nat.gcd` reduction; zero denominator reduces to `(num, 1)` as in
  `goconstant_reduce`.  `bytesUnsupportedM` is the fixed
  `goconstant.bytes: unsupported` error.
- **`gowinffi.x`:** `utf16UnitsM` counts each code point ≤ 0xFFFF as 1 and
  larger as 2 (a simplified model of `utf8.utf16_length`); `argAtM` walks a
  `List Nat` and yields 0 past the end; `readCstrFixedM` takes at most
  `maxLen` bytes, stops at the first zero, and models the fixed-size C
  string scan (UTF-8 validation is outside the model); `syscallArgsM` takes
  `min nargs 18` arguments (0 for nonpositive `nargs`), matching the raw
  call cap.
- **`gosyswin.x`:** layout models are `(offset, size)` field lists in bytes
  checked by `layoutFitsM`; StartupInfo is 104 bytes, FindData 592 bytes
  (including 520-byte and 28-byte UTF-16 name slots at 44 and 564),
  ProcessEntry32 is 568 bytes, ByHandleFileInformation 52, ProcessTimes 32
  and ProcessInformation 24.  Environment layout tracks per-entry byte
  offsets `(units + 1) * 2`, end offset `2 * sum(units + 1)` and total bytes
  `2 * (1 + sum(units + 1))`.  Result classifications are pure `Except`
  helpers with source fallback codes (version 1, wait 6, find-first 2,
  find-next 18); Win32 calls/memory reads are abstract.
- **`gosyswin2.x`:** lookup guards return `Option (message, code)` with
  `SYSCALL_EINVAL = 536870951` (the `ErrorKind.invalid_input` tag itself is
  not carried); empty accounts short-circuit before any FFI.  NetAPI
  pointer models take `readPtr`/`readWstr` callbacks and return empty
  values for pointer 0 or read fields at offsets 0/8/16/24 otherwise.
  `growCapacityM limit current needed` returns `needed` exactly when
  `current < needed` and `needed <= limit`, else `current`; limits are
  65536 (TranslateName/GetUserNameEx/GetUserProfileDirectory), 1048576
  (GetTokenInformation) and 67108864 (RegQueryValueEx, strict reject when
  `cap > 67108864`).

## Theorem list (49)

**General helper (1):** `natDigits_ne_nil`.

**`gorand2.x` — width ranges, multiply-high, Zipf guard, permutation init (4):**
`gorand2_rand_width_laws`, `gorand2_mul_hi_lt`, `gorand2_zipf_valid_iff`,
`gorand2_perm_init_length`.

**`gotmpl.x` — format scanner, node-type table, defined merge (6):**
`gotmpl_format_dispatch`, `gotmpl_format_plain`,
`gotmpl_format_percent_percent`, `gotmpl_format_spec_rules`,
`gotmpl_node_type_mappings`, `gotmpl_merge_defined_fields`.

**`goexpvar.x` — Var/map string dispatch, delete, handler (5):**
`goexpvar_var_string_int`, `goexpvar_var_string_unknown`,
`goexpvar_map_delete_laws`, `goexpvar_map_string_laws`,
`goexpvar_handler_spec`.

**`gotoken.x` — position formatting, big-endian u32, FileSet add, line offsets (5):**
`gotoken_position_string_no_info`, `gotoken_position_string_line_col`,
`gotoken_u32_be_laws`, `gotoken_fileset_add_laws`,
`gotoken_line_offsets_laws`.

**`gosym.x` — header gating, func entry bounds, lookup fallback, errors, close (6):**
`gosym_line_table_version_laws`, `gosym_func_entry_pc_oob`,
`gosym_find_func_index_rejects`, `gosym_table_pc_to_line_laws`,
`gosym_error_messages`, `gosym_close_resets`.

**`gofmtx.x` — Sprintf parsing, Formatter precision/width, sscanf predicate (6):**
`gofmtx_sprintf_plain_format`, `gofmtx_sprintf_percent_percent`,
`gofmtx_sprintf_missing_arg`, `gofmtx_parse_spec_examples`,
`gofmtx_formatter_precision_length`, `gofmtx_sscanf_pred_laws`.

**`goconstant.x` — integer literal parsing, rune/string kinds, decimal, bytes (6):**
`goconstant_parse_int_examples`, `goconstant_parse_int_invalid_digits`,
`goconstant_make_rune_literal`, `goconstant_make_from_literal_kinds`,
`goconstant_parse_decimal_examples`,
`goconstant_make_from_bytes_and_bytes_contract`.

**`gowinffi.x` — UTF-16 units, argument access, C-string scan, syscall args (4):**
`gowinffi_utf16_units_laws`, `gowinffi_arg_at_laws`,
`gowinffi_read_cstr_fixed_laws`, `gowinffi_syscall_args_laws`.

**`gosyswin.x` — FFI struct layouts, env layout, result guards (3):**
`gosyswin_struct_layouts`, `gosyswin_env_layout_laws`,
`gosyswin_result_classification_laws`.

**`gosyswin2.x` — lookup/NetAPI guards, capacity policies (3):**
`gosyswin2_lookup_guards`, `gosyswin2_net_user_guards`,
`gosyswin2_capacity_laws`.

## Key laws

- **Width/range helpers (`GoRand2More`):** `gorand2_rand_width_laws`
  bounds `randUint32M value < 2^32` for all inputs and
  `randInt32M value < 2^31` for 64-bit inputs; `gorand2_mul_hi_lt` proves
  the rejection-sampling high word `floor(x*n/2^64) < n` for nonzero `n`;
  `gorand2_zipf_valid_iff` gives the exact guard iff not rejected;
  `gorand2_perm_init_length` fixes `List.range n` length.
- **Template formatting (`GoTmplMore`):** `gotmpl_format_dispatch` fixes
  empty/non-string/string first-argument branches; `gotmpl_format_plain`
  proves formats without `%` are copied verbatim; `gotmpl_format_percent_percent`
  collapses `%%`; `gotmpl_format_spec_rules` gives the exact `%s/%v/%d`
  consumption laws including the missing-argument branch;
  `gotmpl_node_type_mappings` pins all 25 kind mappings and the default;
  `gotmpl_merge_defined_fields` proves merged definitions concatenate with
  length sum and all other template fields preserved.
- **Expvar (`GoExpvarMore`):** `goexpvar_var_string_int` and
  `goexpvar_var_string_unknown` fix box selection and null fallback;
  `goexpvar_map_delete_laws` gives absence identity, length decrement on
  membership and preservation of all other keys; `goexpvar_map_string_laws`
  fixes empty/single/comma/null rendering around the quote callback;
  `goexpvar_handler_spec` fixes 200/content-type/body fields.
- **Token helpers (`GoTokenMore`):** position laws give `"-"`/filename
  fallback and the exact `filename:line:column` concatenation;
  `gotoken_u32_be_laws` proves append length/drop/byte bounds and read
  examples; `gotoken_fileset_add_laws` fixes valid FileSet base/file fields
  and negative-size rejection; `gotoken_line_offsets_laws` proves concrete
  newline layouts, nonempty head 0 and length ≤ content length.
- **Symbol header/lookups (`GoSymMore`):** `gosym_line_table_version_laws`
  proves header-gate failures return `(0, true)`, checks the LE/BE endian
  flag and rejects short/bad-quantum/bad-pointer-size/nonzero magic-prefix
  headers; `gosym_func_entry_pc_oob` returns 0 for negative/too-large
  indices; `gosym_find_func_index_rejects` returns -1 for pre-version-12 or
  empty tables; `gosym_table_pc_to_line_laws` fixes line-table delegation
  and both fallback outcomes; `gosym_error_messages` fixes identity and
  exact line-error text; `gosym_close_resets` clears the five fields.
- **Formatting (`GoFmtxMore`):** `gofmtx_sprintf_plain_format` preserves
  percent-free formats; `gofmtx_sprintf_percent_percent` collapses `%%`;
  `gofmtx_sprintf_missing_arg` produces `%!d(MISSING)`;
  `gofmtx_parse_spec_examples` pins flags/width/precision/verb parsing and
  no-verb `none`; `gofmtx_formatter_precision_length` proves precision
  truncation and `max prec width` padding length;
  `gofmtx_sscanf_pred_laws` proves the default non-space iff and concrete
  digit/float/bool character-class examples.
- **Constants (`GoConstantMore`):** `goconstant_parse_int_examples` pins
  decimal/hex/binary/octal/underscore/sign/base-override behavior;
  `goconstant_parse_int_invalid_digits` fixes invalid-digit errors;
  `goconstant_make_rune_literal` fixes single-char/escape/multi-char/empty
  rune outcomes; `goconstant_make_from_literal_kinds` fixes string/float/
  unsupported kind dispatch; `goconstant_parse_decimal_examples` fixes
  reduced rational results including decimals/exponents/signs;
  `goconstant_make_from_bytes_and_bytes_contract` fixes success/error→other
  mapping and the unsupported `bytes` error.
- **FFI helpers (`GoWinFfiMore`):** `gowinffi_utf16_units_laws` proves
  length bounds `|xs| ≤ units ≤ 2|xs|` and BMP equality;
  `gowinffi_arg_at_laws` proves out-of-range 0 and argument examples;
  `gowinffi_read_cstr_fixed_laws` proves max-length bound, zero-limit and
  NUL truncation examples; `gowinffi_syscall_args_laws` proves nonpositive
  empty, length ≤ input, cap-at-18 and argument-list examples.
- **Windows FFI layout/guards (`GoSysWinMore`):** `gosyswin_struct_layouts`
  fixes all StartupInfo/FindData/ProcessEntry32 offsets and buffer sizes
  plus ByHandleFileInformation/ProcessTimes/ProcessInformation sizes;
  `gosyswin_env_layout_laws` fixes offset recurrence/length, end-offset plus
  terminator equals total bytes, and concrete env offsets; 
  `gosyswin_result_classification_laws` fixes Version/Wait/FindFirst/
  FindNext success and error fallback rules.
- **SID/NetAPI/capacity (`GoSysWin2More`):** `gosyswin2_lookup_guards` fixes
  both empty-account messages and `SYSCALL_EINVAL`;
  `gosyswin2_net_user_guards` fixes pointer-zero empty results and nonzero
  field offsets 0/8/16/24; `gosyswin2_capacity_laws` proves capacity growth
  monotonicity/bounds/guard conditions, strict registry reject above
  67108864 and the three capacity-limit constants.

## Axiom audit

`#print axioms` was run on a temporary copy outside the repository for nine
representative theorems:

- `GoRand2More.gorand2_rand_width_laws` — `[propext]`
- `GoTmplMore.gotmpl_format_plain` — `[propext]`
- `GoTokenMore.gotoken_line_offsets_laws` — `[propext, Classical.choice, Quot.sound]`
- `GoSymMore.gosym_line_table_version_laws` — `[propext, Classical.choice, Quot.sound]`
- `GoFmtxMore.gofmtx_sprintf_plain_format` — `[propext, Classical.choice, Quot.sound]`
- `GoConstantMore.goconstant_parse_decimal_examples` — `[propext, Classical.choice, Quot.sound]`
- `GoWinFfiMore.gowinffi_utf16_units_laws` — `[propext, Classical.choice, Quot.sound]`
- `GoSysWinMore.gosyswin_env_layout_laws` — `[propext, Classical.choice, Quot.sound]`
- `GoSysWin2More.gosyswin2_capacity_laws` — `[propext, Classical.choice, Quot.sound]`

All results are subsets of `[propext, Classical.choice, Quot.sound]`; no
`sorryAx`, `Lean.ofReduceBool`/`native_decide`, or custom axioms occur.

## Gaps / simplifications (honest)

- **`gorand2.x`:** Full PCG/ChaCha block arithmetic, seeding, binary
  marshal/unmarshal, rejection loops of `rand_uint64n`, Box-Muller/Exp
  sampling, Zipf parameter setup and sampling loops, `Shuffle`/`Perm` swap
  execution, and package-global source mutation are not modelled.  Only the
  width ranges, multiply-high bound, Zipf guard and permutation
  initialization are proved; `Int` bit patterns/`Float` transcendental math
  are abstract.
- **`gotmpl.x`:** The lexer, parser state machine, AST execution
  (if/range/with/template/define/block/break/continue), function calls,
  pipeline evaluation, HTML/JS/URL escapes beyond the earlier GoTmpl model,
  float parsing/value formatting, `parse_name`/`remove_name`, file/glob/FS
  loading, and escaping mode are not modelled.  Format arguments are
  assumed pre-rendered; node mapping is a table contract, not a proof of the
  parser.
- **`goexpvar.x`:** Global mutable stores/maps, map key sorting, actual
  JSON quoting (already modelled in Go2), function evaluation/`any`
  rendering, float formatting, HTTP reason/header assembly, publish
  duplicate/invalid-name panics, and concurrent access are not modelled.
  Map delete only proves key-list removal, not store entry removal;
  handler checks only response fields.
- **`gotoken.x`:** Full FileSet serialization/deserialization
  (`fileset_write`/`read`), binary search `search_ints`/`search_line_infos`,
  `file_unpack` folded `infos`, `fileset_file`/`position_for`,
  `fileset_iterate` sorting, `merge_line`/`line_start` panics, and block
  comment positions are not modelled.  Position column/line are `Int` but
  only positive-column formatting is proved.
- **`gosym.x`:** Full pclntab body parsing, `pcvalue` varint delta loop,
  file-name resolution, `line_table_lookup`/`pc_to_line`/`pc_to_file`,
  `line_table_funcs`, `new_table` error branches, `table_line_to_pc`,
  function/object/sym lookup loops, `func_obj`/`func_sym`/`sym_func`,
  malformed byte slab bounds beyond 0/1 index semantics, and actual UTF-8
  decoding of C strings are not modelled.  `detectVersionM` carries
  116/118/120 magic values but the theorem only re-checks LE/BE version 12
  and header gating; Go2 already covers magic precedence.  `LineTableC` is a
  flat record and word reads are zero-padded at boundaries.
- **`gofmtx.x`:** Actual `format.integer`/`fixed`/`scientific`/`gostrconv`
  rendering, `format_verb` precision/width/sign details beyond the
  modelled `Formatter` and Sprintf scanner, scan-state mutable
  implementation, `convert_token`/`sscan`/`sscanln`/`sscanf` loops, file/
  console I/O, and `gofmtx_source` parser/printer path are not modelled.
  `sprintfFuel` assumes fuel `fmt.length + 1` and only proves the stated
  scanner laws, not full argument value formatting.
- **`goconstant.x`:** Real arbitrary-precision `BigInt` and IEEE-754 float
  conversions (`make_float64`, `float_to_rational`, `float64_val`/
  `float32_val`), full `parse_decimal` on huge exponents, rational binary
  ops/`rat_add`, shifts/`bit_len`, `make_imag`, complex arithmetic,
  `unquoteM`'s own contract (covered by existing `unquoteL`), and exact
  `bigint.parse_base` error behavior beyond digits/base checks are not
  modelled.  `parseDecimalM` uses `Int`/`Nat.gcd` and ignores non-digit
  characters as the source loop does; kind 4 float literal parsing is
  abstracted to `.otherVal`.
- **`gowinffi.x`:** All Win32 FFI calls, native memory reads/writes,
  pointer arithmetic/64-bit wrapping, UTF-8/UTF-16 decoding and validation,
  wide-string/UTF-8 read helpers, error formatting/trimming (covered in
  PlatformNetSync), library caching/lazy procedure resolution, callbacks,
  ConnectEx loading, and state mutation beyond the pure arg/scan helpers
  are not modelled; UTF-16 unit counting uses a simplified code-point rule
  rather than full surrogate handling.
- **`gosyswin.x`:** Actual Win32 calls, process/console/file/handle/
  completion-port semantics, UTF-16 encoding/decoding and memory
  allocation are not modelled; layout contracts assert source offsets and
  sizes as constants, not runtime ABI validation on a live Windows build.
  The environment layout proves offsets/terminator positions from supplied
  unit lengths, not string encoding; result guards cover only the four
  listed functions' success/error classification.
- **`gosyswin2.x`:** advapi32/netapi32/crypt32/dnsapi/secur32 FFI calls,
  memory allocation/free/lifetime, SID/account/token/certificate/registry
  loops, SID binary parse/format conversions, retry/error `122`/`234`
  loops, and actual mutable buffer state are not modelled.  Lookup guards
  represent errors as `(message, code)` and omit error-kind tags; NetAPI
  tests abstract reader callbacks; capacity laws capture only the
  growth/reject policy shell and constants, not the surrounding
  retry loops.
