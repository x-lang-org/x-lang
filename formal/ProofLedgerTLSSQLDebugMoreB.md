# Proof Ledger: StdlibTLSSQLDebugMoreB

**File:** `formal/XDesign/StdlibTLSSQLDebugMoreB.lean`
**Namespace:** `XDesign.Stdlib.TLSSQLDebugMoreB`
**Toolchain:** Lean 4.37.1 (core `Init` only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibTLSSQLDebugMoreB.lean
```
**Check result:** exit 0, no errors and no warnings (output is empty). `grep -c theorem`
and `grep -c '^theorem '` both report **50** theorem declarations. No `sorry`, `admit`,
custom `axiom`, `native_decide`, `List.set`, or `split_ifs` occurs in the file. The file
is UTF-8 without BOM, LF line endings, trailing newline (2867 lines). Only this file
and this ledger were created; `formal/XDesign.lean`, existing Lean files, ledgers and
stdlib sources were not modified.

**Axiom audit:** a temporary copy under
`C:/Users/ixion/workspace/tmp/axiom_check_tls_sql_debug_more_b.lean` appended
`#print axioms` for all 50 declarations (and for a ten-theorem representative sweep) and
was checked with Lean 4.37.1 (exit 0). Every dependency is a subset of
`[propext, Classical.choice, Quot.sound]`: 18 theorems depend only on `propext`, 4 on
`[propext, Classical.choice]`, 1 on `[propext, Quot.sound]`, and 27 on all three; none
depends on `sorryAx` or any nonstandard axiom. Representative results:

| Theorem | Axioms reported |
| --- | --- |
| `assocLookup_none_of_forall` | `[propext]` |
| `tls_name_tables_known` | `[propext, Classical.choice, Quot.sound]` |
| `sql_table_row_matches_cases` | `[propext, Classical.choice, Quot.sound]` |
| `sqldriver_rows_next_and_next_row_laws` | `[propext, Classical.choice, Quot.sound]` |
| `dwarf_array_enum_struct_func_strings` | `[propext, Classical.choice, Quot.sound]` |
| `rpprof_profile_add_remove_laws` | `[propext]` |
| `rtrace_format_literal_and_single_spec` | `[propext, Quot.sound]` |
| `netip_addr_byte_views_laws` | `[propext, Classical.choice]` |
| `sync3x_rwlock_poison_syncview_lazy_laws` | `[propext, Classical.choice, Quot.sound]` |
| `time_ext_transition_index_laws` | `[propext, Classical.choice]` |

All 50 theorem names were included in the temporary `#print axioms` sweep; no
`sorryAx`, `Admitted`, or user-declared axiom appeared.

## Existing coverage checked first

The following existing models and ledgers were inspected so that this file adds
uncovered pure families instead of repeating already-proved laws:

- `ProofLedgerTLS.md` / `StdlibTLS.lean` (34+ TLS contracts plus section 8/9):
  record header, nonce, HKDF label bytes, handshake framing, `tls_next_message`,
  CertificateVerify/Finished/time/export checks, `tls_int_in_list` /
  `tls_int_lists_intersect`, alert/error classification, X.509/DER/name-constraint/
  IDNA helpers. `ProofLedgerTLSSQLUnicodeMore.md` / `StdlibTLSSQLUnicodeMore.lean`
  already covers `tls_version_name`, `tls_cipher_suite_name`, cipher-suite tables,
  signature-scheme predicates/hash/cert-algorithm/key-matching tables, the TLS 1.3
  version gate and `tls_u16`/`tls_u24` bounds/roundtrip. This file does **not**
  re-prove those; it adds the curve/client-auth/QUIC-level/alert string tables and
  fallbacks, certificate-verification error helpers, and `tls_option_present`.
- `ProofLedgerPlatformNetSync.md` / `StdlibPlatformNetSync.lean` (1009 theorems):
  net flags/service ports/errors/host-port/MAC/CIDR/masks/buffers; netconn family
  matching, resolve-host, seconds-ceil, keepalive configured/legacy, TCP-read/UDP-write
  outcomes; netip port/bits text, hex groups, prefix from/bits/single-IP, AddrPort
  compare, v4-in-v6, raw formatting, zone split, zero counts; sync3x cell helpers,
  RwLock gate/acquire/try/downgrade, reentrant locks, Once/OnceLock, PoisonCell clear,
  oneshot/MPSC state; SQL tokenizer/parser value, registry, connection timing, type
  names, nullable scans, convert-assign, row scan states; sqldriver converters,
  conn check, stmt input count, next-result-set, isolation and column-type helpers.
- `ProofLedgerNetOsDebugMore.md` / `StdlibNetOsDebugMore.lean`: net host:port joining,
  address/zone formatting, loopback/multicast/global classification, raw unmap, compare;
  netconn parse/zero address/socket-info/close state; osx seek constants/mode bits/
  valid path/root path/close/chown errors; slog group rendering/handler attrs/prefix/
  valuer resolve/default options; dwarf attr/tag/class tables, safe LEB wrappers, path
  join.
- `ProofLedgerDebugPlatformMore.md` / `StdlibDebugPlatformMore.lean`: rpprof label
  sorting/merge/upsert/search/protobuf varint/uint/bytes/packed/value-type/sample/intern
  laws and profile-count branches; rtrace state/recorder/emit/task/region/trace-lines/
  flight-recorder laws; context, threadx, sync3x poison/OnceLock/MPSC iterator, sync
  wrappers; command_line/flagmore/logging/winffi slices.
- `ProofLedgerDebugFormats.md` / `StdlibDebugFormats.lean`: DWARF ULEB/SLEB decode,
  NUL string scan, unit header admission, `dwarf_new`, form class, line-program VM,
  abbreviation lookup, form prefix sizes, CIE/FDE ranges/pubnames/string offsets,
  plus ELF/PE/Mach-O/Plan 9/zig debug formats.
- `ProofLedgerPlatformFS.md` / `StdlibPlatformFS.lean`: time_ext locations/months/ISO
  weeks/rounding/truncation/Unix nanos/parse-error text/padding/tz abbreviation/
  match-at/offset text/u32/i32 + transition-offset examples, TZif parser and layout
  lex/parse; osx hostname/home/cache/config/env expansion/error predicates/signal
  strings/temp names; slog levels/values/attrs/group/context prefix/JSON escaping/
  record/line rendering/handlers/level marshalling/accessors/replace-attr; flagmore,
  logging, user, winffi.
- `ProofLedgerNetPath.md` and `ProofLedgerPlatformNetPathMore.md`: netip dotted-quad
  parse/format, generic prefix mask/containment/overlap, abstract next/prev, IPv6
  group algebra/hex/expansion/mask bytes; binary Addr/Prefix/AddrPort marshalling;
  neturl/pathx/mime; netconn send-all/raw-loop; time_ext floor-div/i64 reader/binary
  time encoding; user text parsing.
- `ProofLedgerPlatformSmallMore.md`, `ProofLedgerPlatformSyncMore.md`,
  `ProofLedgerTimeNetTextMore.md`, `ProofLedgerPlatformNetPathMore.md`: platform
  signal/pty/atomic/context/user/flagx/netfile/netif; sync3x gate/try/accessor/
  TryLock; timeepoch/fmt2x/jsonrpc/thread and time_ext floor/i64/binary helpers.
  None of these models the newly claimed pure families below.

## Source under proof

All paths are relative to the repository root. Ranges are source line spans.

### `stdlib/ext/tls/tls.x` (4379 lines)
- `tls_curve_id_string` (4168-4175), `tls_signature_scheme_string` (4176-4189),
  `tls_client_auth_type_string` (4190-4198), `tls_quic_encryption_level_string`
  (4199-4206): exact named values and parenthesised decimal fallbacks.
- `tls_alert_error_error` (4207-4244): 34-entry alert text table and
  `tls: alert(<n>)` fallback.
- `tls_record_header_error_error` (4245-4248), `tls_ech_rejection_error_error`
  (4249-4260), `tls_certificate_verification_error` (4261-4264),
  `tls_certificate_verification_error_error` (4265-4268),
  `tls_certificate_verification_error_unwrap` (4269-4277): error text/kind/unwrap
  helpers; `TlsCertificateVerificationError` record (4256).
- `tls_option_present` (705-712); client-auth constants (106-110) and QUIC
  encryption-level constants (114-117).

### `stdlib/ext/database/sql.x` (2135 lines)
- `sql_value_equal` (225-261): structural cross int/float semantics used by row
  matching.
- `sql_named` (380-385), `sql_result_last_insert_id` (386-389),
  `sql_result_rows_affected` (390-393): record construction/projection.
- `sql_clone_row` (679-688), `sql_clone_rows` (689-698), `sql_clone_tables`
  (699-715): copy loops over rows/tables.
- `sql_table_row_matches` (748-753): negative-column true, out-of-range false,
  otherwise value equality.
- `sql_parser_peek` (555-561), `sql_parser_next` (562-569),
  `sql_parser_at_keyword`/`take_keyword`/`expect_keyword` (570-590),
  `sql_parser_at_symbol`/`take_symbol`/`expect_symbol` (591-610),
  `sql_parser_ident` (611-619): parser guards and error messages.
- `sql_tx_temp` (1554-1557): temporary DB construction from a transaction.

### `stdlib/ext/database/sqldriver.x` (649 lines)
- `sqldriver_error` (200-203), `sqldriver_err_skip` (204-207),
  `sqldriver_err_bad_conn` (208-211), `sqldriver_err_remove_argument` (212-215),
  `sqldriver_mem_driver` (232-235), `sqldriver_conn_check` (259-265),
  `sqldriver_conn_prepare` (271-279).
- `sqldriver_rows_columns` (433-436), `sqldriver_rows_close` (437-443),
  `sqldriver_rows_next` (444-457), `sqldriver_rows_next_row` (458-464),
  `sqldriver_rows_scan_column` (465-479); delegated SQL rows/scan behavior from
  `sql.x` `sql_rows_columns` (394-399), `sql_rows_next` (401-408),
  `sql_rows_scan` (410-417), `sql_rows_close` (419-422).

### `stdlib/ext/debug/dwarf.x` (2584 lines)
- Records `DwarfCommonType` (499), `DwarfBasicType` (504), the nine basic wrapper
  records (511-546), `DwarfDotDotDotType` (547), `DwarfVoidType` (551),
  `DwarfUnsupportedType` (555), `DwarfPtrType` (560), `DwarfQualType` (565),
  `DwarfTypedefType` (571), `DwarfArrayType` (576), `DwarfEnumType` (588),
  `DwarfStructType` (604), `DwarfFuncType` (612), `DwarfType` (687).
- Accessors/projections `dwarf_common_type_common`/`size` (707-714),
  `dwarf_basic_type_basic`/`common`/`size`/`string` (715-731), wrapper helpers
  (732-883), `dwarf_unspecified_type_string` (880-884),
  `dwarf_dot_dot_dot_type_string` (893-897), `dwarf_void_type_string` (906-910),
  `dwarf_unsupported_type_string` (919-923), pointer/qual/typedef/array/enum/struct/
  func accessors and string formatters (924-1020), `dwarf_type_common`/`size`/`string`
  (1797-1809).
- Error constructors `dwarf_data_error` (64-67) and `dwarf_err_unknown_pc` (1472-1475).

### `stdlib/ext/debug/rpprof.x` (738 lines)
- `GoPprofProfile`/`GoPprofProfileEntry`/`GoPprofState` records (44-73);
  `rpprof_state_put` (584-587), `rpprof_state_set_cpu` (588-594),
  `rpprof_new_profile` (595-606), `rpprof_lookup` (607-610),
  `rpprof_profile_name` (627-630), `rpprof_profile_add` (662-677),
  `rpprof_profile_remove` (678-691), `rpprof_start_cpu_profile` (692-703),
  `rpprof_stop_cpu_profile` (704-734).

### `stdlib/ext/debug/rtrace.x` (482 lines)
- `rtrace_next_id` (116-121), `rtrace_any_string` (215-218), `rtrace_format`
  (240-274), `rtrace_flight_recorder_enabled` (449-452),
  `rtrace_flight_recorder_count` (480-482); `GoTraceState` and
  `GoTraceFlightRecorder` records (62-90).

### `stdlib/platform/os/slog.x` (1026 lines)
- `slog_prefixed_attr` (405-411), `slog_discard_handler` (607-610),
  `slog_discard_handler_handle` (615-618), `slog_new_multi_handler` (619-634),
  `slog_text_handler_with_level` (1020-1023), `slog_json_handler_with_level`
  (1024-1026), `slog_logger_handler` (810-817), `slog_new_log_logger` (926-933),
  `slog_record_source` (818-821), `slog_level_level` (713-716); records
  `SlogValue`/`SlogAttr`/`SlogRecord`/`SlogLogger`/handlers (34-101).

### `stdlib/platform/os/osx.x` (1268 lines)
- `osx_root_name` (387-393), `osx_root_is_closed` (405-409),
  `osx_root_ensure_open` (410-418), `osx_file_name` (1156-1160),
  `osx_file_stat` (1098-1104), `osx_file_chmod` (1105-1112),
  `osx_process_state_system_time` (1208-1212), `osx_process_state_user_time`
  (1213-1217), `osx_process_state_sys_usage` (1218-1230),
  `osx_signal_state_store` (1231-1235), `osx_signal_stop` (1248-1253),
  `osx_notify_context` (1254-1268); `Root` (26), `SignalHandlerState` (1224).

### `stdlib/platform/net/net.x` (1522 lines)
- Error predicate stubs: `net_addr_error_temporary`/`timeout` (208-215),
  `net_dns_error_temporary`/`timeout` (228-235),
  `net_dns_config_error_temporary`/`timeout`/`unwrap` (245-256),
  `net_op_error_temporary`/`timeout`/`unwrap` (268-279),
  `net_parse_error_temporary`/`timeout` (284-291),
  `net_invalid_addr_error_temporary`/`timeout` (296-303),
  `net_unknown_network_error_temporary`/`timeout` (308-315).
- Address constants `net_ipv4_zero`/`bcast`/`allsys`/`allrouter` (642-657),
  `net_ipv6_zero`/`unspecified`/`loopback`/`linklocal_allnodes`/
  `linklocal_allrouters`/`interfacelocal_allnodes` (658-683).
- Wrappers `net_udp_addr_from_addr_port` (817-820),
  `net_ip_addr_network` (786-789), `net_tcp_addr_network` (797-800),
  `net_udp_addr_network` (805-808), `net_hardware_addr_string` (771-776),
  `net_unix_addr_string` (782-785), `net_ip_append_text` (346-349),
  `net_ip_marshal_text` (350-353), `net_ip_unmarshal_text` (354-357),
  `net_digit_char` (766-770), `net_err_closed` (1412-1415),
  `net_err_write_to_connected` (1416-1426), `net_dialer_new` (1375-1378).

### `stdlib/platform/net/netip.x` (1169 lines)
- `NetipAddrRaw` (15-20), `NetipPrefix` (22-26); `netip_is_v4_in6_raw`
  (248-257), `netip_raw_bit_length` (336-341), exported wrappers
  `netip_addr_is_valid` (445-448), `is4_in6` (449-452), `is4` (453-457),
  `is6` (458-462), `bit_length` (463-466), `zone` (471-474), `with_zone`
  (475-481); `netip_addr_as4` (496-515), `as16` (516-532), `as_slice` (533-538);
  `netip_addr_from4` (740-745), `from16` (746-751), `from_slice` (752-757).
- Prefix validity/string/appends `netip_prefix_is_valid` (822-827),
  `netip_prefix_string` (907-911), `netip_prefix_append_to` (912-918),
  `netip_prefix_append_text` (919-922), `netip_prefix_marshal_text` (923-927);
  address text appends `netip_addr_append_to` (699-706), `append_text` (707-710),
  `marshal_text` (711-716); AddrPort appends `netip_addr_port_append_to`
  (1042-1049), `append_text` (1050-1053), `marshal_text` (1054-1059).

### `stdlib/platform/net/netconn.x` (962 lines)
- Error constructors `netconn_closed_error` (22-25), `netconn_invalid` (26-29),
  `netconn_write_to_connected_error` (30-42); raw-connection helpers
  `netconn_raw_conn_fd` (75-78), `netconn_raw_conn_control` (79-84),
  `netconn_raw_conn_new` (113-116); `NetfinalRawConn` (69).
- Address info/conversions `netconn_ip_from_info` (211-221),
  `netconn_ip_addr_from_info` (230-233), `netconn_socket_address_to_udp`
  (350-353), `netconn_udp_to_socket_address` (354-359); TCP projections
  `netconn_tcp_conn_local_addr` (461-464), `remote_addr` (465-468),
  `multipath_tcp` (469-472), `syscall_conn` (473-476);
  `NetfinalTCPConn` (432).

### `stdlib/platform/sync/sync3x.x` (743 lines)
- Mutex/guard helpers: `sync3x_mutex_new` (153-158), `mutexguard_get` (182-185),
  `mutexguard_map` (186-190), `mutexguard_filter_map` (191-200),
  `mappedmutexguard_get` (201-202), `mutex_get_mut` (203), `mutex_get_cloned`
  (204-205), `mutex_set` (206-210), `mutex_replace` (211-217),
  `mutex_into_inner` (218), `mutex_data_ptr` (219), `mutex_is_poisoned`
  (220-221), `mutex_with_mut` (227-233).
- RwLock helpers: `rwlock_new` (234-242), `get_mut` (424), `get_cloned`
  (425-426), `set` (427-431), `replace` (432-438), `into_inner` (439),
  `data_ptr` (440), `is_poisoned` (441-442), `with` (448-451),
  `with_mut` (452-458).
- Poison/SyncView/LazyLock: `poisonerror_new` (493-496), `get_ref`/`get_mut`/
  `into_inner` (497-500); `lazylock_get_mut` (505-509), `into_inner`
  (510-513); `syncview_new` (613-617), `from_mut`/`from_pin_mut` (618-619),
  `into_inner`/`as_pin_ref` (620-621), `as_pin_mut` (622-625).
- MPSC sender/receiver accessors: `mpsc_sender_len` (716), `capacity` (717),
  `is_empty` (718), `is_full` (719), `is_disconnected` (720-721),
  `mpsc_receiver_same_channel` (722-725). Records (35-136).

### `stdlib/platform/time/time_ext.x` (1671 lines)
- `TimeLocation` (40-49); `time_ext_fixed_zone` (67-70), `time_ext_utc_location`
  (93-96), `time_ext_datetime_location` (174-177), `time_ext_clock` (182-185),
  `time_ext_datetime_fields` (186-189); `ParseError` (484), `time_ext_parse_error_new`
  (492-500); `time_ext_datetime_marshal_text` (508-511),
  `time_ext_datetime_append_text` (512-516), `time_ext_datetime_marshal_json`
  (525-528); `time_ext_location_transition_index` (721-736),
  `time_ext_location_offset_at` (737-744), `time_ext_location_is_dst_at`
  (745-752), `time_ext_location_name_at` (753-766),
  `time_ext_datetime_zone_offset` (767-778), `time_ext_datetime_zone_name`
  (779-790), `time_ext_datetime_isdst` (812-821).

## Model conventions and assumptions

- **Shared representations.** `Str := List Nat` and `Bytes := List Nat` are
  character/byte code lists. `lit` maps an ASCII `String` literal to its `Nat`
  codes. `natStr` renders natural numbers with `Nat.toDigits 10`, and `intStr`
  renders signed integers with a leading `-` for negatives. `ErrM` is
  `{ kind : ErrKindM, message : Str }`; `ResM α` has `.ok value` / `.err error`.
  All concrete `decide` facts are ordinary kernel reduction (no `native_decide`).
- **Generic helpers.** `assocLookup` performs first-match association-list lookup
  over `Int` keys; `tableName` formats a table hit or `pre ++ intStr v ++ ")"`.
  `listCopy` is the structural copy matching mutable append loops in SQL/slog.
  `strMapGet` / `strMapPut` model the string-keyed profile map as an association
  list with first-match replacement. These helpers are counted among the 50
  theorems and are listed explicitly.
- **TLS.** Name functions are modelled as table lookups over exact source values
  (curve IDs 23/24/25/29; ten signature schemes 0x0401..0x0807; client-auth 0..4;
  QUIC levels 0..3; 34 alert codes). Fallback theorems require the argument to
  be distinct from every table key (`∀ kv ∈ table, kv.1 ≠ v`) and produce the
  exact source fallback prefix plus `intStr v` and `)`. Error helpers are pure
  `ErrM`/`Str` projections; `tls_option_present` is `some ↦ true`, `none ↦ false`.
- **SQL.** `SqlValM` mirrors the six-value choice; `sqlValueEqualM` follows the
  source's structural cases and models float values with the shared `Int` float
  abstraction. `SqlResultM`/`SqlNamedM`/`SqlTableM`/`SqlTxM`/`SqlDbM` keep only
  fields used by the claimed helpers. `sqlTableRowMatchesM` uses
  `whereCol < 0` / `row.length ≤ whereCol` guards and `row[whereCol.toNat]?`,
  with the model statement using an explicit index `i` and `index = i`. Parser
  models keep token/index state; keyword comparison uses ASCII lowercase
  (`asciiLowerM`), symbol comparison is exact, and error messages are exact
  `sql: expected ...` strings. `sqlClone*` structural recursion matches the
  copy loops. `sqlTxTemp` copies transaction tables and metadata with
  `maxOpenConns = maxIdleConns = 1`, `closed = false`.
- **sqldriver.** Error constructors are `invalidInput` records with exact source
  messages. `DriverMemM`/`DriverConnM`/`DriverStmtM` and `SqlRowsStateM` carry
  only observable pure state. `sqldriverConnPrepare` delegates to
  `sqldriverConnCheck` and returns `ok {query, closed := false}`. Row helpers use
  a local `SqlRowsStateM` model of `sql_rows_*` (columns/data/cursor/closed/
  hasError/errorMessage/rowsAffected); `sqlRowsScanModel` returns
  `rows.data.getD (cursor-1) []` on success (well-defined in the valid range)
  and exact error messages otherwise. `sqldriverRowsNext` advances via
  `sqlRowsNextModel` and then scans; errors keep the advanced state. Scan-column
  guards use the exact `driver: column index out of range` message and
  `driver: scan column failed` fallback for the impossible non-range lookup.
- **DWARF.** `DwarfCommonM`/`DwarfBasicM` mirror `byte_size`/`name` plus bit
  fields. The nine basic wrappers share a `BasicWrapperM` and kind;
  `basicWrapperFallback` enumerates all nine source fallback strings
  (`addr`, `bool`, `char`, `complex`, `float`, `int`, `uchar`, `uint`,
  `unspecified`). Pointer/qual/typedef/array/enum/struct/func/void/dotdotdot/
  unsupported string formatters follow the source precedence: common name first,
  then alternate name where present (`enum`/`struct`), then fixed fallback.
  Array fallback uses `"[" ++ intStr count ++ "]" ++ intStr typeRef`.
  `DwarfTypeM` projections mirror `dwarf_type_common`/`size`/`string`.
  Error constructors use `invalidData` (`dwarf_data_error`) and `invalidInput`
  (`dwarf_err_unknown_pc`).
- **rpprof.** Profile entries carry an abstract `key : Str` (the source computes
  it with `rpprof_value_key`; key concrete spellings are covered in
  `StdlibExtMop`), an abstract value tag and a stack list. `PprofStateM.profiles`
  is an association list; `pprofStatePut`/`pprofLookup` model map writes/reads.
  `pprofNewProfileStep` rejects empty and already-present names and otherwise
  creates `{name, builtin := [], entries := []}` and stores it. Profile add
  rejects built-ins and duplicate keys and appends an entry with
  `stack := [threadId, skip]`; remove recursively drops the first matching key.
  CPU start rejects active state with `alreadyExists` and otherwise records
  handle/start/wall; stop is a no-op when inactive and otherwise clears the CPU
  fields while returning a clamped nonnegative duration (`if now - start < 0 then
  0 else now - start`). Actual encoding/writing is abstracted.
- **rtrace.** `rtraceNextId` returns the old id and increments it. Recorder
  enabled/count accessors project fields/event length. `rtraceFormat` follows
  the source loop structurally: `%%` emits `%`; `%v/%s/%d/%f` consume one
  rendered argument or emit `%!<spec>` when none remains; an unknown `%x`
  emits `%` and re-processes `x`; trailing `%` emits `%`; other characters are
  copied. `rtrace_any_string` is abstracted to the already-rendered argument
  string.
- **slog.** `SlogAttrM`/`SlogRecordM`/handlers/logger keep the fields needed by
  the claimed helpers (`SlogValueM` carries kind/text/int/bool; float/valuer
  fields are omitted). `slogPrefixedAttr` returns the attr unchanged for an
  empty prefix, else prepends `pfx ++ "."` to the key and preserves the value.
  Discard handler reports `discarded = 0` and handle always `ok ()`. New
  multi-handler copies both lists (`listCopy`). With-level helpers preserve
  writer/attrs/group prefix and set level. `slogLoggerHandler` builds a text
  handler from logger writer/min-level/attrs/prefix; `slogNewLogLogger` builds
  the inverse record with explicit level. Record source and level identity are
  pure projections.
- **osx.** `RootM` is `{name, closed}`; `osxRootEnsureOpen` returns the exact
  `invalidState` message `osx.<op>: root is closed` when closed and `ok ()`
  otherwise. `osxFileName` always returns `[]`; file stat/chmod unsupported
  `ErrM` values are modelled with their exact `unsupported` messages. Process
  state system/user time stubs return `0`; `sys_usage` is the identity.
  `SignalStateM` is `{enabled, watched}`; store replaces fields, stop sets
  `false`/`[]`, and `osxNotifyContext` returns the original context (modelled as
  a `Nat` handle) with `enabled = true` and `watched = signals.map toCode`,
  where `toCode` abstracts `signal.code`.
- **net.** Error predicate models return `false` for the source stubs
  (`addr`, config, op, parse, invalid-addr, unknown-network temporary/timeout),
  forward the DNS temporary/timeout flags, and return the error detail for
  config/op unwrap. `NetAddrM` pairs text/family for IP constants; `NetUdpAddrM`
  is `{ipText, port, zone}`. `netIpAddrNetworkM` returns `"ip"`, TCP/UDP
  network names return `"tcp"`/`"udp"`; hardware/unix strings project their
  text/name; IP text append/marshal/unmarshal use the text representation and
  pass `parse` through. `netDigitChar` indexes `"0123456789abcdef"` with `getD`
  default `0` (valid range 0..15). Error constructors carry exact kinds/messages;
  `NetDialerM` fixes the zeroed default record.
- **netip.** `RawM` mirrors `NetipAddrRaw {valid, is6, octets, zone}`; byte
  lists are assumed in 0..255. `netipV4In6RawM` checks `valid`, `is6`, ten zero
  bytes and `255,255` at bytes 10/11. `rawBitLengthM` is 0 invalid, 128 IPv6,
  32 IPv4. `as4`/`as16`/`as_slice` models follow source branches: invalid yields
  empty; v4-in-v6 `as4` takes `octets.drop 12`; v4 `as16` is ten zeros ++
  `[255,255]` ++ octets; invalid `as16` is 16 zeros; `as_slice` invalid empty
  else octets. `from4`/`from16` create valid raw addresses iff lengths are 4/16,
  else `netipInvalidRawM`; `from_slice` dispatches 4, then 16, else invalid.
  `with_zone` invalid → invalid raw, v4 → unchanged raw (zones ignored), v6 →
  same octets with new zone. `PrefixM` is `{raw, bits, valid}`; validity is
  `valid && 0 ≤ bits && bits ≤ rawBitLength(raw)`. Prefix/address/AddrPort text
  appends take the already-formatted text or `fmt : RawM → Str` callback (the
  raw formatter is covered in `StdlibNetOsDebugMore`/`StdlibPlatformNetSync`),
  and prove invalid/no-op/empty-marshal versus valid append/string laws.
- **netconn.** Error models preserve exact kinds/messages. `RawConnM` carries
  fd/networkName/closed; `new` sets closed false; `control` returns the closed
  error when closed and otherwise calls `hook fd`. Address models keep
  ipText/port; UDP conversion sets `zone = []` and UDP→socket drops zone;
  `ip_addr_from_info` is a zero-zone wrapper over the abstract `ip_from_info`
  result. TCP projections return stored fields; `syscall_conn` copies fd,
  network name and closed flag.
- **sync3x.** Cell state is `List Nat` (`cellGetM` default 0, `cellSetM` replaces
  head/creates singleton), matching existing cell helper conventions. Mutex and
  RwLock records keep `cells` and `poison`; all get/set/replace/into-inner/
  data-ptr/is-poisoned/with-mut helpers are proved over these fields. Guard map
  produces a singleton cell; filter-map branches on the transform result.
  PoisonError stores value/message (`"poisoned"`); SyncView constructors create
  singleton cells and projections read them; LazyLock get-mut/into-inner return
  the option cell. MPSC sender/receiver accessors read queue/capacity/openFlag
  (`open` renamed to `openFlag` in the model) and same-channel compares queues.
  Hardware/thread/locking effects are abstracted.
- **time_ext.** `TimeLocationM` carries the eight source fields with `Nat`/`Int`/
  list/bool shapes; `DateTimeM` carries the eight civil/offset fields.
  Fixed/UTC/datetime-location constructors and clock/date projections are exact.
  `ParseErrorM` mirrors the five string fields. Text marshal/append/JSON helpers
  take `toIso : DateTimeM → Str` as an abstract model of `time.to_iso8601` and
  return bytes/character lists (`[34]` quotes JSON). `timeExtLastLEIndex` is the
  order-theoretic specification for `time_ext_location_transition_index`: the
  last index whose transition is `≤ t`, or none; laws prove emptiness/no-match,
  bound and witness extraction, and append behavior at the last element. Offset/
  dst/name-at helpers and datetime zone offset/name/isdst fallbacks are modeled
  from that specification; `timeExtLocationNameAt` takes `locString` as the
  abstract `time_ext_location_string` callback for its final fallback, and
  `getD` provides aligned-array defaults.

## Theorem list (50)

### Shared helpers (3)
- `assocLookup_none_of_forall`
- `tableName_fallback`
- `listCopy_eq_self`

### 1. TLS (`stdlib/ext/tls/tls.x`) — 6
- `tls_name_tables_known`
- `tls_name_table_fallbacks`
- `tls_alert_error_text_known`
- `tls_alert_error_text_fallback`
- `tls_error_helper_contracts`
- `tls_option_present_iff`

### 2. SQL (`stdlib/ext/database/sql.x`) — 4
- `sql_named_result_clone_laws`
- `sql_table_row_matches_cases`
- `sql_parser_expect_and_ident_laws`
- `sql_tx_temp_fields`

### 3. sqldriver (`stdlib/ext/database/sqldriver.x`) — 4
- `sqldriver_errors_mem_and_prepare_laws`
- `sqldriver_rows_columns_close_laws`
- `sqldriver_rows_next_and_next_row_laws`
- `sqldriver_rows_scan_column_laws`

### 4. DWARF (`stdlib/ext/debug/dwarf.x`) — 4
- `dwarf_common_basic_and_wrapper_laws`
- `dwarf_pointer_qual_typedef_strings`
- `dwarf_array_enum_struct_func_strings`
- `dwarf_type_accessors_and_error_constants`

### 5. rpprof (`stdlib/ext/debug/rpprof.x`) — 6 (including 1 map helper)
- `strMap_put_lookup_laws`
- `rpprof_state_put_lookup_laws`
- `rpprof_state_set_cpu_laws`
- `rpprof_new_profile_laws`
- `rpprof_profile_add_remove_laws`
- `rpprof_cpu_profile_state_laws`

### 6. rtrace (`stdlib/ext/debug/rtrace.x`) — 3
- `rtrace_next_id_and_accessor_laws`
- `rtrace_format_literal_and_single_spec`
- `rtrace_format_examples`

### 7. slog (`stdlib/platform/os/slog.x`) — 3
- `slog_prefixed_attr_laws`
- `slog_discard_multi_and_level_laws`
- `slog_logger_and_record_accessor_laws`

### 8. osx (`stdlib/platform/os/osx.x`) — 2
- `osx_root_and_file_laws`
- `osx_process_and_signal_state_laws`

### 9. net (`stdlib/platform/net/net.x`) — 3
- `net_error_predicate_and_constructor_laws`
- `net_ip_constant_laws`
- `net_address_wrapper_text_and_digit_laws`

### 10. netip (`stdlib/platform/net/netip.x`) — 4
- `netip_raw_bit_length_and_classification_laws`
- `netip_addr_byte_views_laws`
- `netip_addr_constructor_and_zone_laws`
- `netip_text_append_laws`

### 11. netconn (`stdlib/platform/net/netconn.x`) — 2
- `netconn_error_and_raw_conn_laws`
- `netconn_address_conversion_and_projection_laws`

### 12. sync3x (`stdlib/platform/sync/sync3x.x`) — 3
- `sync3x_mutex_accessor_and_guard_laws`
- `sync3x_rwlock_poison_syncview_lazy_laws`
- `sync3x_mpsc_accessor_laws`

### 13. time_ext (`stdlib/platform/time/time_ext.x`) — 3
- `time_ext_location_projection_parse_and_text_laws`
- `time_ext_transition_index_laws`
- `time_ext_location_at_and_datetime_zone_laws`

## Key laws proved

- **TLS name tables and fallbacks:** all 4 curve names, 10 signature-scheme names,
  5 client-auth names, 4 QUIC encryption-level names, and the representative/all
  alert texts reduce to their exact source strings. For any value absent from a
  table (hypothesis `∀ kv ∈ table, kv.1 ≠ v`), `tlsCurveIdString` yields
  `"CurveID(" ++ intStr v ++ ")"`, `tlsSignatureSchemeString` yields
  `"SignatureScheme(0x" ++ intStr v ++ ")"`, client-auth yields
  `"ClientAuthType(" ++ intStr v ++ ")"`, QUIC yields `"QUICEncryptionLevel(" ++
  intStr v ++ ")"`, and alerts yield `"tls: alert(" ++ intStr v ++ ")"`.
  Certificate verification error text/kind/unwrap, record-header prefix,
  ECH rejection text and option presence are fixed exactly.
- **SQL projections, clones and parser guards:** `sqlNamed` sets ordinal 0 and
  preserves name/value; result accessors wrap their fields in `ok`; all three
  clones are identity functions on their structural list representations.
  Row matching returns true for negative column, false when the column is out of
  range, and equality of the stored cell against the where value otherwise.
  Parser take/expect keyword/symbol advance the index on a match, keep it on
  failure and produce exact error messages; `expect` returns `ok ()` on success.
  `ident` advances and returns token text for `id`, otherwise errors without
  advancing. `sqlTxTemp` copies tables/last-insert-id and connection timing/
  driver fields with `closed = false` and max open/idle = 1.
- **sqldriver errors, prepare, rows and scan-column:** all error constructors
  have `invalidInput` kind and exact messages; `mem_driver` stores the name and
  `conn_prepare` returns the bad-connection error when closed or an open
  statement on success. Rows columns returns error/columns based on `hasError`;
  rows close sets `closed = true` while preserving columns/data/cursor.
  `rows_next` returns `ok none` unchanged when closed/error/at end, and on a
  valid open row returns `ok (some (data.getD cursor []))` with cursor
  incremented; `rows_next_row` reports the advanced boolean and updated state.
  `scan_column` propagates scan errors, returns the exact out-of-range error for
  negative or too-large indices, and returns `ok value` for an in-range cell.
- **DWARF type accessors and string formatting:** common/basic accessors return
  their record/fields, basic size follows `common.byte_size`, and basic/wrapper
  strings prefer the common name over the exact kind fallback (`basic`, `addr`,
  `bool`, `char`, `complex`, `float`, `int`, `uchar`, `uint`, `unspecified`).
  Pointer strings are `"*" ++ name` or `"*"`; qual/typedef use name or
  `"qual"`/`"typedef"`; array uses name or `"[" ++ count ++ "]" ++ typeRef`;
  enum/struct check common name then alternate name then
  `"enum"`/`"struct"`; func/void/dotdotdot/unsupported use name then fixed
  fallback. `DwarfType` projections, struct field projection and error
  kinds/messages are proved.
- **rpprof registry and CPU state:** map put lookup returns the inserted profile
  for its key and preserves other keys; state put preserves CPU fields/labels.
  New-profile rejects empty and existing names and on a fresh name yields
  `{name, builtin := [], entries := []}` stored and lookup-able. Profile add
  rejects built-ins and duplicate keys and otherwise appends an entry with
  stack `[threadId, skip]` and length `old + 1`; remove has no-op when key is
  absent, drops the head on match, and decreases length by one when a matching
  entry exists. CPU start rejects active state and sets handle/start/wall when
  inactive; stop is `none` when inactive and clears CPU fields while returning
  the clamped nonnegative duration and preserving profiles/labels.
- **rtrace ids and format:** next-id returns the old id and the successor, and
  successor is monotone; recorder enabled/count project fields. Format without
  `%` is the identity; a single `%v/%s/%d/%f` with an argument substitutes the
  argument and recurses on the rest, while without arguments emits
  `%!<spec>`; concrete examples cover `%%`, multiple substitutions, missing
  argument, unknown `%q`, trailing/literal text and plain strings.
- **slog handlers and projections:** prefixed attr is identity for empty prefix
  and prepends `prefix.` to the key otherwise; discard handler fields/handle;
  new multi-handler copies both handler lists exactly; with-level preserves
  writer/attrs/prefix and sets level; logger-to-handler and handler-to-logger
  projections preserve all four fields; record source and level identity are
  exact.
- **osx root/file/process/signal:** root name/closed project; ensure-open
  produces the exact `osx.<op>: root is closed` invalid-state error or `ok ()`;
  file name always empty and file stat/chmod unsupported errors have exact
  messages; process system/user times are zero and sys-usage is identity;
  signal state store replaces fields, stop clears, and notify-context preserves
  the context handle while enabling state and mapping signals to codes.
- **net error/address/text helpers:** all error predicate stubs are false except
  DNS flags which are forwarded; config/op unwrap returns detail; closed/write
  connected errors and zeroed dialer fields are exact. Ten IP constants have
  exact text/family (with v6 zero equal unspecified). Address wrappers retain
  ip/port with empty zone, network names are `ip`/`tcp`/`udp`, hardware/unix
  strings project, IP append/marshal/unmarshal follow text/parse delegation, and
  digit characters 0/9/10/15 map to `0`/`9`/`a`/`f` codes.
- **netip bit lengths, byte views, constructors and text:** bit length is 0/128/
  32 for invalid/IPv6/IPv4 and wrappers project `valid`, `is6`, bit length and
  zone; byte views are empty/16 zero on invalid, v4 returns octets with 10-zero
  ++ 255,255 v6 expansion, v4-in-v6 `as4` extracts the four-byte tail and
  non-mapped v6 gives four zeros; from4/from16 require exact lengths and
  from_slice dispatches, with_zone ignores v4 zones, replaces v6 zones and
  invalidates invalid raws. Address/prefix/AddrPort text appends no-op/marshal
  empty on invalid or preserve/append exact formatted text on valid, with
  prefix strings formatted as `fmt raw ++ "/" ++ bits` and `invalid Prefix`
  fallback.
- **netconn errors/raw/addresses:** closed/invalid/write-connected error records
  are exact; raw-conn new fields and fd accessor; control returns closed error
  when closed and `hook fd` otherwise; socket-address↔UDP conversions keep ip/
  port and set/drop zone; ip-address-from-info has empty zone; TCP local/remote/
  multipath/syscall projections preserve fields.
- **sync3x accessors:** mutex/rwlock new/init, all get/set/replace/into-inner/
  data-ptr/is-poisoned/with(-mut) operations return exact cell/poison updates
  and action results; guard map/filter-map and mapped-guard readback; PoisonError
  value/message accessors; SyncView constructors/projections; LazyLock option
  cell readback; MPSC sender length/capacity/empty/full/disconnected and receiver
  same-channel equality/refl.
- **time_ext constructors, transition spec and zone lookups:** fixed/UTC/
  datetime-location constructors have exact fields/empty arrays; clock/date
  projections and parse-error field constructor; text marshal/append/JSON helper
  outputs with quote bytes; transition-index spec returns none iff all
  transitions exceed `t`, bounds/witnesses successful indices as the last `≤ t`
  transition, and append laws give `some xs.length` for a qualifying last
  element or fall back to the previous index; offset/dst/name-at helpers select
  base/initial fields when no transition matches and transition arrays when an
  index matches, and datetime zone offset/name/isdst delegate on `ok` and use
  the exact base/fallback/`false` values on error.

## Honest gaps and simplifications

- **TLS.** Table lookup models are faithful value maps but do not model the
  source's exact `if`-chain ordering or signed arithmetic-shift formatting for
  negative `Int`s; fallback theorems take a `∀ kv ∈ table` distinctness
  hypothesis rather than proving every alternative value distinct from the
  table. The `tls_alert_error_text_known` theorem checks 12 selected alert
  values (the other 22 are present in the table definition and reduce by the
  same mechanism, but are not individually named in the theorem statement).
  Extension builders/parsers, ECH internals, session state, key exchange,
  signing/certificate verification, network I/O and all runtime crypto remain
  outside this file and are partial in existing ledgers.
- **SQL.** Value equality's float branch uses the shared `Int` float abstraction
  (no IEEE NaN/Inf/cross-type precision semantics). Parser models hold token/
  index state only and omit argument/scanner state, tokenization, parse
  expression/table mutations, engine execution, transactions and error structs
  beyond message strings. Clone models use structural list copies; any aliasing
  of mutable arrays in the source is abstracted. `sqlTxTemp` models only field
  construction, not the lifetime/connection behavior of the temporary DB.
- **sqldriver.** Driver interfaces, database effects, statement execution and
  transaction commit/rollback state (whose source code has mutable inner-record
  copying) are not modeled here. Row transitions use the local `SqlRowsStateM`;
  `sql_rows_scan` success in the source indexes `data[cursor-1]`, while the
  model uses `getD` (equivalent in the in-range branch, default `[]` otherwise).
  The `next` path assumes the model's cursor increment and scan error state;
  no real driver or scan callback is executed. String-converter invalid UTF-8
  error paths are already abstracted in the existing sqldriver model.
- **DWARF.** The executable `dwarf_parse_abbrevs`, `dwarf_decode_field` and
  `dwarf_parse_entries` binary decoders and full `.debug_line`/`.debug_frame`
  VMs remain partial or absent from the Lean models (existing DebugFormats
  models cover LEB/form/line/Cie/FDE fragments only). Type wrappers are
  modeled uniformly by kind; bit offset/size fields are carried but only
  string/size/common projections are claimed. DwarfType construction from
  entries and section addition/parse_info_full are not modeled here.
- **rpprof.** `rpprof_value_key` spelling and concrete value tags are abstract;
  map order/serialization and duplicate-key first-match timing are modeled as
  association-list lookup, not Go map iteration or concurrent mutation. CPU
  profiling models only pure state transitions and clamped duration; it does
  not model the encoded profile bytes, writer I/O, wall clock/monotonic reads,
  gzip, heap wrapping, built-in profile registry contents, label context
  integration, or panic messages for malformed inputs. `rpprof_profile_add`
  rejects duplicate keys as `none` rather than modeling `_runtime_fail`; the
  source panic/abort effect is not modeled. `rpprof_new_profile` similarly
  models rejection as `none` without panic text/stack behavior.
- **rtrace.** `rtrace_format` takes already-rendered strings, abstracting
  `rtrace_any_string`'s type-dependent formatting; `%v/%s/%d/%f` all share the
  substitution path as in source; unknown-spec re-processing is modeled
  structurally. Clocks, durations, monotonicity, event recording state, trim
  eviction, task/region emission and file writes remain in the existing
  `StdlibDebugPlatformMore` model or are abstracted; `rtrace_format` examples
  cover representative cases, not the full Go fmt specification.
- **slog.** Handler writer I/O, context, timestamps, PC capture, source capture,
  JSON/text line rendering, real float/valuer resolution and synchronization are
  abstracted; `SlogValueM` omits float/valuer fields. `with_level` helpers only
  update the level field; discard handler is the empty sink. Replace-attr and
  multi-handler enabled/handle dispatch remain in existing ledgers.
- **osx.** Filesystem calls, root directory descriptors, path joining (existing
  `StdlibNetOsDebugMore` / `PlatformFS` models), signal watching/taking, process
  table and runtime hostname/environment are abstracted. Process system/user
  time are source stubs returning zero, not real OS stats. `osxNotifyContext`
  models only the state assignment and returns an abstract context; `signal.code`
  is an abstract `toCode` parameter and `signal.watch` side effects are omitted.
- **net.** `network.ip`/address types are abstracted to text/family pairs; the
  IP constant table does not model `IpAddress` internals or parse validation.
  Temporary/timeout predicates mirror the source stubs (mostly `false`) rather
  than any error-cause graph; error text formatting was already covered in
  `ProofLedgerPlatformNetSync`. `net_digit_char` model uses `getD` with default
  `0`, so it only claims valid indices 0..15, not runtime bounds failure for
  out-of-range values. `net_ip_unmarshal_text` delegates to an abstract parser;
  resolver/dialer/socket effects and actual IPv6 formatting remain elsewhere.
- **netip.** `RawM` is the decoded raw representation; `netip_decode` (which in
  source calls `netip_parse_text`) and `netip_to_ip`/`IpAddress` text
  re-encoding are abstracted, so these theorems state contracts on raw fields
  and formatter callbacks rather than round-tripping textual IPs. `as4`/`as16`
  assume octets satisfy the source byte-range/length expectations; the source
  loops use `_runtime_bytes_get & 255` and may append defaults beyond bounds,
  while model byte lists are assumed well-formed (length 4/16 in relevant
  cases). `PrefixM` validity uses the model `rawBitLengthM`; `getD` fallbacks
  for transition arrays are model-safe defaults; `unmarshal_binary`/text
  parse/prefix containment/compare and `string_expanded` remain in existing
  `NetPath`/`PlatformNetPathMore`/`NetOsDebugMore` coverage or are unmodeled.
  Address/prefix/AddrPort append/marshal models take already-formatted text or
  a `fmt` callback instead of re-running `netip_format_raw`; socket-address
  port integer range is assumed natural.
- **netconn.** Socket FFI, `netsock.*` address parsing, keepalive/deadline
  setting, listener/connection lifecycles, file wrapping, blocking and real
  connection state are abstracted or covered in earlier ledgers. Address
  conversions collapse `IpAddress`/`NetIP` to text, so identity beyond text and
  port is not claimed; `ip_addr_from_info` takes the output IP text instead of
  re-modeling `netconn_ip_from_info` (covered in `StdlibNetOsDebugMore`). Raw
  control hook is pure; actual fd operations are not.
- **sync3x.** All cell/queue/poison/option state is immutable value-level;
  locking, contention, poisoning causes, thread ids, blocking receives, channel
  sharing/aliasing and `LazyLock` force evaluation remain abstract or in
  existing ledgers. `MpscSenderM.openFlag` renames the source field `open`;
  capacity is a `Nat` and `queue.length` comparisons are modeled with `decide`
  rather than signed integer capacity edge cases. `RwLock.with` takes an
  abstract action returning `Unit`; only field/action equations are claimed.
- **time_ext.** Local/tzdata parsing, filesystem probing, real clocks/channels/
  timers/tickers and overflow behavior of civil conversions are not modeled.
  `timeExtLastLEIndex` captures the order-theoretic result of the binary-search
  `time_ext_location_transition_index` loop; the loop's fuel/termination and
  its equivalence to the spec on sorted transitions are argued, not stepwise
  extracted/proved. Offset/dst/name-at use the spec index and `getD` fallbacks,
  assuming transition/offset/dst/name arrays are aligned; `datetime_zone_offset/
  name/isdst` take the result `ResM Int` of `time_ext_datetime_unix_seconds`
  as a parameter instead of modeling the civil-to-Unix conversion error. Text
  helpers abstract `time.to_iso8601` and `bytes.from_string` (no UTF-8
  validation); `datetime_unmarshal_*`, binary/gob encoding, layout interpret/
  parse and `location_string` formatting remain in existing `PlatformFS`/
  `PlatformNetPathMore` models or are unmodeled. `time_ext_fixed_zone` etc.
  model only field/empty-list construction, not location transition behavior.
- **General.** Runtime FFI, GC/aliasing, allocation failure, integer overflow
  outside modeled domains, process panics/aborts (`_runtime_fail`), error stack
  traces, filesystem/network effects and concurrency are outside scope. No
  theorem depends on `sorryAx`, `Admitted`, custom axioms, `native_decide`,
  `List.set` or `split_ifs`.

## Source findings / quirks observed (not edited)

- `osx.x:1208-1217`: `osx_process_state_system_time` and `user_time` are stubs
  returning `time.nanoseconds(0)`; `sys_usage` (1218-1230) returns the status
  unchanged. The model preserves these quirks.
- `net.x:208-315`: almost all `*_temporary`/`*_timeout` error helpers are
  constant `false`; only DNS error temporary/timeout forward the flags. Config
  and op unwrap helpers return their `err` field directly.
- `rpprof.x:678-690`: profile removal scans left-to-right and removes only the
  first matching key via `lists.remove`; the model uses the same first-match
  rule and proves length/absence behavior. `rpprof_profile_add` computes
  `value_key`, rejects non-empty `builtin`, and rejects duplicate keys.
- `slog.x:607-618`: the discard handler stores `discarded = 0` and always
  returns `ok ()`; `slog_new_multi_handler` copies both handler lists.
- `sync3x.x:716-725`: sender emptiness/fullness are computed from
  `queue.length()` and capacity; receiver same-channel compares queue arrays
  by equality. `sync3x.x` uses field name `open`, which is a Lean keyword; the
  model field is named `openFlag` without changing the contract.
- `time_ext.x:721-735`: transition lookup is a binary search for the largest
  index with `transitions[index] <= unix_seconds`, returning `-1` when none.
  `time_ext_location_name_at` precedence is `initial_name`, then `name`, then
  `location_string(location)` for the no-transition branch.
- `dwarf.x:499-1020`: wrapper string fallbacks are fixed per kind; enum and
  struct formatters check common name before enum/struct name before
  `enum`/`struct`; array fallback concatenates bracketed count with decimal
  type reference.
