# Proof Ledger: StdlibNetOsDebugMore

**File:** `formal/XDesign/StdlibNetOsDebugMore.lean`
**Namespace:** `XDesign.Stdlib.NetOsDebugMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNetOsDebugMore.lean
```
**Check result:** exit 0, no errors, no warnings; output is empty. The file is standalone
(implicit core Init only) and `formal/XDesign.lean` was not modified.
**Checks:** 49 `theorem` declarations (43 contract theorems plus 6 helper lemmas); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, or `split_ifs`. `#print axioms` on a
sweep of all 49 declarations reports only subsets of `[propext, Classical.choice, Quot.sound]`:
1 axiom-free (`osx_seek_constants`), 16 only `[propext]`, 5 `[propext, Classical.choice]`,
1 `[propext, Quot.sound]`, and 26 all three; no `sorryAx` and no user axioms.
Representative checks: `net_join_host_port_no_colon` -> `[propext]`,
`netip_addr_port_string_v4` -> `[propext, Classical.choice, Quot.sound]`,
`netconn_zero_addr_fields` -> `[propext, Classical.choice, Quot.sound]`,
`dwarf_uleb_safe_ok` -> `[propext]`, `slog_value_resolve_one_step` -> `[propext]`.
Encoding: UTF-8 without BOM, LF line endings, trailing newline (1249 lines).

## Scope and overlap audit

This file targets six modules whose *uncovered* pure helpers were not modeled by the prior
ledgers:

- `stdlib/platform/net/net.x` (166 functions; 16 previously named)
- `stdlib/platform/net/netip.x` (106 functions; 14 previously named)
- `stdlib/platform/net/netconn.x` (91 functions; 2 previously named)
- `stdlib/platform/os/osx.x` (102 functions; 2 previously named)
- `stdlib/platform/os/slog.x` (118 functions; 7 previously named)
- `stdlib/ext/debug/dwarf.x` (133 functions; 21 previously named)

`stdlib/ext/debug/zigdebug2.x` is deliberately skipped: it is compat-zig territory already
covered by `ProofLedgerZigDebug*.md` / `ProofLedgerDebugFormats.md` sections. `zigdebug.x`
is likewise not revisited. No source file was modified.

Existing coverage audited before writing this file:

- `ProofLedgerPlatformNetSync.md`: `net.x` flags/error-text/port/MAC/CIDR/mask/buffer laws
  (73 theorems), `netconn.x` family matching, resolve-host, seconds-ceil, keepalive
  configured/legacy, address conversions and TCP-read/UDP-write outcome laws (27), and
  `netip.x` port-text, bits-text, hex-group, prefix from/bits/single-IP, `AddrPort`
  compare, v4-in-v6, raw formatting, zone split and zero-count helpers (36).
- `ProofLedgerNetPath.md`: `netip.x` IPv4 split/parse/format, abstract prefix
  containment/overlap and abstract next/prev (19), plus neturl/mime/command_line.
- `ProofLedgerPlatformFS.md`: `osx.x` dev-null, name character, env expansion, error
  predicates, signal strings, link/syscall error formatting, `same_file`, signal
  ignored/stop, temp-name (28), hostname/home/cache/config models in `TimeOsFull`;
  `slog.x` level rank/name/parse/enabled, value/attr equality, logger with/with_group,
  record/attr context prefixing, JSON escaping, text/JSON line rendering, discard/multi
  handlers, level text/JSON round trips, level-var unmarshal, replace-attr and accessors
  (49 plus `TimeOsFull` additions).
- `ProofLedgerDebugFormats.md`: `dwarf.x` ULEB/SLEB decode boundaries and examples, NUL
  string scan, unit-header admission, `dwarf_new` version/endian checks, form-class
  mapping, line-state reset/copy, seek clamp, signed line base and special-opcode
  arithmetic, plus CIE/FDE frame helpers (68), and zig debug/ELF/PE/Mach-O.
