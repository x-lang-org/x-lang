# Proof Ledger: StdlibPlatformMoreB

**File:** `formal/XDesign/StdlibPlatformMoreB.lean`
**Namespaces:** `XDesign.Stdlib.PlatformMoreB` (SQL tokenizer at top level), `XDesign.Stdlib.PlatformMoreB.NetIpMore`, `XDesign.Stdlib.PlatformMoreB.NetXMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibPlatformMoreB.lean
```
**Check result:** exit 0, no errors, no warnings; output is empty. The file is standalone
(implicit core Init only) and `formal/XDesign.lean` was not modified.
**Checks:** 49 `theorem` declarations (27 SQL tokenizer/driver-model laws including
14 scanner/helper lemmas, 13 NetIP laws, 9 Net address/mask laws); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, or `split_ifs`. A full
`#print axioms` sweep over all 49 declarations (temporary copy under
`C:/Users/ixion/workspace/tmp/`, removed afterwards) reports only subsets of
`[propext, Classical.choice, Quot.sound]`: 1 axiom-free
(`NetXMore.net_ipv4_mask_examples`), 14 only `[propext]`, 2
`[propext, Classical.choice]` (`NetXMore.net_ipnet_contains_laws`,
`NetXMore.net_ipnet_contains_examples`), and 32 all three; no `sorryAx`, no
nonstandard axiom, and no native-decide axiom. Representative checks:
`sql_tokenize_ident` -> `[propext, Classical.choice, Quot.sound]`,
`netip_prefix_contains_iff_mask` -> `[propext]`,
`netip_addr_next_laws` -> `[propext, Classical.choice, Quot.sound]`,
`net_ip_mask_double_idempotent` -> `[propext, Classical.choice, Quot.sound]`,
`net_ipnet_contains_laws` -> `[propext, Classical.choice]`.
Encoding: UTF-8 without BOM, LF line endings, trailing newline (1651 lines).

## Scope and overlap audit

This is a deepening pass only. It targets additional previously unmodeled pure
families in the requested `stdlib/platform/{net,os,sync,time,process,fs}` and
`stdlib/ext/{tls,sql,debug}` area. Existing ledgers were audited first:
`ProofLedgerPlatformNetSync.md` (1009 declarations), `ProofLedgerNetPath.md`,
`ProofLedgerNet2.md`, `ProofLedgerNet2b.md`, `ProofLedgerNetOsDebugMore.md`,
`ProofLedgerPlatformNetPathMore.md`, `ProofLedgerPlatformFS.md`,
`ProofLedgerPathMore.md`, `ProofLedgerPlatformSmallMore.md`,
`ProofLedgerPlatformSyncMore.md`, `ProofLedgerProcessTimeMore.md`,
`ProofLedgerTimeNetTextMore.md`, `ProofLedgerTLSSQLDebugMoreB.md`,
`ProofLedgerTLSSQLUnicodeMore.md`, `ProofLedgerDebugPlatformMore.md`,
`ProofLedgerDebugFormats.md`, `ProofLedgerExtMop.md`, and the `StdlibTLS`/
`StdlibNet2`/`StdlibNet2b` files. In particular:

- Existing coverage already proves `sql_is_ident_start`/`sql_is_ident_char`,
  parser peek/next/value, SQL value equality, assignment/scanning, row/table
  helpers, registry and connection timing; `sql_tokenize` itself (the full
  lexer, lines 467-553) was not modeled and is the SQL family claimed here.
- Existing coverage already proves `netip` port/bits text parsing, hex groups,
  prefix from/bits/single-IP, abstract `prefixMask`/`contains`/overlap over
  `Nat`, `addrPrev_next`/`addrNext_prev` over abstract in-range values,
  binary marshal/unmarshal, formatting and predicates. The actual octet-level
  `netip_prefix_masked`/`contains`/`overlaps`/`compare`, and real
  `netip_addr_next`/`netip_addr_prev` carry/borrow loops, were listed as gaps
  and are the NetIP family claimed here.
- Existing coverage already proves `net_cidr_mask`, `net_ip_mask_size`,
  `net_flags_string`, `net_lookup_port`, `net_parse_mac`,
  `net_split_host_port`, `net_buffers_*` and related helpers. The
  `net_ip_mask` bytewise application, `net_ipv4_mask`, classful
  `net_ip_default_mask`, and `net_ipnet_contains` were not named in any ledger
  and are the NetX family claimed here.
