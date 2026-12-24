# X Stdlib TLS / X.509 / ECH / Session / QUIC — Lean 4 Proof Ledger

This ledger records the machine-checked Lean 4 models and laws for the pure
algorithmic core of X's TLS stack, in the new file
`formal/XDesign/StdlibTLS.lean` (namespace `XDesign.Stdlib.TLS`). It follows
the contract-oriented style of `formal/ProofLedgerCrypto.md` and
`formal/ProofLedgerNetPath.md`: each theorem names the X source function or
wire-format invariant it models, assumptions are explicit, and gaps are listed.

## Build and verification status

- Toolchain: Lean 4.37.1 (core library only, no Mathlib, `import Init`).
- Formal files: `formal/XDesign/StdlibTLS.lean` (now **409 named
  theorems**, including section 8b `TlsWireHardening` with 21 theorems,
  section 8c `X509DnCanonical` with 13 theorems, and section 9 `X509Idna`
  with 20 theorems) and `formal/ProofLedgerTLS.md`.
- Follow-up hardening changes were made earlier to
  `stdlib/ext/tls/{x509,tls,tls_ech,tls_session}.x` (regression tests in
  `test/stdlib/tls_hardening_test.x`). The RFC 5280 name-constraints closure
  edited `stdlib/ext/tls/x509.x` and added
  `test/stdlib/tls_name_constraints_full_test.x`. The policy/EKU/path closure
  edited `stdlib/ext/tls/x509.x`, wired TLS server certificate verification in
  `stdlib/ext/tls/tls.x` through the options API with
  `EXT_KEY_USAGE_SERVER_AUTH`, and added
  `test/stdlib/tls_policy_chain_test.x`. The latest X.509 parser hardening pass
  edited `stdlib/ext/tls/x509.x`, added
  `test/stdlib/tls_parser_hardening_test.x`, and added section 8
  (`X509ParserHardening`, 31 theorems) to `formal/XDesign/StdlibTLS.lean` plus
  this ledger; `stdlib/ext/tls/tls.x` needed no change in this pass.
  `formal/XDesign.lean`, the compiler runtime, `tls_quic.x`, `nethttp.x`, and
  unrelated source/tests were not edited; nothing was committed.
- Verification command (run from `formal/`):

```
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibTLS.lean
```

Observed result: exit code 0, no errors (only existing unused-variable /
unused-simp / deprecation linter warnings). `lake build` was not run.

- Source scan: no `sorry`, no `admit`, no custom `axiom`, no
  `native_decide`/`bv_decide`. All 355 theorems were checked with a temporary
  inline `#print axioms` checker (temporary file removed afterwards):
  - 173 depend on `[propext, Classical.choice, Quot.sound]`
  - 39 depend on `[propext, Classical.choice]`
  - 8 depend on `[propext, Quot.sound]`
  - 76 depend on `[propext]`
  - 59 depend on no axioms
  - no `sorryAx`, no custom axiom, and no native-decide axiom is introduced.

- Policy/EKU/chain, name-constraints, and parser-hardening regression test
  commands (run from repository root):

```
compiler/_build/default/bin/x.exe run test/stdlib/tls_policy_chain_test.x
compiler/_build/default/bin/x.exe run test/stdlib/tls_name_constraints_full_test.x
compiler/_build/default/bin/x.exe run test/stdlib/tls_parser_hardening_test.x
```

Observed result: exit code 0 (`tls policy chain ok`, `tls name constraints
full ok`, `tls parser hardening ok`). All x509 and TLS stdlib tests
(`x509_test.x`, `x509_create_test.x`, `x509_errors_test.x`, `x509_ext_test.x`,
`x509_pem_marshal_test.x`, `x509_crl_csr_test.x`, `tls_test.x`, `tls_r4_test.x`,
`tls_r5_test.x`, `tls_session_test.x`, `tls_server_test.x`, `tls_quic_test.x`,
`tls_quic_wire_test.x`, `tls_quic_protection_test.x`, `tls_hardening_test.x`,
`tls_name_constraints_full_test.x`, `tls_policy_chain_test.x`,
`tls_parser_hardening_test.x`, `tls_idna_test.x`,
`tls_wire_parser_hardening_test.x`, `smtp_tls_test.x`,
`own_tls_client_auth_test.x`, and `own_tls_ech_test.x`) were run successfully
after the changes (live network checks skipped by their environment guards).
The later IDNA/DN-canonicalization/ServerHello-hardening pass additionally
runs `test/stdlib/tls_idna_test.x` (`tls idna ok`) and
`test/stdlib/tls_wire_parser_hardening_test.x`
(`tls wire parser hardening ok`).

Later parser-hardening additions (not yet re-formalized in Lean): `tls_parse_client_hello` now also rejects a ClientHello session ID longer than 32 bytes (`tls: ClientHello session id too long`), an empty compression-methods vector, and a compression-methods vector that runs past the body end; these bounds and the previously listed ClientHello extension checks (supported_versions/groups/ec_point_formats/key_share exact lengths, duplicate quic_transport_parameters rejection, trailing-byte rejection) are covered by `test/stdlib/tls_wire_parser_hardening_test.x`. The Lean `TlsWireHardening` section models ServerHello extension parsing and duplicate checks, not the full ClientHello parser.

## Scope and source correspondence

### 0. Shared byte, fixed-width, vector, and block-list helpers

Source correspondence: `tls.x` `tls_u16`/`tls_u24`/`tls_append_u16`/
`tls_append_u24` (310-333), `tls_session.x` `tls_session_append_u16`/
`_u24`/`_u32`/`_u64` and reader functions (56-177), `tls.x:1257`
`tls_next_message`, and u24-prefixed block lists used by session `extra` and
certificate-list handling.

Model: `u8b/dec8`, `u16b/dec16`, `u24b/dec24`, `u32b/dec32`, `u64b/dec64`,
`readFixed`, `readVec8/16/24` (`readVecWith`), `encBlocks24`/`parseBlocks24`,
and `ByteList`.

Theorems (27):
`dec8_append`, `u16_val`, `dec16_append`, `dec16_append_rest`, `u24_val`,
`dec24_append`, `dec32_append`, `dec64_append`, `u8b_length`, `u16b_length`,
`u24b_length`, `u32b_length`, `u64b_length`, `u64b_zero`, `readFixed_append`,
`readFixed_none_of_lt`, `readFixed_some`, `readVecWith_append`,
`readVecWith_truncates`, `readVec8_append`, `readVec16_append`,
`readVec24_append`, `readFixed_one`, `readFixed_two`, `readFixed_three`,
`parseBlocks24Fuel_enc`, `parseBlocks24_enc`.

Key laws: big-endian encode/decode roundtrips for values below each width;
`readFixed`/`readVec` bounds and truncation rejection; structural fuel parser
for u24 block lists that reconstructs `encBlocks24` lists (used by session
extra data).

### 1. `pkix.x` — PKIX names, RDN sequence conversion, CRL expiry

Source lines: `pkix.x:91-110` (`pkix_name_new`, `pkix_name_string`),
`pkix.x:122-150` (`pkix_attribute_list_to_rdn`), `pkix.x:153-188`
(`pkix_rdn_sequence_string`, `pkix_name_fill_from_rdn_sequence`), and
`pkix.x:211-219` (`pkix_certificate_list_has_expired`).

Model: dotted `joinSep`, `PkixName` with `pkixNameParts`/`pkixNameString`
(order C, ST, L, STREET, POSTALCODE, O, OU, CN, SERIALNUMBER),
`attListToRdn`, standard attribute list + extra attributes, and
`effectiveNext`/`listExpired` for CRL `next_update` selection and expiry
(`tbs.next_update` overrides top-level; empty list is expired; `now >= next`
is expired).

Theorems (15):
`joinSep_nil`, `joinSep_single`, `joinSep_cons`, `pkixNameString_empty`,
`pkixNameString_country_cn`, `pkixNameString_order`, `attListToRdn_length`,
`attListToRdn_flatten`, `standardAttrs_extra_append`,
`effectiveNext_prefers_tbs`, `effectiveNext_fallback_top`,
`effectiveNext_none`, `listExpired_none`, `listExpired_some`,
`listExpired_boundary`.

Key laws: join/separator length and order examples; RDN flattening preserves
the attribute list; CRL expiry precedence and strict boundary semantics.

### 2. `x509.x` — DER fields, OIDs, integer/key usage/EKU, hostname, time, signature maps, error classification

