# Proof Ledger: StdlibTLSSQLUnicodeMore

**File:** `formal/XDesign/StdlibTLSSQLUnicodeMore.lean`
**Namespace:** `XDesign.Stdlib.TLSSQLUnicodeMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibTLSSQLUnicodeMore.lean
```
**Check result:** exit 0, no errors and no linter warnings. `grep -c theorem`
(and `grep -c '^theorem '`) reports **49** theorem declarations. No `sorry`,
`admit`, custom `axiom`, or `native_decide` is used. The file is UTF-8 without
BOM, LF line endings, with a trailing newline. `formal/XDesign.lean`, the
README, and all pre-existing files were left untouched.

**Axiom audit:** `#print axioms` was run through a temporary copy under
`C:/Users/ixion/workspace/tmp/axiom_check_tls_sql_unicode_more.lean` (the
deliverable file is unchanged). Results:

| Theorem | Axioms reported |
| --- | --- |
| `tlsVersionName_fallback` | `[propext, Classical.choice, Quot.sound]` |
| `tlsSchemeHashName_cases` | `[propext, Classical.choice, Quot.sound]` |
| `tlsConfigVersionAllowsTls13_iff` | `[propext, Classical.choice, Quot.sound]` |
| `tlsU16_roundtrip` | `[propext, Classical.choice, Quot.sound]` |
| `sqlIsolationLevelString_fallback` | `[propext, Classical.choice, Quot.sound]` |
| `sql_null_value_valid_cases` | `[propext, Classical.choice, Quot.sound]` |
| `sql_rows_headers_iff` | `[propext]` |
| `sqldriver_column_type_in_range` | `[propext, Classical.choice, Quot.sound]` |
| `uniTableNames_length` | no axioms |
| `uniFind_none_iff` | `[propext, Quot.sound]` |
| `uniFind_some_name` | `[propext]` |
| `uniSearchFuel_mono` | `[propext, Classical.choice, Quot.sound]` |
| `uniTableContains_iff` | `[propext, Classical.choice, Quot.sound]` |
| `uniNewScripts_membership` | `[propext, Classical.choice]` |

Every sample is a subset of `[propext, Classical.choice, Quot.sound]`; none
uses `sorryAx` or a nonstandard axiom.

## Existing coverage checked first

The following existing models/ledgers were inspected so that this file adds
uncovered pure contracts instead of re-proving existing ones:

- `formal/XDesign/StdlibTLS.lean` / `ProofLedgerTLS.md` (34 TLS contracts):
  record header encode/parse and oversize rejection, nonce XOR, HKDF label
  bytes, handshake framing / `tls_next_message`, CertificateVerify/Finished/
  time/export checks, `tls_int_in_list`/`tls_int_lists_intersect`, alert class.
  The version/cipher/scheme name tables, cipher-suite table, scheme-key
  matching, TLS 1.3 version gate, and `tls_u16`/`tls_u24` bounds are new here.
- `formal/XDesign/StdlibPlatformNetSync.lean` / `ProofLedgerPlatformNetSync.md`
  §19 `sql.x` (137 contracts): `SqlVal`, value equality, null scans, bounded
  integer scans, `sql_convert_assign`, bool text parser, row scan states,
  tokenizer/parser helpers, registry, connection expiry/timing, column types
  and type-name examples. §20 `sqldriver.x` (22 contracts): value converters
  (`bool`/`int32`/`string`/default), null/not-null delegation, connection
  check, statement input count, next-result-set, transaction isolation
  support. This file targets the remaining SQL isolation/row/nullable-value/
  driver-name helpers and sqldriver state/formatting/constructor helpers.
- `formal/XDesign/StdlibText2.lean` / `ProofLedgerText2.md` §5
  `unicode_tables.x` (31 contracts): `range_contains`, binary-search soundness/
  completeness, `table_contains` guards, membership wrappers, graphic/print
  naming, and `ascii_hex_digit` membership. This file adds the 250-entry
  `unicode_tables_names` list, sequential `find` laws, range edge laws, search
  fuel monotonicity, a `table_contains` classification law, and concrete
  Unicode 17 table membership.