- `neturl` (escaping/parsing pieces), `path` (including Windows lexical helpers
  in `StdlibPathMore`), `time`/`time_ext`/`ctime`/`timex`, `process`/`signal`/
  `pty`/`exec_ext`, `fs`/`fstest`, `sync`/`context`/`threadx`/`sync3x`,
  `os`/`slog`/`osx`/`user`/`flag*`, `dwarf`/`rpprof`/`rtrace`, and
  `sqldriver` conversion were already modeled in those ledgers; no duplicate
  theorem statements are made here. Full `tls.x` parsing and the remaining
  `sql.x` engine/where/type-skip loops remain outside this pass (partial
  coverage; see gaps below). No source file was modified.

## Source under proof

All paths are relative to the repository root.

| Source file (lines) | Functions / records modeled here |
| --- | --- |
| `stdlib/ext/database/sql.x` (454-553) | `sql_is_ident_start` (454-460), `sql_is_ident_char` (461-465), `sql_tokenize` (467-553): whitespace skip (`' '`, `\t`, `\n`, `\r`), identifier scan, decimal number scan with optional single dot, negative-number lookahead (`-` only when immediately followed by a digit), single-quoted string literal with doubled-quote escape and unterminated error, `?` parameter, symbol set `* ( ) , ; =`, unexpected-character error, `SqlToken`/`SqlTokenKind` shape, and tokenizer examples. |
| `stdlib/platform/net/netip.x` (336-341, 567-606, 822-906) | `netip_raw_bit_length` (336-341), `netip_addr_next` (567-586), `netip_addr_prev` (587-606), `netip_prefix_is_valid` (822-827), `netip_prefix_masked` (834-853), `netip_prefix_contains` (854-873), `netip_prefix_overlaps` (874-894), `netip_prefix_compare` (895-906). |
| `stdlib/platform/net/net.x` (464-509, 534-544, 572-579) | `net_ip_default_mask` (464-480), `net_ip_mask` (482-509), `net_ipv4_mask` (534-544), `net_ipnet_contains` (572-579). |

## Model conventions and assumptions

- **Shared representation.** `Str := List Nat` and `Bytes := List Nat` are ASCII/
  byte code lists, following the sibling ledgers (`'/'=47`, `':'=58`, `';'=59`,
  `'\''=39`, `'?'=63`, `','=44`, `'='=61`, `'-'=45`, `'.'=46`, `'\\'=92`).
  `lit` maps a Lean string literal to its character codes for the SQL tokenizer
  errors/examples. Runtime panics, FFI and OS effects are abstracted.
- **SQL tokenizer (`stdlib/ext/database/sql.x`).** `tokenize : Str →
  SqlTokResult` is a structural well-founded recursion on `s.length`; scanner
  helpers (`takeIdent`, `takeNumAux`, `scanStrAux`) are separate structural
  recursions. `SqlTokResult` mirrors `Result<[SqlToken], Error>` for this
  function with error kind `ekInvalidInput = 3` and the exact source messages
  `"sql: unterminated string literal"` / `"sql: unexpected character in
  query"`. `takeIdent` consumes maximal runs of `[A-Za-z_]` / `[0-9]`;
  `takeNumAux` starts at a digit, accepts digits plus at most one `.` (tracked
  by `seenDot`), and stops at a second dot or any non-digit. `scanStrAux`
  returns `some (content, rest)` where `content` is the decoded quoted content
  (doubled `''` becomes one `'`) and `rest` is the suffix after the closing
  quote; `none` means unterminated (including a lone opening quote). Strings
  never interpret backslash escapes (source has none). `tokenize []` is
  handled by definitional equation; `tokenize` match equations are split for
  singleton vs multi-character tails as generated by Lean (proofs case-split
  `cs` accordingly). No string-builders, indices or Unicode normalization are
  modeled; token text is the literal code list.
