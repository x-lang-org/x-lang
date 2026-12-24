# X Stdlib QUIC Wire Codec and Packet Protection — Lean 4 Proof Ledger

This ledger records the machine-checked Lean 4 model and laws for the pure
RFC 9000 / RFC 9001 wire codec and the RFC 9001 packet-protection helpers
added to `stdlib/ext/tls/tls_quic.x`, in `formal/XDesign/StdlibQUIC.lean`
(namespace `XDesign.Stdlib.QUIC`). It follows the contract-oriented style of
`formal/ProofLedgerTLS.md`: each theorem names the X source function or
wire-format invariant it models, assumptions are explicit, and gaps are
listed.

## Build and verification status

- Toolchain: Lean 4.37.1 (core library only, no Mathlib, `import Init`).
- Formal files: `formal/XDesign/StdlibQUIC.lean` (2229 lines, **162 named
  theorems**) and `formal/ProofLedgerQUIC.md`.
- Authorized changes were limited to:
  - `stdlib/ext/tls/tls_quic.x` (existing wire helpers plus new RFC 9001
    `tls_quic_*` packet-protection helpers; existing API, records, and
    handshake behavior preserved),
  - `test/stdlib/tls_quic_wire_test.x` (existing wire codec tests) and new
    `test/stdlib/tls_quic_protection_test.x`,
  - `formal/XDesign/StdlibQUIC.lean` and this ledger.
  `x509.x`, `tls.x`, `nethttp.x`, `formal/XDesign.lean`, and the compiler
  runtime were not edited; nothing was committed.
- Verification command (run from `formal/`):

```
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibQUIC.lean
```

Observed result: exit code 0, no errors (35 linter warnings, all
pre-existing unused-simp-argument or deprecated `if_pos`/`if_neg`/`if_false`
notices; the added packet-protection section introduces no new warnings).
`lake build` was not run.

- Source scan: no `sorry`, no `admit`, no custom `axiom`, no
  `native_decide`/`bv_decide`. All 162 theorems were checked with a temporary
  inline `#print axioms` checker (temporary file removed afterwards):
  - 83 depend on `[propext, Classical.choice, Quot.sound]`
  - 20 depend on `[propext, Classical.choice]`
  - 37 depend on `[propext]`
  - 1 depends on `[propext, Quot.sound]`
  - 21 depend on no axioms
  - no `sorryAx`, no custom axiom, and no native-decide axiom is introduced.

- X test commands (run from repository root with
  `compiler/_build/default/bin/x.exe run`):
  - `test/stdlib/tls_quic_protection_test.x` -> exit 0
    (`tls quic protection ok`); includes RFC 9001 Appendix A.1-A.5
    known-answer vectors plus roundtrip, tamper, truncation, and input
    validation checks.
  - `test/stdlib/tls_quic_wire_test.x` -> exit 0 (`tls quic wire ok`)
  - `test/stdlib/tls_quic_test.x` -> exit 0 (`tls quic ok`)

- Encoding checks: all four target files (`tls_quic.x`, the new protection
  test, `StdlibQUIC.lean`, and this ledger) are UTF-8 without BOM, LF line
  endings, with a trailing newline.

## Scope and source correspondence

### 1. Variable-length integers (`tls_quic_varint_*`)

Source correspondence: RFC 9000 Section 16; X helpers
`tls_quic_varint_length`, `tls_quic_varint_encode_into`,
`tls_quic_varint_encode`, `tls_quic_varint_decode_at`,
`tls_quic_varint_decode`, `tls_quic_decode_exact_varint`.

Model: `varIntLen`, `encodeVarint`, `decodeVarint` with branch helpers
`decodeVarint2`/`4`/`8` and `decodeVarintRest1`/`3`/`7`, `varIntMax = 2^62-1`.
Bytes are `List Nat`; the decoder masks bytes with `% 256` and checks
non-minimal encodings (`< 64` for 2-byte, `< 16384` for 4-byte,
`< 2^30` for 8-byte) and truncation.

Theorems (26):
`varIntLen_one`, `varIntLen_two`, `varIntLen_four`, `varIntLen_eight`,
`varIntLen_zero`, `decodeVarint_enc1`, `decodeVarint_enc2`,
`decodeVarint_enc4`, `decodeVarint_enc8`, `decodeVarint_encodeVarint`,
`encodeVarint_length`, `encodeVarint_invalid`, `decodeVarint_nil`,
`decodeVarint_trunc2`, `decodeVarint_nonminimal_two`,
`decodeVarint_nonminimal_four`, `decodeVarint_nonminimal_eight`,
`decodeVarint2_value_le`, `decodeVarint4_value_le`, `decodeVarint8_value_le`,
`decodeVarintRest1_value_le`, `decodeVarintRest3_value_le`,
`decodeVarintRest7_value_le`, `decodeVarint_value_le`,
`decodeVarint_enc_rest`, `decodeVarint_encodeVarint_nil`.