- `formal/XDesign/StdlibUnicodeData16.lean`,
  `XDesign/StdlibCrypto*.lean`, `XDesign/StdlibData2.lean`,
  `XDesign/StdlibSerialization.lean`, and
  `XDesign/StdlibStringsUnicodeMore.lean` were also checked; they do not model
  these four modules' remaining helpers.

## Source under proof

| Source | Functions / lines | What is modelled here |
| --- | --- | --- |
| `stdlib/ext/tls/tls.x` (4379 lines) | `tls_version_name` (334–350), `tls_cipher_suite_name` (352–368) | Named version/cipher strings; four-nibble `0x` hex fallback; format length and prefix |
| `stdlib/ext/tls/tls.x` | `tls_cipher_suites` (4139–4148), `tls_insecure_cipher_suites` (4150–4154) | Two-suite TLS 1.3 table (IDs/names/insecure/versions); empty insecure list |
| `stdlib/ext/tls/tls.x` | `tls_scheme_is_pss` (1621–1623), `tls_scheme_is_rsa_pkcs1` (1625–1627), `tls_scheme_hash_name` (1629–1633), `tls_scheme_cert_algorithm` (1635–1646), `tls_scheme_matches_key` (1648–1664) | Exact PSS/PKCS#1 sets and disjointness; SHA-384/SHA-512/default hash table; certificate-algorithm table; key-profile matching |
| `stdlib/ext/tls/tls.x` | `tls_signature_scheme_preferences` (1609–1619), `tls_cert_leaf_signature_schemes` (1536–1553) | Seven preference values (Ed25519/PSS/ECDSA, no PKCS#1); per-key certificate signature-scheme lists |
| `stdlib/ext/tls/tls.x` | `tls_config_version_allows_tls13` (518–522) | TLS 1.3 min/max version gate iff |
| `stdlib/ext/tls/tls.x` | `tls_u16` (310–314), `tls_u24` (316–321), with `tls_append_u16` (323–326) / `tls_append_u24` (328–332) byte layout | Masked big-endian 16/24-bit values, range bounds, 16-bit roundtrip |
| `stdlib/ext/database/sql.x` (2135 lines) | `sql_isolation_level_string` (1718–1728), `SQL_LEVEL_*` (1707–1714) | Exact names for levels 0–7 and `IsolationLevel(<n>)` fallback |
| `stdlib/ext/database/sql.x` | `sql_null_string_value` (295–298), `sql_null_int64_value` (315–318), `sql_null_float64_value` (336–339), `sql_null_bool_value` (353–356), `sql_null_byte_value` (1756–1759), `sql_null_int16_value` (1787–1790), `sql_null_int32_value` (1818–1821), `sql_null_time_value` (1835–1838) | Valid typed payload vs `null` for the nullable wrapper accessors |
| `stdlib/ext/database/sql.x` | `sql_rows_columns` (394–399), `sql_rows_err` (424–429), `sql_row_err` (445–452), `sql_empty_rows` (1499–1504) | Row header/error result characterization; empty rows constants and results; row error option iff |
| `stdlib/ext/database/sql.x` | `sql_drivers` (1840–1842), `sql_db_drivers` (1844–1855) | Registered names followed by `mem`, `memory`, `sqlite-mem`; length/prefix/membership laws |
| `stdlib/ext/database/sqldriver.x` (649 lines) | `sqldriver_conn_is_valid` (364–366), `sqldriver_conn_close` (266–269), `sqldriver_stmt_check` (377–382), `sqldriver_stmt_close` (384–387) | Validity iff not closed; statement open/closed check result; close transitions |
| `stdlib/ext/database/sqldriver.x` | `sqldriver_rows_column_type_scan_type` (488–494), `..._database_type_name` (496–502), `..._length` (504–510), `..._nullable` (512–518), `..._precision_scale` (520–526) | Out-of-range fallbacks (`"any"`, `""`, `none`) and in-range projection |
| `stdlib/ext/database/sqldriver.x` | `sqldriver_rows_column_converter` (528–530), `sqldriver_bool_converter` (532–534), `sqldriver_int32_converter` (536–538), `sqldriver_string_converter` (540–542), `sqldriver_default_parameter_converter` (544–546) | Converter kind values 0/1/2/3 and equality of default/row-column converters |
| `stdlib/ext/database/sqldriver.x` | `sqldriver_valuer_value` (220–222), `sqldriver_result_no_rows` (216–218), `sqldriver_no_rows_last_insert_id` (224–226), `sqldriver_no_rows_rows_affected` (228–230), `sqldriver_rows_next_result_set` (484–486), `sqldriver_driver_open_connector` (247–249), `sqldriver_connector_driver` (255–257) | Valuer `ok`; no-rows marker and error results; connector fields/accessor |
| `stdlib/core/text/unicode_tables.x` (3750 lines) | `unicode_tables_names` (3372–3407), `unicode_tables_find` (3409–3661) | Exact 250-entry name list length and selected membership; sequential `find` none/some/unique/name-invariant laws; eight-entry concrete registry |
| `stdlib/core/text/unicode_tables.x` | `unicode_tables_range_contains` (3663–3671), `unicode_tables_is16`/`is32` (3673–3705), `unicode_tables_table_contains` (3707–3718) | Singleton/empty-range edge laws; shared binary-search fuel monotonicity; range-checked `table_contains` classification |
| `stdlib/core/text/unicode_tables.x` | `unicode_tables_ascii_hex_digit` (33–40), `..._white_space` (3299–3307), `..._join_control` (1104–1111), `..._bidi_control` (169–176), `..._gurung_khema` (897–904), `..._kirat_rai` (1209–1216), `..._sidetic` (2843–2850), `..._todhri` (3194–3201) | Concrete range tables and membership/stride examples, including Unicode 17 new scripts |

## Model conventions and assumptions

- **Strings:** `Str := List Char` and `sc : String → Str := String.toList`.
  `intChars` renders an `Int` like the source `string(n)` for the isolation
  fallback. `ResultM α` has `ok value` / `err message`; `Option.none` in row
  helpers represents the source error branch while the error message is
  modelled separately.
- **TLS:** version/suite codes are `Nat`; the source's right-shift loop for
  nonnegative values is `(v / 2^k) % 16` for `k = 12, 8, 4, 0`. `hexNibble k`
  is `hexDigits.getD k '0'`; the fallback always calls it with `% 16`
  arguments. Known names are reduced by `decide`; fallback proofs use
  `ite_eq_right` and list length/take. `LeafKey` abstracts the x509 public-key
  `algorithm`/`curve` strings. Cipher-suite rows use a record with the six
  source fields (`supportedVersions` is a list because the source builds one).
- **SQL:** `SqlV` mirrors the six-variant choice; the `float` payload is an
  `Int` (inherited abstraction from the existing SQL model). Bytes are `Str`.
  Nullable `*_value` helpers share the `int` constructor for byte/int16/int32/
  int64; each source branch only checks `valid` and wraps its field. Row models
  keep `columns`, `data`, `cursor`, `closed`, `hasError`, `errorMessage`,
  `rowsAffected`; `sqlEmptyRowsModel` fixes the constants from
  `sql_empty_rows`. `sqlDbDriversModel registered` takes the registry names as
  input and appends the three built-ins without deduplication, matching the
  source loop + three `push` calls.
- **sqldriver:** `DriverConnM`/`DriverStmtM`/`DriverConnectorM`/`DriverConverterM`/
  `DriverNoRowsM` and `SqlColumnTypeRec` are pure field abstractions; mutating
  close functions return `(result, updated record)`. `colAt` models the
  `index >= 0 and index < types.length()` guard with an `Int` index cast to
  `Nat` for list lookup, falling back to `none`. No database or interface effect
  is modelled.
- **Unicode:** `UniRange`/`UniTable` mirror `UnicodeRange`/`UnicodeRangeTable`
  with `Nat` fields. `uniRangeContains` mirrors the range + stride check;
  `uniSearchFuel`/`uniSearch` are the shared structural binary search with
  fuel `n + 1`; `uniIs16`/`uniIs32` index via `getD`; `uniTableContains`
  models the `0 ≤ code ≤ 1114111` guard and the `code ≤ 65535` R16-then-R32
  branch. `uniFind` is the source's sequential `if name == "..."` chain over
  an ordered `(String × UniTable)` list. All concrete membership theorems are
  reduced with `decide`; `uniTableNames_length` and
  `uniTableNames_mem_selected` use `set_option maxRecDepth 10000` for the
  250-entry list, still ordinary kernel reduction (no `native_decide`).

## Theorem list (49)

### 1. TLS (`stdlib/ext/tls/tls.x`) — 18

**Version/cipher names and static tables (7):**
- `tlsVersionName_known`
- `tlsVersionName_fallback`
- `tlsCipherSuiteName_known`
- `tlsCipherSuiteName_fallback`
- `tlsCipherSuites_model`
- `tlsSchemePrefs_model`
- `tlsCertLeafSchemes_cases`

**Signature-scheme predicates and classification tables (7):**
- `tlsSchemeIsPss_iff`
- `tlsSchemeIsRsaPkcs1_iff`
- `tlsPssPkcs1_disjoint`
- `tlsSchemeHashName_cases`
- `tlsSchemeCertAlgorithm_cases`
- `tlsSchemeMatchesKey_rules`
- `tlsSchemeMatchesKey_unknown`

**Version gate and record-field bounds (4):**
- `tlsConfigVersionAllowsTls13_iff`
- `tlsU16_lt_65536`
- `tlsU16_roundtrip`
- `tlsU24_lt_16777216`

### 2. SQL (`stdlib/ext/database/sql.x`) — 8

**Isolation levels (2):**
- `sqlIsolationLevelString_known`
- `sqlIsolationLevelString_fallback`

**Nullable value accessors (2):**
- `sql_null_value_valid_cases`
- `sql_null_value_invalid_cases`

**Rows and driver names (4):**
- `sql_rows_headers_iff`
- `sql_empty_rows_model`
- `sql_row_err_option_iff`
- `sqlDbDrivers_model`

### 3. sqldriver (`stdlib/ext/database/sqldriver.x`) — 9

**Connection/statement state guards (3):**
- `sqldriver_conn_valid_iff`
- `sqldriver_close_setters`
- `sqldriver_stmt_check_cases`

**Column-type formatting/fallbacks (2):**
- `sqldriver_column_type_out_of_range`
- `sqldriver_column_type_in_range`

**Converters, valuer, errors, connector (4):**
- `sqldriver_converter_function_kinds`
- `sqldriver_valuer_value_ok`
- `sqldriver_no_rows_error_helpers`
- `sqldriver_open_connector_fields`

### 4. unicode_tables (`stdlib/core/text/unicode_tables.x`) — 14

**Names list and sequential find (7):**
- `uniTableNames_length`
- `uniTableNames_mem_selected`
- `uniFind_none_iff`
- `uniFind_some_mem`
- `uniFind_some_of_unique`
- `uniFind_some_name`
- `uniSampleRegistry_lookup_and_names`

**Range/search/classification algorithms (5):**
- `uniRangeContains_singleton_iff`
- `uniRangeContains_empty`
- `uniSearchFuel_mono`
- `uniTableContains_iff`
- `uniWhiteSpace_joinControl_membership`

**Concrete strided and Unicode 17 tables (2):**
- `uniBidiControl_stride_membership`
- `uniNewScripts_membership`

## Key laws proved

- **TLS name and table formatting:** `tlsVersionName` returns exactly
  `TLS 1.0`–`TLS 1.3` for 769–772 and, for every other `Nat`, returns a
  six-character string whose first two characters are `0x`; the same length/
  prefix fallback holds for `tlsCipherSuiteName` outside its four named suites.
  The static cipher-suite model has exactly two entries (IDs 4865/4867, matching
  names, `insecure = false`, versions `[772]`) and the insecure list is empty.
- **TLS signature-scheme contracts:** `tlsSchemeIsPss` is exactly
  `{0x0804,0x0805,0x0806,0x0809,0x080a,0x080b}`, `tlsSchemeIsRsaPkcs1` is
  exactly `{0x0401,0x0501,0x0601}`, and the two sets are disjoint. The seven
  preferences include Ed25519 and ECDSA and exclude every PKCS#1 scheme.
  `tlsSchemeHashName` maps the SHA-384 set to `SHA-384`, the SHA-512 set to
  `SHA-512`, and all remaining values to `SHA-256`. `tlsSchemeCertAlgorithm`
  separates RSA-PSS, RSA-PSS-PSS, Ed25519, ECDSA, RSA-PKCS1 and the empty
  fallback. `tlsCertLeafSchemes` returns the per-key scheme lists (Ed25519,
  P-256/P-384/P-521, six RSA schemes, empty for other profiles).
  `tlsSchemeMatchesKey` enforces RSAE-vs-RSAPSS matching for the two PSS groups,
  RSA-only PKCS#1, curve-specific ECDSA, Ed25519, and returns false for an
  unknown scheme.
- **Version gate:** `tlsConfigVersionAllowsTls13 minV maxV = true` iff
  `minV ≤ 772 ∧ (maxV = 0 ∨ 772 ≤ maxV)`, exactly matching the two source
  rejection branches.
- **TLS record fields:** masked two-byte `tlsU16` is always `< 65536`, masked
  three-byte `tlsU24` is always `< 16777216`, and `tlsU16 (v / 256) (v % 256)
  = v` for every `v < 65536`.
- **SQL isolation:** all eight `SQL_LEVEL_*` constants 0–7 map to their exact
  names; every other `Int` (with distinctness hypotheses) maps to
  `IsolationLevel(` ++ `intChars level` ++ `)`.
- **SQL nullable values:** valid nullable string/int/float/bool/time values
  produce their typed `SqlValue`; invalid ones produce `.null`.
- **SQL rows/driver names:** for any row set, `columns` is `none` in the model
  iff `hasError`; the error option is `some errorMessage` iff `hasError`;
  `sqlEmptyRowsModel` has empty columns/data, cursor 0, not closed,
  `hasError = true`, the `sql: no rows in result set` message, zero affected
  rows, and therefore a `none` column result and `some` error. The driver-name
  list has `registered.length + 3` elements, preserves `registered` as its
  prefix, and contains `mem`, `memory`, and `sqlite-mem`.
- **sqldriver state and formatting:** connection validity is iff `closed =
  false`; closing a connection or statement returns `ok` and sets `closed =
  true` (idempotent); statement checking returns the exact error message when
  closed and `ok` otherwise. Out-of-range column indices produce `"any"`,
  `""`, and `none` for the five column-type helpers; in-range indices project
  the column record fields. Converter constructors yield kinds 1/2/3/0/0, with
  the row-column converter equal to the default converter. The valuer wraps its
  stored value in `ok`; no-rows/next-result-set helpers return the exact error
  messages and marker 0; the connector constructor/accessor expose the driver
  name and DSN.
- **Unicode names/find:** the 250-name list has exact length 250 and contains
  the selected standard, combining-class, and Unicode 17 names. Sequential
  `find` returns `none` iff no entry key matches; any `some t` comes from an
  entry with a matching key; a uniquely valued membership yields `some t`; and
  when all entries satisfy `table.name = key`, a successful `find name`
  returns a table whose `.name = name`. Eight concrete tables are found by
  name and two absent names return `none`.
- **Unicode range/search/classification:** a singleton range contains exactly
  its `lo` value (for any stride), and an inverted range contains nothing.
  Binary-search fuel is monotone: a true result at fuel `f` stays true at any
  larger fuel `g`. Under `0 ≤ code ≤ 1114111`, `table_contains` is true iff
  either the low branch holds (code ≤ 65535 and R16 or R32 hits) or the high
  branch holds (code > 65535 and R32 hits). Concrete checks cover
  `White_Space` (including the stride-101/5600/48 ranges), `Join_Control`,
  `ASCII_Hex_Digit`, `Bidi_Control`'s stride-6642/27 ranges, and the Unicode 17
  `Gurung_Khema`, `Kirat_Rai`, `Sidetic`, and `Todhri` tables (all with empty
  R16 and high R32 ranges).

## Honest gaps and simplifications

- **TLS:** negative signed integers passed to `tls_version_name` /
  `tls_cipher_suite_name` are outside the `Nat` model, so arithmetic-shift
  behaviour on negative values is not claimed. Fallback width/prefix is proved,
  but character-by-character membership of the output in
  `"0123456789ABCDEF"` is not stated as a separate theorem (`hexNibble` uses
  `getD` with a `'0'` default; the nibble expressions are `% 16`, so the
  default is unreachable). `tls_option_present`, alert/error string formatting,
  curve/signature/client-auth/QUIC name formatters, `tls_two_digits`,
  `tls_format_utc_seconds`, extension-body building/parsing, certificate/
  handshake parsing, and the 24-bit roundtrip are not modelled here. Record
  header/oversize, nonce, HKDF, handshake framing and signature-scheme
  verification remain in the existing `StdlibTLS.lean` model.
- **SQL:** `sql_rows_columns` and `sqlRowErrOption` return `Option` so the
  error message payload is modelled separately by `sqlRowsErrOption`; exact
  `Error` struct identity/kind is abstract. `sql_drivers` is modelled from a
  supplied list of registered names; registry mutation/registration calls and
  deduplication of built-in names are not modelled. SQL float parsing, engine
  storage/query execution, transactions, tokenizer/parser, connection timing,
  and conversion helpers remain in `StdlibPlatformNetSync.lean`; this file
  does not duplicate them. Nullable float uses the existing `Int` float
  abstraction; bytes values use `List Char` equality rather than UTF-8 decode
  error branches.
- **sqldriver:** value-conversion helpers (`sql_convert_value`, bool/int32/
  string/default/null/not-null converters) are already covered by
  `StdlibPlatformNetSync.lean` and are not re-proved. Only pure constructor
  kinds, guards, column-type formatting, valuer, no-rows errors, and connector
  fields are modelled; `sql.open`, connection pools, statement execution, row
  iteration/scan callbacks, and interface/error effects are abstract or absent.
  The in-range column-type theorem assumes `types[index.toNat]? = some c`
  alongside an in-range `Int` bound; it does not prove totality of the source's
  `types[index]` indexing for malformed arrays.
- **Unicode:** the full generated data for all 250 range tables is not
  re-encoded; only eight concrete tables are present, and `unicode_tables_find`
  is modelled as a sequential lookup over an abstract registry rather than by
  transcribing all 250 branches. The sample registry covers eight tables and
  the name-invariant contract; per-name lookup for every one of the other 242
  names and the sortedness/uniqueness of the complete 250-name list are not
  proved. `unicode_tables_in`, `is_one_of`, `char_is`, `is`, graphic/print
  range lists, and binary-search soundness/completeness are already in
  `StdlibText2.lean` and are not re-proved here; only fuel monotonicity is new.
  `stride = 0` (which would fail at runtime) is outside the model; negative
  codes are excluded by the `table_contains` guard, while `uniRangeContains`
  itself is a `Nat` function. `latin_offset` is represented in the table record
  and checked for sample tables, but no source lookup function in this module
  consumes it. Unicode 17.0.0 provenance of the copied table data is asserted
  from the source header, not independently verified against upstream files.
- **General:** runtime FFI, mutable aliasing, allocation, process panics, error
  kinds/messages beyond the explicit string constants above, and concurrency
  are not modelled. The two `maxRecDepth` annotations only allow the elaborator
  to reduce the concrete 250-entry list; all proofs are ordinary kernel terms
  with no `sorry`, custom axioms, or `native_decide`.