Source lines after the parser hardening edits:
`x509.x:407-462` (`x509_der_node`/length parser),
`x509.x:494-633` (`x509_der_oid` full base-128 first subidentifier,
`x509_der_positive_bigint`, `x509_der_integer_small`, `x509_der_boolean`,
`x509_der_bit_string`/`x509_der_bit_string_aligned`),
`x509.x:651-735` (`x509_format_time_digits`, `x509_time_text_valid`,
`x509_der_time`),
`x509.x:751-851` (`x509_der_length_bytes` general long form,
`x509_der_oid_encode` full base-128 first subidentifier),
`x509.x:1039-1126` (`x509_signature_algorithm_name`,
`x509_signature_algorithm_from_alg` rejecting unknown PSS hash OIDs,
`x509_sha_oid_name` returning empty for unknown OIDs,
`x509_pss_algorithm_name`),
`x509.x:1160-1606` (`x509_parse_algorithm`, `x509_parse_name`,
`x509_parse_spki` strict RSA/ECDSA/Ed25519 validation,
`x509_parse_extensions` duplicate/field/boolean checks,
`x509_validate_basic_constraints`/`x509_validate_key_usage`,
`x509_apply_basic_constraints`/`x509_apply_key_usage`),
`x509.x:1739-2004` (strict ASCII and DNS constraint text validation,
`x509_apply_general_name`, `x509_apply_san`),
`x509.x:2112-2332` (`x509_apply_ext_key_usage`, strict policy DER integer
helpers `x509_node_integer_content`/`x509_skip_certs_content`),
`x509.x:2568-2878` (`x509_apply_extensions`, `x509_parse_certificate` strict
structure/signature-algorithm/extension-error handling),
`x509.x:2996-3045` (`x509_match_host_pattern`,
`x509_certificate_verify_hostname`),
`x509.x:3091-3346` (constraint text/match helpers, URI host validation),
`x509.x:3470-3793` (SAN presence and legacy email helpers, name-constraint
checks including directoryName SAN and legacy email fallback, degree fields,
and invalid-CIDR flags),
`x509.x:3878-4130` (policy processing, `x509_verify_chain_constraints`,
`x509_verify_chain_policies`, chain search and `x509_verify_chain`),
`x509.x:4422-4823` (`x509_parse_certificate_request`, `x509_parse_crl`),
`x509.x:5134-5137` (`x509_certificate_verify_with_options`),
`x509.x:5622-5682` (`x509_time_encode`, `x509_sig_algorithm_oid`, mapping
`"RSAPSS"`), `x509.x:2584-2597` (`unhandled_critical_extensions` recording),
`x509.x:5138-5226` (error strings), and `tls.x:4077-4140` (TLS alert /
certificate-verification error strings).

Model: DER length bytes with general long form (`derLenBytes`, including
`derLenCount`/`natToBE` for lengths beyond four bytes and explicit 2^24 and
2^32-1 examples), DER TLV node parser (`parseDerNode0`), base-128 OID
subidentifiers with full first-subidentifier value (`oidEncFirst =
base128Enc`), OID encoder/decoder, `oidFromArcs`, signed magnitude big-endian
integer `intContent`/`stripLeadingZero`, key-usage bit string encode/decode
(`keyUsageData`/`keyUsageDecodeData`/`keyUsageUnused`), extended-key-usage OID
map, ASCII case folding and wildcard hostname matching (with trailing-dot
removal and SAN-first/CN-fallback rule), UTC time digit formatting and
`x509_time_encode` tag classification (UTCTime 1950-2049 vs GeneralizedTime),
signature algorithm OID/name maps (including `PSS-*` prefix and the
`RSAPSS`/`1.2.840.113549.1.1.10` roundtrip), SHA OID name map returning empty
for unknown OIDs, TLS alert class, certificate-verification error prefix.
Section `X509NameConstraints` additionally models every new pure helper:
multi-dot trailing-dot stripping, DNS exact/subdomain vs leading-dot rules
(`domainConstraintMatch`), exact-host vs leading-dot URI/email domain rules
(`hostConstraintMatch`), mailbox local-case-sensitive/domain-case-insensitive
email matching (`emailConstraintMatch`, `lastAt`, `emailAddressValid`),
RFC 3986-ish URI host extraction with scheme/userinfo/bracketed-IPv6/port and
path/query/fragment boundaries (`uriHost`), FQDN/IP-literal host validity
(`uriHostValid`, `uriConstraintMatch`), constraint text validation
(`constraintTextOk`), CIDR mask contiguity/prefix length (`maskPrefixLen`) and
byte-level IPv4/IPv6 family/prefix containment (`cidrContains`), value
validity composition (`constraintValueValid`), directoryName support-field
containment and DN equality/self-issued detection (`directoryNameMatches`,
`nameEqual`, `isSelfIssued` over the supported `PkixName` fields and extra
attributes), the self-issued non-final name-constraint exemption
(`shouldCheckNameConstraints`), non-self-issued intermediate counting and
pathLen checks (`countNonSelfIssued`, `pathLenExceeded`), and
excluded-over-permitted precedence (`nameAllowedByConstraints`). Section 7
models the new CA/leaf EKU chain check, policy set intersection/mapping
helpers, skip-cert counters with self-issued exemption, blank-subject
directoryName behavior, and candidate/path-search abstractions. The full
`x509_verify_chain` graph DFS/cycle search and complete executable
constraint/chain-validation loop remain unmodeled (see gaps below); the
source implementation and helpers are exercised by
`test/stdlib/tls_name_constraints_full_test.x` and
`test/stdlib/tls_policy_chain_test.x`.

Theorems (131 = 67 `X509Der` + 26 `X509HostTime` + 38
`X509NameConstraints`):

`X509Der` (67):
`derLenBytes_length_short`, `derLenBytes_length_256`,
`derLenBytes_length_64k`, `derLenBytes_length_large`,
`derLenBytes_length_2_24`, `derLenBytes_2_24_example`,
`derLenBytes_2_32_minus_one_example`, `derLenBytes_2_24_not_truncated`,
`beVal_single`, `beVal_pair`, `beVal_triple`, `parseDerLen_short_cons`,
`parseDerLen_long1_cons`, `parseDerLen_derLenBytes_append`,
`parseDerLen_derLenBytes_append_2_24`, `parseDerLen_rejects_count_zero`,
`parseDerLen_rejects_count_over_four`, `parseDerLen_rejects_truncated`,
`parseDerNode0_nil`, `parseDerNode0_rejects_bad_length`,
`parseDerNode0_rejects_truncated_content`, `parseDerNode0_accepts_simple`,
`chunks7_digits_lt`, `chunks7_nonempty`, `foldAcc_append`, `foldAcc_chunks7`,
`parseBase128One_enc`, `parseBase128One_base128Enc`, `markCont_length_pos`,
`base128Enc_length_pos`, `base128Enc_exists_cons`,
`parseBase128sFuel_succ_cons`, `parseBase128sFuel_flatMap`,
`parseBase128s_flatMap`, `oidDecContent_oidEncContent`,
`oidDecContent_2_999_roundtrip`, `chunks7_1079`,
`oidEncContent_2_999_bytes`, `oidDecContent_2_16384_roundtrip`,
`chunks7_16464`, `oidEncContent_2_16384_bytes`, `oidDecContent_empty`,
`oidDecContent_truncated`, `oidFromArcs_rejects_single`,
`oidFromArcs_rejects_bad_first`, `oidFromArcs_rejects_large_second`,
`oidFromArcs_accepts_valid`, `beBytes_head_lt_256`, `beBytes_nonempty`,
`beBytes_head_ne_zero`, `beValAux_append`, `beVal_beBytes`, `beBytes_zero`,
`intContent_zero`, `intContent_nonempty`, `intContent_head_lt_128`,
`stripLeadingZero_cons_zero_nonempty`, `stripLeadingZero_id_of_head_ne_zero`,
`intContent_decodes`, `keyUsage_encode_decode_lt_512`, `keyUsage_roundtrip`,
`keyUsage_bits_examples`, `keyUsage_unused_examples`,
`keyUsage_unused_lt_8`, `eku_roundtrip_range`, `eku_unknown`,
`eku_examples`.