Key laws: for every `v <= 2^62-1` and suffix `rest`,
`decodeVarint (encodeVarint v ++ rest) = some (v, rest)`; encoded length
equals `varIntLen`; values above the maximum encode to `[]`; truncated
prefixes return `none`; non-minimal 2/4/8-byte encodings of sub-threshold
values return `none`; any successfully decoded value is `<= 2^62-1`.

### 2. QUIC frames (`tls_quic_frame_*`)

Source correspondence: RFC 9000 Section 19; X helpers
`tls_quic_frame_new`, frame constructors, `tls_quic_frame_encode`,
`tls_quic_frame_parse_at`, `tls_quic_frame_parse`, `tls_quic_frames_parse`,
`tls_quic_cursor_*`.

Model: inductive `Frame` covering PADDING, PING, ACK/ACK-ECN, RESET_STREAM,
STOP_SENDING, CRYPTO, NEW_TOKEN, STREAM (flags 0..7, OFF/LEN/FIN bits),
MAX_DATA, MAX_STREAM_DATA, MAX_STREAMS (bidi/uni), DATA_BLOCKED,
STREAM_DATA_BLOCKED, STREAMS_BLOCKED (bidi/uni), NEW_CONNECTION_ID,
RETIRE_CONNECTION_ID, PATH_CHALLENGE, PATH_RESPONSE, CONNECTION_CLOSE
(transport/application), and HANDSHAKE_DONE. `encodeFrame` mirrors the X
varint layout and `decodeFrame` mirrors the X bounds/shape checks, including
`ackRangesStep`/`ackRangesValid`, `maxStreamsLimit = 2^60`, NEW_TOKEN
non-empty, path data length 8, CID length 1..20, reset token length 16,
retire_prior_to <= sequence_number, reason length <= 1023, and application
close frame type 0. `takeBytes` models the cursor byte-slice with truncation
rejection. `FrameValid` records the encoder preconditions.

Byte-slice helpers (3):
`takeBytes_append`, `takeBytes_self`, `takeBytes_of_length`.

Frame roundtrip and rejection theorems (31):
`decodeFrame_padding`, `decodeFrame_ping`, `decodeFrame_handshakeDone`,
`decodeFrame_maxData`, `decodeFrame_maxStreamData`, `decodeFrame_dataBlocked`,
`decodeFrame_streamDataBlocked`, `decodeFrame_retireConnectionId`,
`decodeFrame_maxStreams`, `decodeFrame_resetStream`,
`decodeFrame_stopSending`, `decodeFrame_crypto`, `decodeFrame_newToken`,
`decodeFrame_newConnectionId`, `decodeFrame_pathChallenge`,
`decodeFrame_pathResponse`, `decodeFrame_connectionClose_transport`,
`decodeFrame_connectionClose_app`, `decodeFrame_maxStreams_bidi`,
`decodeFrame_streamsBlocked`, `decodeFrame_stream`, `decodeAckRanges_encode`,
`decodeFrame_ack_plain`, `decodeFrame_ack_ecn`, `decodeFrame_nil`,
`decodeFrame_unknown_type`, `decodeFrame_nonminimal_type`,
`decodeFrame_truncated_maxData`, `decodeFrame_truncated_maxStreamData`,
`decodeFrame_empty_newToken`, `decodeFrame_stream_limit_rejected`.

Key laws: for every valid frame (explicit bound hypotheses matching X's
`put_varint` and validation checks), `decodeFrame (encodeFrame f) =
some (f, [])`. ACK/ACK-ECN roundtrip covers arbitrary multi-range ACK
vectors under `ackRangesValid` and per-range varint bounds, with
`decodeAckRanges_encode` proved by induction on the range list. Stream
roundtrip covers all 8 flag combinations and both offset/LEN/no-LEN forms
(no-LEN frames consume the remaining packet as in RFC 9000 and X). Rejection
laws cover empty input, unknown frame type 31, non-minimal frame type
`[0x40, 0x01]`, truncated varint frames, empty NEW_TOKEN, and stream limits
above 2^60.