- `ProofLedgerExtMop.md`: Gowinnet (section 42) and other `ext` modules; no overlap with
  the functions claimed here. `ProofLedgerNet2.md` / `ProofLedgerNet2b.md` cover
  neturl/netdns/cookiejar/textproto/websocket/mail, not these functions.

The selected functions below are text/classification/state/table helpers not previously
claimed: host:port joining, address/zone and `AddrPort` formatting, loopback/multicast/
global-unicast classification consequences, raw unmap idempotence and private/global
interactions, address ordering tie-breaks, connection close/shutdown state, zero-address
and socket-info projection, OS constant/root/chown helpers, slog group/attr rendering and
handler composition, DWARF string tables, safe LEB wrappers, and path joining.

## Source under proof

- `stdlib/platform/net/net.x`:
  `net_join_host_port` (684-690), `net_unix_addr_network` (777-781),
  `net_ip_addr_string` (790-794), `net_tcp_addr_string` (801-803),
  `net_udp_addr_string` (809-811), `net_ip_multicast_scope_byte` (432-438),
  `net_ip_is_loopback` (394-408), `net_ip_is_multicast` (414-416),
  `net_ip_is_unspecified` (410-412), `net_ip_is_interface_local_multicast` (440-446),
  `net_ip_is_link_local_multicast` (448-454), `net_ip_is_global_unicast` (456-462),
  `net_ip_is_private` (418-423), `net_tcp_addr_from_addr_port` (813-819).
  Constant digits: `'0'=48`, `':'=58`, `'%'=37`, `'.'=46`, `'['=91`, `']'=93`.
- `stdlib/platform/net/netip.x`:
  `NetipAddrRaw` (15-20), `netip_is_v4_in6_raw` (248-256),
  `netip_format_v4` (258-260), `netip_format_v6_plain` (262-300),
  `netip_format_raw` (302-324), `netip_addr_raw_is_loopback` (342-354),
  `netip_addr_raw_is_unspecified` (356-366), `netip_addr_raw_is_multicast` (368-375),
  `netip_addr_raw_is_link_local_unicast` (377-385),
  `netip_addr_raw_is_link_local_multicast` (387-393),
  `netip_addr_raw_is_interface_local_multicast` (395-399),
  `netip_addr_raw_is_private` (401-419),
  `netip_addr_raw_is_global_unicast` (421-443), `netip_addr_unmap` (482-494),
  `netip_addr_compare` (539-561), `netip_addr_less` (563-565),
  `netip_addr_port_string` (1033-1040), `netip_hex_group` (80-93),
  `netip_parse_v4` (55-78, formatting counterpart), `netip_zeros` (32-40).
- `stdlib/platform/net/netconn.x`:
  `NetfinalKeepAliveConfig` (36-41), `netconn_keepalive_config_new/enable/idle/interval/count`
  (43-67), `netconn_ip_from_info` (211-221), `netconn_tcp_addr_from_info` (222-225),
  `netconn_udp_addr_from_info` (226-229), `netconn_zero_tcp_addr` (234-240),
  `netconn_zero_udp_addr` (241-247), `netconn_parse_host_port` (253-271),
  `netconn_tcp_conn_close` (490-496), `netconn_tcp_conn_close_read` (497-502),
  `netconn_tcp_conn_close_write` (503-508), `netconn_udp_conn_remote_addr` (777-783).
- `stdlib/platform/os/osx.x`:
  `OSX_SEEK_SET/CUR/END` (22-24), `Root` (26-29), `osx_root_close` (394-404),
  `osx_root_is_closed` (405-409), `osx_root_ensure_open` (410-417),
  `osx_root_path` (419-433), file-mode constants (900-914), open-flag constants
  (917-924), `osx_chown` (1051-1056), `osx_lchown` (1057-1062),
  `osx_file_chown` (1063-1068), `FoundProcess`/`osx_find_process` (1188-1202).
  Path validation helper: `stdlib/platform/io/iofs.x` `iofs_valid_path` (26-49).