- **NetIP (`stdlib/platform/net/netip.x`).** `RawAddr := {valid, is6, octets:
  Bytes, zone: Str}` and `PrefixM := {addr: RawAddr, bits: Int, valid: Bool}`.
  `rawBitLength` is 0 invalid, 128 IPv6, 32 IPv4, matching
  `netip_raw_bit_length`. `prefixIsValid` mirrors `netip_prefix_is_valid`
  (`valid`, decoded addr valid, `0 ≤ bits ≤ rawBitLength`). `maskByteTop kept b`
  keeps the top `kept` bits of `b % 256` via division/multiplication by
  `2^(8-kept)` (0/8 special cases); `maskOctets` applies it per byte using the
  source bit-index rule `bits ≤ i*8` zero, `(i+1)*8 ≤ bits` keep 8, else
  `bits - i*8`. `prefixMasked` invalidates invalid prefixes (as `invalidPrefix:
  addr invalid, bits = -1, valid = false`) and otherwise returns a valid
  address with the same `is6`, cleared zone, masked octets and same `bits`.
  `prefixContains` is modeled as a boolean conjunction of valid prefix,
  valid candidate, empty candidate zone, same `is6`, equal raw bit length and
  equality of the two masked octet vectors at `bits`; this is equivalent to the
  source per-bit loop for byte arrays of the usual 4/16 length and bytes in
  `0..255` (the model uses `% 256` normalization; source uses runtime `& 255`).
  `prefixOverlaps` checks both prefixes valid, matching `is6`, and equality of
  both octet vectors masked at `min p.bits.toNat q.bits.toNat`; source masks
  each prefix first and compares bits below `min`, which is the same predicate
  under the same byte-list assumptions. `prefixCompare` takes an abstract
  address comparator `addrCmp` and `prefixBitsInt` (`bits` if valid else `-1`);
  it orders masked addresses first, then `prefixBitsInt`, then original
  addresses, matching `netip_prefix_compare` (whose `netip_addr_compare` and
  `netip_prefix_bits` are modeled in prior files). `incRev`/`decRev` operate on
  the reversed octet list from the least significant byte, with `% 256` and
  `255/0` carry/borrow; `nextRaw`/`prevRaw` reverse back and return the input
  unchanged for invalid raws or `invalidRaw` on all-255/all-0 overflow (source
  constructs an invalid IPv4 `IpAddress("", ipv4)`). `octets` lengths 4/16 are
  assumed where bit-length/format semantics require them; out-of-range bit
  operations use `Nat`/`Int` without fixed-width overflow.
- **Net address masks (`stdlib/platform/net/net.x`).** `IpM := {is6: Bool,
  octets: Bytes}`. `zipAnd` applies `a &&& (b % 256)` pairwise; `ipMaskM`
  returns `none` on mask/octet length mismatch, otherwise `some` with `is6 =
  false` for 4-byte octets and `is6 = true` for 16-byte octets (source chooses
  `netaddr.ipv4_from_octets` when `mask_length == 4`, else
  `netaddr.ipv6_from_octets`; other lengths are treated as failure here).
  `ipv4MaskM` validates all four `Int` octets in `0..255` and returns
  `[a.toNat, b.toNat, c.toNat, d.toNat]`. `defaultMaskM` returns `none` for
  IPv6 (`is6 = true`), non-4-byte octet lists, or first octet `≥ 224`; otherwise
  classful `/8` (`<128`), `/16` (`<192`), `/24` (`<224`) as direct mask bytes
  `[255,0,0,0]`/`[255,255,0,0]`/`[255,255,255,0]` (source calls
  `net_cidr_mask(ones, 32)`; that mask constructor is modeled separately in
  `StdlibPlatformNetSync`). `ipnetContainsM` returns `false` on mask failure
  and otherwise tests structural equality of the masked `IpM` with `netIp`
  (modeling `net_ip_equal` over the modeled address fields).

## Theorem list (49)

**SQL tokenizer character predicates and scanner helpers (14):**
`isSpaceC_true_iff`, `isIdentStartC_true_iff`, `isIdentCharC_true_iff`,
`isDigitC_true_iff`, `isSymbolC_true_iff`, `bool_eq_false_of_ne_true`,
`takeIdent_spec`, `takeIdent_ident_rest_length_lt`, `takeNumAux_spec`,
`takeNumAux_digit_rest_length_lt`, `scanStrAux_basic`,
`scanStrAux_some_length_lt`, `identStart_imp_char`,
`sql_predicate_exclusions`.

**SQL tokenizer branch contracts and examples (13):**
`sql_tokenize_nil`, `sql_tokenize_space`, `sql_tokenize_ident`,
`sql_tokenize_number`, `sql_tokenize_negative`,
`sql_tokenize_negative_non_digit`, `sql_tokenize_dash_end`,
`sql_tokenize_string`, `sql_tokenize_unterminated`, `sql_tokenize_param`,
`sql_tokenize_symbol`, `sql_tokenize_unexpected`, `sql_tokenize_examples`.