### 3. Transport parameters (`tls_quic_*transport_parameters*`)

Source correspondence: RFC 9000 Section 18 / RFC 9001 Section 8.2; X helpers
`tls_quic_transport_parameters_new`,
`tls_quic_encode_transport_parameters`,
`tls_quic_decode_transport_parameters`,
`tls_quic_transport_parameters_validate`,
`tls_quic_encode_preferred_address`,
`tls_quic_decode_preferred_address`,
`tls_quic_build_client_hello_quic`,
`tls_quic_quic_conn_set_transport_parameters_from_struct`,
`tls_quic_quic_conn_peer_transport_parameters`.

Model: parameter sequences as `List (Nat × Bytes)` with `encodeParams`,
fuel-based `decodeParamsRaw` (parse id/len/value with bounds checking),
`strictlyIncreasing` on parameter IDs (rejects duplicates and out-of-order
IDs), `paramValueValid` for IDs 0..16 (CID lengths <= 20, reset token 16,
max_udp_payload_size >= 1200, stream counts <= 2^60, ack_delay_exponent <= 20,
max_ack_delay <= 16383, active_connection_id_limit >= 2,
disable_active_migration empty, exact varint decoding for varint values,
preferred_address structural validation), `allParamsValid`, and `decodeParams`.

Theorems (18):
`varIntLen_pos`, `encodeVarint_ne_nil`, `decodeParamsRaw_encode`,
`encodeParams_length_ge`, `decodeParams_encodeParams`,
`strictlyIncreasing_pair`, `decodeParams_rejects_duplicate`,
`decodeParams_rejects_out_of_order`, `paramValueValid_maxUdpPayload`,
`paramValueValid_ackDelayExponent`, `paramValueValid_maxAckDelay`,
`paramValueValid_maxStreams`, `paramValueValid_activeConnectionIdLimit`,
`paramValueValid_disableActiveMigration`, `paramValueValid_resetToken`,
`paramValueValid_cidLength`, `preferredAddressValid_short`,
`preferredAddressValid_implies`.

Key laws: raw parameter-list encode/decode roundtrip for any list whose IDs
and value lengths fit the 62-bit varint range; full `decodeParams` roundtrip
for sorted valid parameter lists; duplicate parameter IDs are rejected;
descending/out-of-order parameter IDs are rejected; each bounded parameter
validator is an iff for its RFC range (`max_udp_payload_size >= 1200`,
`ack_delay_exponent <= 20`, `max_ack_delay <= 16383`,
`initial_max_streams_* <= 2^60`, `active_connection_id_limit >= 2`,
reset token length 16, CID lengths <= 20, empty
`disable_active_migration`); short preferred_address values are rejected and
a valid preferred_address satisfies length >= 41, CID length <= 20, and
exact total length `25 + cidLen + 16`.

### 4. Packet protection (`tls_quic_*` RFC 9001 helpers)

Source correspondence: RFC 9001 Sections 5.1-5.4 and Appendix A; X helpers
`tls_quic_packet_number_length`, `tls_quic_packet_number_encode`,
`tls_quic_packet_number_decode`, `tls_quic_nonce`,
`tls_quic_derive_traffic_keys`, `tls_quic_update_traffic_secret`,
`tls_quic_next_traffic_keys`, `tls_quic_initial_secrets`,
`tls_quic_initial_secrets_for_version`, `tls_quic_initial_keys`,
`tls_quic_initial_keys_for_version`, `tls_quic_aead_encrypt`,
`tls_quic_aead_decrypt`, `tls_quic_header_protection_mask`,
`tls_quic_header_protection_apply`, `tls_quic_header_protection_remove`,
`tls_quic_parse_packet_header`, `tls_quic_packet_protect`,
`tls_quic_packet_unprotect`, `tls_quic_retry_pseudo_packet`,
`tls_quic_retry_integrity_tag`, `tls_quic_retry_packet_with_tag`, and
`tls_quic_retry_integrity_validate`.

Model: packet-number coding (`maxPacketNumber`, `pnLenFromUnacked`,
`packetNumberLength`, `encodePnBytes`, `encodePacketNumber`,
`decodePnValue`, `decodePnCandidate`, `adjustPnCandidate`,
`decodePnValueCalc`, `decodePacketNumber`); nonce construction and label
encoding (`xorBytes`, `pnBytes`, `nonceXor`, `nonce`, `encodeU16`,
`hkdfExpandLabelInfo`, RFC 9001 A.1 label byte constants); header-protection
bit operations (`hpMaskBits`, `hpXorFirst`, `hpPnByte`, `keyPhaseBit`,
`setKeyPhase`, `longReservedBits`, `shortReservedBits`, `reservedValid`);
key/IV derivation structure and gates (`suiteKeyLength`, `TrafficKeyPlan`,
`deriveTrafficKeyPlan`, `versionSupported`, `initialDcidValid`,
`InitialSecretPlan`, `initialSecretPlan`, `updateSecretPlan`,
`KeyPhasePlan`, `nextKeyPhasePlan`).