`X509HostTime` (26):
`asciiLower_length`, `asciiLowerByte_lt_256`, `countDots_eq_zero_iff`,
`matchHostPattern_exact`, `matchHostPattern_examples`,
`stripTrailingDot_length_le`, `stripTrailingDot_strip_example`,
`verifyHostname_examples`, `verifyHostname_no_san_match`,
`fmtTimeDigits_short_reject`, `fmtTimeDigits_examples`,
`timeEncode_short_reject`, `timeEncodeTag_boundaries`,
`timeEncodePayload_lengths`, `sigAlg_roundtrip_examples`,
`sigAlg_RSAPSS_roundtrip`, `sigAlg_RSAPSS_name`, `bts_PSS_take1`,
`bts_PSS_ne_of_take1`, `sigAlgOid_PSS_prefix`,
`shaOidName_unknown_rejected`, `shaOidName_known`,
`tlsAlertClass_examples`, `tlsAlertClass_range`,
`tlsCertVerifyErrorString_prefix`, `tlsCertVerifyErrorString_length`.

`X509NameConstraints` (38):
`asciiCaseEqual_refl`, `asciiCaseEqual_examples`,
`dropLeadingDotsRev_length_le`, `stripTrailingDots_length_le`,
`stripTrailingDots_examples`, `domainConstraintMatch_examples`,
`domainConstraintMatch_empty_constraint_false`, `hostConstraintMatch_examples`,
`emailAddressValid_examples`, `emailConstraintMatch_examples`,
`uriHost_examples`, `uriHostValid_examples`, `uriConstraintMatch_examples`,
`constraintTextOk_examples`, `byteBits_length`, `maskBits_length`,
`prefixFold_le`, `maskPrefixLen_le`, `maskPrefixLen_examples`,
`cidrContains_self`, `cidrContains_ipv4_examples`,
`cidrContains_ipv6_examples`, `constraintValueValid_examples`,
`listHasCI_mono`, `listSubsetCI_mono_cons`, `listSubsetCI_self`,
`directoryNameMatches_empty_constraint`, `directoryNameMatches_examples`,
`nameEqual_refl`, `nameEqual_examples`, `isSelfIssued_examples`,
`shouldCheckNameConstraints_examples`, `shouldCheckNameConstraints_iff`,
`countNonSelfIssued_le_length`, `pathLenExceeded_examples`,
`pathLenExceeded_self_issued_counts`, `nameAllowed_excluded_wins`,
`nameAllowed_examples`.

Key laws: DER length encode/parse roundtrip for lengths below 2^24 plus
machine-checked 2^24 and 2^32-1 examples and rejection of the old 3-byte
truncation; rejection of zero/over-four/truncated long forms; base-128 digits
and first-subidentifier roundtrip for well-formed arcs, including
`2.999 = 0x88 0x37` and `2.16384 = 0x81 0x80 0x50` (fixing the former
counterexamples); integer magnitude decode/encode and sign pad invariants;
exhaustive 512-value key-usage roundtrip and unused-bits < 8; EKU map roundtrip
for all 14 known OIDs and unknown `-1`; wildcard hostname examples and "CN
ignored when SAN present" law; time formatter examples and DER tag boundaries;
PSS-prefix mapping law; RSAPSS name/OID roundtrip; unknown SHA OID produces the
empty byte string instead of SHA-1. Name-constraint laws cover DNS
exact/subdomain/leading-dot boundary cases, URI/email exact-host versus
leading-dot subtree cases, mailbox local-part case sensitivity and domain case
folding, URI host extraction with userinfo/IPv6/port/query/fragment/missing
authority and invalid-host rejection, all mask/prefix examples including
non-contiguous masks and IPv4/IPv6 CIDR containment, directoryName supported
field containment/equality case-folding and blank-subject behavior, the
self-issued non-final name-constraint exemption, self-issued intermediate
pathLen counting, and excluded-over-permitted precedence.

### 3. `tls.x` — record framing, nonce, HKDF labels, handshake framing, CertificateVerify/Finished/time/export, scheme lists

Source lines: `tls.x:799-807` (`tls_build_record_header`),
`tls.x:807-827` (plaintext record header read / 18432 limit),
`tls.x:829-841` (`tls_nonce`), `tls.x:891-912` (`tls_open_record` inner
plaintext strip), `tls.x:914-935` (`tls_hkdf_expand_label`,
`tls_derive_secret`, `tls_zero_bytes`), `tls.x:1188-1258`
(`tls_parse_server_hello` with exact extensions end/trailing checks),
`tls.x:1257-1272` (`tls_next_message`, `tls_message_type`),
`tls.x:1281-1382` (`tls_parse_certificates` with declared-list exact length
and `pos == end` checks), `tls.x:1384-1443`
(`tls_parse_certificate_request` trailing checks), `tls.x:1445-1508`
(`tls_parse_client_certificates` exact outer/list end checks),
`tls.x:1498-1505` (`tls_int_lists_intersect`), `tls.x:1651-1675`
(server/client `CertificateVerify` content), `tls.x:1730-1782`
(`tls_certificate_time_check`, `tls_format_utc_seconds`, `tls_two_digits`,
`tls_verify_finished`), `tls.x:4216-4233`
(`tls_connection_state_export_keying_material` argument checks),
`tls.x:4077-4140` (alert/error classification).

Model: record header encode/parse with oversized plaintext rejection;
`tlsNonceAux`/`tlsNonce` XOR of sequence into bytes 4..11; HKDF label-info
bytes (`u16 length`, one-byte label length, full label, one-byte context
length, context) with length/decode/position laws; handshake message
`type || u24 length || body`, parse and `tlsNextMessage` framing; 64-byte
`0x20` prefix + context string + NUL + transcript hash; abstract-PRF Finished
acceptance iff equality; zero-time bypass and time-window model; export
argument validity (nonempty exporter secret, nonnegative length); integer
list membership/intersection. The server/client certificate-list,
CertificateRequest, and ServerHello parsers are not executable Lean models;
their new trailing-byte checks are covered by source regression tests and
listed as a formal gap.

Theorems (34):
`tlsBuildRecordHeader_length`, `tlsParseRecordHeader_roundtrip`,
`tlsParsePlaintextRecordHeader_roundtrip`,
`tlsParsePlaintextRecordHeader_rejects_oversize`, `tlsNonceAux_length`,
`tlsNonce_length`, `tlsNonceAux_zero_of_bytes`, `tlsNonce_zero`,
`tlsNonce_examples`, `tlsZeroBytes_length`, `tlsZeroBytes_zero`,
`tlsHkdfLabelInfo_length`, `tlsHkdfLabelInfo_dec16`,
`tlsHkdfLabelInfo_drop_label`, `tlsHkdfLabelInfo_context_length_byte`,
`tlsHkdfLabelInfo_mask_example`, `tlsBuildHandshakeMessage_length`,
`tlsParseHandshakeMessage_roundtrip`, `tlsParseHandshakeMessage_truncated`,
`tlsNextMessage_roundtrip`, `tlsNextMessage_none_short`,
`tlsCertVerifyContent_length`, `tlsCertVerifyContent_prefix`,
`tlsCertVerifyContent_drop`, `tlsCertVerifyContent_server_ne_client`,
`tlsVerifyFinishedModel_true_iff`, `tlsVerifyFinishedModel_false`,
`tlsCertificateTimeCheckModel_zero`, `tlsCertificateTimeCheckModel_iff`,
`tlsCertificateTimeCheckModel_rejects`, `tlsExportArgsValid_iff`,
`tlsExportArgsValid_rejects`, `tlsIntInList_iff`,
`tlsIntListsIntersect_iff`.

Key laws: record/header roundtrip and bounds rejection; nonce length/zero
invariance for byte-valued IVs and concrete sequence examples; HKDF label
length, `dec16` prefix recovery, context length byte offset and mask behavior;
handshake next-message progress/roundtrip and truncation rejection; distinct
server/client signed-content labels and fixed 64-byte prefix; Finished
acceptance iff expected MAC equals verify_data; time check equivalence and zero
bypass; export argument rejection; list intersection iff witness membership.

### 4. `tls_ech.x` — readers, configList framing, DNS validation, wire extension, padding, raw extensions, accept confirmation, retry list

Source lines: `tls_ech.x:55-98` (reader u8/u16/bytes/vec8/vec16),
`tls_ech.x:100-209` (`tls_ech_parse_single` outer header, exact declared
length, and reader-consumed content check), `tls_ech.x:211-245`
(`tls_ech_parse_config_list`), `tls_ech.x:246-305`
(`tls_ech_validate_dns_name`), `tls_ech.x:307-361`
(KDF/AEAD/config support), `tls_ech.x:537-605`
(`tls_ech_extension_inner`, `_outer`, `_parse_extension`), `tls_ech.x:607-626`
(`tls_ech_pad_inner_hello`), `tls_ech.x:765-809`
(`tls_ech_hkdf_expand_label`, `accept_confirmation`, `retry_config_list`),
`tls_ech.x:860-878` (`tls_ech_parse_raw_extensions`).