- `stdlib/platform/os/slog.x`:
  `SlogValue`/`SlogAttr`/`SlogRecord`/`SlogLogger`/handler records (34-101),
  `slog_value_string/int64/...` and `slog_attr`/`slog_attr_string`
  (145-249), `slog_group_value` (524-533),
  `slog_text_handler_with_attrs/with_group` (555-579),
  `slog_json_handler_with_attrs/with_group` (581-605),
  `slog_multi_handler_with_attrs/with_group` (681-711),
  `slog_value_log_valuers`/`slog_value_resolve` (845-882),
  `slog_handler_options_default` (989-991), `slog_record_with_source` (822-830).
- `stdlib/ext/debug/dwarf.x`:
  `dwarf_decode_error_message` (703-705), `dwarf_attr_string` (1021-1144),
  `dwarf_tag_string` (1146-1217), `dwarf_class_string` (1219-1240),
  `dwarf_read_uleb128`/`dwarf_read_sleb128` (96-153),
  `dwarf_uleb_safe`/`dwarf_sleb_safe` (1458-1470), `dwarf_join_path` (1827-1832).

## Model conventions and assumptions

- **Shared representation.** `Str := List Nat` (character/byte codes, as in sibling
  ledgers). `lit "..."` maps a Lean string to its list of character codes. `octetAt bs i`
  is `(bs.getD i 0) % 256`, mirroring `_runtime_bytes_get(...) & 255` on in-range access.
  `natStr` is a fuel-bounded decimal renderer (`natStrAux 20`), exact for the small
  ports/bits/offsets used here. `allOf p xs` is list `all`. Errors are `ErrM` records with
  `ErrKindM` tags; successful/failing operations use `Option` or `Except ErrM`.
  `containsChar c s` is membership; `splitOnChar`, `lastCharOpt`, `zerosList` are
  structural list helpers.
- **net.x.** `netJoinHostPort` selects `[host]:port` when `containsChar 58 host` and
  `host:port` otherwise. `netIpAddrText ip zone` appends `%zone` to the abstract IP text
  exactly when `zone ≠ []`. `netTcpAddrStringM` applies `netJoinHostPort` to
  `natStr port`. `loopbackOctets` inspects 4-byte octets (`octetAt 0 == 127`) or 16-byte
  octets (`take 15` all zero and last byte 1); `multicastOctets` uses `224..239` for IPv4
  and first byte 255 for IPv6; `interfaceLocalMulticast isV4 bs` uses the source's
  `224.0.0.0/24` IPv4 rule and `multicast ∧ scope == 1` IPv6 rule. `globalUnicastModel`
  and `privateOctets` mirror the four-exclusion and private-prefix rules. Octet lists are
  assumed to have the lengths the source family predicates require; out-of-range reads
  default to 0 rather than panicking.
- **netip.x.** `RawM` is `{ valid, is6, octets, zone }`; `isV4In6Raw` requires valid,
  IPv6, `take 10` all zero, and octets 10/11 equal 255. `rawUnmap` rewrites such a raw to
  `{valid:=true, is6:=false, octets:=tail4, zone:=[]}` and leaves other raws unchanged.
  `netipFormatRawM` mirrors `netip_format_raw`: invalid -> `"invalid IP"`; IPv4 -> decimal
  octets; IPv6 -> `"::ffff:"` + dotted tail for v4-in-v6 raw, else longest-zero-run hex
  compression (ties keep the first run; runs of length `< 2` are not compressed); zone is
  appended with `%` only in the IPv6 branch. `netipAddrPortString` emits
  `addr:port` for valid IPv4 and `[addr]:port` for valid IPv6 (bracketing the zone as
  well), and `"invalid AddrPort"` for invalid raw. `rawLoopback`, `rawUnspecified`,
  `rawMulticast`, `rawLinkLocalUnicast`, `rawInterfaceLocalMulticast`,
  `rawLinkLocalMulticast`, `rawPrivate`, and `rawGlobalUnicast` follow the source branch
  order; private/global first normalize through `rawUnmap`, and global IPv4 additionally
  rejects `0.0.0.0` and `255.255.255.255`. `netipAddrCompare` compares raw bit length
  (0 invalid, 32 IPv4, 128 IPv6), then octets lexicographically, then zones only when
  `is6` is true (source ignores IPv4 zones).