Theorems (84), grouped by subsection:

Packet numbers (18):
`pnLenFromUnacked_bounds`, `packetNumberLength_bounds`,
`packetNumberLength_first`, `packetNumberLength_rejects_oversized`,
`packetNumberLength_rejects_ack_ahead`, `encodePnBytes_length`,
`encodePacketNumber_length`, `encodePacketNumber_invalid`,
`encodePacketNumber_example`, `decodePnValue_append`,
`decodePnValue_encodePnBytes_mod`, `two_pow_pos`,
`pow_two_div_two_pos`, `decodePnValueCalc_self`,
`decodePacketNumber_invalid_length`, `decodePacketNumber_rejects_largest`,
`decodePacketNumber_roundtrip`, `decodePacketNumber_some_le_max`.

Nonce and HKDF label encoding (21):
`xorBytes_length`, `xorBytes_byteList`, `xorByte_involution`,
`xorBytes_involution`, `pnBytes_length`, `pnBytes_byteList`,
`nonceXor_length`, `nonceXor_involution`, `nonce_rejects_bad_iv`,
`nonce_rejects_bad_pn`, `nonce_some_length`,
`hkdfExpandLabelInfo_length`, `hkdfExpandLabelInfo_prefix`,
`hkdfLabel_client_in`, `hkdfLabel_server_in`, `hkdfLabel_quic_key`,
`hkdfLabel_quic_iv`, `hkdfLabel_quic_hp`, `hkdfLabel_quic_ku`,
`nonce_client_initial_example`, `nonce_chacha_short_example`.

Header protection bit operations and key phase (18):
`hpMaskBits_lt`, `hpMaskBits_le_31`, `hpMaskBits_long`,
`hpMaskBits_short`, `hpXorFirst_involution`, `hpXorFirst_lt`,
`hpXorFirst_div_32`, `hpXorFirst_div_64`, `hpXorFirst_long_div_16`,
`hpPnByte_involution`, `pnLenFromFirst_range`, `setKeyPhase_lt`,
`keyPhaseBit_setKeyPhase`, `reservedValid_iff_long`,
`reservedValid_iff_short`, `reservedValid_long_false_of_nonzero`,
`reservedValid_short_false_of_nonzero`, `reservedValid_examples`.

Key/IV derivation structure and validation gates (27):
`protection_constants`, `suiteKeyLength_aes128`,
`suiteKeyLength_chacha`, `suiteKeyLength_unknown`, `suiteKeyLength_some`,
`deriveTrafficKeyPlan_aes`, `deriveTrafficKeyPlan_chacha`,
`deriveTrafficKeyPlan_shape`, `deriveTrafficKeyPlan_bad_secret`,
`deriveTrafficKeyPlan_unsupported`, `versionSupported_one`,
`versionSupported_other`, `initialDcidValid_iff`,
`initialDcidValid_rejects_short`, `initialDcidValid_rejects_long`,
`initialSecretPlan_bad_version`, `initialSecretPlan_short_dcid`,
`initialSecretPlan_long_dcid`, `initialSecretPlan_valid`,
`initialSecretPlan_some_shape`, `updateSecretPlan_unsupported`,
`updateSecretPlan_bad_secret`, `updateSecretPlan_valid`,
`updateSecretPlan_some_eq`, `nextKeyPhasePlan_toggles`,
`nextKeyPhasePlan_secret_label`, `toggleKeyPhase_twice`.

