# Proof Ledger: StdlibTimeNetTextMore

**File:** `formal/XDesign/StdlibTimeNetTextMore.lean`
**Namespace:** `XDesign.Stdlib.TimeNetTextMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibTimeNetTextMore.lean
```
**Check result:** exit 0, no errors, no warnings. The file is standalone (imports only
core Init implicitly) and `formal/XDesign.lean` was not modified.
**Checks:** 46 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or
`native_decide`; no `List.set` or `split_ifs`. `#print axioms` on
representative theorems (`timeepochFloorMod_eq_emod`,
`timeepochCalcMonthDay_feb_common`, `jsonStringOrEmpty_contracts`,
`clientReadHeader_contracts`, `fmt2xWrite_char`, `threadSleep_forwards`)
and a sweep over all 46 declarations report only subsets of
`[propext, Classical.choice, Quot.sound]`: 12 axiom-free, 4 only
`[propext]`, 3 `[propext, Classical.choice]`, 27
`[propext, Classical.choice, Quot.sound]`; no `sorryAx` or user axioms.

## Source under proof

- `stdlib/platform/time/timeepoch.x` (module `timeepoch`, 106 lines):
  constants `TIME_EPOCH_YEAR = 1970`, `TIME_EPOCH_SECONDS_PER_DAY = 86400`
  (lines 9-10); `timeepoch_is_leap_year` (12-16), `timeepoch_days_in_year`
  (18-21), `timeepoch_days_in_month` (23-32), `timeepoch_floor_div` (34-40),
  `timeepoch_floor_mod` (42-48), `timeepoch_hours_into_day` (50-52),
  `timeepoch_minutes_into_hour` (54-56), `timeepoch_seconds_into_minute`
  (58-60), `timeepoch_day_seconds` (62-64), `timeepoch_epoch_day` (66-68),
  `timeepoch_calculate_year_day` (71-87), `timeepoch_calculate_month_day`
  (90-102), `timeepoch_month_numeric` (104-106).
- `stdlib/core/text/fmt2x.x` (module `fmt2x`, 80 lines): `Sign` (13-16),
  `NumBuffer` (18-20), `NumBufferTrait` (22-24), `FromFn` (26-28),
  `fmt2x_sign_minus`/`fmt2x_sign_plus` (30-31), `fmt2x_numbuffer_new` (33-35),
  `fmt2x_numbuffer_new_buffer` (37-39), `fmt2x_numbuffer_as_str` (41-43),
  `fmt2x_from_fn` (45-47), `fmt2x_from_fn_call` (49-52), `fmt2x_write`
  (54-56), `fmt2x_write_str` (58-60), `fmt2x_write_char` (62-64),
  `fmt2x_write_fmt` (66-68), `fmt2x_write_integer` (70-72),
  `fmt2x_write_float` (74-76), `fmt2x_write_empty` (78-80).
- `stdlib/ext/http/jsonrpc.x` (module `jsonrpc`, 132 lines):
  `JsonrpcClientCodec` (15-19), `JsonrpcServerCodec` (21-26),
  `jsonrpc_error` (28-30), `jsonrpc_dial` (32-34), `jsonrpc_new_client`
  (36-38), `jsonrpc_new_client_codec` (40-42), `jsonrpc_new_server_codec`
  (44-50), `jsonrpc_client_codec_write_request` (52-55),
  `jsonrpc_client_codec_read_response_header` (57-82),
  `jsonrpc_client_codec_read_response_body` (84-86),
  `jsonrpc_client_codec_close` (88-90),
  `jsonrpc_server_codec_read_request_header` (92-115),
  `jsonrpc_server_codec_read_request_body` (117-119),
  `jsonrpc_server_codec_write_response` (121-124),
  `jsonrpc_server_codec_close` (126-128), `jsonrpc_serve_conn` (130-132).
  The pure wire helpers that `jsonrpc.x` calls are modelled from
  `stdlib/ext/http/rpc.x`: `RPC_ERR_SHUTDOWN_TEXT` (line 22),
  `rpc_err_shutdown` (100-102), `rpc_json_string_or_empty` (130-147),
  `rpc_encode_request_json` (149-158), `rpc_encode_response_json`
  (160-173), `rpc_json_get_string` (175-187), `rpc_json_get_int`
  (189-203), `rpc_decode_request_json` (205-237),
  `rpc_decode_response_json` (239-265), `rpc_write_text` (369-378).