Model: pair reader `(data, pos)` with u8/u16/bytes/vec8/vec16 operations and
append roundtrips/truncation rejection; configList outer `u16 length ==
rest.length` frame check; single-config outer `(version, declared_length,
content, rest)` header now requires exact declared content length (no trailing
rest) with declared-length and trailing-byte rejection; DNS public-name
validator (length 1..253, labels 1..63, no leading/trailing hyphen, alnum/hyphen
chars, at least one dot, final label not all digits and not `0x` hex); inner
`[1]` and outer ECH extension struct parser/encoder with field bounds,
nonempty payload and trailing-byte rejection; inner-hello zero padding amount
and 32-byte alignment; fuel parser/encoder for raw ClientHello extension lists;
accept-confirmation label separation; retry config-list framing.

Theorems (46):
`echReadU8_append`, `echReadU8_empty`, `echReadBytes_at`,
`echReadBytes_rejects`, `echReadBytes_append`, `echReadU16_append`,
`echReadVec8_append`, `echReadVec16_append`, `echReadVec8_truncated`,
`echReadVec16_truncated`, `echConfigListFrameOk_iff`,
`echConfigListFrameOk_encode`, `echConfigListFrameOk_rejects_trailing`,
`echConfigListFrameOk_short`, `echSingleHeader_roundtrip`,
`echSingleHeader_rejects_trailing`, `echSingleHeader_rejects_declared_larger`,
`echSingleHeader_short`, `echValidateDnsName_empty`,
`echValidateDnsName_too_long`, `echValidateDnsName_length_le`,
`echValidateDnsName_examples`, `echParseExtension_inner`,
`echParseExtension_inner_trailing`, `echParseExtension_invalid_kind`,
`echParseExtension_empty_payload`, `echParseExtension_outer_roundtrip`,
`echParseExtension_outer_rejects_trailing`, `echPadAmount_has_server_gt`,
`echPadAmount_has_server_le`, `echPadAmount_no_server`, `echRoundPad_mod`,
`echPadInnerHello_length`, `echPadInnerHello_prefix`,
`echPadInnerHello_mod32`, `echParseRawExtFuel_succ_cons`,
`echParseRawExtensions_empty`, `echParseRawExtensions_truncated_header`,
`echParseRawExtensions_truncated_value`, `echEncodeRawExt_length`,
`echParseRawExtFuel_enc`, `echParseRawExtensions_enc`,
`echAcceptInfo_length`, `echAcceptInfo_hrr_ne`,
`echRetryConfigList_empty`, `echRetryConfigList_frameOk`.

Key laws: reader offsets and exact-bounds rejection; configList exact-length
framing and trailing rejection; single config outer header roundtrip, exact
declared-length rejection, and trailing-byte rejection; DNS length bound and
accept/reject vectors; extension outer roundtrip/trailing rejection/inner and
invalid-kind cases; padding amount cases, prefix preservation, and total length
multiple of 32; raw extension list roundtrip with per-field width bounds; HRR
vs non-HRR accept confirmation info lengths differ; retry list empty/frame
laws.

### 5. `tls_session.x` — extra block list, header validation, trailing fields, ALPN validation, LRU order

Source lines: `tls_session.x:56-180` (append/read integers and vectors),
`tls_session.x:180-225` (`tls_session_certificate_bytes`),
`tls_session.x:225-287` (`tls_session_append_state_buffer`, ALPN >255
rejection), `tls_session.x:299-400`
(`tls_session_parse_certificate_block`), `tls_session.x:402-610`
(`tls_session_parse_state`, rejects remaining bytes after the final field),
`tls_session.x:618-642` (`new_resumption_state`, `resumption_state`),
`tls_session.x:644-720` (LRU cache create/order_remove/get/put).

Model: session extra block as u24 total length + u24-length-prefixed blocks
(reusing section 0 encoder/parser); session header fields (version, type byte,
cipher suite, creation time, length-prefixed secret, length-prefixed extra,
ext-master and early-data bytes) with invalid-kind and empty-secret
rejection; version/type-dependent tail encoding (TLS 1.3 client `use_by` +
`age_add`, TLS 1.3 server and pre-TLS-1.3 trailing u16 `curve_id`, now
serialized and parsed symmetrically so server/legacy curve IDs round-trip);
ALPN length encoding as an `Option` that rejects lengths >255 and emits an
unmasked one-byte length for <=255; LRU capacity normalization (0 -> 64) and
order remove/touch membership and last-element laws. Full `parse_state`
trailing-byte rejection is tested in source but not modeled end-to-end.

Theorems (18):
`tlsSessionDecodeExtra_roundtrip`, `tlsSessionDecodeExtra_truncated`,
`tlsSessionHeaderParse_rejects_bad_kind`,
`tlsSessionHeaderParse_rejects_empty_secret`,
`tlsSessionTail_roundtrip_tls13_client`,
`tlsSessionTail_server_tls13_drops_curve`,
`tlsSessionTail_roundtrip_pre13`, `tlsSessionTail_encode_server_tls13`,
`tlsSessionAlpnEncode_ok`, `tlsSessionAlpnEncode_length`,
`tlsSessionAlpnEncode_rejects_256`, `tlsSessionNewLruCapacity_zero`,
`tlsSessionNewLruCapacity_pos`, `tlsSessionNewLruCapacity_ge_one`,
`tlsSessionOrderRemove_mem`, `tlsSessionOrderRemove_no_key`,
`tlsSessionTouch_mem`, `tlsSessionTouch_last`.

Key laws: extra block-list roundtrip and truncation rejection; invalid
kind/empty secret rejection; trailing-field roundtrips and server TLS 1.3
curve-id drop; ALPN <=255 encodes as `length :: alpn` with length +1 and 256
is rejected; capacity normalization; order removal removes all occurrences
and preserves exactly other keys; touch adds key at membership and last
position.

### 6. `tls_quic.x` — TLS-over-QUIC message splitting, events, fatal latch, NewSessionTicket, ALPN extension

Source lines: `tls_quic.x:106-161` (read/append helpers,
`tls_quic_message_type`, `tls_quic_split_message`), `tls_quic.x:163-211`
(`contains`, fatal helpers, `no_event`, `emit`, `emit_write`),
`tls_quic.x:333-384` (`tls_quic_parse_encrypted_extensions`),
`tls_quic.x:386-403` (peer cert DER/chain helpers), `tls_quic.x:690-760`
(`tls_quic_client_process_new_session_ticket` validation),
`tls_quic.x:1275-1345` (`next_event`, `close`, `store_session`,
`tls_quic_build_new_session_ticket`), and `tls.x:2873-2896`
(`tls_build_encrypted_extensions_quic`, ALPN extension layout).

**Absent in source / not modelable:** `tls_quic.x` contains no RFC 9000
varint parser, transport-parameter parser/serializer, or QUIC frame parser.
Transport parameters are opaque `Bytes` carried in TLS extension 57 (and
`tls_quic_quic_conn_set_transport_parameters` merely stores/forwards them).
This ledger therefore models only the TLS-over-QUIC code that exists.

Model: message split alias of `tlsNextMessage`, message type, list membership,
fatal-error latch preserving first error, write-event emission append and
coalescing of same-level trailing write events, NewSessionTicket body framing
(u32 lifetime/age_add, vec8 nonce, vec16 label, vec16 extensions with early
data extension 42/length 4/`0xffffffff`), lifetime/early-data validation
predicates, ALPN extension builder/parser.

Theorems (25):
`quicSplitMessage_roundtrip`, `quicSplitMessage_short`,
`quicMessageType_build`, `quicContains_iff`, `quicSetFatal_none`,
`quicSetFatal_preserves_first`, `quicSetFatal_idempotent`,
`quicHasFatal_iff`, `quicEmit_length`, `quicEmitWrite_empty`,
`quicEmitWrite_singleton_same`, `quicEmitWrite_singleton_other`,
`quicEmitWrite_nonempty`, `quicEarlyDataExt_length`,
`quicTicketExt_length`, `quicTicketBody_length`,
`quicBuildNewSessionTicket_length`, `quicBuildNewSessionTicket_messageType`,
`quicBuildNewSessionTicket_split`, `quicTicketLifetimeOk_iff`,
`quicTicketEarlyValueOk_iff`, `quicTicketEarlyValueOk_examples`,
`quicParseAlpnExtension_roundtrip`, `quicParseAlpnExtension_rejects_short`,
`quicParseAlpnExtension_rejects_empty`.