- **netconn.x.** `parseHostPortM split lookup netName address` models
  `netconn_parse_host_port` as composition: empty address -> `none`, else split host/port
  then look up the port string. `split` and `lookup` are parameters, abstracting
  `net.split_host_port` and `net.lookup_port` (already modeled in `PlatformNetSync`).
  `AddrM` carries `ipText/ipIs6/port/zone`; `zeroAddrM family6` returns `::`/IPv6 or
  `0.0.0.0`/IPv4 with port 0 and empty zone. `ipFromInfoM parse info` returns the parsed
  IP if `parse info.host` succeeds, otherwise constructs an address from
  `info.host` and family code (`2` -> IPv4, else IPv6). `ConnStateM` models the mutable
  closed cell as `closed : Bool`; `tcpCloseStep` sets `closed := true` and calls an
  abstract `closeFd`, returning `invalid_state` with message `"use of closed network
  connection"` when already closed. `tcpShutdownStep` guards closed and forwards
  shutdown code `0` (`close_read`) or `1` (`close_write`). `udpRemoteAddrM` returns
  `zeroAddrM (containsChar 54 networkName)` when disconnected and `conn.remote` when
  connected.
- **osx.x.** Constants are `Nat` definitions copied from source. `validPathM` mirrors
  `iofs_valid_path`: empty false, `"."` true, leading/trailing `/` false, and every
  `/`-split segment must be nonempty and not `"."`/`".."`. `RootM` is
  `{name, closed}`; `osxRootPathM root name sep` checks closed before path validity,
  returns `root.name` for `"."`, and otherwise joins with an explicit separator `sep`
  (the source's `path.join` platform-selection is abstracted). `rootCloseStep` models the
  first/second close transition and its `invalid_state` message. `osxChownErrM` /
  `osxLchownErrM` / `osxFileChownErrM` model the unsupported-platform error mapping for
  `chown`, `lchown`, and `file.chown`.
- **slog.x.** `SlogValueM` models `kind`, `text`, integer `ival`, boolean `bval`, and
  `valuer : Option Nat` (a resolver tag; the function-valued valuer is abstracted, and
  float metadata is not needed by the claimed laws). `SlogAttrM` is `{key, value}`;
  `slogAttrStringM` renders `key=value.text`. `renderAttrList` joins attr strings with a
  single space; `slogGroupValueM` sets kind `"group"`, text to that rendering, and fixed
  zero/`false`/`none` metadata. `SlogHandlerM` models the identical text/JSON handler
  field layout `{writer, level, attrs, groupPrefix}`; `handlerWithAttrsM` appends attrs
  after existing handler attrs, and `handlerWithGroupM` returns the handler unchanged
  for an empty name, uses `name` when there was no old prefix, and otherwise
  `old ++ "." ++ name`. `SlogMultiHandlerM` maps those helpers over text/JSON handler
  lists. `slogValueResolveFuel resolve f v` models the up-to-10-step resolver loop:
  `none` valuer returns immediately, `some tag` calls `resolve tag` with one less fuel.
  `SlogHandlerOptionsM` records `addSource`, `level`, and abstract `replaceAttr`.
- **dwarf.x.** `dwarfAttrTable` transcribes all 121 `(value, name)` entries of
  `dwarf_attr_string` (source lines 1021-1144) and `dwarfTagTable` all 69 entries of
  `dwarf_tag_string` (1146-1217); `dwarfClassTable` transcribes the reachable
  `dwarf_class_string` entries `{0,2,4,6,8,10,12,14,16,18}`. Lookup is linear assoc-list
  search; fallbacks render `Attr(n)`, `Tag(n)`, `Class(n)` using `natStr`. `DwarfLebM`
  is `{value : Int, next : Int}`; `ulebSafeM`/`slebSafeM` pass `(dec data pos)` through
  when it returns `some l` and return the sentinel `{value := 0, next := -1}` on
  `none`, mirroring `dwarf_uleb_safe`/`dwarf_sleb_safe` (the actual ULEB/SLEB decoder is
  an abstract parameter here; decode bounds are proved in `ProofLedgerDebugFormats.md`).
  `dwarfJoinPathM` mirrors `dwarf_join_path`: empty directory or empty name returns the
  name, absolute names (`/` or `\`) return the name, trailing `/` directory joins
  directly, otherwise a `/` separator is inserted.

## Theorem list (49)

**Shared helper lemmas (6):** `allOf_eq_true_iff`, `bool_and_left`,
`bool_and_right`, `bool_not_true`, `lexCompare_self`,
`slogValueResolveFuel_no_valuer`.

**net.x — host:port and address/classification helpers (6):**
`net_join_host_port_no_colon`, `net_join_host_port_colon`,
`net_join_host_port_examples`, `net_ip_addr_text_zone`,
`net_ip_loopback_v4_iff`, `net_ip_interface_local_multicast_implies_multicast`.

**netip.x — formatting, unmap/classification and ordering (12):**
`netip_unmap_idempotent`, `netip_addr_port_string_v4`,
`netip_addr_port_string_v6`, `netip_addr_port_string_examples`,
`netip_unspecified_iff`, `netip_loopback_v6_iff`,
`netip_interface_local_multicast_implies_multicast`,
`netip_private_unmap_invariant`, `netip_global_unicast_excludes`,
`netip_addr_compare_v4_before_v6`, `netip_addr_compare_v4_zone_ignored`,
`netip_addr_compare_v6_zone`.

**netconn.x — parse, zero address, socket-info and connection state (6):**
`netconn_parse_host_port_success`, `netconn_zero_addr_fields`,
`netconn_ip_from_info_parsed`, `netconn_tcp_close_twice`,
`netconn_tcp_close_read_write_codes`, `netconn_udp_remote_disconnected`.

**osx.x — constants, valid paths, rooted paths and error mapping (7):**
`osx_seek_constants`, `osx_mode_type_bits`, `osx_valid_path_examples`,
`osx_root_path_closed`, `osx_root_path_join`, `osx_root_close_twice`,
`osx_chown_errors`.

**slog.x — attr/group formatting, handler composition and resolution (5):**
`slog_group_value_render`, `slog_handler_with_attrs_append`,
`slog_handler_with_group_prefix`, `slog_value_resolve_one_step`,
`slog_handler_options_default_fields`.

**dwarf.x — tables, fallback, safe LEB wrappers and path join (7):**
`dwarf_attr_string_examples`, `dwarf_tag_string_examples`,
`dwarf_class_string_examples`, `dwarf_attr_string_fallback`,
`dwarf_uleb_safe_ok`, `dwarf_sleb_safe_error`,
`dwarf_join_path_components`.

## Key laws

- **Host:port joining (`net.x`).** `net_join_host_port_no_colon` / `_colon` split on
  whether the host contains `:` (`containsChar 58 host`): without a colon the result is
  `host ++ 58 :: port`; with one it is `[91] ++ host ++ [93, 58] ++ port`. The examples
  pin `"::1"` -> `"[::1]:80"`, `"1.2.3.4"` -> `"1.2.3.4:80"`, and `""` -> `":0"`.
  `net_ip_addr_text_zone` proves the `%zone` suffix is emitted exactly for nonempty
  zones. `net_ip_loopback_v4_iff` characterizes IPv4 loopback by first octet 127;
  `net_ip_interface_local_multicast_implies_multicast` proves the modeled v4 `224.0.0/24`
  and v6 scope-1 interface-local predicates are subsets of multicast.
- **Address/port formatting (`netip.x`).** `netip_addr_port_string_v4` gives
  `addr ++ ":" ++ natStr port` for valid IPv4; `netip_addr_port_string_v6` wraps IPv6
  (including zones) as `"[" ++ addr ++ "]:" ++ port`. The examples verify
  `1.2.3.4:80`, `[::1]:443`, `[::1%eth0]:0`, v4-in-v6 `::ffff:1.2.3.4`, compressed `::1`
  and `::`, and invalid -> `"invalid AddrPort"`.
- **Unmap and classification (`netip.x`).** `netip_unmap_idempotent` proves raw unmap is
  idempotent; `netip_private_unmap_invariant` proves private classification is unchanged
  by unmap (v4-mapped addresses use their embedded v4 octets). `netip_unspecified_iff`
  proves unspecified iff valid, zone-empty and every octet zero (zones disqualify IPv6
  unspecified); `netip_loopback_v6_iff` characterizes loopback as 15 zero prefix octets
  plus last octet 1. `netip_interface_local_multicast_implies_multicast` and
  `netip_global_unicast_excludes` give the multicast/unspecified/loopback/link-local
  exclusions for interface-local and global-unicast classification.
- **Ordering (`netip.x`).** `netip_addr_compare_v4_before_v6` orders 32-bit IPv4 before
  128-bit IPv6; `netip_addr_compare_v4_zone_ignored` shows IPv4 zones do not affect
  comparison; `netip_addr_compare_v6_zone` exposes the v6 zone tie-break after equal
  bit length and octets. `lexCompare_self` is the lexicographic reflexivity helper.
- **Connection state (`netconn.x`).** `netconn_parse_host_port_success` shows the split
  + lookup composition returns the host and resolved port when both succeed.
  `netconn_zero_addr_fields` proves zero addresses have port 0, empty zone, and the
  family-dependent `::`/IPv6 vs `0.0.0.0`/IPv4 text and family flag.
  `netconn_ip_from_info_parsed` returns the parsed IP when `parse` succeeds.
  `netconn_tcp_close_twice` proves a second close on an already-closed connection
  returns `invalid_state` with the closed-network message while `closed` stays true;
  `netconn_tcp_close_read_write_codes` fixes the shutdown codes `0` (read) and `1`
  (write) for open connections. `netconn_udp_remote_disconnected` returns the
  family-appropriate zero address when not connected.
- **OS constants and roots (`osx.x`).** `osx_seek_constants` proves `0/1/2` distinct.
  `osx_mode_type_bits` records a source quirk: `OSX_MODE_TYPE = 2181038080` equals
  `OSX_MODE_DIR + OSX_MODE_NAMED_PIPE` and has no overlap with `OSX_MODE_SYMLINK`,
  `OSX_MODE_DEVICE`, `OSX_MODE_SOCKET`, `OSX_MODE_CHAR_DEVICE`, `OSX_MODE_IRREGULAR`, or
  `OSX_MODE_PERM` (the Go `ModeType` union normally includes the omitted type bits).
  `osx_valid_path_examples` pins empty, `.`, `a`, `a/b` accepted and `/a`, `a/`, `a//b`,
  `a/../b`, `a/./b`, `..` rejected. `osx_root_path_closed` proves closed-root checks
  precede path validity; `osx_root_path_join` returns the joined path for valid non-dot
  names on an open root; `osx_root_close_twice` proves root close idempotence/error
  behaviour. `osx_chown_errors` proves all three unsupported chown wrappers use
  `unsupported` and the exact source message forms (including target interpolation for
  `chown`/`lchown`).
- **Slog formatting and handler composition (`slog.x`).** `slog_group_value_render`
  renders singleton attrs as `key=value` and multiple attrs separated by one space, with
  group kind. `slog_handler_with_attrs_append` preserves writer/level/prefix and appends
  new attrs after existing handler attrs. `slog_handler_with_group_prefix` handles empty
  vs nonempty old prefixes with `.` nesting and preserves attrs/writer/level.
  `slog_value_resolve_one_step` proves a single LogValuer step whose result has no
  further valuer returns that result; `slogValueResolveFuel_no_valuer` is the no-valuer
  fixpoint helper. `slog_handler_options_default_fields` proves defaults
  `add_source=false`, `level=info`, `replace_attr=none`.
- **DWARF tables, safe LEB and path join (`dwarf.x`).** `dwarf_attr_string_examples`
  checks named entries (`AttrSibling`, `AttrName`, `AttrByteSize`, `AttrLowpc`,
  `AttrHighpc`, `AttrAbstractOrigin`, `AttrType`, `AttrLinkageName`, `AttrLoclistsBase`)
  and unknown fallbacks `Attr(4)`/`Attr(141)`; `dwarf_tag_string_examples` checks named
  tags (`TagArrayType`, `TagClassType`, `TagFormalParameter`, `TagCompileUnit`,
  `TagStructType`, `TagBaseType`, `TagSubprogram`, `TagVariable`, `TagImmutableType`)
  and unknown `Tag(0)/Tag(6)/Tag(76)`; `dwarf_class_string_examples` checks the reachable
  class table (0 -> `ClassUnknown`, 2/4/6/10/12/14/16/18 -> block/exprloc/lineptr/
  reference/string/stringalt/loclist/rnglistsptr) plus unknown `Class(1)/Class(3)/
  Class(20)`. `dwarf_attr_string_fallback` proves the generic `Attr(n)` fallback when
  lookup misses. `dwarf_uleb_safe_ok` proves the safe ULEB wrapper passes through value
  and next offset on success; `dwarf_sleb_safe_error` proves the safe SLEB wrapper
  returns `{value := 0, next := -1}` on decoder error. `dwarf_join_path_components`
  proves nonempty, non-absolute component joining uses `dir ++ name` when the directory
  ends in `/` and otherwise inserts `dir ++ "/" ++ name`.

## Source findings / quirks observed (not edited)

- `osx.x:914`: `OSX_MODE_TYPE = 2181038080` is exactly `OSX_MODE_DIR | OSX_MODE_NAMED_PIPE`
  (bits 31 and 25), omitting `ModeSymlink`, `ModeDevice`, `ModeSocket`,
  `ModeCharDevice`, and `ModeIrregular` relative to Go's `fs.ModeType`; verified by
  `osx_mode_type_bits`.
- `dwarf.x:1219-1240`: the `dwarf_class_string` if-chain starts with repeated
  `if value == 0` branches (`ClassUnknown`, `ClassAddress`, `ClassConstant`, ...). The
  first match wins, so value 0 yields `ClassUnknown`; further zero-valued class constants
  are unreachable, and only values 2/4/6/8/10/12/14/16/18 reach their named branches.
  The source also declares all `DWARF_CLASS*` constants as 0 (e.g.
  `DWARF_CLASSADDRESS = 0`). `dwarf_class_string_examples` records the observable
  `ClassUnknown` result for 0 and the `Class(n)` fallbacks.
- `net.x:440-454`: the IPv4 branch of `net_ip_is_interface_local_multicast` and
  `net_ip_is_link_local_multicast` both test `224.0.0.0/24`; the IPv6 branches differ
  only by scope byte 1 vs 2. The model preserves this (and proves interface-local
  implies multicast).

## Honest gaps and simplifications

- **net.x.** `network.ip_text`/`netaddr` octet extraction, full IPv6 text
  normalization, MAC/Unix/hardware address rendering, and OS resolver/socket effects are
  abstracted or unmodeled here. Loopback/multicast/private/global models use explicit
  octet lists for the family sizes; out-of-range reads default to `0` rather than matching
  runtime bounds failures. The general IPv6 loopback/zero-prefix law and the v4/v6
  disjointness of interface-local vs link-local multicast are not selected as theorems
  in the final 49; `linkLocalUnicastOctets`, `linkLocalMulticast`, `privateOctets`, and
  `globalUnicastModel` definitions are present as supporting model scaffolding.
- **netip.x.** Full IPv6 text parsing, prefix parsing/comparison, `as4`/`as16`, binary
  marshaling, and actual `IpAddress` decode/re-encode are not modeled here (some are in
  `PlatformNetSync`/`NetPath`). `netipFormatV6Plain` models the compression algorithm but
  is checked only by concrete examples (including `::1`, `::`, v4-in-v6 and zone cases);
  no general format/parse round-trip is submitted. Raw octet arrays are assumed to have
  the required 4/16 bytes for loopback/zero-prefix loops. `netipAddrCompare` models the
  source's bit-length/octet/zone order, but only the selected laws are claimed:
  reflexivity of `lexCompareAux`, v4-before-v6, IPv4-zone-ignored and IPv6-zone tie-break;
  antisymmetry, totality, and ordering of invalid raws are not separately proved.
  `netip_addr_raw_is_link_local_unicast`, multicast and private predicates have model
  definitions; only the selected interface-local implication, private unmap invariance,
  global exclusion, unspecified and loopback-v6 laws are claimed.
- **netconn.x.** `netconn_parse_host_port` uses abstract `split`/`lookup` parameters; the
  actual `net.split_host_port` and `net.lookup_port` implementations are modeled in
  `PlatformNetSync`. Only the success composition law is selected; empty-address and
  error-propagation branches are present in the model definition. The IP-from-info
  fallback branch (parser failure, family code 2 vs other) is defined but not among the
  selected theorems. Socket FFI (`open`/`connect`/`listen`/`accept`/`read`/`write`),
  deadlines, keepalive application, listener/file wrappers, and the closed-guard
  shutdown theorem are abstracted or left to earlier netconn coverage; keepalive accessor
  definitions remain as scaffolding.
- **osx.x.** `path.join`'s Windows/POSIX separator choice and root metadata checks are
  abstracted by an explicit separator argument; `osxRootPathM` covers closed precedence,
  `"."`, and joined non-dot paths but only closed and join laws are selected. General
  leading/trailing-slash path laws are checked by concrete examples rather than universal
  theorems; `validPathM`'s segment splitter is structural. Root directory open/fstat
  errors, `FindProcess` results, signal-handler state, temp naming and filesystem calls
  are not covered here (the `FoundProcess` model definitions are retained scaffolding).
  `osx_chown_errors` models the error mapping only, not the runtime syscall (which is
  absent on this platform).
- **slog.x.** Function-valued `LogValuer` resolution is abstracted as a `Nat` tag and an
  arbitrary `resolve` function; cycle behaviour and the 10-step fuel-exhaustion result
  (when every step remains a valuer) are not proved. Text and JSON handlers share one
  `SlogHandlerM` layout; nominal handler types and writer synchronization are abstracted.
  Multi-handler mapping and handler-with-level definitions exist but their laws are not
  among the selected 49. Timestamp/PC/source capture, float formatting, JSON escaping,
  text/JSON line rendering, replace-attr callbacks, and logger-level parsing are covered
  by `ProofLedgerPlatformFS.md` and `TimeOsFull`, not re-claimed here.
- **dwarf.x.** ULEB/SLEB decoding itself is proved in `ProofLedgerDebugFormats.md`; this
  file models the `_safe` wrappers around an abstract decoder and claims only the ULEB
  success pass-through and SLEB error-sentinel laws (the symmetric `uleb_safe_error` and
  `sleb_safe_ok` definitions are present in the model but their theorems were not
  retained in the selected 49). The attribute/tag tables mechanically transcribe all
  source entries, but the final theorem list checks representative named rows and a
  generic fallback rather than every row; table-length checks were part of the scratch
  pass and are not selected. `dwarf_decode_error_message`, `dwarfJoinPathM` empty and
  absolute branches, and further path examples are modeled as definitions; only
  `dwarf_join_path_components` is claimed. DWARF form decoding, abbreviation/entry
  parsing, CIE/FDE frames, line programs and ranges remain out of this file's scope.
- **General.** All runtime effects (sockets, OS calls, filesystem, environment, writers,
  signals, processes) are abstracted. Values are unbounded `Nat`/`Int`, not fixed-width
  machine integers; UTF-8/UTF-16 encoding, aliasing of mutable cells/byte buffers, and
  concurrency are not modeled. `lit` operates on Lean character codes (ASCII source
  literals used here).