- `stdlib/platform/sync/thread.x` (module `thread`, 31 lines):
  `thread_current_id` (17-19), `thread_yield` (21-23),
  `thread_available_parallelism` (25-27), `thread_sleep` (29-31).

## Model conventions and assumptions

- **Shared types.** `Str := List Nat` (character/byte codes, as in sibling
  ledgers). `xdiv`/`xmod` are `Int.tdiv`/`Int.tmod`, matching X/Go
  truncating `/` and `%`. `Except Err α` models `Result<T, Error>` and
  `Except Err Unit` models `Result<unit, Error>`. `ErrKind.ioFailure`
  is exact (`errors.new(kind: ErrorKind.io_failure, ...)`); other error
  kinds are folded into `ErrKind.other`.
- **timeepoch.** Every function mirrors the source branch structure.
  `timeepochIsLeapYear` uses `decide (xmod year 4 = 0)` for the final
  boolean `==`; its 400-periodicity follows from
  `a.tmod b = 0 ↔ b ∣ a` plus divisibility invariance under adding a
  multiple of `b` (`tmod_zero_add_mul`) rather than from periodicity of
  the truncated residue itself. `timeepochFloorDiv`/`timeepochFloorMod`
  model the `q -= 1` / `r += b` adjustments literally; theorems about
  them assume positive divisor `0 < b`, where they are proved equal to
  Lean's Euclidean `a / b` and `a % b` (`Int.ediv`/`Int.emod`).
  `timeepochCalcYearDayAux` is structural recursion on fuel (the first
  while loop for negative days, then the forward loop);
  `timeepochCalcYearDay` fixes fuel 400. `timeepochCalcMonthDayAux` is
  fuel-indexed on the `month <= 12` loop; `timeepochCalcMonthDay` fixes
  fuel 12. The range theorems hold for arbitrary fuel (with one or two
  successor wrappers where a step is required); the concrete examples
  use the fixed fuel values. Constants `timeepochEpochYear = 1970` and
  `timeepochSecondsPerDay = 86400` mirror lines 9-10; function bodies
  use the same literals as the source.
- **fmt2x.** `FormatterModel` abstracts `fmtx.Formatter` to its observable
  output text; `fmtxWriteStr` is the append operation of `fmtx.write_str`.
  Char conversion `ch as string` is modelled as the singleton `[ch]` for
  code `ch : Nat`. `fmtx.display_integer` (`fmtx.x` line 421, delegating
  to `format.integer`) and `fmtx.display_float` (`fmtx.x` line 425,
  delegating to `strings.fixed`) are abstract printer parameters
  `displayInt : Int → Str` and `displayFloat : Float → Str`; only the
  append/delegation contract is claimed. `fmt2xWriteEmpty` models the
  discarded `fmtx.formatter_contents` call as a no-op on the observable
  state. The `NumBufferTrait` interface is not modelled; only the
  structure and `new`/`new_buffer`/`as_str` helpers are.