Key laws: split roundtrip/truncation; fatal latch first-write-wins/idempotence;
event append length; coalescing singleton cases and nonempty queue; ticket
body/extension lengths, handshake type 4, split roundtrip; lifetime <= 604800
and early-data 0 / 0xffffffff validation; ALPN extension roundtrip for protocol
names < 256 bytes and malformed rejection examples.

### 7. `X509PolicyChain` — CA EKU, policy constraints, self-issued skip counters, path search abstractions

Source lines: `x509.x:2112-2599` (strict DER validation for EKU,
certificatePolicies, policyMappings, policyConstraints, inhibitAnyPolicy, and
negative/overflow SkipCerts rejection; malformed critical policy extensions
are recorded as unhandled critical extensions), `x509.x:3470-3793`
(name-constraint enforcement including blank-subject directoryName checks),
`x509.x:3840-4130` (`x509_chain_check_key_usages`,
`x509_verify_chain_policies`, `x509_validate_complete_chain`,
`x509_candidate_compatible`, `x509_search_chain`,
`x509_verify_chain_with_options`), `x509.x:5134-5137`
(`x509_certificate_verify_with_options` delegates requested usages and
policies to chain verification), and `tls.x:1826-1838` (TLS server certificate
verification goes through the options API with `EXT_KEY_USAGE_SERVER_AUTH`).

Model: `natInList`/`natInList_iff_mem`; CA/leaf EKU chain check
(`anyEKU`, `ekuCertOk`, `ekuChainOk`) where absent EKU imposes no restriction,
anyExtendedKeyUsage (0) imposes no restriction, and otherwise every requested
usage must occur; concrete-policy set intersection with anyPolicy handling
(`anyPolicyOid`, `policyIntersect`), directional issuer-to-subject policy
mapping (`mapTargets`, `applyPolicyMaps`), skip-cert counters over
`Option Nat` (`counterMin`, `counterDecrement`, `explicitRequired`) with
self-issued certificate exemption, blank-subject directoryName outcome
(`directoryNameMatches_blank_subject`), and path-search abstractions
(`candidateCompatible` requiring issuer match, signature success, and
not-visited; `searchBranches` trying all candidates with backtracking).

Theorems (28):
`natInList_cons_self`, `natInList_iff_mem`, `ekuChainOk_nil`,
`ekuChainOk_empty_usages`, `ekuChainOk_any_requested`,
`ekuCertOk_no_extension`, `ekuCertOk_any_ext`, `ekuCertOk_all_usages`,
`ekuChainOk_examples`, `policyIntersect_subset`,
`policyIntersect_any_allowed`, `policyIntersect_any_inhibited`,
`policyIntersect_examples`, `applyPolicyMaps_disabled`,
`applyPolicyMaps_examples`, `counterMin_none`, `counterMin_some`,
`counterDecrement_self`, `counterDecrement_none_false`,
`counterDecrement_zero`, `counterDecrement_succ`, `explicitRequired_iff`,
`self_issued_counter_examples`, `directoryNameMatches_blank_subject`,
`candidateCompatible_iff`, `candidateCompatible_visited_false`,
`searchBranches_true_iff`, `searchBranches_examples`.

Key laws: EKU membership and chain acceptance examples (absent extension,
anyEKU, serverAuth/clientAuth mismatch, any-request); concrete policy
intersection subset and anyPolicy allowed/inhibited behavior, directional
policy mappings and chained intersection examples; skip-counter min,
decrement, explicit-requirement equivalence, and self-issued non-decrement
examples matching the X tests; blank subject rejected by a non-empty
permitted directoryName constraint and accepted by the empty DN constraint;
candidate compatibility iff names match, signature succeeds, and certificate
is unvisited; exhaustive branch search succeeds iff some branch succeeds.
The full graph DFS with cycle detection and the complete executable EKU/policy
chain validator are exercised by `test/stdlib/tls_policy_chain_test.x` but not
proved end-to-end in Lean.

### 8. `X509ParserHardening` — strict DER fields/time/key usage, signature-algorithm equality, directoryName SANs, legacy email, strict ASCII, EKU

Source lines after the parser hardening edits:
`x509.x:407-462` (`x509_der_node`), `x509.x:494-633`
(`x509_der_positive_bigint`/`x509_der_integer_small`/`x509_der_boolean`/
`x509_der_bit_string` strict helpers), `x509.x:651-735`
(`x509_format_time_digits`, `x509_time_text_valid`, `x509_der_time`),
`x509.x:1039-1126` (signature-algorithm parsing including PSS parameters and
hash-OID checks), `x509.x:1160-1606` (`x509_parse_algorithm`, `x509_parse_name`,
`x509_parse_spki`, `x509_parse_extensions`,
`x509_validate_basic_constraints`, `x509_validate_key_usage`),
`x509.x:1842-2004` (`x509_apply_general_name` directoryName SAN parsing and
`x509_apply_san`), `x509.x:2112-2162` (`x509_apply_ext_key_usage` non-empty
sequence check), `x509.x:2285-2332` (`x509_node_integer_content`,
`x509_skip_certs_content`), `x509.x:2568-2878` (`x509_apply_extensions`,
`x509_parse_certificate` strict field/error propagation and raw TBS vs outer
AlgorithmIdentifier equality), `x509.x:3470-3726`
(`x509_subject_email_addresses`, `x509_check_name_constraints_for` legacy
email fallback and directoryName SAN checks), `x509.x:4422-4823`
(`x509_parse_certificate_request`, `x509_parse_crl` strict parsing and CRL
inner/outer algorithm equality), and `x509.x:5622-5682` (`x509_time_encode`,
`x509_sig_algorithm_oid`).

Model: strict DER INTEGER content non-empty/non-negative/minimal
(`derIntContentOk`), BOOLEAN content 0x00/0xFF (`derBoolContentOk`), raw
AlgorithmIdentifier byte equality (`sigAlgIdentifierMatch`), strict
UTCTime/GeneralizedTime text (`digitCode`, `timeRangesOk`, `timeDigitsOk`,
`timeTextOk`), strict KeyUsage BIT STRING unused/trailing/padding checks
(`keyUsageTrailingOk`, `keyUsageDataOk`, `keyUsageContentOk`), directoryName
SAN permitted-constraint matching (`anyMatchName`,
`directoryNameSANsPermittedOk`), RFC 5280 legacy subject-DN emailAddress
fallback gated by absence of SAN extension (`legacyEmailFallback`,
`emailFallbackGate`), strict ASCII acceptance of raw bytes (`asciiOnly`), and
non-empty EKU KeyPurposeId sequence (`ekuFieldsOk`).

Theorems (31):
`derIntContentOk_empty`, `derIntContentOk_single`,
`derIntContentOk_negative`, `derIntContentOk_nonminimal`,
`derIntContentOk_examples`, `derBoolContentOk_examples`,
`sigAlgIdentifierMatch_iff`, `sigAlgIdentifierMatch_refl`,
`sigAlgIdentifierMatch_ne`, `timeTextOk_examples`,
`timeTextOk_short_false`, `keyUsageContentOk_examples`,
`keyUsageContentOk_one_to_511`, `keyUsageEncoded_valid`,
`anyMatchName_nil`, `anyMatchName_true_iff`,
`directoryNameSANsPermittedOk_empty_constraints`,
`directoryNameSANsPermittedOk_empty_sans`,
`directoryNameSANsPermittedOk_examples`, `legacyEmailFallback_with_san`,
`legacyEmailFallback_without_san`, `legacyEmailFallback_empty`,
`emailFallbackGate_iff`, `asciiOnly_nil`, `asciiOnly_cons`,
`asciiOnly_non_ascii`, `asciiOnly_append_iff`, `asciiOnly_examples`,
`ekuFieldsOk_empty`, `ekuFieldsOk_nonempty`, `ekuFieldsOk_iff`.