**NetIP actual prefix / successor model (`XDesign.Stdlib.PlatformMoreB.NetIpMore`, 13):**
`netip_mask_octets_laws`, `netip_prefix_masked_invalid`,
`netip_prefix_masked_valid_fields`, `netip_prefix_masked_idempotent`,
`netip_prefix_contains_rejects`, `netip_prefix_contains_self`,
`netip_prefix_contains_iff_mask`, `netip_prefix_overlaps_laws`,
`netip_prefix_compare_laws`, `netip_incRev_laws`, `netip_decRev_laws`,
`netip_addr_next_laws`, `netip_addr_prev_laws`.

**Net address mask / network model (`XDesign.Stdlib.PlatformMoreB.NetXMore`, 9):**
`zipAnd_laws`, `net_ipv4_mask_accept`, `net_ipv4_mask_reject`,
`net_ipv4_mask_examples`, `net_ip_mask_laws`, `net_ip_mask_double_idempotent`,
`net_ip_default_mask_laws`, `net_ipnet_contains_laws`,
`net_ipnet_contains_examples`.

## Key laws

- **SQL character predicates/scanners.** The five predicate lemmas identify
  each decidable boolean with its source Prop definition (`IsSpaceC`,
  `IsIdentStartC`, `IsIdentCharC`, `IsDigitC`, `IsSymbolC`).
  `takeIdent_spec` gives prefix concatenation (`p ++ rest = s`), every
  identifier-prefix character is an identifier character, a nonempty remainder
  starts with a non-identifier character, and a fully identifier area scans to
  `(s, [])`; `takeIdent_ident_rest_length_lt` gives strict suffix shortening
  used for `tokenize` termination. `takeNumAux_spec` gives concatenation,
  digit-or-dot prefix characters, at most one dot (`dotCount ≤ 1`, or 0 when
  already seen a dot), full digit-list identity, and `takeNumAux true (46 :: cs)
  = ([], 46 :: cs)` (a second dot stops the number). `scanStrAux_basic` gives:
  a quote-free input is unterminated (`none`); a quote-free input followed by
  a closing quote scans to `some (s, [])`; and a doubled quote prefix
  `39 :: 39 :: s` prepends one `39` to the decoded content.
  `scanStrAux_some_length_lt` proves every successful string scan advances at
  least one character.
- **SQL tokenizer branch laws.** `sql_tokenize_space` skips `' '`, `\t`, `\n`,
  `\r`. `sql_tokenize_ident` emits an `id` token with the maximal
  `takeIdent` text and continues on its suffix. `sql_tokenize_number` emits a
  `number` whose text is `takeNumAux false` over the full digit/dot prefix.
  `sql_tokenize_negative` emits a negative number with leading `45` only when
  the next character is a digit; `sql_tokenize_negative_non_digit` and
  `sql_tokenize_dash_end` show a bare/dangling `-` is an unexpected-character
  error. `sql_tokenize_string` emits decoded string content when
  `scanStrAux` returns `some`; `sql_tokenize_unterminated` returns the exact
  `"sql: unterminated string literal"` error (kind 3) on `none`.
  `sql_tokenize_param` emits `?`; `sql_tokenize_symbol` emits one of
  `* ( ) , ; =`; `sql_tokenize_unexpected` exhausts the other branches with
  `"sql: unexpected character in query"` (kind 3).
  `sql_tokenize_examples` pins concrete streams: empty input, identifier `"a"`,
  decimal `"1.5"`, negative `"-12"`, parameter `"?"`, symbol `"*"`, unexpected
  `"@"`, quoted `"a"` with escaped input, and unterminated quoted input.
- **NetIP mask algebra.** `netip_mask_octets_laws` proves
  `maskByteTop kept b < 256`, idempotence `maskByteTop kept (maskByteTop kept b)
  = maskByteTop kept b`, mask length preservation, and that masked octets are
  `< 256`. `netip_prefix_masked_invalid` maps invalid prefixes to
  `invalidPrefix`; `netip_prefix_masked_valid_fields` records `valid = true`,
  address valid, same `is6`, empty zone, unchanged bits and length;
  `netip_prefix_masked_idempotent` proves masking twice equals once (using
  octet-wise mask idempotence).