- **JSON-RPC.** `JVal` is a small JSON AST (`jnull`, `jbool`, `jnum`,
  `jstr`, `jarr`, `jobj` with ordered fields). `jnum` stores the integer
  directly: decimal rendering in `rpc_encode_*` and `json.number_to_integer`
  in `rpc_json_get_int` are abstracted to/from the integer. The model
  functions `encodeRequestVal`/`decodeRequestVal`/`encodeResponseVal`/
  `decodeResponseVal` work on `JVal` after `json.parse` and before
  `json.stringify`; neither parser nor serializer is modelled. `objGet`
  searches fields left-to-right, first match wins (matching
  `json.object_get`/field loops for the object cases in `rpc.x`).
  `jsonStringOrEmpty` and its field scanner are fuel-indexed (each object
  level or skipped field costs fuel); `jstr`/`jnull` return immediately at
  any fuel, while object contracts use `fuel + 2` / `fuel + 3`. Stringify
  of `jbool`/`jnum`/`jarr` is abstracted to `[]`. `jsonGetInt` reproduces
  the number / null-default / missing-default / invalid-field-error
  branches exactly, including the message
  `"rpc: invalid JSON number field " ++ name`. Codec records retain only
  their pure state (`pending`, and server `current_method`/`current_seq`);
  `stream`/`reader` fields are abstracted. The header-read transitions
  take an abstract reader result `Except Err (Option Str)` and a decode
  callback, returning the result together with the updated codec state.
  `clientResponseOf` is the `err_text.length() > 0` branch that replaces
  `error` with `err_text` (and returns `resp` otherwise).
  `write` is an abstract `JVal → Except Err Unit` standing for
  `rpc.write_text` over the rendered JSON value (including the trailing
  newline of `rpc_write_text`); the write-delegation theorems prove only
  that the encoded request/response value is handed to the writer.
- **thread.** All four `thread.x` functions call runtime primitives
  (`_runtime_thread_current_id`, `_runtime_thread_available_parallelism`,
  `_runtime_thread_yield`) or `time.sleep`. `ThreadRuntime` supplies those
  four operations as opaque fields; the model wrappers delegate to them.
  The only conditional property stated is that a positive
  `availableParallelism` runtime value stays positive through the wrapper.

## Theorem list (46)

**timeepoch divisor/tmod helpers (2):** `tmod_eq_zero_iff_dvd`,
`tmod_zero_add_mul`.

**timeepoch leap years and month lengths (7):**
`timeepochIsLeapYear_add_400`, `timeepochDaysInYear_spec`,
`timeepochDaysInMonth_feb_leap`, `timeepochDaysInMonth_feb_common`,
`timeepochDaysInMonth_30`, `timeepochDaysInMonth_31`,
`timeepochDaysInMonth_bounds`.

**timeepoch floor division/modulo (4):** `timeepochFloorMod_eq_emod`,
`timeepochFloorMod_pos_bounds`, `timeepochFloorDiv_eq_ediv`,
`timeepochFloorDiv_mul_add`.

**timeepoch epoch-day / seconds breakdown (4):**
`timeepochDaySeconds_bounds`, `timeepochEpochDay_decompose`,
`timeepochEpochDay_bounds`, `timeepochHms_spec`.

**timeepoch calendar loops (7):** `timeepochCalcYearDayAux_range`,
`timeepochCalcYearDay_1970_range`, `timeepochCalcYearDay_1971_range`,
`timeepochCalcYearDay_1969_range`, `timeepochCalcMonthDay_jan`,
`timeepochCalcMonthDay_feb_common`, `timeepochCalcMonthDay_feb_leap`.

**timeepoch misc / concrete samples (2):** `timeepochMonthNumeric_identity`,
`timeepoch_examples`.

**fmt2x (5):** `fmt2xSign_laws`, `fmt2xNumBuffer_laws`,
`fmt2xFromFn_laws`, `fmt2xWrite_contracts`, `fmt2xWrite_char`.

**jsonrpc / rpc wire helpers (11):** `jsonrpcError_fields`,
`jsonStringOrEmpty_contracts`, `encodeRequest_fields`,
`jsonGetInt_contracts`, `decodeRequest_contracts`,
`encodeResponse_error_switch`,
`decodeResponse_encodeResponse_roundtrip`, `codec_new_defaults`,
`clientReadHeader_contracts`, `serverReadHeader_contracts`,
`write_delegation_contracts`.

**thread (4):** `threadCurrentId_delegates`,
`threadAvailableParallelism_delegates`, `threadYield_delegates`,
`threadSleep_forwards`.

## Key laws