Key laws: strict DER INTEGER content requires non-empty, high-bit-clear first
octet and minimal leading zero pad (single byte, negative and `[0,127]`/
`[0,0]` counterexamples, `[0,128]`/`[1,0]` accepted); BOOLEAN accepts only
0x00/0xFF; TBS and outer AlgorithmIdentifier match iff their raw bytes are
equal; strict time text requires exact width, trailing `Z`, ASCII digits and
calendar/clock ranges (short text rejected); strict KeyUsage BIT STRING validates
unused count, minimal trailing zeros, 1-2 data octets and the inclusive 1..511
roundtrip; directoryName SAN entries must each match some permitted directory
constraint (empty constraints accept all, nonmatching SAN rejects); legacy
email fallback returns the legacy list only when no SAN extension exists and
the missing-SAN gate accepts only email-only constraints with legacy emails;
strict ASCII accepts printable ASCII including `xn--` A-labels and rejects raw
non-ASCII bytes, with append/cons/nil laws; EKU fields are accepted iff the
sequence is non-empty. The complete byte-level parser remains exercised by
`test/stdlib/tls_parser_hardening_test.x` and is not proved end-to-end in Lean.

## Source defects: fixed in hardening pass and remaining gaps

### Fixed by the hardening pass (with Lean model updates and X regression tests)

1. `stdlib/ext/tls/x509.x:751-771` `x509_der_length_bytes` no longer truncates
   lengths >= 2^24 to three bytes: it computes the minimal byte count and emits
   tag `128 | count` plus big-endian length bytes. Lean model `derLenBytes`
   updated; `derLenBytes_length_2_24`,
   `derLenBytes_2_24_example`, `derLenBytes_2_32_minus_one_example`,
   `derLenBytes_2_24_not_truncated`, and
   `parseDerLen_derLenBytes_append_2_24` prove the new behavior and parser
   roundtrip for 2^24.
2. `stdlib/ext/tls/x509.x:494-551` and `784-851`: OID first subidentifier is
   now decoded and encoded as a full base-128 value (not one/two bytes), so
   combined values >=128 and >=16384 roundtrip (`2.999` -> `88 37`,
   `2.16384` -> `81 80 50`). Lean models `oidEncFirst`/`oidDecContent`
   updated; former bug theorems replaced by `oidDecContent_oidEncContent`,
   `oidDecContent_2_999_roundtrip`, `oidEncContent_2_999_bytes`,
   `oidDecContent_2_16384_roundtrip`, and `oidEncContent_2_16384_bytes`.
3. `stdlib/ext/tls/x509.x:1096-1103` `x509_sha_oid_name` returns `""` for
   unknown OIDs; `x509_signature_algorithm_from_alg` propagates empty hash
   names and `x509_parse_certificate` rejects an RSASSA-PSS AlgorithmIdentifier
   with an unknown hash OID. Lean model `shaOidName` and theorem updated to
   `shaOidName_unknown_rejected`.
4. `stdlib/ext/tls/x509.x:5664-5682`, `5703-5732`, `5745-5784`:
   `x509_sig_algorithm_oid`, `x509_sig_algorithm_der`, and `x509_sign_bytes`
   now accept the canonical `"RSAPSS"` name produced when parsing the PSS OID,
   emitting/accepting PSS parameters. Lean model adds `RSAPSS` mapping and
   proves `sigAlg_RSAPSS_roundtrip`/`sigAlg_RSAPSS_name`; former bug theorem
   removed.
5. `stdlib/ext/tls/x509.x:1607-2111`, `3470-4130` `x509_verify_chain` and
   name-constraint handling: rejects chain certificates with unhandled
   critical extensions or malformed/unsupported NameConstraints/degree/CIDR
   encodings; checks validity of every certificate in the built chain against
   `now`; requires CA certificates above the leaf to have valid
   BasicConstraints with `is_ca`, checks `keyCertSign` when a KeyUsage
   extension is present, enforces `pathLenConstraint` against the count of
   non-self-issued intermediate CAs (self-issued intermediates are exempt),
   and applies parsed name constraints from each CA to certificates below it
   (skipping self-issued non-final subjects per RFC 5280). DNS constraints
   implement exact/subdomain/leading-dot rules; email constraints distinguish
   mailbox (local case-sensitive, domain case-insensitive), exact host, and
   leading-dot domain; URI constraints extract scheme/userinfo/IPv6/port-safe
   hosts and require an FQDN host (IP literals and authority-less URIs are
   rejected under URI constraints); IP constraints validate 8/32-byte
   contiguous CIDR masks, canonicalize masked addresses, and use
   `netip.parse_addr`/`parse_prefix`/`prefix_contains` (rejecting zoned/invalid
   values); directoryName constraints are parsed and matched against the
   certificate subject over supported DN fields and extra attributes; missing
   SAN with active non-directory constraints is rejected for the leaf while
   intermediate CAs without SAN are accepted after their present SANs and DN
   are checked; trust-anchor CA constraints are enforced consistently with
   intermediate CAs. Covered by `test/stdlib/tls_hardening_test.x` and the new
   `test/stdlib/tls_name_constraints_full_test.x`.
6. `stdlib/ext/tls/x509.x:2600-2610` `x509_parse_certificate` now rejects
   trailing bytes after the outer certificate SEQUENCE.
7. `stdlib/ext/tls/tls_session.x:225-287` `tls_session_append_state_buffer` rejects
   ALPN encodings longer than 255 bytes instead of masking with `& 255`, and
   `tls_session_parse_state` (`402-610`) rejects unconsumed trailing bytes.
   Lean model `tlsSessionAlpnEncode` updated to `Option` with
   `tlsSessionAlpnEncode_ok`, `tlsSessionAlpnEncode_length`, and
   `tlsSessionAlpnEncode_rejects_256`.
8. `stdlib/ext/tls/tls_ech.x:100-209` `tls_ech_parse_single` now requires exact
   outer length (`4 + declared_length`) and checks the content reader consumed
   all declared content after the extensions length field, rejecting trailing
   bytes inside or after the declared config. Lean model
   `echSingleHeader` updated; `echSingleHeader_roundtrip` and
   `echSingleHeader_rejects_trailing` prove the outer-header law.
9. `stdlib/ext/tls/tls.x:1188-1508`: `tls_parse_server_hello`,
   `tls_parse_certificates`, `tls_parse_certificate_request`, and
   `tls_parse_client_certificates` now require declared extension/list lengths
   to consume the whole body and require their loops to land exactly on the
   declared end, rejecting trailing bytes inside or after lists/extensions.
   Covered by certificate-list inner/outer trailing regression tests.

Latest policy/EKU/path closure (details in section 7):
`x509_parse_extensions` handling for EKU, certificatePolicies,
policyMappings, policyConstraints, and inhibitAnyPolicy now rejects malformed
DER, negative/overflow SkipCerts, empty policy/mapping sequences, and
anyPolicy in mappings; malformed critical policy extensions are recorded in
`unhandled_critical_extensions` and rejected during verification.
`x509_verify_chain` now backtracks over all compatible roots/intermediates
with cycle detection (fixing first-match failure), enforces requested EKU over
the full chain including CA/trust-anchor EKU and anyExtendedKeyUsage, processes
explicit policies/policy mappings/inhibitAnyPolicy/requireExplicitPolicy with
self-issued skip-count exemption, and checks blank subjects against
directoryName constraints. `x509_certificate_verify_with_options` routes
`key_usages` and `certificate_policies` into chain verification, and TLS server
verification requests `serverAuth`. Covered by
`test/stdlib/tls_policy_chain_test.x`.

Latest X.509 parser hardening closure (details in section 8):
`x509_parse_certificate` now requires a strict certificate SEQUENCE with
exactly three parts, rejects trailing bytes, validates version/serial/
issuer/validity/subject/SPKI/algorithm structures and propagates parse/apply
errors instead of defaulting malformed fields; it compares the raw DER
`TBSCertificate.signatureAlgorithm` and outer `signatureAlgorithm`
byte-for-byte (mismatch returns an error) and requires an aligned signature
BIT STRING. `x509_parse_crl` applies the same strict root/parts/algorithm
equality and revoked-entry validation; `x509_parse_certificate_request`
propagates strict version/subject/SPKI/algorithm/signature errors. DER
validators reject empty, negative and non-minimal positive INTEGERs (including
serial, policy SkipCerts and CRL revoked serials, with padded 128-bit SkipCerts
handled correctly), non-canonical BOOLEANs, invalid BIT STRING padding, and
malformed strict UTCTime/GeneralizedTime text; `x509_parse_spki` rejects
malformed RSA n/e (errors propagated and nonzero checked), validates
ECDSA parameter/curve and point shape, and requires 32-byte Ed25519 keys.
`x509_parse_extensions` validates extension SEQUENCE/field counts, strict
critical BOOLEANs and duplicate OIDs; KeyUsage and BasicConstraints
extensions are validated with errors propagated, and empty EKU sequences are
rejected/unhandled-critical. Name constraints now parse directoryName SAN
entries, check them against excluded and permitted directoryName constraints,
and apply the RFC 5280 legacy subject-DN `emailAddress` fallback when the
subject has no SAN extension (with the missing-SAN gate allowing email-only
constraints when legacy emails are present). Constraint text and host/email/
URI/DNS matching enforce strict printable ASCII (raw UTF-8/control bytes
rejected; ASCII `xn--` A-labels accepted without decoding). Covered by
`test/stdlib/tls_parser_hardening_test.x`.