- **NetIP containment/overlap.** `netip_prefix_contains_rejects` proves false
  on invalid prefix, invalid candidate address, nonempty candidate zone,
  differing family (`is6`), or differing raw bit length.
  `netip_prefix_contains_self` proves a valid prefix with zone-free address
  contains its own address; `netip_prefix_contains_iff_mask` characterizes
  containment as equality of the two `prefix.bits`-masked octet vectors under
  the valid/zone/family/bit-length preconditions. `netip_prefix_overlaps_laws`
  proves overlap symmetry, invalid-left/right rejection, reflexivity for valid
  prefixes, and rejection of differing families.
- **NetIP ordering.** `netip_prefix_compare_laws` proves the masked-address
  comparison short-circuit, bit-length ordering (`-1`/`1`) when masked
  addresses tie, original-address tie-break when bits tie, and reflexivity
  `prefixCompare addrCmp p p = 0` from `addrCmp r r = 0`.
- **NetIP successor/predecessor.** `netip_incRev_laws` proves `incRev bs = none
  ↔ all bytes are 255 mod 256`, length preservation, byte-range preservation,
  and `decRev (incRev bs) = some bs` for byte lists `< 256` (on `some`
  outputs). `netip_decRev_laws` is the symmetric set: `decRev` failure iff
  all bytes are 0 mod 256, length and range preservation, and
  `incRev (decRev bs) = some bs`. `netip_addr_next_laws` proves invalid raw
  passthrough, all-255 overflow to `invalidRaw`, and for valid in-range
  non-overflow raw: valid/is6/zone/length/byte-range preservation plus
  `prevRaw (nextRaw r) = r`. `netip_addr_prev_laws` gives the mirror laws for
  all-zero underflow and `nextRaw (prevRaw r) = r`.
- **Net address masks.** `zipAnd_laws` proves equal-length preservation,
  byte-range preservation when mask bytes are `< 256`, and idempotence
  `zipAnd (zipAnd a b) b = zipAnd a b` via `Nat.and_assoc`/`Nat.and_self`.
  `net_ipv4_mask_accept` / `_reject` / `_examples` validate all four octets in
  `0..255` and reject out-of-range inputs. `net_ip_mask_laws` covers length
  mismatch `none`, equal output length, and output bytes `< 256` when mask
  bytes are `< 256`; `net_ip_mask_double_idempotent` proves masking with the
  same mask twice returns the same `IpM`. `net_ip_default_mask_laws` covers
  IPv6 rejection, non-4-octet rejection, class A/B/C/D first-octet cases and
  examples (`10.x -> /8`, `172.16.x -> /16`, `192.168.x -> /24`,
  `224.x -> none`). `net_ipnet_contains_laws` states mask-error false and
  `ipnetContainsM ... = true ↔ ipMaskM ip mask = some netIp`; examples pin
  in-network, out-of-network and mismatched-mask cases.

## Source findings / quirks observed (not edited)

- `sql.x:467-553`: the number scanner accepts a trailing dot (`"1."` becomes
  number `"1."`) and stops before a second dot, whose `.` is not a valid
  symbol, so `"1.2.3"` tokenizes `number "1.2"` then errors with unexpected
  `.`. `"123abc"` is a number `"123"` followed by an identifier `"abc"` (the
  lexer does not require a delimiter between them). A `-` is a number sign
  only when immediately followed by a digit; otherwise it is an unexpected
  character. The symbol set is exactly `* ( ) , ; =`; `?` is its own param
  kind. Strings use doubled single quotes and have no backslash escapes.
  `sql_tokenize` error kind is `ErrorKind.invalid_input` (3) for both modeled
  errors.
- `netip.x:834-906`: `netip_prefix_is_valid` accepts a prefix if `valid` is
  true and the decoded address is valid with bits in range (zones on the stored
  address are not rejected there); `netip_prefix_from` strips a zone on
  success. `netip_prefix_contains` rejects a candidate with a nonempty zone
  and checks family and raw bit length before masking; `netip_prefix_overlaps`
  does not reject zones and compares masked prefixes down to the minimum bit
  count. `netip_prefix_compare` calls `prefix_masked` on both prefixes, then
  compares addresses, then `netip_prefix_bits` (invalid -> -1), then the
  original addresses. `netip_addr_next`/`_prev` scan bytes from the end and
  return an invalid IPv4 address when all bytes are 255/0; invalid input is
  returned unchanged.