- **Leap years and calendar lengths:** `timeepochIsLeapYear_add_400`
  proves 400-year periodicity for all `Int` years (including negative
  ones) despite truncated modulo; `timeepochDaysInYear_spec` pins 366/365
  and bounds; the two February theorems, the `30` (months 4/6/9/11) and
  `31` (all other months) theorems split `timeepochDaysInMonth` exactly;
  `timeepochDaysInMonth_bounds` gives `28 ≤ days ≤ 31`;
  `timeepoch_examples` checks the 2000/1900/2024/2023 leap cases and
  month-length samples.
- **Floor division/modulo for positive divisors:**
  `timeepochFloorMod_eq_emod` (`floorMod a b = a % b`),
  `timeepochFloorMod_pos_bounds` (`0 ≤ floorMod a b < b`),
  `timeepochFloorDiv_eq_ediv` (`floorDiv a b = a / b`), and
  `timeepochFloorDiv_mul_add` (`floorDiv a b * b + floorMod a b = a`).
  `timeepoch_examples` confirms negative-number rounding
  (`floorDiv (-7) 2 = -4`, `floorMod (-1) 86400 = 86399`, etc.).
- **Epoch seconds decomposition:** `timeepochDaySeconds_bounds`
  (`0 ≤ daySeconds < 86400`), `timeepochEpochDay_decompose`
  (`epochDay * 86400 + daySeconds = s`), `timeepochEpochDay_bounds`
  (floor bracketing `epochDay*86400 ≤ s < (epochDay+1)*86400`), and
  `timeepochHms_spec`: for `0 ≤ s < 86400`, hours `∈ [0,24)`, minutes
  `∈ [0,60)`, seconds `∈ [0,60)`, and
  `h*3600 + m*60 + sec = s`.
- **Calendar loop range contracts:**
  `timeepochCalcYearDayAux_range` is the fixed-point law for any day in
  `[0, daysInYear year)`; `..._1970_range`, `..._1971_range`,
  `..._1969_range` cover days 0-364, 365-729, and -365..-1 with the
  expected year roll-over; `timeepochCalcMonthDay_jan` maps January days,
  and `..._feb_common` / `..._feb_leap` map days 31-58 (common) and
  31-59 (leap) to `(2, day - 31)`. `timeepoch_examples` includes the
  March/December boundaries (2023 day 59 -> `(3,0)`, 2024 day 59 ->
  `(2,28)`, 2024 day 365 -> `(12,30)`).
- **fmt2x delegation:** `fmt2xSign_laws` (constructors and inequality),
  `fmt2xNumBuffer_laws` (empty digits, `as_str` is the digits field),
  `fmt2xFromFn_laws` (wrapper call returns the wrapped formatter result),
  `fmt2xWrite_contracts` (`write`/`write_str`/`write_fmt` all equal
  `fmtxWriteStr`; integer/float writes append the printer's output;
  `write_empty` is the identity), and `fmt2xWrite_char` (output is old
  output ++ `[ch]`, length grows by 1).
- **JSON-RPC rendering:** `jsonrpcError_fields` fixes `io_failure` kind and
  message pass-through plus the shutdown message; `encodeRequest_fields`
  extracts `method`, `id`, and `params` (`[]` for null body, `[body]`
  otherwise); `encodeResponse_error_switch` shows a nonempty error text
  forces `result = null` and `error = string`, while empty error text
  keeps `result = reply` and `error = null`; `jsonGetInt_contracts` checks
  number, null-default, missing-default, invalid-type error message, and
  non-object default.
- **JSON-RPC parsing/round-trips:** `jsonStringOrEmpty_contracts` gives
  string and null results, `error`/`message` object lookup, and
  left-to-right skipping of earlier fields;
  `decodeRequest_contracts` proves request encode-decode round-trip for
  every body (including null vs non-null params),
  the invalid-`id` error message
  `rpcError (invalidNumberPrefix ++ strId)`, and empty-object defaults
  (`method = []`, `seq = 0`, `body = null`);
  `decodeResponse_encodeResponse_roundtrip` proves both no-error
  (`reply` preserved, error empty) and error (`result = null`, error
  string recovered) round-trips.