### Remaining defects / limits (not fixed or only partially fixed)

10. `stdlib/ext/tls/x509.x` remaining parser/verification limits:
    strict ASCII handling rejects raw UTF-8/control bytes and accepts ASCII
    A-labels (`xn--...`) as name-constraint syntax; hostname verification now
    performs RFC 3492 punycode decoding/validation and IDNA label normalization
    (section 9), while UTS #46 full mapping and full X.500 RDN-order/Unicode
    stringprep DN comparison remain unimplemented; directoryName constraints compare the supported
    `PkixName` fields plus extra OID attributes as an ASCII case-insensitive
    attribute subset. URI host validation is ASCII FQDN-only (IP literals are
    rejected via `netip.parse_addr` plus a dotted-quad shape model) and
    unsupported GeneralName forms in a critical NameConstraints extension
    cause rejection rather than selective per-name-form evaluation; malformed
    NameConstraints extensions set `name_constraints_invalid` on the parsed
    certificate and are rejected at verification rather than making
    `x509_parse_certificate` itself fail; CSR attribute-block parsing remains
    permissive to preserve existing fixtures. CA BasicConstraints is still
    required on trust-anchor certificates whenever the chain has more than the
    trust-anchor certificate itself (directly trusted leaf/root certificates
    bypass it); leaf certificates without SAN are still rejected when any
    non-directory name constraint is active (preserving the existing SAN/CN
    hostname-fallback design, but stricter than the RFC "name form absent"
    rule; the legacy email-only constraint fallback is the exception);
    blank subjects are checked against directoryName constraints.
    `x509_verify_chain` now performs recursive backtracking DFS over roots and
    intermediates (roots first, up to an 11-certificate chain, with raw-DER
    cycle avoidance), enforces requested EKU across the whole chain using
    absent-EKU-unrestricted / anyEKU / all-requested rules (TLS server
    verification now requests `serverAuth` via
    `x509_certificate_verify_with_options`), and implements a simplified
    linear top-down policy processor: explicit requested policies, anyPolicy
    (with inhibitAnyPolicy and self-issued skip-count exemption),
    policyMappings (with inhibitPolicyMapping), requireExplicitPolicy, and
    trust-anchor policy behavior. Remaining gaps: policy processing is a
    concrete-policy set model with `policy_identifiers`/`policies` OID lists,
    not a full RFC 5280 `valid_policy_tree` with qualifiers, branching policy
    paths, or all wrap-up rules; policy qualifiers are syntactically validated
    only and their semantics are ignored; `max_constraint_comparisons` remains
    unused (no comparison budget/DoS cap on path or policy search); non-critical
    malformed policy extensions are ignored; EKU is not enforced when callers
    pass no requested usages (including raw `x509_verify_chain`); and path
    building does not prioritize AKI/SKI or prune expired/non-CA candidates
    before recursion (only raw issuer/subject DER equality and signature
    verification gate candidates).
11. `stdlib/ext/tls/x509.x:2600-2878` `x509_parse_certificate` now propagates
    extension parse/apply errors; `x509_extensions_der` / create paths
    (`x509.x:5801-6278`) are not hardened beyond the earlier OID/length/PSS
    fixes.
12. `stdlib/ext/tls/tls.x` remaining handshake limits: ServerHello now
    rejects duplicate `supported_versions`/`key_share`/ALPN extensions and
    enforces exact extension payload lengths (section 8b), and ClientHello
    SNI/supported_groups/ALPN lengths and trailing bytes were hardened;
    zero-length server certificate entries are rejected. Remaining ClientHello
    limits: extension coverage is limited to the validated SNI/groups/ALPN
    paths; other extension payloads (key_share, supported_versions,
    quic_transport_parameters) are parsed on their dedicated branches.
13. `stdlib/ext/tls/tls_session.x`: `append_state_buffer`/`parse_state` now
    serialize and parse `curve_id` symmetrically for version >= 772 server
    sessions and pre-TLS-1.3 sessions (tested in `tls_session_test.x`); the
    ticket field remains out-of-band (the ticket travels in
    `TlsClientSessionState`/`new_resumption_state` and the resumption API).
    Full session state parse/encode remains unmodeled in Lean beyond
    header/tail/ALPN laws.
14. `stdlib/ext/tls/tls_quic.x:812-950`
    `tls_quic_server_process_client_hello` still rejects any offered
    `supported_versions` entry below TLS 1.3 (including legitimate older
    versions alongside TLS 1.3 and GREASE values), contrasting `tls.x` and
    ECH inner validation.
15. `stdlib/ext/tls/tls_quic.x:1323-1345`
    `tls_quic_build_new_session_ticket` still masks nonce length with `& 255`
    and label/extension lengths through 16-bit appends without validation.
16. `stdlib/ext/tls/tls.x:914-923` and `tls_ech.x:765-774`
    `tls_hkdf_expand_label`: context and label lengths are still masked with
    `& 255` instead of rejecting >255; similarly `tls_append_u16`/
    `tls_append_u24` mask overlong values silently (not requested in hardening
    pass). Modeled by `tlsHkdfLabelInfo_context_length_byte` / mask example.
17. `stdlib/ext/tls/tls.x:829-841` `tls_nonce` still assumes a 12-byte IV and
    writes indices 4..11 without checking `iv.length`; the Lean model only
    covers the valid 12-byte shape.
18. `stdlib/ext/tls/tls_ech.x:191-193` redundant `ext_reader.pos != length`
    check remains harmless after the loop condition; full config-content
    reader-consumed check (newly added in source) is tested in X but not
    modeled as a complete config parser in Lean.

## Explicit security assumptions and unproved gaps

- **Cryptographic primitives are abstract.** SHA-256/384/512, HMAC, HKDF-Extract
  and HKDF-Expand, AES-128-GCM, ChaCha20-Poly1305, X25519, ECDSA
  P-256/P-384/P-521, Ed25519, RSA PKCS#1 v1.5 / RSA-PSS, ML-KEM/HPKE (ECH),
  CSPRNG random generation and constant-time equality are modeled only
  structurally or as uninterpreted parameters. No confidentiality, integrity,
  authenticity, collision-resistance, PRF/IND-CCA, unforgeability, or
  side-channel/constant-time property is proved.
- **X.509 trust semantics mostly unmodeled/unproved.** The source-level
  hardening adds BasicConstraints/KeyUsage/pathLen/validity/critical-extension,
  name-constraint, CA EKU, simplified policy, and backtracking path-building
  enforcement, plus strict DER/time/SPKI/signature-algorithm parser checks
  exercised by X regression tests. The Lean file models the pure
  name-constraint matchers, URI host extraction, mask/CIDR containment,
  directoryName field matching, self-issued exemptions and pathLen counting,
  plus section 7's EKU chain predicate, policy set/mapping helpers, skip
  counters, blank-subject directoryName result, and candidate/branch-search
  abstractions, and section 8's strict DER/time/KeyUsage predicates,
  AlgorithmIdentifier equality, directoryName SAN/legacy email gates, strict
  ASCII predicate, and EKU non-emptiness. It does not model the complete
  `x509_verify_chain` DFS/cycle search, the full byte-level executable parser
  or policy validator/strict DER extension parser, or prove chain
  acceptance/rejection, hostname binding against certificate chains,
  revocation, or full RFC 5280 policy-tree semantics. PEM encryption, key
  parsing, CSR/CRL create/parse, certificate creation/marshalling and
  system-root fallback are not modeled.