Key laws: accepted packet-number encodings have exactly the requested 1..4
byte length; every successfully decoded packet number is `<= 2^62-1`; for
`0 < pn <= 2^62-1` and `1 <= len <= 4`, encoding with low `len` bytes and
decoding with `largestPn = pn - 1` recovers `pn` exactly (including
truncated values), and the RFC 9001 half-window adjustment is modeled. Nonce
XOR over the last 8 bytes is length-preserving, stays within bytes, and is
involutive (`nonceXor_involution`), with kernel-checked RFC A.2/A.5 vector
examples. HKDF-Expand-Label info bytes have length `10 + label.length +
context.length`, start with the 2-byte length and label-length byte, and
match all six RFC 9001 A.1 labels (`client in`, `server in`, `quic key`,
`quic iv`, `quic hp`, `quic ku`). Header protection first-byte XOR is
self-inverse for 8-bit inputs and masked values, preserves form/fixed bits
(`/64`), spin/high bits (`/32`), and long packet-type bits (`/16`), while
PN byte XOR is self-inverse; PN-length bits yield 1..4; setting key phase
round-trips through `keyPhaseBit` and stays byte-bounded; reserved-bit
extraction matches the long (bits 3-2) and short (bits 4-3) header masks.
Key derivation gates reject unsupported suites, short secrets, unsupported
QUIC versions, and Initial DCIDs outside 8..20 bytes; accepted plans carry
16/32-byte key and HP lengths and a 12-byte IV; the `quic ku` update plan
and key-phase toggle carry the exact label and invert the phase bit.

## Explicit gaps and assumptions

- The Lean model covers the pure RFC 9000 wire codec and pure structural /
  algebraic parts of RFC 9001 packet protection. It does not model the QUIC
  TLS handshake state machine, cryptographic byte outputs, event queue,
  session tickets, I/O, timing, or runtime memory behavior. Existing
  handshake tests remain regression evidence for those paths.
- Cryptographic primitives are not formalized in Lean: AES-128-GCM,
  AES-ECB, ChaCha20, ChaCha20-Poly1305, SHA-256/HMAC,
  HKDF-Extract/Expand, and constant-time tag comparison are trusted X
  stdlib primitives. The X test file verifies RFC 9001 Appendix A.1-A.5
  known-answer vectors (Initial key derivation, client/server Initial
  packets, Retry integrity tag, and the ChaCha20-Poly1305 short header
  packet) plus tamper and truncation behavior; Lean proves the structural
  laws listed above instead of reproducing those cryptographic outputs.
- Key/IV/HP derivation is modeled as a plan (`TrafficKeyPlan`) carrying
  exact label-info bytes and requested lengths, not as actual derived key
  bytes. The model does not prove cryptographic secrecy, key commitment,
  key-update ordering across packet numbers, or nonce uniqueness; it proves
  the shape, label encoding, and validation gates.
- Header protection models mask-bit selection, first-byte and PN-byte XOR
  bit operations, bit-preservation quotient laws, key-phase bit handling,
  and reserved-bit predicates. It does not model sample-offset extraction,
  packet-length bounds, or AES-ECB/ChaCha20 mask generation in Lean; those
  are exercised in `tls_quic_protection_test.x`.
- The packet protection model does not prove full packet header
  parse/serialize roundtrip, AEAD AAD binding and authentication failure
  behavior, Initial/Handshake/1-RTT packet type gating at the packet level,
  Retry pseudo-packet byte layout, or connection-ID role rules beyond the
  Initial DCID length gate 8..20. These are implemented and tested in X.
- Later source hardening in `tls_quic.x`: `tls_quic_server_process_client_hello`
  ignores GREASE version values (`0x?a?a`) below TLS 1.3 while still requiring
  TLS 1.3 offer; `tls_quic_build_new_session_ticket` rejects nonce lengths over
  255 and label lengths over 65535, and `tls_quic_quic_conn_send_session_ticket`
  emits an 8-byte random NST nonce (per RFC 8446) rather than an empty nonce.
  These bounds are exercised by `tls_quic_test.x`/`tls_quic_wire_test.x`.
  The Lean QUIC model predates these source hardening edits and does not
  separately model the ticket builder or GREASE filtering.
- Concrete known-answer and example theorems (`encodePacketNumber_example`,
  `hkdfLabel_*`, `nonce_*_example`, `reservedValid_examples`) are checked
  with kernel `decide`/`rfl`, not `native_decide`.
- The earlier wire-codec gaps remain: the X `TlsQUICTransportParameters`
  record <-> parameter-list bijection and role validation are tested but not
  separately proved; the duplicated frame `fin` field is abstracted; the
  multi-frame loop and offset composition are tested rather than proved;
  the varint model lacks a single iff characterization of all minimal
  encodings; the ACK decoder uses structural recursion rather than a
  packet-size loop bound; preferred_address encode checks (IPv4/IPv6/ports/
  reset-token) are tested only; decoded byte payloads are `List Nat` without
  a global `ByteList` invariant.
- `lake build` was not run; verification is the direct `lake env lean` check
  recorded above.