- **JSON-RPC codec state:** `codec_new_defaults` gives null pending for
  client/server and empty method / zero seq for the server;
  `clientReadHeader_contracts` proves reader-error propagation with state
  preserved, EOF yielding `rpcErrShutdown`, decode-error propagation with
  state preserved, and success updating `pending` to the reply while
  returning `clientResponseOf resp errText` and making `clientReadBody`
  return the new pending; `serverReadHeader_contracts` proves error/null
  /decode-error state preservation and success updating
  `current_method`/`current_seq`/`pending`, returning `some req` and
  `serverReadBody = ok body`; `write_delegation_contracts` proves both
  write wrappers pass the encoded request/response value to `write`.
- **Thread wrappers:** the four `*_delegates`/`_forwards` theorems state
  that each wrapper equals the corresponding runtime field call, and that
  positive `availableParallelism` is preserved.

## Gaps / simplifications (honest)

- **timeepoch:** The source calendar loops are unbounded `while true` /
  `while` loops; the model uses fuel, and no theorem proves termination or
  fuel sufficiency for arbitrary 64-bit epoch seconds. The range theorems
  cover the epoch-adjacent years 1969-1971 (and 1970-1972 via examples);
  distant years, negative-year calendar output, and large positive/negative
  epoch-day values are not verified beyond fuel exhaustion behavior.
  `floor_div`/`floor_mod` are proved equivalent to Euclidean division only
  for positive divisors `b > 0`; negative divisors and the source's
  undefined `b = 0` case are not modelled. `timeepoch_month_numeric` is
  only the identity. The calendar `days_in_year`/`days_in_month` definitions
  are modelled on `Int`; X integer overflow / 64-bit wrapping is not modelled.
- **fmt2x:** The real `Formatter` buffer mutation/aliasing and `fmtx`
  internals are not modelled; only the observable output-string append is.
  `format.integer`, `strings.fixed` (float formatting), character-to-string
  encoding beyond `[code]`, and `fmt2x_write_empty`'s discarded read of
  `fmtx_formatter_contents` are not verified. `NumBufferTrait` and any
  dynamic interface dispatch are not modelled.
- **jsonrpc:** `json.parse` / `json.stringify` are not modelled; encode and
  decode operate on the `JVal` AST, so text-level JSON syntax, number
  decimal render/parse, escaping, and `rpc_write_text`'s trailing newline
  are outside the proofs. `jsonStringOrEmpty`'s stringify branch for
  non-string scalars/arrays is abstracted to `[]`, and its recursion is
  fuel-limited (contracts use enough fuel for the tested object shapes).
  `rpc_json_get_string` on non-object `JsonValue`s and `json.object_get`
  semantics are modelled with `jsonObjectGet`/`objGet` (missing → none).
  Network I/O, `rpc.reader_next_message` framing, stream buffers, real
  `TcpStream`/`RpcStreamReader` lifetime and errors, `jsonrpc_dial`,
  `jsonrpc_new_client`, `jsonrpc_client_codec_close`,
  `jsonrpc_server_codec_close`, and `jsonrpc_serve_conn` delegation are not
  proved (only the pure codec state transitions and write delegation are).
  Stream/reader fields of the codec records are absent from the pure state;
  duplicate JSON fields and field ordering beyond left-to-right first match
  are not specified.
- **thread:** `thread.x` is almost entirely runtime FFI; no scheduler,
  locking, yielding, sleeping, thread-id uniqueness/positivity, available
  parallelism lower bound, or interaction with `concurrently`/`Channel`
  semantics is proved. `ThreadRuntime` operations are unconstrained opaque
  functions, and `thread_sleep` merely forwards the duration to the
  `sleepFor` field standing for `time.sleep`. The commented claim in
  `thread.x` that no spawn/join API is exposed is not modelled.
- **Integration:** This file is checked standalone with `lake env lean`; it
  was not added to `formal/XDesign.lean` (per task scope), so no `lake build`
  job count is claimed.