- **TLS protocol state and transcript unmodeled.** Full client/server
  handshakes, transcript accumulation order, actual key schedule bytes (HKDF
  extract/expand outputs), AEAD record sealing/opening, nonce/sequence
  exhaustion, record content-type handling beyond the inner-plaintext strip,
  certificate selection, ALPN negotiation, server/client ECH validation, QUIC
  handshake state transitions and event/error state machine are not modeled
  end-to-end.
- **ECH HPKE/decryption unmodeled.** `tls_ech_new_sender`, `tls_ech_seal`,
  `tls_ech_try_decrypt`, KEM/HPKE key validation, config selection,
  `tls_ech_parse_hello_parts`, outer payload span/aad/install and
  `decode_inner_client_hello` are not modeled; accept confirmation is only
  proved to use distinct labels/lengths, not soundness against a real keyed
  HKDF. The full `tls_ech_parse_single` field-by-field content parser
  (trailing reader-consumption check) is covered by source regression tests,
  not by a complete Lean model.
- **Session full state unmodeled.** Certificate-list block encode/parse
  (`tls_session_certificate_block`, chains, OCSP/SCT extensions), full
  `tls_session_parse_state`, `tls_session_append_state_buffer`,
  `tls_session_session_state_bytes`, client session cache `get`/`put` data
  structure transitions and resumption-state copying are not modeled beyond
  the laws listed above; full header roundtrip was not completed (only
  validation rejection and trailing/ALPN/capacity/order laws are proved).
- **QUIC RFC 9000 layers absent.** `tls_quic.x` has no varint codec,
  transport-parameter codec, packet/frame parser, or ACK/crypto-frame logic;
  no such laws are claimed. Full `tls_quic_parse_encrypted_extensions` loop
  behavior is modeled only for the ALPN extension parser and wire layout, not
  for every extension combination; NewSessionTicket body parser is not fully
  modeled end-to-end (builder/framing/validation laws are proved).
- **TLS wire parser hardening (section 8b `TlsWireHardening`).** Source
  `tls_parse_server_hello` now rejects duplicate `supported_versions`,
  `key_share`, and ALPN extensions, requires exact extension payload lengths
  (2-byte supported_versions, X25519 32-byte key share with 4+key_length body,
  single ALPN name matching list length), rejects session IDs longer than 32
  bytes, and rejects zero-length server certificate entries. The Lean section
  models extension sequence decoding (`readExt`, `parseExtList`, consumed-length
  bounds), extension-type counting (`countType` = `List.count` over
  `extTypes` with the ≤1 uniqueness law), the `serverHelloExtOk` predicate and
  its duplicate/missing-supported_versions rejection laws, ALPN body shape
  (`alpnExtOk`), key_share X25519 shape (`keyShareExtOk`), and supported
  cipher-suite checks; covered end-to-end by
  `test/stdlib/tls_wire_parser_hardening_test.x`.
- **DN canonicalization (section 8c `X509DnCanonical`).** `pkix.x` adds
  `pkix_canonical_value` (collapse/trim ASCII whitespace, lowercase ASCII
  letters, preserve other bytes), `pkix_name_canonical_equal`, and canonical
  attribute helpers; `x509_name_equal` now compares canonical
  `(OID, canonical value)` attribute multisets (RDN-order insensitive, DER
  raw shortcut retained) and `x509_directory_name_matches` compares populated
  fields canonically. The Lean section proves whitespace/lowercase/collapse
  examples, idempotence, non-ASCII preservation and DN equality examples;
  legacy stringprep/LDAP DN and full Unicode normalization remain outside
  scope. Covered by `test/stdlib/tls_name_constraints_full_test.x`.
- **IDNA / punycode support (section 9 `X509Idna`).** Source `x509.x` now
  implements RFC 3492 punycode decode/encode (`x509_punycode_decode`/
  `x509_punycode_encode`), IDNA A-label/U-label label conversion
  (`x509_idna_label_to_ascii`/`x509_idna_label_to_unicode`) and name
  conversion (`x509_idna_to_ascii`/`x509_idna_to_ascii_pattern`/
  `x509_idna_to_unicode`), and `x509_certificate_verify_hostname` normalizes
  both the requested hostname and certificate DNS/CN patterns (preserving a
  leading `*.`) before matching; invalid IDNA input cannot match. The Lean
  `X509Idna` section models the RFC 3492 digit alphabet (`idnaDigitValue`,
  `idnaDigitChar`, digit roundtrip and validity examples), the reduced bias
  bound (`idnaBiasFromReduced_le`), Unicode scalar validity
  (`idnaIsScalar_examples`), ASCII label classification
  (`idnaLabelAllAscii_iff`), ASCII label hygiene (`idnaAsciiLabelOk_*`
  emptiness/hyphen/length examples), wildcard pattern prefix conversion, and
  wildcard matching bounds (`idnaWildcardMatch_requires_more`,
  `idnaWildcardMatch_apex`, `idnaWildcardMatch_depth`). The full punycode
  decode/encode loops, overflow guards, ToUnicode, and IDNA error taxonomy
  remain covered by the X regression test `tls_idna_test.x` rather than
  proved end-to-end in Lean.
- **Time/name abstractions.** `tlsCertificateTimeCheckModel` uses ordinal
  seconds and assumes that for fixed-width `YYYY-MM-DDTHH:MM:SSZ` text the
  lexicographic comparison in `tls_certificate_time_check` agrees with
  chronological order (year widths outside 4 digits / malformed inputs are not
  addressed, though section 8 now models strict UTCTime/GeneralizedTime digit
  and range validation for the X.509 `Validity` parser). Hostname matching is
  modeled over ASCII byte lists; strict ASCII handling is modeled by
  `asciiOnly` (raw UTF-8/control bytes rejected; ASCII `xn--` A-labels accepted
  only as syntax at the name-constraint layer; hostname verification now
  normalizes IDNA labels through the source punycode/IDNA helpers modeled in
  section 9), without UTS #46 full mapping, non-ASCII certificate constraint
  names, IP SANs, or trailing-dot edge cases beyond the single-dot strip
  example. Name-constraint matching is modeled in Lean for
  DNS/email/URI/IP/directoryName and self-issued/pathLen helpers over byte
  lists; the full `netip` text parser (IPv6 compression, zones, IPv4 quirks),
  full X.500 RDN-order/Unicode stringprep DN canonicalization, and complete
  executable legacy-email/directoryName-SAN flow are abstracted by the
  byte-level mask/CIDR and supported-field models.
- **Arithmetic/model gaps.** Several proofs use bounded byte assumptions
  (explicitly in theorem hypotheses) rather than proving bounds from source
  runtime `_runtime_bytes_get` behavior; out-of-range low-level reads in X are
  not modeled because the safe parsers check bounds first at the modeled
  layers. List length fuel parsers (`parseBlocks24`, `parseBase128s`,
  `echParseRawExtFuel`) prove termination/fuel sufficiency for encoded inputs
  under width bounds; adversarial non-encoded inputs are covered only by
  rejection laws stated above. DER length model specializes common 1-4 byte
  ranges and uses `derLenCount`/`natToBE` for longer lengths; parser
  roundtrip is asserted up to 2^24 with concrete 2^24/2^32-1 examples, not
  proved generally for every byte width.

## Maintenance notes

- `XDesign/StdlibTLS.lean` is self-contained (`import Init`), in namespace
  `XDesign.Stdlib.TLS`, and intentionally does not edit `formal/XDesign.lean`
  or any existing ledger. New modules can import this file or copy the
  namespace-qualified definitions.
- Hardening changes are source-local in `stdlib/ext/tls/{x509,tls,tls_ech,
  tls_session}.x`; regression coverage lives in
  `test/stdlib/tls_hardening_test.x`. The name-constraints closure is local to
  `stdlib/ext/tls/x509.x`, with comprehensive coverage in
  `test/stdlib/tls_name_constraints_full_test.x`. The policy/EKU/path closure
  is in `stdlib/ext/tls/x509.x` plus the TLS server verification options call
  in `stdlib/ext/tls/tls.x`, with coverage in
  `test/stdlib/tls_policy_chain_test.x`. The parser-hardening closure is local
  to `stdlib/ext/tls/x509.x`, with coverage in
  `test/stdlib/tls_parser_hardening_test.x` and section 8 models in
  `XDesign/StdlibTLS.lean`. No compiler runtime files were modified.
- Temporary axiom-checker/test files were removed after checking all 355
  theorems; no generated `.olean` or build artifacts were produced in the
  repository.