- `net.x:482-509`: `net_ip_mask` rejects only unequal octet/mask lengths with
  `"net: address and mask length differ"`; after bytewise AND it converts via
  `netaddr.ipv4_from_octets` only when `mask_length == 4`, otherwise attempts
  `netaddr.ipv6_from_octets` (the model returns `none` for non-4/non-16 lengths
  and for lengths not matching the IP). `net_ip_default_mask` returns `none`
  when the input is not IPv4 or has fewer than 2 / non-4 octets (source checks
  IPv4 then only computes `ones` when `octets.length() == 4`); first octets
  `<128`, `<192`, `<224` map to 8/16/24 bits and `>=224` maps to `none`.
  `net_ipnet_contains` converts a mask error to `false` and otherwise compares
  the masked address to the network address via `net_ip_equal`.
- `net.x:580-590`: `net_ipnet_network` and `net_ipnet_string` are identical in
  source; both format the IP text and `mask_size.ones` rather than a distinct
  network string. They are left unmodeled here (gap).

## Honest gaps and simplifications

- **Partial coverage overall.** This file models only the three families above.
  The requested scope (`net/*.x`, `os/*.x`, `sync/*.x`, `time/*.x`,
  `process/*.x`, `fs/*.x`, `tls.x`, `sql.x`, `sqldriver.x`, `dwarf.x`,
  `rpprof.x`, `rtrace.x`) has many other pure families already covered by prior
  ledgers and some still unmodeled (for example full `neturl_parse_core`/
  authority/userinfo assembly, full `netip` IPv6 text parser and
  `netip_parse_prefix`/`parse_addr_port`, `net_parse_cidr`,
  `net_ipnet_network`/`net_ip_mask_string`, TLS handshake/wire parsing beyond
  `StdlibTLS`/`StdlibTLSSQL*`, remaining `sql_parse_where`/engine loops, and
  runtime-heavy `os`/`syscall`/`exec_ext` paths). No completeness claim is made
  for these families.
- **SQL.** The model covers `sql_tokenize` only, not `sql_parser_*` (already
  covered elsewhere), `sql_parse_where`, `sql_skip_type`/`skip_trailing`,
  identifier/number semantic validity, integer/float overflow, UTF-8/character
  width, string-builder allocation, token source positions or error payload
  structs beyond kind/message. The proof gives branch contracts and concrete
  examples but does not prove a general token-stream concatenation/reconstruction
  theorem or that every successful token list is lexically complete/unique;
  termination uses list length, and the source's mutable index loop is
  represented structurally.
- **NetIP.** The model does not formalize `netip_decode`/`netip_to_ip`/`IpAddress`
  text round-trips, IPv6 text parsing (`netip_parse_v6_*`,
  `netip_parse_text`), prefix/AddrPort text parsing, binary marshaling
  (covered by prior ledgers), or the full-bits identity `maskOctets total bs =
  bs` (only mask length/range/idempotence are proved). `prefixContains`/
  `prefixOverlaps` use masked octet-vector equality rather than a per-bit loop;
  equivalence to the source is argued under equal byte-array lengths and bytes
  in `0..255`, not proved as a separate loop-refinement theorem. `RawAddr`
  octet lengths are not constrained by `prefixIsValid`; `prefixCompare` takes an
  abstract address comparator and proves only composition/tie-break/reflexivity
  laws (no antisymmetry/totality or ordering of invalid prefixes).
  `incRev`/`decRev` normalize with `% 256`; comments/lengths of source byte
  arrays beyond the modeled lists, aliasing and runtime failures are abstract.
- **Net address masks.** `ipMaskM` models the source's length check and 4/16
  byte family construction; it assumes octets are the modeled byte lists rather
  than validating via `netaddr.*_from_octets`. `net_ip_default_mask` returns
  direct classful mask bytes instead of invoking `net_cidr_mask` (the CIDR mask
  constructor is proved in `StdlibPlatformNetSync`). `net_ipnet_contains`
  compares structural `IpM` values rather than `net_ip_equal`'s internal
  address representation. `net_parse_cidr`, `net_ipnet_network`/`string`,
  `net_ip_mask_string` (hex encoding), MAC/hardware strings and socket
  operations are not modeled here. All integer/bit operations are unbounded
  Lean `Nat`/`Int`; fixed-width overflow, mutable aliasing and OS/runtime effects
  are not modeled.
